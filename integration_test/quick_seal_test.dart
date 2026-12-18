// Second walkthrough, run on the emulator with --dart-define=QUICK_SEAL=true
// (memories open 2 minutes after sealing, break the seal waits 1 minute).
//
// Covers what the first walkthrough can't: photos and voice notes being
// encrypted and opened again, the vault locking when you leave the app,
// data surviving a restart, a memory really unsealing, break the seal
// finishing, "missed yesterday", notifications being scheduled, the export
// zip's contents, and deleting everything.

import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:one_line_a_day/main.dart' as app;
import 'package:one_line_a_day/models/entry.dart';
import 'package:one_line_a_day/screens/break_seal_screen.dart';
import 'package:one_line_a_day/services/auth.dart';
import 'package:one_line_a_day/services/crypto_service.dart';
import 'package:one_line_a_day/services/reminders.dart';
import 'package:one_line_a_day/services/settings.dart';
import 'package:one_line_a_day/services/trusted_clock.dart';
import 'package:one_line_a_day/services/vault_service.dart';
import 'package:path_provider/path_provider.dart';

Future<void> waitFor(WidgetTester t, Finder f,
    {Duration timeout = const Duration(seconds: 40), String? step}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await t.pump(const Duration(milliseconds: 250));
    if (f.evaluate().isNotEmpty) return;
  }
  throw TestFailure('Step "${step ?? f}" timed out after ${timeout.inSeconds}s');
}

Future<void> waitUntil(WidgetTester t, bool Function() ok,
    {required Duration timeout, required String step}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await t.pump(const Duration(milliseconds: 500));
    if (ok()) return;
  }
  throw TestFailure('Step "$step" timed out after ${timeout.inSeconds}s');
}

Future<void> tapOn(WidgetTester t, Finder f) async {
  await t.ensureVisible(f.first);
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(f.first);
  await t.pump(const Duration(milliseconds: 500));
}

void log(String s) => debugPrint('STEP: $s');

// A real 1×1 PNG, so the reveal screen has to decrypt and decode an image.
const _png =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('quick seal: media, auto-lock, restart, unseal, break seal, catch-up, export, delete',
      (t) async {
    expect(kQuickSealForTesting, isTrue, reason: 'run with --dart-define=QUICK_SEAL=true');
    Auth.debugOverride = (_) async => true;
    Auth.debugBiometricsReady = true;
    Reminders.disabled = true;

    await app.main();
    Settings.instance.blockScreenshots = false;
    final vault = VaultService.instance;

    log('fast setup');
    await waitFor(t, find.text('Skip'), step: 'onboarding');
    await tapOn(t, find.text('Skip'));
    await waitFor(t, find.text('This phone only'), step: 'backup choice');
    await tapOn(t, find.text('This phone only'));
    await tapOn(t, find.text('Continue without backup'));
    await waitFor(t, find.text('Open my vault'), step: 'lock your vault');
    await tapOn(t, find.text('Open my vault'));
    await waitFor(t, find.text('How was today, in one line?'), step: 'today');
    await waitUntil(t, () => TrustedClock.instance.isVerified,
        timeout: const Duration(seconds: 30), step: 'internet time check');

    log('seal today with a photo and a voice note (files go through the real encryption)');
    final tmp = (await t.runAsync(getTemporaryDirectory))!;
    final photo = File('${tmp.path}/test-photo.png');
    final voice = File('${tmp.path}/test-voice.m4a');
    await t.runAsync(() async {
      await photo.writeAsBytes(base64Decode(_png));
      await voice.writeAsBytes(List<int>.generate(4000, (i) => i % 251));
    });
    final today = (await t.runAsync(() => vault.seal(
        text: 'Quick test with a photo and a voice note.', photo: photo, audio: voice)))!;
    expect(today.photoFile, isNotNull);
    expect(today.audioFile, isNotNull);
    expect(await t.runAsync(photo.exists), isFalse, reason: 'plain photo deleted after sealing');
    final stored = File('${vault.root.path}/${today.photoFile}');
    final storedBytes = (await t.runAsync(stored.readAsBytes))!;
    expect(storedBytes.length, greaterThan(base64Decode(_png).length),
        reason: 'stored photo is encrypted (nonce + data + tag)');
    expect(storedBytes.take(8).toList(), isNot(base64Decode(_png).take(8).toList()),
        reason: 'stored photo must not start with the PNG header');

    log('a second memory, 3 days ago, then break its seal right away');
    final n = DateTime.now();
    final older = (await t.runAsync(() => vault.seal(
        text: 'Three days ago, added for the test.',
        forDay: DateTime(n.year, n.month, n.day - 3))))!;
    expect(await t.runAsync(() => vault.requestBreak(older)), isTrue);

    log('leaving the app locks the vault');
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await t.pump(const Duration(milliseconds: 300));
    expect(CryptoService.instance.isUnlocked, isFalse, reason: 'key dropped from memory');
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await waitFor(t, find.text("Today's line is sealed"),
        step: 'lock screen → fingerprint → back to today');
    expect(CryptoService.instance.isUnlocked, isTrue);

    log('restart: key from secure storage still opens the saved vault');
    CryptoService.instance.lock();
    await t.runAsync(() async {
      await CryptoService.instance.loadKeyFromDevice();
      await vault.load();
    });
    expect(vault.entries.length, 2);
    expect(vault.entryForDay(dayKey(n))!.text, 'Quick test with a photo and a voice note.');

    log('break the seal finishes after 1 minute');
    final again = vault.entries.firstWhere((e) => e.id == older.id);
    await waitUntil(t, () => again.isOpenAt(TrustedClock.instance.now) == true,
        timeout: const Duration(seconds: 100), step: 'break-seal wait');
    t.state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute(builder: (_) => BreakSealScreen(entry: again)));
    await waitFor(t, find.text('Ready to open'), step: 'ready to open');
    await tapOn(t, find.text('Open it'));
    await waitFor(t, find.text('Your year in a line'), step: 'early reveal');
    await waitFor(t, find.textContaining('Three days ago'), step: 'early text');
    expect(again.openedEarly, isTrue, reason: 'marked "opened early"');
    t.state<NavigatorState>(find.byType(Navigator).first).maybePop();
    await t.pump(const Duration(milliseconds: 600));

    log("today's memory unseals after 2 minutes, with its photo and voice note");
    final todayEntry = vault.entryForDay(dayKey(n))!;
    await waitUntil(t, () => todayEntry.isOpenAt(TrustedClock.instance.now) == true,
        timeout: const Duration(seconds: 150), step: 'quick unseal');
    await tapOn(t, find.byTooltip('Your vault'));
    await waitFor(t, find.text('Your vault'), step: 'vault');
    await tapOn(t,
        find.descendant(of: find.byType(GridView), matching: find.text('${n.day}')));
    await waitFor(t, find.text('Your year in a line'), step: 'reveal');
    await waitFor(t, find.byType(Image), step: 'photo decrypted and shown');
    expect(find.text('Voice note'), findsOneWidget);
    t.state<NavigatorState>(find.byType(Navigator).first).maybePop();
    await t.pump(const Duration(milliseconds: 600));
    t.state<NavigatorState>(find.byType(Navigator).first).maybePop();
    await t.pump(const Duration(milliseconds: 600));

    log('missed yesterday: add a line for yesterday');
    expect(vault.canCatchUpYesterday, isTrue);
    await waitFor(t, find.text('Missed yesterday?'), step: 'catch-up card');
    await tapOn(t, find.text('Missed yesterday?'));
    await waitFor(t, find.textContaining('Yesterday,'), step: 'catch-up screen');
    await t.enterText(find.byType(TextField).first, 'Caught up the next day.');
    await t.pump(const Duration(milliseconds: 300));
    await tapOn(t, find.textContaining('Seal until'));
    await waitUntil(t, () => vault.entries.length == 3,
        timeout: const Duration(seconds: 20), step: 'catch-up sealed');
    final caught = vault.entryForDay(dayKey(DateTime(n.year, n.month, n.day - 1)))!;
    expect(caught.writtenLate, isTrue);
    expect(vault.streak(), 2, reason: 'yesterday + today');

    log('notifications get scheduled (never with the text)');
    Reminders.disabled = false;
    final pending = (await t.runAsync(() async {
      await Reminders.instance.refresh(vault.entries);
      return Reminders.instance.pendingCount();
    }))!;
    log('pending notifications: $pending');
    expect(pending, greaterThan(5));
    Reminders.disabled = true;

    log('export zip contains every memory and its files, decrypted');
    final zipFile = (await t.runAsync(vault.exportZip))!;
    final zip = ZipDecoder().decodeBytes((await t.runAsync(zipFile.readAsBytes))!);
    final names = zip.files.map((f) => f.name).toList();
    log('zip: ${names.join(', ')}');
    expect(names, containsAll(['entries.json', 'all-lines.txt']));
    expect(names.where((x) => x.endsWith('-photo.png')).length, 1);
    expect(names.where((x) => x.endsWith('-audio.m4a')).length, 1);
    final photoInZip = zip.files.firstWhere((f) => f.name.endsWith('-photo.png'));
    expect(base64Encode(photoInZip.content as List<int>), _png, reason: 'photo exported intact');
    final lines = utf8.decode(zip.files.firstWhere((f) => f.name == 'all-lines.txt').content as List<int>);
    expect(lines, contains('Caught up the next day.'));

    log('delete everything');
    await t.runAsync(vault.deleteEverything);
    expect(vault.entries, isEmpty);
    expect(await t.runAsync(CryptoService.instance.hasStoredKey), isFalse);
    expect(Settings.instance.setupDone, isFalse);
    expect(await t.runAsync(() => Directory('${vault.root.path}/media').list().isEmpty), isTrue);

    log('ALL QUICK STEPS PASSED');
  }, timeout: const Timeout(Duration(minutes: 12)));
}
