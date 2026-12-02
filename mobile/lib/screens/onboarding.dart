import 'package:concentric_transition/concentric_transition.dart';
import 'package:flutter/material.dart';

import '../i18n.dart';
import '../main.dart';

/// First run: language, then three short slides with a concentric-circle transition.
/// After login, SetupScreen asks a few questions to set the business up.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const _cream = Color(0xFFFFF8E7), _teal = Color(0xFF0E4D5C), _mint = Color(0xFFE3F4EA);
  // Dark and light pages alternate: the round button takes the NEXT page's colour (the last one wraps to the
  // first), so this keeps every button visible against its page.
  static final _pages = [
    (brandDeep, Icons.translate_rounded, '', ''), // language
    (_cream, Icons.mic_rounded, 'ob1_title', 'ob1_text'),
    (_teal, Icons.receipt_long_rounded, 'ob2_title', 'ob2_text'),
    (_mint, Icons.chat_rounded, 'ob3_title', 'ob3_text'),
  ];
  int _page = 0;
  Color get _nextBg => _pages[(_page + 1) % _pages.length].$1;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store, // language change re-translates the slides
      builder: (context, _) => Scaffold(
        body: Stack(children: [
          ConcentricPageView(
            colors: [for (final p in _pages) p.$1],
            itemCount: _pages.length,
            radius: 34,
            duration: const Duration(milliseconds: 900),
            onFinish: store.setOnboarded,
            onChange: (i) => setState(() => _page = i),
            nextButtonBuilder: (context) => Padding(
              padding: const EdgeInsets.only(left: 3),
              child: Semantics(
                label: tr(_page == _pages.length - 1 ? 'Shuru karein' : 'Aage'),
                child: Icon(Icons.arrow_forward_ios_rounded, size: 28, color: _fg(_nextBg)),
              ),
            ),
            itemBuilder: (i) => i == 0 ? _language(context) : _slide(context, i),
          ),
          Positioned(
            top: MediaQuery.of(context).padding.top + 4,
            right: 8,
            child: TextButton(onPressed: store.setOnboarded,
                child: Text(tr('Skip'), style: TextStyle(color: _fg(_pages[_page].$1).withValues(alpha: .85), fontWeight: FontWeight.w600))),
          ),
        ]),
      ),
    );
  }

  Color _fg(Color bg) => bg.computeLuminance() > .5 ? brandDeep : Colors.white;

  Widget _language(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 40, 24, 150),
        child: Column(children: [
          const Icon(Icons.storefront_rounded, size: 52, color: Colors.white),
          const SizedBox(height: 8),
          Text('Munshi', style: t.headlineMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
          Text(tr('Aapki awaaz, aapka hisaab'), style: t.titleSmall?.copyWith(color: Colors.white70)),
          const SizedBox(height: 22),
          Text(tr('Apni bhasha chuniye'), style: t.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          Expanded(
            child: ListView(children: [
              for (final e in langNames.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Material(
                    color: e.key == lang ? Colors.white : Colors.white.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(14),
                    child: ListTile(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      onTap: () => store.setLang(e.key),
                      title: Text(e.value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: e.key == lang ? brandDeep : Colors.white)),
                      trailing: e.key == lang ? Icon(Icons.check_circle, color: brandDeep) : null,
                    ),
                  ),
                ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _slide(BuildContext context, int i) {
    final p = _pages[i], fg = _fg(p.$1), t = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 40, 32, 170),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(
            padding: const EdgeInsets.all(30),
            decoration: BoxDecoration(shape: BoxShape.circle, color: fg.withValues(alpha: .12)),
            child: Icon(p.$2, size: 72, color: fg),
          ),
          const SizedBox(height: 32),
          Text(tr(p.$3), textAlign: TextAlign.center, style: t.headlineSmall?.copyWith(color: fg, fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          Text(tr(p.$4), textAlign: TextAlign.center, style: t.titleMedium?.copyWith(color: fg.withValues(alpha: .8), height: 1.4)),
        ]),
      ),
    );
  }
}

/// Language picker used from Settings.
Future<void> pickLanguage(BuildContext context) async {
  final picked = await showDialog<String>(
    context: context,
    builder: (c) => SimpleDialog(
      title: Text(tr('Bhasha')),
      children: [
        for (final e in langNames.entries)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, e.key),
            child: Row(children: [
              Expanded(child: Text(e.value, style: const TextStyle(fontSize: 18))),
              if (e.key == lang) Icon(Icons.check, color: brandDeep),
            ]),
          ),
      ],
    ),
  );
  if (picked != null) store.setLang(picked);
}
