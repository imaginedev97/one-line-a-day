import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:video_player/video_player.dart';

import '../game/memory_game.dart';
import '../models/entry.dart';
import '../seal_widgets.dart';
import '../services/trusted_clock.dart';
import '../services/vault_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'game_screen.dart';

class RevealScreen extends StatefulWidget {
  final Entry entry;
  const RevealScreen({super.key, required this.entry});

  @override
  State<RevealScreen> createState() => _RevealScreenState();
}

class _RevealScreenState extends State<RevealScreen> {
  final _vault = VaultService.instance;
  final _player = AudioPlayer();
  final _temps = <File>[];
  Uint8List? _photo;
  VideoPlayerController? _videoCtrl;
  File? _audioFile;
  bool _playing = false;
  bool _allowed = false;

  Entry get e => widget.entry;

  @override
  void initState() {
    super.initState();
    _allowed = e.isOpenAt(TrustedClock.instance.now) == true;
    if (_allowed) _load();
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playing = false);
    });
  }

  Future<void> _load() async {
    await _vault.markOpened(e);
    if (e.photoFile != null) {
      final bytes = await _vault.readMedia(e.photoFile!);
      if (mounted) setState(() => _photo = bytes);
    }
    if (e.audioFile != null) {
      final f = await _vault.mediaToTempFile(e.audioFile!);
      _temps.add(f);
      if (mounted) setState(() => _audioFile = f);
    }
    if (e.videoFile != null) {
      final f = await _vault.mediaToTempFile(e.videoFile!);
      _temps.add(f);
      final c = VideoPlayerController.file(f);
      await c.initialize();
      c.addListener(() {
        if (mounted) setState(() {});
      });
      if (mounted) setState(() => _videoCtrl = c);
    }
  }

  @override
  void dispose() {
    _player.dispose();
    _videoCtrl?.dispose();
    for (final f in _temps) {
      f.delete().ignore(); // never leave decrypted copies behind
    }
    super.dispose();
  }

  Future<void> _toggleAudio() async {
    if (_audioFile == null) return;
    if (_playing) {
      await _player.stop();
    } else {
      await _player.play(DeviceFileSource(_audioFile!.path));
    }
    setState(() => _playing = !_playing);
  }

  String _ago() {
    final years = DateTime.now().year - e.date.year;
    if (years <= 0) return 'Opened early';
    return years == 1 ? 'One year ago today' : '$years years ago today';
  }

  /// Other open memories from the same calendar day in other years.
  List<Entry> _otherYears() {
    final now = TrustedClock.instance.now;
    return _vault.entries
        .where((x) =>
            x.id != e.id &&
            x.date.month == e.date.month &&
            x.date.day == e.date.day &&
            x.isOpenAt(now) == true)
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
  }

  String _insight() {
    final all = _vault.entries;
    final since = all.where((x) => x.date.isAfter(e.date)).length;
    return since == 0
        ? 'This is where it all started.'
        : "You've sealed $since ${since == 1 ? 'line' : 'lines'} since this day.";
  }

  @override
  Widget build(BuildContext context) {
    if (!_allowed) {
      return const AppPage(children: [
        TopBar(''),
        Text('Still sealed', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
        Text('This memory is not ready to open yet.', style: body),
      ]);
    }
    return AppPage(
      gap: 20,
      children: [
        TopBar(e.openedEarly ? 'Opened early' : 'Unsealed', backIcon: Icons.close),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(e.openedEarly ? 'Opened early. You wrote…' : '${_ago()}, you wrote…',
              style: const TextStyle(fontSize: 15, color: C.muted)),
          const SizedBox(height: 6),
          Text(DateFormat('d MMMM y').format(e.date), style: heading(28)),
          if (e.writtenLate) ...[
            const SizedBox(height: 8),
            const Pill('Written the next day'),
          ],
        ]),
        CardBox(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (e.text.isNotEmpty)
              UnsealedText(
                text: '“${e.text}”',
                style: const TextStyle(
                  fontFamily: 'serif',
                  fontStyle: FontStyle.italic,
                  fontSize: 25,
                  height: 1.4,
                  color: Color(0xFFF3EBDD),
                ),
              ),
            if (_photo != null) ...[
              const SizedBox(height: 18),
              ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.memory(_photo!, width: double.infinity, fit: BoxFit.cover)),
            ],
            if (_videoCtrl != null) ...[
              const SizedBox(height: 18),
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: AspectRatio(
                  aspectRatio: _videoCtrl!.value.aspectRatio,
                  child: GestureDetector(
                    onTap: () async {
                      final c = _videoCtrl!;
                      if (c.value.isPlaying) {
                        await c.pause();
                      } else {
                        await c.play();
                      }
                      if (mounted) setState(() {});
                    },
                    child: Stack(alignment: Alignment.center, children: [
                      VideoPlayer(_videoCtrl!),
                      if (!_videoCtrl!.value.isPlaying)
                        const CircleAvatar(
                            radius: 26,
                            backgroundColor: Color(0x99000000),
                            child: Icon(Icons.play_arrow, color: Colors.white)),
                    ]),
                  ),
                ),
              ),
            ],
            if (_audioFile != null) ...[
              const SizedBox(height: 18),
              Material(
                color: C.bg,
                borderRadius: BorderRadius.circular(16),
                child: ListTile(
                  onTap: _toggleAudio,
                  leading: CircleAvatar(
                    backgroundColor: C.accent,
                    child: Icon(_playing ? Icons.stop : Icons.play_arrow, color: C.onAccent),
                  ),
                  title: const Text('Voice note', style: TextStyle(color: C.soft)),
                  subtitle: const Text('Up to 10 seconds', style: small),
                ),
              ),
            ],
          ]),
        ),
        if (e.gameScore != null)
          CardBox(
            child: Row(children: [
              const Icon(Icons.grid_view_rounded, color: C.accent),
              const SizedBox(width: 14),
              Expanded(
                child: Text('That day you remembered ${MemoryGame.describe(e.gameScore!)}.',
                    style: const TextStyle(color: C.soft, height: 1.4)),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) =>
                        GameScreen(day: e.day, previousScore: e.gameScore, replay: true))),
                child: const Text('Beat it?'),
              ),
            ]),
          ),
        CardBox(
          color: C.warmCard,
          border: C.warmLine,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.lightbulb_outline, color: C.accent),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Your year in a line',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(_insight(), style: const TextStyle(fontSize: 14, color: C.soft, height: 1.5)),
              ]),
            ),
          ]),
        ),
        if (_otherYears().isNotEmpty) ...[
          Text('THIS DAY IN OTHER YEARS', style: label),
          for (final o in _otherYears())
            CardBox(
              onTap: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => RevealScreen(entry: o))),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(
                  width: 52,
                  child: Text('${o.date.year}',
                      style: heading(17, weight: FontWeight.w600, color: C.accent)),
                ),
                Expanded(
                  child: Text(o.text.isEmpty ? '(voice, photo or video only)' : o.text,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: C.soft, height: 1.45)),
                ),
                const Icon(Icons.chevron_right, color: C.muted),
              ]),
            ),
        ],
      ],
    );
  }
}
