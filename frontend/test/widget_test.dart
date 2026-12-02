import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:psycopia_app/main.dart';

void main() {
  testWidgets('App splash smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: PsycopiaApp()));
    // Pump past the 1200ms splash delay timer
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pumpAndSettle();
    expect(find.byType(PsycopiaApp), findsOneWidget);
  });
}

