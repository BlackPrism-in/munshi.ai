import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../i18n.dart';
import '../main.dart';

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

  Future<void> _send() async {
    final digits = _phone.text.replaceAll(RegExp(r'\D'), '');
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
    } on ApiError catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: brand,
      body: SafeArea(
        child: ListView(padding: EdgeInsets.all(24), children: [
          SizedBox(height: 32),
          Icon(Icons.menu_book_rounded, size: 64, color: Colors.white),
          SizedBox(height: 12),
          Text(tr('Munshi'), textAlign: TextAlign.center, style: t.headlineMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
          Text(tr('Bolo ya photo lo — khata ho gaya'), textAlign: TextAlign.center, style: t.bodyLarge?.copyWith(color: Colors.white70)),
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
                  SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _busy ? null : _send,
                    icon: Icon(Icons.chat),
                    label: Text(_busy ? 'Bhej rahe hain…' : 'WhatsApp par code bhejo'),
                    style: FilledButton.styleFrom(backgroundColor: Color(0xFF25D366), foregroundColor: Colors.black, padding: EdgeInsets.all(14)),
                  ),
                ] else ...[
                  Text(tr('Code daaliye'), style: t.titleLarge),
                  SizedBox(height: 4),
                  Text('$_sentTo ${tr('par WhatsApp se bheja gaya.')}', style: t.bodyMedium),
                  if (_devCode != null)
                    Container(
                      margin: EdgeInsets.only(top: 12),
                      padding: EdgeInsets.all(10),
                      decoration: BoxDecoration(color: Color(0xFFFFF3CD), borderRadius: BorderRadius.circular(8)),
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
                if (_error != null) Padding(padding: EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: red))),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Onboarding after first login: business name (Khatabook asks the same).
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});
  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _name = TextEditingController();
  final _owner = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('Apni dukaan jodiye'))),
      body: ListView(padding: EdgeInsets.all(20), children: [
        Text(tr('Yeh naam WhatsApp reminder aur statement mein jayega.')),
        SizedBox(height: 16),
        TextField(controller: _name, decoration: InputDecoration(labelText: tr('Dukaan ka naam'), hintText: tr('Sharma Kirana Store'))),
        SizedBox(height: 12),
        TextField(controller: _owner, decoration: InputDecoration(labelText: tr('Maalik ka naam'))),
        SizedBox(height: 20),
        FilledButton(
          onPressed: () {
            if (_name.text.trim().isEmpty) return;
            store.setShop(_name.text.trim(), _owner.text.trim(), store.phone ?? '');
          },
          style: FilledButton.styleFrom(padding: EdgeInsets.all(14)),
          child: Text(tr('Shuru karein')),
        ),
        TextButton(onPressed: store.loadSample, child: Text(tr('Demo dukaan dekho (sample data)'))),
      ]),
    );
  }
}
