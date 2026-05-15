// Purpose: Persists the active passenger boarding session on the device.
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class ActiveBoardingService {
  static const _storage = FlutterSecureStorage();
  static const _key = 'active_boarding_session';

  Future<void> save(Map<String, dynamic> data) async {
    await _storage.write(key: _key, value: jsonEncode(data));
  }

  Future<Map<String, dynamic>?> read() async {
    final value = await _storage.read(key: _key);
    if (value == null || value.isEmpty) return null;

    try {
      final decoded = jsonDecode(value);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      await clear();
    }

    return null;
  }

  Future<void> clear() async {
    await _storage.delete(key: _key);
  }
}
