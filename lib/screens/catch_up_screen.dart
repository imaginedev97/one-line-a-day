import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../services/vault_service.dart';
import '../theme.dart';
import '../widgets.dart';

/// "Missed yesterday?": one line for yesterday, sealed to yesterday's date
/// and marked "written the next day". Pops true when sealed.
class CatchUpScreen extends StatefulWidget {
  const CatchUpScreen({super.key});

  @override
  State<CatchUpScreen> createState() => _CatchUpScreenState();
}

class _CatchUpScreenState extends State<CatchUpScreen> {
  final _vault = VaultService.instance;
  final _text = TextEditingController();
  bool _sealing = false;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _seal() async {
    setState(() => _sealing = true);
    try {
      await _vault.seal(text: _text.text, forDay: _vault.yesterday);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) toast(context, "Couldn't seal: $e");
    } finally {
      if (mounted) setState(() => _sealing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final y = _vault.yesterday;
    final opens = DateTime(y.year + 1, y.month, y.day);
    return AppPage(
      gap: 18,
      children: [
        const TopBar(''),
        Text('Yesterday, ${DateFormat('d MMMM').format(y)}', style: heading(28)),
        const Text(
            "Missed it? You can still add yesterday's line today. It'll be marked "
            '"written the next day" when it opens.',
            style: body),
        TextField(
          controller: _text,
          autofocus: true,
          maxLength: 120,
          minLines: 3,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          style: heading(21, weight: FontWeight.w500),
          decoration: InputDecoration(
            hintText: 'How was yesterday, in one line?',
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
          ),
        ),
      ],
      bottom: [
        PrimaryButton('Seal until ${DateFormat('d MMM y').format(opens)}',
            icon: Icons.lock_clock,
            busy: _sealing,
            onPressed: _text.text.trim().isEmpty ? null : _seal),
      ],
    );
  }
}
