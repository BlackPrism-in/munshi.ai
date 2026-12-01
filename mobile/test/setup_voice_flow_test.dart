import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:munshi/i18n.dart';
import 'package:munshi/main.dart';
import 'package:munshi/screens/setup.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('the whole setup can be answered by voice, in Hindi', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(loadI18n); // real asset I/O, outside the fake clock
    await store.load();
    lang = 'hi';
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: SetupScreen()));
    await tester.pumpAndSettle();

    Future<void> say(String words) async {
      setupHeardForTest!(words);
      await tester.pumpAndSettle();
    }

    await say('राकेश शर्मा');
    await say('शर्मा किराना स्टोर');
    await say('मेरी किराना दुकान है');
    await say('मैं अकेला चलाता हूँ');
    await say('करीब 30 लाख');
    expect(find.textContaining('20 लाख'), findsOneWidget); // the GST tip for small turnover is on screen
    await say('कुछ भी'); // not understood: Munshi says so and waits
    expect(find.text(tr('Samajh nahi aaya. Dobara boliye ya neeche chuniye.')), findsOneWidget);
    await say('नहीं');
    await say('कैशबुक भी चाहिए'); // adds the cashbook, then asks if anything else
    await say('आगे');
    await say('बाद में');
    await say('खाली शुरू करो');
    await say('हाँ');

    expect([store.firstName, store.lastName, store.shopName], ['राकेश', 'शर्मा', 'शर्मा किराना स्टोर']);
    expect([store.businessType, store.businessSize, store.turnover, store.gstRegistered, store.upi], ['retailer', 'micro', 'lt40l', false, '']);
    expect(store.features, {'khata', 'stock', 'cash'});
  });
}
