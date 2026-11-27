import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_iconly/flutter_iconly.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import '../../../../common/controllers/theme_controller.dart';
import '../../../../util/app_constants.dart';
import '../controllers/store_visits_controller.dart';
import '../models/store_visit_model.dart';
import '../widgets/store_approval_sheet.dart';
import 'active_store_visit_screen.dart';
import 'visit_summary_screen.dart';
import 'submit_visit_summary_screen.dart';

class StoreVisitMapScreen extends StatefulWidget {
  final StoreVisitModel? visit;
  final List<StoreVisitModel>? allVisits;

  const StoreVisitMapScreen({
    super.key,
    this.visit,
    this.allVisits,
  });

  @override
  State<StoreVisitMapScreen> createState() => _StoreVisitMapScreenState();
}

class _StoreVisitMapScreenState extends State<StoreVisitMapScreen> {
  static const Color _primaryGreen = Color(0xFF30913F);
  static const LatLng _defaultRiyadhCenter = LatLng(24.7136, 46.6753);

  GoogleMapController? _mapController;
  final Set<Marker> _markers = {};
  final Set<Polyline> _polylines = {};

  Position? _currentPosition;
  StoreVisitModel? _selectedVisit;
  bool _isLoadingGps = false;
  double? _liveDistanceKm;

  bool _isLoadingRoute = false;
  double? _routeDistanceKm;
  String? _routeDurationText;

  @override
  void initState() {
    super.initState();
    _selectedVisit = widget.visit ?? (widget.allVisits != null && widget.allVisits!.isNotEmpty ? widget.allVisits!.first : null);
    _initMarkers();
    _requestGpsPosition();
  }

  LatLng _getVisitLatLng(StoreVisitModel visit) {
    if (visit.latitude != null && visit.longitude != null && visit.latitude != 0 && visit.longitude != 0) {
      return LatLng(visit.latitude!, visit.longitude!);
    }
    return _defaultRiyadhCenter;
  }

  void _initMarkers() {
    _markers.clear();

    if (widget.allVisits != null && widget.allVisits!.isNotEmpty) {
      for (final v in widget.allVisits!) {
        final pos = _getVisitLatLng(v);
        final isSelected = _selectedVisit?.id == v.id;
        final hue = v.visitStatus == StoreVisitStatus.completed
            ? BitmapDescriptor.hueGreen
            : v.visitStatus == StoreVisitStatus.inProgress
                ? BitmapDescriptor.hueOrange
                : BitmapDescriptor.hueAzure;

        _markers.add(
          Marker(
            markerId: MarkerId('visit_${v.id}'),
            position: pos,
            icon: BitmapDescriptor.defaultMarkerWithHue(isSelected ? BitmapDescriptor.hueRed : hue),
            infoWindow: InfoWindow(
              title: v.storeName,
              snippet: v.address.isNotEmpty ? v.address : v.visitStatus.title,
            ),
            onTap: () {
              setState(() {
                _selectedVisit = v;
                _routeDistanceKm = null;
                _routeDurationText = null;
                _computeDistance();
                _updatePolylines();
              });
              _fetchDrivingRoute();
            },
          ),
        );
      }
    } else if (widget.visit != null) {
      final v = widget.visit!;
      final pos = _getVisitLatLng(v);
      _markers.add(
        Marker(
          markerId: MarkerId('visit_${v.id}'),
          position: pos,
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
          infoWindow: InfoWindow(
            title: v.storeName,
            snippet: v.address.isNotEmpty ? v.address : 'specified_store_location'.tr,
          ),
        ),
      );
    }
  }

  Future<void> _requestGpsPosition() async {
    setState(() => _isLoadingGps = true);
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.whileInUse || permission == LocationPermission.always) {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 8),
          ),
        );
        if (mounted) {
          setState(() {
            _currentPosition = pos;
            _computeDistance();
            _updatePolylines();
          });
          _fetchDrivingRoute();
        }
      }
    } catch (e) {
      debugPrint('⚠️ [StoreVisitMapScreen] GPS lookup: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoadingGps = false);
      }
    }
  }

  void _computeDistance() {
    if (_currentPosition == null || _selectedVisit == null) return;
    final pos = _getVisitLatLng(_selectedVisit!);
    final meters = Geolocator.distanceBetween(
      _currentPosition!.latitude,
      _currentPosition!.longitude,
      pos.latitude,
      pos.longitude,
    );
    _liveDistanceKm = meters / 1000.0;
  }

  int _routeRequestId = 0;

  void _updatePolylines() {
    if (_currentPosition == null || _selectedVisit == null) {
      _polylines.clear();
      return;
    }

    final storePos = _getVisitLatLng(_selectedVisit!);
    final userPos = LatLng(_currentPosition!.latitude, _currentPosition!.longitude);

    // Straight line first so something shows immediately, then swapped for
    // the real driving route as soon as Directions API responds.
    _polylines
      ..clear()
      ..add(
        Polyline(
          polylineId: const PolylineId('route_to_store'),
          points: [userPos, storePos],
          color: _primaryGreen.withValues(alpha: 0.4),
          width: 4,
          patterns: [PatternItem.dash(20), PatternItem.gap(10)],
        ),
      );

    _fetchRoutePolyline(userPos, storePos);
  }

  Future<void> _fetchRoutePolyline(LatLng origin, LatLng destination) async {
    final requestId = ++_routeRequestId;
    try {
      final uri = Uri.https('maps.googleapis.com', '/maps/api/directions/json', {
        'origin': '${origin.latitude},${origin.longitude}',
        'destination': '${destination.latitude},${destination.longitude}',
        'mode': 'driving',
        'key': AppConstants.googleMapsApiKey,
      });
      final response = await http.get(uri).timeout(const Duration(seconds: 8));
      if (!mounted || requestId != _routeRequestId) return;
      if (response.statusCode != 200) return;

      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final routes = body['routes'] as List?;
      if (routes == null || routes.isEmpty) return;

      final overviewPolyline = routes.first['overview_polyline']?['points'] as String?;
      if (overviewPolyline == null || overviewPolyline.isEmpty) return;

      final points = _decodePolyline(overviewPolyline);
      if (points.isEmpty) return;

      setState(() {
        _polylines
          ..clear()
          ..add(
            Polyline(
              polylineId: const PolylineId('route_to_store'),
              points: points,
              color: _primaryGreen,
              width: 5,
            ),
          );
      });
    } catch (e) {
      debugPrint('⚠️ [StoreVisitMapScreen] Directions lookup failed, keeping straight line: $e');
    }
  }

  // Replaces the straight-line "as the crow flies" polyline with the real
  // driving route along actual streets, via the Directions API (same Google
  // Maps key already embedded natively). Falls back silently to the straight
  // line already drawn by _updatePolylines() if the request fails.
  Future<void> _fetchDrivingRoute() async {
    if (_currentPosition == null || _selectedVisit == null) return;

    final origin = LatLng(_currentPosition!.latitude, _currentPosition!.longitude);
    final destination = _getVisitLatLng(_selectedVisit!);
    final requestedFor = _selectedVisit;

    setState(() => _isLoadingRoute = true);

    try {
      final uri = Uri.https('maps.googleapis.com', '/maps/api/directions/json', {
        'origin': '${origin.latitude},${origin.longitude}',
        'destination': '${destination.latitude},${destination.longitude}',
        'mode': 'driving',
        'language': 'ar',
        'key': AppConstants.googleMapsApiKey,
      });

      final res = await http.get(uri).timeout(const Duration(seconds: 10));
      if (!mounted || requestedFor?.id != _selectedVisit?.id) return;

      if (res.statusCode == 200) {
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        final routes = body['routes'] as List?;
        if (body['status'] == 'OK' && routes != null && routes.isNotEmpty) {
          final route = routes.first as Map<String, dynamic>;
          final overview = route['overview_polyline']?['points']?.toString();
          final legs = route['legs'] as List?;
          final leg = (legs != null && legs.isNotEmpty) ? legs.first as Map<String, dynamic> : null;

          if (overview != null) {
            setState(() {
              _polylines
                ..clear()
                ..add(Polyline(
                  polylineId: const PolylineId('driving_route'),
                  points: _decodePolyline(overview),
                  color: _primaryGreen,
                  width: 4,
                ));
              if (leg != null) {
                final meters = leg['distance']?['value'];
                if (meters is int) _routeDistanceKm = meters / 1000.0;
                _routeDurationText = leg['duration']?['text']?.toString();
              }
            });
          }
        }
      }
    } catch (e) {
      debugPrint('⚠️ [StoreVisitMapScreen] Directions API error: $e');
    } finally {
      if (mounted) setState(() => _isLoadingRoute = false);
    }
  }

  /// Decodes a Google Maps encoded polyline string into a list of points.
  /// Standard algorithm -- see Google's polyline encoding docs.
  List<LatLng> _decodePolyline(String encoded) {
    final points = <LatLng>[];
    int index = 0, lat = 0, lng = 0;

    while (index < encoded.length) {
      int shift = 0, result = 0, b;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      lat += (result & 1) != 0 ? ~(result >> 1) : (result >> 1);

      shift = 0;
      result = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      lng += (result & 1) != 0 ? ~(result >> 1) : (result >> 1);

      points.add(LatLng(lat / 1e5, lng / 1e5));
    }
    return points;
  }

  void _animateCameraToStore() {
    if (_selectedVisit == null || _mapController == null) return;
    final pos = _getVisitLatLng(_selectedVisit!);
    _mapController!.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(target: pos, zoom: 16.5, tilt: 25),
      ),
    );
  }

  void _animateCameraToUser() {
    if (_currentPosition == null || _mapController == null) return;
    _mapController!.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(
          target: LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
          zoom: 16.5,
        ),
      ),
    );
  }

  void _fitBothPositions() {
    if (_mapController == null || _currentPosition == null || _selectedVisit == null) {
      _animateCameraToStore();
      return;
    }

    final storePos = _getVisitLatLng(_selectedVisit!);
    final userPos = LatLng(_currentPosition!.latitude, _currentPosition!.longitude);

    final southWest = LatLng(
      userPos.latitude < storePos.latitude ? userPos.latitude : storePos.latitude,
      userPos.longitude < storePos.longitude ? userPos.longitude : storePos.longitude,
    );
    final northEast = LatLng(
      userPos.latitude > storePos.latitude ? userPos.latitude : storePos.latitude,
      userPos.longitude > storePos.longitude ? userPos.longitude : storePos.longitude,
    );

    _mapController!.animateCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(southwest: southWest, northeast: northEast),
        70,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GetBuilder<ThemeController>(
      builder: (themeCtrl) {
        final isDark = themeCtrl.darkTheme;
        final cardBg = isDark ? const Color(0xFF1C2028) : Colors.white;
        final darkText = isDark ? Colors.white : const Color(0xFF111827);
        final subText = isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);
        final borderColor = isDark ? const Color(0xFF2C3240) : const Color(0xFFE5E7EB);

        final initialTarget = _selectedVisit != null ? _getVisitLatLng(_selectedVisit!) : _defaultRiyadhCenter;

        return Scaffold(
          body: Stack(
            children: [
              // 1. Native Google Map
              GoogleMap(
                initialCameraPosition: CameraPosition(target: initialTarget, zoom: 15.5),
                myLocationEnabled: true,
                myLocationButtonEnabled: false,
                zoomControlsEnabled: false,
                compassEnabled: true,
                mapToolbarEnabled: false,
                markers: _markers,
                polylines: _polylines,
                onMapCreated: (controller) {
                  _mapController = controller;
                  _fitBothPositions();
                },
                style: isDark ? themeCtrl.darkMap : themeCtrl.lightMap,
              ),

              // 2. Floating Top Header
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(
                    children: [
                      // Back Button
                      Container(
                        decoration: BoxDecoration(
                          color: cardBg,
                          shape: BoxShape.circle,
                          boxShadow: const [
                            BoxShadow(color: Color(0x1A000000), blurRadius: 8, offset: Offset(0, 2)),
                          ],
                        ),
                        child: IconButton(
                          icon: Icon(
                            Directionality.of(context) == TextDirection.rtl
                                ? Icons.arrow_forward_ios_rounded
                                : Icons.arrow_back_ios_new_rounded,
                            size: 18,
                            color: darkText,
                          ),
                          onPressed: () => Get.back(),
                        ),
                      ),
                      const SizedBox(width: 10),

                      // Title Box
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: const [
                              BoxShadow(color: Color(0x1A000000), blurRadius: 8, offset: Offset(0, 2)),
                            ],
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: _primaryGreen.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(Icons.map_rounded, color: _primaryGreen, size: 18),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      _selectedVisit?.storeName ?? 'marketer_visits_map'.tr,
                                      style: TextStyle(
                                        fontFamily: 'Tajawal',
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        color: darkText,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      widget.allVisits != null
                                          ? 'total_visits_colon'.trParams({'count': widget.allVisits!.length.toString()})
                                          : 'specified_store_location'.tr,
                                      style: TextStyle(
                                        fontFamily: 'Tajawal',
                                        fontSize: 11,
                                        color: subText,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // 3. Right Floating Action Controls
              Positioned(
                right: 16,
                top: 130,
                child: Column(
                  children: [
                    // Center on Store
                    _buildFloatingRoundBtn(
                      icon: Icons.store_mall_directory_rounded,
                      tooltip: 'store_location'.tr,
                      cardBg: cardBg,
                      darkText: darkText,
                      onTap: _animateCameraToStore,
                    ),
                    const SizedBox(height: 10),

                    // Center on Marketer GPS
                    Container(
                      decoration: BoxDecoration(
                        color: cardBg,
                        shape: BoxShape.circle,
                        boxShadow: const [
                          BoxShadow(color: Color(0x26000000), blurRadius: 8, offset: Offset(0, 2)),
                        ],
                      ),
                      child: IconButton(
                        icon: _isLoadingGps
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: _primaryGreen),
                              )
                            : Icon(
                                Icons.my_location_rounded,
                                color: _currentPosition != null ? _primaryGreen : darkText,
                                size: 20,
                              ),
                        tooltip: 'my_current_location'.tr,
                        onPressed: () {
                          if (_currentPosition == null) {
                            _requestGpsPosition();
                          } else {
                            _animateCameraToUser();
                          }
                        },
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Fit Both
                    _buildFloatingRoundBtn(
                      icon: Icons.zoom_out_map_rounded,
                      tooltip: 'show_full_distance'.tr,
                      cardBg: cardBg,
                      darkText: darkText,
                      onTap: _fitBothPositions,
                    ),
                  ],
                ),
              ),

              // 4. Bottom Floating Store Details Card
              if (_selectedVisit != null)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 20,
                  child: _buildStoreDetailSheet(
                    visit: _selectedVisit!,
                    cardBg: cardBg,
                    darkText: darkText,
                    subText: subText,
                    borderColor: borderColor,
                    isDark: isDark,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFloatingRoundBtn({
    required IconData icon,
    required String tooltip,
    required Color cardBg,
    required Color darkText,
    required VoidCallback onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        shape: BoxShape.circle,
        boxShadow: const [
          BoxShadow(color: Color(0x26000000), blurRadius: 8, offset: Offset(0, 2)),
        ],
      ),
      child: IconButton(
        icon: Icon(icon, color: darkText, size: 20),
        tooltip: tooltip,
        onPressed: onTap,
      ),
    );
  }

  Widget _buildStoreDetailSheet({
    required StoreVisitModel visit,
    required Color cardBg,
    required Color darkText,
    required Color subText,
    required Color borderColor,
    required bool isDark,
  }) {
    final distText = _routeDistanceKm != null
        ? '${_routeDistanceKm!.toStringAsFixed(1)} ${'km_from_your_location'.tr}'
            '${_routeDurationText != null ? ' · $_routeDurationText' : ''}'
        : _liveDistanceKm != null
            ? '${_liveDistanceKm!.toStringAsFixed(1)} ${'km_from_your_location'.tr}'
            : '${Get.isRegistered<StoreVisitsController>() ? Get.find<StoreVisitsController>().distanceText(visit) : '-'} ${'km_short'.tr}';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: isDark ? Border.all(color: borderColor) : null,
        boxShadow: const [
          BoxShadow(color: Color(0x26000000), blurRadius: 16, offset: Offset(0, 4)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Row
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _primaryGreen.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(IconlyBold.location, color: _primaryGreen, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      visit.storeName,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: darkText,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(IconlyLight.location, size: 13, color: subText),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            visit.address.isNotEmpty ? visit.address : 'address_not_recorded_accurately'.tr,
                            style: TextStyle(
                              fontFamily: 'Tajawal',
                              fontSize: 12,
                              color: subText,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              // Distance Badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF263238) : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_isLoadingRoute && _routeDistanceKm == null)
                      SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(strokeWidth: 1.5, color: subText),
                      )
                    else
                      Icon(IconlyLight.discovery, size: 12, color: subText),
                    const SizedBox(width: 4),
                    Text(
                      distText,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: darkText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),
          Divider(color: borderColor, height: 1),
          const SizedBox(height: 12),

          // Manager Info & Phone
          Row(
            children: [
              if (visit.managerName.isNotEmpty) ...[
                Icon(IconlyLight.profile, size: 14, color: subText),
                const SizedBox(width: 4),
                Text(
                  visit.managerName,
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: darkText,
                  ),
                ),
                const SizedBox(width: 14),
              ],
              if (visit.phone.isNotEmpty) ...[
                Icon(IconlyLight.call, size: 14, color: subText),
                const SizedBox(width: 4),
                Text(
                  visit.phone,
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: darkText,
                  ),
                ),
                const Spacer(),
                InkWell(
                  onTap: () async {
                    final uri = Uri.parse('tel:${visit.phone}');
                    if (await canLaunchUrl(uri)) {
                      await launchUrl(uri);
                    }
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: _primaryGreen.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.phone_in_talk_rounded, size: 14, color: _primaryGreen),
                        const SizedBox(width: 4),
                        Text(
                          'call_action'.tr,
                          style: TextStyle(
                            fontFamily: 'Tajawal',
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: _primaryGreen,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),

          const SizedBox(height: 14),

          // Main Action Button
          Row(
            children: [
              // Copy address button
              if (visit.address.isNotEmpty)
                IconButton(
                  tooltip: 'copy_address'.tr,
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: visit.address));
                    Get.snackbar(
                      'copied'.tr,
                      'store_address_copied_to_clipboard'.tr,
                      snackPosition: SnackPosition.BOTTOM,
                      duration: const Duration(seconds: 2),
                    );
                  },
                  icon: Icon(Icons.copy_rounded, size: 18, color: subText),
                ),
              const SizedBox(width: 4),

              // Navigate / Start Visit Button
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: ElevatedButton(
                    onPressed: () async {
                      final controller = Get.find<StoreVisitsController>();
                      if (visit.visitStatus == StoreVisitStatus.inProgress) {
                        controller.resumeVisit(visit);
                        Get.to(() => ActiveStoreVisitScreen(visit: visit));
                      } else if (visit.visitStatus == StoreVisitStatus.completed) {
                        Get.to(() => SubmitVisitSummaryScreen(visit: visit, isReadOnly: true));
                      } else if (visit.visitStatus == StoreVisitStatus.followUp) {
                        controller.resumeVisit(visit);
                        Get.to(() => VisitSummaryScreen(visit: visit, isReadOnly: false));
                      } else {
                        final approvalPosition = await runStoreApprovalFlow(context, controller, visit);
                        if (approvalPosition == null) return;
                        final success = await controller.startVisit(visit, approvalPosition: approvalPosition);
                        if (success) {
                          Get.to(() => ActiveStoreVisitScreen(visit: visit));
                        }
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _primaryGreen,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      visit.visitStatus == StoreVisitStatus.inProgress
                          ? 'continue_current_visit'.tr
                          : visit.visitStatus == StoreVisitStatus.completed
                              ? 'view_visit_details'.tr
                              : 'start_visit_now'.tr,
                      style: const TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
