// Purpose: Selects the correct backend URL for Chrome, emulator, and physical phone testing.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../constants.dart';

class BackendClient {
  static const Duration _timeout = Duration(seconds: 4);
  static String? lastSuccessfulBaseUrl;

  static Future<http.Response> send(
    Future<http.Response> Function(String baseUrl) request, {
    Duration timeout = _timeout,
    bool retryOnTimeout = true,
  }) async {
    Object? lastError;
    final preferredUrls = <String>[
      if (lastSuccessfulBaseUrl != null) lastSuccessfulBaseUrl!,
      ...apiBaseUrls,
    ];

    for (final baseUrl in preferredUrls.toSet()) {
      try {
        final response = await request(baseUrl).timeout(timeout);
        lastSuccessfulBaseUrl = baseUrl;
        debugPrint('Backend base used: $baseUrl');
        return response;
      } on TimeoutException catch (error) {
        lastError = error;
        debugPrint('Backend base timed out [$baseUrl]: $error');
        if (!retryOnTimeout) rethrow;
      } catch (error) {
        lastError = error;
        debugPrint('Backend base failed [$baseUrl]: $error');
      }
    }

    throw lastError ?? Exception('Unable to reach backend');
  }
}
