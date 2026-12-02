import 'package:flutter/material.dart';
import 'package:flutter_native_contact_picker/flutter_native_contact_picker.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../i18n.dart';
import '../main.dart';
import '../setup_voice.dart';
import '../store.dart';

/// Business setup as a short conversation: Munshi asks one question at a time, mostly answered with one tap.
/// Works for a one-person kirana up to a distributor with branches: the answers decide which tabs and tools are on.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key, this.editing = false});
  final bool editing;
  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

/// What to do right after setup (picked in the last question); HomeScreen runs it once.
String pendingStart = '';

/// Tests feed recognised speech through this, as the microphone would.
@visibleForTesting
void Function(String said)? setupHeardForTest;

const businessSizes = [
  ('micro', '🧍', 'Sirf main', 'Akela chalata hoon'),
  ('small', '👥', '2–10 log', 'Chhoti dukaan ya team'),
  ('medium', '🏬', '11–50 log', 'Kai counter, godown ya salesman'),
  ('large', '🏢', '50+ log / kai branch', 'Distributor, chain ya factory'),
];
const turnoverBands = [
  ('lt40l', '₹40 lakh se kam'),
  ('40l-1.5cr', '₹40 lakh – 1.5 crore'),
  ('1.5-5cr', '₹1.5 – 5 crore'),
  ('gt5cr', '₹5 crore se zyada'),
];
const featureList = [
  ('khata', Icons.menu_book, 'Udhaar khata'),
  ('bills', Icons.receipt_long, 'GST bill banana'),
  ('stock', Icons.inventory_2_outlined, 'Stock / maal'),
  ('cash', Icons.account_balance_wallet_outlined, 'Cashbook / kharcha'),
  ('orders', Icons.local_shipping_outlined, 'Orders aur credit limit'),
];
const startOptions = [
  ('photo', Icons.photo_camera_outlined, 'Purane khate ki photo se', 'Munshi saare baaki khud padh lega'),
  ('contacts', Icons.contacts_outlined, 'Phone contacts se grahak', 'Ek-ek karke chuniye'),
  ('csv', Icons.upload_file, 'Excel / CSV se', 'Name, Phone, Balance'),
  ('demo', Icons.dataset_outlined, 'Demo dukaan dekho', 'Sample data ke saath ghoom kar dekhiye'),
  ('empty', Icons.play_arrow_rounded, 'Khali shuru karo', 'Pehli entry bolkar karein'),
];

/// Sensible defaults from the business type and size; the shopkeeper can change them.
Set<String> defaultFeatures(String type, String size, bool gst) => {
      'khata',
      if (gst || size != 'micro' || type == 'wholesaler' || type == 'distributor' || type == 'manufacturer') 'bills',
      if (type != 'services') 'stock',
      if (size != 'micro') 'cash',
      if (type == 'distributor' || type == 'wholesaler' || size == 'large' || size == 'medium') 'orders',
    };

class _SetupScreenState extends State<SetupScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  late String _name = [store.firstName, store.lastName].where((x) => x.isNotEmpty).join(' ');
  late String _shop = store.shopName;
  late String _type = store.businessType;
  late String _size = store.businessSize;
  late String _turnover = store.turnover;
  late bool? _gst = store.shopName.isEmpty ? null : store.gstRegistered;
  late String _gstin = store.gstin;
  late Set<String> _feats = {...store.features};
  bool _featsTouched = false;
  late String _upi = store.upi;
  String _start = '';
  int _step = 0;
  String? _error;

  // Voice: Munshi reads each question aloud; the mic answers it. After the first spoken answer it listens again
  // after every question, so the whole setup can be done hands-free.
  final _tts = FlutterTts();
  final _stt = SpeechToText();
  bool _speak = true; // read questions aloud (speaker button in the app bar, remembered)
  bool _handsFree = false;
  bool _listening = false;
  bool _sttReady = false;
  String _heard = '';
  int _misses = 0;
  int _turn = 0; // anything still in flight for an older question is dropped

  List<String> get _steps => [
        'name', 'shop', 'type', 'size', 'turnover', 'gst',
        if (_gst == true) 'gstin',
        'features', 'upi',
        if (!widget.editing) 'start',
        'done',
      ];
  String get _cur => _steps[_step];

  @override
  void initState() {
    super.initState();
    _text.text = _name;
    setupHeardForTest = _onHeard;
    SharedPreferences.getInstance().then((p) {
      if (!mounted) return;
      setState(() => _speak = p.getBool('setupVoice') ?? true);
      _say(null);
    });
  }

  @override
  void dispose() {
    if (setupHeardForTest == _onHeard) setupHeardForTest = null;
    _turn++;
    _quiet();
    super.dispose();
  }

  void _quiet() {
    try { _tts.stop(); } catch (_) {}
    try { _stt.cancel(); } catch (_) {}
  }

  /// Speak [text] (default: the current question and its tip), then listen if the conversation is hands-free.
  Future<void> _say(String? text) async {
    final turn = ++_turn;
    if (_listening) {
      try { await _stt.cancel(); } catch (_) {}
      if (mounted) setState(() => _listening = false);
    }
    if (_speak) {
      try {
        final code = ttsCodes[lang] ?? 'hi-IN';
        await _tts.stop();
        await _tts.setLanguage(await _tts.isLanguageAvailable(code) == true ? code : 'hi-IN');
        await _tts.awaitSpeakCompletion(true);
        await _tts.speak(text ?? [_question(_cur), _tip(_cur)].whereType<String>().join(' '));
      } catch (_) {/* no speech engine: the question is on screen anyway */}
    }
    if (mounted && turn == _turn && _handsFree) _listen();
  }

  Future<void> _listen() async {
    if (_listening) return;
    try { await _tts.stop(); } catch (_) {}
    final turn = _turn;
    try {
      if (!_sttReady) {
        _sttReady = await _stt.initialize(
          onStatus: (st) { if ((st == 'done' || st == 'notListening') && mounted && _listening && _heard.isEmpty) setState(() => _listening = false); },
          onError: (e) { if (mounted) setState(() { _listening = false; _handsFree = false; }); }, // silence: wait for a tap
        );
        if (!_sttReady) {
          if (mounted) setState(() { _handsFree = false; _error = tr('Mic ki permission chahiye.'); });
          return;
        }
      }
      if (!mounted || turn != _turn) return;
      final want = (ttsCodes[lang] ?? 'hi-IN').replaceAll('-', '_');
      final locales = await _stt.locales();
      final localeId = locales.any((l) => l.localeId == want) ? want : locales.any((l) => l.localeId == 'hi_IN') ? 'hi_IN' : null;
      setState(() { _listening = true; _heard = ''; _error = null; });
      await _stt.listen(
        listenOptions: SpeechListenOptions(partialResults: true, cancelOnError: true, localeId: localeId,
            pauseFor: const Duration(seconds: 3), listenFor: const Duration(seconds: 20),
            listenMode: const {'name', 'shop', 'gstin', 'upi'}.contains(_cur) ? ListenMode.dictation : ListenMode.confirmation),
        onResult: (r) {
          if (!mounted || turn != _turn) return;
          setState(() => _heard = r.recognizedWords);
          if (r.finalResult) _onHeard(r.recognizedWords);
        },
      );
    } catch (_) {
      if (mounted) setState(() { _listening = false; _handsFree = false; });
    }
  }

  void _tapMic() {
    if (_listening) {
      try { _stt.stop(); } catch (_) {} // ends now; the final words still arrive
      return;
    }
    _handsFree = true;
    _misses = 0;
    _listen();
  }

  Future<void> _toggleSpeak() async {
    setState(() => _speak = !_speak);
    if (!_speak) { try { await _tts.stop(); } catch (_) {} }
    (await SharedPreferences.getInstance()).setBool('setupVoice', _speak);
  }

  /// A spoken reply to the current question.
  void _onHeard(String said) {
    setState(() => _listening = false);
    final h = parseSetupVoice(_cur, said);
    if (!h.understood) return _missed();
    _misses = 0;
    switch (_cur) {
      case 'name' || 'shop' || 'gstin':
        _setText(h.text!);
        _submitText();
      case 'upi':
        if (h.later) { _upi = ''; _next(); } else { _setText(h.text ?? ''); _submitText(); }
      case 'type' || 'size' || 'turnover' || 'start':
        if (h.pick == null) return _missed();
        setState(() => switch (_cur) { 'type' => _type = h.pick!, 'size' => _size = h.pick!, 'turnover' => _turnover = h.pick!, _ => _start = h.pick! });
        _next();
      case 'gst':
        if (h.yes == null) return _missed();
        setState(() { _gst = h.yes; if (h.yes == false) _gstin = ''; });
        _next();
      case 'features':
        if (h.next) return _next();
        setState(() { _featsTouched = true; _feats..addAll(h.add)..removeAll(h.remove.difference({'khata'})); });
        _say(tr('Theek hai. Aur kuch badalna hai? Nahi to "aage" boliye.'));
      default:
        if (h.yes == true) { _finish(); } else { _missed(); }
    }
  }

  void _missed() {
    _misses++;
    if (_misses >= 3) _handsFree = false; // stop asking again and again; taps still work
    final msg = tr(_misses >= 3 ? 'Samajh nahi aaya. Neeche chuniye ya likhiye.' : 'Samajh nahi aaya. Dobara boliye ya neeche chuniye.');
    setState(() => _error = msg);
    _say(msg);
  }

  /// A wrong GSTIN/UPI/empty name: show it, and say it when the conversation is by voice.
  void _fail(String msg) {
    setState(() => _error = msg);
    if (_handsFree) _say(msg);
  }

  String _question(String s) => switch (s) {
        'name' => tr('Namaste! Main Munshi hoon, aapka hisaab-kitaab sambhalunga. Aapka naam kya hai?'),
        'shop' => '${_name.isEmpty ? '' : '${_name.split(' ').first} ${tr('ji')}, '}${tr('aapke business ka naam kya hai?')}',
        'type' => tr('Aap kya kaam karte hain?'),
        'size' => tr('Business mein kitne log kaam karte hain?'),
        'turnover' => tr('Saal ki bikri (turnover) lagbhag kitni hai?'),
        'gst' => tr('Kya aapka business GST registered hai?'),
        'gstin' => tr('Apna 15 akshar ka GSTIN likhiye. State main khud samajh lunga.'),
        'features' => tr('Munshi se kya-kya kaam lena hai? Jitne chahein chuniye.'),
        'upi' => tr('Payment ke liye UPI ID? Reminder aur bill par pay-link lagega.'),
        'start' => tr('Aakhri sawaal: shuruaat kaise karein?'),
        _ => tr('Ho gaya! Aapka Munshi taiyaar hai.'),
      };

  String? _tip(String s) => switch (s) {
        'gst' when _turnover == 'lt40l' => tr('40 lakh se kam bikri par saaman bechne walon ke liye GST zaroori nahi (services: 20 lakh).'),
        'gst' when _turnover == 'gt5cr' => tr('5 crore se upar e-invoice (IRN) zaroori hai. Munshi bill banata hai; IRN ke liye apne CA se baat karein.'),
        'features' => tr('Baad mein More → Business setup se badal sakte hain.'),
        _ => null,
      };

  String _answer(String s) => switch (s) {
        'name' => _name,
        'shop' => _shop,
        'type' => () { final b = businessTypes.where((b) => b.$1 == _type); return b.isEmpty ? '' : '${b.first.$2} ${tr(b.first.$3)}'; }(),
        'size' => () { final b = businessSizes.where((b) => b.$1 == _size); return b.isEmpty ? '' : '${b.first.$2} ${tr(b.first.$3)}'; }(),
        'turnover' => () { final b = turnoverBands.where((b) => b.$1 == _turnover); return b.isEmpty ? tr('Pata nahi') : tr(b.first.$2); }(),
        'gst' => _gst == null ? '' : tr(_gst! ? 'Haan' : 'Nahi'),
        'gstin' => '$_gstin${gstStates[_gstin.length >= 2 ? _gstin.substring(0, 2) : ''] != null ? ' · ${gstStates[_gstin.substring(0, 2)]}' : ''}',
        'features' => featureList.where((f) => _feats.contains(f.$1)).map((f) => tr(f.$3)).join(', '),
        'upi' => _upi.isEmpty ? tr('Baad mein') : _upi,
        'start' => () { final b = startOptions.where((b) => b.$1 == _start); return b.isEmpty ? '' : tr(b.first.$3); }(),
        _ => '',
      };

  void _go(int step) {
    setState(() {
      _step = step.clamp(0, _steps.length - 1);
      _error = null;
      _setText(switch (_cur) { 'name' => _name, 'shop' => _shop, 'gstin' => _gstin, 'upi' => _upi, _ => '' });
      if (_cur == 'features' && !_featsTouched && (_feats.isEmpty || !widget.editing)) _feats = defaultFeatures(_type, _size, _gst == true);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    });
    _say(null);
  }

  void _next() => _go(_step + 1);

  /// Replace the answer box text with the cursor at the end. (`controller.text = …` leaves the cursor at -1,
  /// and some Android keyboards then stop sending letters to the box.)
  void _setText(String t) => _text.value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));

  void _submitText() {
    final v = _text.text.trim();
    switch (_cur) {
      case 'name':
        if (v.isEmpty) return _fail(tr('Apna naam likhiye.'));
        _name = v;
      case 'shop':
        if (v.isEmpty) return _fail(tr('Business ka naam likhiye.'));
        _shop = v;
      case 'gstin':
        final g = v.toUpperCase().replaceAll(' ', '');
        if (!gstinValid(g)) return _fail(tr('GSTIN sahi nahi lag raha. 15 akshar check karein.'));
        _gstin = g;
      case 'upi':
        if (v.isNotEmpty && !RegExp(r'^[\w.\-]{2,}@[a-zA-Z]{2,}$').hasMatch(v)) return _fail(tr('UPI ID aisi dikhti hai: naam@okaxis'));
        _upi = v;
    }
    _next();
  }

  Future<void> _finish() async {
    _turn++;
    _quiet();
    final parts = _name.trim().split(RegExp(r'\s+'));
    await store.setProfile(
      first: parts.first, last: parts.length > 1 ? parts.sublist(1).join(' ') : '',
      type: _type.isEmpty ? 'others' : _type, gst: _gst == true, gstinValue: _gstin, name: _shop,
      size: _size, turnoverBand: _turnover, feats: _feats.isEmpty ? {'khata'} : _feats, upiId: _upi,
    );
    pendingStart = _start;
    if (_start == 'demo') store.loadSample();
    if (widget.editing && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final steps = _steps;
    return Scaffold(
      appBar: AppBar(
        leading: _step > 0 ? IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => _go(_step - 1)) : (widget.editing ? null : const SizedBox.shrink()),
        title: Text(tr(widget.editing ? 'Business setup' : 'Munshi setup')),
        actions: [
          IconButton(
            tooltip: tr(_speak ? 'Awaaz band karein' : 'Sawaal bolkar sunaye'),
            icon: Icon(_speak ? Icons.volume_up : Icons.volume_off),
            onPressed: _toggleSpeak,
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(value: (_step + 1) / steps.length, backgroundColor: context.mc.line, color: context.mc.brand),
        ),
      ),
      body: Column(children: [
        Expanded(
          // reverse: newest at the bottom and kept in view when the keyboard opens
          child: ListView(controller: _scroll, reverse: true, padding: const EdgeInsets.fromLTRB(14, 16, 14, 8), children: [
            for (var i = 0; i < _step; i++) ...[
              _bubble(_question(steps[i]), me: false, faded: true),
              if (steps[i] != 'done') _bubble(_answer(steps[i]), me: true, onTap: () => _go(i)),
            ],
            _bubble(_question(_cur), me: false),
            if (_tip(_cur) != null) _note(_tip(_cur)!),
            if (_cur == 'done') _summary(),
          ].reversed.toList()),
        ),
        if (_error != null) Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Text(_error!, style: TextStyle(color: context.mc.recv))),
        SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 12), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [_voiceBar(), _input()]))),
      ]),
    );
  }

  /// What Munshi is hearing, and the mic. One tap starts a hands-free conversation.
  Widget _voiceBar() => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Expanded(
            child: Text(
              _listening ? (_heard.isEmpty ? tr('Sun raha hoon… boliye') : '“$_heard”') : tr('Mic dabaiye aur bolkar jawab dijiye'),
              maxLines: 2, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: _listening ? context.mc.brand : context.mc.muted, fontWeight: _listening ? FontWeight.w600 : FontWeight.w400),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
            tooltip: tr(_listening ? 'Bas' : 'Bolkar jawab do'),
            onPressed: _tapMic,
            icon: Icon(_listening ? Icons.stop_rounded : Icons.mic),
            style: IconButton.styleFrom(backgroundColor: _listening ? context.mc.recv : context.mc.brand, padding: EdgeInsets.all(12)),
          ),
        ]),
      );

  Widget _bubble(String text, {required bool me, bool faded = false, VoidCallback? onTap}) => Align(
        alignment: me ? Alignment.centerRight : Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
            if (!me) ...[
              CircleAvatar(radius: 14, backgroundColor: context.mc.brand.withValues(alpha: faded ? .4 : 1), child: Text('M', style: TextStyle(color: context.mc.onBrand, fontSize: 13, fontWeight: FontWeight.w800))),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 300),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: me ? context.mc.brandTint : context.mc.surface,
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(16), topRight: const Radius.circular(16),
                      bottomLeft: Radius.circular(me ? 16 : 4), bottomRight: Radius.circular(me ? 4 : 16)),
                    boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 3, offset: Offset(0, 1))],
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Flexible(child: Text(text, style: TextStyle(fontSize: 15.5, height: 1.35, color: faded && !me ? context.mc.muted : context.mc.ink, fontWeight: me ? FontWeight.w600 : FontWeight.w500))),
                    if (onTap != null) Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.edit, size: 14, color: context.mc.muted)),
                  ]),
                ),
              ),
            ),
          ]),
        ),
      );

  Widget _note(String s) => Padding(
        padding: const EdgeInsets.fromLTRB(36, 0, 24, 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.info_outline, size: 16, color: context.mc.muted),
          const SizedBox(width: 6),
          Expanded(child: Text(s, style: TextStyle(fontSize: 13, color: context.mc.muted))),
        ]),
      );

  Widget _summary() => Card(
        margin: const EdgeInsets.only(top: 4, left: 36),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_shop, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: context.mc.brand)),
            Text([_answer('type'), _answer('size'), if (_gst == true) 'GST ${_answer('gstin')}'].where((x) => x.isNotEmpty).join(' · '), style: TextStyle(color: context.mc.muted)),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final f in featureList.where((f) => _feats.contains(f.$1)))
                Chip(avatar: Icon(f.$2, size: 16, color: context.mc.brand), label: Text(tr(f.$3)), visualDensity: VisualDensity.compact),
            ]),
          ]),
        ),
      );

  Widget _choices<T>(List<T> items, String Function(T) id, Widget Function(T, bool) label, String current, void Function(String) pick) => Wrap(
        spacing: 8, runSpacing: 8,
        children: [
          for (final it in items)
            ChoiceChip(
              label: label(it, id(it) == current),
              selected: id(it) == current,
              showCheckmark: false,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              onSelected: (_) { pick(id(it)); _next(); },
            ),
        ],
      );

  /// Two cards per row across the full width; one tap answers and moves on.
  Widget _grid(List<(String, String, String, String)> items, String current, void Function(String) pick) => LayoutBuilder(
        builder: (context, c) => Wrap(spacing: 8, runSpacing: 8, children: [
          for (final it in items)
            SizedBox(
              width: (c.maxWidth - 8) / 2,
              child: Material(
                color: it.$1 == current ? context.mc.brandTint : context.mc.surface,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: it.$1 == current ? context.mc.brand : context.mc.line)),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () { pick(it.$1); _next(); },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text('${it.$2}  ${tr(it.$3)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(tr(it.$4), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: context.mc.muted)),
                    ]),
                  ),
                ),
              ),
            ),
        ]),
      );

  Widget _input() {
    switch (_cur) {
      case 'name' || 'shop' || 'gstin' || 'upi':
        return Row(children: [
          Expanded(
            child: TextField(
              key: ValueKey('answer-$_cur'), // a fresh box (and keyboard connection) for every typed question
              controller: _text,
              autofocus: true,
              textCapitalization: _cur == 'gstin' ? TextCapitalization.characters : _cur == 'upi' ? TextCapitalization.none : TextCapitalization.words,
              keyboardType: _cur == 'upi' ? TextInputType.emailAddress : TextInputType.text,
              maxLength: _cur == 'gstin' ? 15 : null,
              onSubmitted: (_) => _submitText(),
              decoration: InputDecoration(
                hintText: switch (_cur) { 'name' => tr('Jaise: Rakesh Sharma'), 'shop' => tr('Sharma Kirana Store'), 'gstin' => '23ABCDE1234F1Z5', _ => 'sharmastore@okaxis' },
                counterText: '',
                hintStyle: TextStyle(color: context.mc.muted, fontStyle: FontStyle.italic),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              ),
            ),
          ),
          if (_cur == 'upi') TextButton(onPressed: () { _upi = ''; _next(); }, child: Text(tr('Baad mein'))),
          const SizedBox(width: 6),
          IconButton.filled(onPressed: _submitText, icon: Icon(Icons.send), style: IconButton.styleFrom(backgroundColor: context.mc.brand, padding: EdgeInsets.all(14))),
        ]);
      case 'type':
        return _grid(businessTypes, _type, (v) => _type = v);
      case 'size':
        return _grid(businessSizes, _size, (v) => _size = v);
      case 'turnover':
        return _choices([...turnoverBands, ('', 'Pata nahi')], (b) => b.$1, (b, _) => Text(tr(b.$2)), _turnover, (v) => _turnover = v);
      case 'gst':
        return Row(children: [
          Expanded(child: FilledButton(onPressed: () { setState(() => _gst = true); _next(); }, style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)), child: Text(tr('Haan, GST hai')))),
          const SizedBox(width: 10),
          Expanded(child: OutlinedButton(onPressed: () { setState(() { _gst = false; _gstin = ''; }); _next(); }, style: OutlinedButton.styleFrom(padding: const EdgeInsets.all(16)), child: Text(tr('Nahi')))),
        ]);
      case 'features':
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final f in featureList)
              FilterChip(
                avatar: Icon(f.$2, size: 18),
                label: Text(tr(f.$3)),
                selected: _feats.contains(f.$1),
                onSelected: f.$1 == 'khata' ? null : (s) => setState(() { _featsTouched = true; s ? _feats.add(f.$1) : _feats.remove(f.$1); }),
              ),
          ]),
          const SizedBox(height: 10),
          FilledButton(onPressed: _next, style: FilledButton.styleFrom(padding: const EdgeInsets.all(14)), child: Text(tr('Aage'))),
        ]);
      case 'start':
        return Column(mainAxisSize: MainAxisSize.min, children: [
          for (final o in startOptions)
            Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                dense: true,
                leading: Icon(o.$2, color: context.mc.brand),
                title: Text(tr(o.$3), style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(tr(o.$4)),
                trailing: _start == o.$1 ? Icon(Icons.check_circle, color: context.mc.brand) : Icon(Icons.chevron_right),
                onTap: () { setState(() => _start = o.$1); _next(); },
              ),
            ),
        ]);
      default: // done
        return FilledButton.icon(
          onPressed: _finish,
          icon: const Icon(Icons.rocket_launch_outlined),
          style: FilledButton.styleFrom(padding: const EdgeInsets.all(16), minimumSize: const Size.fromHeight(52)),
          label: Text(tr(widget.editing ? 'Save karein' : 'Munshi shuru karein'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        );
    }
  }
}

/// Add customers from the phone book one after another (Android's picker; no contacts permission needed).
Future<int> addFromContacts(BuildContext context) async {
  var n = 0;
  final picker = FlutterNativeContactPicker();
  while (context.mounted) {
    final c = await picker.selectContact();
    if (c == null) break;
    final name = (c.fullName ?? '').trim();
    if (name.isEmpty) continue;
    final phone = ((c.selectedPhoneNumber ?? (c.phoneNumbers?.isNotEmpty == true ? c.phoneNumbers!.first : '')).replaceAll(RegExp(r'\D'), ''));
    final p = store.party(name)!;
    if (phone.isNotEmpty) p.phone = phone.length > 10 ? phone.substring(phone.length - 10) : phone;
    n++;
    await store.save();
    if (!context.mounted) break;
    final more = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      content: Text('$name ✓  ($n)\n${tr('Aur grahak jodein?')}'),
      actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Bas'))), FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('Aur jodo')))],
    ));
    if (more != true) break;
  }
  return n;
}
