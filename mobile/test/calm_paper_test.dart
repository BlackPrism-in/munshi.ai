import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:munshi/i18n.dart';
import 'package:munshi/main.dart';
import 'package:munshi/screens/home.dart';
import 'package:munshi/screens/party.dart';
import 'package:munshi/store.dart';
import 'package:munshi/ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The "Calm paper" screens lay out without overflow on small and normal phones, in light and dark, in English and Hindi.
void main() {
  Future<void> pump(WidgetTester tester, Widget home, {required Brightness b, required Size size}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: munshiTheme(b), home: home));
    await tester.pump();
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
  });

  for (final l in ['en', 'hi']) {
    for (final b in Brightness.values) {
      for (final size in const [Size(320, 640), Size(393, 852)]) {
        testWidgets('dashboard and ledger: $l, ${b.name}, ${size.width.toInt()} px', (tester) async {
          await tester.runAsync(loadI18n);
          await store.load();
          store.loadSample();
          lang = l;
          await pump(tester, const HomeScreen(), b: b, size: size);
          expect(tester.takeException(), isNull);
          // the list builds lazily: scroll each part into view, checking layout at every step
          final list = find.byType(Scrollable).first;
          for (final part in [find.byType(MoneyHero), find.byType(StatStrip), find.byType(Initials).first]) {
            await tester.scrollUntilVisible(part, 120, scrollable: list);
            expect(part, findsWidgets);
            expect(tester.takeException(), isNull);
          }
          await tester.scrollUntilVisible(find.byType(MoneyHero), -120, scrollable: list);
          // the money card uses the theme's money colours
          final c = b == Brightness.dark ? MunshiColors.dark : MunshiColors.light;
          final get = tester.widget<Text>(find.text(rupees(store.totalReceive)).first);
          expect(get.style?.color, c.recv);

          final key = store.parties.keys.first;
          await pump(tester, PartyScreen(partyKey: key), b: b, size: size);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
