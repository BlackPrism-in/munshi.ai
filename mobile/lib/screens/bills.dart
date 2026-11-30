import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../bill_pdf.dart';
import '../i18n.dart';
import '../main.dart';
import '../store.dart';
import 'home.dart';

const gstRates = [0.0, 0.25, 3.0, 5.0, 12.0, 18.0, 28.0, 40.0];

// ---------------- Bills list ----------------
class BillsTab extends StatefulWidget {
  const BillsTab({super.key});
  @override
  State<BillsTab> createState() => _BillsTabState();
}

class _BillsTabState extends State<BillsTab> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final m0 = DateTime(now.year, now.month).millisecondsSinceEpoch;
    final month = store.bills.where((b) => b['kind'] == 'invoice' && b['status'] != 'cancelled' && (b['t'] as int) >= m0).toList();
    final list = store.bills.where((b) => _q.isEmpty || '${b['party']}'.toLowerCase().contains(_q) || '${b['no']}'.toLowerCase().contains(_q)).toList();
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'bill',
        onPressed: () => openBillEditor(context, 'invoice'),
        icon: const Icon(Icons.receipt_long),
        label: Text(tr('+ Naya bill').replaceFirst('+ ', '')),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 96), children: [
        Row(children: [
          _kpi(tr('Is mahine ki bikri'), rupees(month.fold<double>(0, (s, b) => s + numOf(b['total'])))),
          _kpi(tr('Is mahine GST'), rupees(month.fold<double>(0, (s, b) => s + numOf(b['cgst']) + numOf(b['sgst']) + numOf(b['igst'])))),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: OutlinedButton.icon(onPressed: () => openBillEditor(context, 'estimate'), icon: const Icon(Icons.request_quote_outlined), label: Text(tr('+ Estimate')))),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton.icon(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ItemsScreen())),
            icon: const Icon(Icons.inventory_2_outlined), label: Text(tr('Items')))),
        ]),
        const SizedBox(height: 10),
        TextField(decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: tr('Naam dhoondo')), onChanged: (v) => setState(() => _q = v.toLowerCase())),
        const SizedBox(height: 8),
        if (list.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Text(tr('Abhi koi bill nahi.'), textAlign: TextAlign.center)),
        for (final b in list) _billTile(context, b),
      ]),
    );
  }

  Widget _kpi(String l, String v) => Expanded(
        child: Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(l, style: const TextStyle(fontSize: 12, color: Colors.black54)),
          Text(v, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        ]))),
      );

  Widget _billTile(BuildContext context, Map<String, dynamic> b) {
    final cancelled = b['status'] == 'cancelled';
    final est = b['kind'] == 'estimate';
    final mode = est ? tr('Estimate') : b['mode'] == 'credit' ? tr('Udhaar') : b['mode'] == 'upi' ? 'UPI' : 'Cash';
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Opacity(
        opacity: cancelled ? .55 : 1,
        child: ListTile(
          leading: CircleAvatar(backgroundColor: brand.withValues(alpha: .12), child: Text(est ? 'E' : '₹', style: const TextStyle(color: brand, fontWeight: FontWeight.w800))),
          title: Text('${b['no']} · ${'${b['party']}'.isEmpty ? tr('Cash grahak') : b['party']}', style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text('${DateFormat('d MMM').format(DateTime.fromMillisecondsSinceEpoch(b['t'] as int))} · $mode${cancelled ? ' · ${tr('Cancelled')}' : ''}'),
          trailing: Text(rupees(numOf(b['total'])), style: TextStyle(fontWeight: FontWeight.w800, decoration: cancelled ? TextDecoration.lineThrough : null)),
          onTap: () => _actions(context, b),
        ),
      ),
    );
  }

  Future<void> _actions(BuildContext context, Map<String, dynamic> b) async {
    final cancelled = b['status'] == 'cancelled';
    await showModalBottomSheet(
      context: context,
      builder: (c) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(title: Text('${b['no']}', style: const TextStyle(fontWeight: FontWeight.w800)), subtitle: Text(rupees(numOf(b['total'])))),
        ListTile(leading: const Icon(Icons.picture_as_pdf), title: const Text('PDF share / print'), onTap: () { Navigator.pop(c); shareBillPdf(b); }),
        ListTile(leading: const Icon(Icons.chat, color: Color(0xFF25D366)), title: const Text('WhatsApp'), onTap: () { Navigator.pop(c); _whatsapp(b); }),
        if (b['kind'] == 'estimate' && !cancelled)
          ListTile(leading: const Icon(Icons.receipt_long), title: Text(tr('Bill banao')), onTap: () {
            Navigator.pop(c);
            final copy = Map<String, dynamic>.from(b)..remove('no')..['id'] = '${DateTime.now().microsecondsSinceEpoch}'..['mode'] = 'credit';
            openBillEditor(context, 'invoice', from: copy);
          }),
        if (!cancelled)
          ListTile(leading: const Icon(Icons.cancel_outlined, color: red), title: Text(tr('Cancel'), style: const TextStyle(color: red)), onTap: () async {
            Navigator.pop(c);
            final ok = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
              content: Text(tr('Yeh bill cancel karein? Udhaar aur stock wapas ho jayega.')),
              actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Nahi'))), FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('Haan')))]));
            if (ok == true) await store.cancelBill('${b['id']}');
          }),
      ])),
    );
  }

  void _whatsapp(Map<String, dynamic> b) {
    final lines = (b['lines'] as List).cast<Map>().map((l) => '• ${l['name']} ${_n(numOf(l['qty']))}${'${l['unit'] ?? ''}'.isEmpty ? '' : ' ${l['unit']}'} × ${rupees(numOf(l['rate']))} = ${rupees(numOf(l['amount']))}').join('\n');
    final gst = b['gstOn'] == true ? (b['inter'] == true ? 'IGST ${rupees(numOf(b['igst']))}\n' : 'CGST ${rupees(numOf(b['cgst']))} · SGST ${rupees(numOf(b['sgst']))}\n') : '';
    final upi = b['kind'] == 'invoice' && b['mode'] == 'credit' ? store.upiLink(numOf(b['total']), '${b['no']}') : '';
    final text = '*${store.shopName}* — ${b['kind'] == 'estimate' ? 'Estimate' : 'Bill'} ${b['no']}\n${'${b['party']}'.isEmpty ? '' : '${b['party']}\n'}$lines\n$gst*${tr('Kul')}: ${rupees(numOf(b['total']))}*${upi.isEmpty ? '' : '\n${tr('UPI se pay karein')}: $upi'}';
    openWhatsApp(store.parties[keyOf('${b['party']}')]?.phone ?? '', text);
  }
}

// ---------------- Bill / estimate editor ----------------
Future<void> openBillEditor(BuildContext context, String kind, {Map<String, dynamic>? from}) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => BillEditor(kind: kind, from: from)));

class BillEditor extends StatefulWidget {
  const BillEditor({super.key, required this.kind, this.from});
  final String kind;
  final Map<String, dynamic>? from;
  @override
  State<BillEditor> createState() => _BillEditorState();
}

class _BillEditorState extends State<BillEditor> {
  late final Map<String, dynamic> d = widget.from != null
      ? Map<String, dynamic>.from(widget.from!)
      : {'id': '${DateTime.now().microsecondsSinceEpoch}', 'kind': widget.kind, 'party': '', 'partyGstin': '', 'mode': 'credit', 'note': '', 'lines': <Map<String, dynamic>>[]};
  late final List<Map<String, dynamic>> lines = [for (final l in (d['lines'] as List)) Map<String, dynamic>.from(l)];
  late final _party = TextEditingController(text: '${d['party'] ?? ''}');
  late final _gstin = TextEditingController(text: '${d['partyGstin'] ?? ''}');
  late final _note = TextEditingController(text: '${d['note'] ?? ''}');
  DateTime _date = DateTime.now();
  String? _error;

  Map<String, dynamic> get _current => {...d, 'kind': widget.kind, 'party': _party.text.trim(), 'partyGstin': _gstin.text.trim().toUpperCase(), 'note': _note.text.trim(), 'lines': lines};

  Future<void> _editLine([int? i]) async {
    final l = i == null ? <String, dynamic>{'name': '', 'qty': 1.0, 'unit': '', 'rate': 0.0, 'gstRate': store.gstRegistered ? 5.0 : 0.0, 'hsn': ''} : Map<String, dynamic>.from(lines[i]);
    final name = TextEditingController(text: '${l['name']}'), qty = TextEditingController(text: _n(numOf(l['qty']))), unit = TextEditingController(text: '${l['unit']}');
    final rate = TextEditingController(text: numOf(l['rate']) == 0 ? '' : _n(numOf(l['rate']))), gst = TextEditingController(text: _n(numOf(l['gstRate']))), hsn = TextEditingController(text: '${l['hsn']}');
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(c).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Autocomplete<String>(
            initialValue: TextEditingValue(text: name.text),
            optionsBuilder: (v) => store.items.values.map((x) => x.name).where((n) => n.toLowerCase().contains(v.text.toLowerCase())),
            onSelected: (n) {
              name.text = n;
              final it = store.items[keyOf(n)];
              if (it != null) {
                unit.text = it.unit;
                if (it.price != null) rate.text = '${it.price}';
                if (it.gstRate != null) gst.text = '${it.gstRate}';
                hsn.text = it.hsn;
              }
            },
            fieldViewBuilder: (ctx, ctl, focus, submit) {
              ctl.addListener(() => name.text = ctl.text);
              return TextField(controller: ctl, focusNode: focus, autofocus: true, decoration: InputDecoration(labelText: tr('Item')));
            },
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: TextField(controller: qty, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: tr('Qty')))),
            const SizedBox(width: 8),
            Expanded(child: TextField(controller: unit, decoration: InputDecoration(labelText: tr('Unit')))),
            const SizedBox(width: 8),
            Expanded(child: TextField(controller: rate, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Rate ₹'))),
          ]),
          if (store.gstRegistered) ...[
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: DropdownButtonFormField<double>(
                initialValue: gstRates.contains(numOf(gst.text)) ? numOf(gst.text) : 5.0,
                decoration: const InputDecoration(labelText: 'GST %'),
                items: [for (final r in gstRates) DropdownMenuItem(value: r, child: Text('${r % 1 == 0 ? r.toInt() : r}%'))],
                onChanged: (v) => gst.text = '${v ?? 0}',
              )),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: hsn, keyboardType: TextInputType.number, maxLength: 8, decoration: const InputDecoration(labelText: 'HSN', counterText: ''))),
            ]),
          ],
          const SizedBox(height: 12),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Save'))),
        ]),
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    final line = {'name': name.text.trim(), 'qty': numOf(qty.text), 'unit': unit.text.trim(), 'rate': numOf(rate.text), 'gstRate': numOf(gst.text), 'hsn': hsn.text.trim()};
    setState(() => i == null ? lines.add(line) : lines[i] = line);
  }

  Future<void> _save() async {
    final cur = _current;
    if (lines.isEmpty) return setState(() => _error = tr('Kam se kam ek item jodiye'));
    if (widget.kind == 'invoice' && cur['mode'] == 'credit' && '${cur['party']}'.isEmpty) return setState(() => _error = tr('Udhaar bill ke liye grahak ka naam chahiye'));
    if ('${cur['partyGstin']}'.isNotEmpty && !gstinValid('${cur['partyGstin']}')) return setState(() => _error = tr('GSTIN sahi nahi lag raha. 15 akshar check karein.'));
    final today = DateUtils.isSameDay(_date, DateTime.now());
    cur['t'] = today ? DateTime.now().millisecondsSinceEpoch : DateTime(_date.year, _date.month, _date.day, 12).millisecondsSinceEpoch;
    final b = await store.saveBill(cur);
    if (!mounted) return;
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${b['no']} ✓'), action: SnackBarAction(label: 'PDF', onPressed: () => shareBillPdf(b))));
  }

  @override
  Widget build(BuildContext context) {
    final c = store.computeBill(_current);
    final customers = store.parties.values.where((p) => !p.isSupplier).map((p) => p.name).toList();
    return Scaffold(
      appBar: AppBar(title: Text(tr(widget.kind == 'estimate' ? 'Naya estimate' : 'Naya bill'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Autocomplete<String>(
          initialValue: TextEditingValue(text: _party.text),
          optionsBuilder: (v) => customers.where((n) => n.toLowerCase().contains(v.text.toLowerCase())),
          onSelected: (n) { _party.text = n; final g = store.parties[keyOf(n)]?.gstin ?? ''; if (g.isNotEmpty) setState(() => _gstin.text = g); },
          fieldViewBuilder: (ctx, ctl, focus, submit) {
            ctl.addListener(() => _party.text = ctl.text);
            return TextField(controller: ctl, focusNode: focus, decoration: InputDecoration(labelText: tr('Grahak'), hintText: tr('Cash grahak')));
          },
        ),
        const SizedBox(height: 10),
        TextField(controller: _gstin, maxLength: 15, textCapitalization: TextCapitalization.characters, onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'GSTIN (B2B, optional)', counterText: '')),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: OutlinedButton.icon(
            icon: const Icon(Icons.calendar_today, size: 18),
            label: Text(DateFormat('d MMM yyyy').format(_date)),
            onPressed: () async { final x = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: DateTime.now()); if (x != null) setState(() => _date = x); },
          )),
          if (widget.kind == 'invoice') ...[
            const SizedBox(width: 8),
            Expanded(child: DropdownButtonFormField<String>(
              initialValue: '${d['mode']}',
              decoration: InputDecoration(labelText: tr('Payment')),
              items: [DropdownMenuItem(value: 'credit', child: Text(tr('Udhaar'))), const DropdownMenuItem(value: 'cash', child: Text('Cash')), const DropdownMenuItem(value: 'upi', child: Text('UPI'))],
              onChanged: (v) => setState(() => d['mode'] = v ?? 'credit'),
            )),
          ],
        ]),
        const SizedBox(height: 12),
        for (var i = 0; i < lines.length; i++)
          Card(
            margin: const EdgeInsets.only(bottom: 6),
            child: ListTile(
              onTap: () => _editLine(i),
              title: Text('${lines[i]['name']}', style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('${_n(numOf(lines[i]['qty']))} ${lines[i]['unit']} × ${rupees(numOf(lines[i]['rate']))}${store.gstRegistered ? ' · GST ${_n(numOf(lines[i]['gstRate']))}%' : ''}'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(rupees(numOf(lines[i]['qty']) * numOf(lines[i]['rate']))),
                IconButton(icon: const Icon(Icons.close, size: 18), onPressed: () => setState(() => lines.removeAt(i))),
              ]),
            ),
          ),
        OutlinedButton.icon(onPressed: () => _editLine(), icon: const Icon(Icons.add), label: Text(tr('+ Item jodo').replaceFirst('+ ', ''))),
        const SizedBox(height: 10),
        TextField(controller: _note, decoration: const InputDecoration(labelText: 'Note')),
        const SizedBox(height: 14),
        Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(children: [
          _row(tr('Taxable'), rupees(numOf(c['taxable']))),
          if (c['gstOn'] == true && c['inter'] == true) _row('IGST', rupees(numOf(c['igst']))),
          if (c['gstOn'] == true && c['inter'] != true) _row('CGST', rupees(numOf(c['cgst']))),
          if (c['gstOn'] == true && c['inter'] != true) _row('SGST', rupees(numOf(c['sgst']))),
          if (numOf(c['roundOff']) != 0) _row(tr('Round off'), '${numOf(c['roundOff']) < 0 ? '−' : ''}${rupees(numOf(c['roundOff']))}'),
          const Divider(),
          _row(tr('Kul'), rupees(numOf(c['total'])), big: true),
        ]))),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: const TextStyle(color: red))),
        const SizedBox(height: 12),
        FilledButton(onPressed: _save, style: FilledButton.styleFrom(padding: const EdgeInsets.all(14)), child: Text(tr('Save'))),
      ]),
    );
  }

  Widget _row(String l, String v, {bool big = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [Expanded(child: Text(l, style: TextStyle(fontSize: big ? 18 : 14))), Text(v, style: TextStyle(fontSize: big ? 20 : 14, fontWeight: big ? FontWeight.w800 : FontWeight.w600))]),
      );
}

// ---------------- Items catalogue ----------------
class ItemsScreen extends StatelessWidget {
  const ItemsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final items = store.items.entries.toList()..sort((a, b) => a.value.name.compareTo(b.value.name));
        return Scaffold(
          appBar: AppBar(title: Text(tr('Items'))),
          floatingActionButton: FloatingActionButton.extended(onPressed: () => editItem(context, null), icon: const Icon(Icons.add), label: Text(tr('+ Naya item').replaceFirst('+ ', ''))),
          body: items.isEmpty
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(tr('Stock khaali hai. Supplier ke bill ki photo lo ya “Stock jodo” dabao.'), textAlign: TextAlign.center)))
              : ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 96), children: [
                  for (final e in items)
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        onTap: () => editItem(context, e.key),
                        leading: CircleAvatar(backgroundColor: brand.withValues(alpha: .12), child: Text(e.value.name.substring(0, 1).toUpperCase(), style: const TextStyle(color: brand))),
                        title: Text(e.value.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text([
                          if (e.value.price != null) '₹${e.value.price}/${e.value.unit.isEmpty ? 'pc' : e.value.unit}',
                          if (e.value.gstRate != null) 'GST ${e.value.gstRate}%',
                          if (e.value.hsn.isNotEmpty) 'HSN ${e.value.hsn}',
                        ].join(' · ').ifEmpty(tr('Price aur GST jodne ke liye dabayein'))),
                        trailing: Text('${_n(e.value.qty)} ${e.value.unit}${e.value.low ? '\n${tr('Kam hai — order karein').split(' — ').first}' : ''}',
                            textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.w800, color: e.value.low ? red : Colors.black87)),
                      ),
                    ),
                ]),
        );
      },
    );
  }
}

String _n(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

Future<void> editItem(BuildContext context, String? key) async {
  final it = key == null ? null : store.items[key];
  final name = TextEditingController(text: it?.name ?? ''), unit = TextEditingController(text: it?.unit ?? '');
  final qty = TextEditingController(text: it == null ? '' : _n(it.qty)), price = TextEditingController(text: it?.price?.toString() ?? '');
  final cost = TextEditingController(text: it?.cost?.toString() ?? ''), hsn = TextEditingController(text: it?.hsn ?? '');
  final low = TextEditingController(text: _n(it?.lowAt ?? 5));
  double? gst = it?.gstRate;
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (c) => StatefulBuilder(builder: (c, set) => Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(c).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('Items'), style: Theme.of(c).textTheme.titleLarge),
        const SizedBox(height: 10),
        TextField(controller: name, enabled: key == null, autofocus: key == null, decoration: InputDecoration(labelText: tr('Naam'))),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: TextField(controller: unit, decoration: InputDecoration(labelText: tr('Unit')))),
          const SizedBox(width: 8),
          Expanded(child: TextField(controller: qty, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: InputDecoration(labelText: tr('Stock')))),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: TextField(controller: price, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Bikri rate ₹'))),
          const SizedBox(width: 8),
          Expanded(child: TextField(controller: cost, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Kharid rate ₹'))),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: DropdownButtonFormField<double?>(
            initialValue: gstRates.contains(gst) ? gst : null,
            decoration: const InputDecoration(labelText: 'GST %'),
            items: [const DropdownMenuItem<double?>(value: null, child: Text('—')), for (final r in gstRates) DropdownMenuItem<double?>(value: r, child: Text('${r % 1 == 0 ? r.toInt() : r}%'))],
            onChanged: (v) => set(() => gst = v),
          )),
          const SizedBox(width: 8),
          Expanded(child: TextField(controller: hsn, keyboardType: TextInputType.number, maxLength: 8, decoration: const InputDecoration(labelText: 'HSN/SAC', counterText: ''))),
          const SizedBox(width: 8),
          Expanded(child: TextField(controller: low, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Kam stock alert'))),
        ]),
        const SizedBox(height: 12),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Save'))),
      ]),
    )),
  );
  if (ok != true || name.text.trim().isEmpty) return;
  final k = key ?? keyOf(name.text);
  final item = store.items.putIfAbsent(k, () => Item(name: name.text.trim()));
  item.unit = unit.text.trim();
  item.price = price.text.trim().isEmpty ? null : numOf(price.text);
  item.cost = cost.text.trim().isEmpty ? null : numOf(cost.text);
  item.gstRate = gst;
  item.hsn = hsn.text.replaceAll(RegExp(r'\D'), '');
  item.lowAt = numOf(low.text);
  if (qty.text.trim().isNotEmpty) {
    final diff = numOf(qty.text) - item.qty;
    if (diff != 0) store.apply({'type': 'update_stock', 'item': item.name, 'qty': diff, 'unit': item.unit, 'note': 'Stock adjust'}, 'manual');
  }
  await store.save();
}
