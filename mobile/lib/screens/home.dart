import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../i18n.dart';
import '../main.dart';
import '../store.dart';
import 'ai_entry.dart';
import 'login.dart';
import 'onboarding.dart';
import 'party.dart';

Future<void> openWhatsApp(String phone, String text) async {
  final d = phone.replaceAll(RegExp(r'\D'), '');
  final to = d.length == 10 ? '91$d' : d;
  await launchUrl(Uri.parse('https://wa.me/$to?text=${Uri.encodeComponent(text)}'), mode: LaunchMode.externalApplication);
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(store.shopName, style: TextStyle(fontWeight: FontWeight.w700)),
            Text(tr('Aapki awaaz, aapka hisaab'), style: TextStyle(fontSize: 12, color: Colors.white70)),
          ]),
        ),
        body: [DashboardTab(key: ValueKey(0)), StockTab(key: ValueKey(1)), ReportsTab(key: ValueKey(2)), MoreTab(key: ValueKey(3))][_tab],
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: [
            NavigationDestination(icon: Icon(Icons.menu_book_outlined), selectedIcon: Icon(Icons.menu_book), label: tr('Khata')),
            NavigationDestination(icon: Icon(Icons.inventory_2_outlined), selectedIcon: Icon(Icons.inventory_2), label: tr('Stock')),
            NavigationDestination(icon: Icon(Icons.bar_chart_outlined), selectedIcon: Icon(Icons.bar_chart), label: tr('Reports')),
            NavigationDestination(icon: Icon(Icons.more_horiz), label: tr('More')),
          ],
        ),
      ),
    );
  }
}

// ---------------- Dashboard ----------------
class DashboardTab extends StatefulWidget {
  const DashboardTab({super.key});
  @override
  State<DashboardTab> createState() => _DashboardTabState();
}

class _DashboardTabState extends State<DashboardTab> {
  String _kind = 'customer';
  String _q = '';
  bool _overdueOnly = false;

  @override
  Widget build(BuildContext context) {
    final all = store.parties.entries.toList();
    final nCust = all.where((e) => !e.value.isSupplier).length;
    final nSup = all.length - nCust;
    final list = all
        .where((e) => (e.value.kind == 'supplier') == (_kind == 'supplier'))
        .where((e) => _q.isEmpty || e.key.contains(keyOf(_q)))
        .where((e) => !_overdueOnly || e.value.overdue)
        .toList()
      ..sort((a, b) => b.value.lastT.compareTo(a.value.lastT));
    final t = Theme.of(context).textTheme;

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add',
        onPressed: () => _addParty(context),
        icon: Icon(Icons.person_add_alt_1),
        label: Text(tr(_kind == 'supplier' ? 'Supplier jodo' : 'Grahak jodo')),
      ),
      body: ListView(padding: EdgeInsets.fromLTRB(12, 12, 12, 96), children: [
        if (!store.profileComplete)
          Card(
            color: const Color(0xFFFFF3CD),
            margin: const EdgeInsets.only(bottom: 12),
            child: ListTile(
              leading: const Icon(Icons.storefront, color: brand),
              title: Text(tr('Business profile adhoora hai.'), style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(tr('Naam, business type aur GST jodiye.')),
              trailing: FilledButton(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SetupScreen(editing: true))),
                child: Text(tr('Poora karein')),
              ),
            ),
          ),
        // Summary card (Khatabook: "You will get / You will give")
        Card(
          child: Padding(
            padding: EdgeInsets.all(14),
            child: Column(children: [
              Row(children: [
                Expanded(child: _sum(tr('Aapko milenge'), lang == 'en' ? '' : 'You will get', store.totalReceive, red)),
                Container(width: 1, height: 44, color: Colors.black12),
                Expanded(child: _sum(tr('Aapko dene hain'), lang == 'en' ? '' : 'You will give', store.totalPay, green)),
              ]),
              Divider(height: 20),
              Row(children: [
                Icon(Icons.warning_amber_rounded, size: 18, color: store.overdue.isEmpty ? Colors.grey : Colors.orange),
                SizedBox(width: 6),
                Expanded(child: Text('${store.overdue.length} ${tr('grahak ka due nikal gaya')} · ${tr('aaj mile')} ${rupees(store.gotSince(startOfDay()))}', style: t.bodySmall)),
              ]),
            ]),
          ),
        ),
        SizedBox(height: 12),
        // AI quick actions: what Khatabook doesn't have
        Row(children: [
          _quick(Icons.mic, 'Bolo', () => voiceEntry(context), primary: true),
          _quick(Icons.receipt_long, 'Bill photo', () => photoEntry(context, khataPage: false)),
          _quick(Icons.auto_stories, 'Khata photo', () => photoEntry(context, khataPage: true)),
          _quick(Icons.keyboard, 'Type', () => textEntry(context)),
        ]),
        SizedBox(height: 12),
        SegmentedButton<String>(
          segments: [
            ButtonSegment(value: 'customer', label: Text('${tr('Grahak')} ($nCust)'), icon: Icon(Icons.people_alt_outlined)),
            ButtonSegment(value: 'supplier', label: Text('${tr('Supplier')} ($nSup)'), icon: Icon(Icons.local_shipping_outlined)),
          ],
          selected: {_kind},
          onSelectionChanged: (s) => setState(() => _kind = s.first),
        ),
        SizedBox(height: 10),
        Row(children: [
          Expanded(child: TextField(decoration: InputDecoration(prefixIcon: Icon(Icons.search), hintText: tr('Naam dhoondo')), onChanged: (v) => setState(() => _q = v))),
          SizedBox(width: 8),
          FilterChip(label: Text(tr('Overdue')), selected: _overdueOnly, onSelected: (v) => setState(() => _overdueOnly = v)),
        ]),
        SizedBox(height: 8),
        if (all.isEmpty)
          Padding(
            padding: EdgeInsets.all(24),
            child: Column(children: [
              Text('Abhi khata khaali hai.\nMic dabao aur bolo: “Sharma ji ko 20 kilo atta udhaar, 1150, kal tak”', textAlign: TextAlign.center),
              TextButton(onPressed: store.loadSample, child: Text(tr('Demo data dekho'))),
            ]),
          ),
        for (final e in list) _partyTile(context, e.key, e.value),
      ]),
    );
  }

  Widget _sum(String hi, String en, double v, Color c) => Column(children: [
        Text(rupees(v), style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: c)),
        Text(hi, style: TextStyle(fontWeight: FontWeight.w600)),
        Text(en, style: TextStyle(fontSize: 11, color: Colors.black54)),
      ]);

  Widget _quick(IconData i, String label, VoidCallback onTap, {bool primary = false}) => Expanded(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 3),
          child: Material(
            color: primary ? brand : Colors.white,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Column(children: [
                  Icon(i, color: primary ? Colors.white : brand, size: 26),
                  SizedBox(height: 4),
                  Text(tr(label), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: primary ? Colors.white : Colors.black87)),
                ]),
              ),
            ),
          ),
        ),
      );

  Widget _partyTile(BuildContext context, String key, Party p) {
    final (w, tone) = p.words;
    final last = p.entries.isEmpty ? null : (p.entries.toList()..sort((a, b) => b.t.compareTo(a.t))).first;
    return Card(
      margin: EdgeInsets.only(bottom: 8),
      child: ListTile(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PartyScreen(partyKey: key))),
        leading: CircleAvatar(backgroundColor: brand.withValues(alpha: .12), child: Text(p.name.substring(0, 1).toUpperCase(), style: TextStyle(color: brand, fontWeight: FontWeight.w700))),
        title: Text(p.name, style: TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Row(children: [
          Flexible(child: Text(last == null ? 'Nayi entry nahi' : '${tr(labels[last.type] ?? last.type)} · ${shortDate(last.t)}', overflow: TextOverflow.ellipsis)),
          if (p.overdue)
            Container(margin: EdgeInsets.only(left: 6), padding: EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(color: Colors.orange, borderRadius: BorderRadius.circular(8)),
                child: Text(tr('due'), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700))),
        ]),
        trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(rupees(p.balance), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: tone > 0 ? red : tone < 0 ? green : Colors.black54)),
          Text(tr(w), style: TextStyle(fontSize: 11)),
        ]),
      ),
    );
  }

  Future<void> _addParty(BuildContext context) async {
    final name = TextEditingController(), phone = TextEditingController(), open = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(_kind == 'supplier' ? 'Naya supplier' : 'Naya grahak')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, autofocus: true, decoration: InputDecoration(labelText: tr('Naam'))),
          SizedBox(height: 10),
          TextField(controller: phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: tr('Mobile (WhatsApp)'), prefixText: '+91 ')),
          SizedBox(height: 10),
          TextField(controller: open, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr('Purana baaki ₹ (optional)'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Save'))),
        ],
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    final k = keyOf(name.text);
    if (store.parties.containsKey(k)) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Yeh naam pehle se hai'))));
    } else {
      final p = store.party(name.text, kind: _kind)!;
      p.phone = phone.text.trim();
      final o = numOf(open.text);
      if (o != 0) store.apply({'type': 'import_khata', 'party': p.name, 'amount': _kind == 'supplier' ? -o.abs() : o, 'note': 'Opening balance'}, 'manual');
      await store.save();
    }
    if (context.mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => PartyScreen(partyKey: k)));
  }
}

// ---------------- Stock ----------------
class StockTab extends StatelessWidget {
  const StockTab({super.key});

  @override
  Widget build(BuildContext context) {
    final items = store.items.entries.toList()..sort((a, b) => a.value.name.compareTo(b.value.name));
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(heroTag: 'stock', onPressed: () => _move(context, null), icon: Icon(Icons.add), label: Text(tr('Stock jodo'))),
      body: items.isEmpty
          ? Center(child: Padding(padding: EdgeInsets.all(24), child: Text(tr('Stock khaali hai. Supplier ke bill ki photo lo ya “Stock jodo” dabao.'), textAlign: TextAlign.center)))
          : ListView(padding: EdgeInsets.fromLTRB(12, 12, 12, 96), children: [
              for (final e in items)
                Card(
                  margin: EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    onTap: () => _move(context, e.value),
                    leading: CircleAvatar(backgroundColor: brand.withValues(alpha: .12), child: Text(e.value.name.substring(0, 1).toUpperCase(), style: TextStyle(color: brand))),
                    title: Text(e.value.name, style: TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: e.value.qty < 5 ? Text(tr('Kam hai — order karein'), style: TextStyle(color: red)) : null,
                    trailing: Text('${_n(e.value.qty)} ${e.value.unit}', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: e.value.qty < 5 ? red : Colors.black87)),
                  ),
                ),
            ]),
    );
  }

  String _n(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  Future<void> _move(BuildContext context, Item? it) async {
    final name = TextEditingController(text: it?.name ?? ''), qty = TextEditingController(), unit = TextEditingController(text: it?.unit ?? '');
    final dir = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(it == null ? 'Stock jodo' : it.name),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          if (it == null) TextField(controller: name, decoration: InputDecoration(labelText: tr('Item (atta, Maggi…)'))),
          SizedBox(height: 10),
          Row(children: [
            Expanded(child: TextField(controller: qty, autofocus: it != null, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr('Qty')))),
            SizedBox(width: 8),
            Expanded(child: TextField(controller: unit, decoration: InputDecoration(labelText: tr('Unit')))),
          ]),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, -1), child: Text(tr('− Gaya'), style: TextStyle(color: red))),
          FilledButton(onPressed: () => Navigator.pop(ctx, 1), child: Text(tr('+ Aaya'))),
        ],
      ),
    );
    final q = numOf(qty.text).abs();
    if (dir == null || q == 0 || name.text.trim().isEmpty) return;
    store.apply({'type': 'update_stock', 'item': name.text.trim(), 'qty': dir * q, 'unit': unit.text.trim()}, 'manual');
    await store.save();
  }
}

// ---------------- Reports ----------------
class ReportsTab extends StatelessWidget {
  const ReportsTab({super.key});
  static final _days = List.generate(7, (i) => 6 - i);

  @override
  Widget build(BuildContext context) {
    final t0 = startOfDay();
    final now = DateTime.now();
    final m0 = DateTime(now.year, now.month).millisecondsSinceEpoch;
    final od = store.overdue;
    final top = store.parties.values.where((p) => p.balance > 0).toList()..sort((a, b) => b.balance.compareTo(a.balance));
    final kpis = [
      ('Aaj udhaar diya', store.gaveSince(t0), red), ('Aaj paise mile', store.gotSince(t0), green),
      ('Is mahine mile', store.gotSince(m0), green), ('Kul lene hain', store.totalReceive, red),
      ('Overdue rakam', od.fold<double>(0, (s, p) => s + p.balance), red), ('Kul dene hain', store.totalPay, green),
    ];
    return ListView(padding: EdgeInsets.all(12), children: [
      GridView.count(
        crossAxisCount: 2, shrinkWrap: true, physics: NeverScrollableScrollPhysics(), childAspectRatio: 2.3, mainAxisSpacing: 8, crossAxisSpacing: 8,
        children: [
          for (final k in kpis)
            Card(child: Padding(padding: EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(tr(k.$1), style: TextStyle(fontSize: 12, color: Colors.black54)),
              Text(rupees(k.$2), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: k.$3)),
            ]))),
        ],
      ),
      SizedBox(height: 16),
      Text(tr('Pichhle 7 din'), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
      Card(
        child: Padding(
          padding: EdgeInsets.all(8),
          child: Table(columnWidths: {0: FlexColumnWidth(1.2)}, children: [
            TableRow(children: [_C('Din', bold: true), _C('Udhaar diya', bold: true, right: true), _C('Paise mile', bold: true, right: true)]),
            for (final d in _days)
              TableRow(children: [
                _C(d == 0 ? 'Aaj' : shortDate(t0 - d * 86400000)),
                _C(rupees(store.gaveSince(t0 - d * 86400000, t0 - d * 86400000 + 86400000)), right: true, color: red),
                _C(rupees(store.gotSince(t0 - d * 86400000, t0 - d * 86400000 + 86400000)), right: true, color: green),
              ]),
          ]),
        ),
      ),
      SizedBox(height: 16),
      Text('${tr('Due nikal gaya')} (${od.length})', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
      if (od.isEmpty) Padding(padding: EdgeInsets.all(8), child: Text(tr('Koi overdue nahi.'))),
      for (final p in od)
        Card(
          margin: EdgeInsets.only(top: 8),
          child: ListTile(
            title: Text(p.name),
            subtitle: Text('${tr('due')} ${fmtDue(p.due)}'),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(rupees(p.balance), style: TextStyle(color: red, fontWeight: FontWeight.w800)),
              IconButton(icon: Icon(Icons.chat, color: Color(0xFF25D366)), onPressed: () => openWhatsApp(p.phone, store.reminderText(p))),
            ]),
          ),
        ),
      SizedBox(height: 16),
      Text(tr('Sabse zyada baaki'), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
      for (final p in top.take(5))
        Card(margin: EdgeInsets.only(top: 8), child: ListTile(title: Text(p.name), trailing: Text(rupees(p.balance), style: TextStyle(color: red, fontWeight: FontWeight.w800)))),
    ]);
  }
}

class _C extends StatelessWidget {
  const _C(this.s, {this.bold = false, this.right = false, this.color});
  final String s;
  final bool bold, right;
  final Color? color;
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Text(tr(s), textAlign: right ? TextAlign.right : TextAlign.left, style: TextStyle(fontWeight: bold ? FontWeight.w700 : null, color: color)),
      );
}

// ---------------- More ----------------
class MoreTab extends StatelessWidget {
  const MoreTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(padding: EdgeInsets.all(12), children: [
      Card(
        child: ListTile(
          leading: CircleAvatar(backgroundColor: brand, child: Icon(Icons.store, color: Colors.white)),
          title: Text(store.shopName, style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('${store.owner.isEmpty ? '' : '${store.owner} · '}${store.phone ?? ''}'),
          trailing: Icon(Icons.edit),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SetupScreen(editing: true))),
        ),
      ),
      SizedBox(height: 8),
      Card(child: Column(children: [
        ListTile(leading: Icon(Icons.translate), title: Text(tr('Bhasha')), subtitle: Text(langNames[lang] ?? lang), trailing: Icon(Icons.chevron_right), onTap: () => pickLanguage(context)),
        ListTile(leading: Icon(Icons.dataset_outlined), title: Text(tr('Demo data load karo')), onTap: () { store.loadSample(); _snack(context, 'Sample shop loaded'); }),
        ListTile(leading: Icon(Icons.cloud_outlined), title: Text(tr('Server')), subtitle: Text(apiBase)),
        ListTile(leading: Icon(Icons.lock_outline), title: Text(tr('Data aapke phone par rehta hai')), subtitle: Text(tr('Ledger is phone mein save hota hai'))),
        ListTile(
          leading: Icon(Icons.delete_forever_outlined, color: red),
          title: Text(tr('Saara data mitao'), style: TextStyle(color: red)),
          onTap: () async {
            final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
              title: Text(tr('Saara khata mitayein?')), content: Text(tr('Yeh wapas nahi aayega.')),
              actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Nahi'))), FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Haan')))]));
            if (ok == true) store.reset();
          },
        ),
        ListTile(leading: Icon(Icons.logout), title: Text(tr('Logout')), onTap: () { Api.token = null; store.setSession(null, null); }),
      ])),
    ]);
  }

  void _snack(BuildContext c, String s) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(s)));

  Future<void> _editShop(BuildContext context) async {
    final n = TextEditingController(text: store.shopName), o = TextEditingController(text: store.owner), p = TextEditingController(text: store.shopPhone);
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
      title: Text(tr('Dukaan ki jaankari')),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: n, decoration: InputDecoration(labelText: tr('Dukaan ka naam'))),
        SizedBox(height: 8),
        TextField(controller: o, decoration: InputDecoration(labelText: tr('Maalik'))),
        SizedBox(height: 8),
        TextField(controller: p, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: tr('Mobile'))),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Cancel'))), FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Save')))]));
    if (ok == true && n.text.trim().isNotEmpty) store.setShop(n.text.trim(), o.text.trim(), p.text.trim());
  }
}
