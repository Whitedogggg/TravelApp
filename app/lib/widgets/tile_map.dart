import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

/// Basemap tile source (Stadia Maps, see docs/research/map-tile-provider-research.md).
/// Injected at the `TravelApp` root so tests use a fake [tileProvider] with no network.
class MapTileSource {
  const MapTileSource({
    this.apiKey = const String.fromEnvironment('STADIA_API_KEY'),
    this.tileProvider,
  });

  final String apiKey;

  /// Null uses flutter_map's default network provider.
  final TileProvider? tileProvider;

  bool get isConfigured => apiKey.isNotEmpty;

  String urlTemplate(Brightness brightness) {
    final style = brightness == Brightness.dark
        ? 'alidade_smooth_dark'
        : 'alidade_smooth';
    return 'https://tiles.stadiamaps.com/tiles/$style/{z}/{x}/{y}{r}.png?api_key={api_key}';
  }

  static const attribution = '© Stadia Maps © OpenMapTiles © OpenStreetMap';

  static MapTileSource of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MapTileScope>()?.source ??
      const MapTileSource();
}

class MapTileScope extends InheritedWidget {
  const MapTileScope({super.key, required this.source, required super.child});

  final MapTileSource source;

  @override
  bool updateShouldNotify(MapTileScope oldWidget) => source != oldWidget.source;
}

/// One tappable marker on a [TileMapBox]; [child] is ~30x30 and owns its gestures.
class TileMapPin {
  const TileMapPin({required this.point, required this.child});

  final LatLng point;
  final Widget child;
}

/// 240px real-tile map that fits all [pins] on open, or centres on [focus].
class TileMapBox extends StatefulWidget {
  const TileMapBox({
    super.key,
    required this.mapKey,
    required this.pins,
    this.polylines = const [],
    this.focus,
  });

  final Key mapKey;
  final List<TileMapPin> pins;
  final List<Polyline> polylines;
  final LatLng? focus;

  @override
  State<TileMapBox> createState() => _TileMapBoxState();
}

class _TileMapBoxState extends State<TileMapBox> {
  static const double _pinSize = 30;
  static const double _focusZoom = 15;

  final MapController _controller = MapController();
  bool _ready = false;
  // shortcut: stays true until the map is rebuilt; upgrade to retry on reconnect if users ask.
  bool _tilesFailed = false;

  List<LatLng> get _points => [for (final pin in widget.pins) pin.point];

  CameraFit get _fit => CameraFit.coordinates(
    coordinates: _points,
    // Extra top/bottom room clears the status banner and attribution strip.
    padding: const EdgeInsets.fromLTRB(32, 48, 32, 40),
    maxZoom: 16,
  );

  @override
  void didUpdateWidget(covariant TileMapBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_ready) return;
    final focus = widget.focus;
    if (focus != null && focus != oldWidget.focus) {
      _controller.move(focus, _focusZoom);
    } else if (focus == null &&
        _points.isNotEmpty &&
        !listEquals(_points, [for (final p in oldWidget.pins) p.point])) {
      _controller.fitCamera(_fit);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Pins closer than one pin width on screen are fanned out around the
  /// first one, so no numbered marker hides another at the current zoom.
  List<Marker> _markers(MapCamera camera) {
    final groups = <(Offset, List<TileMapPin>)>[];
    for (final pin in widget.pins) {
      final px = camera.projectAtZoom(pin.point);
      final index = groups.indexWhere((g) => (g.$1 - px).distance < _pinSize);
      if (index < 0) {
        groups.add((px, [pin]));
      } else {
        groups[index].$2.add(pin);
      }
    }

    return [
      for (final (_, group) in groups)
        if (group.length == 1)
          Marker(
            point: group.single.point,
            width: _pinSize,
            height: _pinSize,
            child: group.single.child,
          )
        else
          for (var i = 0; i < group.length; i++)
            _fanned(group.first.point, group[i].child, i, group.length),
    ];
  }

  Marker _fanned(LatLng anchor, Widget child, int i, int n) {
    // Radius keeps neighbouring pins on the ring at least one pin width apart.
    final radius = math.max(
      _pinSize * 0.6,
      _pinSize / (2 * math.sin(math.pi / n)),
    );
    final box = _pinSize + 2 * radius;
    final angle = 2 * math.pi * i / n - math.pi / 2;
    return Marker(
      point: anchor,
      width: box,
      height: box,
      // Align keeps hit-testing on the pin only, so the big box never steals taps.
      child: Align(
        alignment: Alignment(math.cos(angle), math.sin(angle)),
        child: SizedBox.square(dimension: _pinSize, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final source = MapTileSource.of(context);
    final focus = widget.focus;
    final message = !source.isConfigured
        ? 'Chưa cấu hình bản đồ'
        : _tilesFailed
        ? 'Cần mạng để xem bản đồ'
        : null;

    return Container(
      key: widget.mapKey,
      height: 240,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          FlutterMap(
            mapController: _controller,
            options: MapOptions(
              initialCenter:
                  focus ??
                  (_points.isEmpty ? const LatLng(16, 107) : _points.first),
              initialZoom: focus != null
                  ? _focusZoom
                  : (_points.isEmpty ? 5 : _focusZoom),
              initialCameraFit: focus == null && _points.length > 1
                  ? _fit
                  : null,
              backgroundColor: theme.colorScheme.surfaceContainerLow,
              onMapReady: () => _ready = true,
            ),
            children: [
              if (source.isConfigured)
                TileLayer(
                  urlTemplate: source.urlTemplate(theme.brightness),
                  additionalOptions: {'api_key': source.apiKey},
                  tileProvider: source.tileProvider,
                  userAgentPackageName: 'com.travelapp.travelapp',
                  retinaMode: RetinaMode.isHighDensity(context),
                  maxZoom: 20,
                  maxNativeZoom: 20,
                  errorTileCallback: (_, _, _) {
                    if (mounted && !_tilesFailed) {
                      setState(() => _tilesFailed = true);
                    }
                  },
                ),
              PolylineLayer(polylines: widget.polylines),
              Builder(
                builder: (context) =>
                    MarkerLayer(markers: _markers(MapCamera.of(context))),
              ),
            ],
          ),
          // Overlays ignore taps so markers underneath stay reachable.
          if (source.isConfigured)
            IgnorePointer(
              child: Align(
                alignment: Alignment.bottomRight,
                child: ColoredBox(
                  color: theme.colorScheme.surface.withValues(alpha: 0.8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    child: Text(
                      MapTileSource.attribution,
                      style: theme.textTheme.labelSmall?.copyWith(fontSize: 10),
                    ),
                  ),
                ),
              ),
            ),
          if (message != null)
            IgnorePointer(
              child: Align(
                alignment: Alignment.topCenter,
                child: Container(
                  margin: const EdgeInsets.all(8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.cloud_off_outlined,
                        size: 16,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          message,
                          style: theme.textTheme.labelMedium,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
