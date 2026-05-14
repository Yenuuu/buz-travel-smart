import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter/foundation.dart';
import 'services/theme_service.dart';

// ── Environment Configuration ───────────────────────────────────────────────
String _platformLocalhostUrl(String? configuredUrl) {
  final fallback = defaultTargetPlatform == TargetPlatform.android
      ? "http://127.0.0.1:3000"
      : "http://localhost:3000";

  if (configuredUrl == null || configuredUrl.isEmpty) return fallback;

  // Android emulators reach the host through 10.0.2.2, but web/desktop builds
  // need localhost when both portals run on the same development machine.
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
    final uri = Uri.tryParse(configuredUrl);
    if (uri != null && _isLocalNetworkHost(uri.host)) {
      return uri.replace(host: 'localhost').toString();
    }
  }

  return configuredUrl;
}

bool _isLocalNetworkHost(String host) {
  if (host == 'localhost' || host == '127.0.0.1' || host == '0.0.0.0') {
    return true;
  }
  if (host == '10.0.2.2') return true;
  if (host.startsWith('10.')) return true;
  if (host.startsWith('192.168.')) return true;

  final parts = host.split('.');
  if (parts.length == 4 && parts[0] == '172') {
    final secondOctet = int.tryParse(parts[1]);
    return secondOctet != null && secondOctet >= 16 && secondOctet <= 31;
  }

  return false;
}

int _portFromConfiguredUrls(List<String?> configuredUrls) {
  for (final configuredUrl in configuredUrls) {
    for (final rawUrl in (configuredUrl ?? '').split(',')) {
      final uri = Uri.tryParse(rawUrl.trim());
      if (uri != null && uri.hasPort) return uri.port;
    }
  }
  return 3000;
}

List<String> _platformDefaultUrls(int port) {
  if (defaultTargetPlatform == TargetPlatform.android) {
    return [
      'http://127.0.0.1:$port',
      'http://localhost:$port',
      'http://10.0.2.2:$port',
    ];
  }

  return [
    'http://localhost:$port',
    'http://127.0.0.1:$port',
  ];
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

  for (final url
      in _platformDefaultUrls(_portFromConfiguredUrls(configuredUrls))) {
    if (!normalized.contains(url)) normalized.add(url);
  }

  return normalized;
}

final List<String> apiBaseUrls = _platformUrls([
  dotenv.env['API_BASE_URL'],
  dotenv.env['API_FALLBACK_URL'],
  dotenv.env['API_FALLBACK_URLS'],
]);
final String BASE_URL = apiBaseUrls.first;
final String GOOGLE_MAPS_API_KEY = dotenv.env['GOOGLE_MAPS_KEY'] ?? "";
final List<String> socketUrls = _platformUrls([
  dotenv.env['SOCKET_URL'],
  dotenv.env['SOCKET_FALLBACK_URL'],
  dotenv.env['SOCKET_FALLBACK_URLS'],
  dotenv.env['API_BASE_URL'],
  dotenv.env['API_FALLBACK_URL'],
  dotenv.env['API_FALLBACK_URLS'],
]);
final String SOCKET_URL = socketUrls.first;

// BuZ administration contact details used across support and owner/admin notices.
const String buzAdminName = 'BuZ Administration';
const String buzAdminLocation = 'Colombo';
const String buzAdminContactNo = '0725303864';
const String buzAdminEmail = 'contactus@buz.lk';
const String buzAdminContactSummary =
    'BuZ Administration\nLocation: Colombo\nContact No: 0725303864\nEmail: contactus@buz.lk';

// ── Core Brand Colors ────────────────────────────────────────────────────────
const Color primaryBlue = Color(0xFF2D60FF); // Vivid primary blue
const Color primaryLightBlue = Color(0xFF53E2FF); // Bright azure blue
const Color secondaryBlue = Color(0xFF508EF5);
Color get bgWhite =>
    ThemeService.instance.isDarkMode ? const Color(0xFF111827) : Colors.white;
Color get bgSurface => ThemeService.instance.isDarkMode
    ? const Color(0xFF0F172A)
    : const Color(0xFFF8F9FF);
Color get surfaceBlue => ThemeService.instance.isDarkMode
    ? const Color(0xFF1E293B)
    : const Color(0xFFF0F4FF);
Color get cardBg => bgWhite;

// ── Text Colors ───────────────────────────────────────────────────────────────
Color get textDark => ThemeService.instance.isDarkMode
    ? const Color(0xFFF8FAFC)
    : const Color(0xFF1B2130);
Color get textMuted => ThemeService.instance.isDarkMode
    ? const Color(0xFFCBD5E1)
    : const Color(0xFF7D8494);
Color get textLight => const Color(0xFF94A3B8);

// ── Semantic Colors ───────────────────────────────────────────────────────────
const Color sosRed = Color(0xFFEB5757);
const Color successGreen = Color(0xFF27AE60);
const Color warningAmber = Color(0xFFF59E0B);
const Color busOrange = Color(0xFFF2994A);

// ── Gradients ─────────────────────────────────────────────────────────────────
const LinearGradient primaryGradient = LinearGradient(
  colors: [primaryBlue, primaryLightBlue],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);
