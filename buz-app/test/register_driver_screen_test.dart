// Purpose: Tests that the driver registration screen exposes the required document upload fields.
import 'package:buz_app/screens/owner/register_driver_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets(
      'register driver screen shows all required document upload fields',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      routes: {
        '/owner-home': (_) => const Scaffold(body: Text('Owner Home')),
      },
      home: const RegisterDriverScreen(),
    ));

    expect(find.text('NIC Front Side'), findsOneWidget);
    expect(find.text('NIC Back Side'), findsOneWidget);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -450));
    await tester.pumpAndSettle();

    expect(find.text("Driver's License Front Side"), findsOneWidget);
    expect(find.text("Driver's License Back Side"), findsOneWidget);
    expect(
      find.textContaining('Please attach JPG, PNG, or WEBP images'),
      findsOneWidget,
    );
    expect(find.text('Register Driver'), findsWidgets);
  });
}
