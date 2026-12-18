import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../main.dart';
import '../game/memory_game.dart';
import '../models/entry.dart';
import '../seal_widgets.dart';
import '../services/ads.dart';
import '../services/screen_guard.dart';
import '../services/auth.dart';
import '../services/settings.dart';
import '../services/vault_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'catch_up_screen.dart';
import 'game_screen.dart';
import 'reveal_screen.dart';
import 'settings_screen.dart';
import 'vault_screen.dart';

const _maxChars = 120;

/// A gentle nudge in the empty box, a different one each day.
const _prompts = [
  'What made you smile today?',
  'One thing you want to remember…',
  'Who did you think about today?',
  'What surprised you?',
  'Something you learned today…',
  'How did today feel, in one line?',
  'What are you grateful for tonight?',
  'The best moment of today was…',
  'Something small that mattered…',
  'What would you tell yourself a year from now?',
  'Where were you, and who with?',
  'What did you hear, see or taste today?',
];
const _maxClip = Duration(seconds: 10);

class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  final _vault = VaultService.instance;
  final _text = TextEditingController();
  final _recorder = AudioRecorder();
  final _player = AudioPlayer();
  final _picker = ImagePicker();

  File? _audio, _photo, _video;
  bool _recording = false;
  bool _playing = false;
  int _recSeconds = 0;
  Timer? _recTimer;
  bool _sealing = false;
  bool _remind = true;

  @override
  void initState() {
    super.initState();
    ScreenGuard.apply();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeTwoStepTip());
    _text.addListener(() => setState(() {}));
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playing = false);
    });
  }

  @override
  void dispose() {
    _recTimer?.cancel();
    _recorder.dispose();
    _player.dispose();
    _text.dispose();
    // throw away any unsealed temp media
    for (final f in [_audio, _photo, _video]) {
      f?.delete().ignore();
    }
    super.dispose();
  }

  /// Once, for Google Drive users: the Google account can restore the vault.
  Future<void> _maybeTwoStepTip() async {
    final s = Settings.instance;
    if (s.backup != BackupProvider.googleDrive || s.twoStepTipShown || !mounted) return;
    s.twoStepTipShown = true;
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: C.card,
        icon: const Icon(Icons.shield_outlined, color: C.accent),
        title: const Text('Protect your backup'),
        content: const Text(
            'Your Google account can restore your vault on a new phone, so keep it secure. '
            'Turn on 2-Step Verification in Google Account › Security.',
            style: body),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Got it'))],
      ),
    );
  }

  // ---------- voice ----------

  Future<void> _toggleRecord() async {
    if (_recording) return _stopRecord();
    if (!await _recorder.hasPermission()) {
      if (mounted) toast(context, 'Allow microphone access to record a voice note.');
      return;
    }
    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/voice-${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000),
        path: path);
    setState(() {
      _recording = true;
      _recSeconds = 0;
    });
    _recTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      setState(() => _recSeconds++);
      if (_recSeconds >= _maxClip.inSeconds) _stopRecord();
    });
  }

  Future<void> _stopRecord() async {
    _recTimer?.cancel();
    final path = await _recorder.stop();
    if (!mounted) return;
    setState(() {
      _recording = false;
      if (path != null) {
        _audio?.delete().ignore();
        _audio = File(path);
      }
    });
  }

  Future<void> _playAudio() async {
    final a = _audio;
    if (a == null) return;
    if (_playing) {
      await _player.stop();
      setState(() => _playing = false);
    } else {
      await _player.play(DeviceFileSource(a.path));
      setState(() => _playing = true);
    }
  }

  // ---------- photo & video ----------

  Future<void> _pickPhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: C.card,
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(context, ImageSource.camera)),
          ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(context, ImageSource.gallery)),
        ]),
      ),
    );
    if (source == null) return;
    final x = await AppLockGuard.run(
        () => _picker.pickImage(source: source, maxWidth: 1600, imageQuality: 80));
    if (x != null && mounted) setState(() => _photo = File(x.path));
  }

  Future<void> _pickVideo() async {
    final x = await AppLockGuard.run(
        () => _picker.pickVideo(source: ImageSource.camera, maxDuration: _maxClip));
    if (x != null && mounted) setState(() => _video = File(x.path));
  }

  // ---------- today's game ----------

  Future<void> _playGame() async {
    final score = await push<int>(context, GameScreen(day: dayKey(DateTime.now())));
    if (score == null) return;
    await _vault.recordTodayGame(score);
    if (mounted) setState(() {});
  }

  bool _loadingAd = false;

  /// Extra go: watch a video first (once a day).
  Future<void> _playAgain() async {
    setState(() => _loadingAd = true);
    final outcome = await Ads.watch();
    if (mounted) setState(() => _loadingAd = false);
    if (!mounted) return;
    if (outcome == AdOutcome.closedEarly) {
      toast(context, 'The video was closed early, so no extra go this time.');
      return;
    }
    if (outcome == AdOutcome.unavailable) {
      toast(context, 'No video available right now. Try again later.');
      return;
    }
    _vault.useGameReplay();
    final best = _vault.todayGame;
    final score = await push<int>(
        context, GameScreen(day: dayKey(DateTime.now()), previousScore: best, bonus: true));
    if (score != null) await _vault.recordGameReplay(score);
    if (mounted) setState(() {});
  }

  // ---------- seal ----------

  bool get _canSeal =>
      !_recording && (_text.text.trim().isNotEmpty || _audio != null || _photo != null || _video != null);

  /// First time: a pop-up explains sealing. After that: press and hold.
  Future<void> _seal({bool held = false}) async {
    final now = DateTime.now();
    final opens = DateFormat('d MMMM y').format(DateTime(now.year + 1, now.month, now.day));
    if (Settings.instance.sealedOnce && !held) {
      toast(context, 'Press and hold to seal.');
      return;
    }
    final go = held ? true : await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: C.card,
        title: const Text('Seal today?'),
        content: Text("You won't be able to read or change it until $opens."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Not yet')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Seal it')),
        ],
      ),
    );
    if (go != true) return;
    setState(() => _sealing = true);
    try {
      await _player.stop();
      final game = _vault.todayGame;
      await _vault.seal(
          text: _text.text,
          audio: _audio,
          photo: _photo,
          video: _video,
          remind: _remind,
          gameScore: game != null && game >= 0 ? game : null);
      _audio = _photo = _video = null;
      _text.clear();
      Settings.instance.sealedOnce = true;
      FocusManager.instance.primaryFocus?.unfocus();
      if (mounted) {
        setState(() => _sealing = false);
        await showSealAnimation(context, 'Opens on $opens');
      }
    } catch (e) {
      if (mounted) toast(context, "Couldn't seal: $e");
    } finally {
      if (mounted) setState(() => _sealing = false);
    }
  }

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final sealed = _vault.today;
    final unlocked = _vault.unlockedToday();

    return AppPage(
      gap: 22,
      children: [
        if (kQuickSealForTesting)
          const Pill('QUICK TEST BUILD · memories open 2 minutes after sealing'),
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(DateFormat('EEEE').format(now).toUpperCase(), style: label),
              const SizedBox(height: 4),
              Text(DateFormat('d MMMM').format(now), style: heading(28)),
            ]),
          ),
          RoundIconButton(Icons.calendar_month_outlined,
              tooltip: 'Your vault',
              onPressed: () => push(context, const VaultScreen()).then((_) => setState(() {}))),
          const SizedBox(width: 10),
          RoundIconButton(Icons.settings_outlined,
              tooltip: 'Settings',
              onPressed: () => push(context, const SettingsScreen()).then((_) => setState(() {}))),
        ]),
        if (unlocked.isNotEmpty) _UnlockedBanner(entry: unlocked.first),
        if (_vault.backupProblem != null)
          CardBox(
            color: const Color(0xFF2A1C1C),
            border: const Color(0xFF5A2A2A),
            onTap: () => push(context, const SettingsScreen()).then((_) => setState(() {})),
            child: Row(children: [
              const Icon(Icons.cloud_off_outlined, color: C.danger),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Backup needs attention',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(_vault.backupProblem!, style: small),
                ]),
              ),
              const Icon(Icons.chevron_right, color: C.muted),
            ]),
          ),
        if (_vault.canCatchUpYesterday)
          CardBox(
            color: C.warmCard,
            border: C.warmLine,
            onTap: () => push<bool>(context, const CatchUpScreen()).then((_) => setState(() {})),
            child: Row(children: [
              const Icon(Icons.history, color: C.accent),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Missed yesterday?',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(
                      'Add a line for ${DateFormat('d MMMM').format(_vault.yesterday)} until midnight.',
                      style: small),
                ]),
              ),
              const Icon(Icons.chevron_right, color: C.muted),
            ]),
          ),
        if (sealed != null) _SealedToday(entry: sealed, streak: _vault.streak()) else ..._capture(),
        if (sealed != null)
          _GameCard(
          state: _vault.todayGame,
          sealed: sealed != null,
          onPlay: _playGame,
          onSkip: () => setState(_vault.skipTodayGame),
          onPlayAgain: _vault.gameReplayLeftToday ? _playAgain : null,
          loadingAd: _loadingAd,
        ),
      ],
      bottom: sealed != null
          ? []
          : [
              _RemindSwitch(
                value: _remind,
                date: DateTime(now.year + 1, now.month, now.day),
                onChanged: (v) => setState(() => _remind = v),
              ),
              PrimaryButton(
                '${Settings.instance.sealedOnce ? 'Hold to seal' : 'Seal'} until '
                '${DateFormat('d MMM y').format(DateTime(now.year + 1, now.month, now.day))}',
                icon: Icons.lock_clock,
                busy: _sealing,
                onPressed: _canSeal ? _seal : null,
                onLongPress: _canSeal && Settings.instance.sealedOnce ? () => _seal(held: true) : null,
              ),
              _BackupNote(),
            ],
    );
  }

  List<Widget> _capture() => [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('How was today, in one line?',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w500, color: C.soft)),
          const SizedBox(height: 12),
          TextField(
            controller: _text,
            autofocus: true,
            maxLength: _maxChars,
            minLines: 3,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            style: heading(21, weight: FontWeight.w500),
            decoration: InputDecoration(
              hintText: _prompts[DateTime.now().difference(DateTime(2026)).inDays.abs() % _prompts.length],
              hintStyle: const TextStyle(color: C.faint),
              filled: true,
              fillColor: C.card,
              contentPadding: const EdgeInsets.all(20),
              counterStyle: small,
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: const BorderSide(color: C.line)),
              enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: const BorderSide(color: C.line)),
              focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: const BorderSide(color: C.accent)),
            ),
          ),
        ]),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Add something to it (optional)', style: TextStyle(fontSize: 15, color: C.muted)),
          const SizedBox(height: 12),
          Row(children: [
            _MediaButton(
              icon: _recording ? Icons.stop : Icons.mic_none,
              label: _recording ? 'Stop' : 'Voice',
              on: _audio != null || _recording,
              onTap: _toggleRecord,
            ),
            const SizedBox(width: 10),
            _MediaButton(
                icon: Icons.image_outlined, label: 'Photo', on: _photo != null, onTap: _pickPhoto),
            const SizedBox(width: 10),
            _MediaButton(
                icon: Icons.videocam_outlined, label: 'Video', on: _video != null, onTap: _pickVideo),
          ]),
        ]),
        if (_recording)
          _MediaRow(
            icon: Icons.fiber_manual_record,
            iconColor: C.danger,
            text: 'Recording… 0:${_recSeconds.toString().padLeft(2, '0')} / 0:10',
          ),
        if (_audio != null && !_recording)
          _MediaRow(
            icon: _playing ? Icons.stop_circle_outlined : Icons.play_circle_outline,
            text: 'Voice note',
            onTap: _playAudio,
            onRemove: () => setState(() {
              _audio?.delete().ignore();
              _audio = null;
            }),
          ),
        if (_photo != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(children: [
              Image.file(_photo!, height: 180, width: double.infinity, fit: BoxFit.cover),
              Positioned(
                right: 8,
                top: 8,
                child: RoundIconButton(Icons.close,
                    tooltip: 'Remove photo', onPressed: () => setState(() => _photo = null)),
              ),
            ]),
          ),
        if (_video != null)
          _MediaRow(
              icon: Icons.videocam_outlined,
              text: 'Video clip added',
              onRemove: () => setState(() => _video = null)),
      ];
}

/// Optional daily game: play or skip. The score is sealed with today's line.
class _GameCard extends StatelessWidget {
  final int? state; // null = not played, -1 = skipped, else score
  final bool sealed;
  final VoidCallback onPlay;
  final VoidCallback onSkip;
  final VoidCallback? onPlayAgain; // null when today's extra go is used
  final bool loadingAd;
  const _GameCard({
    required this.state,
    required this.sealed,
    required this.onPlay,
    required this.onSkip,
    required this.onPlayAgain,
    required this.loadingAd,
  });

  @override
  Widget build(BuildContext context) {
    final s = state;
    if (s != null && s >= 0) {
      return CardBox(
        padding: const EdgeInsets.fromLTRB(18, 14, 10, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.grid_view_rounded, color: C.accent),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                "Today's game: you remembered ${MemoryGame.describe(s)}. "
                '${sealed ? 'Sealed with today\'s line.' : 'It will be sealed with your line.'}',
                style: const TextStyle(color: C.soft, height: 1.4),
              ),
            ),
          ]),
          Align(
            alignment: Alignment.centerRight,
            child: onPlayAgain == null
                ? const Padding(
                    padding: EdgeInsets.fromLTRB(0, 10, 8, 6),
                    child: Text('One more go tomorrow', style: small),
                  )
                : TextButton.icon(
                    onPressed: loadingAd ? null : onPlayAgain,
                    icon: const Icon(Icons.play_circle_outline),
                    label: Text(loadingAd ? 'Loading video…' : 'Play again: watch a short video'),
                  ),
          ),
        ]),
      );
    }
    if (s == -1) {
      return Row(children: [
        const Expanded(child: Text("You skipped today's game.", style: small)),
        TextButton(onPressed: onPlay, child: const Text('Play anyway')),
      ]);
    }
    return CardBox(
      padding: const EdgeInsets.fromLTRB(18, 14, 10, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [
          Icon(Icons.grid_view_rounded, color: C.accent),
          SizedBox(width: 12),
          Expanded(
            child: Text("Today's game · optional",
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          ),
        ]),
        const SizedBox(height: 6),
        const Text('Memory tiles, about 30 seconds. Your score is sealed with today\'s line, '
            'so next year you can try to beat it.',
            style: TextStyle(fontSize: 13, color: C.muted, height: 1.45)),
        const SizedBox(height: 6),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TextButton(onPressed: onSkip, child: const Text('Skip', style: TextStyle(color: C.soft))),
          const SizedBox(width: 4),
          FilledButton(
            onPressed: onPlay,
            style: FilledButton.styleFrom(backgroundColor: C.accent, foregroundColor: C.onAccent),
            child: const Text('Play'),
          ),
        ]),
      ]),
    );
  }
}

class _RemindSwitch extends StatelessWidget {
  final bool value;
  final DateTime date;
  final ValueChanged<bool> onChanged;
  const _RemindSwitch({required this.value, required this.date, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final s = Settings.instance;
    final time = TimeOfDay(hour: s.unlockAlertHour, minute: s.unlockAlertMinute).format(context);
    return Material(
      color: C.card,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16), side: const BorderSide(color: C.line)),
      child: SwitchListTile(
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14),
        secondary: Icon(value ? Icons.notifications_active_outlined : Icons.notifications_off_outlined,
            color: value ? C.accent : C.muted),
        title: Text('Remind me on ${DateFormat('d MMM y').format(date)}',
            style: const TextStyle(fontSize: 15)),
        subtitle: Text(value ? 'At $time. It won\'t show what you wrote.' : 'It will open quietly',
            style: small),
        value: value,
        activeThumbColor: C.onAccent,
        activeTrackColor: C.accent,
        onChanged: onChanged,
      ),
    );
  }
}

class _MediaButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback onTap;
  const _MediaButton({required this.icon, required this.label, required this.on, required this.onTap});

  @override
  Widget build(BuildContext context) => Expanded(
        child: Semantics(
          button: true,
          selected: on,
          child: CardBox(
            onTap: onTap,
            padding: const EdgeInsets.symmetric(vertical: 16),
            color: on ? const Color(0xFF2A2518) : C.card,
            border: on ? C.accent : C.line,
            child: Column(children: [
              Icon(icon, size: 22),
              const SizedBox(height: 8),
              Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
            ]),
          ),
        ),
      );
}

class _MediaRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String text;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;
  const _MediaRow(
      {required this.icon, required this.text, this.iconColor = C.accent, this.onTap, this.onRemove});

  @override
  Widget build(BuildContext context) => CardBox(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(children: [
          Icon(icon, color: iconColor),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: const TextStyle(color: C.soft))),
          if (onRemove != null)
            IconButton(
                tooltip: 'Remove', onPressed: onRemove, icon: const Icon(Icons.close, color: C.muted)),
        ]),
      );
}

class _SealedToday extends StatelessWidget {
  final Entry entry;
  final int streak;
  const _SealedToday({required this.entry, required this.streak});

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      CardBox(
        padding: const EdgeInsets.all(24),
        child: Column(children: [
          const Icon(Icons.lock_clock, color: C.accent, size: 36),
          const SizedBox(height: 14),
          Text("Today's line is sealed", style: heading(22)),
          const SizedBox(height: 8),
          Text('It opens on ${DateFormat('d MMMM y').format(entry.unlockAt)}.',
              textAlign: TextAlign.center, style: body),
          const SizedBox(height: 16),
          Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
            if (entry.text.isNotEmpty) const Pill('1 line'),
            if (entry.audioFile != null) const Pill('Voice note'),
            if (entry.photoFile != null) const Pill('Photo'),
            if (entry.videoFile != null) const Pill('Video'),
          ]),
        ]),
      ),
      const SizedBox(height: 16),
      Text(streak == 1 ? 'Your first day. See you tomorrow.' : '$streak days with you. See you tomorrow.',
          style: small),
    ]);
  }
}

class _UnlockedBanner extends StatelessWidget {
  final Entry entry;
  const _UnlockedBanner({required this.entry});

  @override
  Widget build(BuildContext context) => Material(
        color: C.accent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => push(context, RevealScreen(entry: entry)),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(children: [
              const CircleAvatar(
                  radius: 24,
                  backgroundColor: C.onAccent,
                  child: Icon(Icons.lock_open, color: C.accent)),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('A memory unlocked today',
                      style: TextStyle(
                          color: C.onAccent, fontSize: 17, fontWeight: FontWeight.w600)),
                  Text('Sealed on ${DateFormat('d MMM y').format(entry.date)} · Tap to open',
                      style: const TextStyle(color: Color(0xFF3D3015), fontSize: 14)),
                ]),
              ),
              const Icon(Icons.chevron_right, color: C.onAccent),
            ]),
          ),
        ),
      );
}

class _BackupNote extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final s = Settings.instance;
    final drive = s.backup == BackupProvider.googleDrive && s.backupEnabled;
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      Icon(drive ? Icons.cloud_done_outlined : Icons.smartphone, size: 14, color: C.muted),
      const SizedBox(width: 6),
      Text(drive ? 'Encrypted and backed up to your Google Drive' : 'Encrypted, on this phone only',
          style: small),
    ]);
  }
}
