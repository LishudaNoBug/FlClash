import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/features.dart';
import 'package:fl_clash/features/ip_quality/labels.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:fl_clash/views/proxies/profiles_strip.dart';
import 'package:fl_clash/views/proxies/speed_badge.dart';
import 'package:fl_clash/views/proxies/speed_test_sheet.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

void selectGroupProxy(
  WidgetRef ref, {
  required String groupName,
  required GroupType groupType,
  required String proxyName,
  int? previewProfileId,
}) {
  final isComputedSelected = groupType.isComputedSelected;
  if (isComputedSelected || groupType == GroupType.Selector) {
    if (previewProfileId != null) {
      final currentProxyName = ref
          .read(profilesProvider)
          .getProfile(previewProfileId)
          ?.selectedMap[groupName];
      final nextProxyName = switch (isComputedSelected) {
        true => currentProxyName == proxyName ? '' : proxyName,
        false => proxyName,
      };
      ref
          .read(profilesActionProvider.notifier)
          .setSelection(previewProfileId, groupName, nextProxyName);
      return;
    }
    final currentProxyName = ref.read(proxyNameProvider(groupName));
    final nextProxyName = switch (isComputedSelected) {
      true => currentProxyName == proxyName ? '' : proxyName,
      false => proxyName,
    };
    ref
        .read(proxiesActionProvider.notifier)
        .changeProxyDebounce(groupName, nextProxyName);
    return;
  }
  dialogs.showBanner(
    currentAppLocalizations.notSelectedTip,
    level: BannerLevel.warning,
  );
}

/// Built-ins and groups have no definition, and a custom profile's own proxies
/// are the local proxies already.
bool _isAddableToLocal(Proxy proxy, {required bool isCustomProfile}) {
  return (proxy.providerName != null || !isCustomProfile) &&
      !reservedCustomProxyNames.contains(proxy.name) &&
      GroupTypeExtension.getGroupType(proxy.type) == null;
}

class ProxyCard extends ConsumerWidget {
  final String groupName;
  final Proxy proxy;
  final GroupType groupType;
  final ProxyCardType type;
  final String? testUrl;
  final bool showPurity;

  const ProxyCard({
    super.key,
    required this.groupName,
    required this.testUrl,
    required this.proxy,
    required this.groupType,
    required this.type,
    this.showPurity = false,
  });

  Measure get measure => globalState.measure;

  Widget _buildProxyNameText(BuildContext context) {
    if (type == ProxyCardType.compact) {
      return SizedBox(
        height: measure.textHeight(AppTextStyle.subheadline) * 1,
        child: EmojiText(
          proxy.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.subheadline.of(context),
        ),
      );
    } else {
      return SizedBox(
        height: measure.textHeight(AppTextStyle.subheadline) * 2,
        child: EmojiText(
          proxy.name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.subheadline.of(context),
        ),
      );
    }
  }

  void _handleSelect(WidgetRef ref, {int? previewProfileId}) {
    selectGroupProxy(
      ref,
      groupName: groupName,
      groupType: groupType,
      proxyName: proxy.name,
      previewProfileId: previewProfileId,
    );
  }

  void _handleAddToLocalProxies(WidgetRef ref) {
    final proxiesAction = ref.read(proxiesActionProvider.notifier);
    globalState.safeRun(() => proxiesAction.addToLocalProxies(proxy.name));
  }

  void _handlePurityTest(WidgetRef ref, {int? previewProfileId}) {
    ref
        .read(proxiesActionProvider.notifier)
        .proxyPurityTest(proxy, previewProfileId: previewProfileId);
  }

  Future<void> _handleSpeedTest(
    BuildContext context,
    WidgetRef ref, {
    required int? profileId,
    required int? previewProfileId,
  }) async {
    final ready = await ensureSpeedTestConfigured(context, ref);
    if (!ready) {
      return;
    }
    ref
        .read(proxySpeedTestProvider.notifier)
        .testSingle(
          proxy: proxy,
          groupName: groupName,
          profileId: profileId,
          previewProfileId: previewProfileId,
        );
  }

  List<PopupMenuItem> _menuItems(
    BuildContext context,
    WidgetRef ref, {
    required bool inUse,
    required bool pinned,
    required bool addable,
    required bool purityTestable,
    required bool hasPurity,
    required bool isSpeedTesting,
    required int? profileId,
    required bool isPreview,
  }) {
    final appLocalizations = context.appLocalizations;
    final previewId = isPreview ? profileId : null;
    final selectable =
        groupType == GroupType.Selector || groupType.isComputedSelected;
    return [
      if (groupType == GroupType.Selector)
        PopupMenuItem(
          glyph: AppGlyphs.checkCircle,
          label: isPreview
              ? appLocalizations.preselectProxy
              : appLocalizations.select,
          checked: inUse,
          onPressed: () => _handleSelect(ref, previewProfileId: previewId),
        )
      else if (groupType.isComputedSelected)
        PopupMenuItem(
          glyph: AppGlyphs.pin,
          label: appLocalizations.preferred,
          checked: pinned,
          onPressed: () => _handleSelect(ref, previewProfileId: previewId),
        ),
      if (isPreview && profileId != null && selectable)
        PopupMenuItem(
          glyph: AppGlyphs.checkCircle,
          label: appLocalizations.activateProfileWithProxy,
          onPressed: () {
            ref
                .read(profilePreviewProvider.notifier)
                .activateProfileWithProxy(
                  profileId: profileId,
                  groupName: groupName,
                  proxyName: proxy.name,
                );
          },
        ),
      if (purityTestable)
        PopupMenuItem(
          glyph: AppGlyphs.radar,
          label: appLocalizations.purityTest,
          onPressed: () => _handlePurityTest(ref, previewProfileId: previewId),
        ),
      if (purityTestable)
        PopupMenuItem(
          glyph: isSpeedTesting ? AppGlyphs.close : AppGlyphs.speed,
          label: isSpeedTesting
              ? appLocalizations.speedTestStop
              : appLocalizations.speedTest,
          onPressed: () {
            if (isSpeedTesting) {
              ref.read(proxySpeedTestProvider.notifier).stop();
            } else {
              unawaited(
                _handleSpeedTest(
                  context,
                  ref,
                  profileId: profileId,
                  previewProfileId: previewId,
                ),
              );
            }
          },
        ),
      if (purityTestable && hasPurity)
        PopupMenuItem(
          glyph: AppGlyphs.info,
          label: appLocalizations.purityDetails,
          onPressed: () => showProxyPuritySheet(
            context,
            proxy: proxy,
            groupName: groupName,
            profileId: profileId,
            isPreview: isPreview,
          ),
        ),
      if (!isPreview && addable)
        PopupMenuItem(
          glyph: AppGlyphs.listAdd,
          label: appLocalizations.addToLocalProxies,
          onPressed: () => _handleAddToLocalProxies(ref),
        ),
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final measure = globalState.measure;
    final isLoose = type == ProxyCardType.loose;
    final isFullInfoCompact =
        system.isWindows && showPurity && type == ProxyCardType.compact;
    final activeOnly = ProxiesScope.isActiveOnly(context);
    final profileId = ref.watch(scopedProfileIdProvider(activeOnly));
    final isPreview = ref.watch(scopedIsPreviewProvider(activeOnly));
    final previewId = isPreview ? profileId : null;
    final groups = ref.read(scopedGroupsProvider(activeOnly));
    final purityTestable = isPurityTestableProxy(proxy, groups);
    final selectable =
        groupType == GroupType.Selector || groupType.isComputedSelected;
    final delayText = _DelayText(
      proxy: proxy,
      groupName: groupName,
      testUrl: testUrl,
      alignment: isLoose ? Alignment.centerLeft : Alignment.centerRight,
      activeOnly: activeOnly,
      profileId: profileId,
      previewProfileId: previewId,
      showFullInfoDelays: isFullInfoCompact,
    );
    final purityButton = !showPurity && purityTestable
        ? _PurityButton(
            proxy: proxy,
            alignment: isLoose ? Alignment.centerLeft : Alignment.centerRight,
            profileId: profileId,
            isPreview: isPreview,
          )
        : null;
    final speedInlineBadge = !showPurity && purityTestable
        ? ProxySpeedBadge(
            proxy: proxy,
            groupName: groupName,
            profileId: profileId,
            previewProfileId: previewId,
            onTapResult: () => showProxyPuritySheet(
              context,
              proxy: proxy,
              groupName: groupName,
              profileId: profileId,
              isPreview: isPreview,
            ),
          )
        : null;
    final proxyNameText = _buildProxyNameText(context);
    final typeStyle = AppTextStyle.footnote
        .of(context)
        .copyWith(
          overflow: TextOverflow.ellipsis,
          color: context.colorScheme.onSurface.opacity80,
        );
    final details = isLoose
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: measure.textHeight(AppTextStyle.footnote),
                child: _ProxyDesc(
                  proxy: proxy,
                  style: typeStyle,
                  activeOnly: activeOnly,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                spacing: 8,
                children: [
                  delayText,
                  ?purityButton,
                  if (speedInlineBadge != null)
                    Flexible(child: speedInlineBadge),
                ],
              ),
            ],
          )
        : SizedBox(
            height: measure.textHeight(AppTextStyle.footnote),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              spacing: 8,
              children: [
                Flexible(
                  flex: 1,
                  child: isFullInfoCompact && purityTestable
                      ? _CompactFullInfoLeft(
                          proxy: proxy,
                          profileId: profileId,
                          typeStyle: typeStyle,
                        )
                      : TooltipText(
                          text: Text(proxy.type, maxLines: 1, style: typeStyle),
                        ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [?speedInlineBadge, ?purityButton, delayText],
                ),
              ],
            ),
          );
    return Consumer(
      builder: (context, ref, _) {
        final inUse = ref.watch(
          scopedSelectedProxyNameProvider((
            groupName: groupName,
            activeOnly: activeOnly,
          )).select((name) => name == proxy.name),
        );
        final pinned =
            groupType.isComputedSelected &&
            ref.watch(
              scopedProxyNameProvider((
                groupName: groupName,
                activeOnly: activeOnly,
              )).select((name) => name == proxy.name),
            );
        final isCustomProfile = ref.watch(
          scopedProfileProvider(
            activeOnly,
          ).select((profile) => profile?.type == ProfileType.custom),
        );
        final hasPurity =
            purityTestable &&
            ref.watch(
              scopedProxyPurityProvider((
                proxyName: proxy.name,
                profileId: profileId,
              )).select((item) => item != null),
            );
        final isSpeedTesting =
            purityTestable &&
            ref.watch(
              scopedProxySpeedPhaseProvider((
                profileId: profileId,
                proxyName: proxy.name,
              )).select((phase) => phase != null),
            );
        final appLocalizations = context.appLocalizations;
        final selectTooltip = switch ((
          groupType.isComputedSelected,
          isPreview,
          inUse,
        )) {
          (true, _, _) => appLocalizations.preferred,
          (false, true, true) => appLocalizations.preselectedProxy,
          (false, true, false) => appLocalizations.preselectProxy,
          (false, false, true) => appLocalizations.select,
          (false, false, false) => appLocalizations.selectProxy,
        };
        return ContextMenuRegion(
          menuItems: _menuItems(
            context,
            ref,
            inUse: inUse,
            pinned: pinned,
            addable: _isAddableToLocal(proxy, isCustomProfile: isCustomProfile),
            purityTestable: purityTestable,
            hasPurity: hasPurity,
            isSpeedTesting: isSpeedTesting,
            profileId: profileId,
            isPreview: isPreview,
          ),
          child: Card(
            radius: AppCorner.lg,
            enterActionsOnRight: true,
            key: key,
            onPressed: purityTestable
                ? () => showProxyPuritySheet(
                    context,
                    proxy: proxy,
                    groupName: groupName,
                    profileId: profileId,
                    isPreview: isPreview,
                  )
                : null,
            isSelected: inUse,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Expanded(child: proxyNameText),
                    if (selectable)
                      _ProxySelectButton(
                        key: ValueKey(
                          'proxy_select_${groupName}_${proxy.name}',
                        ),
                        inUse: inUse,
                        pinned: pinned,
                        isComputedSelected: groupType.isComputedSelected,
                        tooltip: selectTooltip,
                        onPressed: () =>
                            _handleSelect(ref, previewProfileId: previewId),
                      )
                    else if (inUse)
                      const SelectionBadge(),
                  ],
                ),
                const SizedBox(height: 8),
                // Flutter Windows AccessibilityBridge can corrupt its AXTree
                // under rapid delay/purity badge mutations when IME/UIA is active.
                ExcludeSemantics(excluding: system.isWindows, child: details),
                if (showPurity) ...[
                  const SizedBox(height: 6),
                  ExcludeSemantics(
                    excluding: system.isWindows,
                    child: _PurityRow(
                      proxy: proxy,
                      groupName: groupName,
                      testable: purityTestable,
                      profileId: profileId,
                      isPreview: isPreview,
                      showServiceDelays: isFullInfoCompact,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ProxySelectButton extends StatefulWidget {
  const _ProxySelectButton({
    super.key,
    required this.inUse,
    required this.pinned,
    required this.isComputedSelected,
    required this.tooltip,
    required this.onPressed,
  });

  final bool inUse;
  final bool pinned;
  final bool isComputedSelected;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  State<_ProxySelectButton> createState() => _ProxySelectButtonState();
}

class _ProxySelectButtonState extends State<_ProxySelectButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final Widget badge;
    if (widget.pinned) {
      badge = SelectionBadge(glyph: Glyphs.pin, tonal: !widget.inUse);
    } else if (widget.inUse) {
      badge = const SelectionBadge();
    } else {
      badge = SizedBox.square(
        dimension: 22,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            shape: AppShape.circle.copyWith(
              side: BorderSide(
                color: _hovered
                    ? colorScheme.primary
                    : colorScheme.outline.withValues(alpha: 0.65),
                width: 1.5,
              ),
            ),
            color: _hovered
                ? colorScheme.primary.withValues(alpha: 0.12)
                : null,
          ),
          child: _hovered
              ? Center(
                  child: GlyphIcon(
                    widget.isComputedSelected ? Glyphs.pin : Glyphs.check,
                    size: 13,
                    color: colorScheme.primary,
                  ),
                )
              : null,
        ),
      );
    }
    return HoverTooltip(
      message: widget.tooltip,
      child: Semantics(
        button: true,
        selected: widget.inUse,
        label: widget.tooltip,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onPressed,
            child: badge,
          ),
        ),
      ),
    );
  }
}

class _ProxyDesc extends ConsumerWidget {
  const _ProxyDesc({
    required this.proxy,
    required this.style,
    required this.activeOnly,
  });

  final Proxy proxy;
  final TextStyle style;
  final bool activeOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isGroup = GroupType.values.any((type) => type.name == proxy.type);
    final nodeName = isGroup
        ? ref.watch(
            scopedRealSelectedProxyStateProvider((
              proxyName: proxy.name,
              activeOnly: activeOnly,
            )).select((state) => state.proxyName),
          )
        : proxy.name;
    return EmojiText(
      nodeName == proxy.name ? proxy.type : '${proxy.type}($nodeName)',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }
}

class _CompactFullInfoLeft extends ConsumerWidget {
  const _CompactFullInfoLeft({
    required this.proxy,
    required this.profileId,
    required this.typeStyle,
  });

  final Proxy proxy;
  final int? profileId;
  final TextStyle typeStyle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final purity = ref.watch(
      scopedProxyPurityProvider((proxyName: proxy.name, profileId: profileId)),
    );
    final summary = purity != null && purity.hasAiProbeData
        ? formatCachedPuritySummary(context, purity)
        : null;
    if (summary == null) {
      return TooltipText(text: Text(proxy.type, maxLines: 1, style: typeStyle));
    }
    final summaryStyle = AppTextStyle.caption2
        .of(context)
        .copyWith(color: context.colorScheme.onSurfaceVariant.opacity60);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: TooltipText(
            text: Text(proxy.type, maxLines: 1, style: typeStyle),
          ),
        ),
        Text(' · ', maxLines: 1, style: summaryStyle),
        HoverTooltip(
          message: context.appLocalizations.aiCachedPurityTooltip,
          child: Text(summary, maxLines: 1, style: summaryStyle),
        ),
      ],
    );
  }
}

class _DelayText extends ConsumerStatefulWidget {
  const _DelayText({
    required this.proxy,
    required this.groupName,
    required this.testUrl,
    required this.alignment,
    required this.activeOnly,
    required this.profileId,
    required this.previewProfileId,
    this.showFullInfoDelays = false,
  });

  final Proxy proxy;
  final String groupName;
  final String? testUrl;
  final Alignment alignment;
  final bool activeOnly;
  final int? profileId;
  final int? previewProfileId;
  final bool showFullInfoDelays;

  @override
  ConsumerState<_DelayText> createState() => _DelayTextState();
}

class _DelayTextState extends ConsumerState<_DelayText> {
  final FocusNode _focusNode = SkipTraversalFocusNode();
  bool _isFocused = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocusChange);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    final isFocused = _focusNode.hasPrimaryFocus;
    if (isFocused == _isFocused) {
      return;
    }
    setState(() {
      _isFocused = isFocused;
    });
  }

  void _handleTestCurrentDelay() {
    ref
        .read(proxiesActionProvider.notifier)
        .proxyDelayTest(widget.proxy, widget.testUrl, widget.previewProfileId);
  }

  Widget _withFocusRing(BuildContext context, Widget child) {
    if (!_isFocused) {
      return child;
    }
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          top: -2,
          right: -3,
          bottom: -2,
          left: -3,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: ShapeDecoration(
                shape: AppShape.xs.copyWith(
                  side: focusRingSide(context.colorScheme),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final measure = globalState.measure;
    final delay = ref.watch(
      scopedDelayProvider((
        proxyName: widget.proxy.name,
        testUrl: widget.testUrl,
        activeOnly: widget.activeOnly,
      )),
    );
    final sortType = ref.watch(
      proxyGroupPrefsProvider.select(
        (state) => state.sortFor(widget.profileId, widget.groupName),
      ),
    );
    final purity = ref.watch(
      scopedProxyPurityProvider((
        proxyName: widget.proxy.name,
        profileId: widget.profileId,
      )),
    );
    final aiDelay = purity?.aiDelayMsForSort(sortType);
    final showingAiDelay = aiDelay != null && aiDelay > 0;
    final compositeAiDelay = purity?.compositeAiMs?.round();
    final showDualDelays =
        widget.showFullInfoDelays &&
        compositeAiDelay != null &&
        compositeAiDelay > 0;
    final effectiveDelay = showingAiDelay ? aiDelay : delay;
    final phase = ref.watch(
      scopedDelayTestPhaseProvider((
        proxyName: widget.proxy.name,
        testUrl: widget.testUrl,
        activeOnly: widget.activeOnly,
      )),
    );
    final delayTooltip = _buildDelayTooltip(
      context,
      showingAiDelay: showingAiDelay,
      sortType: sortType,
      effectiveDelay: effectiveDelay,
    );
    final textHeight = measure.textHeight(AppTextStyle.caption2);
    return Actions(
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            _handleTestCurrentDelay();
            return null;
          },
        ),
      },
      child: Focus(
        focusNode: _focusNode,
        child: SizedBox(
          height: textHeight,
          child: showDualDelays
              ? _buildDualDelays(
                  context,
                  delay: delay,
                  phase: phase,
                  compositeAiDelay: compositeAiDelay,
                  purity: purity!,
                  textHeight: textHeight,
                )
              : FadeBox(
                  alignment: widget.alignment,
                  child: phase != null || effectiveDelay == null
                      ? SizedBox(
                          height: textHeight,
                          width: textHeight,
                          child: _withFocusRing(context, switch (phase) {
                            DelayTestPhase.running => ActivityIndicator(
                              size: textHeight,
                            ),
                            DelayTestPhase.queued => GlyphIcon(
                              AppGlyphs.clock,
                              size: textHeight,
                              color: context
                                  .colorScheme
                                  .onSurfaceVariant
                                  .opacity38,
                            ),
                            null => HoverTooltip(
                              message: context.appLocalizations.delayTest,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: _handleTestCurrentDelay,
                                child: GlyphIcon(
                                  AppGlyphs.bolt,
                                  size: textHeight,
                                ),
                              ),
                            ),
                          }),
                        )
                      : HoverTooltip(
                          message: delayTooltip,
                          child: GestureDetector(
                            onTap: _handleTestCurrentDelay,
                            child: _withFocusRing(
                              context,
                              Text(
                                effectiveDelay > 0
                                    ? '$effectiveDelay ms'
                                    : delayFailureText(
                                        effectiveDelay,
                                        context.appLocalizations,
                                      ),
                                maxLines: 1,
                                style: AppTextStyle.caption2
                                    .of(context, emphasized: true)
                                    .copyWith(
                                      overflow: TextOverflow.ellipsis,
                                      color: context.colorScheme.delayColor(
                                        effectiveDelay,
                                      ),
                                    ),
                              ),
                            ),
                          ),
                        ),
                ),
        ),
      ),
    );
  }

  Widget _buildDualDelays(
    BuildContext context, {
    required int? delay,
    required DelayTestPhase? phase,
    required int compositeAiDelay,
    required ProxyPurity purity,
    required double textHeight,
  }) {
    final colorScheme = context.colorScheme;
    final localizations = context.appLocalizations;
    final Widget urlTestContent;
    if (phase != null) {
      urlTestContent = SizedBox.square(
        dimension: textHeight,
        child: switch (phase) {
          DelayTestPhase.running => ActivityIndicator(size: textHeight),
          DelayTestPhase.queued => GlyphIcon(
            AppGlyphs.clock,
            size: textHeight,
            color: colorScheme.onSurfaceVariant.opacity38,
          ),
        },
      );
    } else if (delay == null) {
      urlTestContent = HoverTooltip(
        message: localizations.delayTest,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _handleTestCurrentDelay,
          child: SizedBox.square(
            dimension: textHeight,
            child: GlyphIcon(
              AppGlyphs.bolt,
              size: textHeight,
              color: colorScheme.onSurfaceVariant.opacity60,
            ),
          ),
        ),
      );
    } else {
      final urlColor = colorScheme.delayColor(delay);
      urlTestContent = HoverTooltip(
        message: delay > 0
            ? localizations.urlTestDelayTooltip(delay)
            : localizations.delayTest,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _handleTestCurrentDelay,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 2,
            children: [
              GlyphIcon(AppGlyphs.bolt, size: 11, color: urlColor),
              Text(
                delay > 0 ? '$delay' : delayFailureText(delay, localizations),
                maxLines: 1,
                style: AppTextStyle.caption2
                    .of(context, emphasized: true)
                    .toTabular
                    .copyWith(color: urlColor),
              ),
            ],
          ),
        ),
      );
    }

    final aiColor = colorScheme.delayColor(compositeAiDelay);
    final aiContent = HoverTooltip(
      message: buildCompositeAiDelayTooltip(context, compositeAiDelay, purity),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 2,
        children: [
          GlyphIcon(AppGlyphs.sparkle, size: 11, color: aiColor),
          Text(
            '${compositeAiDelay}ms',
            maxLines: 1,
            style: AppTextStyle.caption2
                .of(context, emphasized: true)
                .toTabular
                .copyWith(color: aiColor),
          ),
        ],
      ),
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [_withFocusRing(context, urlTestContent), aiContent],
    );
  }

  String _buildDelayTooltip(
    BuildContext context, {
    required bool showingAiDelay,
    required ProxiesSortType sortType,
    required int? effectiveDelay,
  }) {
    final localizations = context.appLocalizations;
    if (!showingAiDelay || effectiveDelay == null) {
      return localizations.sortDelayTooltip;
    }
    return switch (sortType) {
      ProxiesSortType.antigravityDelay => localizations.aiDelayTooltipAg(
        effectiveDelay,
      ),
      ProxiesSortType.geminiDelay => localizations.aiDelayTooltipGm(
        effectiveDelay,
      ),
      ProxiesSortType.codexDelay => localizations.aiDelayTooltipCx(
        effectiveDelay,
      ),
      ProxiesSortType.none ||
      ProxiesSortType.delay ||
      ProxiesSortType.downloadSpeed ||
      ProxiesSortType.uploadSpeed ||
      ProxiesSortType.name ||
      ProxiesSortType.purity => localizations.sortDelayTooltip,
    };
  }
}

class _PurityButton extends ConsumerWidget {
  const _PurityButton({
    required this.proxy,
    required this.alignment,
    required this.profileId,
    required this.isPreview,
  });

  final Proxy proxy;
  final Alignment alignment;
  final int? profileId;
  final bool isPreview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final size = globalState.measure.textHeight(AppTextStyle.caption2);
    final purity = ref.watch(
      scopedProxyPurityProvider((proxyName: proxy.name, profileId: profileId)),
    );
    final phase = ref.watch(
      scopedPurityTestPhaseProvider((
        proxyName: proxy.name,
        profileId: profileId,
      )),
    );
    final colorScheme = context.colorScheme;
    final localizations = context.appLocalizations;
    void runTest() => ref
        .read(proxiesActionProvider.notifier)
        .proxyPurityTest(proxy, previewProfileId: isPreview ? profileId : null);
    final Widget content;
    if (phase != null || purity == null) {
      content = SizedBox.square(
        dimension: size,
        child: switch (phase) {
          PurityTestPhase.running => ActivityIndicator(size: size),
          PurityTestPhase.queued => GlyphIcon(
            AppGlyphs.clock,
            size: size,
            color: colorScheme.onSurfaceVariant.opacity38,
          ),
          null => HoverTooltip(
            message: localizations.purityTest,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: runTest,
              child: GlyphIcon(AppGlyphs.radar, size: size),
            ),
          ),
        },
      );
    } else if (purity.hasAiProbeData) {
      content = HoverTooltip(
        message: _aiTooltip(context, purity),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => showProxyPuritySheet(
            context,
            proxy: proxy,
            profileId: profileId,
            isPreview: isPreview,
          ),
          child: AiGatewayCompactBadge(purity: purity, height: size),
        ),
      );
    } else if (purity.score case final int score) {
      final scoreColor = switch (purity.scoreLevel) {
        IpQualityLevel.good => colorScheme.success,
        IpQualityLevel.normal => colorScheme.warning,
        IpQualityLevel.risky => colorScheme.error,
      };
      content = HoverTooltip(
        message: localizations.purityDetails,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => showProxyPuritySheet(
            context,
            proxy: proxy,
            profileId: profileId,
            isPreview: isPreview,
          ),
          child: Text(
            localizations.purityScore(score),
            maxLines: 1,
            style: AppTextStyle.caption2
                .of(context, emphasized: true)
                .copyWith(color: scoreColor),
          ),
        ),
      );
    } else {
      content = HoverTooltip(
        message: localizations.purityTest,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: runTest,
          child: Text(
            localizations.purityFailed,
            maxLines: 1,
            style: AppTextStyle.caption2
                .of(context, emphasized: true)
                .copyWith(color: colorScheme.error),
          ),
        ),
      );
    }
    return SizedBox(
      height: size,
      child: FadeBox(alignment: alignment, child: content),
    );
  }

  String _aiTooltip(BuildContext context, ProxyPurity purity) {
    final localizations = context.appLocalizations;
    String item(
      String tag,
      bool usable,
      int? ms, {
      String? region,
      bool slowFiltered = false,
    }) {
      final prefix = region != null ? '$tag($region)' : tag;
      if (!usable) {
        if (slowFiltered) {
          return ms != null
              ? '$prefix: ${localizations.aiSlowFiltered} (${ms}ms)'
              : '$prefix: ${localizations.aiSlowFiltered}';
        }
        return '$prefix: ${localizations.purityUnavailable}';
      }
      return ms != null
          ? '$prefix: ${ms}ms'
          : '$prefix: ${localizations.aiAvailable}';
    }

    final summary = [
      item(
        'AG',
        purity.isAgUsable,
        purity.agDelayMs,
        slowFiltered: !purity.isAgUsable && purity.isSlowFiltered,
      ),
      item(
        'GM',
        purity.isGmUsable,
        purity.gmDelayMs,
        region: purity.normalizedGoogleRegion,
        slowFiltered:
            !purity.isGmUsable &&
            purity.isSlowFiltered &&
            purity.gmDelayMs == null,
      ),
      item(
        'CX',
        purity.isCxUsable,
        purity.cxDelayMs,
        region: purity.normalizedCxRegion,
        slowFiltered:
            !purity.isCxUsable &&
            purity.isSlowFiltered &&
            purity.cxDelayMs == null,
      ),
    ].join(' · ');
    return '$summary\n${localizations.aiCompactBadgeHint}';
  }
}

class _PurityRow extends ConsumerWidget {
  const _PurityRow({
    required this.proxy,
    required this.groupName,
    required this.testable,
    required this.profileId,
    required this.isPreview,
    this.showServiceDelays = false,
  });

  final Proxy proxy;
  final String groupName;
  final bool testable;
  final int? profileId;
  final bool isPreview;
  final bool showServiceDelays;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final height = globalState.measure.textHeight(AppTextStyle.caption2) + 4;
    if (!testable) {
      return SizedBox(height: height);
    }
    final purity = ref.watch(
      scopedProxyPurityProvider((proxyName: proxy.name, profileId: profileId)),
    );
    final phase = ref.watch(
      scopedPurityTestPhaseProvider((
        proxyName: proxy.name,
        profileId: profileId,
      )),
    );
    final previewId = isPreview ? profileId : null;
    final hasSpeedBadge =
        ref.watch(
          scopedProxySpeedPhaseProvider((
            profileId: profileId,
            proxyName: proxy.name,
          )).select((phase) => phase != null),
        ) ||
        ref.watch(
          scopedProxySpeedResultProvider((
            profileId: profileId,
            proxyName: proxy.name,
          )).select((result) => result != null),
        );
    Widget withSpeed(Widget leading) {
      if (!hasSpeedBadge) {
        return leading;
      }
      return Row(
        spacing: 4,
        children: [
          Expanded(child: leading),
          ProxySpeedBadge(
            proxy: proxy,
            groupName: groupName,
            profileId: profileId,
            previewProfileId: previewId,
            onTapResult: () => showProxyPuritySheet(
              context,
              proxy: proxy,
              groupName: groupName,
              profileId: profileId,
              isPreview: isPreview,
            ),
          ),
        ],
      );
    }

    final colorScheme = context.colorScheme;
    final localizations = context.appLocalizations;

    if (phase != null) {
      return SizedBox(
        height: height,
        child: withSpeed(
          Row(
            spacing: 6,
            children: [
              if (phase == PurityTestPhase.running)
                ActivityIndicator(size: height - 4)
              else
                GlyphIcon(
                  AppGlyphs.clock,
                  size: height - 4,
                  color: colorScheme.onSurfaceVariant.opacity38,
                ),
              Expanded(
                child: Text(
                  phase == PurityTestPhase.running
                      ? localizations.purityTesting
                      : localizations.purityQueued,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.caption2
                      .of(context)
                      .copyWith(color: colorScheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (purity == null) {
      return SizedBox(
        height: height,
        child: withSpeed(
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              ref
                  .read(proxiesActionProvider.notifier)
                  .proxyPurityTest(proxy, previewProfileId: previewId);
            },
            child: Row(
              spacing: 4,
              children: [
                GlyphIcon(
                  AppGlyphs.radar,
                  size: height - 4,
                  color: colorScheme.onSurfaceVariant.opacity60,
                ),
                Expanded(
                  child: Text(
                    localizations.purityNotTested,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.caption2
                        .of(context)
                        .copyWith(
                          color: colorScheme.onSurfaceVariant.opacity60,
                        ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (purity.hasAiProbeData) {
      final cachedSummary = showServiceDelays
          ? null
          : formatCachedPuritySummary(context, purity);
      return SizedBox(
        height: height,
        child: withSpeed(
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => showProxyPuritySheet(
              context,
              proxy: proxy,
              groupName: groupName,
              profileId: profileId,
              isPreview: isPreview,
            ),
            child: AiGatewayPillsRow(
              purity: purity,
              showServiceDelays: showServiceDelays,
              scaleDown: showServiceDelays,
              trailing: cachedSummary != null
                  ? Expanded(
                      child: HoverTooltip(
                        message: localizations.aiCachedPurityTooltip,
                        child: Text(
                          cachedSummary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyle.caption2
                              .of(context)
                              .copyWith(
                                color: colorScheme.onSurfaceVariant.opacity60,
                              ),
                        ),
                      ),
                    )
                  : null,
            ),
          ),
        ),
      );
    }

    final score = purity.score;
    if (score == null) {
      return SizedBox(
        height: height,
        child: withSpeed(
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              ref
                  .read(proxiesActionProvider.notifier)
                  .proxyPurityTest(proxy, previewProfileId: previewId);
            },
            child: Row(
              spacing: 6,
              children: [
                PurityTag(
                  label: localizations.purityFailed,
                  background: colorScheme.errorContainer,
                  foreground: colorScheme.onErrorContainer,
                ),
              ],
            ),
          ),
        ),
      );
    }

    final (scoreBg, scoreFg) = purityScoreColors(
      colorScheme,
      purity.scoreLevel,
    );
    final ipType = purity.ipQuality?.type;
    final (typeBg, typeFg) = purityIpTypeColors(context, ipType);
    final statusTag = buildPrimaryPurityStatusTag(context, purity);
    final summaryText = _providerSummary(purity);

    final tagsRow = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        PurityTag(
          label: localizations.purityScore(score),
          background: scoreBg,
          foreground: scoreFg,
        ),
        if (ipType != null)
          PurityTag(
            label: ipType.label(context),
            background: typeBg,
            foreground: typeFg,
          ),
        statusTag,
      ],
    );

    return SizedBox(
      height: height,
      child: withSpeed(
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => showProxyPuritySheet(
            context,
            proxy: proxy,
            groupName: groupName,
            profileId: profileId,
            isPreview: isPreview,
          ),
          child: hasSpeedBadge || summaryText == null
              ? Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: tagsRow,
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) => Row(
                    spacing: 4,
                    children: [
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: (constraints.maxWidth - 4).clamp(
                            0.0,
                            double.infinity,
                          ),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: tagsRow,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          summaryText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyle.caption2
                              .of(context)
                              .copyWith(color: colorScheme.onSurfaceVariant),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  String? _providerSummary(ProxyPurity purity) {
    final country = purity.effectiveCountryCode;
    final googleRegion = purity.normalizedGoogleRegion;
    final regionPart = switch ((country, googleRegion)) {
      (final String c, final String g) when c != g => '$c→$g',
      (final String c, _) => c,
      (null, final String g) => g,
      (null, null) => null,
    };
    final provider = purity.shortProvider;
    final parts = [?regionPart, ?provider];
    return parts.isEmpty ? null : parts.join(' · ');
  }
}
