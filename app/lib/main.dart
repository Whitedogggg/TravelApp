import 'package:material_ui/material_ui.dart';
import 'package:travelapp/screens/itinerary_planner_screen.dart';
import 'package:travelapp/services/itinerary_api_client.dart';

void main() {
  runApp(const TravelApp());
}

class TravelApp extends StatelessWidget {
  const TravelApp({super.key, this.apiClient});

  final ItineraryApiClient? apiClient;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TravelApp',
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal)),
      home: ItineraryPlannerScreen(
        apiClient: apiClient ?? HttpItineraryApiClient(),
      ),
    );
  }
}
