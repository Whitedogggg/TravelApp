import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travelapp/main.dart';

void main() {
  testWidgets('TravelApp skeleton smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const TravelApp());

    expect(find.text('TravelApp'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('Counter increments smoke test'), findsNothing);
  });
}
