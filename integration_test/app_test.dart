// Walks through the app like a first-time user, on a real Android emulator.
// Run by .github/workflows/build-apk.yml (ci/emulator_test.sh).
//
// Emulators have no fingerprint, so the fingerprint check is faked as
// "accepted". Everything else is real: key creation, encryption, files,
// sealing rules, server time and navigation.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:one_line_a_day/game/memory_game.dart';
import 'package:one_line_a_day/main.dart' as app;
import 'package:one_line_a_day/models/entry.dart';
import 'package:one_line_a_day/screens/secure_setup_screen.dart';
import 'package:one_line_a_day/services/auth.dart';
import 'package:one_line_a_day/services/reminders.dart';
import 'package:one_line_a_day/services/vault_service.dart';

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

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('first launch → setup → seal today → vault → break seal → your data',
      (t) async {
    Auth.debugOverride = (_) async => true;
    Auth.debugBiometricsReady = true;
    Reminders.disabled = true;

    await app.main();

    log('onboarding');
    await waitFor(t, find.text('Personal media.\nNot social media.'), step: 'onboarding');
    await tapOn(t, find.text('Next'));
    await waitFor(t, find.text('Sealed for a year'), step: 'onboarding 2');
    await tapOn(t, find.text('Next'));
    await waitFor(t, find.text('Only you can open it'), step: 'onboarding 3');
    await tapOn(t, find.text('Get started'));

    log('backup choice');
    await waitFor(t, find.text('Where should your backup live?'), step: 'backup screen');
    await tapOn(t, find.text('This phone only'));
    await tapOn(t, find.text('Continue without backup'));

    log('lock your vault: keys, recovery phrase and the 2-word check');
    await waitFor(t, find.text('Lock your vault'), step: 'lock your vault');
    final sw = Stopwatch()..start();
    await waitGone(t, find.text('Making your keys…'), timeout: const Duration(seconds: 180));
    log('keys made in ${sw.elapsed.inSeconds}s');
    await tapOn(t, find.text('Show'));
    expect(find.text('••••••'), findsNothing, reason: 'words should be visible after Show');
    await tapOn(t, find.byType(CheckboxListTile));
    await tapOn(t, find.text('Open my vault'));
    await waitFor(t, find.text('Quick check'), step: 'phrase check');
    final words = SecureSetupScreen.debugLastWords!;
    int pos(String key) => int.parse(t
            .widget<TextField>(find.byKey(Key(key)))
            .decoration!
            .labelText!
            .replaceAll('Word ', '')) -
        1;
    // First a wrong answer: must be refused.
    await t.enterText(find.byKey(const Key('check-a')), 'wrong');
    await t.enterText(find.byKey(const Key('check-b')), 'words');
    await tapOn(t, find.text('Check'));
    await waitFor(t, find.textContaining("don't match"), step: 'wrong words refused');
    await t.pump(const Duration(seconds: 4)); // let the message go
    await tapOn(t, find.text('Open my vault'));
    await waitFor(t, find.text('Quick check'), step: 'phrase check again');
    await t.enterText(find.byKey(const Key('check-a')), words[pos('check-a')]);
    await t.enterText(find.byKey(const Key('check-b')), words[pos('check-b')]);
    await tapOn(t, find.text('Check'));

    log('today screen: write first, then seal');
    await waitFor(t, find.text('How was today, in one line?'), step: 'today screen');
    expect(find.textContaining('Remind me on'), findsOneWidget);
    expect(find.text('Play'), findsNothing, reason: 'game card comes after sealing');
    await t.enterText(find.byType(TextField).first, 'Testing the app on an emulator.');
    await t.pump(const Duration(milliseconds: 300));
    await tapOn(t, find.textContaining('Seal until'));
    await waitFor(t, find.text('Seal today?'), step: 'seal dialog');
    await tapOn(t, find.text('Seal it'));
    await waitFor(t, find.text('Sealed'), step: 'seal animation');
    await waitGone(t, find.text('Sealed'), timeout: const Duration(seconds: 8));
    await waitFor(t, find.text("Today's line is sealed"), step: 'sealed card');
    expect(VaultService.instance.entries.length, 1);
    expect(VaultService.instance.entries.first.text, 'Testing the app on an emulator.');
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
    await t.scrollUntilVisible(find.text('THIS DAY IN OTHER YEARS'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('THIS DAY IN OTHER YEARS'), findsOneWidget);

    log('ALL STEPS PASSED');
  });
}
