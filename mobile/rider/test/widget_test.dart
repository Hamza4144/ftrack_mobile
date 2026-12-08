import 'package:flutter_test/flutter_test.dart';
import 'package:ftrack_rider/main.dart';

void main() {
  testWidgets('app boots to loading or login', (WidgetTester tester) async {
    await tester.pumpWidget(const FTrackRiderApp());
    await tester.pump();
    // Secure storage has no platform implementation in tests, so startup
    // waits out its timeout and then shows the login screen.
    await tester.pump(const Duration(seconds: 5));

    expect(find.byType(FTrackRiderApp), findsOneWidget);
    expect(find.text('Log In'), findsOneWidget);
  });
}
