// lib/services/api_service.dart

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:kvalprak_app/services/auth_service.dart';
import 'package:kvalprak_app/services/exceptions.dart';

class ApiService {
  // Så länge väntar appen på svar innan den ger upp och visar ett fel.
  static const Duration defaultTimeout = Duration(seconds: 30);

  final AuthService _authService = AuthService();

  // Gemensam väg för alla anrop: skickar med token, ger upp efter en tidsgräns
  // och förnyar sessionen osynligt en gång om servern svarar 401.
  Future<http.Response> _send(
    Future<http.Response> Function(String? token) request, {
    Duration timeout = defaultTimeout,
    bool expectJson = true,
  }) async {
    try {
      var response = await request(await _authService.getToken()).timeout(timeout);

      if (response.statusCode == 401) {
        debugPrint('Token gick ut under användning! Försöker förnya osynligt i bakgrunden...');
        final newToken = await _authService.trySilentRefreshToken();
        if (newToken == null) throw SessionExpiredException();

        response = await request(newToken).timeout(timeout);

        // Nekas även den nya nyckeln vägrar servern prata med oss, och
        // användaren måste logga in igen.
        if (response.statusCode == 401) {
          debugPrint('Den nya nyckeln nekades också! Kasta ut till login.');
          throw SessionExpiredException();
        }
      }

      if (expectJson && response.statusCode == 200) {
        try {
          json.decode(response.body);
        } catch (e) {
          throw Exception("Servern skickade ett ogiltigt svar (Inte JSON).");
        }
      }

      return response;
    } on TimeoutException {
      throw NetworkException();
    } on SocketException {
      throw NetworkException();
    } on http.ClientException {
      throw NetworkException();
    }
  }

  Map<String, String> _headers(String? token, {bool json = true}) => {
        if (json) 'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      };

  Future<http.Response> get(Uri url) {
    return _send((token) => http.get(url, headers: _headers(token, json: false)));
  }

  // Hämtar en fil (t.ex. en bilaga). Svaret är inte JSON och stora filer får
  // längre tid på sig.
  Future<http.Response> getFile(Uri url, {Duration timeout = const Duration(seconds: 60)}) {
    return _send(
      (token) => http.get(url, headers: _headers(token, json: false)),
      timeout: timeout,
      expectJson: false,
    );
  }

  Future<http.Response> post(Uri url, {Map<String, dynamic>? body}) {
    final encoded = body != null ? json.encode(body) : null;
    return _send((token) => http.post(url, headers: _headers(token), body: encoded));
  }

  Future<http.Response> put(Uri url, {Map<String, dynamic>? body}) {
    final encoded = body != null ? json.encode(body) : null;
    return _send((token) => http.put(url, headers: _headers(token), body: encoded));
  }

  Future<http.Response> delete(Uri url, {Map<String, dynamic>? body}) {
    final encoded = body != null ? json.encode(body) : null;
    return _send((token) => http.delete(url, headers: _headers(token), body: encoded));
  }
}
