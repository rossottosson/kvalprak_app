class SessionExpiredException implements Exception {
  final String message = "Sessionen har löpt ut.";
}

// Kastas när servern inte går att nå eller inte svarar i tid. Texten visas
// direkt för användaren.
class NetworkException implements Exception {
  final String message = "Kunde inte nå servern. Kontrollera din anslutning och försök igen.";

  @override
  String toString() => message;
}
