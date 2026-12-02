import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../api.dart';
import '../i18n.dart';
import '../main.dart';
import '../phase_c.dart';
import '../store.dart';

final _tts = FlutterTts();

Map<String, dynamic> _context(String? currentParty) => {
      'parties': store.parties.values.take(200).map((p) => {'name': p.name, 'kind': p.kind, 'balance': p.balance}).toList(),
      'items': store.items.values.take(200).map((i) => {'name': i.name, 'unit': i.unit, 'qty': i.qty}).toList(),
      'current_party': ?currentParty,
      'stats': shopStats(),
    };

/// Voice entry: Android speech recognition (chosen language) -> AI -> confirm.
Future<void> voiceEntry(BuildContext context, {String? party}) async {
  final text = await showModalBottomSheet<String>(
      context: context, isDismissible: false, enableDrag: false, builder: (_) => const _ListenSheet());
  if (text == null || text.trim().isEmpty || !context.mounted) return;
  await _run(context, {'text': text, 'source': 'voice'}, 'voice', party);
}

/// Photo entry: supplier bill or paper khata page.
Future<void> photoEntry(BuildContext context, {required bool khataPage, String? party}) async {
  final img = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1600, maxHeight: 1600, imageQuality: 85);
  if (img == null || !context.mounted) return;
  final bytes = await img.readAsBytes();
  if (!context.mounted) return;
  await _run(context, {
    'images': [{'mimeType': 'image/jpeg', 'data': base64Encode(bytes)}],
    'text': khataPage ? 'Yeh purane paper khate ka panna hai: har grahak ka baaki import karo.' : 'Yeh supplier ka bill hai.',
  }, 'photo', party);
}

/// Typed entry, same AI path.
Future<void> textEntry(BuildContext context, {String? party}) async {
  final c = TextEditingController();
  final text = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('Likh kar batao')),
      content: TextField(controller: c, autofocus: true, maxLines: 3,
          decoration: InputDecoration(hintText: tr('Sharma ji ko 20 kilo atta udhaar, 1150, kal tak'))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: Text(tr('Bhejo'))),
      ],
    ),
  );
  if (text == null || text.isEmpty || !context.mounted) return;
  await _run(context, {'text': text}, 'text', party);
}

Future<void> _run(BuildContext context, Map<String, dynamic> body, String source, String? party,
    {List<Map<String, dynamic>> history = const []}) async {
  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (_) => AlertDialog(content: Row(children: [CircularProgressIndicator(), SizedBox(width: 16), Expanded(child: Text(tr('Munshi samajh raha hai…')))])),
  );
  Map<String, dynamic>? out;
  String? err;
  try {
    out = await Api.parse({...body, 'lang': lang, 'context': _context(party), 'history': history});
  } on ApiError catch (e) {
    err = e.message;
  }
  if (!context.mounted) return;
  Navigator.of(context, rootNavigator: true).pop();
  if (err != null) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    return;
  }
  final actions = ((out!['actions'] ?? []) as List).map((a) => Map<String, dynamic>.from(a)).toList();
  if (party != null) {
    for (final a in actions) {
      if ('${a['party'] ?? ''}'.isEmpty && a['type'] != 'update_stock') a['party'] = party;
    }
  }
  await _tts.setLanguage(ttsCodes[lang] ?? 'hi-IN');
  if (!context.mounted) return;
  // Talk-back: Munshi asks for what is missing (amount, which customer) and the reply continues the same conversation.
  final ask = '${out['follow_up'] ?? ''}'.trim();
  if (ask.isNotEmpty && history.length < 3) {
    _tts.speak(ask);
    final reply = await _askBack(context, ask, '${body['text'] ?? ''}');
    _tts.stop();
    if (!context.mounted) return;
    if (reply != null && reply.isNotEmpty) {
      final said = '${out['transcript'] ?? ''}'.isNotEmpty ? '${out['transcript']}' : '${body['text'] ?? ''}';
      return _run(context, {...body, 'text': reply}, source, party, history: [...history, {'said': said, 'asked': ask}]);
    }
  }
  final say = '${out['answer'] ?? ''}'.isNotEmpty ? '${out['answer']}' : '${out['readback'] ?? ''}';
  _tts.speak(say);
  final saved = await showModalBottomSheet<List<String>>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _ConfirmSheet(out: out!, actions: actions, say: say, source: source),
  );
  _tts.stop();
  if (saved != null && saved.isNotEmpty && context.mounted) await checkLimits(context, saved);
}

/// Munshi's question; answer by voice or typing, or skip to review what was understood.
Future<String?> _askBack(BuildContext context, String question, String said) async {
  final c = TextEditingController();
  final r = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      icon: Icon(Icons.record_voice_over, color: context.mc.brand),
      title: Text(question),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (said.isNotEmpty) Text('"$said"', style: TextStyle(color: context.mc.muted, fontStyle: FontStyle.italic)),
        const SizedBox(height: 10),
        TextField(controller: c, autofocus: false, decoration: InputDecoration(hintText: tr('Jawab likho'), suffixIcon: IconButton(icon: const Icon(Icons.send), onPressed: () => Navigator.pop(d, c.text.trim()))),
            onSubmitted: (v) => Navigator.pop(d, v.trim())),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, ''), child: Text(tr('Aise hi dekho'))),
        FilledButton.icon(icon: const Icon(Icons.mic), label: Text(tr('Bolkar jawab do')), onPressed: () => Navigator.pop(d, '\u0000mic')),
      ],
    ),
  );
  if (r == '\u0000mic' && context.mounted) {
    _tts.stop();
    return showModalBottomSheet<String>(context: context, isDismissible: false, enableDrag: false, builder: (_) => const _ListenSheet());
  }
  return r;
}

class _ListenSheet extends StatefulWidget {
  const _ListenSheet();
  @override
  State<_ListenSheet> createState() => _ListenSheetState();
}

class _ListenSheetState extends State<_ListenSheet> {
  final _stt = SpeechToText();
  String _heard = '';
  String? _error;
  bool _on = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final ok = await _stt.initialize(onError: (e) {
      if (mounted && _heard.isEmpty) setState(() { _on = false; _error = 'Awaaz samajh nahi aayi. Dobara bolo.'; });
    });
    if (!ok) return setState(() => _error = 'Mic ki permission chahiye.');
    final want = (ttsCodes[lang] ?? 'hi-IN').replaceAll('-', '_');
    final locales = await _stt.locales();
    final localeId = locales.any((l) => l.localeId == want) ? want : locales.any((l) => l.localeId == 'hi_IN') ? 'hi_IN' : null;
    await _stt.listen(
      localeId: localeId,
      listenOptions: SpeechListenOptions(partialResults: true, cancelOnError: false, listenMode: ListenMode.dictation),
      pauseFor: const Duration(seconds: 4),
      listenFor: const Duration(seconds: 45),
      onResult: (r) {
        if (!mounted) return;
        setState(() => _heard = r.recognizedWords);
        if (r.finalResult && _heard.isNotEmpty) _done();
      },
    );
    if (mounted) setState(() => _on = true);
  }

  bool _closed = false;
  Future<void> _done() async {
    if (_closed) return;
    _closed = true;
    await _stt.stop();
    if (mounted) Navigator.pop(context, _heard);
  }

  @override
  void dispose() {
    _stt.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(tr(_error ?? (_on ? 'Sun raha hoon… boliye' : 'Mic chalu ho raha hai…')), style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(_heard.isEmpty ? tr('Jaise: “Sharma ji ko 20 kilo atta udhaar, 1150, kal tak”') : '“$_heard”',
              textAlign: TextAlign.center, style: TextStyle(fontSize: _heard.isEmpty ? 14 : 18, fontWeight: _heard.isEmpty ? null : FontWeight.w600)),
          const SizedBox(height: 20),
          GestureDetector(
            onTap: _on ? _done : () { setState(() => _error = null); _start(); },
            child: CircleAvatar(radius: 44, backgroundColor: _on ? context.mc.gaveBtn : context.mc.brand, child: Icon(_on ? Icons.stop_rounded : Icons.mic, size: 44, color: _on ? Colors.white : context.mc.onBrand)),
          ),
          const SizedBox(height: 10),
          Text(_on ? tr('bolne ke baad dabao') : ''),
          TextButton(onPressed: () { _closed = true; _stt.cancel(); Navigator.pop(context); }, child: Text(tr('Cancel'))),
        ]),
      ),
    );
  }
}

class _ConfirmSheet extends StatefulWidget {
  const _ConfirmSheet({required this.out, required this.actions, required this.say, required this.source});
  final Map<String, dynamic> out;
  final List<Map<String, dynamic>> actions;
  final String say, source;
  @override
  State<_ConfirmSheet> createState() => _ConfirmSheetState();
}

class _ConfirmSheetState extends State<_ConfirmSheet> {
  late final List<bool> _keep = List.filled(widget.actions.length, true);
  static final _fields = [('party', 'Naam'), ('amount', '₹'), ('item', 'Item'), ('qty', 'Qty'), ('unit', 'Unit'), ('rate', 'Rate ₹'), ('due_date', 'Due'),
    ('gstin', 'GSTIN'), ('invoice_no', 'Bill no'), ('taxable', 'Taxable ₹'), ('tax', 'GST ₹')];
  static const _numeric = {'amount', 'qty', 'rate', 'taxable', 'tax'};

  @override
  Widget build(BuildContext context) {
    final writable = widget.actions.where((a) => a['type'] != 'query_balance').isNotEmpty;
    final t = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Text(tr(writable ? 'Sahi hai?' : 'Jawab'), style: t.titleLarge),
            if ('${widget.out['transcript'] ?? ''}'.isNotEmpty)
              Padding(padding: EdgeInsets.only(top: 4), child: Text('“${widget.out['transcript']}”', style: t.bodyMedium?.copyWith(fontStyle: FontStyle.italic))),
            SizedBox(height: 6),
            Text(widget.say, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
            SizedBox(height: 10),
            for (var i = 0; i < widget.actions.length; i++)
              if (widget.actions[i]['type'] != 'query_balance') _actionCard(i),
            Text('AI ${((widget.out['latency_ms'] ?? 0) / 1000).toStringAsFixed(1)} s · ${widget.out['model'] ?? ''}', style: t.bodySmall),
            SizedBox(height: 8),
            Row(children: [
              Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(context), child: Text(tr('Cancel')))),
              SizedBox(width: 10),
              if (writable)
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: () async {
                      var n = 0;
                      final orders = <Map<String, dynamic>>[], credited = <String>[];
                      for (var i = 0; i < widget.actions.length; i++) {
                        if (!_keep[i]) continue;
                        final a = widget.actions[i];
                        if (a['type'] == 'add_order') {
                          orders.add(a); // orders become an estimate; balances and stock change only when billed
                        } else if (store.apply(a, widget.source) != null) {
                          n++;
                          if (a['type'] == 'add_credit') credited.add('${a['party'] ?? ''}');
                        }
                      }
                      await store.save();
                      final made = orders.isEmpty ? <Map<String, dynamic>>[] : await store.saveOrders(orders);
                      if (!context.mounted) return;
                      final messenger = ScaffoldMessenger.of(context);
                      Navigator.pop(context, credited);
                      messenger.showSnackBar(SnackBar(content: Text(made.isEmpty
                          ? '$n ${tr('entry save ho gayi ✓')}'
                          : '${tr('Order estimate bana')}: ${made.map((b) => b['no']).join(', ')}')));
                    },
                    child: Text(tr('Haan, save karo')),
                  ),
                ),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _actionCard(int i) {
    final a = widget.actions[i];
    final review = a['needs_review'] == true || numOf(a['confidence']) < 0.7;
    final shown = _fields.where((f) => f.$1 == 'party' || f.$1 == 'amount' || '${a[f.$1] ?? ''}'.isNotEmpty && '${a[f.$1]}' != '0');
    return Card(
      color: review ? context.mc.accentSoft : null,
      margin: EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: EdgeInsets.all(10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Checkbox(value: _keep[i], onChanged: (v) => setState(() => _keep[i] = v ?? false)),
            Text('${tr(labels[a['type']] ?? '${a['type']}')}${review ? ' · ${tr('check karo')}' : ''}', style: TextStyle(fontWeight: FontWeight.w700)),
          ]),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final f in shown)
              SizedBox(
                width: f.$1 == 'party' ? 160 : 100,
                child: TextFormField(
                  initialValue: '${a[f.$1] ?? ''}',
                  keyboardType: _numeric.contains(f.$1) ? TextInputType.number : TextInputType.text,
                  decoration: InputDecoration(labelText: tr(f.$2)),
                  onChanged: (v) => a[f.$1] = _numeric.contains(f.$1) ? numOf(v) : v,
                ),
              ),
          ]),
          if ('${a['note'] ?? ''}'.isNotEmpty) Padding(padding: EdgeInsets.only(top: 6), child: Text('${a['note']}', style: TextStyle(fontSize: 12))),
        ]),
      ),
    );
  }
}
