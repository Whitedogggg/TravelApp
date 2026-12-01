import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Named PostGIS radius preset shared between `Trang chủ` and `Bản đồ`.
class PostgisRadiusOption {
  const PostgisRadiusOption({
    required this.radiusKm,
    required this.label,
    required this.keySuffix,
  });

  final double? radiusKm;
  final String label;
  final String keySuffix;
}

const List<PostgisRadiusOption> kPostgisRadiusOptions = [
  PostgisRadiusOption(radiusKm: null, label: 'Toàn bộ', keySuffix: 'all'),
  PostgisRadiusOption(radiusKm: 3.0, label: '3 km', keySuffix: '3'),
  PostgisRadiusOption(radiusKm: 5.0, label: '5 km', keySuffix: '5'),
  PostgisRadiusOption(radiusKm: 10.0, label: '10 km', keySuffix: '10'),
  PostgisRadiusOption(radiusKm: 20.0, label: '20 km', keySuffix: '20'),
];

/// Projects grounded DB lat/lng coordinates into canvas offsets inside [size].
List<Offset> projectGeoCoordinates(
  List<(double lat, double lng)> coords,
  Size size, {
  double padding = 32.0,
}) {
  if (coords.isEmpty) return const [];

  var minLat = coords.first.$1;
  var maxLat = coords.first.$1;
  var minLng = coords.first.$2;
  var maxLng = coords.first.$2;

  for (final (lat, lng) in coords) {
    minLat = math.min(minLat, lat);
    maxLat = math.max(maxLat, lat);
    minLng = math.min(minLng, lng);
    maxLng = math.max(maxLng, lng);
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

  final usableWidth = math.max(1.0, size.width - padding * 2);
  final usableHeight = math.max(1.0, size.height - padding * 2);
  final latSpan = maxLat - minLat;
  final lngSpan = maxLng - minLng;

  return [
    for (final (lat, lng) in coords)
      Offset(
        padding + ((lng - minLng) / lngSpan) * usableWidth,
        padding + ((maxLat - lat) / latSpan) * usableHeight,
      ),
  ];
}

/// Paints a subtle 4x4 reference grid on offline/grounded coordinate canvases.
void paintMapGrid(Canvas canvas, Size size, Color gridColor) {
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
}

/// Shared zoomable/pannable 240px map canvas box for grounded DB coordinates.
class MapCanvasBox extends StatelessWidget {
  const MapCanvasBox({
    super.key,
    required this.canvasKey,
    required this.painterBuilder,
    required this.markersBuilder,
  });

  final Key canvasKey;
  final CustomPainter Function(Size canvasSize, Color gridColor) painterBuilder;
  final List<Widget> Function(Size canvasSize) markersBuilder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gridColor = theme.colorScheme.outlineVariant.withValues(alpha: 0.35);

    return Container(
      height: 240,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final canvasSize = Size(constraints.maxWidth, constraints.maxHeight);
          return InteractiveViewer(
            minScale: 0.8,
            maxScale: 4.0,
            child: SizedBox(
              width: canvasSize.width,
              height: canvasSize.height,
              child: Stack(
                children: [
                  CustomPaint(
                    key: canvasKey,
                    size: canvasSize,
                    painter: painterBuilder(canvasSize, gridColor),
                  ),
                  ...markersBuilder(canvasSize),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
