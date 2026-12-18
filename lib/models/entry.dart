/// Quick-test builds only: memories open 2 minutes after sealing and
/// "break the seal" waits 1 minute instead of 24 hours. Switched on with
/// `flutter build apk --dart-define=QUICK_SEAL=true` (GitHub builds a
/// separate "quick test" APK this way). Normal builds are never affected.
const bool kQuickSealForTesting = bool.fromEnvironment('QUICK_SEAL');

/// One day's sealed memory. Stored only inside the encrypted index.
class Entry {
  final String id;
  final DateTime createdAt; // phone's local time when sealed
  final String day; // yyyy-MM-dd, the day it belongs to
  final String text;
  final String? audioFile;
  final String? photoFile;
  final String? videoFile;
  final bool remind; // notify on the day it opens
  int? gameScore; // memory tiles that day (null = not played)
  final bool writtenLate; // added the next day via "Missed yesterday?"
  DateTime? breakRequestedAt; // verified time when "break the seal" started
  DateTime? openedWithAdAt;
  DateTime? openedEarlyAt;
  DateTime? firstOpenedAt;

  Entry({
    required this.id,
    required this.createdAt,
    required this.day,
    required this.text,
    this.audioFile,
    this.photoFile,
    this.videoFile,
    this.remind = true,
    this.gameScore,
    this.writtenLate = false,
    this.breakRequestedAt,
    this.openedWithAdAt,
    this.openedEarlyAt,
    this.firstOpenedAt,
  });

  DateTime get date => DateTime.parse(day);

  /// Same calendar day next year (29 Feb rolls to 1 Mar).
  DateTime get unlockAt => kQuickSealForTesting
      ? createdAt.add(const Duration(minutes: 2))
      : DateTime(date.year + 1, date.month, date.day);

  static const breakWait =
      kQuickSealForTesting ? Duration(minutes: 1) : Duration(hours: 24);

  DateTime? get breakReadyAt => breakRequestedAt?.add(breakWait);

  bool get openedEarly => openedEarlyAt != null || openedWithAdAt != null;

  /// [now] must be verified time. Null means "can't tell yet".
  bool? isOpenAt(DateTime? now) {
    if (openedEarlyAt != null || openedWithAdAt != null) return true;
    if (now == null) return null;
    if (!now.isBefore(unlockAt)) return true;
    final ready = breakReadyAt;
    return ready != null && !now.isBefore(ready);
  }

  List<String> get mediaFiles =>
      [audioFile, photoFile, videoFile].whereType<String>().toList();

  Map<String, dynamic> toJson() => {
        'id': id,
        'createdAt': createdAt.toIso8601String(),
        'day': day,
        'text': text,
        'audio': audioFile,
        'photo': photoFile,
        'video': videoFile,
        'remind': remind,
        'game': gameScore,
        'late': writtenLate,
        'openedWithAdAt': openedWithAdAt?.toIso8601String(),
        'breakRequestedAt': breakRequestedAt?.toIso8601String(),
        'openedEarlyAt': openedEarlyAt?.toIso8601String(),
        'firstOpenedAt': firstOpenedAt?.toIso8601String(),
      };

  static DateTime? _d(Object? v) => v == null ? null : DateTime.parse(v as String);

  factory Entry.fromJson(Map<String, dynamic> j) => Entry(
        id: j['id'] as String,
        createdAt: DateTime.parse(j['createdAt'] as String),
        day: j['day'] as String,
        text: j['text'] as String? ?? '',
        audioFile: j['audio'] as String?,
        photoFile: j['photo'] as String?,
        videoFile: j['video'] as String?,
        remind: j['remind'] as bool? ?? true,
        gameScore: j['game'] as int?,
        writtenLate: j['late'] as bool? ?? false,
        openedWithAdAt: _d(j['openedWithAdAt']),
        breakRequestedAt: _d(j['breakRequestedAt']),
        openedEarlyAt: _d(j['openedEarlyAt']),
        firstOpenedAt: _d(j['firstOpenedAt']),
      );
}

String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
