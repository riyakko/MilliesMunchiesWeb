import 'package:flutter_test/flutter_test.dart';
import 'package:millies_munchies/utils/order_ticket.dart';
import 'package:millies_munchies/widgets/delivery_map_tracker.dart';

void main() {
  test('formatOrderTicket pads to 4 digits with MM- prefix', () {
    expect(formatOrderTicket(1), 'MM-0001');
    expect(formatOrderTicket(14), 'MM-0014');
    expect(formatOrderTicket(12345), 'MM-12345');
  });

  test('parseOrderTicket handles prefixed, lowercase, hash, and raw digits', () {
    expect(parseOrderTicket('MM-0014'), 14);
    expect(parseOrderTicket('mm-14'), 14);
    expect(parseOrderTicket('MM0014'), 14);
    expect(parseOrderTicket('#14'), 14);
    expect(parseOrderTicket('0014'), 14);
    expect(parseOrderTicket(''), isNull);
    expect(parseOrderTicket('MM-abc'), isNull);
    expect(parseOrderTicket('0'), isNull);
  });

  test('resolveLuzonRegion matches Luzon zones and falls back to NCR', () {
    expect(
      resolveLuzonRegion(zoneName: 'Cavite (Region IV-A)').name,
      'Cavite (Region IV-A)',
    );
    expect(
      resolveLuzonRegion(address: '123 Session Rd, Baguio City').name,
      'Baguio / Benguet (CAR)',
    );
    expect(
      resolveLuzonRegion(address: 'Antipolo, Rizal').name,
      'Rizal (Region IV-A)',
    );
    expect(
      resolveLuzonRegion(address: 'Unknown Street').name,
      'Metro Manila (NCR)',
    );
  });
}
