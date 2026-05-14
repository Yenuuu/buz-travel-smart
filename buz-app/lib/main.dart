import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// Import screens
import 'screens/auth/login_screen.dart';
import 'screens/auth/register_screen.dart';
import 'screens/auth/splash_screen.dart';
import 'screens/auth/email_verification_screen.dart';
import 'screens/auth/forgot_password_screen.dart';
import 'screens/passenger/home_screen.dart';
import 'screens/passenger/bus_results_screen.dart';
import 'screens/passenger/live_tracking_screen.dart';
import 'screens/passenger/history_screen.dart';
import 'screens/passenger/profile_screen.dart';
import 'screens/passenger/edit_profile_screen.dart';
import 'screens/passenger/payment_methods_screen.dart';
import 'screens/passenger/settings_screen.dart';
import 'screens/passenger/support_screen.dart';
import 'screens/booking/bookings_home_screen.dart';
import 'screens/booking/seat_selection_screen.dart';
import 'screens/booking/payment_screen.dart';
import 'screens/booking/confirmation_screen.dart';
import 'screens/booking/my_bookings_screen.dart';
import 'screens/driver/driver_login_screen.dart';
import 'screens/driver/driver_select_screen.dart';
import 'screens/driver/journey_dashboard_screen.dart';
import 'screens/owner/owner_home_screen.dart';
import 'screens/owner/register_bus_screen.dart';
import 'screens/owner/register_driver_screen.dart';
import 'screens/admin/admin_home_screen.dart';
import 'screens/admin/approvals_screen.dart';
import 'screens/admin/routes_screen.dart';
import 'screens/admin/active_buses_screen.dart';
import 'screens/admin/complaints_screen.dart';
import 'screens/admin/fleet_management_screen.dart';
import 'screens/safety/safety_dashboard_screen.dart';
import 'screens/safety/post_journey_rating_screen.dart';
import 'screens/sos_screen.dart';
import 'screens/chatbot/chatbot_screen.dart';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:permission_handler/permission_handler.dart';
import 'constants.dart';
import 'services/notification_service.dart';
import 'services/theme_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  final bool isMobileRuntime = !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  // Set up Global Error Handling
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    debugPrint("Global Flutter Error: ${details.exception}");
  };

  // ── Error Boundary Implementation ──────────────────────────────────────────
  ErrorWidget.builder = (FlutterErrorDetails details) {
    return Material(
      child: Container(
        padding: const EdgeInsets.all(24),
        color: bgSurface,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline_rounded,
                color: Color(0xFFEB5757), size: 64),
            const SizedBox(height: 16),
            Text("Oops! Something went wrong.",
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: textDark)),
            const SizedBox(height: 8),
            Text(
                "We encountered a small technical hitch. Please restart the app.",
                textAlign: TextAlign.center,
                style: TextStyle(color: textMuted)),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () =>
                  {}, // In production, we'd trigger a reload/restart
              style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2D60FF),
                  foregroundColor: Colors.white),
              child: const Text("Go Back"),
            ),
          ],
        ),
      ),
    );
  };

  // Load environment variables
  try {
    await dotenv.load(fileName: ".env");
  } catch (e) {
    debugPrint("Warning: .env file not found. Using defaults.");
  }

  await ThemeService.instance.load();

  // Initialize Firebase (Requires google-services.json for live FCM)
  if (isMobileRuntime) {
    try {
      await Firebase.initializeApp();
    } catch (e) {
      debugPrint("Firebase initialization skipped: ${e.toString()}");
    }
  }

  // ── Runtime Permission Management ──────────────────────────────────────────
  // Required to prevent SecurityException on Android 14+
  if (isMobileRuntime) {
    try {
      await [
        Permission.location,
        Permission.notification,
      ].request();
      debugPrint("Permissions requested successfully.");
    } catch (e) {
      debugPrint("Permission request failed: $e");
    }
  }

  // ── Service Initialization Guards ─────────────────────────────────────────
  if (isMobileRuntime) {
    try {
      await NotificationService().initialize();
    } catch (e) {
      debugPrint("Notification Service failed to initialize: $e");
    }
  }

  runApp(const BuzApp());
}

class BuzApp extends StatelessWidget {
  const BuzApp({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: ThemeService.instance,
      builder: (context, _) {
        final lightTextTheme =
            GoogleFonts.interTextTheme(ThemeData.light().textTheme);
        final darkTextTheme =
            GoogleFonts.interTextTheme(ThemeData.dark().textTheme);

        return MaterialApp(
          title: 'Buz Travel Smart',
          debugShowCheckedModeBanner: false,
          themeMode: ThemeService.instance.themeMode,
          theme: ThemeData(
            primaryColor: const Color(0xFF2563EB),
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF2563EB),
              brightness: Brightness.light,
            ),
            scaffoldBackgroundColor: bgSurface,
            cardColor: bgWhite,
            useMaterial3: true,
            textTheme: lightTextTheme,
            appBarTheme: AppBarTheme(
              backgroundColor: bgWhite,
              foregroundColor: textDark,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              iconTheme: IconThemeData(color: textDark),
            ),
            bottomSheetTheme: BottomSheetThemeData(
              backgroundColor: bgWhite,
              modalBackgroundColor: bgWhite,
              surfaceTintColor: Colors.transparent,
            ),
            dialogTheme: DialogThemeData(
              backgroundColor: bgWhite,
              surfaceTintColor: Colors.transparent,
              titleTextStyle: GoogleFonts.poppins(
                color: textDark,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
              contentTextStyle: GoogleFonts.inter(color: textMuted),
            ),
            dividerTheme: DividerThemeData(color: surfaceBlue),
            inputDecorationTheme: InputDecorationTheme(
              filled: true,
              fillColor: surfaceBlue,
              labelStyle: GoogleFonts.inter(color: textMuted),
              hintStyle: GoogleFonts.inter(color: textMuted),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
            listTileTheme: ListTileThemeData(
              iconColor: textMuted,
              textColor: textDark,
            ),
            snackBarTheme: SnackBarThemeData(
              backgroundColor: textDark,
              contentTextStyle: GoogleFonts.inter(color: bgWhite),
            ),
          ),
          darkTheme: ThemeData(
            primaryColor: const Color(0xFF53E2FF),
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF53E2FF),
              brightness: Brightness.dark,
            ),
            scaffoldBackgroundColor: bgSurface,
            cardColor: bgWhite,
            useMaterial3: true,
            textTheme: darkTextTheme,
            appBarTheme: AppBarTheme(
              backgroundColor: bgWhite,
              foregroundColor: textDark,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              iconTheme: IconThemeData(color: textDark),
            ),
            bottomSheetTheme: BottomSheetThemeData(
              backgroundColor: bgWhite,
              modalBackgroundColor: bgWhite,
              surfaceTintColor: Colors.transparent,
            ),
            dialogTheme: DialogThemeData(
              backgroundColor: bgWhite,
              surfaceTintColor: Colors.transparent,
              titleTextStyle: GoogleFonts.poppins(
                color: textDark,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
              contentTextStyle: GoogleFonts.inter(color: textMuted),
            ),
            dividerTheme: DividerThemeData(color: surfaceBlue),
            inputDecorationTheme: InputDecorationTheme(
              filled: true,
              fillColor: surfaceBlue,
              labelStyle: GoogleFonts.inter(color: textMuted),
              hintStyle: GoogleFonts.inter(color: textMuted),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
            listTileTheme: ListTileThemeData(
              iconColor: textMuted,
              textColor: textDark,
            ),
            snackBarTheme: SnackBarThemeData(
              backgroundColor: bgWhite,
              contentTextStyle: GoogleFonts.inter(color: textDark),
            ),
          ),
          initialRoute: '/splash',
          routes: {
            // Auth
            '/splash': (context) => const SplashScreen(),
            '/login': (context) => const LoginScreen(),
            '/register': (context) => const RegisterScreen(),
            '/verify-email': (context) => const EmailVerificationScreen(),
            '/forgot-password': (context) => const ForgotPasswordScreen(),

            // Passenger
            '/passenger-home': (context) => const PassengerHomeScreen(),
            '/bus-results': (context) => const BusResultsScreen(),
            '/live-tracking': (context) => const LiveTrackingScreen(),
            '/history': (context) => const HistoryScreen(),
            '/profile': (context) => const ProfileScreen(),
            '/edit-profile': (context) => const EditProfileScreen(),
            '/payment-methods': (context) => const PaymentMethodsScreen(),
            '/settings': (context) => const SettingsScreen(),
            '/support': (context) => const SupportScreen(),
            '/sos': (context) => const SosScreen(),

            // Booking
            '/bookings-home': (context) => const BookingsHomeScreen(),
            '/seat-selection': (context) => const SeatSelectionScreen(),
            '/payment': (context) => const PaymentScreen(),
            '/confirmation': (context) => const ConfirmationScreen(),
            '/my-bookings': (context) => const MyBookingsScreen(),

            // Driver
            '/driver-login': (context) => const DriverLoginScreen(),
            '/driver-select': (context) => const DriverSelectScreen(),
            '/journey-dashboard': (context) => const JourneyDashboardScreen(),

            // Owner
            '/owner-home': (context) => const OwnerHomeScreen(),
            '/register-bus': (context) => const RegisterBusScreen(),
            '/register-driver': (context) => const RegisterDriverScreen(),

            // Admin
            '/admin-home': (context) => const AdminHomeScreen(),
            '/approvals': (context) => const ApprovalsScreen(),
            '/routes': (context) => const RoutesScreen(),
            '/fleet-management': (context) => const FleetManagementScreen(),
            '/active-buses': (context) => const ActiveBusesScreen(),
            '/complaints': (context) => const ComplaintsScreen(),

            // Safety
            '/safety-dashboard': (context) => const SafetyDashboardScreen(),
            '/post-journey-rating': (context) =>
                const PostJourneyRatingScreen(),

            // Chatbot
            '/chatbot': (context) => const ChatbotScreen(),
          },
        );
      },
    );
  }
}
