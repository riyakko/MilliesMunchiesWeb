import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// `.status-pill` — Pending / Processing / Completed badge (orders, admin).
class StatusPill extends StatelessWidget {
  const StatusPill(this.status, {super.key});

  final String status;

  @override
  Widget build(BuildContext context) {
    final s = OrderStatusStyle.of(status);
    final base = Theme.of(context).textTheme.labelSmall ?? const TextStyle();
    return DecoratedBox(
      decoration: BoxDecoration(color: s.background, borderRadius: AppRadius.pill),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        child: Text(status, style: base.copyWith(color: s.foreground)),
      ),
    );
  }
}
