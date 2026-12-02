import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'print.dart';
import 'system.dart';

const _aiSwitchPopupChannelName = 'com.flclash/ai_switch_popup';

enum AiSwitchPopupAction { switchNode, stay, timeout }

@immutable
class AiSwitchPopupRequest {
  const AiSwitchPopupRequest({
    required this.id,
    required this.title,
    required this.currentLabel,
    required this.suggestedLabel,
    required this.stayLabel,
    required this.switchLabel,
    required this.isUrgent,
    required this.isDark,
    required this.primaryColorArgb,
    this.timeoutMs = 20000,
  });

  final String id;
  final String title;
  final String currentLabel;
  final String suggestedLabel;
  final String stayLabel;
  final String switchLabel;
  final bool isUrgent;
  final bool isDark;
  final int primaryColorArgb;
  final int timeoutMs;

  Map<String, Object?> toMap() => {
    'id': id,
    'title': title,
    'currentLabel': currentLabel,
    'suggestedLabel': suggestedLabel,
    'stayLabel': stayLabel,
    'switchLabel': switchLabel,
    'isUrgent': isUrgent,
    'isDark': isDark,
    'primaryColorArgb': primaryColorArgb,
    'timeoutMs': timeoutMs,
  };
}

abstract class AiSwitchPopupPort {
  const AiSwitchPopupPort();

  bool get isSupported;

  Future<bool> show(
    AiSwitchPopupRequest request,
    void Function(AiSwitchPopupAction action) onAction,
  );

  Future<void> dismiss(String id);
}

class MethodChannelAiSwitchPopup extends AiSwitchPopupPort {
  MethodChannelAiSwitchPopup();

  static const _channel = MethodChannel(_aiSwitchPopupChannelName);

  final Map<String, void Function(AiSwitchPopupAction action)> _callbacks = {};
  bool _handlerInstalled = false;

  @override
  bool get isSupported => system.isWindows;

  void _ensureHandler() {
    if (_handlerInstalled) {
      return;
    }
    _handlerInstalled = true;
    _channel.setMethodCallHandler(_handleCall);
  }

  Future<void> _handleCall(MethodCall call) async {
    if (call.method != 'onAction') {
      return;
    }
    final args = call.arguments;
    if (args is! Map) {
      return;
    }
    final id = args['id'];
    final rawAction = args['action'];
    if (id is! String || rawAction is! String) {
      return;
    }
    final callback = _callbacks.remove(id);
    if (callback == null) {
      return;
    }
    final action = switch (rawAction) {
      'switch' => AiSwitchPopupAction.switchNode,
      'timeout' => AiSwitchPopupAction.timeout,
      _ => AiSwitchPopupAction.stay,
    };
    callback(action);
  }

  @override
  Future<bool> show(
    AiSwitchPopupRequest request,
    void Function(AiSwitchPopupAction action) onAction,
  ) async {
    if (!isSupported) {
      return false;
    }
    _ensureHandler();
    _callbacks[request.id] = onAction;
    try {
      final shown = await _channel.invokeMethod<bool>('show', request.toMap());
      if (shown != true) {
        _callbacks.remove(request.id);
        return false;
      }
      return true;
    } on MissingPluginException {
      _callbacks.remove(request.id);
      return false;
    } catch (error) {
      _callbacks.remove(request.id);
      commonPrint.log('AI switch popup show failed: $error');
      return false;
    }
  }

  @override
  Future<void> dismiss(String id) async {
    _callbacks.remove(id);
    if (!isSupported) {
      return;
    }
    try {
      await _channel.invokeMethod<void>('dismiss', {'id': id});
    } on MissingPluginException {
      return;
    } catch (error) {
      commonPrint.log('AI switch popup dismiss failed: $error');
    }
  }
}

final AiSwitchPopupPort defaultAiSwitchPopupPort = MethodChannelAiSwitchPopup();
