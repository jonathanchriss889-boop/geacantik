import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

/// Alamat server API. Bisa diganti saat build:
///   --dart-define=API=https://xxxx.trycloudflare.com
const _dariPerintah = String.fromEnvironment('API');
const _remoteDariPerintah = String.fromEnvironment('REMOTE_CONFIG_URL');

String _nilaiAlamatServer = _dariPerintah.isNotEmpty ? _dariPerintah : _otomatis();

String get alamatServer => _nilaiAlamatServer;

String _otomatis() {
  if (!kIsWeb) return 'http://10.0.2.2:8080';
  final h = Uri.base.host;
  return h == 'localhost' || h == '127.0.0.1' ? 'http://localhost:8080' : Uri.base.origin;
}

Future<void> muatKonfigurasiApi() async {
  if (!kIsWeb) return;

  String? remoteUrl = _remoteDariPerintah.isNotEmpty ? _remoteDariPerintah : null;
  String? lokalApiUrl;

  try {
    final r = await http.get(Uri.parse('config.json')).timeout(const Duration(seconds: 3));
    if (r.statusCode == 200) {
      final d = jsonDecode(r.body) as Map<String, dynamic>;
      final api = (d['apiUrl'] as String?)?.trim();
      if (api != null && api.isNotEmpty) lokalApiUrl = api.replaceAll(RegExp(r'/+$'), '');
      final rem = (d['remoteConfigUrl'] as String?)?.trim();
      if (remoteUrl == null && rem != null && rem.isNotEmpty) remoteUrl = rem;
    }
  } catch (_) {}

  if (remoteUrl != null && remoteUrl.isNotEmpty) {
    try {
      final sep = remoteUrl.contains('?') ? '&' : '?';
      final uri = Uri.parse('$remoteUrl${sep}t=${DateTime.now().millisecondsSinceEpoch}');
      final r = await http.get(uri).timeout(const Duration(seconds: 4));
      if (r.statusCode == 200) {
        final d = jsonDecode(r.body) as Map<String, dynamic>;
        final dyn = (d['apiUrl'] as String?)?.trim();
        if (dyn != null && dyn.startsWith('http')) {
          _nilaiAlamatServer = dyn.replaceAll(RegExp(r'/+$'), '');
          return;
        }
      }
    } catch (_) {}
  }

  if (_dariPerintah.isNotEmpty) {
    _nilaiAlamatServer = _dariPerintah.replaceAll(RegExp(r'/+$'), '');
  } else if (lokalApiUrl != null && lokalApiUrl.isNotEmpty) {
    _nilaiAlamatServer = lokalApiUrl;
  } else {
    _nilaiAlamatServer = _otomatis();
  }
}