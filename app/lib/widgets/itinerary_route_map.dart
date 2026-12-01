import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:travelapp/models/itinerary.dart';
import 'package:travelapp/widgets/liquid_glass.dart';
import 'package:travelapp/widgets/map_canvas_projection.dart';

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

class _ProjectedStop {
  const _ProjectedStop({
    required this.dayNumber,
    required this.item,
    required this.offset,
    required this.color,
  });

  final int dayNumber;
  final ItineraryItem item;
  final Offset offset;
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

  List<_ProjectedStop> _projectStops(Size canvasSize) {
    final visible = _visibleDays;
    final allItems = [
      for (final day in visible)
        for (final item in day.items) (day.dayNumber, item),
    ];
    if (allItems.isEmpty) {
      return const [];
    }

    final offsets = projectGeoCoordinates(
      allItems.map((entry) => (entry.$2.lat, entry.$2.lng)).toList(),
      canvasSize,
    );

    return [
      for (var i = 0; i < allItems.length; i++)
        _ProjectedStop(
          dayNumber: allItems[i].$1,
          item: allItems[i].$2,
          color: _colorForDay(allItems[i].$1),
          offset: offsets[i],
        ),
    ];
  }

  _ProjectedStop? _resolveSelectedStop(List<_ProjectedStop> stops) {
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

    return GlassSurface(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  'Bản đồ thứ tự Place',
                  style: theme.textTheme.titleMedium,
                ),
                Text(
                  'Toạ độ DB (ngoại tuyến)',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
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
                  label: Text('Ngày ${day.dayNumber} (${day.items.length} Place)'),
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
          MapCanvasBox(
            canvasKey: const Key('itinerary-route-map-canvas'),
            painterBuilder: (canvasSize, gridColor) => _ItineraryPathPainter(
              stops: _projectStops(canvasSize),
              gridColor: gridColor,
            ),
            markersBuilder: (canvasSize) {
              final projectedStops = _projectStops(canvasSize);
              final selectedStop = _resolveSelectedStop(projectedStops);
              return [
                for (final stop in projectedStops)
                  Positioned(
                    left: stop.offset.dx - 15,
                    top: stop.offset.dy - 15,
                    child: GestureDetector(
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
                            color: selectedStop?.markerKey == stop.markerKey ||
                                    widget.focusedPlaceId == stop.item.placeId
                                ? Colors.amberAccent
                                : Colors.white,
                            width: selectedStop?.markerKey == stop.markerKey ||
                                    widget.focusedPlaceId == stop.item.placeId
                                ? 3
                                : 2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: widget.focusedPlaceId == stop.item.placeId
                                  ? theme.colorScheme.secondary
                                      .withValues(alpha: 0.55)
                                  : Colors.black26,
                              blurRadius:
                                  widget.focusedPlaceId == stop.item.placeId
                                      ? 8
                                      : 3,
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
                    ),
                  ),
              ];
            },
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final projected = _projectStops(Size(constraints.maxWidth, 240));
              if (projected.isEmpty) {
                return const Text('Không có Place nào trong bộ lọc đã chọn.');
              }
              final selected = _resolveSelectedStop(projected);
              if (selected == null) {
                return Text(
                  'Chạm vào số thứ tự trên bản đồ để xem chi tiết Place.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                );
              }
              return _buildInspectorCard(context, selected);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildInspectorCard(BuildContext context, _ProjectedStop stop) {
    final theme = Theme.of(context);
    final item = stop.item;
    final details = [
      'Ngày ${stop.dayNumber} • #${item.order} (${item.timeSlot.wireValue})',
      'Loại: ${item.placeType.wireValue} • Mức giá Place: ${item.budgetTier.wireValue}',
      'Thời lượng ước tính: ${item.avgDurationMins} phút',
      'Toạ độ DB: ${item.lat.toStringAsFixed(4)}, ${item.lng.toStringAsFixed(4)}',
      if (item.distanceFromPrevKm != null)
        'Cách Place trước: ${item.distanceFromPrevKm!.toStringAsFixed(2)} km',
      if (item.clusterId != null) 'Cụm ${item.clusterId}',
      'Chi phí ước tính: ${formatCurrency(item.estCost, widget.itinerary.currency)}',
    ];

    return Container(
      key: const Key('itinerary-route-map-inspector'),
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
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

class _ItineraryPathPainter extends CustomPainter {
  const _ItineraryPathPainter({
    required this.stops,
    required this.gridColor,
  });

  final List<_ProjectedStop> stops;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    paintMapGrid(canvas, size, gridColor);

    final stopsByDay = <int, List<_ProjectedStop>>{};
    for (final stop in stops) {
      stopsByDay.putIfAbsent(stop.dayNumber, () => []).add(stop);
    }

    for (final entry in stopsByDay.entries) {
      final dayStops = [...entry.value]
        ..sort((a, b) => a.item.order.compareTo(b.item.order));
      if (dayStops.length < 2) {
        continue;
      }

      final linePaint = Paint()
        ..color = dayStops.first.color.withValues(alpha: 0.85)
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;

      for (var i = 0; i < dayStops.length - 1; i++) {
        final start = dayStops[i].offset;
        final end = dayStops[i + 1].offset;
        canvas.drawLine(start, end, linePaint);
        _drawMidpointArrow(canvas, start, end, linePaint);
      }
    }
  }

  void _drawMidpointArrow(
    Canvas canvas,
    Offset start,
    Offset end,
    Paint paint,
  ) {
    final delta = end - start;
    if (delta.distance < 18) {
      return;
    }
    final midpoint = Offset.lerp(start, end, 0.55)!;
    final angle = math.atan2(delta.dy, delta.dx);
    const arrowSize = 6.0;

    final leftWing = Offset(
      midpoint.dx - arrowSize * math.cos(angle - math.pi / 6),
      midpoint.dy - arrowSize * math.sin(angle - math.pi / 6),
    );
    final rightWing = Offset(
      midpoint.dx - arrowSize * math.cos(angle + math.pi / 6),
      midpoint.dy - arrowSize * math.sin(angle + math.pi / 6),
    );

    canvas.drawLine(midpoint, leftWing, paint);
    canvas.drawLine(midpoint, rightWing, paint);
  }

  @override
  bool shouldRepaint(covariant _ItineraryPathPainter oldDelegate) {
    return oldDelegate.stops != stops || oldDelegate.gridColor != gridColor;
  }
}
