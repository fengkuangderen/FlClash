const _anyHosts = {'', '0.0.0.0', '::', '[::]'};

/// The Zashboard page served at [origin], set up to reach the Clash API at
/// [controller] with [secret].
String zashboardUrl(
  String origin, {
  required String controller,
  String secret = '',
}) {
  final address = controller.trim();
  final colon = address.lastIndexOf(':');
  var host = colon < 0 ? address : address.substring(0, colon);
  final port = colon < 0 ? '' : address.substring(colon + 1);
  if (_anyHosts.contains(host)) {
    host = '127.0.0.1';
  }
  final hostname = host.startsWith('[') && host.endsWith(']')
      ? host.substring(1, host.length - 1)
      : host;
  final query = {
    'hostname': hostname,
    if (port.isNotEmpty) 'port': port,
    if (secret.isNotEmpty) 'secret': secret,
    'protocol': 'http',
  };
  final params = [
    for (final entry in query.entries)
      '${entry.key}=${Uri.encodeQueryComponent(entry.value)}',
  ].join('&');
  return 'http://$origin/#/setup?$params';
}
