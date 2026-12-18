import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../main.dart';
import '../models/entry.dart';
import '../services/trusted_clock.dart';
import '../services/vault_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'break_seal_screen.dart';
import 'settings_screen.dart';
import 'reveal_screen.dart';

class VaultScreen extends StatefulWidget {
  const VaultScreen({super.key});

  @override
  State<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends State<VaultScreen> {
  final _vault = VaultService.instance;
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  void initState() {
    super.initState();
    if (!TrustedClock.instance.isVerified) {
      TrustedClock.instance.sync().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  void _open(Entry e) async {
    final open = e.isOpenAt(TrustedClock.instance.now) == true;
    await push(context, open ? RevealScreen(entry: e) : BreakSealScreen(entry: e));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final entries = _vault.entries;
    final now = TrustedClock.instance.now;
    final thisYear = entries.where((e) => e.date.year == DateTime.now().year).length;
    final firstDay = entries.isEmpty ? null : entries.first.date;
    final unlocked = _vault.unlockedToday();

    return AppPage(
      gap: 22,
      children: [
        TopBar('Your vault',
            action: RoundIconButton(Icons.settings_outlined,
                tooltip: 'Settings',
                onPressed: () => push(context, const SettingsScreen()).then((_) => setState(() {})))),
        if (unlocked.isNotEmpty)
          CardBox(
            color: C.accent,
            border: C.accent,
            onTap: () => _open(unlocked.first),
            child: Row(children: [
              const Icon(Icons.lock_open, color: C.onAccent),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                    unlocked.length == 1
                        ? 'A memory unlocked today'
                        : '${unlocked.length} memories unlocked today',
                    style: const TextStyle(
                        color: C.onAccent, fontSize: 17, fontWeight: FontWeight.w600)),
              ),
              const Icon(Icons.chevron_right, color: C.onAccent),
            ]),
          ),
        if (now == null)
          const Text('Offline: sealed memories open once the time can be checked online.',
              style: small),
        if (entries.isEmpty)
          _EmptyState(
            title: 'Your vault is empty, for now',
            text: 'Seal your first line today. It opens on '
                '${DateFormat('d MMMM y').format(DateTime(DateTime.now().year + 1, DateTime.now().month, DateTime.now().day))}.',
          )
        else if (unlocked.isEmpty && !entries.any((e) => e.isOpenAt(now) == true))
          _EmptyState(
            title: 'Your first memory opens on ${DateFormat('d MMMM y').format(entries.first.unlockAt)}',
            text: '${entries.length} ${entries.length == 1 ? 'line is' : 'lines are'} sealed and waiting. '
                '${_daysUntil(entries.first.unlockAt)} to go.',
          ),
        CardBox(
          padding: const EdgeInsets.all(18),
          child: Column(children: [
            Row(children: [
              IconButton(
                tooltip: 'Previous month',
                onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(DateFormat('MMMM y').format(_month),
                    textAlign: TextAlign.center, style: heading(18, weight: FontWeight.w600)),
              ),
              IconButton(
                tooltip: 'Next month',
                onPressed: () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
                icon: const Icon(Icons.chevron_right),
              ),
            ]),
            const SizedBox(height: 8),
            _MonthGrid(month: _month, vault: _vault, firstDay: firstDay, now: now, onTap: _open),
            const SizedBox(height: 14),
            const Wrap(spacing: 16, runSpacing: 6, children: [
              _Legend(C.accent, 'Sealed'),
              _Legend(C.ok, 'Open'),
              _Legend(C.faint, 'Missed'),
            ]),
          ]),
        ),
        Row(children: [
          Expanded(child: _Stat('Sealed this year', '$thisYear', '${_vault.mediaCount} attachments')),
          const SizedBox(width: 12),
          Expanded(child: _Stat('Current streak', '${_vault.streak()} days', 'Keep it going')),
        ]),
      ],
    );
  }
}

String _daysUntil(DateTime d) {
  final n = DateUtils.dateOnly(DateTime.now());
  final days = DateUtils.dateOnly(d).difference(n).inDays;
  return days == 1 ? '1 day' : '$days days';
}

class _EmptyState extends StatelessWidget {
  final String title;
  final String text;
  const _EmptyState({required this.title, required this.text});

  @override
  Widget build(BuildContext context) => CardBox(
        padding: const EdgeInsets.all(22),
        child: Row(children: [
          const Icon(Icons.lock_clock, color: C.accent, size: 34),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: heading(17, weight: FontWeight.w600)),
              const SizedBox(height: 6),
              Text(text, style: const TextStyle(fontSize: 14, color: C.soft, height: 1.45)),
            ]),
          ),
        ]),
      );
}

class _MonthGrid extends StatelessWidget {
  final DateTime month;
  final VaultService vault;
  final DateTime? firstDay;
  final DateTime? now;
  final void Function(Entry) onTap;
  const _MonthGrid(
      {required this.month,
      required this.vault,
      required this.firstDay,
      required this.now,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    final lead = DateTime(month.year, month.month, 1).weekday - 1; // Monday first
    final today = DateUtils.dateOnly(DateTime.now());
    final cells = <Widget>[
      for (final w in ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
        Center(child: Text(w, style: const TextStyle(fontSize: 12, color: C.muted))),
      for (var i = 0; i < lead; i++) const SizedBox(),
    ];
    for (var d = 1; d <= days; d++) {
      final date = DateTime(month.year, month.month, d);
      final e = vault.entryForDay(dayKey(date));
      Color? dot;
      var bg = Colors.transparent;
      var fg = C.faint;
      if (e != null) {
        final open = e.isOpenAt(now) == true;
        dot = open ? C.ok : C.accent;
        bg = C.cardHi;
        fg = C.text;
      } else if (firstDay != null && !date.isBefore(firstDay!) && date.isBefore(today)) {
        dot = C.faint;
        fg = C.muted;
      }
      final isToday = date == today;
      cells.add(Semantics(
        button: e != null,
        label: '${DateFormat('d MMMM').format(date)}${e == null ? '' : ', has a memory'}',
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: e == null ? null : () => onTap(e),
          onLongPress: e == null
              ? null
              : () {
                  final open = e.isOpenAt(now) == true;
                  final days = DateUtils.dateOnly(e.unlockAt)
                      .difference(DateUtils.dateOnly(DateTime.now()))
                      .inDays;
                  toast(
                      context,
                      open
                          ? 'Open: tap to read it.'
                          : 'Opens on ${DateFormat('d MMMM y').format(e.unlockAt)}, '
                              'in ${days == 1 ? '1 day' : '$days days'}.');
                },
          child: Container(
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: isToday ? C.accent : Colors.transparent, width: 1.5),
            ),
            child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
              Text('$d', style: TextStyle(fontSize: 14, height: 1.2, fontWeight: FontWeight.w500, color: fg)),
              const SizedBox(height: 2),
              Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(color: dot ?? Colors.transparent, shape: BoxShape.circle)),
            ]),
          ),
        ),
      ));
    }
    return GridView.count(
      crossAxisCount: 7,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 6,
      crossAxisSpacing: 6,
      childAspectRatio: 0.85,
      children: cells,
    );
  }
}

class _Legend extends StatelessWidget {
  final Color color;
  final String text;
  const _Legend(this.color, this.text);
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(text, style: small),
      ]);
}

class _Stat extends StatelessWidget {
  final String title, value, note;
  const _Stat(this.title, this.value, this.note);
  @override
  Widget build(BuildContext context) => CardBox(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: small),
          const SizedBox(height: 4),
          Text(value, style: heading(22, weight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text(note, style: small),
        ]),
      );
}
