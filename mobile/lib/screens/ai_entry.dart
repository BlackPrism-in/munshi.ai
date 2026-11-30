import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../api.dart';
import '../i18n.dart';
import '../main.dart';
import '../store.dart';

final _tts = FlutterTts();

Map<String, dynamic> _context(String? currentParty) => {
      'parties': store.parties.values.take(200).map((p) => {'name': p.name, 'kind': p.kind, 'balance': p.balance}).toList(),
      'items': store.items.values.take(200).map((i) => {'name': i.name, 'unit': i.unit, 'qty': i.qty}).toList(),
      'current_party': ?currentParty,
    };

/// Voice entry: record -> Gemini -> confirm.
Future<void> voiceEntry(BuildContext context, {String? party}) async {
  final path = await showModalBottomSheet<String>(
      context: context, isDismissible: false, enableDrag: false, builder: (_) => _RecordSheet());
  if (path == null || !context.mounted) return;
  final bytes = await File(path).readAsBytes();
  if (!context.mounted) return;
  await _run(context, {'audio': {'mimeType': 'audio/wav', 'data': base64Encode(bytes)}}, 'voice', party);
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

Future<void> _run(BuildContext context, Map<String, dynamic> body, String source, String? party) async {
  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (_) => AlertDialog(content: Row(children: [CircularProgressIndicator(), SizedBox(width: 16), Expanded(child: Text(tr('Munshi samajh raha hai…')))])),
  );
  Map<String, dynamic>? out;
  String? err;
  try {
    out = await Api.parse({...body, 'lang': lang, 'context': _context(party)});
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
  final say = '${out['answer'] ?? ''}'.isNotEmpty ? '${out['answer']}' : '${out['readback'] ?? ''}';
  await _tts.setLanguage(ttsCodes[lang] ?? 'hi-IN');
  _tts.speak(say);
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (_) => _ConfirmSheet(out: out!, actions: actions, say: say, source: source),
  );
  _tts.stop();
}

class _RecordSheet extends StatefulWidget {
  _RecordSheet();
  @override
  State<_RecordSheet> createState() => _RecordSheetState();
}

class _RecordSheetState extends State<_RecordSheet> {
  final _rec = AudioRecorder();
  String? _error;
  bool _on = false;
  final _sw = Stopwatch();

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    if (!await _rec.hasPermission()) return setState(() => _error = 'Mic ki permission chahiye.');
    final dir = await getTemporaryDirectory();
    await _rec.start(RecordConfig(encoder: AudioEncoder.wav, sampleRate: 16000, numChannels: 1),
        path: '${dir.path}/munshi_${DateTime.now().millisecondsSinceEpoch}.wav');
    _sw.start();
    setState(() => _on = true);
    _tick();
  }

  void _tick() async {
    while (mounted && _on) {
      await Future.delayed(Duration(milliseconds: 200));
      if (mounted) setState(() {});
    }
  }

  Future<void> _stop() async {
    final path = await _rec.stop();
    _on = false;
    if (mounted) Navigator.pop(context, path);
  }

  @override
  void dispose() {
    _on = false;
    _rec.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(tr(_error ?? (_on ? 'Sun raha hoon… boliye' : 'Mic chalu ho raha hai…')), style: Theme.of(context).textTheme.titleMedium),
          SizedBox(height: 6),
          Text(tr('Jaise: “Sharma ji ko 20 kilo atta udhaar, 1150, kal tak”'), textAlign: TextAlign.center),
          SizedBox(height: 20),
          GestureDetector(
            onTap: _on ? _stop : null,
            child: CircleAvatar(radius: 44, backgroundColor: _on ? red : Colors.grey, child: Icon(Icons.stop_rounded, size: 44, color: Colors.white)),
          ),
          SizedBox(height: 10),
          Text(_on ? '${(_sw.elapsedMilliseconds / 1000).toStringAsFixed(1)} s · ${tr('bolne ke baad dabao')}' : ''),
          TextButton(onPressed: () { _rec.cancel(); Navigator.pop(context); }, child: Text(tr('Cancel'))),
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
  static final _fields = [('party', 'Naam'), ('amount', '₹'), ('item', 'Item'), ('qty', 'Qty'), ('unit', 'Unit'), ('due_date', 'Due')];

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
                    onPressed: () {
                      var n = 0;
                      for (var i = 0; i < widget.actions.length; i++) {
                        if (_keep[i] && store.apply(widget.actions[i], widget.source)) n++;
                      }
                      store.save();
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$n ${tr('entry save ho gayi ✓')}')));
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
      color: review ? Color(0xFFFFF3CD) : null,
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
                  keyboardType: f.$1 == 'amount' || f.$1 == 'qty' ? TextInputType.number : TextInputType.text,
                  decoration: InputDecoration(labelText: tr(f.$2)),
                  onChanged: (v) => a[f.$1] = (f.$1 == 'amount' || f.$1 == 'qty') ? numOf(v) : v,
                ),
              ),
          ]),
          if ('${a['note'] ?? ''}'.isNotEmpty) Padding(padding: EdgeInsets.only(top: 6), child: Text('${a['note']}', style: TextStyle(fontSize: 12))),
        ]),
      ),
    );
  }
}
