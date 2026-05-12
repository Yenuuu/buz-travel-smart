import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter/foundation.dart';

// ── Environment Configuration ───────────────────────────────────────────────
String _platformLocalhostUrl(String? configuredUrl) {
  final fallback = defaultTargetPlatform == TargetPlatform.android
      ? "http://10.0.2.2:3000"
      : "http://localhost:3000";

  if (configuredUrl == null || configuredUrl.isEmpty) return fallback;

  // Android emulators reach the host through 10.0.2.2, but web/desktop builds
  // need localhost when both portals run on the same development machine.
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
    return configuredUrl.replaceFirst('10.0.2.2', 'localhost');
  }

  return configuredUrl;
}

List<String> _platformUrls(List<String?> configuredUrls) {
  final normalized = <String>[];
  for (final configuredUrl in configuredUrls) {
    for (final rawUrl in (configuredUrl ?? '').split(',')) {
      final url = _platformLocalhostUrl(rawUrl.trim()).trim();
      if (url.isNotEmpty && !normalized.contains(url)) {
        normalized.add(url);
      }
    }
  }
  return normalized;
}

final String BASE_URL = _platformLocalhostUrl(dotenv.env['API_BASE_URL']);
final List<String> apiBaseUrls = _platformUrls([
  dotenv.env['API_BASE_URL'],
  dotenv.env['API_FALLBACK_URL'],
  dotenv.env['API_FALLBACK_URLS'],
]);
final String GOOGLE_MAPS_API_KEY = dotenv.env['GOOGLE_MAPS_KEY'] ?? "";
final String SOCKET_URL = _platformLocalhostUrl(dotenv.env['SOCKET_URL']);
final List<String> socketUrls = _platformUrls([
  dotenv.env['SOCKET_URL'],
  dotenv.env['SOCKET_FALLBACK_URL'],
  dotenv.env['SOCKET_FALLBACK_URLS'],
]);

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
