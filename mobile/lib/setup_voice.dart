// Spoken answers to the setup questions, understood on the phone (no server call, works offline).
// The words come from the "voice" section of the shared i18n.json, so the web app understands the same replies.
import 'i18n.dart';

/// What a spoken reply means for one setup question.
class Heard {
  String? pick; // the option id (type, size, turnover band, start); '' = "don't know" for turnover
  bool? yes; // GST yes/no, or "go ahead" on the last step
  bool next = false; // features: move on
  bool later = false; // UPI: skip for now
  final add = <String>{}, remove = <String>{}; // features named in the reply
  String? text; // name, business name, GSTIN or UPI ID as heard
  bool get understood => pick != null || yes != null || next || later || add.isNotEmpty || remove.isNotEmpty || (text != null && text!.isNotEmpty);
}

const _digits = {'०': '0', '१': '1', '२': '2', '३': '3', '४': '4', '५': '5', '६': '6', '७': '7', '८': '8', '९': '9',
  '০': '0', '১': '1', '২': '2', '৩': '3', '৪': '4', '৫': '5', '৬': '6', '৭': '7', '৮': '8', '৯': '9'};

String _norm(String s) {
  var t = s.toLowerCase();
  _digits.forEach((k, v) => t = t.replaceAll(k, v));
  return ' ${t.replaceAll(RegExp(r'[,!?;:"“”।॥\-–]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim()} ';
}

List<String> _words(String key) => ((voiceWords[key] ?? const []) as List).map((e) => '$e'.toLowerCase()).toList();

/// Short words ("ha", "na", "do", "हा") only count as a whole word; longer ones anywhere ("distribut" in
/// "distributor", "कैश" in "कैशबुक"). Indic vowel signs are runes of their own, so only Latin uses the 3-letter limit.
bool _whole(String w) => w.contains(' ') || w.runes.length <= 2 || (w.runes.length <= 3 && RegExp(r'^[a-z]+$').hasMatch(w));
bool _has(String text, String key) => _words(key).any((w) => _whole(w) ? text.contains(' $w ') : text.contains(w));

List<double> _numbers(String t) {
  final out = [for (final m in RegExp(r'\d+(?:\.\d+)?').allMatches(t)) double.parse(m.group(0)!)];
  final nums = Map<String, dynamic>.from(voiceWords['numbers'] ?? {});
  for (final w in t.trim().split(' ')) {
    if (nums[w] is num) out.add((nums[w] as num).toDouble());
  }
  return out;
}

String _sizeFor(double n, bool more) => n <= 1 ? 'micro' : n <= 10 ? (n == 10 && more ? 'medium' : 'small') : n <= 50 ? (n == 50 && more ? 'large' : 'medium') : 'large';

String? _turnover(String t) {
  if (_has(t, 'dontknow')) return '';
  var s = t;
  for (final w in _words('half')) {
    s = s.replaceAll(w, w.startsWith('dh') || w.startsWith('ढा') || w.startsWith('আড়') ? ' 2.5 ' : ' 1.5 ');
  }
  final unit = [..._words('lakh').map((w) => (w, 1e5)), ..._words('crore').map((w) => (w, 1e7))];
  double? amount;
  for (final m in RegExp(r'(\d+(?:\.\d+)?)\s*([^\s\d]+)').allMatches(s)) {
    final u = unit.where((x) => m.group(2)!.startsWith(x.$1)).toList();
    if (u.isNotEmpty) { amount = double.parse(m.group(1)!) * u.first.$2; break; }
  }
  if (amount == null) {
    final big = _numbers(s).where((n) => n >= 1e5);
    if (big.isEmpty) return null;
    amount = big.first;
  }
  final less = _has(s, 'less'), more = _has(s, 'more');
  if (amount < 4e6 || (amount == 4e6 && less)) return 'lt40l';
  if (amount < 1.5e7 || (amount == 1.5e7 && !more)) return '40l-1.5cr';
  if (amount < 5e7 || (amount == 5e7 && !more)) return '1.5-5cr';
  return 'gt5cr';
}

String _upi(String said) {
  var t = said.toLowerCase().trim();
  for (final at in ['at the rate of', 'at the rate', 'एट द रेट', 'ऐट द रेट', 'এট দা রেট', ' at ', ' एट ', ' ऐट ']) {
    t = t.replaceAll(at, '@');
  }
  for (final dot in [' dot ', ' डॉट ', ' ডট ']) {
    t = t.replaceAll(dot, '.');
  }
  return t.replaceAll(RegExp(r'\s+'), '');
}

/// [step] is the setup question being answered; [said] what speech recognition heard.
Heard parseSetupVoice(String step, String said) {
  final h = Heard();
  final t = _norm(said);
  if (t.trim().isEmpty) return h;
  String? first(List<String> ids, String prefix) => ids.where((id) => _has(t, '$prefix.$id')).firstOrNull;
  switch (step) {
    case 'name' || 'shop':
      h.text = said.trim().replaceAll(RegExp(r'[.।]+$'), '');
    case 'gstin':
      h.text = said.toUpperCase().replaceAll(RegExp(r'[^0-9A-Z]'), '');
    case 'upi':
      if (_has(t, 'later') || (_has(t, 'no') && !said.contains('@'))) {
        h.later = true;
      } else {
        h.text = _upi(said);
      }
    case 'type':
      // Most specific first: "dukaanon ko supply" is a distributor, not a retailer.
      h.pick = first(['services', 'distributor', 'wholesaler', 'manufacturer', 'retailer', 'others'], 'type');
    case 'size':
      final n = _numbers(t);
      if (n.isNotEmpty) {
        h.pick = _sizeFor(n.reduce((a, b) => a > b ? a : b), _has(t, 'more'));
      } else {
        h.pick = first(['micro', 'large', 'medium', 'small'], 'size');
      }
    case 'turnover':
      h.pick = _turnover(t);
    case 'gst':
      h.yes = _has(t, 'no') ? false : _has(t, 'yes') || t.contains('gst') ? true : null;
    case 'features':
      final named = ['khata', 'bills', 'stock', 'cash', 'orders'].where((f) => _has(t, 'feat.$f'));
      for (final f in named) {
        (_has(t, 'remove') ? h.remove : h.add).add(f);
      }
      h.next = named.isEmpty && (_has(t, 'next') || _has(t, 'yes'));
    case 'start':
      h.pick = first(['photo', 'csv', 'contacts', 'demo', 'empty'], 'start');
    default: // done: "haan / shuru karo / theek hai"
      h.yes = _has(t, 'no') ? null : (_has(t, 'yes') || _has(t, 'next') || _has(t, 'start.empty')) ? true : null;
  }
  return h;
}
