import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sixam_mart/features/employee/attendance/models/work_zone_model.dart';

void main() {
  final zone = WorkZoneModel.fromJson(
      jsonDecode(File('test/fixtures/zone_west_riyadh_launch.json').readAsStringSync()) as Map<String, dynamic>);

  bool inside(double lat, double lng) => zone.containsPoint(lat, lng, distanceToCenterMeters: 0);

  test('launch areas are parsed from the zones API', () {
    expect(zone.launchAreas.map((a) => a.name), ['طويق', 'العريجاء']);
    expect(zone.displayName, 'غرب الرياض (طويق، العريجاء)');
  });

  test('Manfuha (inside the old rectangle) is now OUTSIDE', () {
    expect(inside(24.6125, 46.7285), isFalse);
  });

  test('Tuwaiq and Al-Uraija are inside', () {
    expect(inside(24.55969, 46.52715), isTrue); // Tuwaiq centre
    expect(inside(24.6254, 46.65691), isTrue); // Al-Uraija
    expect(inside(24.61318, 46.64653), isTrue); // Al-Uraija Al-Wusta
  });

  test('far away points are outside, even with distance 0 to the centre', () {
    expect(inside(24.7136, 46.6753), isFalse); // central Riyadh
  });
}
