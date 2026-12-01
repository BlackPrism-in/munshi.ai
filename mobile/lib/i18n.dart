// Shared translations: assets/i18n.json is the same file the web app serves (public/i18n.json).
// Keys are the original Hinglish strings; a missing translation falls back to the key.
import 'dart:convert';

import 'package:flutter/services.dart';

Map<String, dynamic> _strings = {};
Map<String, String> langNames = {'en': 'English', 'hi': 'हिन्दी', 'bn': 'বাংলা', 'ne': 'नेपाली', 'mr': 'मराठी'};
Map<String, String> ttsCodes = {'en': 'en-IN', 'hi': 'hi-IN', 'bn': 'bn-IN', 'ne': 'ne-NP', 'mr': 'mr-IN'};
String lang = 'hi';

/// Words that answer the setup questions by voice (see setup_voice.dart); shared with the web app.
Map<String, dynamic> voiceWords = {};

Future<void> loadI18n() async {
  final j = jsonDecode(await rootBundle.loadString('assets/i18n.json')) as Map<String, dynamic>;
  _strings = Map<String, dynamic>.from(j['strings']);
  langNames = Map<String, String>.from(j['langs']);
  ttsCodes = Map<String, String>.from(j['tts']);
  voiceWords = Map<String, dynamic>.from(j['voice'] ?? {});
}

/// [l] = another language than the app's, e.g. a customer's own language for their reminder.
String tr(String key, [String? l]) {
  final m = _strings[key];
  if (m is Map) {
    final v = m[(l == null || l.isEmpty) ? lang : l];
    if (v is String && v.isNotEmpty) return v;
  }
  return key;
}
