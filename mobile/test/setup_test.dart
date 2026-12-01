import 'package:flutter_test/flutter_test.dart';
import 'package:munshi/main.dart';
import 'package:munshi/screens/setup.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('setup defaults grow with the business', () {
    expect(defaultFeatures('retailer', 'micro', false), {'khata', 'stock'});
    expect(defaultFeatures('services', 'micro', true), {'khata', 'bills'});
    expect(defaultFeatures('distributor', 'large', true), {'khata', 'bills', 'stock', 'cash', 'orders'});
  });

  test('setup answers are saved, synced, and decide the tabs', () async {
    SharedPreferences.setMockInitialValues({});
    await store.load();
    expect(store.has('bills'), isTrue); // shops set up before this question keep every tab
    await store.setProfile(first: 'Rakesh', last: 'Sharma', type: 'retailer', gst: false, gstinValue: '', name: 'Sharma Kirana',
        size: 'micro', turnoverBand: 'lt40l', feats: {'khata', 'stock'}, upiId: 'sharma@okaxis');
    expect(store.has('bills'), isFalse);
    expect(store.has('stock'), isTrue);
    final w = store.toWire()['shop'] as Map;
    expect([w['size'], w['turnover'], w['features'], w['upi']], ['micro', 'lt40l', ['khata', 'stock'], 'sharma@okaxis']);
    await store.fromWire({'shop': {'name': 'X', 'size': 'large', 'features': ['khata', 'orders']}});
    expect(store.businessSize, 'large');
    expect(store.has('orders'), isTrue);
    expect(store.has('cash'), isFalse);
  });
}
