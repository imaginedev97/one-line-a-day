import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

const _wax = Color(0xFF9E2B25);
const _waxDark = Color(0xFF6E1B17);
const _waxText = Color(0xFFF4D9B0);

/// A red wax seal with a lock in the middle.
class WaxSeal extends StatelessWidget {
  final double size;
  final IconData icon;
  const WaxSeal({super.key, this.size = 140, this.icon = Icons.lock_outline});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(colors: [_wax, _waxDark], radius: 0.9),
        boxShadow: [BoxShadow(color: Color(0x88000000), blurRadius: 18, offset: Offset(0, 8))],
      ),
      child: Center(
        child: Container(
          width: size * 0.7,
          height: size * 0.7,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: _waxText.withValues(alpha: 0.55), width: 2),
          ),
          child: Icon(icon, color: _waxText, size: size * 0.32),
        ),
      ),
    );
  }
}

/// The stamp moment after tapping Seal: the wax seal presses down, a soft
/// vibration, then it closes by itself.
Future<void> showSealAnimation(BuildContext context, String caption) {
  return showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Sealed',
    barrierColor: const Color(0xDD0B0C11),
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (_, __, ___) => _SealStamp(caption: caption),
  );
}

class _SealStamp extends StatefulWidget {
  final String caption;
  const _SealStamp({required this.caption});

  @override
  State<_SealStamp> createState() => _SealStampState();
}

class _SealStampState extends State<_SealStamp> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  Timer? _close;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.isAnimating || _c.isCompleted || _close != null) return;
    final reduce = MediaQuery.of(context).disableAnimations;
    if (reduce) {
      _c.value = 1;
      HapticFeedback.mediumImpact();
    } else {
      _c.forward();
      Timer(const Duration(milliseconds: 330), HapticFeedback.mediumImpact);
    }
    _close = Timer(Duration(milliseconds: reduce ? 1300 : 1900), () {
      if (mounted) Navigator.of(context).maybePop();
    });
  }

  @override
  void dispose() {
    _close?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: Center(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) {
            // Press down from above, then a small elastic settle.
            final v = _c.value;
            final scale = v < 0.36
                ? 1.9 - 0.9 * Curves.easeIn.transform(v / 0.36)
                : 1.0 - 0.06 * (1 - Curves.elasticOut.transform(((v - 0.36) / 0.64).clamp(0.0, 1.0)));
            return Column(mainAxisSize: MainAxisSize.min, children: [
              Opacity(
                opacity: (_c.value * 3).clamp(0.0, 1.0),
                child: Transform.scale(scale: scale.clamp(0.85, 1.9), child: const WaxSeal()),
              ),
              const SizedBox(height: 28),
              Opacity(
                opacity: ((_c.value - 0.45) * 3).clamp(0.0, 1.0),
                child: Column(children: [
                  Text('Sealed', style: heading(26)),
                  const SizedBox(height: 6),
                  Text(widget.caption, style: body, textAlign: TextAlign.center),
                ]),
              ),
            ]);
          },
        ),
      ),
    );
  }
}

/// The reveal moment: the seal lifts away and the words fade in one by one.
class UnsealedText extends StatefulWidget {
  final String text;
  final TextStyle style;
  const UnsealedText({super.key, required this.text, required this.style});

  @override
  State<UnsealedText> createState() => _UnsealedTextState();
}

class _UnsealedTextState extends State<UnsealedText> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.of(context).disableAnimations) {
      _c.value = 1;
    } else {
      HapticFeedback.mediumImpact();
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final words = widget.text.split(' ');
    final base = widget.style.color ?? C.text;
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        final t = _c.value;
        final sealT = (t / 0.3).clamp(0.0, 1.0); // seal lifts away in the first 30%
        return Stack(alignment: Alignment.center, children: [
          Text.rich(
            TextSpan(children: [
              for (var i = 0; i < words.length; i++)
                TextSpan(
                  text: i == words.length - 1 ? words[i] : '${words[i]} ',
                  style: widget.style.copyWith(
                    color: base.withValues(
                        alpha: ((t - 0.25 - i * (0.6 / words.length)) / 0.15).clamp(0.0, 1.0)),
                  ),
                ),
            ]),
            semanticsLabel: widget.text,
          ),
          if (sealT < 1)
            IgnorePointer(
              child: Opacity(
                opacity: 1 - sealT,
                child: Transform.scale(scale: 1 + sealT * 0.6, child: const WaxSeal(size: 96)),
              ),
            ),
        ]);
      },
    );
  }
}
