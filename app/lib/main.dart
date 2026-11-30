import 'package:material_ui/material_ui.dart';
import 'package:travelapp/screens/itinerary_planner_screen.dart';
import 'package:travelapp/services/itinerary_api_client.dart';
import 'package:travelapp/services/itinerary_snapshot_store.dart';
import 'package:travelapp/services/review_video_controller.dart';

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
  });

  final ItineraryApiClient? apiClient;
  final PlaceReviewsApiClient? reviewsApiClient;
  final DestinationsApiClient? destinationsApiClient;
  final ReviewVideoControllerFactory? videoControllerFactory;
  final ItinerarySnapshotStore? snapshotStore;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TravelApp',
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal)),
      home: ItineraryPlannerScreen(
        apiClient: apiClient ?? HttpItineraryApiClient(),
        reviewsApiClient: reviewsApiClient,
        destinationsApiClient: destinationsApiClient,
        videoControllerFactory: videoControllerFactory,
        snapshotStore: snapshotStore,
      ),
    );
  }
}
