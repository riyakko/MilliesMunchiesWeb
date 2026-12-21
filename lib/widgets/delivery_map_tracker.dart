import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Preset Philippine (Luzon) delivery region with OpenStreetMap coordinates
/// and suggested delivery fee for quick Admin setup & theoretical tracking.
class LuzonDeliveryRegion {
  const LuzonDeliveryRegion({
    required this.name,
    required this.regionGroup,
    required this.suggestedFee,
    required this.coordinates,
    required this.etaLabel,
    this.keywords = const [],
  });

  final String name;
  final String regionGroup;
  final double suggestedFee;
  final LatLng coordinates;
  final String etaLabel;
  final List<String> keywords;
}

/// Millie's Munchies bakery origin (Quezon City / Metro Manila).
const LatLng kBakeryOrigin = LatLng(14.6507, 121.0494);

/// Curated Luzon delivery regions for Philippine orders.
const List<LuzonDeliveryRegion> kLuzonDeliveryRegions = [
  LuzonDeliveryRegion(
    name: 'Metro Manila (NCR)',
    regionGroup: 'NCR',
    suggestedFee: 80,
    coordinates: LatLng(14.5995, 120.9842),
    etaLabel: '20–35 mins',
    keywords: ['manila', 'ncr', 'metro manila', 'pasig', 'mandaluyong', 'san juan'],
  ),
  LuzonDeliveryRegion(
    name: 'Quezon City',
    regionGroup: 'NCR',
    suggestedFee: 60,
    coordinates: LatLng(14.6760, 121.0437),
    etaLabel: '15–25 mins',
    keywords: ['quezon city', 'qc', 'cubao', 'katipunan', 'diliman', 'fairview'],
  ),
  LuzonDeliveryRegion(
    name: 'Makati / BGC / Taguig',
    regionGroup: 'NCR',
    suggestedFee: 90,
    coordinates: LatLng(14.5547, 121.0244),
    etaLabel: '25–40 mins',
    keywords: ['makati', 'bgc', 'taguig', 'bonifacio'],
  ),
  LuzonDeliveryRegion(
    name: 'Rizal (Region IV-A)',
    regionGroup: 'CALABARZON',
    suggestedFee: 120,
    coordinates: LatLng(14.6037, 121.3084),
    etaLabel: '35–50 mins',
    keywords: ['rizal', 'antipolo', 'cainta', 'taytay', 'marikina'],
  ),
  LuzonDeliveryRegion(
    name: 'Bulacan (Region III)',
    regionGroup: 'Central Luzon',
    suggestedFee: 140,
    coordinates: LatLng(14.7943, 120.8800),
    etaLabel: '40–60 mins',
    keywords: ['bulacan', 'malolos', 'meycauayan', 'marilao', 'santa maria'],
  ),
  LuzonDeliveryRegion(
    name: 'Cavite (Region IV-A)',
    regionGroup: 'CALABARZON',
    suggestedFee: 150,
    coordinates: LatLng(14.4791, 120.8970),
    etaLabel: '45–65 mins',
    keywords: ['cavite', 'bacoor', 'imus', 'dasmariñas', 'dasmarinas', 'tagaytay'],
  ),
  LuzonDeliveryRegion(
    name: 'Laguna (Region IV-A)',
    regionGroup: 'CALABARZON',
    suggestedFee: 180,
    coordinates: LatLng(14.2691, 121.1413),
    etaLabel: '50–75 mins',
    keywords: ['laguna', 'santa rosa', 'calamba', 'binan', 'biñan', 'san pedro', 'los banos'],
  ),
  LuzonDeliveryRegion(
    name: 'Pampanga (Region III)',
    regionGroup: 'Central Luzon',
    suggestedFee: 220,
    coordinates: LatLng(15.0794, 120.6200),
    etaLabel: '75–100 mins',
    keywords: ['pampanga', 'angeles', 'clark', 'san fernando'],
  ),
  LuzonDeliveryRegion(
    name: 'Batangas (Region IV-A)',
    regionGroup: 'CALABARZON',
    suggestedFee: 240,
    coordinates: LatLng(13.7565, 121.0583),
    etaLabel: '90–120 mins',
    keywords: ['batangas', 'lipa', 'tanauan'],
  ),
  LuzonDeliveryRegion(
    name: 'Baguio / Benguet (CAR)',
    regionGroup: 'Cordillera',
    suggestedFee: 320,
    coordinates: LatLng(16.4023, 120.5960),
    etaLabel: 'Same-day express',
    keywords: ['baguio', 'benguet', 'cordillera'],
  ),
];

/// Resolves a destination region from a delivery zone name or free-text address.
LuzonDeliveryRegion resolveLuzonRegion({
  String? zoneName,
  String? address,
}) {
  final haystack = '${zoneName ?? ''} ${address ?? ''}'.toLowerCase();
  for (final region in kLuzonDeliveryRegions) {
    if (haystack.contains(region.name.toLowerCase())) return region;
    for (final kw in region.keywords) {
      if (haystack.contains(kw)) return region;
    }
  }
  return kLuzonDeliveryRegions.first;
}

/// Interactive OpenStreetMap delivery tracker (Flutter equivalent of Leaflet.js)
/// showing the Bakery origin, Luzon destination pin, route polyline, and a
/// theoretical live courier marker driven by the order's current status.
class DeliveryMapTracker extends StatefulWidget {
  const DeliveryMapTracker({
    super.key,
    required this.status,
    this.isPickup = false,
    this.deliveryZoneName,
    this.customerAddress,
    this.height = 210,
  });

  final String status;
  final bool isPickup;
  final String? deliveryZoneName;
  final String? customerAddress;
  final double height;

  @override
  State<DeliveryMapTracker> createState() => _DeliveryMapTrackerState();
}

class _DeliveryMapTrackerState extends State<DeliveryMapTracker>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    );
    if (_isInTransit) {
      _pulseController.repeat(reverse: true);
    }
  }

  bool get _isInTransit {
    final lower = widget.status.trim().toLowerCase();
    return lower.contains('out for') || lower.contains('transit');
  }

  @override
  void didUpdateWidget(covariant DeliveryMapTracker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.status != widget.status) {
      if (_isInTransit) {
        _pulseController.repeat(reverse: true);
      } else {
        _pulseController.stop();
      }
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  double _baseProgress() {
    final lower = widget.status.trim().toLowerCase();
    if (lower.contains('complete') ||
        lower.contains('deliver') ||
        lower.contains('picked')) {
      return 1.0;
    }
    if (lower.contains('out for')) return 0.62;
    if (lower.contains('ready')) return 0.14;
    return 0.0;
  }

  String _liveCaption(LuzonDeliveryRegion region) {
    final lower = widget.status.trim().toLowerCase();
    if (lower.contains('cancel')) return 'Order cancelled';
    if (widget.isPickup) {
      if (lower.contains('complete') || lower.contains('picked')) {
        return 'Picked up at Millie’s Munchies Kitchen';
      }
      if (lower.contains('ready')) return 'Ready for pickup at our kitchen';
      return 'Preparing at Millie’s Munchies Kitchen';
    }
    if (lower.contains('complete') || lower.contains('deliver')) {
      return 'Delivered to ${region.name}';
    }
    if (lower.contains('out for')) {
      return 'Rider en route to ${region.name} · Est. ${region.etaLabel}';
    }
    if (lower.contains('ready')) {
      return 'Packed & awaiting rider · ${region.name}';
    }
    return 'Baking fresh at Millie’s Kitchen · Dest: ${region.name}';
  }

  static LatLng _lerpLatLng(LatLng a, LatLng b, double t) => LatLng(
        a.latitude + (b.latitude - a.latitude) * t,
        a.longitude + (b.longitude - a.longitude) * t,
      );

  static double _zoomForSpan(LatLng a, LatLng b) {
    final dLat = (a.latitude - b.latitude).abs();
    final dLng = (a.longitude - b.longitude).abs();
    final span = math.max(dLat, dLng);
    if (span < 0.04) return 12.2;
    if (span < 0.12) return 11.0;
    if (span < 0.35) return 9.6;
    if (span < 0.85) return 8.6;
    return 7.4;
  }

  @override
  Widget build(BuildContext context) {
    final region = resolveLuzonRegion(
      zoneName: widget.deliveryZoneName,
      address: widget.customerAddress,
    );
    final dest = widget.isPickup ? kBakeryOrigin : region.coordinates;
    final center = widget.isPickup
        ? kBakeryOrigin
        : _lerpLatLng(kBakeryOrigin, dest, 0.5);
    final zoom = widget.isPickup ? 14.0 : _zoomForSpan(kBakeryOrigin, dest);
    final reduced = MediaQuery.disableAnimationsOf(context);

    // Subtle curved midpoint so the route looks organic rather than a stiff ruler
    final mid = LatLng(
      (kBakeryOrigin.latitude + dest.latitude) / 2 +
          (dest.longitude - kBakeryOrigin.longitude) * 0.08,
      (kBakeryOrigin.longitude + dest.longitude) / 2 -
          (dest.latitude - kBakeryOrigin.latitude) * 0.08,
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.chip),
      child: Container(
        height: widget.height,
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.line),
          borderRadius: BorderRadius.circular(AppRadius.chip),
        ),
        child: Stack(
          children: [
            AnimatedBuilder(
              animation: _pulseController,
              builder: (context, _) {
                final t = _isInTransit && !reduced
                    ? 0.35 + _pulseController.value * 0.52
                    : _baseProgress();
                final riderPos = t <= 0.5
                    ? _lerpLatLng(kBakeryOrigin, mid, t * 2)
                    : _lerpLatLng(mid, dest, (t - 0.5) * 2);

                return FlutterMap(
                  options: MapOptions(
                    initialCenter: center,
                    initialZoom: zoom,
                    interactionOptions: const InteractionOptions(
                      flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag,
                    ),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.milliesmunchies.web',
                    ),
                    if (!widget.isPickup)
                      PolylineLayer(
                        polylines: [
                          Polyline(
                            points: [kBakeryOrigin, mid, dest],
                            color: AppColors.accent,
                            strokeWidth: 3.5,
                          ),
                        ],
                      ),
                    MarkerLayer(
                      markers: [
                        // Bakery origin marker
                        const Marker(
                          point: kBakeryOrigin,
                          width: 36,
                          height: 36,
                          child: _MapPin(
                            color: AppColors.accent,
                            icon: Icons.storefront_rounded,
                            tooltip: 'Millie’s Munchies Kitchen',
                          ),
                        ),
                        if (!widget.isPickup)
                          Marker(
                            point: dest,
                            width: 36,
                            height: 36,
                            child: _MapPin(
                              color: AppColors.ok,
                              icon: Icons.home_rounded,
                              tooltip: region.name,
                            ),
                          ),
                        if (!widget.isPickup && _isInTransit)
                          Marker(
                            point: riderPos,
                            width: 38,
                            height: 38,
                            child: const _MapPin(
                              color: Color(0xFFB45309),
                              icon: Icons.delivery_dining_rounded,
                              tooltip: 'Courier en route (estimated)',
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
            // Top-left live status pill
            Positioned(
              left: 10,
              top: 10,
              right: 10,
              child: Align(
                alignment: Alignment.topLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.card.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppColors.line),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        widget.isPickup
                            ? Icons.storefront_outlined
                            : _isInTransit
                                ? Icons.delivery_dining_rounded
                                : Icons.map_outlined,
                        size: 15,
                        color: AppColors.accent,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          _liveCaption(region),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Bottom-right OSM attribution
            Positioned(
              right: 6,
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.card.withValues(alpha: 0.82),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  '© OpenStreetMap',
                  style: TextStyle(fontSize: 9.5, color: AppColors.muted),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MapPin extends StatelessWidget {
  const _MapPin({
    required this.color,
    required this.icon,
    required this.tooltip,
  });

  final Color color;
  final IconData icon;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Container(
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.25),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Icon(icon, size: 17, color: Colors.white),
      ),
    );
  }
}
