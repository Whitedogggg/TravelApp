import 'package:material_ui/material_ui.dart';

void main() {
  runApp(const TravelApp());
}

class TravelApp extends StatelessWidget {
  const TravelApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TravelApp',
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal)),
      home: const TravelAppSkeleton(),
    );
  }
}

class TravelAppSkeleton extends StatelessWidget {
  const TravelAppSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('TravelApp')),
      body: const SizedBox.shrink(),
    );
  }
}
