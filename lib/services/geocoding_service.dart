import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class PlaceSuggestion {
  final String name;
  final LatLng location;

  PlaceSuggestion({required this.name, required this.location});
}

class GeocodingService {
  Future<List<PlaceSuggestion>> searchPlaces(String query) async {
    if (query.isEmpty) return [];
    
    // Viewbox for Ahmedabad (72.4, 23.1, 72.7, 22.9)
    // bounded=0 means it's a priority, not an absolute constraint
    final url = Uri.parse(
      'https://nominatim.openstreetmap.org/search?'
      'format=json&'
      'q=$query&'
      'limit=10&'
      'countrycodes=in&'
      'viewbox=72.4,23.1,72.7,22.9&'
      'bounded=0&'
      'addressdetails=1'
    );
    
    final response = await http.get(url, headers: {
      'User-Agent': 'VoltMate_EV_App',
    });

    if (response.statusCode == 200) {
      final List data = json.decode(response.body);
      return data.map((item) => PlaceSuggestion(
        name: item['display_name'] ?? 'Unknown Location',
        location: LatLng(double.parse(item['lat']), double.parse(item['lon'])),
      )).toList();
    }
    return [];
  }
}
