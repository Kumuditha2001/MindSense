import 'dart:convert';
import 'package:http/http.dart' as http;
import 'auth_storage.dart';
import 'session_guard.dart';

/// All calls to the Early Detection FastAPI backend go through this class.
/// The Early Detection backend runs on port 8001.
/// 127.0.0.1 works for Chrome and Windows desktop.
/// Android emulator: http://10.0.2.2:8001
/// Real phone: http://<your-laptop-IP>:8001
class ApiService {
  static const String baseUrl = 'http://127.0.0.1:8001';

  static Future<Map<String, dynamic>> signup({
    required String name,
    required String email,
    required String password,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/api/patients/signup'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'name': name, 'email': email, 'password': password}),
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception(_extractError(response));
    }
  }

  static Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/api/patients/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'password': password}),
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception(_extractError(response));
    }
  }

  static Future<void> saveHealthMetric({
    required double heartRate,
    required double sleepHours,
    required double studyHours,
    required int academicStressors,
    required int mentalHealthScore,
    required int stressLevel,
  }) async {
    final token = await AuthStorage.getToken();
    if (token == null) throw Exception('Not logged in');

    final response = await http.post(
      Uri.parse('$baseUrl/api/health-metrics'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({
        'heart_rate': heartRate,
        'sleep_hours': sleepHours,
        'study_hours': studyHours,
        'academic_stressors': academicStressors,
        'mental_health_score': mentalHealthScore,
        'stress_level': stressLevel,
      }),
    );

    await _checkSession(response);
    if (response.statusCode != 200) {
      throw Exception(_extractError(response));
    }
  }

  /// 3-month forecast (30, 60 and 90 days ahead).
  static Future<Map<String, dynamic>> getPrediction() async {
    final token = await AuthStorage.getToken();
    if (token == null) throw Exception('Not logged in');

    final response = await http.get(
      Uri.parse('$baseUrl/api/forecast'),
      headers: {'Authorization': 'Bearer $token'},
    );

    await _checkSession(response);
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception(_extractError(response));
    }
  }

  /// A 401 on a logged-in call means the saved token is not valid any more
  /// (for example it came from a different backend). Log out and show Login.
  static Future<void> _checkSession(http.Response response) async {
    if (response.statusCode == 401) {
      await endSession();
      throw Exception('Your session expired. Please log in again.');
    }
  }

  static String _extractError(http.Response response) {
    try {
      final body = jsonDecode(response.body);
      if (body is Map && body.containsKey('detail')) {
        return body['detail'].toString();
      }
    } catch (_) {}
    return 'Request failed (${response.statusCode})';
  }
}