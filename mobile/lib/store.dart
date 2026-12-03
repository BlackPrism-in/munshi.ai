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
  'add_order': 'Order',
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
    this.gstin = '',
    this.invoiceNo = '',
    this.taxable = 0,
    this.tax = 0,
  });
  final String id;
  final int t;
  final String type;
  final double amount, delta, qty, stockDelta;
  final String item, unit, due, note, source;
  final String? stockKey;
  final String gstin, invoiceNo; // supplier bill (add_purchase) details for the purchase-GST register
  final double taxable, tax;

  Map<String, dynamic> toJson() => {
        'id': id, 't': t, 'type': type, 'amount': amount, 'delta': delta, 'item': item, 'qty': qty,
        'unit': unit, 'due': due, 'note': note, 'source': source, 'stockKey': stockKey, 'stockDelta': stockDelta,
        if (gstin.isNotEmpty) 'gstin': gstin,
        if (invoiceNo.isNotEmpty) 'invoice_no': invoiceNo,
        if (taxable != 0) 'taxable': taxable,
        if (tax != 0) 'tax': tax,
      };
  factory Entry.fromJson(Map<String, dynamic> j) => Entry(
        id: j['id'] ?? '', t: (j['t'] ?? 0) as int, type: j['type'] ?? '', amount: numOf(j['amount']),
        delta: numOf(j['delta']), item: j['item'] ?? '', qty: numOf(j['qty']), unit: j['unit'] ?? '',
        due: j['due'] ?? '', note: j['note'] ?? '', source: j['source'] ?? '', stockKey: j['stockKey'],
        stockDelta: numOf(j['stockDelta']),
        gstin: '${j['gstin'] ?? ''}', invoiceNo: '${j['invoice_no'] ?? ''}', taxable: numOf(j['taxable']), tax: numOf(j['tax']),
      );
}

class Party {
  Party({required this.name, this.phone = '', this.kind = 'customer', List<Entry>? entries, int? created})
      : entries = entries ?? [],
        created = created ?? DateTime.now().millisecondsSinceEpoch;
  String name, phone, kind;
  String gstin = '', address = '';
  String lang = ''; // language for this customer's reminders ('' = app language)
  double limit = 0; // credit limit (0 = none)
  int reminded = 0; // last WhatsApp reminder (ms)
  bool get overLimit => limit > 0 && balance > limit;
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
      {'name': name, 'phone': phone, 'kind': kind, 'created': created, 'gstin': gstin, 'address': address,
        if (lang.isNotEmpty) 'lang': lang, if (limit > 0) 'limit': limit, if (reminded > 0) 'reminded': reminded,
        'entries': entries.map((e) => e.toJson()).toList()};
  factory Party.fromJson(Map<String, dynamic> j) => Party(
        name: j['name'] ?? '', phone: j['phone'] ?? '', kind: j['kind'] ?? 'customer', created: j['created'],
        entries: ((j['entries'] ?? []) as List).map((e) => Entry.fromJson(Map<String, dynamic>.from(e))).toList(),
      )
        ..gstin = j['gstin'] ?? ''
        ..address = j['address'] ?? ''
        ..lang = '${j['lang'] ?? ''}'
        ..limit = numOf(j['limit'])
        ..reminded = (j['reminded'] as num?)?.toInt() ?? 0;
}

class Item {
  Item({required this.name, this.unit = '', this.qty = 0, this.price, this.cost, this.gstRate, this.hsn = '', this.lowAt = 5});
  String name, unit, hsn;
  double qty, lowAt;
  double? price, cost, gstRate;
  bool get low => qty <= lowAt;
  Map<String, dynamic> toJson() => {'name': name, 'unit': unit, 'qty': qty, 'price': price, 'cost': cost, 'gstRate': gstRate, 'hsn': hsn, 'lowAt': lowAt};
  factory Item.fromJson(Map<String, dynamic> j) => Item(
        name: j['name'] ?? '', unit: j['unit'] ?? '', qty: numOf(j['qty']),
        price: j['price'] == null ? null : numOf(j['price']), cost: j['cost'] == null ? null : numOf(j['cost']),
        gstRate: j['gstRate'] == null ? null : numOf(j['gstRate']), hsn: j['hsn'] ?? '', lowAt: j['lowAt'] == null ? 5 : numOf(j['lowAt']),
      );
}

class Store extends ChangeNotifier {
  late SharedPreferences _prefs;
  final Map<String, Party> parties = {};
  final Map<String, Item> items = {};
  String shopName = '', owner = '', shopPhone = '';
  // Business profile (like Khatabook's "Tell us about your business")
  String firstName = '', lastName = '', businessType = '', gstin = '', state = '';
  bool gstRegistered = false;
  // Setup answers: how big the business is and what Munshi should do for it (shapes the app's tabs).
  String businessSize = '', turnover = '';
  final Set<String> features = {};
  /// A feature tab is on when chosen in setup (everything is on for shops set up before this question existed).
  bool has(String f) => features.isEmpty || features.contains(f);
  bool get profileComplete => shopName.isNotEmpty && businessType.isNotEmpty && (!gstRegistered || gstin.isNotEmpty);
  String? token, phone;
  bool onboarded = false;
  String upi = '';
  // Same shapes as the web app (db.bills / db.cash / db.bin / shop.seq), so a future sync lines up.
  final List<Map<String, dynamic>> bills = [];
  final List<Map<String, dynamic>> cash = [];
  final List<Map<String, dynamic>> bin = [];
  final Map<String, int> seq = {};
  // Cloud backup: ids deleted here (so the deletion reaches other devices), last-change time, and a hook for the sync.
  final List<String> deleted = [];
  int updatedAt = 0;
  void Function()? onChanged;
  Map<String, dynamic> extra = {}; // keys only the web app uses (log, ...): kept so a phone sync never drops them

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
      businessSize = j['businessSize'] ?? '';
      turnover = j['turnover'] ?? '';
      features.addAll(((j['features'] ?? []) as List).map((e) => '$e'));
      gstRegistered = j['gstRegistered'] ?? false;
      gstin = j['gstin'] ?? '';
      state = j['state'] ?? '';
      owner = j['owner'] ?? '';
      shopPhone = j['shopPhone'] ?? '';
      upi = j['upi'] ?? '';
      bills.addAll(((j['bills'] ?? []) as List).map((e) => Map<String, dynamic>.from(e)));
      cash.addAll(((j['cash'] ?? []) as List).map((e) => Map<String, dynamic>.from(e)));
      bin.addAll(((j['bin'] ?? []) as List).map((e) => Map<String, dynamic>.from(e)));
      (j['seq'] as Map? ?? {}).forEach((k, v) => seq['$k'] = (v as num).toInt());
      deleted.addAll(((j['deleted'] ?? []) as List).map((e) => '$e'));
      updatedAt = (j['updatedAt'] as num?)?.toInt() ?? 0;
      extra = Map<String, dynamic>.from(j['extra'] ?? {});
      (j['parties'] as Map? ?? {}).forEach((k, v) => parties[k] = Party.fromJson(Map<String, dynamic>.from(v)));
      (j['items'] as Map? ?? {}).forEach((k, v) => items[k] = Item.fromJson(Map<String, dynamic>.from(v)));
    }
  }

  Future<void> save({bool touch = true}) async {
    if (touch) updatedAt = DateTime.now().millisecondsSinceEpoch;
    await _prefs.setString('ledger', jsonEncode({
      'deleted': deleted, 'updatedAt': updatedAt, 'extra': extra,
      'shopName': shopName, 'owner': owner, 'shopPhone': shopPhone,
      'firstName': firstName, 'lastName': lastName, 'businessType': businessType,
      'businessSize': businessSize, 'turnover': turnover, 'features': features.toList(),
      'gstRegistered': gstRegistered, 'gstin': gstin, 'state': state,
      'parties': parties.map((k, v) => MapEntry(k, v.toJson())),
      'items': items.map((k, v) => MapEntry(k, v.toJson())),
      'upi': upi, 'bills': bills, 'cash': cash, 'bin': bin, 'seq': seq,
    }));
    notifyListeners();
    if (touch) onChanged?.call();
  }

  /// The whole khata in the web app's shape (db), for the cloud backup shared by phone and web.
  Map<String, dynamic> toWire() => {
        ...extra,
        'shop': {
          'name': shopName, 'owner': owner, 'phone': shopPhone, 'firstName': firstName, 'lastName': lastName,
          'type': businessType, 'gst': gstRegistered, 'gstin': gstin, 'state': state, 'upi': upi, 'seq': seq,
          'size': businessSize, 'turnover': turnover, 'features': features.toList(),
        },
        'parties': parties.map((k, v) => MapEntry(k, {...v.toJson(), 'balance': v.balance})),
        'items': items.map((k, v) => MapEntry(k, v.toJson())),
        'bills': bills, 'cash': cash, 'bin': bin, 'deleted': deleted, 'updatedAt': updatedAt,
      };

  /// Replace the local khata with [d] (web shape) and save without marking it as a new local change.
  Future<void> fromWire(Map<String, dynamic> d) async {
    const known = {'shop', 'parties', 'items', 'bills', 'cash', 'bin', 'deleted', 'updatedAt'};
    extra = {for (final e in d.entries) if (!known.contains(e.key)) e.key: e.value}..remove('bench');
    final sh = Map<String, dynamic>.from(d['shop'] ?? {});
    shopName = '${sh['name'] ?? ''}';
    owner = '${sh['owner'] ?? ''}';
    shopPhone = '${sh['phone'] ?? ''}';
    firstName = '${sh['firstName'] ?? ''}';
    lastName = '${sh['lastName'] ?? ''}';
    businessType = '${sh['type'] ?? ''}';
    businessSize = '${sh['size'] ?? ''}';
    turnover = '${sh['turnover'] ?? ''}';
    features..clear()..addAll(((sh['features'] ?? []) as List).map((e) => '$e'));
    gstRegistered = sh['gst'] == true;
    gstin = '${sh['gstin'] ?? ''}';
    state = '${sh['state'] ?? ''}';
    upi = '${sh['upi'] ?? ''}';
    seq..clear()..addAll({for (final e in Map<String, dynamic>.from(sh['seq'] ?? {}).entries) e.key: (e.value as num).toInt()});
    parties..clear()..addAll({for (final e in Map<String, dynamic>.from(d['parties'] ?? {}).entries) e.key: Party.fromJson(Map<String, dynamic>.from(e.value))});
    items..clear()..addAll({for (final e in Map<String, dynamic>.from(d['items'] ?? {}).entries) e.key: Item.fromJson(Map<String, dynamic>.from(e.value))});
    List<Map<String, dynamic>> list(Object? x) => ((x ?? []) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    bills..clear()..addAll(list(d['bills']));
    cash..clear()..addAll(list(d['cash']));
    bin..clear()..addAll(list(d['bin']));
    deleted..clear()..addAll(((d['deleted'] ?? []) as List).map((e) => '$e'));
    updatedAt = (d['updatedAt'] as num?)?.toInt() ?? updatedAt;
    await save(touch: false);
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
      required bool gst, required String gstinValue, required String name,
      String? size, String? turnoverBand, Set<String>? feats, String? upiId}) async {
    if (size != null) businessSize = size;
    if (turnoverBand != null) turnover = turnoverBand;
    if (feats != null) features..clear()..addAll(feats);
    if (upiId != null) upi = upiId;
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

  /// Apply one action (from AI, a bill or manual). Returns the entry written, or null.
  Entry? apply(Map<String, dynamic> a, String source) {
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
        return null;
    }
    final e = Entry(
      id: '${DateTime.now().microsecondsSinceEpoch}${Random().nextInt(999)}',
      t: (a['t'] as int?) ?? DateTime.now().millisecondsSinceEpoch,
      type: type, amount: amt, delta: delta, item: item, qty: qty, unit: unit,
      due: '${a['due_date'] ?? ''}', note: '${a['note'] ?? ''}', source: source, stockKey: sk, stockDelta: sd,
      gstin: type == 'add_purchase' ? '${a['gstin'] ?? ''}'.toUpperCase() : '',
      invoiceNo: type == 'add_purchase' ? '${a['invoice_no'] ?? ''}' : '',
      taxable: type == 'add_purchase' ? numOf(a['taxable']) : 0,
      tax: type == 'add_purchase' ? numOf(a['tax']) : 0,
    );
    final name = '${a['party'] ?? ''}'.trim();
    if (name.isNotEmpty) {
      final p = party(name, kind: (type == 'add_purchase' || type == 'make_payment') ? 'supplier' : 'customer')!;
      p.entries.add(e);
    } else if (type != 'update_stock') {
      return null;
    }
    return e;
  }

  Future<void> deleteEntry(Party p, Entry e) async {
    if (e.stockKey != null && items[e.stockKey] != null) {
      final it = items[e.stockKey]!;
      it.qty = ((it.qty - e.stockDelta) * 1000).round() / 1000;
    }
    p.entries.removeWhere((x) => x.id == e.id);
    deleted.add(e.id);
    if (deleted.length > 5000) deleted.removeRange(0, deleted.length - 5000);
    bin.insert(0, {'pk': keyOf(p.name), 'party': p.name, 'kind': p.kind, 'entry': e.toJson(), 'at': DateTime.now().millisecondsSinceEpoch});
    if (bin.length > 200) bin.removeRange(200, bin.length);
    await save();
  }

  Future<void> restoreFromBin(int i) async {
    final b = bin[i];
    final p = parties.putIfAbsent('${b['pk']}', () => Party(name: '${b['party']}', kind: '${b['kind'] ?? 'customer'}'));
    final j = Map<String, dynamic>.from(b['entry']);
    j['id'] = '${DateTime.now().microsecondsSinceEpoch}${Random().nextInt(999)}'; // new id: the old one stays deleted
    final e = Entry.fromJson(j);
    p.entries.add(e);
    if (e.stockKey != null && items[e.stockKey] != null) {
      final it = items[e.stockKey]!;
      it.qty = ((it.qty + e.stockDelta) * 1000).round() / 1000;
    }
    bin.removeAt(i);
    await save();
  }

  // ---------- UPI ----------
  String upiLink(num amount, String note) {
    if (upi.isEmpty) return '';
    return Uri(scheme: 'upi', host: 'pay', queryParameters: {
      'pa': upi, 'pn': shopName.isEmpty ? 'Shop' : shopName, 'am': '${amount.round()}', 'cu': 'INR',
      'tn': note.length > 40 ? note.substring(0, 40) : note,
    }).toString();
  }

  // ---------- Bills (GST invoices and estimates) ----------
  static String fy([int? t]) {
    final d = DateTime.fromMillisecondsSinceEpoch(t ?? DateTime.now().millisecondsSinceEpoch);
    final y = d.month >= 4 ? d.year : d.year - 1;
    return '${'$y'.substring(2)}-${'${y + 1}'.substring(2)}';
  }

  String _nextNo(String kind, int t) {
    final k = '$kind:${fy(t)}';
    seq[k] = (seq[k] ?? 0) + 1;
    return '${kind == 'estimate' ? 'EST' : 'INV'}/${fy(t)}/${'${seq[k]}'.padLeft(4, '0')}';
  }

  /// Totals with CGST+SGST (same state) or IGST (other state), rounded to the rupee.
  Map<String, dynamic> computeBill(Map<String, dynamic> b) {
    double r2(num n) => (n * 100).round() / 100;
    final shopState = gstin.length >= 2 ? gstin.substring(0, 2) : '';
    final pg = '${b['partyGstin'] ?? ''}';
    final partyState = pg.length >= 2 ? pg.substring(0, 2) : shopState;
    final inter = shopState.isNotEmpty && partyState.isNotEmpty && shopState != partyState;
    final gstOn = gstRegistered;
    double taxable = 0, tax = 0;
    final lines = [
      for (final l in (b['lines'] as List).cast<Map<String, dynamic>>())
        () {
          final amt = r2(numOf(l['qty']) * numOf(l['rate']));
          final t = gstOn ? r2(amt * numOf(l['gstRate']) / 100) : 0.0;
          taxable += amt;
          tax += t;
          return {...l, 'amount': amt, 'tax': t};
        }(),
    ];
    taxable = r2(taxable);
    tax = r2(tax);
    final exact = taxable + tax, total = exact.roundToDouble();
    return {
      'lines': lines, 'taxable': taxable, 'cgst': inter ? 0.0 : r2(tax / 2), 'sgst': inter ? 0.0 : r2(tax / 2),
      'igst': inter ? tax : 0.0, 'roundOff': r2(total - exact), 'total': total, 'inter': inter, 'gstOn': gstOn,
    };
  }

  /// Voice orders (add_order lines) become one estimate per customer, billed later with one tap.
  Future<List<Map<String, dynamic>>> saveOrders(List<Map<String, dynamic>> orders) async {
    final by = <String, List<Map<String, dynamic>>>{};
    for (final a in orders) {
      by.putIfAbsent(keyOf('${a['party'] ?? ''}'), () => []).add(a);
    }
    final made = <Map<String, dynamic>>[];
    for (final lines in by.values) {
      final party = '${lines.first['party'] ?? ''}'.trim();
      final draft = <String, dynamic>{
        'id': '${DateTime.now().microsecondsSinceEpoch}', 'kind': 'estimate', 'party': party,
        'partyGstin': parties[keyOf(party)]?.gstin ?? '', 'mode': 'credit', 'note': i18n.tr('Order (awaaz se)'), 'order': true,
        'lines': [
          for (final a in lines)
            () {
              final it = items[keyOf('${a['item'] ?? ''}')];
              final qty = numOf(a['qty']) == 0 ? 1.0 : numOf(a['qty']);
              final rate = numOf(a['rate']) != 0 ? numOf(a['rate']) : numOf(a['amount']) != 0 ? numOf(a['amount']) / qty : (it?.price ?? 0);
              return <String, dynamic>{'name': '${a['item'] ?? ''}', 'hsn': it?.hsn ?? '', 'qty': qty, 'unit': '${a['unit'] ?? ''}'.isEmpty ? (it?.unit ?? '') : '${a['unit']}',
                'rate': rate, 'gstRate': gstRegistered ? (it?.gstRate ?? 5.0) : 0.0};
            }(),
        ],
      };
      made.add(await saveBill(draft));
    }
    return made;
  }

  /// Saves a bill. Invoices post udhaar (or cash in) and reduce stock for catalogue items.
  Future<Map<String, dynamic>> saveBill(Map<String, dynamic> draft) async {
    final t = (draft['t'] as int?) ?? DateTime.now().millisecondsSinceEpoch;
    final c = computeBill(draft);
    final bill = <String, dynamic>{...draft, ...c, 'id': draft['id'] ?? '${DateTime.now().microsecondsSinceEpoch}', 't': t, 'no': draft['no'] ?? _nextNo('${draft['kind']}', t), 'status': 'active'};
    if (draft['kind'] == 'invoice') {
      final party = '${draft['party'] ?? ''}'.trim();
      if (draft['mode'] == 'credit') {
        final e = apply({'type': 'add_credit', 'party': party, 'amount': c['total'], 'note': 'Bill ${bill['no']}', 't': t}, 'bill');
        bill['entryId'] = e?.id;
      } else {
        cash.add({'id': '${DateTime.now().microsecondsSinceEpoch}', 't': t, 'dir': 'in', 'amount': c['total'],
          'note': 'Bill ${bill['no']}${party.isNotEmpty ? ' · $party' : ''} (${draft['mode'] == 'upi' ? 'UPI' : 'Cash'})', 'ref': bill['id'], 'mode': draft['mode']});
      }
      final stock = <Map<String, dynamic>>[];
      for (final l in (c['lines'] as List).cast<Map<String, dynamic>>()) {
        if (!items.containsKey(keyOf('${l['name']}'))) continue; // only catalogue items carry stock
        apply({'type': 'update_stock', 'item': l['name'], 'qty': -numOf(l['qty']).abs(), 'unit': l['unit'], 'note': 'Bill ${bill['no']}', 't': t}, 'bill');
        stock.add({'name': l['name'], 'qty': numOf(l['qty']), 'unit': l['unit']});
      }
      bill['stock'] = stock;
      final pg = '${draft['partyGstin'] ?? ''}';
      if (party.isNotEmpty && pg.isNotEmpty) parties[keyOf(party)]?.gstin = pg;
    }
    bills.removeWhere((x) => x['id'] == bill['id']);
    bills.insert(0, bill);
    await save();
    return bill;
  }

  Future<void> cancelBill(String id) async {
    final b = bills.firstWhere((x) => x['id'] == id);
    if (b['status'] == 'cancelled') return;
    if (b['kind'] == 'invoice') {
      if (b['entryId'] != null) {
        parties[keyOf('${b['party']}')]?.entries.removeWhere((e) => e.id == b['entryId']);
      } else {
        cash.removeWhere((c) => c['ref'] == id);
      }
      for (final s in ((b['stock'] ?? []) as List).cast<Map>()) {
        apply({'type': 'update_stock', 'item': s['name'], 'qty': numOf(s['qty']).abs(), 'unit': s['unit'], 'note': 'Cancel ${b['no']}'}, 'bill');
      }
    }
    b['status'] = 'cancelled';
    await save();
  }

  // ---------- Cashbook ----------
  Future<void> addCash({required String dir, required double amount, String note = '', String mode = 'cash', String category = '', int? t}) async {
    cash.add({'id': '${DateTime.now().microsecondsSinceEpoch}', 't': t ?? DateTime.now().millisecondsSinceEpoch, 'dir': dir,
      'amount': amount, 'note': note.isEmpty ? category : note, 'mode': mode, 'category': category});
    await save();
  }

  Future<void> deleteCash(String id) async {
    cash.removeWhere((c) => c['id'] == id);
    await save();
  }

  // ---------- CSV import (Name, Phone, Balance[, Type]) ----------
  (int, int) importParties(List<List<String>> rows) {
    if (rows.isEmpty) return (0, 0);
    final head = rows.first.map((h) => h.toLowerCase()).toList();
    final hasHead = head.any((h) => RegExp(r'name|naam|phone|mobile|balance|baaki').hasMatch(h));
    int col(RegExp re, int d) { final i = head.indexWhere((h) => re.hasMatch(h)); return hasHead && i >= 0 ? i : d; }
    final ci = (col(RegExp(r'name|naam'), 0), col(RegExp(r'phone|mobile'), 1), col(RegExp(r'balance|baaki|amount|due'), 2), col(RegExp(r'type|kind'), -1));
    var added = 0, skipped = 0;
    for (final r in rows.skip(hasHead ? 1 : 0)) {
      String cell(int i) => i >= 0 && i < r.length ? r[i].trim() : '';
      final name = cell(ci.$1);
      if (name.isEmpty || parties.containsKey(keyOf(name))) { skipped++; continue; }
      final supplier = ci.$4 >= 0 && cell(ci.$4).toLowerCase().contains('supp');
      final p = party(name, kind: supplier ? 'supplier' : 'customer')!;
      final digits = cell(ci.$2).replaceAll(RegExp(r'\D'), '');
      p.phone = digits.length > 10 ? digits.substring(digits.length - 10) : digits;
      final bal = double.tryParse(cell(ci.$3).replaceAll(RegExp(r'[^0-9.\-]'), '')) ?? 0;
      if (bal != 0) apply({'type': 'import_khata', 'party': name, 'amount': supplier ? -bal.abs() : bal, 'note': 'Import'}, 'import');
      added++;
    }
    return (added, skipped);
  }

  Future<void> reset() async {
    parties.clear();
    items.clear();
    bills.clear();
    cash.clear();
    bin.clear();
    seq.clear();
    deleted.clear();
    extra = {};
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

  /// Every reminder and statement ends with this line: the customer sees how the shop keeps its khata (ref=wa counts the visits).
  static const shareUrl = 'https://munshi.blackprism.in/get?ref=wa';
  String sentWith(String l) => i18n.tr('sent_with_munshi', l).replaceAll('{url}', shareUrl);

  String reminderText(Party p) {
    final l = p.lang;
    final footer = '\n\n${sentWith(l)}';
    final shop = shopName.isEmpty ? i18n.tr('Munshi', l) : shopName;
    return i18n.tr('reminder_msg', l)
            .replaceAll('{name}', p.name)
            .replaceAll('{shop}', shop)
            .replaceAll('{amount}', rupees(p.balance))
            .replaceAll('{due}', p.due.isNotEmpty ? ' (${i18n.tr('due', l)} ${fmtDue(p.due)})' : '')
            // "Sharma ji" + template's "ji" must not become "Sharma ji ji".
            .replaceAllMapped(RegExp('(${RegExp.escape(p.name)})\\s+(ji|जी)(?=[\\s,।.!]|\$)', caseSensitive: false),
                (m) => RegExp(r'(\bji|जी)$', caseSensitive: false).hasMatch(p.name) ? p.name : m[0]!) +
        (shopPhone.isNotEmpty ? ' — $shopPhone' : '') +
        (upi.isNotEmpty ? '\n${i18n.tr('UPI se pay karein', l)}: ${upiLink(p.balance, shopName)}' : '') +
        footer;
  }

  String statementText(Party p) {
    final rows = [...p.entries]..sort((a, b) => b.t.compareTo(a.t));
    final lines = rows.take(15).map((e) =>
        '${shortDate(e.t)}  ${e.delta > 0 ? 'Diye' : 'Mile'} ${rupees(e.delta)}${e.item.isNotEmpty ? ' (${e.item})' : ''}');
    return '*${shopName.isEmpty ? 'Khata' : shopName} — ${p.name}*\n${lines.join('\n')}\n\n'
        '*${i18n.tr('Baaki')}: ${rupees(p.balance)}* (${i18n.tr(p.words.$1)})\n\n${sentWith(p.lang)}';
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
