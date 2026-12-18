import 'package:material_ui/material_ui.dart';

import 'theme.dart';

class PrimaryButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final IconData? icon;
  final bool busy;
  const PrimaryButton(this.text,
      {super.key, this.onPressed, this.onLongPress, this.icon, this.busy = false});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: FilledButton(
        onPressed: busy ? null : onPressed,
        onLongPress: busy ? null : onLongPress,
        style: FilledButton.styleFrom(
          backgroundColor: C.accent,
          foregroundColor: C.onAccent,
          disabledBackgroundColor: C.cardHi,
          disabledForegroundColor: C.faint,
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
        child: busy
            ? const SizedBox(
                width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))
            : Row(mainAxisSize: MainAxisSize.min, children: [
                if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 10)],
                Flexible(child: Text(text, overflow: TextOverflow.ellipsis)),
              ]),
      ),
    );
  }
}

class SecondaryButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;
  final Color color;
  final IconData? icon;
  const SecondaryButton(this.text,
      {super.key, this.onPressed, this.color = C.line2, this.icon});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: color == C.line2 ? C.text : color,
          side: BorderSide(color: color, width: 1.5),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 10)],
          Text(text),
        ]),
      ),
    );
  }
}

class CardBox extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final Color border;
  final VoidCallback? onTap;
  const CardBox({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.color = C.card,
    this.border = C.line,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // A Material (not a coloured box) so list rows and switches inside can
    // show their tap highlight.
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: BorderSide(color: border),
    );
    return Material(
      color: color,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? Padding(padding: padding, child: child)
          : InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
    );
  }
}

class RoundIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  const RoundIconButton(this.icon, {super.key, required this.tooltip, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: C.card,
        shape: const CircleBorder(side: BorderSide(color: C.line)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(width: 44, height: 44, child: Icon(icon, size: 20, color: C.text)),
        ),
      ),
    );
  }
}

/// Top row: back button, centred title, optional action.
class TopBar extends StatelessWidget {
  final String title;
  final Widget? action;
  final IconData backIcon;
  const TopBar(this.title, {super.key, this.action, this.backIcon = Icons.chevron_left});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      RoundIconButton(backIcon, tooltip: 'Back', onPressed: () => Navigator.of(context).maybePop()),
      Expanded(
          child: Text(title,
              textAlign: TextAlign.center, style: heading(19, weight: FontWeight.w600))),
      action ?? const SizedBox(width: 44),
    ]);
  }
}

class Pill extends StatelessWidget {
  final String text;
  const Pill(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: C.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: C.line),
        ),
        child: Text(text, style: const TextStyle(fontSize: 13, color: C.soft)),
      );
}

/// Standard page padding + safe area + scroll.
class AppPage extends StatelessWidget {
  final List<Widget> children;
  final List<Widget> bottom;
  final double gap;
  const AppPage({super.key, required this.children, this.bottom = const [], this.gap = 20});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0) SizedBox(height: gap),
                  children[i],
                ],
              ],
            ),
          ),
          if (bottom.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                for (var i = 0; i < bottom.length; i++) ...[
                  if (i > 0) const SizedBox(height: 12),
                  bottom[i],
                ],
              ]),
            ),
        ]),
      ),
    );
  }
}

void toast(BuildContext context, String message) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
