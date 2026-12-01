import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:munshi/app_lock.dart';
import 'package:munshi/i18n.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('PIN is stored as a salted, stretched hash', () {
    final a = hashPin('4826', 'salt-one', rounds: 50), b = hashPin('4826', 'salt-two', rounds: 50);
    expect(a, isNot(contains('4826')));
    expect(a, isNot(b)); // same PIN, other phone: different value
    expect(hashPin('4826', 'salt-one', rounds: 50), a);
  });

  test('easy PINs are refused, and wrong tries make you wait longer', () {
    for (final p in ['1111', '0000', '1234', '6789', '4321']) {
      expect(weakPin(p), isTrue, reason: p);
    }
    expect(weakPin('4826'), isFalse);
    expect(lockoutFor(4), Duration.zero);
    expect(lockoutFor(5), const Duration(seconds: 30));
    expect(lockoutFor(6), const Duration(seconds: 60));
    expect(lockoutFor(40), const Duration(minutes: 15));
  });

  test('check, lockout, relock after leaving the app, and turning it off', () async {
    SharedPreferences.setMockInitialValues({});
    TestWidgetsFlutterBinding.ensureInitialized();
    await appLock.load();
    expect(appLock.enabled, isFalse);
    await appLock.setPin('4826');
    expect(appLock.enabled, isTrue);
    expect(await appLock.check('4826'), isNull);
    expect(appLock.locked, isFalse);

    // Leaves the app; with "lock as soon as you leave" it is locked on return.
    await appLock.setAfter(0);
    appLock.didChangeAppLifecycleState(AppLifecycleState.paused);
    appLock.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(appLock.locked, isTrue);

    // A short trip with the 1-minute setting does not lock.
    expect(await appLock.check('4826'), isNull);
    await appLock.setAfter(60);
    appLock.didChangeAppLifecycleState(AppLifecycleState.paused);
    appLock.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(appLock.locked, isFalse);

    // Five wrong tries: a wait, during which even the right PIN is refused.
    for (var i = 0; i < 4; i++) {
      expect(await appLock.check('0000'), tr('Galat PIN'));
    }
    expect(await appLock.check('0000'), contains('30s'));
    expect(await appLock.check('4826'), isNotNull);

    // A fresh start (app killed and reopened) opens locked and remembers the PIN.
    final again = AppLock();
    await again.load();
    expect([again.enabled, again.locked], [true, true]);

    await appLock.disable();
    expect([appLock.enabled, appLock.locked], [false, false]);
  });

  test('a PIN set by the earlier build (12,000 rounds, not stored) still opens the app', () async {
    SharedPreferences.setMockInitialValues({'lock.hash': hashPin('4826', 'old-salt', rounds: 12000), 'lock.salt': 'old-salt'});
    final old = AppLock();
    await old.load();
    expect(await old.check('4826'), isNull);
    await old.setPin('5937'); // a new PIN uses the current, faster setting
    expect(await old.check('5937'), isNull);
  });

  testWidgets('the lock screen covers the app until the PIN is typed', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await appLock.load();
    await appLock.setPin('4826');
    appLock.locked = true;
    lang = 'en';
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => LockGate(child: child!),
      home: const Scaffold(body: Text('Sharma ji ₹2,510')),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Sharma ji ₹2,510'), findsNothing); // hidden while locked
    expect(find.text(tr('Munshi band hai')), findsOneWidget);

    Future<void> type(String pin) async {
      for (final d in pin.split('')) {
        await tester.tap(find.text(d));
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    await type('1111');
    expect(find.text(tr('Galat PIN')), findsOneWidget);
    await type('4826');
    expect(find.text('Sharma ji ₹2,510'), findsOneWidget);
    expect(find.text(tr('Munshi band hai')), findsNothing);
    await appLock.disable();
  });
}
