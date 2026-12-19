import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Flutter port of transitions.dev "Skeleton loader and reveal".
///
/// Cross-fades from a shimmering skeleton into the real content with a subtle
/// upward reveal (`260ms`, `easeOut`), falling back to an instant swap when
/// reduced motion is enabled.
class SkeletonLoaderReveal extends StatelessWidget {
  const SkeletonLoaderReveal({
    super.key,
    required this.isLoading,
    required this.skeleton,
    required this.child,
  });

  final bool isLoading;
  final Widget skeleton;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return AnimatedSwitcher(
      duration:
          reduceMotion ? Duration.zero : const Duration(milliseconds: 260),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeOut,
      layoutBuilder: (currentChild, previousChildren) => Stack(
        alignment: Alignment.topCenter,
        children: [
          ...previousChildren,
          if (currentChild != null) currentChild,
        ],
      ),
      transitionBuilder: (widget, animation) {
        if (reduceMotion) return widget;
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.015),
              end: Offset.zero,
            ).animate(animation),
            child: widget,
          ),
        );
      },
      child: KeyedSubtree(
        key: ValueKey(isLoading ? 'skeleton' : 'content'),
        child: isLoading ? skeleton : child,
      ),
    );
  }
}

/// Shimmering placeholder grid matching `_ProductCard` dimensions so there is
/// zero layout shift when the real menu reveals.
class MenuSkeletonGrid extends StatefulWidget {
  const MenuSkeletonGrid({
    super.key,
    required this.columns,
    this.itemCount = 8,
    this.cardExtent = 395,
  });

  final int columns;
  final int itemCount;
  final double cardExtent;

  @override
  State<MenuSkeletonGrid> createState() => _MenuSkeletonGridState();
}

class _MenuSkeletonGridState extends State<MenuSkeletonGrid>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shimmerController;

  @override
  void initState() {
    super.initState();
    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _shimmerController.stop();
      _shimmerController.value = 0.5;
    } else if (!_shimmerController.isAnimating) {
      _shimmerController.repeat();
    }
  }

  @override
  void dispose() {
    _shimmerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading menu items',
      child: ExcludeSemantics(
        child: GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: widget.itemCount,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: widget.columns,
            crossAxisSpacing: AppSpacing.lg,
            mainAxisSpacing: AppSpacing.lg,
            mainAxisExtent: widget.cardExtent,
          ),
          itemBuilder: (context, index) => RepaintBoundary(
            child: _ProductSkeletonCard(
              shimmer: _shimmerController,
            ),
          ),
        ),
      ),
    );
  }
}

class _ProductSkeletonCard extends StatelessWidget {
  const _ProductSkeletonCard({required this.shimmer});

  final Animation<double> shimmer;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: AnimatedBuilder(
        animation: shimmer,
        builder: (context, _) {
          final slide = (shimmer.value * 2.4) - 1.2;
          final gradient = LinearGradient(
            begin: Alignment(slide - 0.6, -0.2),
            end: Alignment(slide + 0.6, 0.2),
            colors: const [
              AppColors.surface,
              AppColors.card,
              AppColors.surface,
            ],
          );

          Widget bone({
            double? width,
            required double height,
            BorderRadius? radius,
          }) {
            return Container(
              width: width,
              height: height,
              decoration: BoxDecoration(
                gradient: gradient,
                borderRadius: radius ?? BorderRadius.circular(8),
              ),
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 10,
                child: DecoratedBox(
                  decoration: BoxDecoration(gradient: gradient),
                ),
              ),
              Expanded(
                flex: 12,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      bone(width: 170, height: 18),
                      const SizedBox(height: 10),
                      bone(height: 13),
                      const SizedBox(height: 6),
                      bone(width: 130, height: 13),
                      const Spacer(),
                      Row(
                        children: [
                          bone(width: 64, height: 22),
                          const Spacer(),
                          bone(
                            width: 82,
                            height: 34,
                            radius: AppRadius.pill,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
