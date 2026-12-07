// lib/services/connectable_service.dart
// Hämtar de objekt som en uppgift kan kopplas till: avvikelser,
// händelseanalyser och riskbedömningar.
//
// Fältnamnen skiljer sig mellan entiteterna (avvikelser använder t.ex. a_id och
// heading), och händelseanalyser/riskbedömningar saknade testdata när detta
// skrevs. Därför provas flera tänkbara nycklar i stället för att anta en form.

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:kvalprak_app/services/url_service.dart';
import 'package:kvalprak_app/services/api_service.dart';

class ConnectableEntity {
  final String id;
  final String name;
  final String? subtitle;

  ConnectableEntity({required this.id, required this.name, this.subtitle});
}

class ConnectableService {
  final ApiService _apiService = ApiService();

  // Enligt API-dokumentationen ("Connection IDs Reference") har varje typ sitt
  // eget id-fält. Rätt fält först, sedan några reserver om svaret skulle skilja sig.
  static const Map<String, List<String>> idKeysForType = {
    'deviation': ['a_id', 'id'],
    'riskassessment': ['ra_id', 'id'],
    'eventanalysis': ['event_analysis_id', 'ea_id', 'id'],
    'document': ['document_id', 'id'],
    'checklist': ['page_id', 'id'],
  };

  static const _nameKeys = ['heading', 'name', 'title', 'subject', 'description'];

  Future<List<ConnectableEntity>> _fetch(
    String path,
    String listKey,
    String errorLabel,
    List<String> idKeys,
  ) async {
    final apiHost = await UrlService.getApiHost();
    final url = Uri.parse('https://$apiHost$path');

    final response = await _apiService.get(url);
    if (response.statusCode != 200) {
      throw Exception('$errorLabel (Status: ${response.statusCode})');
    }

    final data = json.decode(response.body);
    final raw = data[listKey];

    final List<dynamic> rows = raw is List
        ? raw
        : (raw is Map<String, dynamic> ? raw.values.toList() : const []);

    final List<ConnectableEntity> result = [];
    for (final row in rows) {
      if (row is! Map<String, dynamic>) continue;

      String id = '';
      for (final k in idKeys) {
        final v = row[k]?.toString();
        if (v != null && v.isNotEmpty) {
          id = v;
          break;
        }
      }
      if (id.isEmpty) continue;

      String name = '';
      for (final k in _nameKeys) {
        final v = row[k]?.toString();
        if (v != null && v.trim().isNotEmpty) {
          name = v.trim();
          break;
        }
      }
      if (name.isEmpty) name = 'Utan rubrik';

      // Datum eller status som extra ledtråd i listan, om det finns.
      final sub = (row['reg_date_one'] ?? row['created_date'] ?? row['status'])?.toString();

      result.add(ConnectableEntity(
        id: id,
        name: name,
        subtitle: (sub != null && sub.trim().isNotEmpty) ? sub : null,
      ));
    }

    debugPrint('Hämtade ${result.length} poster från $path');
    return result;
  }

  Future<List<ConnectableEntity>> getDeviations() => _fetch(
      '/api/deviations', 'deviations', 'Kunde inte ladda avvikelser',
      idKeysForType['deviation']!);

  Future<List<ConnectableEntity>> getEventAnalyses() => _fetch(
      '/api/eventanalyses', 'eventanalyses', 'Kunde inte ladda händelseanalyser',
      idKeysForType['eventanalysis']!);

  Future<List<ConnectableEntity>> getRiskAssessments() => _fetch(
      '/api/riskassessments', 'riskassessments', 'Kunde inte ladda riskbedömningar',
      idKeysForType['riskassessment']!);

  // Hämtar listan för en given kopplingstyp.
  Future<List<ConnectableEntity>> getForType(String connectedType) {
    switch (connectedType) {
      case 'deviation':
        return getDeviations();
      case 'eventanalysis':
        return getEventAnalyses();
      case 'riskassessment':
        return getRiskAssessments();
      default:
        throw Exception('Okänd kopplingstyp: $connectedType');
    }
  }
}
