// Purpose: Wraps authenticated HTTP calls from Flutter screens to the backend.
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter/material.dart';
import 'auth_service.dart';
import 'backend_client.dart';

class ApiService {
  final AuthService _authService = AuthService();
  // Provide a key or navigator reference to handle global 401s if possible,
  // but for simplicity we will throw an exception or handle it per screen.
  // A global navigation handler could be set up using a root NavigationKey.

  Future<Map<String, String>> _getHeaders() async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
    };
    final token = await _authService.getToken();
    if (token != null) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  void _handleUnauthorized() async {
    await _authService.logout();
    // Assuming you have a way to navigate to login.
    // Usually handled by triggering state changes or using navigatorKey in main.dart
  }

  dynamic _processResponse(http.Response response) {
    debugPrint(
        'API Response [${response.request?.url.path}]: ${response.statusCode}');
    if (response.body.isNotEmpty) {
      debugPrint('Body: ${response.body}');
    }

    if (response.statusCode == 401) {
      _handleUnauthorized();
      throw Exception('Unauthorized');
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (response.body.isNotEmpty) {
        return jsonDecode(response.body);
      }
      return null;
    } else {
      String errorMessage =
          'Request failed with status: ${response.statusCode}';
      try {
        final errorBody = jsonDecode(response.body);
        if (errorBody['error'] != null) {
          errorMessage = errorBody['error'];
        } else if (errorBody['errors'] != null) {
          // express-validator format
          errorMessage = errorBody['errors'][0]['msg'] ?? errorMessage;
        }
      } catch (_) {}
      throw Exception(errorMessage);
    }
  }

  Future<dynamic> get(String endpoint,
      {Map<String, String>? extraHeaders}) async {
    final headers = await _getHeaders();
    if (extraHeaders != null) headers.addAll(extraHeaders);
    try {
      debugPrint('API GET: $endpoint');
      final response = await BackendClient.send(
        (baseUrl) => http.get(Uri.parse('$baseUrl$endpoint'), headers: headers),
      );
      return _processResponse(response);
    } catch (e) {
      debugPrint('API GET Error: $e');
      rethrow;
    }
  }

  Future<dynamic> post(String endpoint, Map<String, dynamic> body,
      {bool ignoreToken = false}) async {
    Map<String, String> headers;
    if (ignoreToken) {
      headers = {'Content-Type': 'application/json'};
      debugPrint('API POST (Tokens Ignored): $endpoint');
    } else {
      headers = await _getHeaders();
      debugPrint('API POST: $endpoint');
    }

    try {
      final response = await BackendClient.send(
        (baseUrl) => http.post(
          Uri.parse('$baseUrl$endpoint'),
          headers: headers,
          body: jsonEncode(body),
        ),
      );
      return _processResponse(response);
    } catch (e) {
      debugPrint('API POST Error: $e');
      rethrow;
    }
  }

  Future<dynamic> patch(String endpoint, Map<String, dynamic> body,
      {Map<String, String>? extraHeaders}) async {
    final headers = await _getHeaders();
    if (extraHeaders != null) headers.addAll(extraHeaders);
    try {
      final response = await BackendClient.send(
        (baseUrl) => http.patch(
          Uri.parse('$baseUrl$endpoint'),
          headers: headers,
          body: jsonEncode(body),
        ),
      );
      return _processResponse(response);
    } catch (e) {
      rethrow;
    }
  }

  Future<dynamic> delete(String endpoint) async {
    final headers = await _getHeaders();
    try {
      final response = await BackendClient.send(
        (baseUrl) => http.delete(
          Uri.parse('$baseUrl$endpoint'),
          headers: headers,
        ),
      );
      return _processResponse(response);
    } catch (e) {
      rethrow;
    }
  }
}
