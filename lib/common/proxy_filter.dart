import 'package:collection/collection.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter/foundation.dart';

import 'search.dart';
import 'string.dart';

const _builtInProxyTypes = {
  'Direct',
  'Reject',
  'RejectDrop',
  'Pass',
  'PassRule',
  'Rematch',
  'Compatible',
  'Dns',
};

const _builtInProxyNames = {
  'DIRECT',
  'REJECT',
  'REJECT-DROP',
  'PASS',
  'PASS-RULE',
  'COMPATIBLE',
};

bool isLeafProxy(Proxy proxy, List<Group> groups) {
  if (_builtInProxyNames.contains(proxy.name.toUpperCase())) {
    return false;
  }
  if (_builtInProxyTypes.contains(proxy.type)) {
    return false;
  }
  if (GroupTypeExtension.getGroupType(proxy.type) != null) {
    return false;
  }
  if (groups.getGroup(proxy.name) != null) {
    return false;
  }
  return true;
}

const _setEquality = SetEquality<String>();

@immutable
class ProxyFilter {
  const ProxyFilter({
    this.antigravityOnly = false,
    this.geminiOnly = false,
    this.codexOnly = false,
    this.hideTimeout = false,
    this.countries = const <String>{},
  });

  final bool antigravityOnly;
  final bool geminiOnly;
  final bool codexOnly;
  final bool hideTimeout;
  final Set<String> countries;

  bool get isActive =>
      antigravityOnly ||
      geminiOnly ||
      codexOnly ||
      hideTimeout ||
      countries.isNotEmpty;

  bool get isEmpty => !isActive;

  ProxyFilter copyWith({
    bool? antigravityOnly,
    bool? geminiOnly,
    bool? codexOnly,
    bool? hideTimeout,
    Set<String>? countries,
  }) {
    return ProxyFilter(
      antigravityOnly: antigravityOnly ?? this.antigravityOnly,
      geminiOnly: geminiOnly ?? this.geminiOnly,
      codexOnly: codexOnly ?? this.codexOnly,
      hideTimeout: hideTimeout ?? this.hideTimeout,
      countries: countries ?? this.countries,
    );
  }

  Map<String, Object?> toJson() => {
    if (antigravityOnly) 'antigravityOnly': true,
    if (geminiOnly) 'geminiOnly': true,
    if (codexOnly) 'codexOnly': true,
    if (hideTimeout) 'hideTimeout': true,
    if (countries.isNotEmpty) 'countries': (countries.toList()..sort()),
  };

  factory ProxyFilter.fromJson(Map<String, Object?> json) {
    final rawCountries = json['countries'];
    final countries = <String>{
      if (rawCountries is List)
        for (final item in rawCountries)
          if (item is String && item.trim().isNotEmpty)
            item.trim().toUpperCase(),
    };
    return ProxyFilter(
      antigravityOnly: json['antigravityOnly'] == true,
      geminiOnly: json['geminiOnly'] == true,
      codexOnly: json['codexOnly'] == true,
      hideTimeout: json['hideTimeout'] == true,
      countries: Set<String>.unmodifiable(countries),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ProxyFilter &&
            other.antigravityOnly == antigravityOnly &&
            other.geminiOnly == geminiOnly &&
            other.codexOnly == codexOnly &&
            other.hideTimeout == hideTimeout &&
            _setEquality.equals(other.countries, countries);
  }

  @override
  int get hashCode => Object.hash(
    antigravityOnly,
    geminiOnly,
    codexOnly,
    hideTimeout,
    _setEquality.hash(countries),
  );
}

typedef ProxyCountryCount = ({String code, int count});

const _regionalIndicatorStart = 0x1F1E6;
const _regionalIndicatorEnd = 0x1F1FF;

String _normalizeCountryCode(String code) {
  final upper = code.trim().toUpperCase();
  if (upper == 'UK') {
    return 'GB';
  }
  return upper;
}

String? _flagEmojiCountryCode(String text) {
  int? first;
  for (final rune in text.runes) {
    if (rune >= _regionalIndicatorStart && rune <= _regionalIndicatorEnd) {
      if (first == null) {
        first = rune;
      } else {
        final code = String.fromCharCodes([
          first - _regionalIndicatorStart + 0x41,
          rune - _regionalIndicatorStart + 0x41,
        ]);
        return _normalizeCountryCode(code);
      }
    } else {
      first = null;
    }
  }
  return null;
}

final List<({String code, RegExp pattern})> _countryPatterns = [
  (
    code: 'HK',
    pattern: RegExp(
      r'香港|港|(?<![a-z])hk(?![a-z])|hong\s*kong',
      caseSensitive: false,
    ),
  ),
  (
    code: 'TW',
    pattern: RegExp(
      r'台湾|台灣|台北|新北|彰化|(?<![a-z])tw(?![a-z])|taiwan|taipei',
      caseSensitive: false,
    ),
  ),
  (
    code: 'JP',
    pattern: RegExp(
      r'日本|东京|東京|大阪|埼玉|(?<![a-z])jp(?![a-z])|japan|tokyo|osaka',
      caseSensitive: false,
    ),
  ),
  (
    code: 'SG',
    pattern: RegExp(
      r'新加坡|狮城|獅城|(?<![a-z])sg(?![a-z])|singapore',
      caseSensitive: false,
    ),
  ),
  (
    code: 'US',
    pattern: RegExp(
      r'美国|美國|美西|美东|美東|洛杉矶|圣何塞|西雅图|硅谷|纽约|芝加哥|达拉斯|凤凰城|弗吉尼亚'
      r'|(?<![a-z])usa?(?![a-z])|united\s*states|america|los\s*angeles|san\s*jose|seattle|new\s*york|silicon\s*valley|dallas|chicago',
      caseSensitive: false,
    ),
  ),
  (
    code: 'KR',
    pattern: RegExp(
      r'韩国|韓國|首尔|首爾|春川|(?<![a-z])kr(?![a-z])|korea|seoul',
      caseSensitive: false,
    ),
  ),
  (
    code: 'GB',
    pattern: RegExp(
      r'英国|英國|伦敦|倫敦|(?<![a-z])(uk|gb)(?![a-z])|united\s*kingdom|britain|london',
      caseSensitive: false,
    ),
  ),
  (
    code: 'DE',
    pattern: RegExp(
      r'德国|德國|法兰克福|法蘭克福|(?<![a-z])de(?![a-z])|germany|frankfurt',
      caseSensitive: false,
    ),
  ),
  (
    code: 'FR',
    pattern: RegExp(
      r'法国|法國|巴黎|(?<![a-z])fr(?![a-z])|france|paris',
      caseSensitive: false,
    ),
  ),
  (
    code: 'CA',
    pattern: RegExp(
      r'加拿大|多伦多|温哥华|蒙特利尔|(?<![a-z])ca(?![a-z])|canada|toronto|vancouver',
      caseSensitive: false,
    ),
  ),
  (
    code: 'AU',
    pattern: RegExp(
      r'澳大利亚|澳洲|悉尼|墨尔本|(?<![a-z])au(?![a-z])|australia|sydney|melbourne',
      caseSensitive: false,
    ),
  ),
  (
    code: 'NL',
    pattern: RegExp(
      r'荷兰|荷蘭|阿姆斯特丹|(?<![a-z])nl(?![a-z])|netherlands|amsterdam',
      caseSensitive: false,
    ),
  ),
  (
    code: 'IN',
    pattern: RegExp(
      r'印度|孟买|(?<![a-z])in(?![a-z])|india|mumbai',
      caseSensitive: false,
    ),
  ),
  (
    code: 'TR',
    pattern: RegExp(
      r'土耳其|伊斯坦布尔|(?<![a-z])tr(?![a-z])|turkey|istanbul',
      caseSensitive: false,
    ),
  ),
  (
    code: 'AR',
    pattern: RegExp(
      r'阿根廷|(?<![a-z])ar(?![a-z])|argentina',
      caseSensitive: false,
    ),
  ),
  (
    code: 'RU',
    pattern: RegExp(
      r'俄罗斯|俄羅斯|莫斯科|(?<![a-z])ru(?![a-z])|russia|moscow',
      caseSensitive: false,
    ),
  ),
  (
    code: 'PH',
    pattern: RegExp(
      r'菲律宾|菲律賓|马尼拉|(?<![a-z])ph(?![a-z])|philippines|manila',
      caseSensitive: false,
    ),
  ),
  (
    code: 'TH',
    pattern: RegExp(
      r'泰国|泰國|曼谷|(?<![a-z])th(?![a-z])|thailand|bangkok',
      caseSensitive: false,
    ),
  ),
  (
    code: 'VN',
    pattern: RegExp(
      r'越南|胡志明|(?<![a-z])vn(?![a-z])|vietnam',
      caseSensitive: false,
    ),
  ),
  (
    code: 'MY',
    pattern: RegExp(
      r'马来西亚|馬來西亞|吉隆坡|(?<![a-z])my(?![a-z])|malaysia',
      caseSensitive: false,
    ),
  ),
  (
    code: 'ID',
    pattern: RegExp(
      r'印尼|印度尼西亚|雅加达|(?<![a-z])id(?![a-z])|indonesia|jakarta',
      caseSensitive: false,
    ),
  ),
  (
    code: 'BR',
    pattern: RegExp(
      r'巴西|圣保罗|(?<![a-z])br(?![a-z])|brazil',
      caseSensitive: false,
    ),
  ),
  (
    code: 'CH',
    pattern: RegExp(
      r'瑞士|苏黎世|(?<![a-z])ch(?![a-z])|switzerland|zurich',
      caseSensitive: false,
    ),
  ),
  (
    code: 'SE',
    pattern: RegExp(
      r'瑞典|斯德哥尔摩|(?<![a-z])se(?![a-z])|sweden|stockholm',
      caseSensitive: false,
    ),
  ),
  (
    code: 'IT',
    pattern: RegExp(
      r'意大利|米兰|(?<![a-z])it(?![a-z])|italy|milan',
      caseSensitive: false,
    ),
  ),
  (
    code: 'ES',
    pattern: RegExp(
      r'西班牙|马德里|(?<![a-z])es(?![a-z])|spain|madrid',
      caseSensitive: false,
    ),
  ),
  (
    code: 'PL',
    pattern: RegExp(
      r'波兰|波蘭|华沙|(?<![a-z])pl(?![a-z])|poland|warsaw',
      caseSensitive: false,
    ),
  ),
  (
    code: 'UA',
    pattern: RegExp(
      r'乌克兰|烏克蘭|(?<![a-z])ua(?![a-z])|ukraine',
      caseSensitive: false,
    ),
  ),
  (
    code: 'AE',
    pattern: RegExp(
      r'阿联酋|迪拜|(?<![a-z])ae(?![a-z])|dubai|uae',
      caseSensitive: false,
    ),
  ),
  (
    code: 'MO',
    pattern: RegExp(
      r'澳门|澳門|(?<![a-z])mo(?![a-z])|macao|macau',
      caseSensitive: false,
    ),
  ),
  (
    code: 'CN',
    pattern: RegExp(
      r'中国|中國|回国|回國|(?<![a-z])cn(?![a-z])|china',
      caseSensitive: false,
    ),
  ),
  (
    code: 'IE',
    pattern: RegExp(r'爱尔兰|愛爾蘭|都柏林|ireland|dublin', caseSensitive: false),
  ),
  (
    code: 'FI',
    pattern: RegExp(r'芬兰|芬蘭|赫尔辛基|finland|helsinki', caseSensitive: false),
  ),
  (code: 'NO', pattern: RegExp(r'挪威|奥斯陆|norway|oslo', caseSensitive: false)),
  (
    code: 'AT',
    pattern: RegExp(r'奥地利|奧地利|维也纳|austria|vienna', caseSensitive: false),
  ),
  (
    code: 'NZ',
    pattern: RegExp(r'新西兰|紐西蘭|new\s*zealand|auckland', caseSensitive: false),
  ),
  (code: 'MX', pattern: RegExp(r'墨西哥|mexico', caseSensitive: false)),
  (code: 'ZA', pattern: RegExp(r'南非|south\s*africa', caseSensitive: false)),
  (code: 'IL', pattern: RegExp(r'以色列|israel', caseSensitive: false)),
  (code: 'NG', pattern: RegExp(r'尼日利亚|nigeria', caseSensitive: false)),
];

const _countryNamesZh = {
  'US': '美国',
  'JP': '日本',
  'HK': '香港',
  'TW': '台湾',
  'SG': '新加坡',
  'KR': '韩国',
  'GB': '英国',
  'DE': '德国',
  'FR': '法国',
  'CA': '加拿大',
  'AU': '澳大利亚',
  'NL': '荷兰',
  'IN': '印度',
  'TR': '土耳其',
  'AR': '阿根廷',
  'RU': '俄罗斯',
  'PH': '菲律宾',
  'TH': '泰国',
  'VN': '越南',
  'MY': '马来西亚',
  'ID': '印尼',
  'BR': '巴西',
  'CH': '瑞士',
  'SE': '瑞典',
  'IT': '意大利',
  'ES': '西班牙',
  'PL': '波兰',
  'UA': '乌克兰',
  'AE': '阿联酋',
  'MO': '澳门',
  'CN': '中国',
  'IE': '爱尔兰',
  'FI': '芬兰',
  'NO': '挪威',
  'AT': '奥地利',
  'NZ': '新西兰',
  'MX': '墨西哥',
  'ZA': '南非',
  'IL': '以色列',
  'NG': '尼日利亚',
};

String? detectProxyCountryCode(String proxyName, {ProxyPurity? purity}) {
  final purityCode = purity?.effectiveCountryCode;
  if (purityCode != null && RegExp(r'^[A-Za-z]{2}$').hasMatch(purityCode)) {
    return _normalizeCountryCode(purityCode);
  }
  final flagCode = _flagEmojiCountryCode(proxyName);
  if (flagCode != null) {
    return flagCode;
  }
  for (final entry in _countryPatterns) {
    if (entry.pattern.hasMatch(proxyName)) {
      return entry.code;
    }
  }
  return null;
}

String proxyCountryLabel(String countryCode) {
  final code = _normalizeCountryCode(countryCode);
  final flag = code.countryFlagEmoji;
  final name = _countryNamesZh[code] ?? code;
  return flag == code ? name : '$flag $name';
}

bool proxyMatchesFilter(
  Proxy proxy, {
  required SearchQuery searchQuery,
  required ProxyFilter filter,
  required Map<String, ProxyPurity> purityMap,
}) {
  if (searchQuery.isNotEmpty && !searchQuery.matches(proxy.searchFields)) {
    return false;
  }
  final purity = purityMap[proxy.name];
  if (filter.antigravityOnly && purity?.isAgUsable != true) {
    return false;
  }
  if (filter.geminiOnly && purity?.isGmUsable != true) {
    return false;
  }
  if (filter.codexOnly && purity?.isCxUsable != true) {
    return false;
  }
  if (filter.countries.isNotEmpty) {
    final code = detectProxyCountryCode(proxy.name, purity: purity);
    if (code == null || !filter.countries.contains(code)) {
      return false;
    }
  }
  return true;
}

List<Proxy> filterProxies({
  required List<Proxy> proxies,
  required SearchQuery searchQuery,
  required ProxyFilter filter,
  required Map<String, ProxyPurity> purityMap,
}) {
  if (searchQuery.isEmpty && filter.isEmpty) {
    return proxies;
  }
  return [
    for (final proxy in proxies)
      if (proxyMatchesFilter(
        proxy,
        searchQuery: searchQuery,
        filter: filter,
        purityMap: purityMap,
      ))
        proxy,
  ];
}
