class WorkZonePolygonPoint {
  final double latitude;
  final double longitude;
  const WorkZonePolygonPoint(this.latitude, this.longitude);
}

/// A real neighborhood boundary inside a zone (launch phase: Tuwaiq,
/// Al-Uraija). When a zone has launch areas, the marketer must be inside one.
class WorkZoneArea {
  final String name;
  final List<WorkZonePolygonPoint> polygon;
  const WorkZoneArea(this.name, this.polygon);
}

/// Ray-casting point-in-polygon (lat/lng treated as planar; fine at city scale).
bool workZonePointInPolygon(double lat, double lng, List<WorkZonePolygonPoint> poly) {
  if (poly.length < 3) return false;
  bool inside = false;
  for (int i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    final yi = poly[i].latitude, xi = poly[i].longitude;
    final yj = poly[j].latitude, xj = poly[j].longitude;
    if ((yi > lat) != (yj > lat) && lng < (xj - xi) * (lat - yi) / (yj - yi) + xi) {
      inside = !inside;
    }
  }
  return inside;
}

List<WorkZonePolygonPoint> _parseGeoJsonPolygon(dynamic raw) {
  if (raw is Map && raw['type'] == 'Polygon') {
    final coords = raw['coordinates'];
    if (coords is List && coords.isNotEmpty && coords.first is List) {
      // GeoJSON order is [lng, lat] -> flip to LatLng(lat, lng).
      return (coords.first as List)
          .whereType<List>()
          .where((pt) => pt.length >= 2)
          .map((pt) => WorkZonePolygonPoint(
                double.tryParse('${pt[1]}') ?? 0,
                double.tryParse('${pt[0]}') ?? 0,
              ))
          .toList();
    }
  }
  return const [];
}

class WorkZoneModel {
  final int id;
  final String name;
  final int plannedVisits;
  final bool isLocked;
  final double latitude;
  final double longitude;
  final double radiusMeters;
  final bool isAvailable;
  final List<WorkZonePolygonPoint> polygon;
  final List<WorkZoneArea> launchAreas;

  const WorkZoneModel({
    required this.id,
    required this.name,
    required this.plannedVisits,
    this.isLocked = false,
    this.latitude = 24.7136,
    this.longitude = 46.6753,
    this.radiusMeters = 1000,
    this.isAvailable = true,
    this.polygon = const [],
    this.launchAreas = const [],
  });

  /// Inside the work zone: launch areas when present (real neighborhood
  /// boundaries), else the zone polygon, else the legacy radius circle.
  bool containsPoint(double lat, double lng, {required double distanceToCenterMeters}) {
    if (launchAreas.isNotEmpty) {
      return launchAreas.any((a) => workZonePointInPolygon(lat, lng, a.polygon));
    }
    if (polygon.length >= 3) return workZonePointInPolygon(lat, lng, polygon);
    return distanceToCenterMeters <= radiusMeters;
  }

  /// "غرب الرياض (طويق، العريجاء)" when launch areas exist.
  String get displayName =>
      launchAreas.isEmpty ? name : '$name (${launchAreas.map((a) => a.name).join('، ')})';

  WorkZoneModel copyWith({
    int? id,
    String? name,
    int? plannedVisits,
    bool? isLocked,
    double? latitude,
    double? longitude,
    double? radiusMeters,
    bool? isAvailable,
    List<WorkZonePolygonPoint>? polygon,
  }) {
    return WorkZoneModel(
      id: id ?? this.id,
      name: name ?? this.name,
      plannedVisits: plannedVisits ?? this.plannedVisits,
      isLocked: isLocked ?? this.isLocked,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      radiusMeters: radiusMeters ?? this.radiusMeters,
      isAvailable: isAvailable ?? this.isAvailable,
      polygon: polygon ?? this.polygon,
      launchAreas: launchAreas,
    );
  }

  /// Centroid of the polygon (simple average), used to center the map when
  /// the zone has a real polygon but no explicit lat/lng.
  double get polygonCenterLat =>
      polygon.isEmpty ? latitude : polygon.map((p) => p.latitude).reduce((a, b) => a + b) / polygon.length;
  double get polygonCenterLng =>
      polygon.isEmpty ? longitude : polygon.map((p) => p.longitude).reduce((a, b) => a + b) / polygon.length;

  factory WorkZoneModel.fromJson(Map<String, dynamic> json, {int? lockedZoneId}) {
    final int id = int.tryParse('${json['id']}') ?? 0;

    List<WorkZonePolygonPoint> parsedPolygon = const [];
    final rawPolygon = json['polygon'];
    if (rawPolygon is Map && rawPolygon['type'] == 'Polygon') {
      final coords = rawPolygon['coordinates'];
      if (coords is List && coords.isNotEmpty && coords.first is List) {
        // GeoJSON order is [lng, lat] -> flip to LatLng(lat, lng).
        parsedPolygon = (coords.first as List)
            .whereType<List>()
            .where((pt) => pt.length >= 2)
            .map((pt) => WorkZonePolygonPoint(
                  double.tryParse('${pt[1]}') ?? 0,
                  double.tryParse('${pt[0]}') ?? 0,
                ))
            .toList();
      }
    }

    return WorkZoneModel(
      id: id,
      name: (json['name'] ?? json['zone_name'] ?? 'منطقة $id').toString(),
      plannedVisits: int.tryParse('${json['planned_visits'] ?? json['visits_count'] ?? 8}') ?? 8,
      isLocked: lockedZoneId != null && lockedZoneId == id,
      latitude: double.tryParse('${json['latitude'] ?? json['lat'] ?? 24.6500}') ?? 24.6500,
      longitude: double.tryParse('${json['longitude'] ?? json['lng'] ?? 46.6000}') ?? 46.6000,
      radiusMeters: double.tryParse('${json['radius_meters'] ?? json['radius'] ?? 1200}') ?? 1200,
      isAvailable: json['is_available'] is bool ? json['is_available'] as bool : true,
      polygon: parsedPolygon,
      launchAreas: (json['launch_areas'] is List ? json['launch_areas'] as List : const [])
          .whereType<Map>()
          .map((a) => WorkZoneArea((a['name'] ?? '').toString(), _parseGeoJsonPolygon(a['polygon'])))
          .where((a) => a.polygon.length >= 3)
          .toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'planned_visits': plannedVisits,
      'is_locked': isLocked,
      'latitude': latitude,
      'longitude': longitude,
      'radius_meters': radiusMeters,
      'is_available': isAvailable,
    };
  }

  static const List<WorkZoneModel> defaultZones = [
    WorkZoneModel(
      id: 2,
      name: 'غرب الرياض',
      plannedVisits: 8,
      latitude: 24.6500,
      longitude: 46.6000,
      radiusMeters: 1200,
    ),
    WorkZoneModel(
      id: 1,
      name: 'شمال الرياض',
      plannedVisits: 6,
      latitude: 24.8000,
      longitude: 46.6500,
      radiusMeters: 1200,
    ),
    WorkZoneModel(
      id: 3,
      name: 'شرق الرياض',
      plannedVisits: 5,
      latitude: 24.7500,
      longitude: 46.8000,
      radiusMeters: 1200,
    ),
    WorkZoneModel(
      id: 4,
      name: 'جنوب الرياض',
      plannedVisits: 7,
      latitude: 24.6000,
      longitude: 46.7000,
      radiusMeters: 1200,
    ),
    WorkZoneModel(
      id: 5,
      name: 'وسط الرياض',
      plannedVisits: 10,
      latitude: 24.7136,
      longitude: 46.6753,
      radiusMeters: 1500,
    ),
    WorkZoneModel(
      id: 6,
      name: 'غرب جدة',
      plannedVisits: 8,
      latitude: 21.5433,
      longitude: 39.1728,
      radiusMeters: 1200,
    ),
    WorkZoneModel(
      id: 7,
      name: 'شمال جدة',
      plannedVisits: 6,
      latitude: 21.6500,
      longitude: 39.1500,
      radiusMeters: 1200,
    ),
  ];
}
