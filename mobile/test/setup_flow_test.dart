import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:munshi/i18n.dart';
import 'package:munshi/main.dart';
import 'package:munshi/screens/setup.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('a distributor answers the setup questions and gets the right setup', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await store.load();
    lang = 'en';
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: SetupScreen()));

    Future<void> type(String text) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.tap(find.byIcon(Icons.send));
      await tester.pumpAndSettle();
    }
    Future<void> tapText(String t) async {
      await tester.tap(find.textContaining(t).last);
      await tester.pumpAndSettle();
    }

    await type('Rakesh Sharma');
    expect(find.textContaining('Rakesh ji'), findsOneWidget); // asks for the business name by first name
    await type('Sharma Distributors');
    await tapText('Distributor');
    await tapText('50+');
    await tapText('5 crore se zyada');
    expect(find.textContaining('IRN'), findsOneWidget); // e-invoice tip for large turnover
    await tapText('Haan, GST hai');
    await type('27AAAAA1111A1ZX'); // wrong checksum
    expect(find.textContaining('GSTIN'), findsWidgets);
    await type('27AAAAA1111A1ZW');
    // Distributor + large: every tool is pre-selected
    expect(tester.widget<FilterChip>(find.widgetWithText(FilterChip, tr('Orders aur credit limit'))).selected, isTrue);
    await tapText(tr('Aage'));
    await type('sharma@okaxis');
    await tapText(tr('Khali shuru karo'));
    expect(find.textContaining(tr('Ho gaya! Aapka Munshi taiyaar hai.')), findsOneWidget);
    await tapText(tr('Munshi shuru karein'));

    expect(store.shopName, 'Sharma Distributors');
    expect([store.firstName, store.lastName], ['Rakesh', 'Sharma']);
    expect([store.businessType, store.businessSize, store.turnover], ['distributor', 'large', 'gt5cr']);
    expect([store.gstRegistered, store.gstin, store.state, store.upi], [true, '27AAAAA1111A1ZW', 'Maharashtra', 'sharma@okaxis']);
    expect(store.features, {'khata', 'bills', 'stock', 'cash', 'orders'});
  });
}
