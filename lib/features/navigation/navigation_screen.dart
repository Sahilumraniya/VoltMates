import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../../services/geocoding_service.dart';
import '../../services/routing_service.dart';
import '../../services/location_service.dart';
import '../shared/location_permission_overlay.dart';
import '../../services/ble_service.dart';

class NavigationScreen extends ConsumerStatefulWidget {
  const NavigationScreen({super.key});

  @override
  ConsumerState<NavigationScreen> createState() => _NavigationScreenState();
}

class _NavigationScreenState extends ConsumerState<NavigationScreen> {
  final MapController _mapController = MapController();
  final GeocodingService _geocodingService = GeocodingService();
  final RoutingService _routingService = RoutingService();
  final TextEditingController _searchController = TextEditingController();
  
  LatLng _currentLocation = const LatLng(18.5204, 73.8567); // Pune
  LatLng? _manualStartLocation;
  LatLng? _destinationLocation;
  List<PlaceSuggestion> _suggestions = [];
  List<LatLng> _routePoints = [];
  List<RouteStep> _routeSteps = [];
  int _currentStepIndex = 0;
  double? _distance;
  double? _duration;
  double _heading = 0;
  bool _isFollowing = true;
  Timer? _debounce;
  bool _isSearching = false;
  LocationStatus _locationStatus = LocationStatus.denied;
  StreamSubscription<Position>? _locationSubscription;

  @override
  void initState() {
    super.initState();
    _initLocation();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _debounce?.cancel();
    _locationSubscription?.cancel();
    ref.read(bleServiceProvider).stopRealWorldNavigation();
    super.dispose();
  }

  Future<void> _initLocation() async {
    final status = await LocationService().handlePermission();
    if (mounted) {
      setState(() {
        _locationStatus = status;
      });
    }

    if (status == LocationStatus.granted) {
      _startLiveTracking();
    }
  }

  void _startLiveTracking() {
    _locationSubscription?.cancel();
    _locationSubscription = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 2),
    ).listen((Position position) {
      if (!mounted) return;
      
      final newPos = LatLng(position.latitude, position.longitude);
      final newHeading = position.heading;
      
      setState(() {
        _currentLocation = newPos;
        _heading = newHeading;
        
        if (_isFollowing) {
          // Use post-frame to avoid _debugDoingThisLayout errors
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _mapController.move(newPos, _mapController.camera.zoom);
              _mapController.rotate(360 - newHeading); // Auto-Rotate
            }
          });
        }
      });
      
      _updateTbtNavigation(newPos);
    }, onError: (e) => debugPrint("📡 Location Stream Error: $e"));
  }

  void _updateTbtNavigation(LatLng currentPos) {
    if (_routeSteps.isEmpty || _destinationLocation == null) return;
    
    // Check distance to next step
    if (_currentStepIndex < _routeSteps.length) {
      final nextStep = _routeSteps[_currentStepIndex];
      final distanceToStep = Geolocator.distanceBetween(
        currentPos.latitude, currentPos.longitude, 
        nextStep.location.latitude, nextStep.location.longitude
      );

      // If we are within 20m of the turn, proceed to next step
      if (distanceToStep < 20) {
        setState(() => _currentStepIndex++);
      }

      // Sync with EV
      final ble = ref.read(bleServiceProvider);
      int turnId = _mapManeuverToTurnId(nextStep.maneuver);
      ble.sendNavigationInstruction(turnId, distanceToStep.round());
    }
  }

  int _mapManeuverToTurnId(String maneuver) {
    switch (maneuver.toLowerCase()) {
      case 'turn-left': return 1;
      case 'turn-right': return 2;
      case 'sharp-left': return 3;
      case 'sharp-right': return 4;
      case 'slight-left': return 5;
      case 'slight-right': return 6;
      case 'straight': return 71;
      case 'arrive': return 72;
      default: return 71; // Straight
    }
  }

  void _onSearchChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () async {
      if (query.isEmpty) {
        setState(() => _suggestions = []);
        return;
      }
      setState(() => _isSearching = true);
      final results = await _geocodingService.searchPlaces(query);
      if (mounted) {
        setState(() {
          _suggestions = results;
          _isSearching = false;
        });
      }
    });
  }
  Future<void> _selectDestination(PlaceSuggestion place) async {
    setState(() {
      _suggestions = [];
      _searchController.text = place.name;
      _destinationLocation = place.location;
    });
    
    final start = _manualStartLocation ?? _currentLocation;
    final routeData = await _routingService.getRoute(start, place.location);
    if (routeData != null && mounted) {
      setState(() {
        _routePoints = routeData.polyline;
        _routeSteps = routeData.steps;
        _currentStepIndex = 0;
        _distance = routeData.distance;
        _duration = routeData.duration;
      });
      
      // Fit map to show both points
      _mapController.move(place.location, 14);
    }
    
    if (!mounted) return;
    
    // Clear suggestions and hide keyboard
    setState(() => _suggestions = []);
    FocusScope.of(context).unfocus();
  }

  void _selectManualPoint(LatLng point) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Theme.of(this.context).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Set Point As', style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      setState(() => _manualStartLocation = point);
                      if (_destinationLocation != null) _calculateRouteFromPoints();
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.trip_origin_rounded),
                    label: const Text('Start'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                      foregroundColor: AppColors.primary,
                      elevation: 0,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      _selectDestination(PlaceSuggestion(
                        name: "Manual Destination",
                        location: point,
                      ));
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.location_on_rounded),
                    label: const Text('Destination'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Future<void> _calculateRouteFromPoints() async {
    if (_destinationLocation == null) return;
    final start = _manualStartLocation ?? _currentLocation;
    final routeData = await _routingService.getRoute(start, _destinationLocation!);
    if (routeData != null && mounted) {
      setState(() {
        _routePoints = routeData.polyline;
        _routeSteps = routeData.steps;
        _currentStepIndex = 0;
        _distance = routeData.distance;
        _duration = routeData.duration;
      });
    }
  }

  void _clearNavigation() {
    setState(() {
      _routePoints = [];
      _distance = null;
      _duration = null;
      _searchController.clear();
      _suggestions = [];
      _manualStartLocation = null;
      _destinationLocation = null;
    });
    FocusScope.of(context).unfocus();
    _mapController.move(_currentLocation, 15);
  }

  @override
  Widget build(BuildContext context) {

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _currentLocation,
              initialZoom: 15,
              maxZoom: 18,
              minZoom: 3,
              onLongPress: (tapPosition, point) => _selectManualPoint(point),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.example.voltmate',
              ),
              if (_locationStatus == LocationStatus.granted) ...[
                if (_routePoints.isNotEmpty)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: _routePoints,
                        color: AppColors.primary,
                        strokeWidth: 5,
                      ),
                    ],
                  ),
                MarkerLayer(
                  markers: [
                    // Current Location
                    Marker(
                      point: _currentLocation,
                      width: 40,
                      height: 40,
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.2),
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.primary, width: 2),
                        ),
                        child: Center(
                          child: Transform.rotate(
                            angle: _heading * (3.14159 / 180),
                            child: const Icon(Icons.navigation_rounded, color: AppColors.primary, size: 20),
                          ),
                        ),
                      ),
                    ),
                    // Manual Start if set
                    if (_manualStartLocation != null)
                      Marker(
                        point: _manualStartLocation!,
                        width: 40,
                        height: 40,
                        child: const Icon(Icons.trip_origin_rounded, color: AppColors.primary, size: 40),
                      ),
                    // Destination if set
                    if (_destinationLocation != null)
                      Marker(
                        point: _destinationLocation!,
                        width: 40,
                        height: 40,
                        child: const Icon(Icons.location_on_rounded, color: Colors.red, size: 40),
                      ),
                  ],
                ),
              ],
            ],
          ),
          
          if (_locationStatus != LocationStatus.granted)
            Center(
              child: LocationPermissionOverlay(
                status: _locationStatus,
                onRetry: _initLocation,
                onOpenSettings: () async {
                  if (_locationStatus == LocationStatus.disabled) {
                    await LocationService().openLocationSettings();
                  } else {
                    await LocationService().openAppSettings();
                  }
                  // Check again when coming back
                  _initLocation();
                },
              ),
            ),

          if (_locationStatus == LocationStatus.granted) ...[
            // Navigation Form (Search + TBT)
            Positioned(
              top: MediaQuery.of(context).padding.top + 10,
              left: 16,
              right: 16,
              child: _buildNavigationForm(),
            ),

            // Route Info Card
            if (_distance != null)
              Positioned(
                bottom: 120,
                left: 20,
                right: 20,
                child: _buildRouteInfoCard(),
              ),

            // Floating Action Buttons
            Positioned(
              bottom: 30,
              right: 20,
              child: Column(
                children: [
                  _buildMapActionBtn(_isFollowing ? Icons.navigation_rounded : Icons.explore_outlined, () {
                    setState(() => _isFollowing = !_isFollowing);
                    if (_isFollowing) {
                       _mapController.move(_currentLocation, _mapController.camera.zoom);
                       _mapController.rotate(360 - _heading);
                    } else {
                       _mapController.rotate(0);
                    }
                  }, color: _isFollowing ? AppColors.primary : Colors.grey),
                  const SizedBox(height: 12),
                  _buildMapActionBtn(Icons.my_location_rounded, () {
                    _mapController.move(_currentLocation, 15);
                    setState(() => _isFollowing = true);
                  }),
                  if (_routePoints.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _buildMapActionBtn(Icons.close_rounded, _clearNavigation, color: Colors.red),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildNavigationForm() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildSearchCard(),
        if (_suggestions.isNotEmpty || _isSearching)
          _buildSuggestionsList(),
        if (_routePoints.isNotEmpty && _currentStepIndex < _routeSteps.length && _suggestions.isEmpty)
          _buildTbtOverlay(),
      ],
    );
  }

  Widget _buildSearchCard() {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.15), blurRadius: 30, offset: const Offset(0, 10))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildSearchField(
            controller: TextEditingController(text: _manualStartLocation != null ? "Manual Start" : "Current Location"),
            hint: "Starting point...",
            icon: Icons.trip_origin_rounded,
            iconColor: AppColors.primary,
            readOnly: true,
            onTap: () {
              // Reset manual start to use current location
              setState(() {
                _manualStartLocation = null;
                if (_destinationLocation != null) _calculateRouteFromPoints();
              });
            },
          ),
          Divider(height: 1, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.05), indent: 50),
          _buildSearchField(
            controller: _searchController,
            hint: "Where to?",
            icon: Icons.location_on_rounded,
            iconColor: Colors.red,
            onChanged: _onSearchChanged,
          ),
        ],
      ),
    );
  }

  Widget _buildSearchField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    required Color iconColor,
    void Function(String)? onChanged,
    VoidCallback? onTap,
    bool readOnly = false,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              Icon(icon, color: iconColor, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: controller,
                  onChanged: onChanged,
                  readOnly: readOnly,
                  onTap: onTap,
                  style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 15),
                  decoration: InputDecoration(
                    hintText: hint,
                    hintStyle: GoogleFonts.inter(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3), fontWeight: FontWeight.w500),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              if (onChanged != null && _isSearching)
                const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSuggestionsList() {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      constraints: const BoxConstraints(maxHeight: 250),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.1), blurRadius: 20, offset: const Offset(0, 10))],
      ),
      child: ListView.separated(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: _suggestions.length,
        separatorBuilder: (context, index) => Divider(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.05)),
        itemBuilder: (context, index) {
          final suggestion = _suggestions[index];
          return ListTile(
            leading: const Icon(Icons.location_on_outlined, color: AppColors.textSecondary),
            title: Text(suggestion.name, style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w500), maxLines: 1, overflow: TextOverflow.ellipsis),
            onTap: () => _selectDestination(suggestion),
          );
        },
      ),
    );
  }

  Widget _buildTbtOverlay() {
    final step = _routeSteps[_currentStepIndex];
    final distanceToStep = Geolocator.distanceBetween(
      _currentLocation.latitude, _currentLocation.longitude,
      step.location.latitude, step.location.longitude
    );

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: AppColors.primary.withValues(alpha: 0.3), blurRadius: 20, offset: const Offset(0, 5))],
      ),
      child: Row(
        children: [
          Icon(_getTurnIcon(step.maneuver), color: Colors.white, size: 32),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(step.instruction, style: GoogleFonts.inter(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                Text('In ${distanceToStep.round()}m', style: GoogleFonts.inter(color: Colors.white.withValues(alpha: 0.8), fontWeight: FontWeight.w500, fontSize: 14)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  IconData _getTurnIcon(String maneuver) {
    switch (maneuver.toLowerCase()) {
      case 'turn-left': return Icons.turn_left_rounded;
      case 'turn-right': return Icons.turn_right_rounded;
      case 'sharp-left': return Icons.turn_sharp_left_rounded;
      case 'sharp-right': return Icons.turn_sharp_right_rounded;
      case 'arrive': return Icons.flag_rounded;
      default: return Icons.straight_rounded;
    }
  }

  Widget _buildRouteInfoCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.1), blurRadius: 20, offset: const Offset(0, 10))],
      ),
      child: Material(
        color: Colors.transparent,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(16)),
                  child: const Icon(Icons.navigation_rounded, color: AppColors.primary),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${_distance?.toStringAsFixed(1)} KM', style: GoogleFonts.inter(fontWeight: FontWeight.w800, fontSize: 18)),
                      Text('${_duration?.toStringAsFixed(0)} mins via OSRM', style: GoogleFonts.inter(color: AppColors.textSecondary, fontSize: 13, fontWeight: FontWeight.w500)),
                    ],
                  ),
                ),
                ElevatedButton(
                  onPressed: () {},
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    elevation: 0,
                  ),
                  child: const Text('Start'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMapActionBtn(IconData icon, VoidCallback onTap, {Color? color}) {
    return FloatingActionButton(
      heroTag: null,
      onPressed: onTap,
      backgroundColor: Theme.of(context).colorScheme.surface,
      foregroundColor: color ?? AppColors.primary,
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Icon(icon),
    );
  }
}
