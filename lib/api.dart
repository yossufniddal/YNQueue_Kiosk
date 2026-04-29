import 'dart:convert';
import 'package:http/http.dart' as http;

import 'models.dart';

class ApiException implements Exception {
  final int? status;
  final String message;
  ApiException(this.status, this.message);
  @override
  String toString() => 'ApiException(${status ?? '-'}, $message)';
}

class KioskApi {
  final String baseUrl;
  KioskApi(this.baseUrl);

  Uri _uri(String path) {
    final base = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    return Uri.parse('$base$path');
  }

  Future<List<KioskService>> listServices() async {
    final res = await http
        .get(_uri('/api/kiosk/services'))
        .timeout(const Duration(seconds: 6));
    if (res.statusCode != 200) {
      throw ApiException(res.statusCode, _detail(res) ?? 'Failed to load services');
    }
    final list = jsonDecode(res.body) as List<dynamic>;
    return list
        .map((e) => KioskService.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<IssuedTicket> issueTicket(String serviceCode) async {
    final res = await http
        .post(
          _uri('/api/kiosk/tickets'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'service_code': serviceCode}),
        )
        .timeout(const Duration(seconds: 8));
    if (res.statusCode != 200 && res.statusCode != 201) {
      throw ApiException(res.statusCode, _detail(res) ?? 'Failed to issue ticket');
    }
    return IssuedTicket.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  String? _detail(http.Response res) {
    try {
      final body = jsonDecode(res.body);
      if (body is Map && body['detail'] is String) {
        return body['detail'] as String;
      }
    } catch (_) {}
    return null;
  }
}
