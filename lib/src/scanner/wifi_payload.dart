/// Credentials from a `WIFI:T:WPA;S:name;P:password;H:false;;` QR payload.
class WifiPayload {
  const WifiPayload({
    required this.ssid,
    required this.password,
    required this.security,
    required this.hidden,
  });

  final String ssid;
  final String password;

  /// Upper-cased `T` field, such as `WPA`, `SAE`, `WEP` or `NOPASS`.
  final String security;
  final bool hidden;
}

bool isWifiPayload(String value) => value.toUpperCase().startsWith('WIFI:');

WifiPayload? parseWifiPayload(String value) {
  if (!isWifiPayload(value)) return null;

  final fields = <String, String>{};
  final buffer = StringBuffer();
  String? key;
  var escaped = false;
  for (final char in value.substring(5).split('')) {
    if (escaped) {
      buffer.write(char);
      escaped = false;
    } else if (char == r'\') {
      escaped = true;
    } else if (key == null && char == ':') {
      key = buffer.toString().toUpperCase();
      buffer.clear();
    } else if (char == ';') {
      if (key != null) fields[key] = buffer.toString();
      key = null;
      buffer.clear();
    } else {
      buffer.write(char);
    }
  }
  if (key != null) fields[key] = buffer.toString();

  final ssid = fields['S'];
  if (ssid == null || ssid.isEmpty) return null;
  return WifiPayload(
    ssid: ssid,
    password: fields['P'] ?? '',
    security: (fields['T'] ?? '').toUpperCase(),
    hidden: fields['H']?.toLowerCase() == 'true',
  );
}
