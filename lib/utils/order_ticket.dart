/// Formats a numeric order ID as a shareable Millie's Munchies ticket code
/// (e.g., `10` -> `MM-0010`, `1245` -> `MM-1245`).
String formatOrderTicket(int orderId) =>
    'MM-${orderId.toString().padLeft(4, '0')}';

/// Parses either a ticket code (`MM-0010`, `mm-10`) or a raw order number
/// (`#10`, `10`) into its integer order ID, or `null` if invalid.
int? parseOrderTicket(String raw) {
  final cleaned = raw.trim().toUpperCase();
  if (cleaned.isEmpty) return null;
  final stripped = cleaned
      .replaceFirst(RegExp(r'^MM-?'), '')
      .replaceFirst(RegExp(r'^#'), '')
      .trim();
  final id = int.tryParse(stripped);
  if (id == null || id <= 0) return null;
  return id;
}
