// App lock: a 4-digit PIN and, if the phone has one, the fingerprint. Covers the whole app when it opens and
// when it comes back after being away for a while. The PIN lives only on this phone, as a salted, stretched
// hash; it is never synced or sent anywhere.
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:local_auth_android/local_auth_android.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'i18n.dart';
import 'main.dart';
import 'sync.dart';

const pinLength = 4;

/// Salted, stretched hash of the PIN, so the stored value isn't the PIN itself. With only 10,000 possible PINs
/// the real protection is the growing wait after wrong tries; the rounds are kept low enough that checking
/// feels instant on an old phone (12,000 took about a second and swallowed digits typed straight after).
const pinRounds = 2000;
String hashPin(String pin, String salt, {int rounds = pinRounds}) {
  var h = sha256.convert(utf8.encode('$salt:$pin')).bytes;
  final s = utf8.encode(salt);
  for (var i = 0; i < rounds; i++) {
    h = sha256.convert([...h, ...s]).bytes;
  }
  return base64.encode(h);
}

/// PINs anyone would guess first.
bool weakPin(String p) => RegExp(r'^(\d)\1+$').hasMatch(p) || '0123456789'.contains(p) || '9876543210'.contains(p);

/// Wrong tries before a wait: 5 free, then 30 s, 1 min, 2 min … up to 15 min.
Duration lockoutFor(int fails) => fails < 5 ? Duration.zero : Duration(seconds: min(900, 30 * (1 << min(fails - 5, 5))));

class AppLock extends ChangeNotifier with WidgetsBindingObserver {
  SharedPreferences? _p;
  String _hash = '', _salt = '';
  int _rounds = pinRounds;
  bool biometric = false;
  int afterSeconds = 60; // lock again after this long in the background (0 = as soon as you leave)
  int _fails = 0, _until = 0;
  bool locked = false;
  DateTime? _leftAt;
  bool _busy = false; // the system fingerprint dialog briefly takes focus; don't treat that as leaving
  final _auth = LocalAuthentication();

  bool get enabled => _hash.isNotEmpty;
  int get waitSeconds => max(0, ((_until - DateTime.now().millisecondsSinceEpoch) / 1000).ceil());

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    _hash = _p!.getString('lock.hash') ?? '';
    _salt = _p!.getString('lock.salt') ?? '';
    _rounds = _p!.getInt('lock.rounds') ?? 12000; // PINs set before the rounds were stored used 12,000
    biometric = _p!.getBool('lock.bio') ?? false;
    afterSeconds = _p!.getInt('lock.after') ?? 60;
    _fails = _p!.getInt('lock.fails') ?? 0;
    _until = _p!.getInt('lock.until') ?? 0;
    locked = enabled; // every cold start opens locked
    WidgetsBinding.instance.addObserver(this);
  }

  Future<void> _save() async {
    final p = _p ??= await SharedPreferences.getInstance();
    await p.setString('lock.hash', _hash);
    await p.setString('lock.salt', _salt);
    await p.setInt('lock.rounds', _rounds);
    await p.setBool('lock.bio', biometric);
    await p.setInt('lock.after', afterSeconds);
    await p.setInt('lock.fails', _fails);
    await p.setInt('lock.until', _until);
    notifyListeners();
  }

  Future<void> setPin(String pin) async {
    final r = Random.secure();
    _salt = base64.encode(List.generate(16, (_) => r.nextInt(256)));
    _rounds = pinRounds;
    _hash = hashPin(pin, _salt);
    _fails = 0;
    _until = 0;
    await _save();
  }

  Future<void> disable() async {
    _hash = _salt = '';
    biometric = false;
    locked = false;
    _fails = _until = 0;
    await _save();
  }

  Future<void> setBiometric(bool on) async { biometric = on; await _save(); }
  Future<void> setAfter(int s) async { afterSeconds = s; await _save(); }

  /// Checks a PIN; counts wrong tries and enforces the wait. Returns an error to show, or null when right.
  Future<String?> check(String pin) async {
    if (waitSeconds > 0) return '${tr('Bahut galat koshish. Ruk kar dobara try karein:')} ${waitSeconds}s';
    if (hashPin(pin, _salt, rounds: _rounds) == _hash) {
      _fails = 0;
      _until = 0;
      locked = false;
      await _save();
      return null;
    }
    _fails++;
    final wait = lockoutFor(_fails);
    if (wait > Duration.zero) _until = DateTime.now().add(wait).millisecondsSinceEpoch;
    await _save();
    return wait > Duration.zero ? '${tr('Bahut galat koshish. Ruk kar dobara try karein:')} ${wait.inSeconds}s' : tr('Galat PIN');
  }

  /// Whether this phone has a fingerprint (or face) set up that apps can use.
  Future<bool> biometricReady() async {
    try {
      return await _auth.canCheckBiometrics && (await _auth.getAvailableBiometrics()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Shows the system fingerprint dialog. Returns true when the owner's finger matched.
  Future<bool> fingerprint({bool unlock = true}) async {
    if (_busy) return false;
    _busy = true;
    try {
      final ok = await _auth.authenticate(
        localizedReason: tr('Munshi kholne ke liye ungli lagaiye'),
        biometricOnly: true,
        authMessages: [AndroidAuthMessages(signInTitle: 'Munshi', cancelButton: tr('PIN se kholein'), signInHint: tr('Fingerprint sensor chhuiye'))],
      );
      if (ok && unlock) {
        locked = false;
        _fails = 0;
        _until = 0;
        await _save();
      }
      return ok;
    } catch (_) {
      return false; // too many tries, no sensor, cancelled: the PIN still works
    } finally {
      _busy = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final s = state;
    if (!enabled || _busy) return;
    if (s == AppLifecycleState.paused || s == AppLifecycleState.hidden) {
      _leftAt ??= DateTime.now();
    } else if (s == AppLifecycleState.resumed) {
      final left = _leftAt;
      _leftAt = null;
      if (left != null && !locked && DateTime.now().difference(left).inSeconds >= afterSeconds) {
        locked = true;
        FocusManager.instance.primaryFocus?.unfocus();
        notifyListeners();
      }
    }
  }
}

final appLock = AppLock();

/// Put above every screen (MaterialApp.builder): when locked, the app stays alive underneath but hidden.
class LockGate extends StatelessWidget {
  const LockGate({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: appLock,
        builder: (context, _) => Stack(children: [
          Offstage(offstage: appLock.locked, child: ExcludeSemantics(excluding: appLock.locked, child: child)),
          // Its own navigator, so "forgot PIN" dialogs open above the lock, not behind it.
          if (appLock.locked)
            HeroControllerScope.none(child: Navigator(onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => const LockScreen()))),
        ]),
      );
}

class LockScreen extends StatefulWidget {
  const LockScreen({super.key});
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  bool _bio = false;

  @override
  void initState() {
    super.initState();
    if (appLock.biometric) {
      appLock.biometricReady().then((ok) {
        if (!mounted || !ok) return;
        setState(() => _bio = true);
        appLock.fingerprint(); // ask straight away; cancel falls back to the PIN pad
      });
    }
  }

  Future<void> _forgot() async {
    final synced = cloud.active;
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
      title: Text(tr('PIN bhool gaye?')),
      content: Text(tr(synced
          ? 'WhatsApp se dobara login karna hoga. Aapka khata cloud par safe hai, login ke baad wapas aa jayega.'
          : 'Is phone ka khata cloud par nahi hai. PIN hatane ke liye is phone ka khata mitana padega. Yeh wapas nahi aayega.')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Nahi'))),
        FilledButton(style: synced ? null : FilledButton.styleFrom(backgroundColor: context.mc.gaveBtn, foregroundColor: Colors.white), onPressed: () => Navigator.pop(c, true),
            child: Text(tr(synced ? 'Dobara login karein' : 'Khata mitakar kholo'))),
      ],
    ));
    if (ok != true || !mounted) return;
    if (!synced) {
      final sure = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
        title: Text(tr('Pakka? Saara khata mit jayega.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Nahi'))),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: context.mc.gaveBtn, foregroundColor: Colors.white), onPressed: () => Navigator.pop(c, true), child: Text(tr('Haan, mitao'))),
        ],
      ));
      if (sure != true) return;
    }
    // Someone else could log in with their own number, so the khata never stays on the phone unlocked.
    try {
      if (synced) await cloud.push();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Internet chahiye. Dobara try karein.'))));
      return;
    }
    await store.fromWire({});
    await cloud.forget();
    Api.token = null;
    await store.setSession(null, null);
    await appLock.disable();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: brandDeep,
        body: SafeArea(
          child: PinPad(
            dark: true,
            title: tr('Munshi band hai'),
            subtitle: tr('PIN daaliye'),
            onPin: appLock.check,
            onFingerprint: _bio ? () => appLock.fingerprint() : null,
            footer: TextButton(onPressed: _forgot, child: Text(tr('PIN bhool gaye?'), style: const TextStyle(color: Colors.white70))),
          ),
        ),
      );
}

/// Four dots and a number pad. [onPin] returns an error to show, or null to accept.
class PinPad extends StatefulWidget {
  const PinPad({super.key, required this.title, this.subtitle = '', required this.onPin, this.onFingerprint, this.footer, this.dark = false});
  final String title, subtitle;
  final Future<String?> Function(String pin) onPin;
  final VoidCallback? onFingerprint;
  final Widget? footer;
  final bool dark;
  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> {
  String _pin = '';
  String? _error;
  bool _checking = false;

  Future<void> _key(String k) async {
    if (_checking) return;
    HapticFeedback.selectionClick();
    setState(() {
      _error = null;
      if (k == '<') {
        if (_pin.isNotEmpty) _pin = _pin.substring(0, _pin.length - 1);
      } else if (_pin.length < pinLength) {
        _pin += k;
      }
    });
    if (_pin.length < pinLength) return;
    setState(() => _checking = true);
    final err = await widget.onPin(_pin);
    if (!mounted) return;
    if (err != null) HapticFeedback.heavyImpact();
    setState(() { _checking = false; _pin = ''; _error = err; });
  }

  @override
  Widget build(BuildContext context) {
    final fg = widget.dark ? Colors.white : context.mc.ink;
    final sub = widget.dark ? Colors.white70 : context.mc.muted;
    Widget key(String k, {Widget? child, VoidCallback? onTap, String? label}) => Semantics(
          button: true,
          label: label ?? k,
          child: InkResponse(
            onTap: onTap ?? () => _key(k),
            radius: 40,
            child: SizedBox(
              width: 78, height: 64,
              child: Center(child: child ?? Text(k, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w500, color: fg))),
            ),
          ),
        );
    return LayoutBuilder(
      builder: (context, c) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: c.maxHeight),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            const SizedBox(height: 24),
            Icon(Icons.lock_outline, size: 40, color: fg),
            const SizedBox(height: 12),
            Text(widget.title, textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: fg)),
            if (widget.subtitle.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(widget.subtitle, textAlign: TextAlign.center, style: TextStyle(color: sub))),
            const SizedBox(height: 22),
            Semantics(
              label: '${_pin.length} / $pinLength',
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                for (var i = 0; i < pinLength; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    margin: const EdgeInsets.symmetric(horizontal: 9),
                    width: 16, height: 16,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: i < _pin.length ? fg : Colors.transparent, border: Border.all(color: fg, width: 2)),
                  ),
              ]),
            ),
            SizedBox(
              height: 44,
              child: Center(child: Text(_error ?? '', textAlign: TextAlign.center,
                  style: TextStyle(color: widget.dark ? Color(0xFFFFD6D1) : context.mc.recv, fontWeight: FontWeight.w600))),
            ),
            for (final row in const [['1', '2', '3'], ['4', '5', '6'], ['7', '8', '9']])
              Row(mainAxisSize: MainAxisSize.min, children: [for (final k in row) key(k)]),
            Row(mainAxisSize: MainAxisSize.min, children: [
              widget.onFingerprint != null
                  ? key('fp', label: tr('Fingerprint se kholein'), onTap: widget.onFingerprint, child: Icon(Icons.fingerprint, size: 34, color: fg))
                  : const SizedBox(width: 78, height: 64),
              key('0'),
              key('<', label: tr('Mitao'), child: Icon(Icons.backspace_outlined, color: fg)),
            ]),
            if (widget.footer != null) Padding(padding: const EdgeInsets.only(top: 8), child: widget.footer),
            const SizedBox(height: 16),
          ]),
        ),
      ),
    );
  }
}

/// Asks for a new PIN twice. Pops with the PIN, or null if backed out.
class NewPinScreen extends StatefulWidget {
  const NewPinScreen({super.key});
  @override
  State<NewPinScreen> createState() => _NewPinScreenState();
}

class _NewPinScreenState extends State<NewPinScreen> {
  String? _first;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('App lock'))),
        body: PinPad(
          key: ValueKey(_first == null),
          title: tr(_first == null ? 'Naya PIN banaiye' : 'Wahi PIN dobara daaliye'),
          subtitle: tr(_first == null ? '4 ank, jo sirf aapko pata ho' : 'Pakka karne ke liye'),
          onPin: (p) async {
            if (_first == null) {
              if (weakPin(p)) return tr('Yeh PIN aasaani se andaaza lag jata hai. Doosra chuniye.');
              setState(() => _first = p);
              return null;
            }
            if (p != _first) {
              setState(() => _first = null);
              return tr('PIN mel nahi khaya. Phir se banaiye.');
            }
            Navigator.pop(context, p);
            return null;
          },
        ),
      );
}

/// Asks for the current PIN before changing or switching off the lock. Pops true when right.
class CheckPinScreen extends StatelessWidget {
  const CheckPinScreen({super.key, required this.title});
  final String title;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('App lock'))),
        body: PinPad(
          title: title,
          subtitle: tr('Abhi ka PIN daaliye'),
          onPin: (p) async {
            final err = await appLock.check(p);
            if (err == null && context.mounted) Navigator.pop(context, true);
            return err;
          },
        ),
      );
}

/// More → App lock.
class AppLockSettings extends StatefulWidget {
  const AppLockSettings({super.key});
  @override
  State<AppLockSettings> createState() => _AppLockSettingsState();
}

class _AppLockSettingsState extends State<AppLockSettings> {
  bool _bioReady = false;

  @override
  void initState() {
    super.initState();
    appLock.biometricReady().then((ok) { if (mounted) setState(() => _bioReady = ok); });
  }

  Future<bool> _confirm(String title) async =>
      await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => CheckPinScreen(title: title))) == true;

  Future<void> _turnOn() async {
    final pin = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const NewPinScreen()));
    if (pin == null) return;
    await appLock.setPin(pin);
    if (_bioReady && mounted) {
      final use = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
        icon: Icon(Icons.fingerprint, size: 40, color: brandDeep),
        title: Text(tr('Fingerprint se bhi kholein?')),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Nahi'))), FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Haan')))],
      ));
      if (use == true && await appLock.fingerprint(unlock: false)) await appLock.setBiometric(true);
    }
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('App lock chalu ho gaya'))));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('App lock'))),
        body: ListenableBuilder(
          listenable: appLock,
          builder: (context, _) => ListView(children: [
            SwitchListTile(
              secondary: const Icon(Icons.lock_outline),
              title: Text(tr('App lock')),
              subtitle: Text(tr('Munshi kholne par PIN ya fingerprint maange')),
              value: appLock.enabled,
              onChanged: (on) async {
                if (on) return _turnOn();
                if (await _confirm(tr('App lock band karein'))) await appLock.disable();
              },
            ),
            if (appLock.enabled) ...[
              ListTile(
                leading: const Icon(Icons.pin_outlined),
                title: Text(tr('PIN badlein')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  if (!await _confirm(tr('PIN badlein')) || !context.mounted) return;
                  final pin = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const NewPinScreen()));
                  if (pin != null) await appLock.setPin(pin);
                },
              ),
              SwitchListTile(
                secondary: const Icon(Icons.fingerprint),
                title: Text(tr('Fingerprint se kholein')),
                subtitle: _bioReady ? null : Text(tr('Is phone par fingerprint set nahi hai (phone Settings → Security)')),
                value: appLock.biometric && _bioReady,
                onChanged: !_bioReady ? null : (on) async {
                  if (!on) return appLock.setBiometric(false);
                  if (await appLock.fingerprint(unlock: false)) await appLock.setBiometric(true);
                },
              ),
              Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 4), child: Text(tr('Lock kab lage'), style: const TextStyle(fontWeight: FontWeight.w700))),
              RadioGroup<int>(
                groupValue: appLock.afterSeconds,
                onChanged: (v) { if (v != null) appLock.setAfter(v); },
                child: Column(children: [
                  for (final (s, label) in const [(0, 'App se bahar jaate hi'), (60, '1 minute baad'), (300, '5 minute baad')])
                    RadioListTile<int>(value: s, title: Text(tr(label))),
                ]),
              ),
            ],
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(tr('PIN sirf is phone par rehta hai, kahin bheja nahi jata. Bhool gaye to WhatsApp se dobara login karna hoga: cloud backup ho to khata wapas aa jayega, warna is phone ka khata mitana padega.'),
                  style: TextStyle(color: context.mc.muted, fontSize: 13)),
            ),
          ]),
        ),
      );
}
