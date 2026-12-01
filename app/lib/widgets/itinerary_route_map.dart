import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:travelapp/models/itinerary.dart';

class ItineraryRouteMap extends StatefulWidget {
  const ItineraryRouteMap({super.key, required this.itinerary});

  final Itinerary itinerary;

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

    var minLat = allItems.first.$2.lat;
    var maxLat = allItems.first.$2.lat;
    var minLng = allItems.first.$2.lng;
    var maxLng = allItems.first.$2.lng;

    for (final entry in allItems) {
      minLat = math.min(minLat, entry.$2.lat);
      maxLat = math.max(maxLat, entry.$2.lat);
      minLng = math.min(minLng, entry.$2.lng);
      maxLng = math.max(maxLng, entry.$2.lng);
    }

    const minSpan = 0.004;
    if ((maxLat - minLat).abs() < minSpan) {
      minLat -= minSpan / 2;
      maxLat += minSpan / 2;
    }
    if ((maxLng - minLng).abs() < minSpan) {
      minLng -= minSpan / 2;
      maxLng += minSpan / 2;
    }

    const padding = 32.0;
    final usableWidth = math.max(1.0, canvasSize.width - padding * 2);
    final usableHeight = math.max(1.0, canvasSize.height - padding * 2);
    final latSpan = maxLat - minLat;
    final lngSpan = maxLng - minLng;

    return [
      for (final entry in allItems)
        _ProjectedStop(
          dayNumber: entry.$1,
          item: entry.$2,
          color: _colorForDay(entry.$1),
          offset: Offset(
            padding + ((entry.$2.lng - minLng) / lngSpan) * usableWidth,
            padding + ((maxLat - entry.$2.lat) / latSpan) * usableHeight,
          ),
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

    return Card(
      child: Padding(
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
            Container(
              height: 240,
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: theme.colorScheme.outlineVariant,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final canvasSize = Size(
                    constraints.maxWidth,
                    constraints.maxHeight,
                  );
                  final projectedStops = _projectStops(canvasSize);
                  final selectedStop = _resolveSelectedStop(projectedStops);

                  return InteractiveViewer(
                    minScale: 0.8,
                    maxScale: 4.0,
                    child: SizedBox(
                      width: canvasSize.width,
                      height: canvasSize.height,
                      child: Stack(
                        children: [
                          CustomPaint(
                            key: const Key('itinerary-route-map-canvas'),
                            size: canvasSize,
                            painter: _ItineraryPathPainter(
                              stops: projectedStops,
                              gridColor: theme.colorScheme.outlineVariant
                                  .withValues(alpha: 0.35),
                            ),
                          ),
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
                                      color:
                                          selectedStop?.markerKey ==
                                              stop.markerKey
                                          ? Colors.amberAccent
                                          : Colors.white,
                                      width:
                                          selectedStop?.markerKey ==
                                              stop.markerKey
                                          ? 3
                                          : 2,
                                    ),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Colors.black26,
                                        blurRadius: 3,
                                        offset: Offset(0, 1),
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
                        ],
                      ),
                    ),
                  );
                },
              ),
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
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0;

    const gridSteps = 4;
    for (var i = 1; i < gridSteps; i++) {
      final dx = (size.width / gridSteps) * i;
      final dy = (size.height / gridSteps) * i;
      canvas.drawLine(Offset(dx, 0), Offset(dx, size.height), gridPaint);
      canvas.drawLine(Offset(0, dy), Offset(size.width, dy), gridPaint);
    }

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
