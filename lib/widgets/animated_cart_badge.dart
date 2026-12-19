import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Flutter port of the transitions.dev "Notification badge" transition
/// (diagonal slide + spring pop-in), tailored for Millie's shopping bag icon.
class AnimatedCartBadge extends StatefulWidget {
  const AnimatedCartBadge({
    super.key,
    required this.count,
    required this.child,
  });

  final int count;
  final Widget child;

  @override
  State<AnimatedCartBadge> createState() => _AnimatedCartBadgeState();
}

class _AnimatedCartBadgeState extends State<AnimatedCartBadge>
    with TickerProviderStateMixin {
  late final AnimationController _enterController;
  late final Animation<double> _enterScale;
  late final Animation<double> _enterOpacity;
  late final Animation<Offset> _enterSlide;

  late final AnimationController _bumpController;
  late final Animation<double> _bumpScale;

  int _displayedCount = 0;

  @override
  void initState() {
    super.initState();
    _displayedCount = widget.count;

    _enterController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
      reverseDuration: const Duration(milliseconds: 150),
      value: widget.count > 0 ? 1.0 : 0.0,
    );
    _enterScale = Tween<double>(begin: 0.35, end: 1.0).animate(
      CurvedAnimation(
        parent: _enterController,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeIn,
      ),
    );
    _enterOpacity = CurvedAnimation(
      parent: _enterController,
      curve: Curves.easeOut,
      reverseCurve: Curves.easeIn,
    );
    _enterSlide = Tween<Offset>(
      begin: const Offset(-0.35, 0.35),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _enterController,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeIn,
      ),
    );

    _bumpController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _bumpScale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 1.24)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 45,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.24, end: 1.0)
            .chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 55,
      ),
    ]).animate(_bumpController);
  }

  @override
  void didUpdateWidget(covariant AnimatedCartBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.count == oldWidget.count) return;

    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (widget.count > 0) {
      _displayedCount = widget.count;
    }

    if (reduceMotion) {
      _enterController.value = widget.count > 0 ? 1.0 : 0.0;
      _bumpController.value = 0.0;
      return;
    }

    if (oldWidget.count == 0 && widget.count > 0) {
      // Diagonal slide + spring pop-in on first item added.
      _enterController.forward(from: 0.0);
    } else if (oldWidget.count > 0 && widget.count == 0) {
      // Shorter reverse scale/fade exit when cart becomes empty.
      _enterController.reverse();
    } else if (widget.count > 0) {
      // Tactile spring pulse when count increments/decrements.
      _bumpController.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _enterController.dispose();
    _bumpController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Stack(
      clipBehavior: Clip.none,
      children: [
        widget.child,
        Positioned(
          top: -6,
          right: -8,
          child: AnimatedBuilder(
            animation: Listenable.merge([_enterController, _bumpController]),
            builder: (context, child) {
              if (_enterController.isDismissed) {
                return const SizedBox.shrink();
              }
              return SlideTransition(
                position: _enterSlide,
                child: FadeTransition(
                  opacity: _enterOpacity,
                  child: Transform.scale(
                    scale: _enterScale.value * _bumpScale.value,
                    alignment: Alignment.bottomLeft,
                    child: child,
                  ),
                ),
              );
            },
            child: IgnorePointer(
              child: Container(
                constraints: const BoxConstraints(minWidth: 19, minHeight: 19),
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: AppColors.accentDark,
                  borderRadius: AppRadius.pill,
                  border: Border.all(
                    color: AppColors.topbar,
                    width: 1.5,
                  ),
                ),
                alignment: Alignment.center,
                child: AnimatedSwitcher(
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 150),
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.35),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  ),
                  child: Text(
                    '$_displayedCount',
                    key: ValueKey(_displayedCount),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: AppColors.gold,
                          fontSize: 10.5,
                          height: 1.1,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
