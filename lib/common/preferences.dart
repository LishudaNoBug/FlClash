import 'dart:async';
import 'dart:convert';

import 'package:fl_clash/common/boot_record.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/system_dns.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Preferences {
  static Preferences? _instance;
  var _store = ResolveOnce(_open);

  Future<bool> get isInit async => await _store.value != null;

  Preferences._internal();

  static Future<SharedPreferences?> _open() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }

  @visibleForTesting
  Future<void> rebind() async {
    _store = ResolveOnce(_open);
    await _store.value;
  }

  factory Preferences() {
    _instance ??= Preferences._internal();
    return _instance!;
  }

  Future<int> getVersion() async {
    final preferences = await _store.value;
    return preferences?.getInt('version') ?? 0;
  }

  Future<void> setVersion(int version) async {
    final preferences = await _store.value;
    await preferences?.setInt('version', version);
  }

  Future<int> getUpgradeVersion() async {
    final preferences = await _store.value;
    return preferences?.getInt('upgradeVersion') ?? 0;
  }

  Future<void> setUpgradeVersion(int version) async {
    final preferences = await _store.value;
    await preferences?.setInt('upgradeVersion', version);
  }

  Future<void> saveShareState(SharedState shareState) async {
    final preferences = await _store.value;
    await preferences?.setString('sharedState', json.encode(shareState));
  }

  /// The md5 of the config.yaml the Core last accepted, which is also what
  /// the Android service applies when it starts without Flutter.
  Future<String?> getAppliedConfigMd5() async {
    final preferences = await _store.value;
    return preferences?.getString(appliedConfigMd5Key);
  }

  Future<void> saveAppliedConfigMd5(String? md5) async {
    final preferences = await _store.value;
    if (md5 == null) {
      await preferences?.remove(appliedConfigMd5Key);
    } else {
      await preferences?.setString(appliedConfigMd5Key, md5);
    }
  }

  Future<Map<String, Object?>?> getConfigMap() async {
    try {
      final preferences = await _store.value;
      final configString = preferences?.getString(configKey);
      if (configString == null) return null;
      final Map<String, Object?>? configMap = json.decode(configString);
      return configMap;
    } catch (e) {
      commonPrint.log(
        'getConfigMap error ${e.toString()}',
        logLevel: LogLevel.warning,
      );
      return null;
    }
  }

  Future<Map<String, Object?>?> getClashConfigMap() async {
    try {
      final preferences = await _store.value;
      final clashConfigString = preferences?.getString(clashConfigKey);
      if (clashConfigString == null) return null;
      return json.decode(clashConfigString);
    } catch (e) {
      commonPrint.log(
        'getClashConfigMap error ${e.toString()}',
        logLevel: LogLevel.warning,
      );
      return null;
    }
  }

  Future<void> clearClashConfig() async {
    try {
      final preferences = await _store.value;
      await preferences?.remove(clashConfigKey);
      return;
    } catch (e) {
      commonPrint.log(
        'clearClashConfig error ${e.toString()}',
        logLevel: LogLevel.warning,
      );
      return;
    }
  }

  Future<Config?> getConfig() async {
    final configMap = await getConfigMap();
    if (configMap == null) {
      return null;
    }
    return Config.fromJson(configMap);
  }

  Future<bool> saveConfig(Config config) async {
    final preferences = await _store.value;
    return preferences?.setString(configKey, json.encode(config)) ?? false;
  }

  Future<SystemDnsRecord?> getSystemDnsRecord() async {
    try {
      final sharedPreferencesIns = await _store.value;
      final raw = sharedPreferencesIns?.getString(systemDnsRecordKey);
      if (raw == null) {
        return null;
      }
      return SystemDnsRecord.fromJson(json.decode(raw));
    } catch (e) {
      commonPrint.log(
        'getSystemDnsRecord error ${e.toString()}',
        logLevel: LogLevel.warning,
      );
      return null;
    }
  }

  Future<void> clearSystemDnsRecord() async {
    final sharedPreferencesIns = await _store.value;
    await sharedPreferencesIns?.remove(systemDnsRecordKey);
  }

  Future<BootRecord?> getBootRecord() async {
    try {
      final sharedPreferencesIns = await _store.value;
      final raw = sharedPreferencesIns?.getString(bootRecordKey);
      if (raw == null) {
        return null;
      }
      return BootRecord.fromJson(json.decode(raw));
    } catch (e) {
      commonPrint.log(
        'getBootRecord error ${e.toString()}',
        logLevel: LogLevel.warning,
      );
      return null;
    }
  }

  Future<void> saveBootRecord(BootRecord record) async {
    final sharedPreferencesIns = await _store.value;
    await sharedPreferencesIns?.setString(bootRecordKey, json.encode(record));
  }

  Future<Map<String, Object?>?> getProxyGroupViewPrefs() async {
    try {
      final sharedPreferencesIns = await _store.value;
      final raw = sharedPreferencesIns?.getString(proxyGroupViewPrefsKey);
      if (raw == null || raw.isEmpty) {
        return null;
      }
      final decoded = json.decode(raw);
      if (decoded is Map) {
        return decoded.cast<String, Object?>();
      }
      return null;
    } catch (e) {
      commonPrint.log(
        'getProxyGroupViewPrefs error ${e.toString()}',
        logLevel: LogLevel.warning,
      );
      return null;
    }
  }

  Future<void> saveProxyGroupViewPrefs(Map<String, Object?> data) async {
    try {
      final sharedPreferencesIns = await _store.value;
      if (data.isEmpty) {
        await sharedPreferencesIns?.remove(proxyGroupViewPrefsKey);
      } else {
        await sharedPreferencesIns?.setString(
          proxyGroupViewPrefsKey,
          json.encode(data),
        );
      }
    } catch (e) {
      commonPrint.log(
        'saveProxyGroupViewPrefs error ${e.toString()}',
        logLevel: LogLevel.warning,
      );
    }
  }

  Future<Map<int, bool>?> getAiDualTrackProfilePrefs() async {
    try {
      final sharedPreferencesIns = await _store.value;
      final raw = sharedPreferencesIns?.getString(aiDualTrackProfilePrefsKey);
      if (raw == null || raw.isEmpty) {
        return null;
      }
      final decoded = json.decode(raw);
      if (decoded is! Map) {
        return null;
      }
      final result = <int, bool>{};
      for (final entry in decoded.entries) {
        final id = int.tryParse(entry.key.toString());
        final value = entry.value;
        if (id != null && value is bool) {
          result[id] = value;
        }
      }
      return result;
    } catch (e) {
      commonPrint.log(
        'getAiDualTrackProfilePrefs error ${e.toString()}',
        logLevel: LogLevel.warning,
      );
      return null;
    }
  }

  Future<void> saveAiDualTrackProfilePrefs(Map<int, bool> data) async {
    try {
      final sharedPreferencesIns = await _store.value;
      if (data.isEmpty) {
        await sharedPreferencesIns?.remove(aiDualTrackProfilePrefsKey);
      } else {
        await sharedPreferencesIns?.setString(
          aiDualTrackProfilePrefsKey,
          json.encode({
            for (final entry in data.entries) '${entry.key}': entry.value,
          }),
        );
      }
    } catch (e) {
      commonPrint.log(
        'saveAiDualTrackProfilePrefs error ${e.toString()}',
        logLevel: LogLevel.warning,
      );
    }
  }

  Future<Map<String, Object?>?> getAiAutoProbePrefs() async {
    try {
      final sharedPreferencesIns = await _store.value;
      final raw = sharedPreferencesIns?.getString(aiAutoProbePrefsKey);
      if (raw == null || raw.isEmpty) {
        return null;
      }
      final decoded = json.decode(raw);
      if (decoded is! Map) {
        return null;
      }
      return decoded.cast<String, Object?>();
    } catch (e) {
      commonPrint.log(
        'getAiAutoProbePrefs error ${e.toString()}',
        logLevel: LogLevel.warning,
      );
      return null;
    }
  }

  Future<void> saveAiAutoProbePrefs(Map<String, Object?> data) async {
    try {
      final sharedPreferencesIns = await _store.value;
      if (data.isEmpty) {
        await sharedPreferencesIns?.remove(aiAutoProbePrefsKey);
      } else {
        await sharedPreferencesIns?.setString(
          aiAutoProbePrefsKey,
          json.encode(data),
        );
      }
    } catch (e) {
      commonPrint.log(
        'saveAiAutoProbePrefs error ${e.toString()}',
        logLevel: LogLevel.warning,
      );
    }
  }

  Future<Map<String, Object?>?> getSpeedTestConfig() async {
    try {
      final sharedPreferencesIns = await _store.value;
      final raw = sharedPreferencesIns?.getString(speedTestConfigKey);
      if (raw == null || raw.isEmpty) {
        return null;
      }
      final decoded = json.decode(raw);
      if (decoded is! Map) {
        return null;
      }
      return decoded.cast<String, Object?>();
    } catch (e) {
      commonPrint.log(
        'getSpeedTestConfig error ${e.toString()}',
        logLevel: LogLevel.warning,
      );
      return null;
    }
  }

  Future<void> saveSpeedTestConfig(Map<String, Object?> data) async {
    try {
      final sharedPreferencesIns = await _store.value;
      if (data.isEmpty) {
        await sharedPreferencesIns?.remove(speedTestConfigKey);
      } else {
        await sharedPreferencesIns?.setString(
          speedTestConfigKey,
          json.encode(data),
        );
      }
    } catch (e) {
      commonPrint.log(
        'saveSpeedTestConfig error ${e.toString()}',
        logLevel: LogLevel.warning,
      );
    }
  }

  Future<Map<String, Object?>?> getAutoSelectPrefs() async {
    try {
      final sharedPreferencesIns = await _store.value;
      final raw = sharedPreferencesIns?.getString(autoSelectPrefsKey);
      if (raw == null || raw.isEmpty) {
        return null;
      }
      final decoded = json.decode(raw);
      if (decoded is! Map) {
        return null;
      }
      return decoded.cast<String, Object?>();
    } catch (e) {
      commonPrint.log(
        'getAutoSelectPrefs error ${e.toString()}',
        logLevel: LogLevel.warning,
      );
      return null;
    }
  }

  Future<void> saveAutoSelectPrefs(Map<String, Object?> data) async {
    try {
      final sharedPreferencesIns = await _store.value;
      if (data.isEmpty) {
        await sharedPreferencesIns?.remove(autoSelectPrefsKey);
      } else {
        await sharedPreferencesIns?.setString(
          autoSelectPrefsKey,
          json.encode(data),
        );
      }
    } catch (e) {
      commonPrint.log(
        'saveAutoSelectPrefs error ${e.toString()}',
        logLevel: LogLevel.warning,
      );
    }
  }

  Future<void> clearPreferences() async {
    final sharedPreferencesIns = await _store.value;
    await sharedPreferencesIns?.clear();
  }
}

final preferences = Preferences();
