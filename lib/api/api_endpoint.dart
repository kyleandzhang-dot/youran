/// Explicit configuration wins. Local Web development follows the current
/// browser host, so a stale LAN IP cannot break login after a restart.
String resolveApiBaseUrl({String configured = '', Uri? pageUri}) {
  if (configured.trim().isNotEmpty) {
    return configured.trim().replaceFirst(RegExp(r'/+$'), '');
  }
  if (pageUri != null && const ['http', 'https'].contains(pageUri.scheme)) {
    final localDevelopment = pageUri.scheme == 'http' &&
        (pageUri.port == 5173 ||
            (pageUri.port == 58436 && _isLanHost(pageUri.host)) ||
            const ['localhost', '127.0.0.1', '0.0.0.0', '::1'].contains(pageUri.host));
    if (localDevelopment) {
      final host = pageUri.host == '0.0.0.0' ? '127.0.0.1' : pageUri.host;
      return Uri(scheme: 'http', host: host, port: 3000, path: '/api/v1').toString();
    }
    return '${pageUri.origin}/api/v1';
  }
  return 'http://127.0.0.1:3000/api/v1';
}

bool _isLanHost(String host) {
  final parts = host.split('.').map(int.tryParse).toList();
  if (parts.length != 4 || parts.any((n) => n == null || n < 0 || n > 255)) {
    return false;
  }
  return parts.first == 10 ||
      (parts.first == 172 && parts[1]! >= 16 && parts[1]! <= 31) ||
      (parts.first == 192 && parts[1] == 168);
}
