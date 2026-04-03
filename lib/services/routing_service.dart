import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class RouteStep {
  final String instruction;
  final double distance;
  final String maneuver;
  final LatLng location;

  RouteStep({required this.instruction, required this.distance, required this.maneuver, required this.location});
}

class RouteData {
  final List<LatLng> polyline;
  final List<RouteStep> steps;
  final double distance;
  final double duration;

  RouteData({required this.polyline, required this.steps, required this.distance, required this.duration});
}

class RoutingService {
  Future<RouteData?> getRoute(LatLng start, LatLng end) async {
    final url = Uri.parse('https://router.project-osrm.org/route/v1/driving/${start.longitude},${start.latitude};${end.longitude},${end.latitude}?overview=full&geometries=geojson&steps=true');
    
    final response = await http.get(url, headers: {
      'User-Agent': 'VoltMate_EV_App',
    });

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      if (data['routes'] == null || data['routes'].isEmpty) return null;

      final route = data['routes'][0];
      final geometry = route['geometry']['coordinates'] as List;
      final polyline = geometry.map((coord) => LatLng(coord[1].toDouble(), coord[0].toDouble())).toList();

      final List stepsRaw = route['legs'][0]['steps'];
      final steps = stepsRaw.map((s) {
        final maneuver = s['maneuver'];
        return RouteStep(
          instruction: s['name'] != null && s['name'] != "" 
            ? "Go to ${s['name']}" 
            : "${maneuver['type']} ${maneuver['modifier'] ?? ''}",
          distance: (s['distance'] as num).toDouble(),
          maneuver: maneuver['type'],
          location: LatLng(maneuver['location'][1].toDouble(), maneuver['location'][0].toDouble()),
        );
      }).toList();

      return RouteData(
        polyline: polyline,
        steps: steps,
        distance: (route['distance'] as num).toDouble() / 1000, // KM
        duration: (route['duration'] as num).toDouble() / 60, // Minutes
      );
    }
    return null;
  }
}
