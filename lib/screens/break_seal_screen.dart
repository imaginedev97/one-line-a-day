import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../config.dart';
import '../models/entry.dart';
import '../services/ads.dart';
import '../services/auth.dart';
import '../services/trusted_clock.dart';
import '../services/vault_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'reveal_screen.dart';

/// Open a sealed memory early: fingerprint, then a 24-hour wait.
class BreakSealScreen extends StatefulWidget {
  final Entry entry;
  const BreakSealScreen({super.key, required this.entry});

  @override
  State<BreakSealScreen> createState() => _BreakSealScreenState();
}

class _BreakSealScreenState extends State<BreakSealScreen> {
  final _clock = TrustedClock.instance;
  Timer? _tick;
  bool _busy = false;

  Entry get e => widget.entry;

  @override
  void initState() {
    super.initState();
    if (!_clock.isVerified) {
      _clock.sync().then((_) {
        if (mounted) setState(() {});
      });
    }
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() => _busy = true);
    try {
      if (!_clock.isVerified && !await _clock.sync()) {
        if (mounted) toast(context, 'Go online so the time can be checked, then try again.');
        return;
      }
      if (!await Auth.check('Confirm to start breaking the seal')) return;
      await VaultService.instance.requestBreak(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool _watching = false;

  Future<void> _watchAd() async {
    setState(() => _watching = true);
    try {
      final outcome = await Ads.watch();
      if (!mounted) return;
      switch (outcome) {
        case AdOutcome.rewarded:
          await VaultService.instance.openWithAd(e);
          if (mounted) {
            Navigator.of(context)
                .pushReplacement(MaterialPageRoute(builder: (_) => RevealScreen(entry: e)));
          }
        case AdOutcome.closedEarly:
          toast(context, 'The ad was closed early, so the memory stays sealed.');
        case AdOutcome.unavailable:
          toast(context, 'No ad available right now. Try again later, or wait 24 hours.');
      }
    } finally {
      if (mounted) setState(() => _watching = false);
    }
  }

  Future<void> _cancel() async {
    await VaultService.instance.cancelBreak(e);
    if (mounted) setState(() {});
  }

  String _fmt(Duration d) {
    final h = d.inHours.toString().padLeft(2, '0');
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final now = _clock.now;
    final open = e.isOpenAt(now) == true;
    final waiting = e.breakRequestedAt != null && !open;
    final daysLeft = now == null ? null : e.unlockAt.difference(now).inDays + 1;

    return AppPage(
      gap: 24,
      children: [
        TopBar(DateFormat('d MMMM y').format(e.date), backIcon: Icons.close),
        Column(children: [
          const SizedBox(height: 12),
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: C.card,
                border: Border.all(color: C.line2, width: 1.5)),
            child: Icon(open ? Icons.lock_open : Icons.lock_clock, color: C.accent, size: 40),
          ),
          const SizedBox(height: 16),
          Text(open ? 'Ready to open' : 'This memory is still sealed',
              textAlign: TextAlign.center, style: heading(26)),
          const SizedBox(height: 10),
          Text(
            'It opens by itself on ${DateFormat('d MMMM y').format(e.unlockAt)}'
            '${daysLeft != null && daysLeft > 0 ? ',\nin $daysLeft ${daysLeft == 1 ? 'day' : 'days'}.' : '.'}',
            textAlign: TextAlign.center,
            style: body,
          ),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
            if (e.text.isNotEmpty) const Pill('1 line'),
            if (e.audioFile != null) const Pill('Voice note'),
            if (e.photoFile != null) const Pill('Photo'),
            if (e.videoFile != null) const Pill('Video'),
          ]),
        ]),
        if (open)
          const SizedBox()
        else if (waiting)
          CardBox(
            color: C.warmCard,
            border: C.warmLine,
            padding: const EdgeInsets.all(20),
            child: Column(children: [
              const Text('Seal breaking. Opens in', style: TextStyle(color: C.soft)),
              const SizedBox(height: 8),
              Text(now == null ? '--:--:--' : _fmt(e.breakReadyAt!.difference(now)),
                  style: heading(36, weight: FontWeight.w600, color: C.accent)),
              const SizedBox(height: 8),
              Text('At ${DateFormat('HH:mm, d MMM').format(e.breakReadyAt!.toLocal())}',
                  style: small),
            ]),
          )
        else
          const CardBox(
            padding: EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Want to open it early?',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              SizedBox(height: 14),
              _Step(1, 'Confirm with your fingerprint'),
              SizedBox(height: 12),
              _Step(2, 'Wait 24 hours. You can change your mind.'),
              SizedBox(height: 12),
              _Step(3, 'It opens, marked "opened early"'),
            ]),
          ),
      ],
      bottom: [
        if (!open) _adOption(),
        if (open)
          PrimaryButton('Open it', onPressed: () {
            Navigator.of(context).pushReplacement(
                MaterialPageRoute(builder: (_) => RevealScreen(entry: e)));
          })
        else if (waiting)
          PrimaryButton('Keep it sealed', onPressed: _cancel)
        else
          SecondaryButton('Break the seal',
              icon: Icons.fingerprint, color: C.accent, onPressed: _busy ? null : _start),
        TextButton(
          onPressed: () => Navigator.of(context).maybePop(),
          child: const Text('Wait for the real date', style: TextStyle(color: C.soft)),
        ),
      ],
    );
  }
}

extension on _BreakSealScreenState {
  Widget _adOption() {
    final vault = VaultService.instance;
    final oldEnough = DateTime.now().difference(e.createdAt).inDays >= kAdUnlockMinAgeDays;
    if (!oldEnough) {
      return const Text('Watching an ad to open now is for memories over 6 months old.',
          textAlign: TextAlign.center, style: small);
    }
    if (!vault.adUnlockLeftToday) {
      return const Text("You've used today's ad opening. Try again tomorrow.",
          textAlign: TextAlign.center, style: small);
    }
    return PrimaryButton(
      _watching ? 'Loading ad…' : 'Watch an ad to open now',
      icon: Icons.play_circle_outline,
      busy: _watching,
      onPressed: _watchAd,
    );
  }
}

class _Step extends StatelessWidget {
  final int n;
  final String text;
  const _Step(this.n, this.text);
  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CircleAvatar(
            radius: 12,
            backgroundColor: C.line,
            child: Text('$n', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: C.text))),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 14, color: C.soft, height: 1.45))),
      ]);
}
