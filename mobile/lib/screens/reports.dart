import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../i18n.dart';
import '../main.dart';
import '../phase_c.dart';
import '../store.dart';
import 'home.dart';

/// Khatabook-style transaction report: any period, one party or all, Excel (CSV) export; plus GST sales register.
class ReportsTab extends StatefulWidget {
  const ReportsTab({super.key});
  @override
  State<ReportsTab> createState() => _ReportsTabState();
}

class _ReportsTabState extends State<ReportsTab> {
  late DateTime _from = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _to = DateTime.now();
  String _party = '';

  void _quick(String k) {
    final n = DateTime.now();
    setState(() {
      _to = n;
      switch (k) {
        case 'today': _from = n;
        case 'week': _from = n.subtract(Duration(days: n.weekday - 1));
        case 'month': _from = DateTime(n.year, n.month);
        case 'last': _from = DateTime(n.year, n.month - 1); _to = DateTime(n.year, n.month, 0);
        case 'fy': _from = DateTime(n.month >= 4 ? n.year : n.year - 1, 4);
      }
    });
  }

  ({List<(Entry, Party)> rows, List<Map<String, dynamic>> bills, List<Map<String, dynamic>> cash}) _data() {
    final a = startOfDay(_from), b = startOfDay(_to) + 86400000;
    final rows = <(Entry, Party)>[
      for (final e in store.parties.entries)
        if (_party.isEmpty || e.key == _party)
          for (final x in e.value.entries)
            if (x.t >= a && x.t < b) (x, e.value),
    ]..sort((x, y) => x.$1.t.compareTo(y.$1.t));
    final bills = store.bills.where((x) => x['kind'] == 'invoice' && x['status'] != 'cancelled' && (x['t'] as int) >= a && (x['t'] as int) < b && (_party.isEmpty || keyOf('${x['party']}') == _party)).toList();
    final cash = _party.isEmpty ? store.cash.where((c) => (c['t'] as int) >= a && (c['t'] as int) < b).toList() : <Map<String, dynamic>>[];
    return (rows: rows, bills: bills, cash: cash);
  }

  Future<void> _shareCsv(String name, List<List<Object?>> rows) => _shareFiles({name: rows}, name);

  Future<void> _shareFiles(Map<String, List<List<Object?>>> files, String text) async {
    final dir = await getTemporaryDirectory();
    final out = <XFile>[];
    for (final MapEntry(key: name, value: rows) in files.entries) {
      final body = rows.map((r) => r.map((c) => '"${'${c ?? ''}'.replaceAll('"', '""')}"').join(',')).join('\n');
      final f = File('${dir.path}/$name');
      await f.writeAsString('﻿$body');
      out.add(XFile(f.path, mimeType: 'text/csv'));
    }
    await SharePlus.instance.share(ShareParams(files: out, text: text));
  }

  void _snack(String s) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  String _iso(int t) => DateFormat('yyyy-MM-dd').format(DateTime.fromMillisecondsSinceEpoch(t));

  @override
  Widget build(BuildContext context) {
    final d = _data();
    double s(bool Function(Entry e, Party p) f) => d.rows.where((r) => f(r.$1, r.$2)).fold(0.0, (t, r) => t + r.$1.amount);
    final kpis = [
      (tr('Udhaar diya'), s((e, p) => !p.isSupplier && e.delta > 0 && e.type != 'import_khata'), red),
      (tr('Paise mile'), s((e, p) => !p.isSupplier && e.delta < 0), green),
      (tr('Bikri (bills)'), d.bills.fold<double>(0, (t, x) => t + numOf(x['total'])), Colors.black87),
      (tr('GST (bills)'), d.bills.fold<double>(0, (t, x) => t + numOf(x['cgst']) + numOf(x['sgst']) + numOf(x['igst'])), Colors.black87),
      (tr('Maal liya'), s((e, p) => e.type == 'add_purchase'), Colors.black87),
      (tr('Kharcha'), d.cash.where((c) => c['dir'] == 'out' && '${c['category'] ?? ''}'.isNotEmpty).fold<double>(0, (t, c) => t + numOf(c['amount'])), red),
    ];
    final parties = store.parties.entries.toList()..sort((a, b) => a.value.name.compareTo(b.value.name));
    final from = DateFormat('yyyy-MM-dd').format(_from), to = DateFormat('yyyy-MM-dd').format(_to);
    return ListView(padding: const EdgeInsets.all(12), children: [
      Row(children: [
        Expanded(child: OutlinedButton(onPressed: () async { final x = await showDatePicker(context: context, initialDate: _from, firstDate: DateTime(2020), lastDate: DateTime.now()); if (x != null) setState(() => _from = x); }, child: Text('Start: ${DateFormat('d MMM yy').format(_from)}'))),
        const SizedBox(width: 8),
        Expanded(child: OutlinedButton(onPressed: () async { final x = await showDatePicker(context: context, initialDate: _to, firstDate: DateTime(2020), lastDate: DateTime.now()); if (x != null) setState(() => _to = x); }, child: Text('End: ${DateFormat('d MMM yy').format(_to)}'))),
      ]),
      const SizedBox(height: 6),
      Wrap(spacing: 6, children: [
        for (final q in [('today', 'Aaj'), ('week', 'Is hafte'), ('month', 'Is mahine'), ('last', 'Pichhla mahina'), ('fy', 'Is saal (FY)')])
          ActionChip(label: Text(tr(q.$2)), onPressed: () => _quick(q.$1)),
      ]),
      const SizedBox(height: 6),
      DropdownButtonFormField<String>(
        initialValue: _party,
        isExpanded: true,
        decoration: InputDecoration(labelText: tr('Grahak')),
        items: [DropdownMenuItem(value: '', child: Text(tr('Sab grahak, sab entries'))), for (final p in parties) DropdownMenuItem(value: p.key, child: Text('${p.value.name}${p.value.isSupplier ? ' (supplier)' : ''}'))],
        onChanged: (v) => setState(() => _party = v ?? ''),
      ),
      const SizedBox(height: 10),
      GridView.count(
        crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), childAspectRatio: 2.4, mainAxisSpacing: 8, crossAxisSpacing: 8,
        children: [
          for (final k in kpis)
            Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(k.$1, style: const TextStyle(fontSize: 12, color: Colors.black54)),
              Text(rupees(k.$2), style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: k.$3)),
            ]))),
        ],
      ),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(icon: const Icon(Icons.table_view), label: Text(tr('Excel download')), onPressed: () => _shareCsv('munshi-report-$from-to-$to.csv', [
          ['Date', 'Party', 'Type', 'Entry', 'Gave (₹)', 'Got (₹)', 'Item', 'Qty', 'Note'],
          for (final r in d.rows) [_iso(r.$1.t), r.$2.name, r.$2.kind, labels[r.$1.type] ?? r.$1.type, r.$1.delta > 0 ? r.$1.delta : '', r.$1.delta < 0 ? -r.$1.delta : '', r.$1.item, r.$1.qty == 0 ? '' : r.$1.qty, r.$1.note],
        ])),
        OutlinedButton.icon(icon: const Icon(Icons.receipt), label: const Text('GST sales register'), onPressed: d.bills.isEmpty ? null : () => _shareCsv('munshi-sales-register-$from-to-$to.csv', [
          ['Invoice no', 'Date', 'Buyer', 'Buyer GSTIN', 'Place of supply', 'Taxable value', 'CGST', 'SGST', 'IGST', 'Invoice value'],
          for (final b in d.bills) [b['no'], _iso(b['t'] as int), b['party'], b['partyGstin'], '${b['partyGstin'] ?? ''}'.length >= 2 ? '${b['partyGstin']}'.substring(0, 2) : (store.gstin.length >= 2 ? store.gstin.substring(0, 2) : ''), b['taxable'], b['cgst'], b['sgst'], b['igst'], b['total']],
        ])),
        OutlinedButton.icon(icon: const Icon(Icons.account_balance_wallet_outlined), label: Text(tr('Cashbook Excel')), onPressed: () {
          final all = [...store.cash]..sort((a, b) => (a['t'] as int).compareTo(b['t'] as int));
          final a = startOfDay(_from), b = startOfDay(_to) + 86400000;
          var bal = all.where((c) => (c['t'] as int) < a).fold<double>(0, (s2, c) => s2 + (c['dir'] == 'in' ? numOf(c['amount']) : -numOf(c['amount'])));
          _shareCsv('munshi-cashbook-$from-to-$to.csv', [
            ['Date', 'In (₹)', 'Out (₹)', 'Mode', 'Category', 'Note', 'Balance (₹)'], ['', '', '', '', '', 'Opening', bal],
            for (final c in all.where((c) => (c['t'] as int) >= a && (c['t'] as int) < b))
              () { bal += c['dir'] == 'in' ? numOf(c['amount']) : -numOf(c['amount']); return [_iso(c['t'] as int), c['dir'] == 'in' ? c['amount'] : '', c['dir'] == 'out' ? c['amount'] : '', c['mode'] ?? 'cash', c['category'] ?? '', c['note'], bal]; }(),
          ]);
        }),
        OutlinedButton.icon(icon: const Icon(Icons.account_balance_outlined), label: Text(tr('GSTR-1 (CA ke liye)')), onPressed: () async {
          final g = gstr1Rows(startOfDay(_from), startOfDay(_to) + 86400000);
          if (g.bills == 0) return _snack(tr('Is samay mein koi GST bill nahi.'));
          await _shareFiles({'gstr1-b2b-$from-to-$to.csv': g.b2b, 'gstr1-b2cs-$from-to-$to.csv': g.b2cs, 'gstr1-hsn-$from-to-$to.csv': g.hsn}, 'GSTR-1 $from – $to');
        }),
        OutlinedButton.icon(icon: const Icon(Icons.shopping_cart_checkout), label: Text(tr('Kharid GST (ITC)')), onPressed: () async {
          final rows = itcRows(startOfDay(_from), startOfDay(_to) + 86400000);
          if (rows.length < 2) return _snack(tr('Is samay mein koi kharid bill nahi.'));
          await _shareCsv('munshi-purchase-gst-$from-to-$to.csv', rows);
        }),
      ]),
      const SizedBox(height: 12),
      if (d.rows.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text(tr('Is samay mein koi entry nahi.'), textAlign: TextAlign.center)),
      for (final r in d.rows.reversed.take(150))
        Card(
          margin: const EdgeInsets.only(bottom: 6),
          child: ListTile(
            dense: true,
            title: Text('${r.$2.name} · ${tr(labels[r.$1.type] ?? r.$1.type)}'),
            subtitle: Text(DateFormat('d MMM yyyy').format(DateTime.fromMillisecondsSinceEpoch(r.$1.t))),
            trailing: Text(rupees(r.$1.delta), style: TextStyle(fontWeight: FontWeight.w800, color: r.$1.delta > 0 ? red : green)),
          ),
        ),
      if (store.overdue.isNotEmpty) ...[
        const SizedBox(height: 10),
        Text('${tr('Due nikal gaya')} (${store.overdue.length})', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        for (final p in store.overdue)
          Card(margin: const EdgeInsets.only(top: 8), child: ListTile(
            title: Text(p.name), subtitle: Text('${tr('due')} ${fmtDue(p.due)}'),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(rupees(p.balance), style: const TextStyle(color: red, fontWeight: FontWeight.w800)),
              IconButton(icon: const Icon(Icons.chat, color: Color(0xFF25D366)), onPressed: () => openWhatsApp(p.phone, store.reminderText(p))),
            ]),
          )),
      ],
    ]);
  }
}
