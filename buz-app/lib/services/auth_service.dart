// Purpose: Handles login, registration, OTP verification, password reset, and local auth state.
import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'backend_client.dart';

class EmailVerificationRequiredException implements Exception {
  EmailVerificationRequiredException(this.email, this.message, {this.devOtp});

  final String email;
  final String message;
  final String? devOtp;

  @override
  String toString() => message;
}

class AuthService {
  final _storage = const FlutterSecureStorage();

  static const _tokenKey = 'jwt_token';
  static const _userKey = 'user_data';

  Future<void> _saveAuthData(String token, Map<String, dynamic> user) async {
    await _storage.write(key: _tokenKey, value: token);
    await _storage.write(key: _userKey, value: jsonEncode(user));
  }

  Future<Map<String, dynamic>> register(String name, String email, String phone,
      String password, String role) async {
    final response = await BackendClient.send(
      (baseUrl) => http.post(
        Uri.parse('$baseUrl/api/auth/register'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'name': name,
          'email': email,
          'phone': phone,
          'password': password,
          'role': role,
        }),
      ),
      timeout: const Duration(seconds: 20),
      retryOnTimeout: false,
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return jsonDecode(response.body);
    } else {
      _handleHttpError(response);
    }
  }

  Future<void> login(String email, String password) async {
    final response = await BackendClient.send(
      (baseUrl) => http.post(
        Uri.parse('$baseUrl/api/auth/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email,
          'password': password,
        }),
      ),
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final data = jsonDecode(response.body);
      await _saveAuthData(data['token'], data['user']);
    } else {
      _throwEmailVerificationIfNeeded(response);
      _handleHttpError(response);
    }
  }

  Future<Map<String, dynamic>> verifyEmail(String email, String otp) async {
    final response = await BackendClient.send(
      (baseUrl) => http.post(
        Uri.parse('$baseUrl/api/auth/verify-email'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'otp': otp}),
      ),
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final data = jsonDecode(response.body);
      await _saveAuthData(data['token'], data['user']);
      return data;
    }
    _handleHttpError(response);
  }

  Future<Map<String, dynamic>> resendVerification(String email) async {
    final response = await BackendClient.send(
      (baseUrl) => http.post(
        Uri.parse('$baseUrl/api/auth/resend-verification'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email}),
      ),
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return jsonDecode(response.body);
    }
    _handleHttpError(response);
  }

  Future<Map<String, dynamic>> requestPasswordReset(String email) async {
    final response = await BackendClient.send(
      (baseUrl) => http.post(
        Uri.parse('$baseUrl/api/auth/forgot-password'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email}),
      ),
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return jsonDecode(response.body);
    }
    _handleHttpError(response);
  }

  Future<Map<String, dynamic>> resetPassword(
      String email, String otp, String password) async {
    final response = await BackendClient.send(
      (baseUrl) => http.post(
        Uri.parse('$baseUrl/api/auth/reset-password'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'otp': otp, 'password': password}),
      ),
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return jsonDecode(response.body);
    }
    _handleHttpError(response);
  }

  void _throwEmailVerificationIfNeeded(http.Response response) {
    try {
      final errorBody = jsonDecode(response.body);
      if (errorBody['emailVerificationRequired'] == true) {
        throw EmailVerificationRequiredException(
          errorBody['email']?.toString() ?? '',
          errorBody['error']?.toString() ??
              'Please verify your email before logging in.',
          devOtp: errorBody['devOtp']?.toString(),
        );
      }
    } on EmailVerificationRequiredException {
      rethrow;
    } catch (_) {}
  }

  Never _handleHttpError(http.Response response) {
    String errorMessage = 'Request failed with status: ${response.statusCode}';
    try {
      final errorBody = jsonDecode(response.body);
      if (errorBody['error'] != null) {
        errorMessage = errorBody['error'];
      } else if (errorBody['errors'] != null) {
        errorMessage = errorBody['errors'][0]['msg'] ?? errorMessage;
      }
    } catch (_) {}
    throw Exception(errorMessage);
  }

  Future<void> logout() async {
    await _storage.deleteAll();
  }

  Future<String?> getToken() async {
    return await _storage.read(key: _tokenKey);
  }

  Future<Map<String, dynamic>?> getCurrentUser() async {
    final userDataString = await _storage.read(key: _userKey);
    if (userDataString != null) {
      return jsonDecode(userDataString);
    }
    return null;
  }

  Future<bool> isLoggedIn() async {
    final token = await getToken();
    return token != null && token.isNotEmpty;
  }
}
