import 'dart:async';
import 'dart:math' as math;

import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';

/// Shows a profile's hover note when a pointer rests on the card, staying out
/// of the way of touch long-presses and any inner control's own tooltip.
class ProfileHoverTooltip extends StatefulWidget {
  const ProfileHoverTooltip({
    super.key,
    required this.message,
    required this.child,
    this.waitDuration = const Duration(milliseconds: 220),
  });

  final String message;
  final Widget child;
  final Duration waitDuration;

  @override
  State<ProfileHoverTooltip> createState() => _ProfileHoverTooltipState();
}

class _ProfileHoverTooltipState extends State<ProfileHoverTooltip> {
  final _overlayController = OverlayPortalController();
  bool _hovered = false;
  int _suppressedDepth = 0;
  Timer? _showTimer;

  String get _trimmedMessage => widget.message.trim();

  @override
  void didUpdateWidget(ProfileHoverTooltip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_trimmedMessage.isEmpty) {
      _hide();
    }
  }

  @override
  void dispose() {
    _showTimer?.cancel();
    super.dispose();
  }

  void _scheduleShow() {
    _showTimer?.cancel();
    if (!_hovered || _suppressedDepth > 0 || _trimmedMessage.isEmpty) {
      _hide();
      return;
    }
    _showTimer = Timer(widget.waitDuration, () {
      if (!mounted ||
          !_hovered ||
          _suppressedDepth > 0 ||
          _trimmedMessage.isEmpty) {
        return;
      }
      if (!_overlayController.isShowing) {
        _overlayController.show();
      }
    });
  }

  void _hide() {
    _showTimer?.cancel();
    _showTimer = null;
    if (_overlayController.isShowing) {
      _overlayController.hide();
    }
  }

  void _handleChildHoverChanged(bool hovering) {
    _suppressedDepth = math.max(0, _suppressedDepth + (hovering ? 1 : -1));
    if (_suppressedDepth > 0) {
      _hide();
    } else if (_hovered) {
      _scheduleShow();
    }
  }

  Widget _buildOverlay(BuildContext context) {
    final trimmed = _trimmedMessage;
    if (trimmed.isEmpty) {
      return const SizedBox.shrink();
    }
    final box = this.context.findRenderObject() as RenderBox?;
    final overlay = Overlay.maybeOf(context);
    final overlayBox = overlay?.context.findRenderObject() as RenderBox?;
    if (box == null ||
        !box.attached ||
        !box.hasSize ||
        overlayBox == null ||
        !overlayBox.attached ||
        !overlayBox.hasSize) {
      return const SizedBox.shrink();
    }
    final target = box.localToGlobal(
      box.size.center(Offset.zero),
      ancestor: overlayBox,
    );
    final dark = Theme.brightnessOf(context) == Brightness.dark;
    final style = AppTextStyle.footnote
        .of(context)
        .copyWith(color: dark ? Colors.black : Colors.white);

    return IgnorePointer(
      child: CustomSingleChildLayout(
        delegate: _HoverNotePositionDelegate(
          target: target,
          verticalOffset: box.size.height / 2 + 6,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: DecoratedBox(
            decoration: ShapeDecoration(
              shape: AppShape.sm,
              color: dark ? const Color(0xE6FFFFFF) : const Color(0xE6616161),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: DefaultTextStyle(
                style: style,
                child: Text(trimmed, style: style),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final trimmed = _trimmedMessage;
    if (trimmed.isEmpty) {
      return widget.child;
    }
    return OverlayPortal(
      controller: _overlayController,
      overlayChildBuilder: _buildOverlay,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => _hide(),
        onPointerSignal: (_) => _hide(),
        child: MouseRegion(
          onEnter: (_) {
            _hovered = true;
            _scheduleShow();
          },
          onExit: (_) {
            _hovered = false;
            _hide();
          },
          child: Semantics(
            tooltip: trimmed,
            child: _ProfileHoverTooltipScope(
              onChildHoverChanged: _handleChildHoverChanged,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Suspends an enclosing [ProfileHoverTooltip] while the pointer hovers [child]
/// so inner buttons with their own tooltips never stack two bubbles at once.
class SuspendProfileHoverTooltip extends StatefulWidget {
  const SuspendProfileHoverTooltip({super.key, required this.child});

  final Widget child;

  @override
  State<SuspendProfileHoverTooltip> createState() =>
      _SuspendProfileHoverTooltipState();
}

class _SuspendProfileHoverTooltipState
    extends State<SuspendProfileHoverTooltip> {
  ValueChanged<bool>? _notify;
  bool _hovered = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = _ProfileHoverTooltipScope.maybeOf(context);
    if (next == _notify) {
      return;
    }
    if (_hovered) {
      _notify?.call(false);
      next?.call(true);
    }
    _notify = next;
  }

  @override
  void dispose() {
    if (_hovered) {
      _notify?.call(false);
      _hovered = false;
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) {
        if (_hovered) return;
        _hovered = true;
        _notify?.call(true);
      },
      onExit: (_) {
        if (!_hovered) return;
        _hovered = false;
        _notify?.call(false);
      },
      child: widget.child,
    );
  }
}

class _ProfileHoverTooltipScope extends InheritedWidget {
  const _ProfileHoverTooltipScope({
    required this.onChildHoverChanged,
    required super.child,
  });

  final ValueChanged<bool> onChildHoverChanged;

  static ValueChanged<bool>? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_ProfileHoverTooltipScope>()
        ?.onChildHoverChanged;
  }

  @override
  bool updateShouldNotify(_ProfileHoverTooltipScope oldWidget) =>
      onChildHoverChanged != oldWidget.onChildHoverChanged;
}

class _HoverNotePositionDelegate extends SingleChildLayoutDelegate {
  const _HoverNotePositionDelegate({
    required this.target,
    required this.verticalOffset,
  });

  final Offset target;
  final double verticalOffset;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    return positionDependentBox(
      size: size,
      childSize: childSize,
      target: target,
      verticalOffset: verticalOffset,
      preferBelow: true,
    );
  }

  @override
  bool shouldRelayout(_HoverNotePositionDelegate oldDelegate) {
    return target != oldDelegate.target ||
        verticalOffset != oldDelegate.verticalOffset;
  }
}
