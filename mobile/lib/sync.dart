// Cloud backup shared with the web dashboard: the khata is pushed to /api/sync (same shape as the web's db)
// a few seconds after each change, and pulled + merged when the app opens. Works offline; syncs when it can.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'main.dart';

enum SyncState { off, idle, syncing, done, offline, error }

class CloudSync {
  final state = ValueNotifier<SyncState>(SyncState.off);
  bool enabled = false; // server has a database configured
  bool reminders = false; // server can send payment reminders from Munshi's WhatsApp number
  int lastOk = 0;
  int _rev = 0;
  Timer? _timer;
  bool _busy = false, _dirty = false;
  SharedPreferences? _prefs;

  bool get active => enabled && store.token != null;

  /// Call once after store.load().
  Future<void> start() async {
    _prefs ??= await SharedPreferences.getInstance();
    _rev = _prefs!.getInt('sync.rev') ?? 0;
    lastOk = _prefs!.getInt('sync.at') ?? 0;
    store.onChanged = schedule;
    try {
      final c = await Api.config();
      enabled = c['sync'] == true;
      reminders = c['reminders'] == true;
    } catch (_) {
      state.value = SyncState.offline;
      return;
    }
    if (!active) {
      state.value = SyncState.off;
      return;
    }
    await pull();
  }

  void schedule() {
    if (!active) return;
    _dirty = true;
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 3), push);
  }

  Future<void> _ok(int rev) async {
    _rev = rev;
    lastOk = DateTime.now().millisecondsSinceEpoch;
    await _prefs?.setInt('sync.rev', rev);
    await _prefs?.setInt('sync.at', lastOk);
    state.value = SyncState.done;
  }

  /// Fetch the cloud copy, merge it with this phone's khata, and push the result back.
  Future<void> pull() async {
    if (!active || _busy) return;
    _busy = true;
    state.value = SyncState.syncing;
    try {
      final r = await Api.send('GET', '/api/sync');
      final remote = r['data'] is Map ? Map<String, dynamic>.from(r['data']) : null;
      final rev = (r['rev'] as num?)?.toInt() ?? 0;
      if (remote != null) {
        await store.fromWire(mergeWire(store.toWire(), remote));
      }
      _rev = rev;
      _dirty = true;
      _busy = false;
      await push();
    } on ApiAuth {
      _busy = false;
      state.value = SyncState.error;
    } on ApiError {
      _busy = false;
      state.value = SyncState.offline;
    }
  }

  Future<void> push() async {
    if (!active || _busy || !_dirty) return;
    _busy = true;
    _dirty = false;
    state.value = SyncState.syncing;
    try {
      for (var attempt = 0; attempt < 3; attempt++) {
        try {
          final r = await Api.send('PUT', '/api/sync', body: {'data': store.toWire(), 'rev': _rev});
          await _ok((r['rev'] as num).toInt());
          return;
        } on ApiConflict catch (c) {
          // Another device (or the web) saved first: merge its copy in and try again.
          final remote = c.body['data'] is Map ? Map<String, dynamic>.from(c.body['data']) : null;
          if (remote != null) await store.fromWire(mergeWire(store.toWire(), remote));
          _rev = (c.body['rev'] as num?)?.toInt() ?? _rev;
        }
      }
      state.value = SyncState.error;
    } on ApiAuth {
      state.value = SyncState.error;
    } on ApiError {
      _dirty = true; // try again on the next change or app open
      state.value = SyncState.offline;
    } finally {
      _busy = false;
    }
  }

  /// Play Store requirement: delete the account and its cloud copy, then this phone's data.
  Future<void> deleteAccount() async {
    await Api.send('DELETE', '/api/account');
    await _prefs?.remove('sync.rev');
    await _prefs?.remove('sync.at');
    _rev = 0;
    await store.fromWire({}); // clears the khata and the profile without pushing anything
  }

  Future<void> forget() async {
    _timer?.cancel();
    _rev = 0;
    await _prefs?.remove('sync.rev');
    await _prefs?.remove('sync.at');
    state.value = SyncState.off;
  }
}

final cloud = CloudSync();

/// Same rules as the web (cloud.js merge): entries are unioned by id minus deletions; the newer copy wins the rest.
Map<String, dynamic> mergeWire(Map<String, dynamic> local, Map<String, dynamic> remote) {
  final deleted = <String>{...((remote['deleted'] ?? []) as List).map((e) => '$e'), ...((local['deleted'] ?? []) as List).map((e) => '$e')};
  final localNewer = ((local['updatedAt'] as num?) ?? 0) >= ((remote['updatedAt'] as num?) ?? 0);
  final out = <String, dynamic>{...remote, ...local};
  out['deleted'] = deleted.toList().length > 5000 ? deleted.toList().sublist(deleted.length - 5000) : deleted.toList();
  final ls = Map<String, dynamic>.from(local['shop'] ?? {}), rs = Map<String, dynamic>.from(remote['shop'] ?? {});
  final shop = '${ls['name'] ?? ''}'.isNotEmpty && (localNewer || '${rs['name'] ?? ''}'.isEmpty) ? {...rs, ...ls} : {...ls, ...rs};
  // Invoice numbers must never repeat: keep the highest counter from either side.
  final seq = <String, dynamic>{...Map<String, dynamic>.from(rs['seq'] ?? {})};
  Map<String, dynamic>.from(ls['seq'] ?? {}).forEach((k, v) => seq[k] = ((seq[k] as num?) ?? 0) > (v as num) ? seq[k] : v);
  shop['seq'] = seq;
  out['shop'] = shop;

  final parties = <String, Map<String, dynamic>>{};
  for (final src in [remote['parties'] ?? {}, local['parties'] ?? {}]) {
    (src as Map).forEach((k, v) {
      final p = Map<String, dynamic>.from(v as Map);
      final into = parties.putIfAbsent('$k', () => {...p, 'entries': <Map<String, dynamic>>[]});
      for (final f in ['phone', 'gstin', 'address', 'kind']) {
        if ('${p[f] ?? ''}'.isNotEmpty) into[f] = p[f];
      }
      final list = into['entries'] as List<Map<String, dynamic>>;
      final ids = list.map((e) => '${e['id']}').toSet();
      for (final e in (p['entries'] ?? []) as List) {
        final m = Map<String, dynamic>.from(e as Map);
        if (!ids.contains('${m['id']}') && !deleted.contains('${m['id']}')) list.add(m);
      }
    });
  }
  for (final p in parties.values) {
    final list = (p['entries'] as List<Map<String, dynamic>>)..sort((a, b) => ((a['t'] as num?) ?? 0).compareTo((b['t'] as num?) ?? 0));
    p['balance'] = (list.fold<double>(0, (s, e) => s + ((e['delta'] as num?) ?? 0).toDouble()) * 100).round() / 100;
  }
  out['parties'] = parties;

  List<Map<String, dynamic>> union(String key, {bool Function(Map<String, dynamic>)? keep}) {
    final seen = <String>{}, res = <Map<String, dynamic>>[];
    // The newer copy first, so its version of a changed record (e.g. a cancelled bill) wins.
    for (final src in localNewer ? [local[key], remote[key]] : [remote[key], local[key]]) {
      for (final x in (src ?? []) as List) {
        final m = Map<String, dynamic>.from(x as Map);
        final id = '${m['id'] ?? m['no'] ?? m['at']}';
        if (seen.add(id) && !deleted.contains(id) && (keep == null || keep(m))) res.add(m);
      }
    }
    return res;
  }

  out['bills'] = union('bills')..sort((a, b) => ((b['t'] as num?) ?? 0).compareTo((a['t'] as num?) ?? 0));
  out['cash'] = union('cash')..sort((a, b) => ((b['t'] as num?) ?? 0).compareTo((a['t'] as num?) ?? 0));
  out['bin'] = union('bin').take(200).toList();
  // Stock totals are not mergeable entry by entry; the more recently changed copy wins.
  out['items'] = localNewer ? (local['items'] ?? {}) : (remote['items'] ?? {});
  out['updatedAt'] = [((local['updatedAt'] as num?) ?? 0), ((remote['updatedAt'] as num?) ?? 0)].reduce((a, b) => a > b ? a : b);
  return out;
}
