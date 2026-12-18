import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../game/memory_game.dart';
import '../theme.dart';
import '../widgets.dart';

/// Memory tiles. Pops with the score (longest pattern repeated), or null if
/// the player leaves before starting.
///
/// [day] picks the pattern (today, or an old day replayed from a reveal).
/// [previousScore] is shown for comparison when replaying.
class GameScreen extends StatefulWidget {
  final String day;
  final int? previousScore;
  final bool replay; // an old day's game from a reveal: nothing is saved
  final bool bonus; // today's extra go, unlocked by a video
  const GameScreen(
      {super.key, required this.day, this.previousScore, this.replay = false, this.bonus = false});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

enum _Phase { intro, showing, input, between, over }

class _GameScreenState extends State<GameScreen> {
  late final List<int> _seq =
      widget.bonus ? MemoryGame.extraSequence(widget.day) : MemoryGame.dailySequence(widget.day);
  _Phase _phase = _Phase.intro;
  int _length = MemoryGame.startLength;
  int _best = 0; // longest pattern repeated correctly
  int _inputPos = 0;
  int? _lit; // tile currently glowing
  int? _wrong; // tile tapped wrongly
  bool _cancelled = false;

  bool get _started => _phase != _Phase.intro;
  bool get _finished => _phase == _Phase.over;

  @override
  void dispose() {
    _cancelled = true;
    super.dispose();
  }

  Future<void> _wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

  Future<void> _start() async {
    setState(() => _phase = _Phase.showing);
    await _playRound();
  }

  Future<void> _playRound() async {
    setState(() {
      _phase = _Phase.showing;
      _inputPos = 0;
    });
    await _wait(600);
    for (var i = 0; i < _length; i++) {
      if (_cancelled) return;
      setState(() => _lit = _seq[i]);
      await _wait(480);
      if (_cancelled) return;
      setState(() => _lit = null);
      await _wait(180);
    }
    if (!_cancelled) setState(() => _phase = _Phase.input);
  }

  Future<void> _tap(int tile) async {
    if (_phase != _Phase.input) return;
    if (tile != _seq[_inputPos]) {
      HapticFeedback.heavyImpact();
      setState(() {
        _wrong = tile;
        _phase = _Phase.over;
      });
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _lit = tile);
    await _wait(150);
    if (_cancelled) return;
    setState(() {
      _lit = null;
      _inputPos++;
    });
    if (_inputPos == _length) {
      _best = _length;
      if (_length >= MemoryGame.maxLength) {
        setState(() => _phase = _Phase.over);
        return;
      }
      setState(() {
        _phase = _Phase.between;
        _length++;
      });
      await _wait(700);
      if (!_cancelled) await _playRound();
    }
  }

  Future<bool> _confirmQuit() async {
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: C.card,
        title: const Text('Stop playing?'),
        content: Text(widget.replay
            ? 'This replay won\'t be saved.'
            : widget.bonus
                ? 'Your best score today stays sealed. This go counts only if it beats it.'
                : 'Your score so far (${MemoryGame.describe(_best)}) will be sealed with today\'s line. '
                    'There\'s one go per day.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep playing')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Stop')),
        ],
      ),
    );
    return go == true;
  }

  String get _status => switch (_phase) {
        _Phase.intro => '',
        _Phase.showing => 'Watch…',
        _Phase.input => 'Your turn: ${_inputPos + 1} of $_length',
        _Phase.between => 'Nice! One more tile…',
        _Phase.over => _wrong == null ? 'Perfect game!' : 'Not that one.',
      };

  @override
  Widget build(BuildContext context) {
    final dateLabel = DateFormat('d MMMM y').format(DateTime.parse(widget.day));
    return PopScope(
      canPop: !_started || _finished,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final quit = await _confirmQuit();
        if (!quit || !context.mounted) return;
        _cancelled = true;
        Navigator.of(context).pop(widget.replay ? null : _best);
      },
      child: AppPage(
        gap: 18,
        children: [
          TopBar(widget.replay ? 'Replay: $dateLabel' : "Today's game", backIcon: Icons.close),
          Text('Memory tiles', style: heading(28)),
          if (_phase == _Phase.intro) ...[
            Text(
                widget.bonus
                    ? 'Your extra go for today, with a fresh pattern. If you beat your earlier score, '
                        'the new best is sealed with today\'s line.'
                    : 'Watch the tiles light up, then tap them in the same order. Each round adds one '
                        'more tile. One go per day: your score is sealed with today\'s line.',
                style: body),
            if (widget.previousScore != null && widget.bonus)
              CardBox(
                color: C.warmCard,
                border: C.warmLine,
                child: Text(
                    'Earlier today you remembered ${MemoryGame.describe(widget.previousScore!)}. '
                    'Can you beat it?',
                    style: const TextStyle(color: C.soft, height: 1.45)),
              )
            else if (widget.previousScore != null)
              CardBox(
                color: C.warmCard,
                border: C.warmLine,
                child: Text(
                    'On $dateLabel you remembered ${MemoryGame.describe(widget.previousScore!)}. '
                    'Can you beat it?',
                    style: const TextStyle(color: C.soft, height: 1.45)),
              ),
          ] else
            Row(children: [
              Expanded(
                child: Text(_status,
                    style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: _wrong != null ? C.danger : C.text)),
              ),
              Text('Best ${MemoryGame.describe(_best)}', style: small),
            ]),
          AspectRatio(
            aspectRatio: 1,
            child: GridView.count(
              crossAxisCount: 3,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (var i = 0; i < MemoryGame.gridSize; i++) _tile(i),
              ],
            ),
          ),
          if (_phase == _Phase.over) _result(),
        ],
        bottom: [
          if (_phase == _Phase.intro)
            PrimaryButton(widget.replay ? 'Play again' : 'Start', icon: Icons.play_arrow, onPressed: _start)
          else if (_phase == _Phase.over)
            PrimaryButton(widget.replay ? 'Done' : 'Seal my score',
                icon: widget.replay ? null : Icons.lock_outline,
                onPressed: () => Navigator.of(context).pop(widget.replay ? null : _best)),
        ],
      ),
    );
  }

  Widget _tile(int i) {
    final lit = _lit == i;
    final wrong = _wrong == i;
    final active = _phase == _Phase.input;
    return Semantics(
      button: true,
      label: 'Tile ${i + 1}',
      child: Material(
        color: wrong
            ? const Color(0xFF5A2A2A)
            : lit
                ? C.accent
                : C.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: lit ? C.accent : (active ? C.line2 : C.line), width: 1.5),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: active ? () => _tap(i) : null,
        ),
      ),
    );
  }

  Widget _result() {
    final prev = widget.previousScore;
    String line;
    if (prev == null) {
      line = 'You remembered ${MemoryGame.describe(_best)}.';
    } else if (widget.bonus) {
      line = _best > prev
          ? 'New best: ${MemoryGame.describe(_best)}! It replaces ${MemoryGame.describe(prev)}.'
          : 'You remembered ${MemoryGame.describe(_best)}. Your best today stays ${MemoryGame.describe(prev)}.';
    } else if (_best > prev) {
      line = 'You remembered ${MemoryGame.describe(_best)}. That beats ${MemoryGame.describe(prev)} on that day!';
    } else if (_best == prev) {
      line = 'You remembered ${MemoryGame.describe(_best)}. Exactly the same as that day.';
    } else {
      line = 'You remembered ${MemoryGame.describe(_best)}. That day you managed ${MemoryGame.describe(prev)}.';
    }
    return CardBox(
      child: Text(line, style: heading(18, weight: FontWeight.w600)),
    );
  }
}
