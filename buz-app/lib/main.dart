import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// Import screens
import 'screens/auth/login_screen.dart';
import 'screens/auth/register_screen.dart';
import 'screens/auth/splash_screen.dart';
import 'screens/passenger/home_screen.dart';
import 'screens/passenger/bus_results_screen.dart';
import 'screens/passenger/live_tracking_screen.dart';
import 'screens/passenger/history_screen.dart';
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
import 'screens/safety/safety_dashboard_screen.dart';
import 'screens/safety/post_journey_rating_screen.dart';
import 'screens/chatbot/chatbot_screen.dart';

void main() {
  runApp(const BuzApp());
}

class BuzApp extends StatelessWidget {
  const BuzApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Buz Travel Smart',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primaryColor: const Color(0xFF2563EB),
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2563EB)),
        useMaterial3: true,
        textTheme: GoogleFonts.interTextTheme(Theme.of(context).textTheme),
      ),
      initialRoute: '/splash',
      routes: {
        // Auth
        '/splash': (context) => const SplashScreen(),
        '/login': (context) => const LoginScreen(),
        '/register': (context) => const RegisterScreen(),
        
        // Passenger
        '/passenger-home': (context) => const PassengerHomeScreen(),
        '/bus-results': (context) => const BusResultsScreen(),
        '/live-tracking': (context) => const LiveTrackingScreen(),
        '/history': (context) => const HistoryScreen(),
        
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
        '/active-buses': (context) => const ActiveBusesScreen(),
        '/complaints': (context) => const ComplaintsScreen(),
        
        // Safety
        '/safety-dashboard': (context) => const SafetyDashboardScreen(),
        '/post-journey-rating': (context) => const PostJourneyRatingScreen(),
        
        // Chatbot
        '/chatbot': (context) => const ChatbotScreen(),
      },
    );
  }
}
