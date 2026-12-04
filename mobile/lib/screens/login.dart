import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../i18n.dart';
import '../main.dart';
import '../sync.dart';

export 'setup.dart';

/// WhatsApp OTP login (same flow as PrismGo): number -> 6-digit code on WhatsApp -> verify.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  String? _sentTo, _devCode, _error, _challenge;
  bool _busy = false;
  bool _agreed = false; // the person must tick consent before a code is sent (DPDP: no pre-ticked consent)

  Future<void> _send() async {
    final digits = _phone.text.replaceAll(RegExp(r'\D'), '');
    if (!_agreed) return setState(() => _error = tr('Aage badhne ke liye sehmati par tick karein.'));
    if (digits.length != 10) return setState(() => _error = '10 digit mobile number daaliye');
    setState(() { _busy = true; _error = null; });
    try {
      final r = await Api.requestOtp(digits);
      setState(() { _sentTo = r['phone']; _devCode = r['devCode']; _challenge = r['challenge']; _code.clear(); });
    } on ApiError catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    setState(() { _busy = true; _error = null; });
    try {
      final r = await Api.verifyOtp(_sentTo!, _code.text, _challenge);
      Api.token = r['token'];
      await store.setSession(r['token'], r['phone']);
      cloud.start();
    } on ApiError catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(String page) =>
      launchUrl(Uri.parse('https://munshi.blackprism.in/$page'), mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: brandDeep,
      body: SafeArea(
        child: ListView(padding: EdgeInsets.all(24), children: [
          SizedBox(height: 32),
          Icon(Icons.menu_book_rounded, size: 64, color: Colors.white),
          SizedBox(height: 12),
          Text(tr('Munshi'), textAlign: TextAlign.center, style: t.headlineMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
          Text(tr('Aapki awaaz, aapka hisaab'), textAlign: TextAlign.center, style: t.bodyLarge?.copyWith(color: Colors.white70)),
          SizedBox(height: 32),
          Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (_sentTo == null) ...[
                  Text(tr('Login karein'), style: t.titleLarge),
                  SizedBox(height: 16),
                  TextField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    maxLength: 10,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(prefixText: '+91 ', labelText: tr('Mobile number'),
                        helperText: tr('WhatsApp par 6 digit ka code aayega'), counterText: ''),
                    onSubmitted: (_) => _send(),
                  ),
                  SizedBox(height: 8),
                  CheckboxListTile(
                    value: _agreed,
                    onChanged: _busy ? null : (v) => setState(() => _agreed = v ?? false),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(tr('Main Terms aur Privacy policy se sehmat hoon. Meri awaaz, photo aur entries AI ko samajhne ke liye bheji jayengi, aur mera khata backup ke liye save hoga.'),
                        style: t.bodySmall),
                  ),
                  Wrap(spacing: 4, children: [
                    TextButton(onPressed: () => _open('terms.html'), child: Text('Terms')),
                    TextButton(onPressed: () => _open('privacy.html'), child: Text('Privacy policy')),
                  ]),
                  SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: _busy ? null : _send,
                    icon: Icon(Icons.chat),
                    label: Text(tr(_busy ? 'Bhej rahe hain…' : 'WhatsApp par code bhejo')),
                    style: FilledButton.styleFrom(backgroundColor: context.mc.wa, foregroundColor: Colors.black, padding: EdgeInsets.all(14)),
                  ),
                ] else ...[
                  Text(tr('Code daaliye'), style: t.titleLarge),
                  SizedBox(height: 4),
                  Text('$_sentTo ${tr('par WhatsApp se bheja gaya.')}', style: t.bodyMedium),
                  if (_devCode != null)
                    Container(
                      margin: EdgeInsets.only(top: 12),
                      padding: EdgeInsets.all(10),
                      decoration: BoxDecoration(color: context.mc.accentSoft, borderRadius: BorderRadius.circular(8)),
                      child: Text('${tr('Test code')}: $_devCode', style: t.bodyMedium),
                    ),
                  SizedBox(height: 16),
                  TextField(
                    controller: _code,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    textAlign: TextAlign.center,
                    style: t.headlineSmall?.copyWith(letterSpacing: 12),
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(counterText: '', hintText: tr('••••••')),
                    onChanged: (v) { setState(() {}); if (v.length == 6) _verify(); },
                  ),
                  SizedBox(height: 16),
                  FilledButton(
                    onPressed: _busy || _code.text.length != 6 ? null : _verify,
                    style: FilledButton.styleFrom(padding: EdgeInsets.all(14)),
                    child: Text(_busy ? 'Check ho raha hai…' : 'Login'),
                  ),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    TextButton(onPressed: _busy ? null : () => setState(() { _sentTo = null; _devCode = null; }), child: Text(tr('Number badlo'))),
                    TextButton(onPressed: _busy ? null : _send, child: Text(tr('Code dobara bhejo'))),
                  ]),
                ],
                if (_error != null) Padding(padding: EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: context.mc.recv))),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

