import 'dart:async';
import 'dart:math';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/features/form/form.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/proxies/auto_select_sheet.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const speedTestQuickBatchLimit = 10;

Future<bool> showSpeedTestConfigSheet(BuildContext context) async {
  final saved = await showFormSheet<bool>(
    context: context,
    builder: (_) => const _SpeedTestConfigForm(),
  );
  return saved == true;
}

Future<bool> ensureSpeedTestConfigured(
  BuildContext context,
  WidgetRef ref,
) async {
  if (ref.read(speedTestConfigProvider).isConfigured) {
    return true;
  }
  final saved = await showSpeedTestConfigSheet(context);
  return saved && ref.read(speedTestConfigProvider).isConfigured;
}

String speedTestDirectionsLabel(AppLocalizations l, SpeedTestConfig config) {
  if (config.testDownload && config.testUpload) {
    return l.speedTestDirectionsBoth;
  }
  if (config.testUpload) {
    return l.speedTestDirectionsUploadOnly;
  }
  return l.speedTestDirectionsDownloadOnly;
}

String buildVpsSpeedTestDeployCommand({String token = '', int port = 18080}) {
  final escapedToken = token.trim().replaceAll("'", "'\\''");
  return '''cat <<'EOF' > /tmp/flclash_speedtest.py
import hmac, json, os, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

PORT = int(os.environ.get("SPEEDTEST_PORT", "$port"))
TOKEN = os.environ.get("SPEEDTEST_TOKEN", "").strip()
MAX_BYTES = 100 * 1024 * 1024
CHUNK = os.urandom(65536)

class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, fmt, *args):
        pass
    def _auth_ok(self):
        if not TOKEN:
            return True
        auth = self.headers.get("Authorization", "")
        bearer = auth[7:].strip() if auth.startswith("Bearer ") else ""
        header = self.headers.get("X-Speedtest-Token", "").strip()
        return hmac.compare_digest(bearer, TOKEN) or hmac.compare_digest(header, TOKEN)
    def _send(self, code, body=b"", ctype="text/plain"):
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        if body:
            self.wfile.write(body)
    def do_GET(self):
        parsed = urlparse(self.path)
        if parsed.path == "/health":
            return self._send(200, b"ok")
        if not self._auth_ok():
            return self._send(401, b"unauthorized")
        if parsed.path.rstrip("/").endswith("/download"):
            q = parse_qs(parsed.query)
            try:
                size = int(q.get("bytes", ["10485760"])[0])
            except ValueError:
                size = 10485760
            size = max(1, min(size, MAX_BYTES))
            self.send_response(200)
            self.send_header("Content-Type", "application/octet-stream")
            self.send_header("Content-Length", str(size))
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            left = size
            try:
                while left > 0:
                    n = min(len(CHUNK), left)
                    self.wfile.write(CHUNK[:n])
                    left -= n
            except (BrokenPipeError, ConnectionResetError):
                pass
            return
        return self._send(404, b"not found")
    def do_POST(self):
        parsed = urlparse(self.path)
        if not self._auth_ok():
            return self._send(401, b"unauthorized")
        if parsed.path.rstrip("/").endswith("/upload"):
            try:
                length = int(self.headers.get("Content-Length", "0"))
            except ValueError:
                length = 0
            if length < 0 or length > MAX_BYTES:
                return self._send(413, b"payload too large")
            start = time.monotonic()
            received = 0
            try:
                while received < length:
                    data = self.rfile.read(min(65536, length - received))
                    if not data:
                        break
                    received += len(data)
            except (BrokenPipeError, ConnectionResetError):
                return
            ms = max(1, int((time.monotonic() - start) * 1000))
            body = json.dumps({"received": received, "ms": ms}).encode()
            return self._send(200, body, "application/json")
        return self._send(404, b"not found")

print(f"FlClash speedtest listening on 0.0.0.0:{PORT}")
ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()
EOF
SPEEDTEST_PORT=$port SPEEDTEST_TOKEN='$escapedToken' python3 /tmp/flclash_speedtest.py''';
}

String _generateRandomToken() {
  const alphabet =
      'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
  final rng = Random.secure();
  return List.generate(
    24,
    (_) => alphabet[rng.nextInt(alphabet.length)],
  ).join();
}

String speedTestLandingDisplay(AppLocalizations l, String landingProxyName) {
  final trimmed = landingProxyName.trim();
  if (trimmed.isEmpty) {
    return l.speedTestLandingNone;
  }
  if (trimmed == speedTestLandingAuto) {
    return l.speedTestLandingAuto;
  }
  return trimmed;
}

/// Lists candidate landing nodes (e.g. personal VPS nodes) outside
/// [currentGroupName], placing local/custom nodes ahead of subscription nodes.
List<Proxy> collectSpeedTestLandingCandidates(
  List<Group> allGroups,
  String currentGroupName,
) {
  final localNodes = <Proxy>[];
  final providerNodes = <Proxy>[];
  final seen = <String>{};
  for (final group in allGroups) {
    if (group.name == currentGroupName) {
      continue;
    }
    for (final proxy in group.all) {
      if (!isPurityTestableProxy(proxy, allGroups)) {
        continue;
      }
      if (!seen.add(proxy.name)) {
        continue;
      }
      if (proxy.providerName == null || proxy.providerName!.isEmpty) {
        localNodes.add(proxy);
      } else {
        providerNodes.add(proxy);
      }
    }
  }
  return [...localNodes, ...providerNodes];
}

List<PopupMenuItem> _buildSpeedTestLandingSubItems(
  BuildContext context,
  WidgetRef ref, {
  required List<Group> allGroups,
  required String currentGroupName,
  required String selected,
}) {
  final l = context.appLocalizations;
  final notifier = ref.read(speedTestConfigProvider.notifier);
  final candidates = collectSpeedTestLandingCandidates(
    allGroups,
    currentGroupName,
  ).take(25);
  return [
    PopupMenuItem(
      label: l.speedTestLandingAuto,
      checked: selected == speedTestLandingAuto,
      onPressed: () => notifier.setLandingProxyName(speedTestLandingAuto),
    ),
    PopupMenuItem(
      label: l.speedTestLandingNone,
      checked: selected.isEmpty,
      onPressed: () => notifier.setLandingProxyName(''),
    ),
    for (final proxy in candidates)
      PopupMenuItem(
        label: proxy.name,
        subtitle: proxy.type,
        checked: selected == proxy.name,
        onPressed: () => notifier.setLandingProxyName(proxy.name),
      ),
  ];
}

List<PopupMenuItem> _buildSpeedTestSizeSubItems(
  BuildContext context,
  WidgetRef ref, {
  required int currentSizeMb,
}) {
  final l = context.appLocalizations;
  final notifier = ref.read(speedTestConfigProvider.notifier);
  final isCustom = !speedTestPresetSizeMb.contains(currentSizeMb);
  return [
    for (final mb in speedTestPresetSizeMb)
      PopupMenuItem(
        label: l.speedTestMegabytes(mb),
        checked: currentSizeMb == mb,
        onPressed: () => notifier.setSizeMb(mb),
      ),
    PopupMenuItem(
      glyph: AppGlyphs.edit,
      label: l.speedTestCustomSize,
      subtitle: isCustom ? l.speedTestMegabytes(currentSizeMb) : null,
      checked: isCustom,
      section: const PopupMenuSection(),
      onPressed: () {
        unawaited(_pickCustomSpeedTestSizeMb(context, ref, currentSizeMb));
      },
    ),
  ];
}

Future<void> _pickCustomSpeedTestSizeMb(
  BuildContext context,
  WidgetRef ref,
  int currentSizeMb,
) async {
  final l = context.appLocalizations;
  final raw = await dialogs.showCommonDialog<String>(
    context: context,
    child: InputDialog(
      title: l.speedTestCustomSizeTitle,
      labelText: l.speedTestSizeInputHint,
      suffixText: 'MB',
      value: '$currentSizeMb',
      keyboardType: TextInputType.number,
      selectAll: true,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(3),
      ],
      validator: (value) {
        final parsed = int.tryParse(value?.trim() ?? '');
        if (parsed == null ||
            parsed < speedTestMinSizeMb ||
            parsed > speedTestMaxSizeMb) {
          return l.speedTestSizeInvalid;
        }
        return null;
      },
    ),
  );
  if (raw == null) {
    return;
  }
  final parsed = int.tryParse(raw.trim());
  if (parsed == null) {
    return;
  }
  ref.read(speedTestConfigProvider.notifier).setSizeMb(parsed);
}

class _SpeedTestConfigForm extends ConsumerStatefulWidget {
  const _SpeedTestConfigForm();

  @override
  ConsumerState<_SpeedTestConfigForm> createState() =>
      _SpeedTestConfigFormState();
}

class _SpeedTestConfigFormState extends ConsumerState<_SpeedTestConfigForm> {
  late final TextEditingController _urlController;
  late final TextEditingController _tokenController;
  late final TextEditingController _sizeMbController;
  late String _landingProxyName;
  late int _phaseTimeoutSeconds;
  late bool _testDownload;
  late bool _testUpload;
  late bool _skipCertVerify;

  @override
  void initState() {
    super.initState();
    final current = ref.read(speedTestConfigProvider);
    _urlController = TextEditingController(text: current.url);
    _tokenController = TextEditingController(text: current.token);
    _sizeMbController = TextEditingController(text: '${current.sizeMb}');
    _landingProxyName = current.landingProxyName;
    _phaseTimeoutSeconds = current.phaseTimeoutSeconds;
    _testDownload = current.testDownload;
    _testUpload = current.testUpload;
    _skipCertVerify = current.skipCertVerify;
  }

  @override
  void dispose() {
    _urlController.dispose();
    _tokenController.dispose();
    _sizeMbController.dispose();
    super.dispose();
  }

  String? _validateSize(AppLocalizations l) {
    final parsed = int.tryParse(_sizeMbController.text.trim());
    if (parsed == null ||
        parsed < speedTestMinSizeMb ||
        parsed > speedTestMaxSizeMb) {
      return l.speedTestSizeInvalid;
    }
    return null;
  }

  String? _validateUrl(AppLocalizations l) {
    final trimmed = _urlController.text.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    final parsed = Uri.tryParse(trimmed);
    if (parsed == null) {
      return l.speedTestUrlInvalid;
    }
    final scheme = parsed.scheme.toLowerCase();
    if ((scheme != 'http' && scheme != 'https') || parsed.host.isEmpty) {
      return l.speedTestUrlInvalid;
    }
    return null;
  }

  String? _error(AppLocalizations l) {
    final sizeErr = _validateSize(l);
    if (sizeErr != null) {
      return sizeErr;
    }
    final urlErr = _validateUrl(l);
    if (urlErr != null) {
      return urlErr;
    }
    if (!_testDownload && !_testUpload) {
      return l.speedTestDirectionHint;
    }
    return null;
  }

  void _handleSave() {
    final l = context.appLocalizations;
    if (_error(l) != null) {
      return;
    }
    final sizeMb = int.parse(_sizeMbController.text.trim());
    ref
        .read(speedTestConfigProvider.notifier)
        .updateConfig(
          SpeedTestConfig(
            url: _urlController.text.trim(),
            token: _tokenController.text.trim(),
            landingProxyName: _landingProxyName,
            sizeMb: sizeMb,
            phaseTimeoutSeconds: _phaseTimeoutSeconds,
            testDownload: _testDownload,
            testUpload: _testUpload,
            skipCertVerify: _skipCertVerify,
          ),
        );
    Navigator.of(context).pop(true);
  }

  Future<void> _copyVpsScript() async {
    final parsed = Uri.tryParse(_urlController.text.trim());
    final port = parsed != null && parsed.hasPort ? parsed.port : 18080;
    final command = buildVpsSpeedTestDeployCommand(
      token: _tokenController.text.trim(),
      port: port,
    );
    await Clipboard.setData(ClipboardData(text: command));
    dialogs.showBanner(
      currentAppLocalizations.speedTestVpsScriptCopied,
      level: BannerLevel.info,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final sizeError = _validateSize(l);
    final urlError = _validateUrl(l);
    final error = _error(l);
    final allGroups = ref.watch(groupsProvider);
    final landingCandidates = collectSpeedTestLandingCandidates(allGroups, '');
    final landingOptions = <String>[
      speedTestLandingAuto,
      '',
      for (final proxy in landingCandidates.take(30)) proxy.name,
      if (_landingProxyName.isNotEmpty &&
          _landingProxyName != speedTestLandingAuto &&
          !landingCandidates.take(30).any((p) => p.name == _landingProxyName))
        _landingProxyName,
    ];
    final hasCustomUrl = _urlController.text.trim().isNotEmpty;
    return FormPage(
      title: l.speedTestSettings,
      onSave: _handleSave,
      error: error,
      children: [
        generateSection(
          items: [
            ListItem<String>.options(
              title: Text(l.speedTestLandingLabel),
              options: landingOptions,
              value: _landingProxyName,
              textBuilder: (value) => speedTestLandingDisplay(l, value),
              onChanged: (value) {
                setState(() {
                  _landingProxyName = value;
                });
              },
            ),
            FormRow(
              title: '${l.speedTestSizeLabel} (MB)',
              invalid: sizeError != null,
              trailing: FormRowTextField(
                controller: _sizeMbController,
                hintText: l.speedTestSizeInputHint,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(3),
                ],
                onChanged: (_) => setState(() {}),
                onFieldSubmitted: (_) => _handleSave(),
              ),
            ),
            ListItem<int>.options(
              title: Text(l.speedTestTimeoutLabel),
              options: speedTestPresetPhaseTimeoutSeconds,
              value: _phaseTimeoutSeconds,
              textBuilder: (value) => l.speedTestSeconds(value),
              onChanged: (value) {
                setState(() {
                  _phaseTimeoutSeconds = value;
                });
              },
            ),
            ListItem.toggle(
              title: Text(l.speedTestEnableDownload),
              value: _testDownload,
              onChanged: (value) {
                setState(() {
                  _testDownload = value;
                  if (!_testDownload && !_testUpload) {
                    _testUpload = true;
                  }
                });
              },
            ),
            ListItem.toggle(
              title: Text(l.speedTestEnableUpload),
              value: _testUpload,
              onChanged: (value) {
                setState(() {
                  _testUpload = value;
                  if (!_testDownload && !_testUpload) {
                    _testDownload = true;
                  }
                });
              },
            ),
          ],
        ),
        generateSection(
          title: l.speedTestVpsGuideSection,
          items: [
            FormRow(
              title: l.speedTestUrlLabel,
              invalid: urlError != null,
              trailing: FormRowTextField(
                controller: _urlController,
                hintText: l.speedTestUrlHint,
                keyboardType: TextInputType.url,
                autocorrect: false,
                textInputAction: TextInputAction.next,
                onChanged: (_) => setState(() {}),
                onFieldSubmitted: (_) => _handleSave(),
              ),
            ),
            if (hasCustomUrl) ...[
              FormRow(
                title: l.speedTestTokenLabel,
                trailing: FormRowSecretTextField(
                  controller: _tokenController,
                  hintText: l.speedTestTokenHint,
                  textInputAction: TextInputAction.done,
                  onChanged: (_) => setState(() {}),
                  onFieldSubmitted: (_) => _handleSave(),
                ),
              ),
              FormRow(
                title: l.speedTestGenerateToken,
                leading: const GlyphIcon(AppGlyphs.key, size: 18),
                onPressed: () {
                  setState(() {
                    _tokenController.text = _generateRandomToken();
                  });
                },
              ),
              ListItem.toggle(
                title: Text(l.speedTestSkipCertVerify),
                value: _skipCertVerify,
                onChanged: (value) {
                  setState(() {
                    _skipCertVerify = value;
                  });
                },
              ),
              ListItem(
                leading: const GlyphIcon(AppGlyphs.copy, size: 18),
                title: Text(l.speedTestCopyVpsScript),
                subtitle: Text(l.speedTestCopyVpsScriptSubtitle),
                onTap: () => unawaited(_copyVpsScript()),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class SpeedTestSettingsItem extends ConsumerWidget {
  const SpeedTestSettingsItem({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final config = ref.watch(speedTestConfigProvider);
    final subtitle = l.speedTestConfigSummary(
      config.displayHost,
      config.sizeMb,
      speedTestDirectionsLabel(l, config),
    );
    return ListItem(
      title: Text(l.speedTestSettings),
      subtitle: Text(subtitle),
      onTap: () => unawaited(showSpeedTestConfigSheet(context)),
    );
  }
}

List<PopupMenuItem> buildGroupSpeedTestMenuItems(
  BuildContext context,
  WidgetRef ref, {
  required SpeedTestConfig config,
  required Group group,
  required int? profileId,
  required List<Group> allGroups,
  required int? previewId,
  required bool hasResults,
  required bool configureBeforeStarting,
}) {
  final l = context.appLocalizations;
  final testableCount = group.all
      .where((proxy) => isPurityTestableProxy(proxy, allGroups))
      .length;
  final mbPerNode = config.totalMbPerNode;

  void startBatch(int? limit) {
    ref
        .read(proxySpeedTestProvider.notifier)
        .testGroup(
          groupName: group.name,
          proxies: group.all,
          allGroups: allGroups,
          profileId: profileId,
          previewProfileId: previewId,
          limit: limit,
        );
  }

  Future<void> configureAndStart(int? limit) async {
    if (await ensureSpeedTestConfigured(context, ref)) {
      startBatch(limit);
    }
  }

  void onStart(int? limit) {
    if (configureBeforeStarting) {
      unawaited(configureAndStart(limit));
    } else {
      startBatch(limit);
    }
  }

  final autoSelectItems = buildGroupAutoSelectMenuItems(
    context,
    ref,
    group: group,
    profileId: profileId,
    allGroups: allGroups,
    previewId: previewId,
  );
  final hasAutoSelect = autoSelectItems.isNotEmpty;
  final showTopBatch = testableCount > speedTestQuickBatchLimit;

  return [
    ...autoSelectItems,
    if (showTopBatch)
      PopupMenuItem(
        glyph: AppGlyphs.speed,
        label: l.speedTestTopNodes(speedTestQuickBatchLimit),
        subtitle: l.speedTestTrafficHint(speedTestQuickBatchLimit * mbPerNode),
        section: hasAutoSelect ? const PopupMenuSection() : null,
        onPressed: () => onStart(speedTestQuickBatchLimit),
      ),
    if (testableCount > 0)
      PopupMenuItem(
        glyph: AppGlyphs.speed,
        label: l.speedTestAllNodes(testableCount),
        subtitle: l.speedTestTrafficHint(testableCount * mbPerNode),
        section: hasAutoSelect && !showTopBatch
            ? const PopupMenuSection()
            : null,
        onPressed: () => onStart(null),
      ),
    PopupMenuItem(
      glyph: AppGlyphs.proxies,
      label: l.speedTestLandingLabel,
      subtitle: speedTestLandingDisplay(l, config.landingProxyName),
      section: const PopupMenuSection(),
      subItems: _buildSpeedTestLandingSubItems(
        context,
        ref,
        allGroups: allGroups,
        currentGroupName: group.name,
        selected: config.landingProxyName,
      ),
    ),
    PopupMenuItem(
      glyph: AppGlyphs.dataUsage,
      label: l.speedTestSizeLabel,
      subtitle: l.speedTestMegabytes(config.sizeMb),
      subItems: _buildSpeedTestSizeSubItems(
        context,
        ref,
        currentSizeMb: config.sizeMb,
      ),
    ),
    PopupMenuItem(
      glyph: AppGlyphs.settings,
      label: l.speedTestSettings,
      subtitle: l.speedTestConfigSummary(
        config.displayHost,
        config.sizeMb,
        speedTestDirectionsLabel(l, config),
      ),
      onPressed: () => unawaited(showSpeedTestConfigSheet(context)),
    ),
    if (hasResults)
      PopupMenuItem(
        glyph: AppGlyphs.clearAll,
        label: l.speedTestClearResults,
        onPressed: () {
          ref
              .read(proxySpeedTestProvider.notifier)
              .clearResults(profileId: profileId);
        },
      ),
  ];
}

class GroupSpeedTestMenuButton extends ConsumerWidget {
  const GroupSpeedTestMenuButton({
    super.key,
    required this.profileId,
    required this.group,
    required this.activeOnly,
  });

  final int? profileId;
  final Group group;
  final bool activeOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final config = ref.watch(speedTestConfigProvider);
    final progress = ref.watch(
      scopedGroupSpeedTestProgressProvider((
        profileId: profileId,
        groupName: group.name,
      )),
    );
    final isPreview = ref.watch(scopedIsPreviewProvider(activeOnly));
    final previewId = isPreview ? profileId : null;
    final autoSelectProfileId = isPreview ? null : profileId;
    final autoSelectConfig = autoSelectProfileId != null
        ? ref.watch(
            groupAutoSelectConfigProvider((
              profileId: autoSelectProfileId,
              groupName: group.name,
            )),
          )
        : const AutoSelectGroupConfig();
    final autoSelectRuntime = autoSelectProfileId != null
        ? ref.watch(
            groupAutoSelectRuntimeProvider((
              profileId: autoSelectProfileId,
              groupName: group.name,
            )),
          )
        : const AutoSelectGroupRuntime();
    final hasResults = ref.watch(
      proxySpeedTestProvider.select(
        (state) => state.hasAnyResultsForProfile(profileId),
      ),
    );
    final isActive =
        progress.isRunning ||
        autoSelectRuntime.isRunning ||
        autoSelectRuntime.isWaiting ||
        autoSelectConfig.enabled;
    final style = ButtonStyle.from(
      foregroundColor: isActive
          ? colorScheme.primary
          : colorScheme.onSurfaceVariant,
      minimumSize: const Size.square(32),
      padding: EdgeInsets.zero,
    );

    if (progress.isRunning) {
      return IconButton(
        key: ValueKey('group_speed_stop_${group.name}'),
        tooltip: l.speedTestRunningProgress(progress.completed, progress.total),
        style: style,
        onPressed: () {
          ref.read(proxySpeedTestProvider.notifier).stop();
        },
        iconSize: 18,
        icon: const RepaintBoundary(child: ActivityIndicator(size: 18)),
      );
    }

    if (autoSelectRuntime.isRunning) {
      final stage = autoSelectRuntime.phase == AutoSelectPhase.delayScreening
          ? l.autoSelectScreeningProgress(
              autoSelectRuntime.completed,
              autoSelectRuntime.total,
            )
          : l.autoSelectSpeedProgress(
              autoSelectRuntime.completed,
              autoSelectRuntime.total,
            );
      return IconButton(
        key: ValueKey('group_auto_select_stop_${group.name}'),
        tooltip: l.autoSelectRunningTooltip(stage),
        style: style,
        onPressed: () {
          ref
              .read(proxyAutoSelectProvider.notifier)
              .stop(profileId: autoSelectProfileId, groupName: group.name);
        },
        iconSize: 18,
        icon: const RepaintBoundary(child: ActivityIndicator(size: 18)),
      );
    }

    final allGroups = ref.watch(scopedCurrentGroupsProvider(activeOnly)).value;
    final tooltip = autoSelectConfig.enabled
        ? '${l.speedTest}（${l.autoSelectChipEnabled(l.autoSelectIntervalShort(autoSelectConfig.intervalMinutes))}）'
        : l.speedTest;
    return PopupAnchor(
      targetBuilder: (open) => IconButton(
        key: ValueKey('group_speed_test_${group.name}'),
        tooltip: tooltip,
        style: style,
        onPressed: open,
        iconSize: 18,
        icon: GlyphIcon(
          AppGlyphs.speed,
          fill: autoSelectConfig.enabled || autoSelectRuntime.isWaiting ? 1 : 0,
        ),
      ),
      popupBuilder: (_) => PopupMenu(
        items: buildGroupSpeedTestMenuItems(
          context,
          ref,
          config: config,
          group: group,
          profileId: profileId,
          allGroups: allGroups,
          previewId: previewId,
          hasResults: hasResults,
          configureBeforeStarting: true,
        ),
      ),
    );
  }
}
