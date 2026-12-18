import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../config.dart';
import '../models/entry.dart';
import 'crypto_service.dart';
import 'drive_backup.dart';
import 'reminders.dart';
import 'settings.dart';
import 'test_data.dart';
import 'trusted_clock.dart';
import 'widget_sync.dart';

/// Everything about the user's memories: saving, sealing, opening, backup,
/// export and deletion. Every file on disk is encrypted.
///
/// Layout inside the app's private documents folder:
///   vault/index.bin         encrypted JSON list of entries
///   vault/media/<id>.bin    encrypted voice / photo / video
///
/// With Google Drive backup, the same files plus `key.bin` (the vault key)
/// go to the Drive's hidden app folder. Signing in to that Google account
/// on a new phone brings everything back.
class VaultService {
  VaultService._();
  static final VaultService instance = VaultService._();

  static const indexFile = 'index.bin';
  static const driveKeyFile = 'key.bin'; // only ever in Google Drive

  final _crypto = CryptoService.instance;
  final _settings = Settings.instance;
  late Directory root;
  List<Entry> _entries = [];

  List<Entry> get entries => List.unmodifiable(_entries);

  Future<void> init() async {
    final docs = await getApplicationDocumentsDirectory();
    root = Directory('${docs.path}/vault');
    await Directory('${root.path}/media').create(recursive: true);
  }

  File _file(String rel) => File('${root.path}/$rel');

  // ---------- key ----------

  /// Puts a copy of the vault key in Google Drive's hidden app folder, so a
  /// new phone can restore by signing in. Only while unlocked.
  Future<bool> backupKey() async {
    if (_settings.backup != BackupProvider.googleDrive) return false;
    final ok = await DriveBackup.instance.uploadBytes(driveKeyFile, _crypto.keyBytesForBackup);
    if (ok) _settings.keyBackedUp = true;
    return ok;
  }

  /// Why the backup needs attention, or null if it's fine.
  String? get backupProblem {
    if (_settings.backup != BackupProvider.googleDrive || _entries.isEmpty) return null;
    if (!_settings.backupEnabled) return 'Backup is paused. New memories are only on this phone.';
    if (!_settings.keyBackedUp) {
      return "Your backup isn't finished, so it couldn't be restored on a new phone yet.";
    }
    final real = _entries.where((e) => !e.id.startsWith(TestData.idPrefix));
    if (real.isEmpty) return null;
    final since = _settings.lastBackup ?? real.first.createdAt;
    final days = DateTime.now().difference(since).inDays;
    if (days >= 7) return 'Last backup was $days days ago.';
    return null;
  }

  // ---------- index ----------

  Future<void> load() async {
    final f = _file(indexFile);
    if (!await f.exists()) {
      _entries = [];
      return;
    }
    final plain = await _crypto.decrypt(await f.readAsBytes());
    final list = jsonDecode(utf8.decode(plain)) as List<dynamic>;
    _entries = list.map((e) => Entry.fromJson(e as Map<String, dynamic>)).toList()
      ..sort((a, b) => a.day.compareTo(b.day));
  }

  Future<void> _saveIndex() async {
    final json = utf8.encode(jsonEncode(_entries.map((e) => e.toJson()).toList()));
    final tmp = _file('$indexFile.tmp');
    await tmp.writeAsBytes(await _crypto.encrypt(json), flush: true);
    await tmp.rename(_file(indexFile).path); // atomic-ish replace
    await _queueBackup({indexFile});
  }

  // ---------- entries ----------

  Entry? entryForDay(String day) {
    for (final e in _entries) {
      if (e.day == day) return e;
    }
    return null;
  }

  Entry? get today => entryForDay(dayKey(DateTime.now()));

  /// Memories whose anniversary is today (any past year) and that are open.
  List<Entry> unlockedToday() {
    final now = TrustedClock.instance.now;
    if (now == null) return [];
    return _entries
        .where((e) =>
            e.date.month == now.month &&
            e.date.day == now.day &&
            e.date.year < now.year &&
            e.isOpenAt(now) == true)
        .toList();
  }

  String _newId() {
    final r = Random.secure();
    return List.generate(16, (_) => r.nextInt(16).toRadixString(16)).join();
  }

  /// Seals today's memory. Takes plain temp files for media and deletes them
  /// once encrypted copies are safely written.
  Future<Entry> seal({
    required String text,
    File? audio,
    File? photo,
    File? video,
    bool remind = true,
    int? gameScore,
    DateTime? forDay, // set only for "Missed yesterday?"
  }) async {
    final now = DateTime.now();
    final day = dayKey(forDay ?? now);
    if (entryForDay(day) != null) throw StateError('That day is already sealed');
    final id = _newId();

    Future<String?> store(File? f, String kind) async {
      if (f == null) return null;
      final ext = f.path.contains('.') ? f.path.split('.').last.toLowerCase() : 'bin';
      final rel = 'media/$id-$kind.$ext.bin';
      await _file(rel).writeAsBytes(await _crypto.encrypt(await f.readAsBytes()), flush: true);
      try {
        await f.delete();
      } catch (_) {}
      return rel;
    }

    final entry = Entry(
      id: id,
      createdAt: now,
      day: day,
      text: text.trim(),
      audioFile: await store(audio, 'audio'),
      photoFile: await store(photo, 'photo'),
      videoFile: await store(video, 'video'),
      remind: remind,
      gameScore: gameScore,
      writtenLate: forDay != null,
    );
    _entries.add(entry);
    _entries.sort((a, b) => a.day.compareTo(b.day));
    await _saveIndex();
    Reminders.instance.refresh(_entries);
    WidgetSync.update();
    await _queueBackup(entry.mediaFiles.toSet());
    return entry;
  }

  /// Decrypted bytes of a media file. Only call for entries that are open.
  Future<Uint8List> readMedia(String rel) async =>
      _crypto.decrypt(await _file(rel).readAsBytes());

  /// Original file extension, e.g. "m4a", "jpg", "mp4", "mov".
  static String extOf(String rel) {
    final parts = rel.split('.');
    return parts.length >= 3 ? parts[parts.length - 2] : 'bin';
  }

  /// Writes decrypted media to a temp file for the audio/video players.
  /// Callers must delete it when done.
  Future<File> mediaToTempFile(String rel) async {
    final ext = extOf(rel);
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/play-${_newId()}.$ext');
    await f.writeAsBytes(await readMedia(rel), flush: true);
    return f;
  }

  Future<void> markOpened(Entry e) async {
    if (e.firstOpenedAt != null) return;
    final now = TrustedClock.instance.now ?? DateTime.now();
    e.firstOpenedAt = now;
    if (e.breakRequestedAt != null && now.isBefore(e.unlockAt)) {
      e.openedEarlyAt = e.firstOpenedAt;
    }
    await _saveIndex();
  }

  Future<bool> requestBreak(Entry e) async {
    final now = TrustedClock.instance.now;
    if (now == null) return false;
    e.breakRequestedAt = now;
    await _saveIndex();
    return true;
  }

  Future<void> cancelBreak(Entry e) async {
    e.breakRequestedAt = null;
    await _saveIndex();
  }

  // ---------- missed yesterday ----------

  DateTime get yesterday {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day - 1);
  }

  /// Only for people already using the app, and only for yesterday.
  bool get canCatchUpYesterday {
    final y = dayKey(yesterday);
    return entryForDay(y) == null && _entries.any((e) => e.day.compareTo(y) < 0);
  }

  // ---------- today's game ----------

  /// Today's game state: null = not played yet, -1 = skipped, else the score.
  int? get todayGame {
    final log = _settings.gameLog;
    final today = dayKey(DateTime.now());
    if (log == null || !log.startsWith('$today:')) return null;
    final v = log.substring(today.length + 1);
    return v == 'skip' ? -1 : int.tryParse(v);
  }

  void skipTodayGame() => _settings.gameLog = '${dayKey(DateTime.now())}:skip';

  /// Records today's score, and adds it to today's sealed line if there is one.
  Future<void> recordTodayGame(int score) async {
    _settings.gameLog = '${dayKey(DateTime.now())}:$score';
    final e = today;
    if (e != null && e.gameScore == null) {
      e.gameScore = score;
      await _saveIndex();
    }
  }

  int get _gameReplaysToday {
    final log = _settings.gameAdLog;
    final today = dayKey(DateTime.now());
    if (log == null || !log.startsWith('$today:')) return 0;
    return int.tryParse(log.split(':').last) ?? 0;
  }

  bool get gameReplayLeftToday => _gameReplaysToday < kGameAdReplaysPerDay;

  /// Call when a video was watched for an extra go (before playing it).
  void useGameReplay() =>
      _settings.gameAdLog = '${dayKey(DateTime.now())}:${_gameReplaysToday + 1}';

  /// After an extra go: keeps the day's best score, on today's line too.
  Future<void> recordGameReplay(int score) async {
    final current = todayGame ?? -1;
    if (score <= current) return;
    _settings.gameLog = '${dayKey(DateTime.now())}:$score';
    final e = today;
    if (e != null) {
      e.gameScore = score;
      await _saveIndex();
    }
  }

  // ---------- watch an ad to open now ----------

  /// Memories old enough for an ad opening (and not already open).
  bool adEligible(Entry e) =>
      e.isOpenAt(TrustedClock.instance.now) != true &&
      DateTime.now().difference(e.createdAt).inDays >= kAdUnlockMinAgeDays;

  int get _adUnlocksToday {
    final log = _settings.adUnlockLog;
    final today = dayKey(DateTime.now());
    if (log == null || !log.startsWith('$today:')) return 0;
    return int.tryParse(log.split(':').last) ?? 0;
  }

  bool get adUnlockLeftToday => _adUnlocksToday < kAdUnlocksPerDay;

  /// Call only after a fully watched ad.
  Future<void> openWithAd(Entry e) async {
    e.openedWithAdAt = TrustedClock.instance.now ?? DateTime.now();
    e.breakRequestedAt = null;
    _settings.adUnlockLog = '${dayKey(DateTime.now())}:${_adUnlocksToday + 1}';
    await _saveIndex();
    Reminders.instance.refresh(_entries);
  }

  // ---------- test data ----------

  int get testEntryCount => _entries.where((e) => e.id.startsWith(TestData.idPrefix)).length;

  /// Adds made-up memories (text only). Returns how many were added.
  Future<int> addTestEntries() async {
    final added = TestData.generate(_entries.map((e) => e.day).toSet());
    _entries
      ..addAll(added)
      ..sort((a, b) => a.day.compareTo(b.day));
    await _saveIndex();
    Reminders.instance.refresh(_entries);
    WidgetSync.update();
    return added.length;
  }

  /// Removes only the made-up memories. Real ones are untouched.
  Future<int> removeTestEntries() async {
    final before = _entries.length;
    _entries.removeWhere((e) => e.id.startsWith(TestData.idPrefix));
    await _saveIndex();
    Reminders.instance.refresh(_entries);
    return before - _entries.length;
  }

  // ---------- stats ----------

  int get mediaCount => _entries.fold(0, (n, e) => n + e.mediaFiles.length);

  Future<Map<String, int>> storageBytes() async {
    final out = {'video': 0, 'photo': 0, 'audio': 0, 'text': 0};
    await for (final f in root.list(recursive: true)) {
      if (f is! File) continue;
      final len = await f.length();
      final name = f.path;
      if (name.contains('-video.')) {
        out['video'] = out['video']! + len;
      } else if (name.contains('-photo.')) {
        out['photo'] = out['photo']! + len;
      } else if (name.contains('-audio.')) {
        out['audio'] = out['audio']! + len;
      } else {
        out['text'] = out['text']! + len;
      }
    }
    return out;
  }

  int streak() {
    var n = 0;
    var d = DateTime.now();
    if (entryForDay(dayKey(d)) == null) d = d.subtract(const Duration(days: 1));
    while (entryForDay(dayKey(d)) != null) {
      n++;
      d = d.subtract(const Duration(days: 1));
    }
    return n;
  }

  // ---------- backup ----------

  Future<void> _queueBackup(Set<String> rels) async {
    if (_settings.backup != BackupProvider.googleDrive) return;
    _settings.pendingUploads = {..._settings.pendingUploads, ...rels};
    await syncBackup();
  }

  bool _syncing = false;

  /// Uploads anything waiting. Safe to call often.
  Future<void> syncBackup({bool force = false}) async {
    if (_syncing) return;
    if (_settings.backup != BackupProvider.googleDrive || !_settings.backupEnabled) return;
    if (!force && _settings.wifiOnly) {
      final conn = await Connectivity().checkConnectivity();
      if (!conn.contains(ConnectivityResult.wifi) && !conn.contains(ConnectivityResult.ethernet)) {
        return;
      }
    }
    _syncing = true;
    try {
      var pending = _settings.pendingUploads;
      if (!_settings.includeVideo) {
        pending = pending.where((p) => !p.contains('-video.')).toSet();
      }
      if (pending.isEmpty) return;
      final done = await DriveBackup.instance.upload(root, pending);
      _settings.pendingUploads = _settings.pendingUploads.difference(done);
      if (done.isNotEmpty) _settings.lastBackup = DateTime.now();
    } finally {
      _syncing = false;
    }
  }

  /// Queues every file (used when backup is first switched on).
  Future<void> backupEverything() async {
    final all = <String>{};
    await for (final f in root.list(recursive: true)) {
      if (f is File && !f.path.endsWith('.tmp')) {
        all.add(f.path.substring(root.path.length + 1));
      }
    }
    _settings.pendingUploads = all;
    await backupKey();
    await syncBackup(force: true);
  }

  /// New phone (or app reinstalled): downloads the backup and its key from
  /// the signed-in Google account, then opens the vault.
  Future<void> restoreFromDrive() async {
    await DriveBackup.instance.downloadAll(root);
    final keyFile = _file(driveKeyFile);
    if (!await keyFile.exists()) {
      throw StateError('No One Line a Day backup found in this Google account.');
    }
    await _crypto.importKey(await keyFile.readAsBytes());
    await keyFile.delete(); // the key lives in secure storage, never as a file
    await load();
  }

  // ---------- export & delete ----------

  /// Decrypts everything (sealed entries too) into a zip the user can keep.
  /// Only call after a fresh fingerprint check.
  Future<File> exportZip() async {
    final archive = Archive();
    final list = <Map<String, dynamic>>[];
    for (final e in _entries) {
      final item = <String, dynamic>{'day': e.day, 'text': e.text};
      final media = {'audio': e.audioFile, 'photo': e.photoFile, 'video': e.videoFile};
      for (final m in media.entries) {
        final rel = m.value;
        if (rel == null) continue;
        final bytes = await readMedia(rel);
        final name = 'media/${e.day}-${m.key}.${extOf(rel)}';
        archive.addFile(ArchiveFile(name, bytes.length, bytes));
        item[m.key] = name;
      }
      list.add(item);
    }
    final jsonBytes = utf8.encode(const JsonEncoder.withIndent('  ').convert(list));
    archive.addFile(ArchiveFile('entries.json', jsonBytes.length, jsonBytes));
    final text = StringBuffer();
    for (final e in _entries) {
      text.writeln('${e.day}  ${e.text}');
    }
    final txt = utf8.encode(text.toString());
    archive.addFile(ArchiveFile('all-lines.txt', txt.length, txt));

    final zip = ZipEncoder().encodeBytes(archive);
    final dir = await getTemporaryDirectory();
    final out = File('${dir.path}/one-line-a-day-export-${dayKey(DateTime.now())}.zip');
    await out.writeAsBytes(zip, flush: true);
    return out;
  }

  /// Permanently deletes the vault on this phone and in the backup.
  Future<void> deleteEverything() async {
    await Reminders.instance.cancelAll();
    await WidgetSync.clear();
    if (_settings.backup == BackupProvider.googleDrive) {
      await DriveBackup.instance.deleteAll();
      await DriveBackup.instance.disconnect();
    }
    if (await root.exists()) await root.delete(recursive: true);
    await _crypto.forgetDeviceKey();
    await _settings.clearAll();
    _entries = [];
    await init();
  }
}
