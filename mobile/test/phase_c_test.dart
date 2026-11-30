import 'package:flutter_test/flutter_test.dart';
import 'package:munshi/main.dart';
import 'package:munshi/phase_c.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await store.load();
    await store.fromWire({
      'shop': {'name': 'Sharma Store', 'gst': true, 'gstin': '27AAAAA1111A1ZW'},
      'items': {'atta': {'name': 'atta', 'unit': 'kg', 'qty': 100, 'price': 45, 'gstRate': 5, 'hsn': '1101'}},
    });
  });

  test('GSTR-1: B2B for buyers with GSTIN (IGST across states), B2CS + HSN summaries', () async {
    await store.saveBill({'kind': 'invoice', 'party': 'Patel Traders', 'partyGstin': '24AAAAA2222B1Z5', 'mode': 'credit',
      'lines': [{'name': 'atta', 'hsn': '1101', 'qty': 10.0, 'unit': 'kg', 'rate': 45.0, 'gstRate': 5.0}]});
    await store.saveBill({'kind': 'invoice', 'party': '', 'partyGstin': '', 'mode': 'cash',
      'lines': [{'name': 'atta', 'hsn': '1101', 'qty': 2.0, 'unit': 'kg', 'rate': 45.0, 'gstRate': 5.0}]});
    final g = gstr1Rows(0, DateTime.now().millisecondsSinceEpoch + 86400000);
    expect(g.bills, 2);
    expect(g.b2b.length, 2);
    expect(g.b2b[1].sublist(9), [450, 22.5, 0, 0]); // taxable, IGST, CGST, SGST
    expect(g.b2cs[1], ['OE', '27-Maharashtra', '5', 90, 0, 2.25, 2.25]);
    expect(g.hsn[1][0], '1101');
    expect(g.hsn[1][3], '12');
  });

  test('Purchase GST register splits CGST/SGST for a same-state supplier', () {
    store.apply({'type': 'add_purchase', 'party': 'Gupta Traders', 'amount': 1050, 'gstin': '27BBBBB2222B1Z1', 'invoice_no': 'G-77', 'taxable': 1000, 'tax': 50}, 'photo');
    final rows = itcRows(0, DateTime.now().millisecondsSinceEpoch + 1000);
    expect(rows[1].sublist(0, 3), ['Gupta Traders', '27BBBBB2222B1Z1', 'G-77']);
    expect(rows[1].sublist(5, 9), [1000.0, 0, 25.0, 25.0]);
  });

  test('Voice orders become one estimate per customer without touching balances', () async {
    final made = await store.saveOrders([
      {'type': 'add_order', 'party': 'Verma ji', 'item': 'atta', 'qty': 10, 'unit': 'kg', 'rate': 0},
      {'type': 'add_order', 'party': 'Verma ji', 'item': 'cheeni', 'qty': 5, 'unit': 'kg', 'rate': 44},
    ]);
    expect(made.length, 1);
    expect(made.first['kind'], 'estimate');
    expect((made.first['lines'] as List).map((l) => l['rate']), [45.0, 44]); // atta price from the catalogue
    expect(store.parties['verma ji'], isNull);
  });

  test('Collections rank overdue and over-limit customers, skip recently reminded', () {
    store.apply({'type': 'add_credit', 'party': 'Ramesh', 'amount': 500, 'due_date': '2020-01-01'}, 'manual');
    store.apply({'type': 'add_credit', 'party': 'Sita', 'amount': 3000}, 'manual');
    store.apply({'type': 'add_credit', 'party': 'Ali', 'amount': 9000}, 'manual');
    store.parties['ali']!.reminded = DateTime.now().millisecondsSinceEpoch;
    store.parties['sita']!.limit = 1000;
    final c = collections();
    expect(c.map((x) => x.party.name), ['Sita', 'Ramesh']);
    expect(c.first.why, 'Limit se upar');
    final s = shopStats();
    expect((s['today'] as Map)['credit'], 12500);
    expect(s['to_collect'], 12500);
  });
}
