import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../constants.dart';

class BackendClient {
  static const Duration _timeout = Duration(seconds: 8);

  static Future<http.Response> send(
    Future<http.Response> Function(String baseUrl) request,
  ) async {
    Object? lastError;

    for (final baseUrl in apiBaseUrls) {
      try {
        final response = await request(baseUrl).timeout(_timeout);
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
