import 'dart:convert';

import 'package:http/http.dart' as http;

/// Result from the adresse.data.gouv.fr API (BAN – Base Adresse Nationale).
class AdresseResult {
  final String label;
  final String? housenumber;
  final String? street;
  final String? postcode;
  final String? city;
  final double lat;
  final double lng;
  final double score;

  const AdresseResult({
    required this.label,
    this.housenumber,
    this.street,
    this.postcode,
    this.city,
    required this.lat,
    required this.lng,
    required this.score,
  });

  factory AdresseResult.fromFeature(Map<String, dynamic> feature) {
    final props = feature['properties'] as Map<String, dynamic>;
    final coords = (feature['geometry'] as Map<String, dynamic>)['coordinates']
        as List<dynamic>;
    return AdresseResult(
      label: props['label'] as String? ?? '',
      housenumber: props['housenumber'] as String?,
      street: props['street'] as String?,
      postcode: props['postcode'] as String?,
      city: props['city'] as String?,
      lng: (coords[0] as num).toDouble(),
      lat: (coords[1] as num).toDouble(),
      score: (props['score'] as num?)?.toDouble() ?? 0,
    );
  }
}

/// Service wrapping the adresse.data.gouv.fr API.
class AdresseGouvService {
  static const _baseUrl = 'api-adresse.data.gouv.fr';

  /// Search addresses by text query (autocomplete).
  static Future<List<AdresseResult>> search(
    String query, {
    int limit = 5,
  }) async {
    if (query.trim().length < 3) return [];

    final uri = Uri.https(_baseUrl, '/search/', {
      'q': query.trim(),
      'limit': '$limit',
      // Prioritize Mayotte results
      'lat': '-12.78',
      'lon': '45.23',
    });

    try {
      final res = await http
          .get(uri)
          .timeout(const Duration(seconds: 5));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final features = data['features'] as List<dynamic>? ?? [];
        return features
            .map((f) =>
                AdresseResult.fromFeature(f as Map<String, dynamic>))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  /// Reverse geocode coordinates to an address.
  static Future<AdresseResult?> reverse({
    required double lat,
    required double lng,
  }) async {
    final uri = Uri.https(_baseUrl, '/reverse/', {
      'lat': lat.toStringAsFixed(6),
      'lon': lng.toStringAsFixed(6),
    });

    try {
      final res = await http
          .get(uri)
          .timeout(const Duration(seconds: 5));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final features = data['features'] as List<dynamic>? ?? [];
        if (features.isNotEmpty) {
          return AdresseResult.fromFeature(
              features.first as Map<String, dynamic>);
        }
      }
    } catch (_) {}
    return null;
  }
}
