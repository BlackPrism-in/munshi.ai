import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../i18n.dart';
import '../main.dart';
import '../phase_c.dart';
import '../store.dart';
import 'ai_entry.dart';
import 'home.dart';

/// Ledger page for one customer or supplier (Khatabook's customer screen + AI entry).
class PartyScreen extends StatelessWidget {
  const PartyScreen({super.key, required this.partyKey});
  final String partyKey;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final p = store.parties[partyKey];
        if (p == null) return Scaffold(body: Center(child: Text(tr('Party nahi mili'))));
        final (w, tone) = p.words;
        final sorted = [...p.entries]..sort((a, b) => a.t.compareTo(b.t));
        double run = 0;
        final rows = [for (final e in sorted) (e, run = ((run + e.delta) * 100).round() / 100)].reversed.toList();
        return Scaffold(
          appBar: AppBar(
            title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.name),
              Text('${tr(p.isSupplier ? 'Supplier' : 'Grahak')} · ${p.entries.length} ${tr('entries')}${p.due.isNotEmpty ? ' · ${tr('due')} ${fmtDue(p.due)}' : ''}',
                  style: TextStyle(fontSize: 12, color: context.mc.muted)),
            ]),
            actions: [
              if (p.phone.isNotEmpty) IconButton(icon: Icon(Icons.call), onPressed: () => launchUrl(Uri.parse('tel:${p.phone}'))),
              IconButton(icon: Icon(Icons.edit), tooltip: tr('Mobile number'), onPressed: () => _editPhone(context, p)),
            ],
          ),
          body: ListView(padding: EdgeInsets.fromLTRB(12, 12, 12, 24), children: [
            Card(
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(tr(w), style: TextStyle(fontSize: 14))),
                    Text(rupees(p.balance), style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: tone > 0 ? context.mc.recv : tone < 0 ? context.mc.pay : context.mc.muted)),
                  ]),
                  SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    if (p.balance > 0 && !p.isSupplier)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: context.mc.wa, foregroundColor: context.mc.onWa),
                        onPressed: () => p.phone.isEmpty ? _editPhone(context, p) : remindNow(p, context),
                        icon: Icon(Icons.chat, size: 18), label: Text(tr('Reminder')),
                      ),
                    OutlinedButton.icon(onPressed: () => openWhatsApp(p.phone, store.statementText(p)), icon: Icon(Icons.share, size: 18), label: Text(tr('Statement'))),
                    OutlinedButton.icon(onPressed: () => voiceEntry(context, party: p.name), icon: Icon(Icons.mic, size: 18), label: Text(tr('Bolo'))),
                    OutlinedButton.icon(onPressed: () => photoEntry(context, khataPage: false, party: p.name), icon: Icon(Icons.receipt_long, size: 18), label: Text(tr('Bill'))),
                  ]),
                  const SizedBox(height: 8),
                  Row(children: [
                    Icon(Icons.translate, size: 18, color: context.mc.muted),
                    const SizedBox(width: 6),
                    // The dropdown takes the leftover width and shortens its label, so long words never push the row off screen
                    Expanded(
                      child: DropdownButton<String>(
                        value: p.lang,
                        isExpanded: true,
                        underline: const SizedBox.shrink(),
                        items: [
                          DropdownMenuItem(value: '', child: Text(tr('App jaisi'), overflow: TextOverflow.ellipsis)),
                          for (final l in langNames.entries) DropdownMenuItem(value: l.key, child: Text(l.value, overflow: TextOverflow.ellipsis)),
                        ],
                        onChanged: (v) { p.lang = v ?? ''; store.save(); },
                      ),
                    ),
                    if (!p.isSupplier)
                      Flexible(
                        child: TextButton.icon(
                          icon: Icon(Icons.speed, size: 18, color: p.overLimit ? context.mc.recv : null),
                          label: Text(p.limit > 0 ? '${tr('limit')} ${rupees(p.limit)}' : tr('Credit limit'),
                              overflow: TextOverflow.ellipsis, style: TextStyle(color: p.overLimit ? context.mc.recv : null)),
                          onPressed: () => _editLimit(context, p),
                        ),
                      ),
                  ]),
                ]),
              ),
            ),
            SizedBox(height: 10),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Row(children: [
                Expanded(flex: 5, child: Text(tr('Entry'), style: TextStyle(fontWeight: FontWeight.w700))),
                Expanded(flex: 3, child: Text(tr('Diye'), textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.w700, color: context.mc.recv))),
                Expanded(flex: 3, child: Text(tr('Mile'), textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.w700, color: context.mc.pay))),
              ]),
            ),
            if (rows.isEmpty) Padding(padding: EdgeInsets.all(24), child: Text(tr('Koi entry nahi. Neeche Diye ya Mile dabao.'), textAlign: TextAlign.center)),
            for (final (e, bal) in rows)
              Card(
                margin: EdgeInsets.only(bottom: 6),
                child: InkWell(
                  onLongPress: () => _delete(context, p, e),
                  child: Padding(
                    padding: EdgeInsets.all(10),
                    child: Row(children: [
                      Expanded(flex: 5, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${shortDate(e.t)} · ${tr(labels[e.type] ?? e.type)}', style: TextStyle(fontWeight: FontWeight.w600)),
                        Text([
                          if (e.item.isNotEmpty) '${e.item}${e.qty != 0 ? ' ${e.qty.abs() == e.qty.abs().roundToDouble() ? e.qty.abs().toInt() : e.qty.abs()} ${e.unit}' : ''}',
                          if (e.note.isNotEmpty) e.note,
                          if (e.due.isNotEmpty) '${tr('due')} ${fmtDue(e.due)}',
                          'Bal ${rupees(bal)}',
                          'via ${e.source}',
                        ].join(' · '), style: TextStyle(fontSize: 12, color: context.mc.muted)),
                      ])),
                      Expanded(flex: 3, child: Text(e.delta > 0 ? rupees(e.delta) : '', textAlign: TextAlign.right, style: TextStyle(color: context.mc.recv, fontWeight: FontWeight.w700))),
                      Expanded(flex: 3, child: Text(e.delta < 0 ? rupees(e.delta) : '', textAlign: TextAlign.right, style: TextStyle(color: context.mc.pay, fontWeight: FontWeight.w700))),
                    ]),
                  ),
                ),
              ),
            if (rows.isNotEmpty) Padding(padding: EdgeInsets.all(8), child: Text(tr('Entry delete karne ke liye dabaye rakhein'), textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: context.mc.muted))),
          ]),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(children: [
                Expanded(child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: context.mc.gaveBtn, foregroundColor: Colors.white, padding: EdgeInsets.all(16)),
                  onPressed: () => _entry(context, p, 'gave'),
                  child: Text('${tr(p.isSupplier ? 'Paise diye' : 'Udhaar diya')}\n${tr('(You gave)')}', textAlign: TextAlign.center),
                )),
                SizedBox(width: 10),
                Expanded(child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: context.mc.gotBtn, foregroundColor: Colors.white, padding: EdgeInsets.all(16)),
                  onPressed: () => _entry(context, p, 'got'),
                  child: Text('${tr(p.isSupplier ? 'Maal liya' : 'Paise mile')}\n${tr('(You got)')}', textAlign: TextAlign.center),
                )),
              ]),
            ),
          ),
        );
      },
    );
  }

  Future<void> _entry(BuildContext context, Party p, String dir) async {
    final amt = TextEditingController(), note = TextEditingController();
    var date = DateTime.now();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('${tr(dir == 'gave' ? 'Diye' : 'Mile')} — ${p.name}', style: Theme.of(ctx).textTheme.titleLarge?.copyWith(color: dir == 'gave' ? context.mc.recv : context.mc.pay)),
            SizedBox(height: 12),
            TextField(controller: amt, autofocus: true, keyboardType: TextInputType.number, style: TextStyle(fontSize: 24),
                decoration: InputDecoration(prefixText: '₹ ', labelText: tr('Rakam'))),
            SizedBox(height: 10),
            TextField(controller: note, decoration: InputDecoration(labelText: tr('Note (item, bill no.)'))),
            SizedBox(height: 10),
            OutlinedButton.icon(
              icon: Icon(Icons.calendar_today, size: 18),
              label: Text(DateFormat('d MMM yyyy').format(date)),
              onPressed: () async {
                final d = await showDatePicker(context: ctx, initialDate: date, firstDate: DateTime(2020), lastDate: DateTime.now());
                if (d != null) set(() => date = d);
              },
            ),
            SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: dir == 'gave' ? context.mc.recv : context.mc.pay, padding: EdgeInsets.all(14)),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr('Save')),
            ),
          ]),
        ),
      ),
    );
    final a = numOf(amt.text);
    if (ok != true || a <= 0) return;
    final today = DateUtils.isSameDay(date, DateTime.now());
    store.apply({
      'type': dir, 'party': p.name, 'amount': a, 'note': note.text.trim(),
      't': today ? DateTime.now().millisecondsSinceEpoch : DateTime(date.year, date.month, date.day, 12).millisecondsSinceEpoch,
    }, 'manual');
    await store.save();
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${tr(dir == 'gave' ? 'Diye' : 'Mile')} ${rupees(a)} ✓')));
    if (dir == 'gave' && !p.isSupplier && context.mounted) await checkLimits(context, [p.name]);
  }

  Future<void> _delete(BuildContext context, Party p, Entry e) async {
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
      title: Text(tr('Entry delete karein?')),
      content: Text('${tr(labels[e.type] ?? e.type)} ${rupees(e.delta)} · ${shortDate(e.t)}\n${tr('Balance aur stock wapas ho jayega.')}'),
      actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Nahi'))), FilledButton(style: FilledButton.styleFrom(backgroundColor: context.mc.gaveBtn, foregroundColor: Colors.white), onPressed: () => Navigator.pop(c, true), child: Text(tr('Delete')))],
    ));
    if (ok == true) await store.deleteEntry(p, e);
  }

  Future<void> _editPhone(BuildContext context, Party p) async {
    final c = TextEditingController(text: p.phone);
    final ok = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      title: Text('${p.name} ka mobile'),
      content: TextField(controller: c, autofocus: true, keyboardType: TextInputType.phone, decoration: InputDecoration(prefixText: '+91 ')),
      actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Cancel'))), FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('Save')))],
    ));
    if (ok == true) { p.phone = c.text.trim(); await store.save(); }
  }

  Future<void> _editLimit(BuildContext context, Party p) async {
    final c = TextEditingController(text: p.limit > 0 ? p.limit.toStringAsFixed(0) : '');
    final ok = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      title: Text('${tr('Credit limit')} — ${p.name}'),
      content: TextField(controller: c, autofocus: true, keyboardType: TextInputType.number,
          decoration: InputDecoration(prefixText: '₹ ', hintText: tr('No limit'), helperText: tr('Isse zyada udhaar par owner se approval'))),
      actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Cancel'))), FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('Save')))],
    ));
    if (ok == true) { p.limit = numOf(c.text).abs(); await store.save(); }
  }
}
