import 'dart:async';
import 'dart:io';

import 'package:fl_clash/common/common.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'config.dart';
import 'state.dart';

typedef NetworkInterfaceProbe =
    Future<List<NetworkInterfaceSnapshot>> Function();

Future<List<NetworkInterfaceSnapshot>> _defaultNetworkInterfaceProbe() async {
  if (!system.isWindows || Platform.environment.containsKey('FLUTTER_TEST')) {
    return const [];
  }
  return readSystemNetworkInterfaces();
}

final networkInterfaceProbeProvider = Provider<NetworkInterfaceProbe>(
  (ref) => _defaultNetworkInterfaceProbe,
);

final externalTunConflictsProvider =
    NotifierProvider<ExternalTunConflictsNotifier, List<String>>(
      ExternalTunConflictsNotifier.new,
    );

class ExternalTunConflictsNotifier extends Notifier<List<String>> {
  int _configEpoch = 0;

  @override
  List<String> build() {
    ref.watch(networkInterfaceProbeProvider);
    ref.listen(
      patchClashConfigProvider.select(
        (state) => (tunEnable: state.tun.enable, device: state.tun.device),
      ),
      (prev, next) {
        if (prev == next) {
          return;
        }
        _configEpoch++;
        if (!next.tunEnable) {
          state = const [];
          return;
        }
        unawaited(refresh());
      },
    );
    ref.listen(isStartProvider, (prev, next) {
      if (prev != next) {
        unawaited(refresh());
      }
    });
    ref.listen(appVisibleProvider, (prev, next) {
      if (next && prev != next) {
        unawaited(refresh());
      }
    });
    ref.listen(safeModeProvider, (prev, next) {
      if (prev != next) {
        _configEpoch++;
        unawaited(refresh());
      }
    });

    final safeMode = ref.read(safeModeProvider);
    final tunEnable = ref.read(
      patchClashConfigProvider.select((state) => state.tun.enable),
    );
    if (system.isWindows && !safeMode && tunEnable) {
      unawaited(Future.microtask(refresh));
    }
    return const [];
  }

  Future<List<String>> refresh() async {
    final epoch = _configEpoch;
    if (!ref.mounted) {
      return const [];
    }
    final safeMode = ref.read(safeModeProvider);
    final tun = ref.read(patchClashConfigProvider.select((state) => state.tun));
    if (!system.isWindows || safeMode || !tun.enable) {
      if (state.isNotEmpty) {
        state = const [];
      }
      return const [];
    }
    final probe = ref.read(networkInterfaceProbeProvider);
    final interfaces = await probe();
    if (!ref.mounted || epoch != _configEpoch) {
      return const [];
    }
    final conflicts = detectConflictingTunInterfaces(
      interfaces,
      ownDeviceName: tun.device,
    );
    if (!listEquals(state, conflicts)) {
      state = conflicts;
    }
    return conflicts;
  }
}
