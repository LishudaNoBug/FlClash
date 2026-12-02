import 'package:fl_clash/common/app_localizations.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only Chinese locale is supported and loaded', () {
    expect(AppLocalizations.supportedLocales, const [Locale('zh')]);

    final appLocalizations = loadAppLocalizations(const Locale('zh'));
    expect(appLocalizations.localeName, 'zh');
    expect(currentAppLocalizations.localeName, 'zh');
    expect(appLocalizations.dashboard, '仪表盘');
    expect(appLocalizations.proxies, '代理');
    expect(appLocalizations.settings, '设置');
    expect(appLocalizations.secondsCount(30), contains('30'));
    expect(appLocalizations.geoUpdated('geoip'), contains('geoip'));
  });

  test('delegate recognizes only Chinese locale', () {
    expect(AppLocalizations.delegate.isSupported(const Locale('zh')), isTrue);
    expect(AppLocalizations.delegate.isSupported(const Locale('en')), isFalse);
    expect(AppLocalizations.delegate.isSupported(const Locale('de')), isFalse);
    expect(
      AppLocalizations.delegate.shouldReload(AppLocalizations.delegate),
      isFalse,
    );
  });
}
