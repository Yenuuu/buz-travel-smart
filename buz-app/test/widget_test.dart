// Purpose: Smoke-tests that the Flutter app starts at the BuZ splash screen.
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:buz_app/main.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('shows the BuZ splash screen', (WidgetTester tester) async {
    await tester.pumpWidget(const BuzApp());

    expect(find.text('BuZ'), findsOneWidget);
    expect(find.text('SMART BUS TRACKING SYSTEM'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 2300));
    await tester.pump();
  });
}
