import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

class LiquidActionItem {
  const LiquidActionItem({
    required this.id,
    required this.label,
    required this.icon,
    this.selected = false,
    this.disabled = false,
    this.onSelect,
  });

  final String id;
  final String label;
  final IconData icon;
  final bool selected;
  final bool disabled;
  final VoidCallback? onSelect;
}

/// Native Flutter adaptation of @beui/liquid-action-menu.
///
/// - **Desktop (`>= 768px`)**: Clicking the centered trigger blooms the liquid
///   category pills sideways to the left and right on the same horizontal band
///   (never covering the product cards below).
/// - **Mobile (`< 768px`)**: Clicking the centered oval trigger blooms the
///   category drops radially *around* the trigger button.
class LiquidActionMenu extends StatefulWidget {
  const LiquidActionMenu({
    super.key,
    required this.items,
    required this.activeLabel,
    required this.activeIcon,
    this.closeOnSelect = true,
    this.triggerKey,
  });

  final List<LiquidActionItem> items;
  final String activeLabel;
  final IconData activeIcon;
  final bool closeOnSelect;
  final Key? triggerKey;

  @override
  State<LiquidActionMenu> createState() => _LiquidActionMenuState();
}

class _LiquidActionMenuState extends State<LiquidActionMenu>
    with SingleTickerProviderStateMixin {
  final OverlayPortalController _overlayController = OverlayPortalController();
  final LayerLink _layerLink = LayerLink();
  final FocusNode _triggerFocusNode = FocusNode();
  final Object _tapRegionGroupId = Object();

  late final AnimationController _controller;
  ScrollPosition? _scrollPosition;
  bool _isOpen = false;
  String? _lastPickedId;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
      reverseDuration: const Duration(milliseconds: 220),
    );
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.dismissed &&
          _overlayController.isShowing &&
          !_isOpen) {
        _overlayController.hide();
        _lastPickedId = null;
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextPosition = Scrollable.maybeOf(context)?.position;
    if (nextPosition != _scrollPosition) {
      _scrollPosition?.removeListener(_onParentScroll);
      _scrollPosition = nextPosition;
      _scrollPosition?.addListener(_onParentScroll);
    }
  }

  void _onParentScroll() {
    if (!_isOpen || !mounted) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final top = box.localToGlobal(Offset.zero).dy;
    final bottom = top + box.size.height;
    final viewportHeight = MediaQuery.sizeOf(context).height;
    final topSafeEdge = MediaQuery.paddingOf(context).top + 70 + 88;
    // Automatically melt closed if the radial menu reaches the AppBar or leaves
    // the visible viewport while scrolling.
    if (top < topSafeEdge || bottom > viewportHeight - 40) {
      _close();
    }
  }

  @override
  void dispose() {
    _scrollPosition?.removeListener(_onParentScroll);
    _controller.dispose();
    _triggerFocusNode.dispose();
    super.dispose();
  }

  void _toggle() {
    if (_isOpen) {
      _close();
    } else {
      _open();
    }
  }

  void _open() {
    if (_isOpen) return;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final isDesktop = MediaQuery.sizeOf(context).width >= 768;
    setState(() => _isOpen = true);
    if (!isDesktop && !_overlayController.isShowing) {
      _overlayController.show();
    }
    if (reduceMotion) {
      _controller.value = 1.0;
    } else {
      _controller.forward();
    }
  }

  void _close({bool restoreFocus = false}) {
    if (!_isOpen) return;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    setState(() => _isOpen = false);
    if (reduceMotion) {
      _controller.value = 0.0;
      if (_overlayController.isShowing) {
        _overlayController.hide();
      }
      _lastPickedId = null;
    } else {
      _controller.reverse();
    }
    if (restoreFocus && mounted) {
      _triggerFocusNode.requestFocus();
    }
  }

  void _handleSelect(LiquidActionItem item) {
    if (item.disabled) return;
    _lastPickedId = item.id;
    item.onSelect?.call();
    if (widget.closeOnSelect) {
      _close(restoreFocus: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final isDesktop = viewportWidth >= 768;

    if (isDesktop) {
      return _buildDesktopInlineLiquidMenu(reduceMotion: reduceMotion);
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            _close(restoreFocus: true),
      },
      child: TapRegion(
        groupId: _tapRegionGroupId,
        onTapOutside: (_) => _close(),
        child: CompositedTransformTarget(
          link: _layerLink,
          child: OverlayPortal(
            controller: _overlayController,
            overlayChildBuilder: (overlayContext) => _buildMobileRadialOverlay(
              overlayContext,
              viewportWidth: viewportWidth,
              reduceMotion: reduceMotion,
            ),
            child: Opacity(
              opacity: _isOpen ? 0.0 : 1.0,
              child: IgnorePointer(
                ignoring: _isOpen,
                child: Semantics(
                  button: true,
                  expanded: _isOpen,
                  label: 'Filter treats: ${widget.activeLabel}',
                  child: _LiquidTriggerButton(
                    key: widget.triggerKey,
                    focusNode: _triggerFocusNode,
                    isOpen: _isOpen,
                    reduceMotion: reduceMotion,
                    icon: widget.activeIcon,
                    label: widget.activeLabel,
                    onPressed: _toggle,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Desktop: inline sideways liquid bloom — zero double trigger, zero clipping,
  /// zero overlap over product cards below.
  Widget _buildDesktopInlineLiquidMenu({required bool reduceMotion}) {
    final items = widget.items;
    final mid = (items.length - 1) / 2.0;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            _close(restoreFocus: true),
      },
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            if (_controller.isDismissed && !_isOpen) {
              return Semantics(
                button: true,
                expanded: false,
                label: 'Filter treats: ${widget.activeLabel}',
                child: _LiquidTriggerButton(
                  key: widget.triggerKey,
                  focusNode: _triggerFocusNode,
                  isOpen: false,
                  reduceMotion: reduceMotion,
                  icon: widget.activeIcon,
                  label: widget.activeLabel,
                  onPressed: _open,
                ),
              );
            }

            return Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < items.length; i++)
                  _buildSidewaysPill(
                    item: items[i],
                    distanceFromCenter: (i - mid).abs() + 1,
                    maxDistance: math.max(mid + 1, 1.0),
                    direction: i < mid ? -1 : 1,
                    reduceMotion: reduceMotion,
                  ),
                IconButton.filled(
                  tooltip: 'Close categories',
                  onPressed: () => _close(restoreFocus: true),
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.accentDark,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(44, 44),
                  ),
                  icon: const Icon(Icons.close_rounded, size: 18),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildSidewaysPill({
    required LiquidActionItem item,
    required double distanceFromCenter,
    required double maxDistance,
    required int direction,
    required bool reduceMotion,
  }) {
    if (reduceMotion) {
      return Opacity(
        opacity: _controller.value.clamp(0.0, 1.0),
        child: _LiquidActionPill(
          item: item,
          reduceMotion: true,
          onTap: () => _handleSelect(item),
        ),
      );
    }

    final t = _controller.value;
    final isClosing = _controller.status == AnimationStatus.reverse;
    final norm = (distanceFromCenter - 1) / math.max(maxDistance, 1.0);
    // Outermost drops leave first on open; nearest melt back first on close.
    final slot = isClosing
        ? (item.id == _lastPickedId ? 1.0 : norm * 0.75)
        : (1.0 - norm);
    final start = slot * 0.28;
    final end = (start + 0.72).clamp(0.0, 1.0);
    final progress = ((t - start) / (end - start)).clamp(0.0, 1.0);

    final travel = Curves.easeOutBack.transform(progress);
    final opacity = Curves.easeOut.transform((progress * 1.5).clamp(0.0, 1.0));
    final midFlight = (progress * (1.0 - progress)) * 4.0;

    final startDx = -direction * (24.0 + distanceFromCenter * 18.0);
    final currentDx = startDx * (1.0 - travel);
    final scaleX = (0.55 + (0.45 * travel) + (0.14 * midFlight)).clamp(0.45, 1.15);
    final scaleY = (0.72 + (0.28 * travel)).clamp(0.65, 1.04);

    return Opacity(
      opacity: opacity,
      child: Transform.translate(
        offset: Offset(currentDx, 0),
        child: Transform(
          alignment: direction < 0 ? Alignment.centerRight : Alignment.centerLeft,
          transform: Matrix4.diagonal3Values(scaleX, scaleY, 1.0),
          child: _LiquidActionPill(
            item: item,
            reduceMotion: false,
            onTap: () => _handleSelect(item),
          ),
        ),
      ),
    );
  }

  /// Mobile: radial elliptical orbit centered directly around the oval trigger.
  Widget _buildMobileRadialOverlay(
    BuildContext context, {
    required double viewportWidth,
    required bool reduceMotion,
  }) {
    final count = widget.items.length;
    final nodeWidth = viewportWidth < 360 ? 80.0 : 88.0;
    const nodeHeight = 64.0;
    final radiusX = ((viewportWidth - nodeWidth - 20) / 2).clamp(86.0, 134.0);
    const radiusY = 92.0;
    final boxWidth = (radiusX * 2) + nodeWidth;
    const boxHeight = (radiusY * 2) + nodeHeight;
    final centerX = boxWidth / 2;
    const centerY = boxHeight / 2;

    return Stack(
      children: [
        // Non-blocking scrim (IgnorePointer so vertical scrolling works freely;
        // TapRegion handles outside taps cleanly without eating drags).
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) => ColoredBox(
                color: Colors.black.withValues(alpha: 0.16 * _controller.value),
              ),
            ),
          ),
        ),
        CompositedTransformFollower(
          link: _layerLink,
          showWhenUnlinked: false,
          targetAnchor: Alignment.center,
          followerAnchor: Alignment.center,
          offset: Offset.zero,
          child: TapRegion(
            groupId: _tapRegionGroupId,
            child: RepaintBoundary(
              child: CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.escape): () =>
                      _close(restoreFocus: true),
                },
                child: AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    return SizedBox(
                      width: boxWidth,
                      height: boxHeight,
                      child: Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.center,
                        children: [
                          for (var i = 0; i < count; i++)
                            _buildRadialDrop(
                              item: widget.items[i],
                              index: i,
                              count: count,
                              centerX: centerX,
                              centerY: centerY,
                              radiusX: radiusX,
                              radiusY: radiusY,
                              nodeWidth: nodeWidth,
                              nodeHeight: nodeHeight,
                              reduceMotion: reduceMotion,
                            ),
                          _LiquidTriggerButton(
                            isOpen: _isOpen,
                            reduceMotion: reduceMotion,
                            icon: widget.activeIcon,
                            label: widget.activeLabel,
                            onPressed: _close,
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRadialDrop({
    required LiquidActionItem item,
    required int index,
    required int count,
    required double centerX,
    required double centerY,
    required double radiusX,
    required double radiusY,
    required double nodeWidth,
    required double nodeHeight,
    required bool reduceMotion,
  }) {
    final angle = -math.pi / 2 + (2 * math.pi * index / math.max(count, 1));
    final targetDx = math.cos(angle) * radiusX;
    final targetDy = math.sin(angle) * radiusY;

    if (reduceMotion) {
      return Positioned(
        left: centerX + targetDx - (nodeWidth / 2),
        top: centerY + targetDy - (nodeHeight / 2),
        width: nodeWidth,
        height: nodeHeight,
        child: Opacity(
          opacity: _controller.value.clamp(0.0, 1.0),
          child: _CircularLiquidNode(
            item: item,
            reduceMotion: true,
            onTap: () => _handleSelect(item),
          ),
        ),
      );
    }

    final t = _controller.value;
    final isClosing = _controller.status == AnimationStatus.reverse;
    final slot = isClosing
        ? (item.id == _lastPickedId ? count : index)
        : index;
    final start = (slot / math.max(count + 2, 1)) * 0.30;
    final end = (start + 0.70).clamp(0.0, 1.0);
    final progress = ((t - start) / (end - start)).clamp(0.0, 1.0);

    final travel = Curves.easeOutBack.transform(progress);
    final opacity = Curves.easeOut.transform((progress * 1.5).clamp(0.0, 1.0));
    final scale = (0.3 + (0.7 * travel)).clamp(0.3, 1.08);

    return Positioned(
      left: centerX + (targetDx * travel) - (nodeWidth / 2),
      top: centerY + (targetDy * travel) - (nodeHeight / 2),
      width: nodeWidth,
      height: nodeHeight,
      child: Opacity(
        opacity: opacity,
        child: Transform.scale(
          scale: scale,
          child: _CircularLiquidNode(
            item: item,
            reduceMotion: false,
            onTap: () => _handleSelect(item),
          ),
        ),
      ),
    );
  }
}

class _LiquidTriggerButton extends StatefulWidget {
  const _LiquidTriggerButton({
    super.key,
    this.focusNode,
    required this.isOpen,
    required this.reduceMotion,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final FocusNode? focusNode;
  final bool isOpen;
  final bool reduceMotion;
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  State<_LiquidTriggerButton> createState() => _LiquidTriggerButtonState();
}

class _LiquidTriggerButtonState extends State<_LiquidTriggerButton> {
  bool _pressed = false;
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final scale = widget.reduceMotion ? 1.0 : (_pressed ? 0.96 : 1.0);
    return AnimatedScale(
      scale: scale,
      duration:
          widget.reduceMotion ? Duration.zero : const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      child: AnimatedContainer(
        duration: widget.reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          gradient: AppGradients.primary,
          borderRadius: AppRadius.pill,
          border: _focused
              ? Border.all(color: AppColors.accentDark, width: 2)
              : Border.all(color: Colors.transparent, width: 2),
          boxShadow: _hovered || widget.isOpen
              ? const [
                  BoxShadow(
                    color: Color(0x4D6A4E42),
                    blurRadius: 18,
                    offset: Offset(0, 6),
                  ),
                ]
              : AppShadows.button,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            focusNode: widget.focusNode,
            borderRadius: AppRadius.pill,
            onTap: widget.onPressed,
            onHover: (v) => setState(() => _hovered = v),
            onFocusChange: (v) => setState(() => _focused = v),
            onHighlightChanged: (v) => setState(() => _pressed = v),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(widget.icon, size: 18, color: AppColors.gold),
                  const SizedBox(width: 10),
                  Text(
                    widget.label,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: Colors.white,
                          fontSize: 14.5,
                        ),
                  ),
                  const SizedBox(width: 10),
                  AnimatedRotation(
                    turns: widget.isOpen ? 0.125 : 0.0,
                    duration: widget.reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    curve: Curves.easeOutBack,
                    child: const Icon(
                      Icons.add_rounded,
                      size: 20,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CircularLiquidNode extends StatefulWidget {
  const _CircularLiquidNode({
    required this.item,
    required this.reduceMotion,
    required this.onTap,
  });

  final LiquidActionItem item;
  final bool reduceMotion;
  final VoidCallback onTap;

  @override
  State<_CircularLiquidNode> createState() => _CircularLiquidNodeState();
}

class _CircularLiquidNodeState extends State<_CircularLiquidNode> {
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final selected = item.selected;
    final scale = widget.reduceMotion ? 1.0 : (_pressed ? 0.93 : 1.0);

    return AnimatedScale(
      scale: scale,
      duration:
          widget.reduceMotion ? Duration.zero : const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: item.disabled ? null : widget.onTap,
          onFocusChange: (v) => setState(() => _focused = v),
          onHighlightChanged: (v) => setState(() => _pressed = v),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: selected ? AppColors.accentDark : AppColors.card,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: _focused
                        ? AppColors.accentDark
                        : selected
                            ? AppColors.gold
                            : AppColors.line,
                    width: _focused ? 2 : 1.5,
                  ),
                  boxShadow: AppShadows.md,
                ),
                child: Icon(
                  item.icon,
                  size: 19,
                  color: selected ? AppColors.gold : AppColors.accent,
                ),
              ),
              const SizedBox(height: 3),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: selected
                      ? AppColors.accentDark
                      : AppColors.card.withValues(alpha: 0.96),
                  borderRadius: AppRadius.pill,
                  border: Border.all(
                    color: selected ? AppColors.accentDark : AppColors.line,
                  ),
                ),
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        color: selected ? Colors.white : AppColors.text,
                      ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LiquidActionPill extends StatefulWidget {
  const _LiquidActionPill({
    required this.item,
    required this.reduceMotion,
    required this.onTap,
  });

  final LiquidActionItem item;
  final bool reduceMotion;
  final VoidCallback onTap;

  @override
  State<_LiquidActionPill> createState() => _LiquidActionPillState();
}

class _LiquidActionPillState extends State<_LiquidActionPill> {
  bool _pressed = false;
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final selected = item.selected;
    final scale = widget.reduceMotion ? 1.0 : (_pressed ? 0.95 : 1.0);

    return AnimatedScale(
      scale: scale,
      duration:
          widget.reduceMotion ? Duration.zero : const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      child: AnimatedContainer(
        duration: widget.reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 150),
        curve: Curves.easeOut,
        constraints: const BoxConstraints(minHeight: 40),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.accentDark
              : (_hovered ? AppColors.surface : AppColors.card),
          borderRadius: AppRadius.pill,
          border: Border.all(
            color: _focused
                ? AppColors.accentDark
                : selected
                    ? AppColors.accentDark
                    : AppColors.line,
            width: _focused ? 2 : 1.25,
          ),
          boxShadow: AppShadows.md,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: AppRadius.pill,
            onTap: item.disabled ? null : widget.onTap,
            onHover: (v) => setState(() => _hovered = v),
            onFocusChange: (v) => setState(() => _focused = v),
            onHighlightChanged: (v) => setState(() => _pressed = v),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    item.icon,
                    size: 16,
                    color: selected ? AppColors.gold : AppColors.accent,
                  ),
                  const SizedBox(width: 7),
                  Text(
                    item.label,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          fontSize: 13,
                          color: selected ? Colors.white : AppColors.text,
                        ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
