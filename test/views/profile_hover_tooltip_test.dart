import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/profiles/hover_tooltip.dart';
import 'package:fl_clash/views/proxies/profiles_strip.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/host_scaffold.dart';
import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

void main() {
  testWidgets('shows hover text on card hover and hides over inner buttons', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final profile = Profile.normal(
      label: '测试机场',
      url: 'https://example.com/sub',
    ).copyWith(hoverText: '主力节点，晚高峰较稳');

    final container = ProviderContainer(
      overrides: [
        profilesProvider.overrideWith(() => TestProfiles([profile])),
        currentProfileIdProvider.overrideWithBuild((_, _) => profile.id),
      ],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    container
        .read(viewSizeProvider.notifier)
        .update((_) => const Size(900, 600));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(child: HostScaffold(body: ProfilesStrip())),
      ),
    );
    await tester.pump();

    expect(find.text('主力节点，晚高峰较稳'), findsNothing);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);

    // Hover over the card title area -> shows hover note after delay.
    await mouse.moveTo(tester.getCenter(find.text('测试机场')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('主力节点，晚高峰较稳'), findsOneWidget);

    // Move onto the inner AI 分流 button -> suspends the card hover note.
    final aiButton = find.byKey(
      ValueKey('profile_ai_dual_track_${profile.id}'),
    );
    await mouse.moveTo(tester.getCenter(aiButton));
    await tester.pump();
    expect(find.text('主力节点，晚高峰较稳'), findsNothing);

    // Move back to the card title -> shows hover note again.
    await mouse.moveTo(tester.getCenter(find.text('测试机场')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('主力节点，晚高峰较稳'), findsOneWidget);

    // Move outside the card -> hides hover note.
    await mouse.moveTo(const Offset(850, 550));
    await tester.pump();
    expect(find.text('主力节点，晚高峰较稳'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('blank hover text adds no hover overlay', (tester) async {
    await tester.pumpWidget(
      const TestApp(
        child: HostScaffold(
          body: Center(
            child: ProfileHoverTooltip(
              message: '   ',
              child: SizedBox(width: 120, height: 60),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(OverlayPortal), findsNothing);
  });
}
