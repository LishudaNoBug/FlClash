import 'dart:io';

import 'package:fl_clash/common/app_localizations.dart';
import 'package:fl_clash/common/l10n_labels.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';

const _libDir = 'lib';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('no Intl.message call builds a key at runtime', () {
    final offenders = <String>[];
    for (final entity in Directory(_libDir).listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final path = entity.path.replaceAll('\\', '/');
      if (path.contains('/generated/') || path.contains('/l10n/')) continue;
      if (entity.readAsStringSync().contains('Intl.message(')) {
        offenders.add(path);
      }
    }

    expect(
      offenders,
      isEmpty,
      reason:
          'Intl.message(<runtime string>) is invisible to the analyzer and '
          'returns its argument unchanged when the lookup fails:\n'
          '  ${offenders.join('\n  ')}',
    );
  });

  test('every supported locale has a translated display name', () {
    for (final locale in AppLocalizations.supportedLocales) {
      loadAppLocalizations(locale);
      expect(locale.label, isNot(locale.toString()));
    }
  });
}
