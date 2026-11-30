import 'package:flutter/material.dart';

import '../i18n.dart';
import '../main.dart';

/// First run: choose language, then three intro slides (Khatabook does language first too).
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pc = PageController();
  int _page = 0;

  static final _slides = [
    (Icons.mic_rounded, 'ob1_title', 'ob1_text'),
    (Icons.receipt_long_rounded, 'ob2_title', 'ob2_text'),
    (Icons.chat_rounded, 'ob3_title', 'ob3_text'),
  ];

  void _next() {
    if (_page < _slides.length) {
      _pc.nextPage(duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
    } else {
      store.setOnboarded();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: brand,
      body: SafeArea(
        child: Column(children: [
          Align(
            alignment: Alignment.topRight,
            child: _page == 0 ? const SizedBox(height: 48) : TextButton(onPressed: store.setOnboarded, child: Text(tr('Skip'), style: const TextStyle(color: Colors.white70))),
          ),
          Expanded(
            child: PageView(
              controller: _pc,
              onPageChanged: (i) => setState(() => _page = i),
              children: [
                // Language
                ListView(padding: const EdgeInsets.all(24), children: [
                  const Icon(Icons.translate_rounded, size: 56, color: Colors.white),
                  const SizedBox(height: 12),
                  Text(tr('Apni bhasha chuniye'), textAlign: TextAlign.center, style: t.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 20),
                  for (final e in langNames.entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Material(
                        color: e.key == lang ? Colors.white : Colors.white.withValues(alpha: .12),
                        borderRadius: BorderRadius.circular(14),
                        child: ListTile(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          onTap: () => store.setLang(e.key),
                          title: Text(e.value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: e.key == lang ? brand : Colors.white)),
                          trailing: e.key == lang ? const Icon(Icons.check_circle, color: brand) : null,
                        ),
                      ),
                    ),
                ]),
                for (final s in _slides)
                  Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      CircleAvatar(radius: 64, backgroundColor: Colors.white, child: Icon(s.$1, size: 64, color: brand)),
                      const SizedBox(height: 32),
                      Text(tr(s.$2), textAlign: TextAlign.center, style: t.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 14),
                      Text(tr(s.$3), textAlign: TextAlign.center, style: t.titleMedium?.copyWith(color: Colors.white70, height: 1.4)),
                    ]),
                  ),
              ],
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i <= _slides.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.all(4),
                width: i == _page ? 22 : 8,
                height: 8,
                decoration: BoxDecoration(color: i == _page ? Colors.white : Colors.white38, borderRadius: BorderRadius.circular(8)),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.all(20),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: brand, padding: const EdgeInsets.all(16)),
                onPressed: _next,
                child: Text(_page < _slides.length ? tr('Aage') : tr('Shuru karein'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ),
          ),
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
              if (e.key == lang) const Icon(Icons.check, color: brand),
            ]),
          ),
      ],
    ),
  );
  if (picked != null) store.setLang(picked);
}
