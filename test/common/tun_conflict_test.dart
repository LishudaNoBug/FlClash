import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('isProxyTunSubnetIp', () {
    test('matches 198.18.0.0/15 Fake-IP / TUN addresses', () {
      expect(isProxyTunSubnetIp('198.18.0.1'), isTrue);
      expect(isProxyTunSubnetIp('198.18.0.2'), isTrue);
      expect(isProxyTunSubnetIp('198.19.255.254'), isTrue);
      expect(isProxyTunSubnetIp('198.18.0.1%6'), isTrue);
    });

    test('rejects regular LAN, link-local, and IPv6 addresses', () {
      expect(isProxyTunSubnetIp('192.168.0.103'), isFalse);
      expect(isProxyTunSubnetIp('172.30.144.1'), isFalse);
      expect(isProxyTunSubnetIp('169.254.194.47'), isFalse);
      expect(isProxyTunSubnetIp('198.20.0.1'), isFalse);
      expect(isProxyTunSubnetIp('fe80::48f9:1519:3789:9a6f%6'), isFalse);
    });
  });

  group('detectConflictingTunInterfaces', () {
    test('detects Clash Verge Mihomo and ignores normal Windows adapters', () {
      const interfaces = [
        NetworkInterfaceSnapshot(
          name: 'Mihomo',
          addresses: ['fe80::48f9:1519:3789:9a6f%6', '198.18.0.1'],
        ),
        NetworkInterfaceSnapshot(name: '以太网', addresses: ['192.168.0.103']),
        NetworkInterfaceSnapshot(name: 'WLAN', addresses: ['169.254.194.47']),
        NetworkInterfaceSnapshot(
          name: 'vEthernet (WSL)',
          addresses: ['172.30.144.1'],
        ),
        NetworkInterfaceSnapshot(name: '蓝牙网络连接', addresses: ['169.254.234.7']),
      ];

      expect(
        detectConflictingTunInterfaces(interfaces, ownDeviceName: 'FlClash'),
        ['Mihomo'],
      );
    });

    test('excludes FlClash own TUN device and detects renamed 198.18 TUNs', () {
      const interfaces = [
        NetworkInterfaceSnapshot(name: 'FlClash', addresses: ['198.18.0.1']),
        NetworkInterfaceSnapshot(name: 'CustomTun0', addresses: ['198.18.0.1']),
        NetworkInterfaceSnapshot(name: 'sing-tun', addresses: ['172.19.0.1']),
      ];

      expect(
        detectConflictingTunInterfaces(interfaces, ownDeviceName: 'FlClash'),
        ['CustomTun0', 'sing-tun'],
      );
    });

    test('respects custom ownDeviceName case-insensitively', () {
      const interfaces = [
        NetworkInterfaceSnapshot(name: 'MyWorkTun', addresses: ['198.18.0.1']),
      ];

      expect(
        detectConflictingTunInterfaces(interfaces, ownDeviceName: 'myworktun'),
        isEmpty,
      );
    });
  });

  group('externalTunConflictsProvider', () {
    test(
      'detects conflicting adapter when TUN is enabled and clears when disabled',
      () async {
        final container = ProviderContainer(
          overrides: [
            networkInterfaceProbeProvider.overrideWithValue(
              () async => const [
                NetworkInterfaceSnapshot(
                  name: 'Mihomo',
                  addresses: ['198.18.0.1'],
                ),
                NetworkInterfaceSnapshot(
                  name: '以太网',
                  addresses: ['192.168.0.103'],
                ),
              ],
            ),
          ],
        );
        addTearDown(container.dispose);

        container
            .read(patchClashConfigProvider.notifier)
            .update((state) => state.copyWith.tun(enable: true));
        final detected = await container
            .read(externalTunConflictsProvider.notifier)
            .refresh();

        if (system.isWindows) {
          expect(detected, ['Mihomo']);
          expect(container.read(externalTunConflictsProvider), ['Mihomo']);
        } else {
          expect(detected, isEmpty);
        }

        container
            .read(patchClashConfigProvider.notifier)
            .update((state) => state.copyWith.tun(enable: false));
        expect(container.read(externalTunConflictsProvider), isEmpty);
      },
    );
  });
}
