import 'package:material_ui/material_ui.dart';
import 'package:travelapp/screens/travel_shell.dart';
import 'package:travelapp/services/external_url_launcher.dart';
import 'package:travelapp/services/favorite_places_store.dart';
import 'package:travelapp/services/itinerary_api_client.dart';
import 'package:travelapp/services/itinerary_snapshot_store.dart';
import 'package:travelapp/services/review_video_controller.dart';
import 'package:travelapp/theme/app_theme.dart';
import 'package:travelapp/widgets/tile_map.dart';

void main() {
  runApp(const TravelApp());
}

class TravelApp extends StatelessWidget {
  const TravelApp({
    super.key,
    this.apiClient,
    this.reviewsApiClient,
    this.destinationsApiClient,
    this.videoControllerFactory,
    this.snapshotStore,
    this.favoritePlacesStore,
    this.externalUrlLauncher,
    this.mapTileSource,
  });

  final ItineraryApiClient? apiClient;
  final PlaceReviewsApiClient? reviewsApiClient;
  final DestinationsApiClient? destinationsApiClient;
  final ReviewVideoControllerFactory? videoControllerFactory;
  final ItinerarySnapshotStore? snapshotStore;
  final FavoritePlacesStore? favoritePlacesStore;
  final ExternalUrlLauncher? externalUrlLauncher;
  final MapTileSource? mapTileSource;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TravelApp',
      theme: AppTheme.auroraMist(),
      darkTheme: AppTheme.nightObsidian(),
      themeMode: ThemeMode.system,
      builder: (context, child) => MapTileScope(
        source: mapTileSource ?? const MapTileSource(),
        child: child!,
      ),
      home: TravelShell(
        apiClient: apiClient ?? HttpItineraryApiClient(),
        reviewsApiClient: reviewsApiClient,
        destinationsApiClient: destinationsApiClient,
        videoControllerFactory: videoControllerFactory,
        snapshotStore: snapshotStore,
        favoritePlacesStore: favoritePlacesStore,
        externalUrlLauncher: externalUrlLauncher,
      ),
    );
  }
}
