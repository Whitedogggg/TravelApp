import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travelapp/models/itinerary.dart';
import 'package:travelapp/widgets/liquid_glass.dart';
import 'package:travelapp/widgets/tile_map.dart';

class ItineraryRouteMap extends StatefulWidget {
  const ItineraryRouteMap({
    super.key,
    required this.itinerary,
    this.focusedPlaceId,
  });

  final Itinerary itinerary;
  final String? focusedPlaceId;

  @override
  State<ItineraryRouteMap> createState() => _ItineraryRouteMapState();
}

class _Stop {
  const _Stop({
    required this.dayNumber,
    required this.item,
    required this.color,
  });

  final int dayNumber;
  final ItineraryItem item;
  final Color color;

  String get markerKey => 'd$dayNumber-o${item.order}';
}

class _ItineraryRouteMapState extends State<ItineraryRouteMap> {
  static const List<Color> _dayPalette = [
    Color(0xFF0F766E),
    Color(0xFF1D4ED8),
    Color(0xFFC2410C),
    Color(0xFF7E22CE),
    Color(0xFFBE123C),
  ];

  int? _selectedDayNumber;
  String? _selectedMarkerKey;

  @override
  void initState() {
    super.initState();
    _syncFocusedPlace(widget.focusedPlaceId);
  }

  @override
  void didUpdateWidget(covariant ItineraryRouteMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusedPlaceId != oldWidget.focusedPlaceId ||
        widget.itinerary != oldWidget.itinerary) {
      _syncFocusedPlace(widget.focusedPlaceId);
    }
  }

  void _syncFocusedPlace(String? placeId) {
    if (placeId == null) return;
    for (final day in widget.itinerary.days) {
      for (final item in day.items) {
        if (item.placeId == placeId) {
          _selectedMarkerKey = 'd${day.dayNumber}-o${item.order}';
          if (_selectedDayNumber != null &&
              _selectedDayNumber != day.dayNumber) {
            _selectedDayNumber = null;
          }
          return;
        }
      }
    }
  }

  List<ItineraryDay> get _visibleDays {
    if (_selectedDayNumber == null) {
      return widget.itinerary.days;
    }
    return widget.itinerary.days
        .where((day) => day.dayNumber == _selectedDayNumber)
        .toList();
  }

  Color _colorForDay(int dayNumber) =>
      _dayPalette[(dayNumber - 1) % _dayPalette.length];

  List<_Stop> get _stops => [
    for (final day in _visibleDays)
      for (final item in day.items)
        _Stop(
          dayNumber: day.dayNumber,
          item: item,
          color: _colorForDay(day.dayNumber),
        ),
  ];

  LatLng? get _focusPoint {
    for (final day in widget.itinerary.days) {
      for (final item in day.items) {
        if (item.placeId == widget.focusedPlaceId) {
          return LatLng(item.lat, item.lng);
        }
      }
    }
    return null;
  }

  _Stop? _resolveSelectedStop(List<_Stop> stops) {
    if (stops.isEmpty || _selectedMarkerKey == null) {
      return null;
    }
    for (final stop in stops) {
      if (stop.markerKey == _selectedMarkerKey) {
        return stop;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final days = widget.itinerary.days;
    final stops = _stops;
    final selectedStop = _resolveSelectedStop(stops);

    return GlassSurface(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Thứ tự các địa điểm', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              ChoiceChip(
                label: const Text('Tất cả'),
                selected: _selectedDayNumber == null,
                onSelected: (_) {
                  setState(() {
                    _selectedDayNumber = null;
                    _selectedMarkerKey = null;
                  });
                },
              ),
              for (final day in days)
                ChoiceChip(
                  label: Text(
                    'Ngày ${day.dayNumber} (${day.items.length} địa điểm)',
                  ),
                  selected: _selectedDayNumber == day.dayNumber,
                  onSelected: (_) {
                    setState(() {
                      _selectedDayNumber = day.dayNumber;
                      _selectedMarkerKey = null;
                    });
                  },
                ),
            ],
          ),
          const SizedBox(height: 10),
          TileMapBox(
            mapKey: const Key('itinerary-route-map-canvas'),
            focus: _focusPoint,
            polylines: [
              for (final day in _visibleDays)
                if (day.items.length > 1)
                  Polyline(
                    points: [
                      for (final item in [
                        ...day.items,
                      ]..sort((a, b) => a.order.compareTo(b.order)))
                        LatLng(item.lat, item.lng),
                    ],
                    color: _colorForDay(day.dayNumber).withValues(alpha: 0.85),
                    strokeWidth: 3,
                  ),
            ],
            pins: [
              for (final stop in stops)
                TileMapPin(
                  point: LatLng(stop.item.lat, stop.item.lng),
                  child: _buildMarker(context, stop, selectedStop),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (stops.isEmpty)
            const Text('Không có địa điểm nào trong bộ lọc đã chọn.')
          else if (selectedStop == null)
            Text(
              'Chạm vào số thứ tự trên bản đồ để xem chi tiết địa điểm.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            _buildInspectorCard(context, selectedStop),
        ],
      ),
    );
  }

  Widget _buildMarker(BuildContext context, _Stop stop, _Stop? selectedStop) {
    final theme = Theme.of(context);
    final focused = widget.focusedPlaceId == stop.item.placeId;
    final highlighted = selectedStop?.markerKey == stop.markerKey || focused;
    return GestureDetector(
      key: Key('map-marker-${stop.markerKey}'),
      onTap: () {
        setState(() {
          _selectedMarkerKey = stop.markerKey;
        });
      },
      child: Container(
        width: 30,
        height: 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: stop.color,
          shape: BoxShape.circle,
          border: Border.all(
            color: highlighted ? Colors.amberAccent : Colors.white,
            width: highlighted ? 3 : 2,
          ),
          boxShadow: [
            BoxShadow(
              color: focused
                  ? theme.colorScheme.secondary.withValues(alpha: 0.55)
                  : Colors.black26,
              blurRadius: focused ? 8 : 3,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Text(
          '${stop.item.order}',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _buildInspectorCard(BuildContext context, _Stop stop) {
    final theme = Theme.of(context);
    final item = stop.item;
    final details = [
      'Ngày ${stop.dayNumber} • #${item.order} (${item.timeSlot.displayLabel})',
      'Loại: ${item.placeType.displayLabel} • '
          '${placePriceLabel(item.budgetTier, item.priceMin, item.priceMax, widget.itinerary.currency)}',
      'Thời lượng: ${placeDurationLabel(item.avgDurationMins, isEstimate: item.durationIsEstimate)}',
      if (item.distanceFromPrevKm != null)
        'Cách điểm trước: ${item.distanceFromPrevKm!.toStringAsFixed(2)} km',
      if (item.estCost != null)
        'Chi phí ước tính: ${formatCurrency(item.estCost!, widget.itinerary.currency)}',
    ];

    return Container(
      key: const Key('itinerary-route-map-inspector'),
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.45,
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(item.name, style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(details.join(' • '), style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}
