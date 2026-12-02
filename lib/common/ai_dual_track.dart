const aiAntigravityGroupName = 'AI-Antigravity';
const aiGeminiGroupName = 'AI-Gemini';
const aiOpenAiGroupName = 'AI-OpenAI';

const aiDualTrackGroupNames = {
  aiAntigravityGroupName,
  aiGeminiGroupName,
  aiOpenAiGroupName,
};

/// Blocks QUIC (UDP 443 only, preserving WebRTC high-port voice/media) on AI
/// domains to prevent HTTP/3 streaming stalls over VLESS / Hysteria2 proxies.
const aiQuicBlockRules = <String>[
  'AND,((NETWORK,UDP),(DST-PORT,443),(DOMAIN-SUFFIX,googleapis.com)),REJECT',
  'AND,((NETWORK,UDP),(DST-PORT,443),(DOMAIN-SUFFIX,google.com)),REJECT',
  'AND,((NETWORK,UDP),(DST-PORT,443),(DOMAIN-SUFFIX,antigravity.google)),REJECT',
  'AND,((NETWORK,UDP),(DST-PORT,443),(DOMAIN-SUFFIX,chatgpt.com)),REJECT',
  'AND,((NETWORK,UDP),(DST-PORT,443),(DOMAIN-SUFFIX,openai.com)),REJECT',
];

const aiAntigravityRoutingRules = <String>[
  'DOMAIN-SUFFIX,antigravity.google,$aiAntigravityGroupName',
  'DOMAIN-SUFFIX,antigravity-pa.googleapis.com,$aiAntigravityGroupName',
  'DOMAIN-SUFFIX,cloudcode-pa.googleapis.com,$aiAntigravityGroupName',
  'DOMAIN-SUFFIX,daily-cloudcode-pa.googleapis.com,$aiAntigravityGroupName',
  'DOMAIN-SUFFIX,autopush-cloudcode-pa.googleapis.com,$aiAntigravityGroupName',
  'DOMAIN-SUFFIX,cloudaicompanion.googleapis.com,$aiAntigravityGroupName',
  'DOMAIN-SUFFIX,aisandbox-pa.googleapis.com,$aiAntigravityGroupName',
  'AND,((PROCESS-NAME,Antigravity.exe),(DOMAIN-SUFFIX,oauth2.googleapis.com)),$aiAntigravityGroupName',
  'AND,((PROCESS-NAME,Antigravity.exe),(DOMAIN-SUFFIX,accounts.google.com)),$aiAntigravityGroupName',
  'AND,((PROCESS-NAME,language_server_windows_x64.exe),(DOMAIN-SUFFIX,oauth2.googleapis.com)),$aiAntigravityGroupName',
  'AND,((PROCESS-NAME,language_server_windows_x64.exe),(DOMAIN-SUFFIX,accounts.google.com)),$aiAntigravityGroupName',
];

const aiGeminiRoutingRules = <String>[
  'DOMAIN-SUFFIX,generativelanguage.googleapis.com,$aiGeminiGroupName',
  'DOMAIN-SUFFIX,alkalimakersuite-pa.clients6.google.com,$aiGeminiGroupName',
  'DOMAIN-SUFFIX,makersuite.google.com,$aiGeminiGroupName',
  'DOMAIN-SUFFIX,aistudio.google.com,$aiGeminiGroupName',
  'DOMAIN-SUFFIX,gemini.google.com,$aiGeminiGroupName',
  'DOMAIN-SUFFIX,bard.google.com,$aiGeminiGroupName',
  'DOMAIN-SUFFIX,deepmind.google,$aiGeminiGroupName',
  'DOMAIN-SUFFIX,notebooklm.google.com,$aiGeminiGroupName',
  'DOMAIN-SUFFIX,jules.google.com,$aiGeminiGroupName',
  'DOMAIN-SUFFIX,oauth2.googleapis.com,$aiGeminiGroupName',
  'DOMAIN-SUFFIX,accounts.google.com,$aiGeminiGroupName',
];

const aiOpenAiRoutingRules = <String>[
  'DOMAIN-SUFFIX,openai.com,$aiOpenAiGroupName',
  'DOMAIN-SUFFIX,chatgpt.com,$aiOpenAiGroupName',
  'DOMAIN-SUFFIX,oaistatic.com,$aiOpenAiGroupName',
  'DOMAIN-SUFFIX,oaiusercontent.com,$aiOpenAiGroupName',
  'DOMAIN-SUFFIX,sora.com,$aiOpenAiGroupName',
];

const aiDualTrackRules = <String>[
  ...aiQuicBlockRules,
  ...aiAntigravityRoutingRules,
  ...aiGeminiRoutingRules,
  ...aiOpenAiRoutingRules,
];

/// Mirrors Go `extractPrimaryProxyGroup` in `core/profile_base.go`.
String? extractPrimaryProxyGroupName(
  Iterable<dynamic> proxyGroups, {
  Set<String> skipNames = aiDualTrackGroupNames,
}) {
  String? firstVisibleSelect;
  String? firstVisibleUrlTest;
  String? firstAnySelectOrUrlTest;
  String? firstVisibleOther;

  for (final item in proxyGroups) {
    if (item is! Map) {
      continue;
    }
    final rawName = item['name'];
    if (rawName is! String) {
      continue;
    }
    final name = rawName.trim();
    if (name.isEmpty ||
        name.toUpperCase() == 'GLOBAL' ||
        skipNames.contains(name)) {
      continue;
    }
    final kind = (item['type'] is String ? item['type'] as String : '')
        .trim()
        .toLowerCase();
    final hidden =
        item['hidden'] == true ||
        (item['hidden'] is String &&
            (item['hidden'] as String).trim().toLowerCase() == 'true');

    switch (kind) {
      case 'select':
        if (!hidden && firstVisibleSelect == null) {
          firstVisibleSelect = name;
        }
        firstAnySelectOrUrlTest ??= name;
      case 'url-test':
        if (!hidden && firstVisibleUrlTest == null) {
          firstVisibleUrlTest = name;
        }
        firstAnySelectOrUrlTest ??= name;
      case 'fallback' || 'load-balance':
        if (!hidden && firstVisibleOther == null) {
          firstVisibleOther = name;
        }
    }
  }

  return firstVisibleSelect ??
      firstVisibleUrlTest ??
      firstAnySelectOrUrlTest ??
      firstVisibleOther;
}

List<Map<String, dynamic>> buildAiDualTrackProxyGroups({String? primaryGroup}) {
  // Never include DIRECT in AI track groups: falling back to a local China IP
  // silently triggers Google 403 VALIDATION_REQUIRED and OpenAI risk bans.
  final fallbackProxies = <String>[
    if (primaryGroup != null && primaryGroup.isNotEmpty) primaryGroup,
    'REJECT',
  ];
  return [
    {
      'name': aiAntigravityGroupName,
      'type': 'select',
      'include-all': true,
      'proxies': List<String>.of(fallbackProxies),
    },
    {
      'name': aiGeminiGroupName,
      'type': 'select',
      'include-all': true,
      'proxies': List<String>.of(fallbackProxies),
    },
    {
      'name': aiOpenAiGroupName,
      'type': 'select',
      'include-all': true,
      'proxies': List<String>.of(fallbackProxies),
    },
  ];
}

/// Prepends `AI-Antigravity`, `AI-Gemini`, and `AI-OpenAI` ahead of
/// [existingGroups], deduplicated by group name while preserving all original
/// groups.
List<dynamic> prependAiDualTrackProxyGroups(List<dynamic>? existingGroups) {
  if (existingGroups == null || existingGroups.isEmpty) {
    return buildAiDualTrackProxyGroups();
  }
  final existingNames = <String>{
    for (final item in existingGroups)
      if (item is Map && item['name'] is String)
        (item['name'] as String).trim(),
  };
  final primaryGroup = extractPrimaryProxyGroupName(existingGroups);
  final injected = buildAiDualTrackProxyGroups(primaryGroup: primaryGroup);
  return [
    for (final group in injected)
      if (!existingNames.contains(group['name'])) group,
    ...existingGroups,
  ];
}
