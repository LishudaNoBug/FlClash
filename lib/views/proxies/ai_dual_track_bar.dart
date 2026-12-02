import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:fl_clash/views/proxies/profiles_strip.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shows an in-app AI node switch confirmation banner on platforms without
/// native desktop confirmation popups (e.g. Android). Collapses to zero height
/// whenever no suggestion is pending.
class AiDualTrackTopSection extends ConsumerWidget {
  const AiDualTrackTopSection({
    super.key,
    this.onlyGroupName,
    this.padding = const EdgeInsets.fromLTRB(16, 0, 16, 8),
  });

  final String? onlyGroupName;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeOnly = ProxiesScope.isActiveOnly(context);
    final isPreview = ref.watch(scopedIsPreviewProvider(activeOnly));
    if (activeOnly || isPreview) {
      return const SizedBox.shrink();
    }
    final pendingSuggestion = ref.watch(
      aiRoutingProvider.select((state) => state.pendingSuggestion),
    );
    final showBanner =
        pendingSuggestion != null && pendingSuggestion.showInAppBanner;
    if (!showBanner) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: padding,
      child: AiSwitchSuggestionBanner(suggestion: pendingSuggestion),
    );
  }
}

class AiSwitchSuggestionBanner extends ConsumerWidget {
  const AiSwitchSuggestionBanner({super.key, required this.suggestion});

  final AiSwitchSuggestion suggestion;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final isUrgent = suggestion.severity == AiSwitchSeverity.unavailable;
    final accent = isUrgent ? colorScheme.error : colorScheme.primary;
    final surfaceLevel = context.raisedSurfaceLevel;

    return DecoratedBox(
      key: ValueKey('ai_switch_banner_${suggestion.id}'),
      decoration: ShapeDecoration(
        color: surfaceLevel.colorOf(colorScheme),
        shape: AppShape.xl,
      ),
      child: SurfaceScope(
        level: surfaceLevel,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  GlyphIcon(AppGlyphs.bolt, size: 16, fill: 1, color: accent),
                  Flexible(
                    child: EmojiText(
                      l.aiSwitchSuggestionBannerText(
                        suggestion.groupName,
                        suggestion.currentProxyName,
                        suggestion.suggestedProxyName,
                        suggestion.suggestedDelayMs,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.footnote
                          .of(context, emphasized: true)
                          .copyWith(color: colorScheme.onSurface),
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  TonalButton(
                    key: const ValueKey('ai_switch_banner_stay'),
                    size: TonalButtonSize.bar,
                    label: l.aiSwitchStay,
                    onPressed: () {
                      ref
                          .read(aiRoutingProvider.notifier)
                          .dismissSuggestion(suggestion.id);
                    },
                  ),
                  FilledButton(
                    key: const ValueKey('ai_switch_banner_switch'),
                    onPressed: () {
                      unawaited(
                        ref
                            .read(aiRoutingProvider.notifier)
                            .acceptSuggestion(suggestion.id),
                      );
                    },
                    child: Text(
                      l.aiSwitchNow,
                      style: AppTextStyle.footnote
                          .of(context, emphasized: true)
                          .copyWith(color: colorScheme.onPrimary),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
