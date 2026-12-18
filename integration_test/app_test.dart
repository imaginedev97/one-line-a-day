// Walks through the app like a first-time user, on a real Android emulator.
// Run by .github/workflows/build-apk.yml (ci/emulator_test.sh).
//
// Emulators have no fingerprint, so the fingerprint check is faked as
// "accepted". Everything else is real: key creation, encryption, files,
// sealing rules, server time and navigation.

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:one_line_a_day/game/memory_game.dart';
import 'package:one_line_a_day/main.dart' as app;
import 'package:one_line_a_day/models/entry.dart';
import 'package:one_line_a_day/services/auth.dart';
import 'package:one_line_a_day/services/reminders.dart';
import 'package:one_line_a_day/services/settings.dart';
import 'package:one_line_a_day/services/vault_service.dart';
import 'package:one_line_a_day/services/year_book.dart';

Future<void> waitFor(WidgetTester t, Finder f,
    {Duration timeout = const Duration(seconds: 40), String? step}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await t.pump(const Duration(milliseconds: 250));
    if (f.evaluate().isNotEmpty) return;
  }
  throw TestFailure('Step "${step ?? f}" timed out after ${timeout.inSeconds}s');
}

Future<void> waitGone(WidgetTester t, Finder f, {Duration timeout = const Duration(seconds: 40)}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await t.pump(const Duration(milliseconds: 250));
    if (f.evaluate().isEmpty) return;
  }
  throw TestFailure('"$f" still showing after ${timeout.inSeconds}s');
}

Future<void> tapOn(WidgetTester t, Finder f) async {
  await t.ensureVisible(f.first);
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(f.first);
  await t.pump(const Duration(milliseconds: 500));
}

void log(String s) => debugPrint('STEP: $s');

/// Asks ci/emulator_test.sh for a store screenshot: leaves a note in the
/// app's cache folder, which the script picks up, photographs the screen,
/// then deletes. Waits (drawing frames) until that happens.
Future<void> shot(WidgetTester t, String name, {int settleMs = 1500}) async {
  FocusManager.instance.primaryFocus?.unfocus();
  final end = DateTime.now().add(Duration(milliseconds: settleMs));
  while (DateTime.now().isBefore(end)) {
    await t.pump(const Duration(milliseconds: 100));
  }
  final dir = (await t.runAsync(getTemporaryDirectory))!;
  final note = File('${dir.path}/shot-request');
  await t.runAsync(() => note.writeAsString(name, flush: true));
  final done = DateTime.now().add(const Duration(seconds: 8));
  while (DateTime.now().isBefore(done) && (await t.runAsync(note.exists))!) {
    await t.pump(const Duration(milliseconds: 100));
  }
  await t.runAsync(() async {
    if (await note.exists()) await note.delete(); // nobody took it (e.g. local run)
  });
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('first launch → setup → seal today → vault → break seal → your data',
      (t) async {
    Auth.debugOverride = (_) async => true;
    Auth.debugBiometricsReady = true;
    Reminders.disabled = true;

    await app.main();
    Settings.instance.blockScreenshots = false; // so the store screenshots can be taken

    log('onboarding');
    await waitFor(t, find.text('Personal media.\nNot social media.'), step: 'onboarding');
    await shot(t, '1-onboarding');
    await tapOn(t, find.text('Next'));
    await waitFor(t, find.text('Sealed for a year'), step: 'onboarding 2');
    await tapOn(t, find.text('Next'));
    await waitFor(t, find.text('Only you can open it'), step: 'onboarding 3');
    await tapOn(t, find.text('Get started'));

    log('backup choice');
    await waitFor(t, find.text('Where should your backup live?'), step: 'backup screen');
    await tapOn(t, find.text('This phone only'));
    await tapOn(t, find.text('Continue without backup'));

    log('lock your vault: no recovery words any more');
    await waitFor(t, find.text('Lock your vault'), step: 'lock your vault');
    expect(find.textContaining('recovery'), findsNothing);
    expect(find.textContaining('No backup'), findsOneWidget, reason: 'phone-only warning');
    await tapOn(t, find.text('Open my vault'));

    log('today screen: write first, then seal');
    await waitFor(t, find.text('How was today, in one line?'), step: 'today screen');
    expect(find.textContaining('Remind me on'), findsOneWidget);
    expect(find.text('Play'), findsNothing, reason: 'game card comes after sealing');
    await t.enterText(find.byType(TextField).first, 'Long walk by the river after work. Felt lighter.');
    await t.pump(const Duration(milliseconds: 300));
    await shot(t, '2-write', settleMs: 800);
    await tapOn(t, find.textContaining('Seal until'));
    await waitFor(t, find.text('Seal today?'), step: 'seal dialog');
    await tapOn(t, find.text('Seal it'));
    await waitFor(t, find.text('Sealed'), step: 'seal animation');
    await shot(t, '3-sealed', settleMs: 300); // during the animation
    await waitGone(t, find.text('Sealed'), timeout: const Duration(seconds: 8));
    await waitFor(t, find.text("Today's line is sealed"), step: 'sealed card');
    expect(VaultService.instance.entries.length, 1);
    expect(VaultService.instance.entries.first.text, 'Long walk by the river after work. Felt lighter.');
    expect(VaultService.instance.entries.first.remind, isTrue);

    log("today's game after sealing: finish round 1, miss in round 2");
    await t.scrollUntilVisible(find.text('Play'), 200, scrollable: find.byType(Scrollable).first);
    await tapOn(t, find.text('Play'));
    await waitFor(t, find.text('Memory tiles'), step: 'game screen');
    await tapOn(t, find.text('Start'));
    final seq = MemoryGame.dailySequence(dayKey(DateTime.now()));
    Finder tile(int i) =>
        find.descendant(of: find.byType(GridView), matching: find.byType(InkWell)).at(i);
    await waitFor(t, find.textContaining('Your turn'), step: 'round 1 input');
    await shot(t, '4-game', settleMs: 200);
    for (var i = 0; i < MemoryGame.startLength; i++) {
      await t.tap(tile(seq[i]));
      await t.pump(const Duration(milliseconds: 300));
    }
    await waitFor(t, find.textContaining('Your turn: 1 of 4'), step: 'round 2 input');
    await t.tap(tile((seq[0] + 1) % MemoryGame.gridSize));
    await t.pump(const Duration(milliseconds: 300));
    await waitFor(t, find.text('Seal my score'), step: 'game over');
    expect(find.textContaining('You remembered 3 tiles'), findsOneWidget);
    await tapOn(t, find.text('Seal my score'));
    await waitFor(t, find.textContaining("Today's game: you remembered 3 tiles"),
        step: 'score card on today');
    expect(find.textContaining('Play again: watch a short video'), findsOneWidget);
    expect(VaultService.instance.entries.first.gameScore, 3, reason: 'score added to the sealed line');

    log('vault calendar');
    await t.scrollUntilVisible(find.byTooltip('Your vault'), -200,
        scrollable: find.byType(Scrollable).first);
    await tapOn(t, find.byTooltip('Your vault'));
    await waitFor(t, find.text('Your vault'), step: 'vault screen');
    expect(find.textContaining('Your first memory opens on'), findsOneWidget,
        reason: 'empty state while nothing has opened yet');
    await tapOn(t,
        find.descendant(of: find.byType(GridView), matching: find.text('${DateTime.now().day}')));

    log('break the seal screen');
    await waitFor(t, find.text('This memory is still sealed'), step: 'break seal screen');
    expect(find.text('Break the seal'), findsOneWidget);
    expect(find.textContaining('over 6 months old'), findsOneWidget,
        reason: "today's memory is too new for an ad opening");
    await tapOn(t, find.text('Break the seal'));
    await waitFor(t, find.text('Seal breaking. Opens in'),
        timeout: const Duration(seconds: 30), step: 'countdown (needs internet time)');
    await tapOn(t, find.text('Keep it sealed'));
    await waitFor(t, find.text('Want to open it early?'), step: 'cancelled break');
    await tapOn(t, find.text('Wait for the real date'));

    log('settings');
    await waitFor(t, find.text('Your vault'), step: 'back to vault');
    await tapOn(t, find.byTooltip('Settings'));
    await waitFor(t, find.text('BACKUP DRIVES'), step: 'settings screen');
    expect(find.text('Not linked'), findsOneWidget);
    await t.scrollUntilVisible(find.text('REMINDERS'), 200, scrollable: find.byType(Scrollable).first);
    await t.scrollUntilVisible(find.text('Export everything'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Export everything'), findsOneWidget);

    log('add test memories');
    await t.scrollUntilVisible(find.text('Add test memories'), 200,
        scrollable: find.byType(Scrollable).first);
    await tapOn(t, find.text('Add test memories'));
    await waitFor(t, find.textContaining('Remove '), step: 'test memories added');
    expect(VaultService.instance.entries.length, greaterThan(300));

    log('back to today: unlocked banner and reveal');
    // Like pressing Android's back button (the top bar has scrolled away).
    Future<void> back() async {
      t.state<NavigatorState>(find.byType(Navigator).first).maybePop();
      await t.pump(const Duration(milliseconds: 600));
    }
    await back();
    await waitFor(t, find.text('Your vault'), step: 'vault after test data');
    await back();
    await waitFor(t, find.text('A memory unlocked today'), step: 'unlocked banner on today');
    await tapOn(t, find.text('A memory unlocked today'));
    await waitFor(t, find.text('Your year in a line'), step: 'reveal screen');
    await shot(t, '5-reveal', settleMs: 2600);
    await t.scrollUntilVisible(find.text('THIS DAY IN OTHER YEARS'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('THIS DAY IN OTHER YEARS'), findsOneWidget);

    log('year in review PDF');
    final opened = YearBook.openEntries().length;
    expect(opened, greaterThan(20), reason: 'test memories older than a year are open');
    final pdf = await t.runAsync(() => YearBook.build());
    final size = await pdf!.length();
    log('book: $opened memories, ${size ~/ 1024} KB');
    expect(size, greaterThan(5000));
    expect(String.fromCharCodes((await pdf.readAsBytes()).take(5)), '%PDF-');

    log('store shots: vault and settings with test memories');
    t.state<NavigatorState>(find.byType(Navigator).first).maybePop();
    await t.pump(const Duration(milliseconds: 600));
    await waitFor(t, find.byTooltip('Your vault'), step: 'today again');
    await tapOn(t, find.byTooltip('Your vault'));
    await waitFor(t, find.text('Your vault'), step: 'vault for shot');
    await shot(t, '6-vault');
    await tapOn(t, find.byTooltip('Settings'));
    await waitFor(t, find.text('BACKUP DRIVES'), step: 'settings for shot');
    await shot(t, '7-settings');

    log('ALL STEPS PASSED');
  });
}
