import 'dart:io';

class NetworkInterfaceSnapshot {
  const NetworkInterfaceSnapshot({required this.name, required this.addresses});

  final String name;
  final List<String> addresses;
}

const _knownProxyTunTokens = <String>{
  'mihomo',
  'clash',
  'meta',
  'verge',
  'sing-tun',
  'sing-box',
  'singbox',
  'v2rayn',
  'nekoray',
  'nekobox',
  'hiddify',
  'shadowrocket',
  'wintun',
};

final _tokenSplitRegExp = RegExp(r'[\s_/\\()\-]+');

/// Matches the RFC 2544 benchmark range (198.18.0.0/15) used by Clash, Mihomo,
/// and sing-box TUN adapters for Fake-IP and virtual tunnel addressing.
bool isProxyTunSubnetIp(String address) {
  final clean = address.split('%').first.trim();
  final parts = clean.split('.');
  if (parts.length != 4) {
    return false;
  }
  final first = int.tryParse(parts[0]);
  final second = int.tryParse(parts[1]);
  final third = int.tryParse(parts[2]);
  final fourth = int.tryParse(parts[3]);
  if (first == null || second == null || third == null || fourth == null) {
    return false;
  }
  if (third < 0 || third > 255 || fourth < 0 || fourth > 255) {
    return false;
  }
  return first == 198 && (second == 18 || second == 19);
}

bool isKnownProxyTunName(String name) {
  final normalized = name.trim().toLowerCase();
  if (normalized.isEmpty) {
    return false;
  }
  if (_knownProxyTunTokens.contains(normalized)) {
    return true;
  }
  final tokens = normalized
      .split(_tokenSplitRegExp)
      .where((token) => token.isNotEmpty);
  for (final token in tokens) {
    if (_knownProxyTunTokens.contains(token)) {
      return true;
    }
  }
  return false;
}

List<String> detectConflictingTunInterfaces(
  Iterable<NetworkInterfaceSnapshot> interfaces, {
  String? ownDeviceName,
}) {
  final ownNames = <String>{
    'flclash',
    if (ownDeviceName != null && ownDeviceName.trim().isNotEmpty)
      ownDeviceName.trim().toLowerCase(),
  };
  final conflicts = <String, String>{};
  for (final iface in interfaces) {
    final trimmed = iface.name.trim();
    if (trimmed.isEmpty) {
      continue;
    }
    final key = trimmed.toLowerCase();
    if (ownNames.contains(key)) {
      continue;
    }
    final hasProxySubnet = iface.addresses.any(isProxyTunSubnetIp);
    if (hasProxySubnet || isKnownProxyTunName(trimmed)) {
      conflicts.putIfAbsent(key, () => trimmed);
    }
  }
  final result = conflicts.values.toList()..sort();
  return result;
}

Future<List<NetworkInterfaceSnapshot>> readSystemNetworkInterfaces() async {
  try {
    final interfaces = await NetworkInterface.list(
      includeLoopback: false,
      includeLinkLocal: true,
    );
    return [
      for (final iface in interfaces)
        NetworkInterfaceSnapshot(
          name: iface.name,
          addresses: [for (final addr in iface.addresses) addr.address],
        ),
    ];
  } on SocketException {
    return const [];
  } on OSError {
    return const [];
  }
}
