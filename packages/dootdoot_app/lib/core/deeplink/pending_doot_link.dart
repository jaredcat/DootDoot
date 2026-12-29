import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../providers.dart';
import 'doot_link.dart';

const kPendingDootLinkPrefsKey = 'dootdoot.pendingLink';

/// Last inbound deep link waiting for sign-in or account switch.
final pendingDootLinkProvider =
    NotifierProvider<PendingDootLinkNotifier, DootLink?>(
      PendingDootLinkNotifier.new,
    );

class PendingDootLinkNotifier extends Notifier<DootLink?> {
  @override
  DootLink? build() {
    return readPendingDootLink(ref.watch(sharedPreferencesProvider));
  }

  Future<void> save(DootLink link) async {
    state = link;
    await writePendingDootLink(ref.read(sharedPreferencesProvider), link);
  }

  Future<void> clear() async {
    state = null;
    await clearPendingDootLink(ref.read(sharedPreferencesProvider));
  }
}

DootLink? readPendingDootLink(SharedPreferences prefs) {
  final raw = prefs.getString(kPendingDootLinkPrefsKey);
  if (raw == null || raw.isEmpty) return null;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return null;
    return DootLink.fromJson(Map<String, dynamic>.from(decoded));
  } catch (_) {
    return null;
  }
}

Future<void> writePendingDootLink(SharedPreferences prefs, DootLink link) {
  return prefs.setString(kPendingDootLinkPrefsKey, jsonEncode(link.toJson()));
}

Future<void> clearPendingDootLink(SharedPreferences prefs) {
  return prefs.remove(kPendingDootLinkPrefsKey);
}
