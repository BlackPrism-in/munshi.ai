import 'package:flutter_test/flutter_test.dart';
import 'package:munshi/i18n.dart';
import 'package:munshi/main.dart';
import 'package:munshi/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Every WhatsApp reminder and statement ends with the "Sent with Munshi" line and the app link.
void main() {
  test('reminder and statement carry the Munshi link, in the customer language', () async {
    SharedPreferences.setMockInitialValues({});
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadI18n();
    await store.load();
    store.loadSample();
    final p = store.parties.values.first;
    for (final l in ['', 'en', 'hi']) {
      p.lang = l;
      final r = store.reminderText(p);
      expect(r, endsWith(Store.shareUrl));
      expect(store.statementText(p), endsWith(Store.shareUrl));
      expect(r, isNot(contains('sent_with_munshi')));
    }
    p.lang = 'hi';
    expect(store.reminderText(p), contains('Munshi से भेजा गया'));
  });
}
