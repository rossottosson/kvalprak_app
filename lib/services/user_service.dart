// lib/services/user_service.dart

import 'dart:convert';
import 'package:kvalprak_app/models/clinic_user.dart';
import 'package:kvalprak_app/services/url_service.dart';
import 'package:kvalprak_app/services/api_service.dart';

class UserService {
  final ApiService _apiService = ApiService();

  Future<List<ClinicUser>> getUsers() async {
    final apiHost = await UrlService.getApiHost();
    final url = Uri.parse('https://$apiHost/api/users');

    final response = await _apiService.get(url);

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      final usersJson = data['users'] as List<dynamic>? ?? [];
      return usersJson.map((j) => ClinicUser.fromJson(j)).toList();
    } else {
      throw Exception('Kunde inte ladda användare (Status: ${response.statusCode})');
    }
  }
}
