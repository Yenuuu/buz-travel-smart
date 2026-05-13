import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../constants.dart';

class BackendClient {
  static const Duration _timeout = Duration(seconds: 4);
  static String? lastSuccessfulBaseUrl;

  static Future<http.Response> send(
    Future<http.Response> Function(String baseUrl) request,
  ) async {
    Object? lastError;
    final preferredUrls = <String>[
      if (lastSuccessfulBaseUrl != null) lastSuccessfulBaseUrl!,
      ...apiBaseUrls,
    ];

    for (final baseUrl in preferredUrls.toSet()) {
      try {
        final response = await request(baseUrl).timeout(_timeout);
        lastSuccessfulBaseUrl = baseUrl;
        debugPrint('Backend base used: $baseUrl');
        return response;
      } catch (error) {
        lastError = error;
        debugPrint('Backend base failed [$baseUrl]: $error');
      }
    }

    throw lastError ?? Exception('Unable to reach backend');
  }
}
