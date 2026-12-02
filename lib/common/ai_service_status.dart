import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

const openAiStatusPageUrl = 'https://status.openai.com/api/v2/status.json';
const googleCloudIncidentsUrl =
    'https://status.cloud.google.com/incidents.json';

enum OfficialServiceHealth { operational, degraded, outage, unknown }

@immutable
class AiOfficialServiceStatus {
  const AiOfficialServiceStatus({
    this.openAiHealth = OfficialServiceHealth.unknown,
    this.openAiDescription,
    this.googleHealth = OfficialServiceHealth.unknown,
    this.googleDescription,
    required this.checkedAt,
  });

  final OfficialServiceHealth openAiHealth;
  final String? openAiDescription;
  final OfficialServiceHealth googleHealth;
  final String? googleDescription;
  final DateTime checkedAt;

  bool get isOpenAiOutage => openAiHealth == OfficialServiceHealth.outage;

  bool get isGoogleOutage => googleHealth == OfficialServiceHealth.outage;

  bool get isOpenAiDisrupted =>
      openAiHealth == OfficialServiceHealth.outage ||
      openAiHealth == OfficialServiceHealth.degraded;

  bool get isGoogleDisrupted =>
      googleHealth == OfficialServiceHealth.outage ||
      googleHealth == OfficialServiceHealth.degraded;

  bool get hasAnyDisruption => isOpenAiDisrupted || isGoogleDisrupted;
}

({OfficialServiceHealth health, String? description}) parseOpenAiStatusJson(
  Map<String, dynamic> json,
) {
  final status = json['status'];
  if (status is! Map) {
    return (health: OfficialServiceHealth.unknown, description: null);
  }
  final indicator = (status['indicator'] as String? ?? '').trim().toLowerCase();
  final description = (status['description'] as String?)?.trim();
  final health = switch (indicator) {
    'none' => OfficialServiceHealth.operational,
    'minor' => OfficialServiceHealth.degraded,
    'major' || 'critical' => OfficialServiceHealth.outage,
    _ => OfficialServiceHealth.unknown,
  };
  return (
    health: health,
    description: (description?.isNotEmpty ?? false) ? description : null,
  );
}

const _googleAiIncidentKeywords = [
  'gemini',
  'vertex ai',
  'ai studio',
  'cloud code',
  'antigravity',
  'generative',
];

({OfficialServiceHealth health, String? description})
parseGoogleCloudIncidentsJson(List<dynamic> incidents) {
  var worst = OfficialServiceHealth.operational;
  String? description;

  for (final raw in incidents.take(25)) {
    if (raw is! Map) continue;
    // Closed incidents carry a non-empty `end` timestamp.
    final end = raw['end'];
    if (end is String && end.trim().isNotEmpty) {
      continue;
    }
    final summary = (raw['external_desc'] as String? ?? '').trim();
    final affected = raw['affected_products'];
    final productText = StringBuffer(summary.toLowerCase());
    if (affected is List) {
      for (final prod in affected) {
        if (prod is Map && prod['title'] is String) {
          productText
            ..write(' ')
            ..write((prod['title'] as String).toLowerCase());
        }
      }
    }
    final haystack = productText.toString();
    final matchesAi = _googleAiIncidentKeywords.any(haystack.contains);
    if (!matchesAi) {
      continue;
    }
    final severity = (raw['severity'] as String? ?? '').toLowerCase();
    final impact = (raw['status_impact'] as String? ?? '').toUpperCase();
    final isOutage = severity == 'high' || impact == 'SERVICE_OUTAGE';
    if (isOutage) {
      return (
        health: OfficialServiceHealth.outage,
        description: summary.isNotEmpty ? summary : null,
      );
    }
    if (worst != OfficialServiceHealth.outage) {
      worst = OfficialServiceHealth.degraded;
      description ??= summary.isNotEmpty ? summary : null;
    }
  }
  return (health: worst, description: description);
}

/// Fetches OpenAI and Google Cloud AI public status pages fail-open with a
/// short timeout so official vendor outages are distinguished from proxy bugs.
Future<AiOfficialServiceStatus> fetchAiOfficialServiceStatus(
  Dio dio, {
  CancelToken? cancelToken,
  Duration timeout = const Duration(seconds: 4),
  DateTime? now,
}) async {
  Future<({OfficialServiceHealth health, String? description})>
  fetchOpenAi() async {
    try {
      final response = await dio
          .get<String>(
            openAiStatusPageUrl,
            cancelToken: cancelToken,
            options: Options(
              responseType: ResponseType.plain,
              validateStatus: (_) => true,
            ),
          )
          .timeout(timeout);
      if (response.statusCode != HttpStatus.ok) {
        return (health: OfficialServiceHealth.unknown, description: null);
      }
      final decoded = jsonDecode(response.data ?? '');
      if (decoded is Map<String, dynamic>) {
        return parseOpenAiStatusJson(decoded);
      }
    } catch (_) {}
    return (health: OfficialServiceHealth.unknown, description: null);
  }

  Future<({OfficialServiceHealth health, String? description})>
  fetchGoogle() async {
    try {
      final response = await dio
          .get<String>(
            googleCloudIncidentsUrl,
            cancelToken: cancelToken,
            options: Options(
              responseType: ResponseType.plain,
              validateStatus: (_) => true,
            ),
          )
          .timeout(timeout);
      if (response.statusCode != HttpStatus.ok) {
        return (health: OfficialServiceHealth.unknown, description: null);
      }
      final decoded = jsonDecode(response.data ?? '');
      if (decoded is List<dynamic>) {
        return parseGoogleCloudIncidentsJson(decoded);
      }
    } catch (_) {}
    return (health: OfficialServiceHealth.unknown, description: null);
  }

  final (openAi, google) = await (fetchOpenAi(), fetchGoogle()).wait;
  return AiOfficialServiceStatus(
    openAiHealth: openAi.health,
    openAiDescription: openAi.description,
    googleHealth: google.health,
    googleDescription: google.description,
    checkedAt: now ?? DateTime.now(),
  );
}
