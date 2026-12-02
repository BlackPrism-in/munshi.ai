import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../i18n.dart';
import '../main.dart';
import '../store.dart';
import '../ui.dart';

const expenseCategories = ['Kiraya', 'Bijli-paani', 'Salary', 'Transport', 'Chai-nashta', 'Maal kharid', 'Marammat', 'Other'];

/// Daily cashbook: opening, in, out, closing (Khatabook's Cashbook) with expense categories (Khatabook's Expenses).
class CashbookTab extends StatefulWidget {
  const CashbookTab({super.key});
  @override
  State<CashbookTab> createState() => _CashbookTabState();
}

class _CashbookTabState extends State<CashbookTab> {
  DateTime _day = DateTime.now();

  @override
  Widget build(BuildContext context) {
    final d0 = startOfDay(_day), d1 = d0 + 86400000;
    double signed(Map c) => c['dir'] == 'in' ? numOf(c['amount']) : -numOf(c['amount']);
    final opening = store.cash.where((c) => (c['t'] as int) < d0).fold<double>(0, (s, c) => s + signed(c));
    final today = store.cash.where((c) => (c['t'] as int) >= d0 && (c['t'] as int) < d1).toList()..sort((a, b) => (b['t'] as int).compareTo(a['t'] as int));
    final cin = today.where((c) => c['dir'] == 'in').fold<double>(0, (s, c) => s + numOf(c['amount']));
    final cout = today.where((c) => c['dir'] == 'out').fold<double>(0, (s, c) => s + numOf(c['amount']));
    return Scaffold(
      floatingActionButton: Row(mainAxisSize: MainAxisSize.min, children: [
        FloatingActionButton.extended(heroTag: 'cin', backgroundColor: context.mc.gotBtn, foregroundColor: Colors.white, onPressed: () => _add('in'), icon: Icon(Icons.south_west), label: Text(tr('Aaya (In)'))),
        const SizedBox(width: 10),
        FloatingActionButton.extended(heroTag: 'cout', backgroundColor: context.mc.gaveBtn, foregroundColor: Colors.white, onPressed: () => _add('out'), icon: Icon(Icons.north_east), label: Text(tr('Gaya (Out)'))),
      ]),
      body: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 96), children: [
        Row(children: [
          IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => _day = _day.subtract(const Duration(days: 1)))),
          Expanded(child: OutlinedButton.icon(
            icon: const Icon(Icons.calendar_today, size: 18),
            label: Text(DateFormat('EEE, d MMM yyyy').format(_day)),
            onPressed: () async { final x = await showDatePicker(context: context, initialDate: _day, firstDate: DateTime(2020), lastDate: DateTime.now()); if (x != null) setState(() => _day = x); },
          )),
          IconButton(icon: const Icon(Icons.chevron_right), onPressed: DateUtils.isSameDay(_day, DateTime.now()) ? null : () => setState(() => _day = _day.add(const Duration(days: 1)))),
        ]),
        StatGrid([
          (tr('Opening'), _amt(opening), null),
          (tr('Aaya (In)'), _amt(cin), context.mc.pay),
          (tr('Gaya (Out)'), _amt(cout), context.mc.recv),
          (tr('Closing'), _amt(opening + cin - cout), null),
        ]),
        const SizedBox(height: 10),
        if (today.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Text(tr('Is din koi entry nahi.'), textAlign: TextAlign.center)),
        for (final c in today)
          Card(
            margin: const EdgeInsets.only(bottom: 6),
            child: ListTile(
              leading: Icon(c['dir'] == 'in' ? Icons.south_west : Icons.north_east, color: c['dir'] == 'in' ? context.mc.pay : context.mc.recv),
              title: Text('${c['note'] ?? ''}'.isEmpty ? tr(c['dir'] == 'in' ? 'Cash aaya' : 'Cash gaya') : '${c['note']}'),
              subtitle: Text([
                DateFormat('h:mm a').format(DateTime.fromMillisecondsSinceEpoch(c['t'] as int)),
                if (c['mode'] == 'upi') 'UPI',
                if ('${c['category'] ?? ''}'.isNotEmpty) '${tr('Kharcha')}: ${c['category']}',
              ].join(' · ')),
              trailing: Text('${c['dir'] == 'in' ? '+' : '−'}${rupees(numOf(c['amount']))}', style: TextStyle(fontWeight: FontWeight.w800, color: c['dir'] == 'in' ? context.mc.pay : context.mc.recv)),
              onLongPress: c['ref'] != null ? null : () async {
                final ok = await showDialog<bool>(context: context, builder: (dd) => AlertDialog(content: Text(tr('Entry delete karein?')),
                    actions: [TextButton(onPressed: () => Navigator.pop(dd, false), child: Text(tr('Nahi'))), FilledButton(onPressed: () => Navigator.pop(dd, true), child: Text(tr('Delete')))]));
                if (ok == true) await store.deleteCash('${c['id']}');
              },
            ),
          ),
      ]),
    );
  }

  String _amt(double v) => '${v < 0 ? '−' : ''}${rupees(v)}';

  Future<void> _add(String dir) async {
    final amt = TextEditingController(), note = TextEditingController();
    String mode = 'cash', cat = '';
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(builder: (c, set) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(c).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr(dir == 'in' ? 'Cash aaya' : 'Cash gaya'), style: Theme.of(c).textTheme.titleLarge?.copyWith(color: dir == 'in' ? context.mc.pay : context.mc.recv)),
          const SizedBox(height: 10),
          TextField(controller: amt, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true), style: const TextStyle(fontSize: 24), decoration: InputDecoration(prefixText: '₹ ', labelText: tr('Rakam'))),
          const SizedBox(height: 8),
          TextField(controller: note, decoration: InputDecoration(labelText: tr('Note (item, bill no.)'))),
          const SizedBox(height: 8),
          SegmentedButton<String>(segments: const [ButtonSegment(value: 'cash', label: Text('Cash')), ButtonSegment(value: 'upi', label: Text('UPI'))], selected: {mode}, onSelectionChanged: (s) => set(() => mode = s.first)),
          if (dir == 'out') ...[
            const SizedBox(height: 10),
            Text(tr('Kharcha'), style: const TextStyle(fontWeight: FontWeight.w600)),
            Wrap(spacing: 6, children: [for (final x in expenseCategories) ChoiceChip(label: Text(x), selected: cat == x, onSelected: (s) => set(() => cat = s ? x : ''))]),
          ],
          const SizedBox(height: 12),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: dir == 'in' ? context.mc.pay : context.mc.recv), onPressed: () => Navigator.pop(c, true), child: Text(tr('Save'))),
        ]),
      )),
    );
    final a = numOf(amt.text);
    if (ok != true || a <= 0) return;
    final today = DateUtils.isSameDay(_day, DateTime.now());
    await store.addCash(dir: dir, amount: a, note: note.text.trim(), mode: mode, category: cat,
        t: today ? null : DateTime(_day.year, _day.month, _day.day, 12).millisecondsSinceEpoch);
  }
}
