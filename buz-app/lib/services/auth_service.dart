import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'backend_client.dart';

class AuthService {
  final _storage = const FlutterSecureStorage();

  static const _tokenKey = 'jwt_token';
  static const _userKey = 'user_data';

  Future<void> _saveAuthData(String token, Map<String, dynamic> user) async {
    await _storage.write(key: _tokenKey, value: token);
    await _storage.write(key: _userKey, value: jsonEncode(user));
  }

  Future<void> register(String name, String email, String phone,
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
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final data = jsonDecode(response.body);
      await _saveAuthData(data['token'], data['user']);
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
      _handleHttpError(response);
    }
  }

  void _handleHttpError(http.Response response) {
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
