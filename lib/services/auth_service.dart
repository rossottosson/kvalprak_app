// lib/services/auth_service.dart

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:kvalprak_app/models/login_result.dart';
import 'package:kvalprak_app/services/url_service.dart';

void logLong(String text, {int chunkSize = 800}) {
  final pattern = RegExp('.{1,$chunkSize}', dotAll: true);
  for (final match in pattern.allMatches(text)) {
    debugPrint(match.group(0));
  }
}

class AuthService {
  final _storage = const FlutterSecureStorage();

  static const String _tokenKey = 'jwt_token';
  static const String _refreshTokenKey = 'refresh_token';
  static const String _emailKey = 'saved_email';
  static const String _passwordKey = 'saved_password';
  static const String _userNameKey = 'user_name';
  static const String _userEmailKey = 'user_email';
  static const String _rememberMeKey = 'remember_me';

  Future<LoginResult> login(String email, String password, {String? otp, bool rememberMe = false}) async {
    try {
      final apiHost = await UrlService.getApiHost();
      final url = Uri.parse('https://$apiHost/api/auth/login');

      final Map<String, String> body = {
        'login_email': email,
        'login_password': password,
      };
      if (otp != null && otp.isNotEmpty) {
        body['otp'] = otp;
      }

      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: json.encode(body),
      ).timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        _debugLogJwtPayload(data['token'], 'VANLIG LOGIN');
        await _storage.write(key: _tokenKey, value: data['token']);
        await _storage.write(key: _refreshTokenKey, value: data['refresh_token']);
        await _storage.write(key: _userNameKey, value: data['name']);
        await _storage.write(key: _userEmailKey, value: data['email']);

        // "Kom ihåg mig" sparar bara e-posten. Lösenordet sparas aldrig på
        // enheten; ett lösenord som sparats av en äldre version raderas.
        await _storage.delete(key: _passwordKey);
        await _storage.write(key: _rememberMeKey, value: rememberMe ? 'true' : 'false');
        if (rememberMe) {
          await _storage.write(key: _emailKey, value: email);
        } else {
          await _storage.delete(key: _emailKey);
        }
        return LoginResult(status: LoginResultStatus.success);
      } else if (response.statusCode == 401) {
        final data = json.decode(response.body);
        if (data['message']?.toString().contains('2FA') ?? false) {
          return LoginResult(status: LoginResultStatus.twoFactorRequired);
        } else {
          return LoginResult(status: LoginResultStatus.failure, errorMessage: "Felaktiga inloggningsuppgifter.");
        }
      } else {
        return LoginResult(status: LoginResultStatus.failure, errorMessage: "Ett okänt fel uppstod (Status ${response.statusCode}).");
      }
    } catch (e) {
      return LoginResult(status: LoginResultStatus.failure, errorMessage: "Kunde inte ansluta till servern.");
    }
  }

  Future<void> logout() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _refreshTokenKey);
    await _storage.delete(key: _userNameKey);
    await _storage.delete(key: _userEmailKey);

    await UrlService.clearSelectedClinic();
    debugPrint('Användare utloggad. Session raderad, sparad e-post bevarad.');
  }

  Future<String?> getCurrentUserName() async {
    return await _storage.read(key: _userNameKey);
  }

  Future<String?> getCurrentUserEmail() async {
    return await _storage.read(key: _userEmailKey);
  }

  // Läser ut inloggad användares id ur JWT-token (används t.ex. för att visa
  // "Mina uppgifter").
  Future<String?> getCurrentUserId() async {
    final token = await _storage.read(key: _tokenKey);
    if (token == null || token.isEmpty) return null;
    try {
      final parts = token.split('.');
      if (parts.length < 2) return null;
      String payload = parts[1];
      switch (payload.length % 4) {
        case 2:
          payload += '==';
          break;
        case 3:
          payload += '=';
          break;
      }
      final data = json.decode(utf8.decode(base64Url.decode(payload)));
      return data['data']?['user_id'] as String?;
    } catch (e) {
      debugPrint('Kunde inte läsa user_id ur token: $e');
      return null;
    }
  }

  Future<String?> getSavedEmail() async {
    return await _storage.read(key: _emailKey);
  }

  // Styr om appen får logga in automatiskt vid start (efter Face ID eller
  // telefonens kod). Utan "Kom ihåg mig" krävs lösenord vid varje start,
  // vilket är rätt val på en delad enhet.
  Future<bool> isRememberMeEnabled() async {
    final flag = await _storage.read(key: _rememberMeKey);
    if (flag != null) return flag == 'true';
    // Inloggningar från äldre versioner saknar flaggan. Där sparades
    // e-posten bara när "Kom ihåg mig" var ikryssad.
    return await getSavedEmail() != null;
  }

  // Raderar den sparade sessionen utan att glömma vald klinik.
  Future<void> clearSession() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _refreshTokenKey);
    await _storage.delete(key: _userNameKey);
    await _storage.delete(key: _userEmailKey);
  }

  // Raderar lösenord som sparats av äldre versioner av appen.
  Future<void> deleteLegacySavedPassword() async {
    await _storage.delete(key: _passwordKey);
  }

  Future<String?> getToken() async {
    return await _storage.read(key: _tokenKey);
  }

  Future<bool> hasSavedRefreshToken() async {
    final token = await _storage.read(key: _refreshTokenKey);
    return token != null && token.isNotEmpty;
  }

  // Pågående förnyelse. Flera anrop som får 401 samtidigt delar på samma
  // förnyelse, annars kan den andra misslyckas och logga ut användaren.
  static Future<String?>? _refreshInFlight;

  Future<String?> trySilentRefreshToken() {
    return _refreshInFlight ??= _refreshToken().whenComplete(() => _refreshInFlight = null);
  }

  Future<String?> _refreshToken() async {
    // E-posten från senaste inloggningen sparas alltid, oavsett "Kom ihåg mig".
    // Den sparade inloggnings-e-posten används i första hand om den finns.
    final email = await getSavedEmail() ?? await _storage.read(key: _userEmailKey);
    final refreshToken = await _storage.read(key: _refreshTokenKey);
    final currentToken = await _storage.read(key: _tokenKey); 
    
    if (email == null || refreshToken == null) return null; // Ändrat till null

    try {
      final apiHost = await UrlService.getApiHost();
      final url = Uri.parse('https://$apiHost/api/auth/refresh'); 

      final response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          if (currentToken != null) 'Authorization': 'Bearer $currentToken',
        },
        body: json.encode({
          'refresh_token': refreshToken, 
          'login_email': email,           
        }),
      ).timeout(const Duration(seconds: 30));

      debugPrint('--- RAW REFRESH RESPONSE ---');
      debugPrint('Status: ${response.statusCode}');
      debugPrint('-----------------------------');

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        
        // Fånga den nya nyckeln i en variabel först!
        String? newToken = data['token'] ?? data['access_token'];
        _debugLogJwtPayload(newToken, 'SILENT REFRESH (Face ID)');
        
        if (newToken != null) {
          await _storage.write(key: _tokenKey, value: newToken);
        }
        
        if (data['refresh_token'] != null) {
          await _storage.write(key: _refreshTokenKey, value: data['refresh_token']);
        }
        
        if (data['name'] != null) {
          await _storage.write(key: _userNameKey, value: data['name']);
        }
        if (data['email'] != null) {
          await _storage.write(key: _userEmailKey, value: data['email']);
        }
        
        // ÄNDRING: Returnera den nya nyckeln direkt till ApiService!
        return newToken; 
      } else {
        return null;
      }
    } catch (e) {
      debugPrint('Kunde inte ansluta till refresh: $e');
      return null;
    }
  }
  void _debugLogJwtPayload(String? token, String source) {
  if (token == null || token.isEmpty) {
    debugPrint('--- JWT [$source]: Ingen token hittades ---');
    return;
  }

  try {
    // En JWT består av tre delar separerade med punkt. Vi vill ha del 2 (index 1).
    final parts = token.split('.');
    if (parts.length < 2) {
      debugPrint('--- JWT [$source]: Ogiltigt token-format ---');
      return;
    }

    String payload = parts[1];
    
    // Base64-strängar i JWT saknar ibland "padding" (=), vi lägger till det om det behövs
    switch (payload.length % 4) {
      case 2: payload += '=='; break;
      case 3: payload += '='; break;
    }

    // Koda av strängen till ren text (JSON)
    final String decodedText = utf8.decode(base64Url.decode(payload));
    
    // Snygga till JSON-strukturen så den blir lättläst i terminalen
    final dynamic jsonObject = json.decode(decodedText);
    final String prettyJson = const JsonEncoder.withIndent('  ').convert(jsonObject);

    debugPrint('\n=============================================');
    debugPrint('     🚨 JWT PAYLOAD FRÅN: $source 🚨');
    debugPrint('=============================================');
    debugPrint(prettyJson);
    debugPrint('=============================================\n');
  } catch (e) {
    debugPrint('Kunde inte avkoda JWT från $source: $e');
  }
}
}