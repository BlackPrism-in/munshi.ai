// Local-first ledger (same model as the Munshi web app). Every entry stores the exact
// balance and stock change it made, so deleting it reverses it exactly.
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'i18n.dart' as i18n;

String keyOf(String s) => s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
double numOf(dynamic v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;
final _inr = NumberFormat.decimalPattern('en_IN');
String rupees(num v) => '₹${_inr.format(v.abs().round())}';
String shortDate(int t) => DateFormat('d MMM').format(DateTime.fromMillisecondsSinceEpoch(t));
String fmtDue(String d) {
  final p = DateTime.tryParse(d);
  return p == null ? d : DateFormat('d MMM').format(p);
}
String todayIso() => DateFormat('yyyy-MM-dd').format(DateTime.now());
int startOfDay([DateTime? d]) {
  final x = d ?? DateTime.now();
  return DateTime(x.year, x.month, x.day).millisecondsSinceEpoch;
}

const labels = {
  'add_credit': 'Udhaar diya',
  'record_payment': 'Payment mila',
  'make_payment': 'Supplier ko diya',
  'add_purchase': 'Maal liya',
  'update_stock': 'Stock',
  'import_khata': 'Purana baaki',
  'query_balance': 'Sawaal',
  'gave': 'Diye',
  'got': 'Mile',
};

class Entry {
  Entry({
    required this.id,
    required this.t,
    required this.type,
    required this.amount,
    required this.delta,
    this.item = '',
    this.qty = 0,
    this.unit = '',
    this.due = '',
    this.note = '',
    this.source = '',
    this.stockKey,
    this.stockDelta = 0,
  });
  final String id;
  final int t;
  final String type;
  final double amount, delta, qty, stockDelta;
  final String item, unit, due, note, source;
  final String? stockKey;

  Map<String, dynamic> toJson() => {
        'id': id, 't': t, 'type': type, 'amount': amount, 'delta': delta, 'item': item, 'qty': qty,
        'unit': unit, 'due': due, 'note': note, 'source': source, 'stockKey': stockKey, 'stockDelta': stockDelta,
      };
  factory Entry.fromJson(Map<String, dynamic> j) => Entry(
        id: j['id'] ?? '', t: (j['t'] ?? 0) as int, type: j['type'] ?? '', amount: numOf(j['amount']),
        delta: numOf(j['delta']), item: j['item'] ?? '', qty: numOf(j['qty']), unit: j['unit'] ?? '',
        due: j['due'] ?? '', note: j['note'] ?? '', source: j['source'] ?? '', stockKey: j['stockKey'],
        stockDelta: numOf(j['stockDelta']),
      );
}

class Party {
  Party({required this.name, this.phone = '', this.kind = 'customer', List<Entry>? entries, int? created})
      : entries = entries ?? [],
        created = created ?? DateTime.now().millisecondsSinceEpoch;
  String name, phone, kind;
  final List<Entry> entries;
  final int created;
  double get balance => (entries.fold<double>(0, (s, e) => s + e.delta) * 100).round() / 100;
  bool get isSupplier => kind == 'supplier';
  int get lastT => entries.isEmpty ? created : entries.map((e) => e.t).reduce(max);
  String get due {
    if (balance <= 0) return '';
    final d = entries.where((e) => e.due.isNotEmpty && e.delta > 0).map((e) => e.due).toList()..sort();
    return d.isEmpty ? '' : d.last;
  }
  bool get overdue => due.isNotEmpty && due.compareTo(todayIso()) < 0 && balance > 0;
  (String, int) get words {
    // (label, tone): tone 1 = they owe us (red), -1 = we owe (green), 0 = settled
    if (isSupplier) return balance < 0 ? ('dene hain', -1) : balance > 0 ? ('advance diya', 1) : ('hisaab saaf', 0);
    return balance > 0 ? ('lene hain', 1) : balance < 0 ? ('advance mila', -1) : ('hisaab saaf', 0);
  }

  Map<String, dynamic> toJson() =>
      {'name': name, 'phone': phone, 'kind': kind, 'created': created, 'entries': entries.map((e) => e.toJson()).toList()};
  factory Party.fromJson(Map<String, dynamic> j) => Party(
        name: j['name'] ?? '', phone: j['phone'] ?? '', kind: j['kind'] ?? 'customer', created: j['created'],
        entries: ((j['entries'] ?? []) as List).map((e) => Entry.fromJson(Map<String, dynamic>.from(e))).toList(),
      );
}

class Item {
  Item({required this.name, this.unit = '', this.qty = 0});
  String name, unit;
  double qty;
  Map<String, dynamic> toJson() => {'name': name, 'unit': unit, 'qty': qty};
  factory Item.fromJson(Map<String, dynamic> j) => Item(name: j['name'] ?? '', unit: j['unit'] ?? '', qty: numOf(j['qty']));
}

class Store extends ChangeNotifier {
  late SharedPreferences _prefs;
  final Map<String, Party> parties = {};
  final Map<String, Item> items = {};
  String shopName = '', owner = '', shopPhone = '';
  // Business profile (like Khatabook's "Tell us about your business")
  String firstName = '', lastName = '', businessType = '', gstin = '', state = '';
  bool gstRegistered = false;
  bool get profileComplete => shopName.isNotEmpty && businessType.isNotEmpty && (!gstRegistered || gstin.isNotEmpty);
  String? token, phone;
  bool onboarded = false;

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    token = _prefs.getString('token');
    phone = _prefs.getString('phone');
    onboarded = _prefs.getBool('onboarded') ?? false;
    i18n.lang = _prefs.getString('lang') ?? 'hi';
    final raw = _prefs.getString('ledger');
    if (raw != null) {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      shopName = j['shopName'] ?? '';
      firstName = j['firstName'] ?? '';
      lastName = j['lastName'] ?? '';
      businessType = j['businessType'] ?? '';
      gstRegistered = j['gstRegistered'] ?? false;
      gstin = j['gstin'] ?? '';
      state = j['state'] ?? '';
      owner = j['owner'] ?? '';
      shopPhone = j['shopPhone'] ?? '';
      (j['parties'] as Map? ?? {}).forEach((k, v) => parties[k] = Party.fromJson(Map<String, dynamic>.from(v)));
      (j['items'] as Map? ?? {}).forEach((k, v) => items[k] = Item.fromJson(Map<String, dynamic>.from(v)));
    }
  }

  Future<void> save() async {
    await _prefs.setString('ledger', jsonEncode({
      'shopName': shopName, 'owner': owner, 'shopPhone': shopPhone,
      'firstName': firstName, 'lastName': lastName, 'businessType': businessType,
      'gstRegistered': gstRegistered, 'gstin': gstin, 'state': state,
      'parties': parties.map((k, v) => MapEntry(k, v.toJson())),
      'items': items.map((k, v) => MapEntry(k, v.toJson())),
    }));
    notifyListeners();
  }

  Future<void> setSession(String? tok, String? ph) async {
    token = tok;
    phone = ph;
    if (tok == null) {
      await _prefs.remove('token');
      await _prefs.remove('phone');
    } else {
      await _prefs.setString('token', tok);
      await _prefs.setString('phone', ph ?? '');
    }
    notifyListeners();
  }

  Future<void> setLang(String l) async {
    i18n.lang = l;
    await _prefs.setString('lang', l);
    notifyListeners();
  }

  Future<void> setOnboarded() async {
    onboarded = true;
    await _prefs.setBool('onboarded', true);
    notifyListeners();
  }

  Future<void> setProfile({required String first, required String last, required String type,
      required bool gst, required String gstinValue, required String name}) async {
    firstName = first;
    lastName = last;
    owner = [first, last].where((x) => x.isNotEmpty).join(' ');
    businessType = type;
    gstRegistered = gst;
    gstin = gst ? gstinValue : '';
    state = gst ? (gstStates[gstinValue.substring(0, 2)] ?? '') : state;
    shopName = name;
    await save();
  }

  Future<void> setShop(String name, String own, String ph) async {
    shopName = name;
    owner = own;
    shopPhone = ph;
    await save();
  }

  Party? party(String name, {String kind = 'customer'}) {
    final k = keyOf(name);
    if (k.isEmpty) return null;
    return parties.putIfAbsent(k, () => Party(name: name.trim(), kind: kind));
  }

  double get totalReceive => parties.values.fold(0.0, (s, p) => s + max(0, p.balance));
  double get totalPay => parties.values.fold(0.0, (s, p) => s + max(0, -p.balance));

  String? _stock(String item, String unit, double delta) {
    final k = keyOf(item);
    if (k.isEmpty || delta == 0) return null;
    final it = items.putIfAbsent(k, () => Item(name: item.trim(), unit: unit));
    if (it.unit.isEmpty && unit.isNotEmpty) it.unit = unit;
    it.qty = ((it.qty + delta) * 1000).round() / 1000;
    return k;
  }

  /// Apply one action (from AI or manual). Returns true if something was written.
  bool apply(Map<String, dynamic> a, String source) {
    final type = '${a['type'] ?? ''}';
    final amt = numOf(a['amount']).abs();
    final qty = numOf(a['qty']);
    final item = '${a['item'] ?? ''}'.trim();
    final unit = '${a['unit'] ?? ''}'.trim();
    double delta = 0, sd = 0;
    String? sk;
    switch (type) {
      case 'add_credit':
        delta = amt;
        if (item.isNotEmpty && qty != 0) { sd = -qty.abs(); sk = _stock(item, unit, sd); }
      case 'record_payment' || 'got' || 'add_purchase':
        delta = -amt;
      case 'make_payment' || 'gave':
        delta = amt;
      case 'import_khata':
        delta = numOf(a['amount']);
      case 'update_stock':
        sd = qty;
        sk = _stock(item, unit, qty);
      default:
        return false;
    }
    final e = Entry(
      id: '${DateTime.now().microsecondsSinceEpoch}${Random().nextInt(999)}',
      t: (a['t'] as int?) ?? DateTime.now().millisecondsSinceEpoch,
      type: type, amount: amt, delta: delta, item: item, qty: qty, unit: unit,
      due: '${a['due_date'] ?? ''}', note: '${a['note'] ?? ''}', source: source, stockKey: sk, stockDelta: sd,
    );
    final name = '${a['party'] ?? ''}'.trim();
    if (name.isNotEmpty) {
      final p = party(name, kind: (type == 'add_purchase' || type == 'make_payment') ? 'supplier' : 'customer')!;
      p.entries.add(e);
    } else if (type != 'update_stock') {
      return false;
    }
    return true;
  }

  Future<void> deleteEntry(Party p, Entry e) async {
    if (e.stockKey != null && items[e.stockKey] != null) {
      final it = items[e.stockKey]!;
      it.qty = ((it.qty - e.stockDelta) * 1000).round() / 1000;
    }
    p.entries.removeWhere((x) => x.id == e.id);
    await save();
  }

  Future<void> reset() async {
    parties.clear();
    items.clear();
    await save();
  }

  // ---- Reports ----
  Iterable<Entry> get _custEntries => parties.values.where((p) => !p.isSupplier).expand((p) => p.entries);
  double gaveSince(int from, [int? to]) => _custEntries
      .where((e) => e.t >= from && (to == null || e.t < to) && e.delta > 0 && e.type != 'import_khata')
      .fold(0.0, (s, e) => s + e.amount);
  double gotSince(int from, [int? to]) =>
      _custEntries.where((e) => e.t >= from && (to == null || e.t < to) && e.delta < 0).fold(0.0, (s, e) => s + e.amount);
  List<Party> get overdue => parties.values.where((p) => p.overdue).toList();

  String reminderText(Party p) {
    final shop = shopName.isEmpty ? i18n.tr('Munshi') : shopName;
    return i18n.tr('reminder_msg')
            .replaceAll('{name}', p.name)
            .replaceAll('{shop}', shop)
            .replaceAll('{amount}', rupees(p.balance))
            .replaceAll('{due}', p.due.isNotEmpty ? ' (${i18n.tr('due')} ${fmtDue(p.due)})' : '')
            // "Sharma ji" + template's "ji" must not become "Sharma ji ji".
            .replaceAllMapped(RegExp('(${RegExp.escape(p.name)})\\s+(ji|जी)(?=[\\s,।.!]|\$)', caseSensitive: false),
                (m) => RegExp(r'(\bji|जी)$', caseSensitive: false).hasMatch(p.name) ? p.name : m[0]!) +
        (shopPhone.isNotEmpty ? ' — $shopPhone' : '');
  }

  String statementText(Party p) {
    final rows = [...p.entries]..sort((a, b) => b.t.compareTo(a.t));
    final lines = rows.take(15).map((e) =>
        '${shortDate(e.t)}  ${e.delta > 0 ? 'Diye' : 'Mile'} ${rupees(e.delta)}${e.item.isNotEmpty ? ' (${e.item})' : ''}');
    return '*${shopName.isEmpty ? 'Khata' : shopName} — ${p.name}*\n${lines.join('\n')}\n\n'
        '*${i18n.tr('Baaki')}: ${rupees(p.balance)}* (${i18n.tr(p.words.$1)})\n— Munshi se bheja gaya';
  }

  void loadSample() {
    final now = DateTime.now();
    int ago(int d) => now.subtract(Duration(days: d)).millisecondsSinceEpoch;
    String iso(int d) => DateFormat('yyyy-MM-dd').format(now.add(Duration(days: d)));
    if (shopName.isEmpty) { shopName = 'Sharma Kirana Store'; owner = 'Rakesh Sharma'; }
    for (final a in <Map<String, dynamic>>[
      {'type': 'update_stock', 'item': 'atta', 'qty': 70, 'unit': 'kg', 't': ago(8)},
      {'type': 'update_stock', 'item': 'chawal', 'qty': 60, 'unit': 'kg', 't': ago(8)},
      {'type': 'update_stock', 'item': 'Parle-G', 'qty': 24, 'unit': 'packet', 't': ago(8)},
      {'type': 'update_stock', 'item': 'aloo', 'qty': 6, 'unit': 'bori', 't': ago(8)},
      {'type': 'update_stock', 'item': 'sarson tel', 'qty': 3, 'unit': 'litre', 't': ago(8)},
      {'type': 'import_khata', 'party': 'Sharma ji', 'amount': 2340, 't': ago(9), 'note': 'Purana khata'},
      {'type': 'add_credit', 'party': 'Sharma ji', 'amount': 1150, 'item': 'atta', 'qty': 20, 'unit': 'kg', 'due_date': iso(-2), 't': ago(5)},
      {'type': 'record_payment', 'party': 'Sharma ji', 'amount': 1000, 't': ago(1)},
      {'type': 'import_khata', 'party': 'Rekha didi', 'amount': 780, 't': ago(9)},
      {'type': 'record_payment', 'party': 'Rekha didi', 'amount': 500, 't': ago(0)},
      {'type': 'add_credit', 'party': 'Thapa ji', 'amount': 1520, 'item': 'chawal', 'qty': 25, 'unit': 'kg', 'due_date': iso(-1), 't': ago(6)},
      {'type': 'add_credit', 'party': 'Ramesh', 'amount': 210, 'item': 'Parle-G', 'qty': 2, 'unit': 'packet', 'due_date': iso(3), 't': ago(0)},
      {'type': 'add_credit', 'party': 'Ali bhai', 'amount': 900, 'item': 'aloo', 'qty': 1, 'unit': 'bori', 't': ago(3)},
      {'type': 'add_purchase', 'party': 'Gupta Traders', 'amount': 4860, 'note': 'Bill #2231', 't': ago(8)},
      {'type': 'make_payment', 'party': 'Gupta Traders', 'amount': 3000, 't': ago(2)},
    ]) {
      apply(a, 'sample');
    }
    save();
  }
}

// ---------- GST helpers ----------
final gstinPattern = RegExp(r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$');

/// GSTIN check digit (mod-36 algorithm used by GSTN).
bool gstinValid(String g) {
  if (!gstinPattern.hasMatch(g)) return false;
  const cs = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';
  var sum = 0;
  for (var i = 0; i < 14; i++) {
    final v = cs.indexOf(g[i]) * (i.isOdd ? 2 : 1);
    sum += v ~/ 36 + v % 36;
  }
  return cs[(36 - sum % 36) % 36] == g[14];
}

const gstStates = {
  '01': 'Jammu & Kashmir', '02': 'Himachal Pradesh', '03': 'Punjab', '04': 'Chandigarh', '05': 'Uttarakhand',
  '06': 'Haryana', '07': 'Delhi', '08': 'Rajasthan', '09': 'Uttar Pradesh', '10': 'Bihar', '11': 'Sikkim',
  '12': 'Arunachal Pradesh', '13': 'Nagaland', '14': 'Manipur', '15': 'Mizoram', '16': 'Tripura', '17': 'Meghalaya',
  '18': 'Assam', '19': 'West Bengal', '20': 'Jharkhand', '21': 'Odisha', '22': 'Chhattisgarh', '23': 'Madhya Pradesh',
  '24': 'Gujarat', '26': 'Dadra & Nagar Haveli and Daman & Diu', '27': 'Maharashtra', '29': 'Karnataka', '30': 'Goa',
  '31': 'Lakshadweep', '32': 'Kerala', '33': 'Tamil Nadu', '34': 'Puducherry', '35': 'Andaman & Nicobar',
  '36': 'Telangana', '37': 'Andhra Pradesh', '38': 'Ladakh',
};

const businessTypes = [
  ('retailer', '🛒', 'Retailer', 'Main grahakon ko saaman bechta hoon'),
  ('wholesaler', '📦', 'Wholesaler', 'Main dukaanon aur grahakon ko bechta hoon'),
  ('manufacturer', '🏭', 'Manufacturer', 'Main saaman banata aur bechta hoon'),
  ('distributor', '🚚', 'Distributor', 'Main dukaanon ko maal supply karta hoon'),
  ('services', '🛠️', 'Services', 'Main grahakon ya businesses ko seva deta hoon'),
  ('others', '🏪', 'Others', 'Mera business type yahan nahi hai'),
];
