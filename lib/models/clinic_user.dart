// lib/models/clinic_user.dart
// En användare på kliniken (används bl.a. för att välja ansvarig för en uppgift).

class ClinicUser {
  final String userId;
  final String name;
  final String email;
  final String position;

  ClinicUser({
    required this.userId,
    required this.name,
    required this.email,
    required this.position,
  });

  factory ClinicUser.fromJson(Map<String, dynamic> json) {
    return ClinicUser(
      userId: json['user_id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Okänd användare',
      email: json['email']?.toString() ?? '',
      position: json['position']?.toString() ?? '',
    );
  }

  // Namn med e-post inom parentes, för tydlig visning i listor.
  String get displayName => email.isNotEmpty ? '$name ($email)' : name;
}
