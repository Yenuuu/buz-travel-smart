import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter/foundation.dart';

// ── Environment Configuration ───────────────────────────────────────────────
final String BASE_URL = dotenv.env['API_BASE_URL'] ??
    (defaultTargetPlatform == TargetPlatform.android
        ? "http://10.0.2.2:3000"
        : "http://localhost:3000");
final String GOOGLE_MAPS_API_KEY = dotenv.env['GOOGLE_MAPS_KEY'] ?? "";
final String SOCKET_URL = dotenv.env['SOCKET_URL'] ?? BASE_URL;

// ── Core Brand Colors ────────────────────────────────────────────────────────
const Color primaryBlue      = Color(0xFF2D60FF); // Vivid primary blue
const Color primaryLightBlue = Color(0xFF53E2FF); // Bright azure blue
const Color secondaryBlue    = Color(0xFF508EF5);
const Color bgWhite          = Color(0xFFFFFFFF);
const Color bgSurface        = Color(0xFFF8F9FF); // App background (subtle blue tint)
const Color surfaceBlue      = Color(0xFFF0F4FF);
const Color cardBg           = Color(0xFFFFFFFF);

// ── Text Colors ───────────────────────────────────────────────────────────────
const Color textDark  = Color(0xFF1B2130);
const Color textMuted = Color(0xFF7D8494);
const Color textLight = Color(0xFF94A3B8);

// ── Semantic Colors ───────────────────────────────────────────────────────────
const Color sosRed       = Color(0xFFEB5757);
const Color successGreen = Color(0xFF27AE60);
const Color warningAmber = Color(0xFFF59E0B);
const Color busOrange    = Color(0xFFF2994A);

// ── Gradients ─────────────────────────────────────────────────────────────────
const LinearGradient primaryGradient = LinearGradient(
  colors: [primaryBlue, primaryLightBlue],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);
