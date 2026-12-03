// Phase C — what Khatabook doesn't do (same rules as the web's phase-c.js):
// shop figures for voice questions, smart collections, credit limits with owner approval, GSTR-1 and purchase-GST exports.
import 'package:flutter/material.dart';

import 'api.dart';
import 'i18n.dart';
import 'main.dart';
import 'screens/home.dart' show openWhatsApp;
import 'store.dart';
import 'sync.dart';

const _day = 86400000;
double _r2(num n) => (n * 100).round() / 100;
String _state(String gstin) => RegExp(r'^\d{2}').hasMatch(gstin) ? gstin.substring(0, 2) : '';

/// Rupee figures for today / this week (from Monday) / this month / last month, plus dues and low stock.
/// Sent with every AI call so "Is hafte kitna wasool hua?" gets a real answer.
Map<String, dynamic> shopStats([DateTime? now]) {
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day).millisecondsSinceEpoch;
  final periods = {
    'today': (today, 1 << 62),
    'week': (today - (n.weekday - 1) * _day, 1 << 62),
    'month': (DateTime(n.year, n.month).millisecondsSinceEpoch, 1 << 62),
    'last_month': (DateTime(n.year, n.month - 1).millisecondsSinceEpoch, DateTime(n.year, n.month).millisecondsSinceEpoch),
  };
  final out = <String, dynamic>{};
  for (final MapEntry(key: name, value: (a, b)) in periods.entries) {
    bool inP(int t) => t >= a && t < b;
    final es = [for (final p in store.parties.values) for (final e in p.entries) if (inP(e.t)) (e, p)];
    final bills = store.bills.where((x) => x['kind'] == 'invoice' && x['status'] != 'cancelled' && inP(x['t'] as int));
    final cash = store.cash.where((c) => inP(c['t'] as int));
    double sum<T>(Iterable<T> xs, double Function(T) f) => _r2(xs.fold(0.0, (s, x) => s + f(x)));
    out[name] = {
      'received': sum(es.where((r) => !r.$2.isSupplier && r.$1.delta < 0), (r) => r.$1.amount),
      'credit': sum(es.where((r) => !r.$2.isSupplier && r.$1.delta > 0 && r.$1.type != 'import_khata'), (r) => r.$1.amount),
      'sales_bills': sum(bills, (x) => numOf(x['total'])),
      'gst_collected': sum(bills, (x) => numOf(x['cgst']) + numOf(x['sgst']) + numOf(x['igst'])),
      'purchases': sum(es.where((r) => r.$1.type == 'add_purchase'), (r) => r.$1.amount),
      'expenses': sum(cash.where((c) => c['dir'] == 'out' && '${c['category'] ?? ''}'.isNotEmpty), (c) => numOf(c['amount'])),
      'cash_in': sum(cash.where((c) => c['dir'] == 'in'), (c) => numOf(c['amount'])),
    };
  }
  final cust = store.parties.values.where((p) => !p.isSupplier && p.balance > 0).toList()..sort((a, b) => b.balance.compareTo(a.balance));
  out['to_collect'] = _r2(cust.fold(0.0, (s, p) => s + p.balance));
  out['to_pay'] = _r2(store.parties.values.where((p) => p.balance < 0).fold(0.0, (s, p) => s - p.balance));
  out['top_dues'] = [for (final p in cust.take(5)) {'name': p.name, 'balance': p.balance}];
  out['low_stock'] = [for (final i in store.items.values.where((i) => i.low).take(10)) {'name': i.name, 'qty': i.qty, 'unit': i.unit}];
  out['open_orders'] = store.bills.where((x) => x['order'] == true && x['status'] == 'active').length;
  return out;
}

class Collect {
  Collect(this.key, this.party, this.score, this.why, this.hour);
  final String key, why;
  final Party party;
  final double score;
  final int? hour;
}

int? _modeHour(Iterable<Entry> pays) {
  final c = <int, int>{};
  for (final e in pays) {
    final h = DateTime.fromMillisecondsSinceEpoch(e.t).hour;
    c[h] = (c[h] ?? 0) + 1;
  }
  if (c.isEmpty) return null;
  final top = c.entries.reduce((a, b) => a.value >= b.value ? a : b);
  return top.value >= 2 ? top.key : null;
}

String hourText(int? h) => h == null ? tr('10–12 baje') : '${h % 12 == 0 ? 12 : h % 12} ${h < 12 ? 'AM' : 'PM'} ${tr('ke aaspaas')}';

/// Who to remind today: biggest, oldest and overdue dues first; skips anyone reminded in the last 2 days.
List<Collect> collections({int limit = 6}) {
  final now = DateTime.now().millisecondsSinceEpoch, today = todayIso();
  final shopHour = _modeHour(store.parties.values.expand((p) => p.entries.where((e) => e.delta < 0)));
  final list = <Collect>[];
  store.parties.forEach((k, p) {
    if (p.isSupplier || p.balance <= 0 || now - p.reminded < 2 * _day) return;
    final pays = p.entries.where((e) => e.delta < 0);
    final last = pays.isEmpty ? 0 : pays.map((e) => e.t).reduce((a, b) => a > b ? a : b);
    final idle = ((now - (last == 0 ? p.created : last)) / _day).round();
    final overdue = p.due.isNotEmpty && p.due.compareTo(today) < 0;
    final score = p.balance * (overdue ? 2 : 1) * (1 + (idle > 60 ? 60 : idle) / 30) * (p.overLimit ? 1.5 : 1);
    final why = overdue
        ? '${tr('due')} ${fmtDue(p.due)}'
        : p.overLimit
            ? tr('Limit se upar')
            : last == 0
                ? tr('Abhi tak koi payment nahi')
                : idle < 3
                    ? tr('Haal hi mein kuch payment aaya')
                    : '$idle ${tr('din se payment nahi')}';
    list.add(Collect(k, p, score, why, _modeHour(pays) ?? shopHour));
  });
  list.sort((a, b) => b.score.compareTo(a.score));
  return list.take(limit).toList();
}

/// Payment reminder. When the server can send from Munshi's WhatsApp number (approved template with a
/// "Get Munshi" button: the growth loop), it goes from there; otherwise, or if that fails, from the shop's own WhatsApp.
Future<void> remindNow(Party p, [BuildContext? context]) async {
  p.reminded = DateTime.now().millisecondsSinceEpoch;
  await store.save();
  if (cloud.reminders && store.token != null && p.phone.isNotEmpty) {
    try {
      await Api.post('/api/remind', {
        'phone': p.phone, 'name': p.name, 'shop': store.shopName.isEmpty ? 'Munshi' : store.shopName,
        'amount': rupees(p.balance), 'due': p.due.isNotEmpty ? fmtDue(p.due) : '', 'lang': p.lang.isNotEmpty ? p.lang : lang,
      });
      if (context != null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Munshi ne WhatsApp par reminder bhej diya'))));
      }
      return;
    } catch (_) { /* fall back to the shop's own WhatsApp */ }
  }
  await openWhatsApp(p.phone, store.reminderText(p));
}

/// After an udhaar entry: if a customer is now over their credit limit, offer to ask the owner on WhatsApp.
Future<void> checkLimits(BuildContext context, Iterable<String> names) async {
  final over = {for (final n in names) keyOf(n)}.map((k) => store.parties[k]).whereType<Party>().where((p) => p.overLimit).toList();
  if (over.isEmpty || !context.mounted) return;
  final lines = over.map((p) => '${p.name}: ${rupees(p.balance)} (${tr('limit')} ${rupees(p.limit)})').join('\n');
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      icon: Icon(Icons.warning_amber_rounded, color: context.mc.accent),
      title: Text(tr('Credit limit se upar')),
      content: Text('$lines\n\n${tr('Owner se WhatsApp par approval maangein?')}'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Nahi'))),
        FilledButton.icon(icon: const Icon(Icons.chat), label: Text(tr('Approval maango')), onPressed: () => Navigator.pop(d, true)),
      ],
    ),
  );
  if (ok == true) {
    await openWhatsApp(store.shopPhone, '${tr('Approval chahiye')} — ${store.shopName.isEmpty ? 'Munshi' : store.shopName}\n$lines\n${tr('Kya udhaar aage dein?')}');
  }
}

String _pos(String code) => code.isEmpty ? '' : '$code-${gstStates[code] ?? ''}';

/// GSTR-1 tables as in the GST offline tool: B2B invoices, B2CS summary, HSN summary.
({List<List<Object?>> b2b, List<List<Object?>> b2cs, List<List<Object?>> hsn, int bills}) gstr1Rows(int a, int b) {
  final shopState = _state(store.gstin);
  final bills = store.bills.where((x) => x['kind'] == 'invoice' && x['status'] != 'cancelled' && (x['t'] as int) >= a && (x['t'] as int) < b).toList();
  final b2b = <List<Object?>>[
    ['GSTIN/UIN of Recipient', 'Receiver Name', 'Invoice Number', 'Invoice date', 'Invoice Value', 'Place Of Supply', 'Reverse Charge', 'Invoice Type', 'Rate', 'Taxable Value', 'Integrated Tax', 'Central Tax', 'State/UT Tax'],
  ];
  final b2cs = <String, Map<String, dynamic>>{}, hsn = <String, Map<String, dynamic>>{};
  for (final x in bills) {
    final pg = '${x['partyGstin'] ?? ''}';
    final ps = _state(pg).isEmpty ? shopState : _state(pg);
    final inter = x['inter'] == true;
    final byRate = <double, List<double>>{};
    for (final l in (x['lines'] as List).cast<Map>()) {
      final r = numOf(l['gstRate']), amt = numOf(l['amount']), t = numOf(l['tax']);
      final g = byRate.putIfAbsent(r, () => [0, 0]);
      g[0] += amt;
      g[1] += t;
      final h = hsn.putIfAbsent('${l['hsn'] ?? ''}|$r', () => {'hsn': '${l['hsn'] ?? ''}', 'desc': '${l['name']}', 'uqc': '${l['unit'] ?? ''}'.isEmpty ? 'OTH' : '${l['unit']}'.toUpperCase(),
        'qty': 0.0, 'value': 0.0, 'taxable': 0.0, 'igst': 0.0, 'cgst': 0.0, 'sgst': 0.0, 'rate': r});
      h['qty'] += numOf(l['qty']);
      h['taxable'] += amt;
      h['value'] += amt + t;
      if (inter) { h['igst'] += t; } else { h['cgst'] += t / 2; h['sgst'] += t / 2; }
    }
    byRate.forEach((rate, g) {
      final igst = inter ? g[1] : 0.0, half = inter ? 0.0 : g[1] / 2;
      if (pg.isNotEmpty) {
        final d = DateTime.fromMillisecondsSinceEpoch(x['t'] as int);
        b2b.add([pg, x['party'], x['no'], '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}', x['total'], _pos(ps), 'N', 'Regular B2B', _fmt(rate), _r2(g[0]), _r2(igst), _r2(half), _r2(half)]);
      } else {
        final s = b2cs.putIfAbsent('$ps|$rate', () => {'pos': _pos(ps), 'rate': rate, 'taxable': 0.0, 'igst': 0.0, 'cgst': 0.0, 'sgst': 0.0});
        s['taxable'] += g[0];
        s['igst'] += igst;
        s['cgst'] += half;
        s['sgst'] += half;
      }
    });
  }
  return (
    bills: bills.length,
    b2b: b2b,
    b2cs: [
      ['Type', 'Place Of Supply', 'Rate', 'Taxable Value', 'Integrated Tax', 'Central Tax', 'State/UT Tax'],
      for (final s in b2cs.values) ['OE', s['pos'], _fmt(s['rate']), _r2(s['taxable']), _r2(s['igst']), _r2(s['cgst']), _r2(s['sgst'])],
    ],
    hsn: [
      ['HSN', 'Description', 'UQC', 'Total Quantity', 'Total Value', 'Rate', 'Taxable Value', 'Integrated Tax', 'Central Tax', 'State/UT Tax'],
      for (final h in hsn.values) [h['hsn'], h['desc'], h['uqc'], _fmt(h['qty']), _r2(h['value']), _fmt(h['rate']), _r2(h['taxable']), _r2(h['igst']), _r2(h['cgst']), _r2(h['sgst'])],
    ],
  );
}

/// Purchase register with GST from supplier-bill photos: the input tax credit the CA claims.
List<List<Object?>> itcRows(int a, int b) {
  final shopState = _state(store.gstin);
  final rows = <List<Object?>>[
    ['Supplier', 'Supplier GSTIN', 'Invoice no', 'Date', 'Invoice value', 'Taxable value', 'IGST', 'CGST', 'SGST', 'Place of supply'],
  ];
  for (final p in store.parties.values) {
    for (final e in p.entries) {
      if (e.type != 'add_purchase' || e.t < a || e.t >= b) continue;
      final st = _state(e.gstin);
      final inter = shopState.isNotEmpty && st.isNotEmpty && st != shopState;
      final d = DateTime.fromMillisecondsSinceEpoch(e.t);
      rows.add([p.name, e.gstin, e.invoiceNo, '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}', e.amount,
        e.taxable != 0 ? e.taxable : (e.tax != 0 ? _r2(e.amount - e.tax) : ''), inter ? e.tax : 0, inter ? 0 : _r2(e.tax / 2), inter ? 0 : _r2(e.tax / 2), _pos(st.isEmpty ? shopState : st)]);
    }
  }
  return rows;
}

String _fmt(Object? v) {
  final d = numOf(v);
  return d == d.roundToDouble() ? d.toInt().toString() : d.toString();
}
