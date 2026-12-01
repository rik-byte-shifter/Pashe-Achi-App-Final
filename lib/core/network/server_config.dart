import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../logger.dart';

/// Resolves which Pashe Achi backend to talk to at runtime.
///
/// Order: `--dart-define=API_BASE_URL` → same origin (web build served by the
/// backend) → last working server → public discovery topic published by
/// `backend/scripts/start_demo.ps1` → local dev servers.
class ServerConfig {
  ServerConfig._();

  static const String _definedBase = String.fromEnvironment('API_BASE_URL');
  static const String _definedWs = String.fromEnvironment('WS_BASE_URL');
  static const String discoveryTopic = String.fromEnvironment(
    'SERVER_DISCOVERY_TOPIC',
    defaultValue: 'pashe-achi-rik2204051-server',
  );
  static const String _prefsKey = 'api_base_url_v2';
  static const String apiPrefix = '/api/v1';

  static String _apiBase = _definedBase.isNotEmpty ? _normalize(_definedBase) : 'http://127.0.0.1:8080$apiPrefix';
  static bool _reachable = false;
  static final ValueNotifier<String> current = ValueNotifier<String>(_apiBase);
  static final List<void Function(String apiBase)> _listeners = [];

  static String get apiBase => _apiBase;
  static bool get lastCheckReachable => _reachable;

  /// Server root without the `/api/v1` suffix.
  static String get root => _apiBase.endsWith(apiPrefix)
      ? _apiBase.substring(0, _apiBase.length - apiPrefix.length)
      : _apiBase;

  static String get wsBase {
    if (_definedWs.isNotEmpty) return _definedWs;
    final uri = Uri.parse(root);
    final scheme = uri.scheme == 'https' ? 'wss' : 'ws';
    return uri.replace(scheme: scheme, path: '${uri.path}/ws').toString();
  }

  static void addListener(void Function(String apiBase) listener) => _listeners.add(listener);

  static String _normalize(String raw) {
    var value = raw.trim();
    if (value.isEmpty) return value;
    if (!value.startsWith('http://') && !value.startsWith('https://')) {
      value = 'https://$value';
    }
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    if (!value.endsWith(apiPrefix)) value = '$value$apiPrefix';
    return value;
  }

  static void _apply(String apiBase) {
    _apiBase = apiBase;
    current.value = apiBase;
    for (final listener in _listeners) {
      listener(apiBase);
    }
  }

  static Future<bool> ping(String apiBase, {Duration timeout = const Duration(seconds: 4)}) async {
    final base = _normalize(apiBase);
    final rootUrl = base.substring(0, base.length - apiPrefix.length);
    try {
      final res = await http.get(Uri.parse('$rootUrl/health')).timeout(timeout);
      if (res.statusCode != 200) return false;
      final body = jsonDecode(res.body);
      return body is Map && body['status'] == 'ok';
    } catch (_) {
      return false;
    }
  }

  /// Latest server URL announced on the free ntfy.sh topic (no account needed).
  static Future<String?> discover() async {
    try {
      final res = await http
          .get(Uri.parse('https://ntfy.sh/$discoveryTopic/json?poll=1&since=12h'))
          .timeout(const Duration(seconds: 5));
      if (res.statusCode != 200) return null;
      String? latest;
      for (final line in const LineSplitter().convert(res.body)) {
        if (line.trim().isEmpty) continue;
        final msg = jsonDecode(line);
        if (msg is Map && msg['event'] == 'message') {
          final text = msg['message']?.toString().trim() ?? '';
          if (text.startsWith('http')) latest = text;
        }
      }
      return latest;
    } catch (error) {
      appLog('Server discovery failed: $error');
      return null;
    }
  }

  static Future<String?> _saved() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_prefsKey);
  }

  static Future<void> _save(String apiBase) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, apiBase);
  }

  /// Finds a reachable backend. Safe to call again (e.g. "Retry" on login).
  static Future<bool> resolve() async {
    if (_definedBase.isNotEmpty) {
      _apply(_normalize(_definedBase));
      _reachable = await ping(_apiBase);
      return _reachable;
    }

    final candidates = <String>[];
    if (kIsWeb && (Uri.base.scheme == 'http' || Uri.base.scheme == 'https')) {
      candidates.add(_normalize(Uri.base.origin));
    }
    final saved = await _saved();
    if (saved != null && saved.isNotEmpty) candidates.add(saved);

    for (final candidate in candidates) {
      if (await ping(candidate, timeout: const Duration(seconds: 3))) {
        _apply(candidate);
        await _save(candidate);
        _reachable = true;
        return true;
      }
    }

    final discovered = await discover();
    if (discovered != null) {
      final base = _normalize(discovered);
      if (await ping(base)) {
        _apply(base);
        await _save(base);
        _reachable = true;
        return true;
      }
    }

    final local = <String>[
      'http://127.0.0.1:8080$apiPrefix',
      'http://127.0.0.1:8000$apiPrefix',
      if (!kIsWeb) 'http://10.0.2.2:8080$apiPrefix',
      if (!kIsWeb) 'http://10.0.2.2:8000$apiPrefix',
    ];
    for (final candidate in local) {
      if (await ping(candidate, timeout: const Duration(seconds: 2))) {
        _apply(candidate);
        _reachable = true;
        return true;
      }
    }

    if (saved != null && saved.isNotEmpty) _apply(saved);
    _reachable = false;
    return false;
  }

  /// Manually point the app at a server (e.g. typed on the login screen).
  static Future<bool> setManual(String raw) async {
    final base = _normalize(raw);
    if (base.isEmpty) return false;
    final ok = await ping(base);
    if (ok) {
      _apply(base);
      await _save(base);
      _reachable = true;
    }
    return ok;
  }
}
