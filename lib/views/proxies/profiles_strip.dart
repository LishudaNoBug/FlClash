import 'dart:async';
import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/profiles.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _stripCardGap = 8.0;
const _stripMinCardWidth = 156.0;

class ProxiesScope extends InheritedWidget {
  const ProxiesScope({
    super.key,
    required this.activeOnly,
    required super.child,
  });

  final bool activeOnly;

  static bool isActiveOnly(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<ProxiesScope>()
            ?.activeOnly ??
        false;
  }

  @override
  bool updateShouldNotify(ProxiesScope oldWidget) =>
      activeOnly != oldWidget.activeOnly;
}

class ProfilesStrip extends ConsumerWidget {
  const ProfilesStrip({
    super.key,
    this.padding = const EdgeInsets.fromLTRB(16, 0, 16, 8),
  });

  final EdgeInsetsGeometry padding;

  int _columnsFor(double availableWidth) {
    if (availableWidth <= 0) {
      return 2;
    }
    return math.max(
      1,
      ((availableWidth + _stripCardGap) / (_stripMinCardWidth + _stripCardGap))
          .floor(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profilesState = ref.watch(profilesStateProvider);
    final profiles = profilesState.profiles;
    if (profiles.isEmpty) {
      return const SizedBox.shrink();
    }
    final activeProfileId = profilesState.currentProfileId;
    final viewedProfileId = ref.watch(effectiveViewedProfileIdProvider);
    final isPreviewing = ref.watch(isPreviewingInactiveProfileProvider);
    final activeOnly = ProxiesScope.isActiveOnly(context);

    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          WidthBuilder(
            builder: (_, maxWidth) {
              final columns = _columnsFor(maxWidth);
              final cardWidth =
                  (maxWidth - _stripCardGap * (columns - 1)) / columns;
              return Wrap(
                spacing: _stripCardGap,
                runSpacing: _stripCardGap,
                children: [
                  for (final profile in profiles)
                    SizedBox(
                      width: cardWidth,
                      child: _StripProfileCard(
                        key: ValueKey('strip_profile_${profile.id}'),
                        profile: profile,
                        isSelected: profile.id == activeProfileId,
                        isViewing: profile.id == viewedProfileId,
                        onSelect: () {
                          ref
                              .read(viewedProfileIdProvider.notifier)
                              .select(profile.id);
                        },
                        onActivate: () {
                          ref
                              .read(profilePreviewProvider.notifier)
                              .activateProfile(profile.id);
                        },
                      ),
                    ),
                ],
              );
            },
          ),
          if (isPreviewing) ...[
            const SizedBox(height: 8),
            const ProfilePreviewBanner(),
          ] else if (!activeOnly)
            const ProxyTakeoverNotice(padding: EdgeInsets.only(top: 8)),
        ],
      ),
    );
  }
}

class _StripProfileCard extends ConsumerWidget {
  const _StripProfileCard({
    super.key,
    required this.profile,
    required this.isSelected,
    required this.isViewing,
    required this.onSelect,
    required this.onActivate,
  });

  final Profile profile;
  final bool isSelected;
  final bool isViewing;
  final VoidCallback onSelect;
  final VoidCallback onActivate;

  SubscriptionInfo? get _subscriptionInfo =>
      profile.type == ProfileType.url ? profile.subscriptionInfo : null;

  String _subtitle(BuildContext context) {
    final info = _subscriptionInfo;
    if (info != null && info.usage != null) {
      final used = info.upload + info.download;
      return '${used.traffic.show} / ${info.total.traffic.show}';
    }
    final appLocalizations = context.appLocalizations;
    return switch (profile.type) {
      ProfileType.url => appLocalizations.remote,
      ProfileType.file => appLocalizations.local,
      ProfileType.custom => appLocalizations.custom,
    };
  }

  Widget _buildMetaRow(BuildContext context, {required bool isUpdating}) {
    final colorScheme = context.colorScheme;
    final expire = _subscriptionInfo?.expireDate;
    final captionStyle = AppTextStyle.caption2
        .of(context)
        .copyWith(color: colorScheme.onSurfaceVariant);

    if (profile.type == ProfileType.custom) {
      return SizedBox(
        height: 16,
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: ProfileGroupsCountChip(profileId: profile.id),
        ),
      );
    }

    final showInlineUpdating = isUpdating && profile.type != ProfileType.url;
    final updateWidget = showInlineUpdating
        ? const ActivityIndicator(key: ValueKey('updating'), size: 13)
        : LastUpdateTimeText(
            key: const ValueKey('lastUpdate'),
            lastUpdateDate: profile.lastUpdateDate,
            style: captionStyle,
            compact: true,
          );

    if (expire == null) {
      return SizedBox(
        height: 16,
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: updateWidget,
        ),
      );
    }

    final expireColor = expire.isBeforeNow
        ? colorScheme.error
        : colorScheme.primary;
    return SizedBox(
      height: 16,
      child: Row(
        spacing: 4,
        children: [
          SuspendProfileHoverTooltip(
            child: Tooltip(
              message: context.appLocalizations.expireTime,
              child: Text(
                expire.show,
                maxLines: 1,
                style: AppTextStyle.caption2
                    .of(context, emphasized: true)
                    .copyWith(color: expireColor),
              ),
            ),
          ),
          Text('·', maxLines: 1, style: captionStyle),
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: updateWidget,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isUpdating = ref.watch(isUpdatingProvider(profile.updatingKey));
    final aiEnabled = ref.watch(profileAiDualTrackEnabledProvider(profile.id));
    final colorScheme = context.colorScheme;
    final appLocalizations = context.appLocalizations;

    final menuHelper = ProfileItem(
      profile: profile,
      groupValue: isSelected ? profile.id : null,
      onChanged: (_) => onSelect(),
      isViewing: isViewing,
      onActivate: onActivate,
    );

    final card = Card(
      enterActionsOnRight: true,
      radius: AppCorner.lg,
      isSelected: isSelected,
      onPressed: onSelect,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              spacing: 6,
              children: [
                Expanded(
                  child: EmojiText(
                    profile.realLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.subheadline.of(
                      context,
                      emphasized: true,
                    ),
                  ),
                ),
                SuspendProfileHoverTooltip(
                  child: ProfileActivateButton(
                    size: 20,
                    isActive: isSelected,
                    tooltip: isSelected
                        ? appLocalizations.profileActive
                        : appLocalizations.activateProfile,
                    onPressed: isSelected ? null : onActivate,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              _subtitle(context),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 3),
            _buildMetaRow(context, isUpdating: isUpdating),
            const SizedBox(height: 8),
            Row(
              spacing: 4,
              children: [
                SuspendProfileHoverTooltip(
                  child: _ProfileAiDualTrackSwitch(
                    profileId: profile.id,
                    enabled: aiEnabled,
                  ),
                ),
                Expanded(
                  child: isViewing && !isSelected
                      ? Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: DecoratedBox(
                            decoration: ShapeDecoration(
                              color: colorScheme.primary.withValues(
                                alpha: 0.12,
                              ),
                              shape: AppShape.sm,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 2,
                              ),
                              child: Text(
                                appLocalizations.profileViewing,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyle.caption2
                                    .of(context, emphasized: true)
                                    .copyWith(color: colorScheme.primary),
                              ),
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                if (profile.type == ProfileType.url)
                  SuspendProfileHoverTooltip(
                    child: _ProfileUpdateButton(
                      profile: profile,
                      isUpdating: isUpdating,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );

    final decoratedCard = isViewing
        ? DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: ShapeDecoration(
              shape: AppShape.lg.copyWith(
                side: BorderSide(color: colorScheme.primary, width: 1.5),
              ),
            ),
            child: card,
          )
        : card;

    return ContextMenuRegion(
      menuItems: isUpdating
          ? null
          : menuHelper.buildMenuItems(context, ref, isSelected: isSelected),
      child: ProfileHoverTooltip(
        message: profile.hoverText,
        child: decoratedCard,
      ),
    );
  }
}

class _ProfileAiDualTrackSwitch extends ConsumerWidget {
  const _ProfileAiDualTrackSwitch({
    required this.profileId,
    required this.enabled,
  });

  final int profileId;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final fill = enabled
        ? colorScheme.primary
        : context.raisedSurfaceLevel.colorOf(colorScheme);
    final foreground = enabled
        ? colorScheme.onPrimary
        : colorScheme.onSurfaceVariant;

    return HoverTooltip(
      message: appLocalizations.aiDualTrackProfileTooltip(enabled),
      child: PressSurface(
        key: ValueKey('profile_ai_dual_track_$profileId'),
        fill: fill,
        foreground: foreground,
        shape: AppShape.full,
        minimum: const BoxConstraints(minHeight: 24),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        onPressed: () {
          unawaited(
            ref
                .read(aiRoutingProvider.notifier)
                .setEnabledForProfile(profileId, !enabled),
          );
        },
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            GlyphIcon(
              AppGlyphs.bolt,
              size: 12,
              fill: enabled ? 1 : 0,
              color: foreground,
            ),
            Text(
              appLocalizations.aiDualTrackShort,
              maxLines: 1,
              style: AppTextStyle.caption2
                  .of(context, emphasized: true)
                  .copyWith(color: foreground),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileUpdateButton extends ConsumerWidget {
  const _ProfileUpdateButton({required this.profile, required this.isUpdating});

  final Profile profile;
  final bool isUpdating;

  Future<void> _updateProfile(WidgetRef ref) async {
    if (profile.type != ProfileType.url ||
        ref.read(isUpdatingProvider(profile.updatingKey))) {
      return;
    }
    await globalState.safeRun(
      () => ref
          .read(profilesActionProvider.notifier)
          .updateProfile(profile, showLoading: true),
      silence: false,
      title: profile.realLabel,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final fill = context.raisedSurfaceLevel.colorOf(colorScheme);
    final foreground = colorScheme.onSurfaceVariant;
    final buttonKey = ValueKey('profile_update_${profile.id}');

    return HoverTooltip(
      message: appLocalizations.updateProfile,
      child: Semantics(
        button: !isUpdating,
        label: appLocalizations.updateProfile,
        child: isUpdating
            ? GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {},
                child: DecoratedBox(
                  key: buttonKey,
                  decoration: ShapeDecoration(
                    color: fill,
                    shape: AppShape.full,
                  ),
                  child: const SizedBox.square(
                    dimension: 24,
                    child: Center(
                      child: ActivityIndicator(
                        key: ValueKey('updating'),
                        size: 13,
                      ),
                    ),
                  ),
                ),
              )
            : PressSurface(
                key: buttonKey,
                fill: fill,
                foreground: foreground,
                shape: AppShape.full,
                minimum: const BoxConstraints.tightFor(width: 24, height: 24),
                onPressed: () {
                  unawaited(_updateProfile(ref));
                },
                child: Center(
                  child: GlyphIcon(AppGlyphs.sync, size: 13, color: foreground),
                ),
              ),
      ),
    );
  }
}

class ProfilePreviewBanner extends ConsumerWidget {
  const ProfilePreviewBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final viewedProfile = ref.watch(viewedProfileProvider);
    if (viewedProfile == null) {
      return const SizedBox.shrink();
    }
    final activeProfile = ref.watch(currentProfileProvider);
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final surfaceLevel = context.raisedSurfaceLevel;
    final message = activeProfile != null
        ? appLocalizations.previewingProfileBanner(
            viewedProfile.realLabel,
            activeProfile.realLabel,
          )
        : appLocalizations.previewingProfileOnlyBanner(viewedProfile.realLabel);

    return DecoratedBox(
      decoration: ShapeDecoration(
        color: surfaceLevel.colorOf(colorScheme),
        shape: AppShape.xl.copyWith(
          side: BorderSide(
            color: colorScheme.primary.withValues(alpha: 0.35),
            width: 1,
          ),
        ),
      ),
      child: SurfaceScope(
        level: surfaceLevel,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            spacing: 10,
            children: [
              GlyphIcon(AppGlyphs.eye, size: 18, color: colorScheme.primary),
              Expanded(
                child: EmojiText(
                  message,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.footnote
                      .of(context, emphasized: true)
                      .copyWith(color: colorScheme.onSurface),
                ),
              ),
              Flexible(
                flex: 0,
                child: TonalButton(
                  size: TonalButtonSize.compact,
                  glyph: AppGlyphs.checkCircle,
                  label: appLocalizations.activateProfile,
                  onPressed: () {
                    ref
                        .read(profilePreviewProvider.notifier)
                        .activateProfile(viewedProfile.id);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
