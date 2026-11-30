import 'package:flutter_test/flutter_test.dart';
import 'package:munshi/main.dart';
import 'package:munshi/sync.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> e(String id, int t, num delta) => {'id': id, 't': t, 'type': 'add_credit', 'amount': delta.abs(), 'delta': delta};

void main() {
  test('merge unions entries, honours deletions, keeps highest invoice counter', () {
    final local = {
      'shop': {'name': 'Sharma Store', 'seq': {'invoice:26-27': 3}},
      'parties': {'ramesh': {'name': 'Ramesh', 'phone': '', 'entries': [e('a', 1, 100), e('b', 2, 50)]}},
      'bills': [{'id': 'b1', 't': 5, 'status': 'cancelled'}],
      'cash': [{'id': 'c1', 't': 1}],
      'deleted': ['x'],
      'updatedAt': 20,
      'log': [1],
    };
    final remote = {
      'shop': {'name': 'Sharma Store', 'seq': {'invoice:26-27': 5}},
      'parties': {'ramesh': {'name': 'Ramesh', 'phone': '98', 'entries': [e('a', 1, 100), e('x', 3, 999), e('c', 4, -30)]}},
      'bills': [{'id': 'b1', 't': 5, 'status': 'ok'}, {'id': 'b2', 't': 6}],
      'cash': [{'id': 'c2', 't': 2}],
      'deleted': [],
      'updatedAt': 10,
      'bench': [],
    };
    final m = mergeWire(local, remote);
    final p = (m['parties'] as Map)['ramesh'] as Map;
    expect((p['entries'] as List).map((x) => x['id']), ['a', 'b', 'c']);
    expect(p['balance'], 120);
    expect(p['phone'], '98');
    expect((m['shop'] as Map)['seq'], {'invoice:26-27': 5});
    expect((m['bills'] as List).map((b) => '${b['id']}:${b['status']}'), ['b2:null', 'b1:cancelled']);
    expect((m['cash'] as List).length, 2);
    expect(m['log'], [1]);
    expect(m['updatedAt'], 20);
  });

  test('toWire / fromWire round trip keeps the profile and web-only keys', () async {
    SharedPreferences.setMockInitialValues({});
    await store.load();
    await store.fromWire({
      'shop': {'name': 'Gupta Kirana', 'gst': true, 'gstin': '09AAACG1234F1Z5', 'upi': 'g@upi', 'seq': {'invoice:26-27': 7}},
      'parties': {'sita': {'name': 'Sita', 'entries': [e('1', 1, 200)]}},
      'log': ['kept'],
    });
    expect(store.shopName, 'Gupta Kirana');
    expect(store.gstRegistered, true);
    expect(store.parties['sita']!.balance, 200);
    final w = store.toWire();
    expect(w['log'], ['kept']);
    expect((w['shop'] as Map)['seq'], {'invoice:26-27': 7});
    expect(((w['parties'] as Map)['sita'] as Map)['balance'], 200);
  });
}
