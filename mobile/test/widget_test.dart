import 'package:flutter_test/flutter_test.dart';
import 'package:geuchik_election/main.dart';

void main() {
  testWidgets('App basic smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const GeuchikApp());
    expect(find.byType(GeuchikApp), findsOneWidget);
  });
}
