import 'package:flutter/material.dart';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_native_contact_picker/flutter_native_contact_picker.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../app_lock.dart';
import '../i18n.dart';
import '../main.dart';
import '../store.dart';
import 'ai_entry.dart';
import 'bills.dart';
import 'cashbook.dart';
import 'login.dart';
import 'onboarding.dart';
import 'party.dart';
import 'reports.dart';
import '../sync.dart';
import '../phase_c.dart';
import '../ui.dart';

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
  void initState() {
    super.initState();
    // Run the "how do you want to start?" choice from setup once.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final s = pendingStart;
      pendingStart = '';
      if (!mounted) return;
      switch (s) {
        case 'photo': await photoEntry(context, khataPage: true);
        case 'contacts':
          final n = await addFromContacts(context);
          if (mounted && n > 0) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$n ${tr('grahak jode gaye')}')));
        case 'csv': await importCsvFile(context);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // Tabs follow the setup answers: a one-person khata shop doesn't need Bills or Cashbook in the way.
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final tabs = [
          (DashboardTab(key: ValueKey(0), onReport: () => setState(() => _tab = 3)), NavigationDestination(icon: Icon(Icons.menu_book_outlined), selectedIcon: Icon(Icons.menu_book), label: tr('Khata'))),
          if (store.has('bills')) (BillsTab(key: ValueKey(1)), NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: tr('Bills'))),
          if (store.has('cash')) (CashbookTab(key: ValueKey(2)), NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), selectedIcon: Icon(Icons.account_balance_wallet), label: tr('Cashbook'))),
          (ReportsTab(key: ValueKey(3)), NavigationDestination(icon: Icon(Icons.bar_chart_outlined), selectedIcon: Icon(Icons.bar_chart), label: tr('Reports'))),
          (MoreTab(key: ValueKey(4)), NavigationDestination(icon: Icon(Icons.more_horiz), label: tr('More'))),
        ];
        // _tab is the tab's id (its ValueKey), so turning Bills/Cashbook on or off keeps you on the same screen
        final tab = tabs.indexWhere((t) => (t.$1.key as ValueKey<int>).value == _tab).clamp(0, tabs.length - 1);
        return Scaffold(
        appBar: AppBar(
          toolbarHeight: 64,
          titleSpacing: 16,
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(store.shopName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -.3)),
            Text(tr('Aapki awaaz, aapka hisaab'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w400, color: context.mc.muted)),
          ]),
        ),
        body: tabs[tab].$1,
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (i) => setState(() => _tab = (tabs[i].$1.key as ValueKey<int>).value),
          destinations: [for (final t in tabs) t.$2],
        ),
      );
      },
    );
  }
}

// ---------------- Dashboard ----------------
class DashboardTab extends StatefulWidget {
  const DashboardTab({super.key, this.onReport});
  final VoidCallback? onReport;
  @override
  State<DashboardTab> createState() => _DashboardTabState();
}

class _DashboardTabState extends State<DashboardTab> {
  String _kind = 'customer';
  String _q = '';
  String _filter = 'all';
  String _sort = 'recent';

  @override
  Widget build(BuildContext context) {
    final all = store.parties.entries.toList();
    final nCust = all.where((e) => !e.value.isSupplier).length;
    final nSup = all.length - nCust;
    final list = all
        .where((e) => (e.value.kind == 'supplier') == (_kind == 'supplier'))
        .where((e) => _q.isEmpty || e.key.contains(keyOf(_q)))
        .where((e) => switch (_filter) {
              'get' => e.value.balance > 0,
              'give' => e.value.balance < 0,
              'settled' => e.value.balance.abs() < 0.01,
              'overdue' => e.value.overdue,
              _ => true,
            })
        .toList()
      ..sort((a, b) => switch (_sort) {
            'high' => b.value.balance.abs().compareTo(a.value.balance.abs()),
            'low' => a.value.balance.abs().compareTo(b.value.balance.abs()),
            'name' => a.value.name.compareTo(b.value.name),
            'oldest' => a.value.lastT.compareTo(b.value.lastT),
            _ => b.value.lastT.compareTo(a.value.lastT),
          });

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
            color: context.mc.accentSoft,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(rLg), side: BorderSide(color: context.mc.accent.withValues(alpha: .55))),
            margin: const EdgeInsets.only(bottom: 12),
            // Text first, button underneath: long Hindi/Bengali text never squeezes the button
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.storefront_outlined, color: context.mc.brand),
                  const SizedBox(width: 10),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr('Business profile adhoora hai.'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(tr('Naam, business type aur GST jodiye.'), style: TextStyle(fontSize: 13, color: context.mc.muted)),
                  ])),
                ]),
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SetupScreen(editing: true))),
                  child: Text(tr('Poora karein')),
                ),
              ]),
            ),
          ),
        // Money card: what customers owe you (red) and what you owe (green), with the split as a bar
        MoneyHero(get: store.totalReceive, give: store.totalPay, onReport: widget.onReport),
        const SizedBox(height: 12),
        // Quick actions: only Speak is solid brand green
        Row(children: [
          _quick(Icons.mic_none_rounded, 'Bolo', () => voiceEntry(context), primary: true),
          _quick(Icons.receipt_long_outlined, 'Bill photo', () => photoEntry(context, khataPage: false)),
          _quick(Icons.menu_book_outlined, 'Khata photo', () => photoEntry(context, khataPage: true)),
          _quick(Icons.keyboard_alt_outlined, 'Type', () => textEntry(context)),
        ]),
        const SizedBox(height: 12),
        // Today's numbers as one strip
        StatStrip([
          (tr('Aaj udhaar diya'), rupees(store.gaveSince(startOfDay())), context.mc.recv),
          (tr('Aaj paise mile'), rupees(store.gotSince(startOfDay())), context.mc.pay),
          (tr('Overdue grahak'), '${store.overdue.length}', store.overdue.isEmpty ? null : context.mc.recv),
        ]),
        const SizedBox(height: 12),
        const CollectCard(),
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
          PopupMenuButton<String>(
            tooltip: 'Sort',
            icon: const Icon(Icons.sort),
            initialValue: _sort,
            onSelected: (v) => setState(() => _sort = v),
            itemBuilder: (_) => [
              for (final o in [('recent', 'Haal ki entry'), ('high', 'Zyada rakam'), ('low', 'Kam rakam'), ('name', 'Naam (A-Z)'), ('oldest', 'Purani entry')])
                PopupMenuItem(value: o.$1, child: Text(tr(o.$2))),
            ],
          ),
        ]),
        const SizedBox(height: 6),
        SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
          for (final f in [('all', 'Sab'), ('get', 'Aapko milenge'), ('give', 'Aapko dene hain'), ('settled', 'Hisaab saaf'), ('overdue', 'Due nikal gaya')])
            Padding(padding: const EdgeInsets.only(right: 6), child: ChoiceChip(label: Text(tr(f.$2)), selected: _filter == f.$1, onSelected: (_) => setState(() => _filter = f.$1))),
        ])),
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

  Widget _quick(IconData i, String label, VoidCallback onTap, {bool primary = false}) {
    final c = context.mc;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Material(
          color: primary ? c.brand : c.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(rLg), side: BorderSide(color: primary ? c.brand : c.line)),
          child: InkWell(
            customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(rLg)),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 96),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  primary
                      ? Icon(i, color: c.onBrand, size: 30)
                      : Container(
                          width: 44, height: 44,
                          decoration: BoxDecoration(color: c.brandSoft, borderRadius: BorderRadius.circular(rMd)),
                          child: Icon(i, color: c.brand, size: 24),
                        ),
                  const SizedBox(height: 8),
                  Text(tr(label), textAlign: TextAlign.center, maxLines: 2,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: primary ? c.onBrand : c.ink)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _partyTile(BuildContext context, String key, Party p) {
    final (w, tone) = p.words;
    final last = p.entries.isEmpty ? null : (p.entries.toList()..sort((a, b) => b.t.compareTo(a.t))).first;
    return Card(
      margin: EdgeInsets.only(bottom: 8),
      child: ListTile(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PartyScreen(partyKey: key))),
        leading: Initials(p.name),
        title: Text(p.name, style: TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Row(children: [
          Flexible(child: Text(last == null ? 'Nayi entry nahi' : '${tr(labels[last.type] ?? last.type)} · ${shortDate(last.t)}', overflow: TextOverflow.ellipsis)),
          if (p.overdue) const DueChip(),
        ]),
        trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(rupees(p.balance), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: context.mc.tone(tone), fontFeatures: const [FontFeature.tabularFigures()])),
          Text(tr(w), style: TextStyle(fontSize: 11, color: context.mc.muted)),
        ]),
      ),
    );
  }

  Future<void> _addParty(BuildContext context) async {
    final name = TextEditingController(), phone = TextEditingController(), open = TextEditingController();
    final gstin = TextEditingController(), address = TextEditingController();
    var who = _kind, dir = 'gave';
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr(who == 'supplier' ? 'Naya supplier' : 'Naya grahak'), style: Theme.of(ctx).textTheme.titleLarge),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            icon: const Icon(Icons.contacts),
            label: Text(tr('📇 Contacts se chuno').replaceFirst('📇 ', '')),
            onPressed: () async {
              try {
                final c = await FlutterNativeContactPicker().selectContact();
                if (c == null) return;
                name.text = c.fullName ?? name.text;
                final num = (c.selectedPhoneNumber ?? (c.phoneNumbers?.isNotEmpty == true ? c.phoneNumbers!.first : '')).replaceAll(RegExp(r'\D'), '');
                phone.text = num.length > 10 ? num.substring(num.length - 10) : num;
                set(() {});
              } catch (_) {}
            },
          ),
          const SizedBox(height: 10),
          TextField(controller: name, autofocus: true, textCapitalization: TextCapitalization.words, decoration: InputDecoration(labelText: tr('Naam'))),
          const SizedBox(height: 10),
          TextField(controller: phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: tr('Mobile (WhatsApp)'), prefixText: '+91 ')),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: TextField(controller: open, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: tr('Opening balance ₹')))),
            const SizedBox(width: 8),
            Expanded(child: SegmentedButton<String>(
              segments: [ButtonSegment(value: 'gave', label: Text(tr('Diye'), style: TextStyle(color: context.mc.recv))), ButtonSegment(value: 'got', label: Text(tr('Mile'), style: TextStyle(color: context.mc.pay)))],
              selected: {dir},
              onSelectionChanged: (x) => set(() => dir = x.first),
            )),
          ]),
          const SizedBox(height: 10),
          Text(tr('Kaun hai?'), style: const TextStyle(fontWeight: FontWeight.w600)),
          SegmentedButton<String>(
            segments: [ButtonSegment(value: 'customer', label: Text(tr('Grahak'))), ButtonSegment(value: 'supplier', label: Text(tr('Ek supplier')))],
            selected: {who},
            onSelectionChanged: (x) => set(() => who = x.first),
          ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(tr('GSTIN aur pata (optional)')),
            children: [
              TextField(controller: gstin, maxLength: 15, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'GSTIN', counterText: '')),
              const SizedBox(height: 8),
              TextField(controller: address, decoration: const InputDecoration(labelText: 'Pata')),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), style: FilledButton.styleFrom(padding: const EdgeInsets.all(14)), child: Text(tr('Save'))),
        ])),
      )),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    final k = keyOf(name.text);
    if (store.parties.containsKey(k)) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Yeh naam pehle se hai'))));
    } else {
      final p = store.party(name.text, kind: who)!;
      p.phone = phone.text.trim();
      p.gstin = gstin.text.trim().toUpperCase();
      p.address = address.text.trim();
      final o = numOf(open.text).abs();
      // "You gave" = they owe you (+); "You got" = you owe them (−), same as Khatabook.
      if (o != 0) store.apply({'type': 'import_khata', 'party': p.name, 'amount': dir == 'got' ? -o : o, 'note': 'Opening balance'}, 'manual');
      await store.save();
    }
    if (context.mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => PartyScreen(partyKey: k)));
  }
}

// ---------------- More ----------------
class MoreTab extends StatelessWidget {
  const MoreTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(padding: EdgeInsets.all(12), children: [
      Card(
        child: ListTile(
          leading: CircleAvatar(backgroundColor: context.mc.brandTint, child: Icon(Icons.store, color: context.mc.brand)),
          title: Text(store.shopName, style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('${store.owner.isEmpty ? '' : '${store.owner} · '}${store.phone ?? ''}'),
          trailing: Icon(Icons.edit),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SetupScreen(editing: true))),
        ),
      ),
      SizedBox(height: 8),
      Card(child: Column(children: [
        ListTile(leading: Icon(Icons.translate), title: Text(tr('Bhasha')), subtitle: Text(langNames[lang] ?? lang), trailing: Icon(Icons.chevron_right), onTap: () => pickLanguage(context)),
        ListTile(leading: const Icon(Icons.inventory_2_outlined), title: Text(tr('Items')), trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ItemsScreen()))),
        ListTile(leading: const Icon(Icons.qr_code_2), title: const Text('UPI ID'), subtitle: Text(store.upi.isEmpty ? 'sharmastore@okaxis' : store.upi), trailing: const Icon(Icons.edit),
            onTap: () => _editUpi(context)),
        ListTile(leading: const Icon(Icons.restore_from_trash_outlined), title: Text(tr('Recycle bin')), subtitle: Text('${store.bin.length}'), trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RecycleBinScreen()))),
        ListTile(leading: const Icon(Icons.upload_file), title: Text(tr('Excel/CSV se grahak import')), subtitle: const Text('Name, Phone, Balance'),
            onTap: () => _import(context)),
        ListTile(leading: Icon(Icons.dataset_outlined), title: Text(tr('Demo data load karo')), onTap: () { store.loadSample(); _snack(context, 'Sample shop loaded'); }),
        CloudTile(key: ValueKey(lang)), // keyed by language: a const tile would keep its old-language text
        ListenableBuilder(
          listenable: appLock,
          builder: (context, _) => ListTile(
            leading: Icon(appLock.enabled ? Icons.lock : Icons.lock_open_outlined),
            title: Text(tr('App lock')),
            subtitle: Text(tr(appLock.enabled ? (appLock.biometric ? 'PIN + fingerprint' : 'PIN') : 'Band')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AppLockSettings())),
          ),
        ),
        ListTile(
          leading: Icon(Icons.delete_forever_outlined, color: context.mc.recv),
          title: Text(tr('Saara data mitao'), style: TextStyle(color: context.mc.recv)),
          onTap: () async {
            final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
              title: Text(tr('Saara khata mitayein?')), content: Text(tr('Yeh wapas nahi aayega.')),
              actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Nahi'))), FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Haan')))]));
            if (ok == true) store.reset();
          },
        ),
        ListTile(leading: Icon(Icons.logout), title: Text(tr('Logout')), onTap: () => _logout(context)),
        ListTile(leading: Icon(Icons.person_remove_outlined, color: context.mc.recv), title: Text(tr('Account delete karein'), style: TextStyle(color: context.mc.recv)), onTap: () => _deleteAccount(context)),
      ])),
    ]);
  }

  void _snack(BuildContext c, String s) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(s)));

  Future<void> _logout(BuildContext context) async {
    final synced = cloud.active;
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
      title: Text(tr('Logout karein?')),
      content: Text(tr(synced ? 'Aapka khata cloud par safe hai. Dobara login karke wapas milega.' : 'Khata is phone par rahega.')),
      actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Nahi'))), FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Logout')))]));
    if (ok != true) return;
    if (synced) {
      await cloud.push();
      await store.fromWire({}); // a shared phone must not carry this khata into the next login
    }
    await cloud.forget();
    Api.token = null;
    await store.setSession(null, null);
    await appLock.disable(); // the next person to log in on this phone sets their own
  }

  Future<void> _deleteAccount(BuildContext context) async {
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
      title: Text(tr('Account delete karein?')),
      content: Text(tr('Aapka account, cloud backup aur is phone ka khata hamesha ke liye mit jayega. Yeh wapas nahi aayega.')),
      actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Nahi'))),
        FilledButton(style: FilledButton.styleFrom(backgroundColor: context.mc.gaveBtn, foregroundColor: Colors.white), onPressed: () => Navigator.pop(c, true), child: Text(tr('Delete')))]));
    if (ok != true) return;
    try {
      await cloud.deleteAccount();
      await cloud.forget();
      Api.token = null;
      await store.setSession(null, null);
      await appLock.disable();
    } on ApiError catch (e) {
      if (context.mounted) _snack(context, e.message);
    }
  }

  Future<void> _editUpi(BuildContext context) async {
    final c = TextEditingController(text: store.upi);
    final ok = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      title: const Text('UPI ID'),
      content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(hintText: 'sharmastore@okaxis', helperText: 'Reminder aur bill par pay-me link + QR')),
      actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Cancel'))), FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('Save')))]));
    if (ok == true) { store.upi = c.text.trim(); await store.save(); }
  }

  Future<void> _import(BuildContext context) => importCsvFile(context);
}

/// Pick a CSV (Excel → Save As CSV) and add its customers with their balances.
Future<void> importCsvFile(BuildContext context) async {
  final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['csv']);
  if (files.isEmpty || files.first.path == null) return;
  final text = (await File(files.first.path!).readAsString()).replaceFirst('\ufeff', '');
  final res = store.importParties(parseCsv(text));
  await store.save();
  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${res.$1} jode gaye${res.$2 > 0 ? ', ${res.$2} chhode' : ''}')));
}


/// CSV parser that handles quotes, commas inside quotes, ; or tab separators.
List<List<String>> parseCsv(String text) {
  final rows = <List<String>>[];
  var row = <String>[], cell = StringBuffer();
  var q = false;
  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (q) {
      if (ch == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') { cell.write('"'); i++; } else { q = false; }
      } else {
        cell.write(ch);
      }
    } else if (ch == '"') {
      q = true;
    } else if (ch == ',' || ch == ';' || ch == '\t') {
      row.add(cell.toString()); cell = StringBuffer();
    } else if (ch == '\n' || ch == '\r') {
      if (ch == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      row.add(cell.toString()); rows.add(row); row = <String>[]; cell = StringBuffer();
    } else {
      cell.write(ch);
    }
  }
  if (cell.isNotEmpty || row.isNotEmpty) { row.add(cell.toString()); rows.add(row); }
  return rows.where((r) => r.any((c) => c.trim().isNotEmpty)).toList();
}

class RecycleBinScreen extends StatelessWidget {
  const RecycleBinScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: Text(tr('Recycle bin'))),
        body: store.bin.isEmpty
            ? Center(child: Text(tr('Recycle bin khaali hai.')))
            : ListView(padding: const EdgeInsets.all(12), children: [
                for (var i = 0; i < store.bin.length; i++)
                  Card(child: ListTile(
                    title: Text('${store.bin[i]['party']} · ${tr(labels['${store.bin[i]['entry']['type']}'] ?? '${store.bin[i]['entry']['type']}')} ${rupees(numOf(store.bin[i]['entry']['amount']))}'),
                    subtitle: Text('${tr('Delete kiya')}: ${DateTime.fromMillisecondsSinceEpoch(store.bin[i]['at'] as int).toString().substring(0, 16)}'),
                    trailing: TextButton(onPressed: () async {
                      await store.restoreFromBin(i);
                      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Entry wapas aa gayi ✓'))));
                    }, child: Text(tr('Wapas lao'))),
                  )),
              ]),
      ),
    );
  }
}

/// Cloud backup status (shared with the web dashboard) with a "sync now" button.
class CloudTile extends StatelessWidget {
  const CloudTile({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<SyncState>(
        valueListenable: cloud.state,
        builder: (context, s, _) {
          final at = cloud.lastOk == 0 ? '' : DateFormat('d MMM, h:mm a').format(DateTime.fromMillisecondsSinceEpoch(cloud.lastOk));
          final (icon, color, text) = switch (s) {
            SyncState.syncing => (Icons.cloud_sync_outlined, context.mc.muted, tr('Backup ho raha hai...')),
            SyncState.done => (Icons.cloud_done_outlined, context.mc.pay, '${tr('Cloud backup chalu')} · $at'),
            SyncState.offline => (Icons.cloud_off_outlined, context.mc.accent, '${tr('Offline - internet aate hi backup hoga')}${at.isEmpty ? '' : ' · $at'}'),
            SyncState.error => (Icons.error_outline, context.mc.recv, tr('Backup nahi hua. Dobara login karein.')),
            _ => (Icons.phone_android, context.mc.muted, tr(cloud.enabled ? 'Login karke cloud backup chalu karein' : 'Data aapke phone par rehta hai')),
          };
          return ListTile(
            leading: Icon(icon, color: color),
            title: Text(tr('Cloud backup')),
            subtitle: Text(text),
            trailing: cloud.active ? IconButton(icon: const Icon(Icons.sync), tooltip: tr('Abhi sync karo'), onPressed: s == SyncState.syncing ? null : cloud.pull) : null,
          );
        },
      );
}

/// Smart collections: who to remind today, why, the time they usually pay, and a reminder in their language.
class CollectCard extends StatelessWidget {
  const CollectCard({super.key});
  @override
  Widget build(BuildContext context) {
    final list = collections(limit: 4);
    if (list.isEmpty) return const SizedBox.shrink();
    final mc = context.mc;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('Aaj kisse wasooli karein'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 4),
          for (var i = 0; i < list.length; i++)
            InkWell(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PartyScreen(partyKey: list[i].key))),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                // hairline between rows, none after the last
                decoration: BoxDecoration(border: i == list.length - 1 ? null : Border(bottom: BorderSide(color: mc.line))),
                child: Row(children: [
                  Initials(list[i].party.name, size: 36),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(list[i].party.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text('${list[i].why} · ⏰ ${hourText(list[i].hour)}${list[i].party.lang.isNotEmpty ? ' · ${langNames[list[i].party.lang] ?? list[i].party.lang}' : ''}',
                        maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: mc.muted)),
                  ])),
                  const SizedBox(width: 8),
                  // amount over the Remind pill, so long Hindi labels still fit on a 320 px phone
                  Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                    Text(rupees(list[i].party.balance), style: TextStyle(color: mc.recv, fontWeight: FontWeight.w800, fontFeatures: const [FontFeature.tabularFigures()])),
                    WaPill(onPressed: () => remindNow(list[i].party, context)),
                  ]),
                ]),
              ),
            ),
        ]),
      ),
    );
  }
}
