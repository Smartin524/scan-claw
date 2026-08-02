class ScanTarget {
  const ScanTarget({required this.uri, required this.isSearch});

  final Uri uri;
  final bool isSearch;
}

/// Converts barcode text into a safe web target.
///
/// HTTP(S) links are opened directly. Domain-like values receive an HTTPS
/// scheme. Everything else becomes a Google search, so arbitrary schemes such
/// as `intent:` and `javascript:` are never executed by the app.
ScanTarget resolveScanTarget(String rawValue) {
  final value = rawValue.trim();
  final parsed = Uri.tryParse(value);

  if (parsed != null &&
      (parsed.scheme == 'http' || parsed.scheme == 'https') &&
      parsed.host.isNotEmpty) {
    return ScanTarget(uri: parsed, isSearch: false);
  }

  if (_looksLikeDomain(value)) {
    return ScanTarget(uri: Uri.parse('https://$value'), isSearch: false);
  }

  return ScanTarget(
    uri: Uri.https('www.google.com', '/search', <String, String>{'q': value}),
    isSearch: true,
  );
}

bool _looksLikeDomain(String value) {
  if (value.isEmpty || value.contains(RegExp(r'\s'))) {
    return false;
  }

  final candidate = Uri.tryParse('https://$value');
  final host = candidate?.host ?? '';
  return host.contains('.') && !host.startsWith('.') && !host.endsWith('.');
}
