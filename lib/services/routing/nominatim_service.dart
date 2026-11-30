import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class Place {
  Place(this.name, this.point);
  final String name;
  final LatLng point;
}

/// Nominatim policy: identify the app, at most one request per second, no autocomplete.
class NominatimService {
  Future<List<Place>> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) return const [];
    final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
      'q': trimmed,
      'format': 'jsonv2',
      'countrycodes': 'bd',
      'limit': '5',
      'accept-language': 'bn,en',
    });
    final response = await http.get(
      uri,
      headers: {'User-Agent': 'PasheAchiStudentApp/1.0 (student-project)'},
    );
    if (response.statusCode != 200) return const [];
    return [
      for (final item in jsonDecode(response.body) as List)
        Place(
          item['display_name'] as String,
          LatLng(double.parse(item['lat'] as String), double.parse(item['lon'] as String)),
        ),
    ];
  }
}
