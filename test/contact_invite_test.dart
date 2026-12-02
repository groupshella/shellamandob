import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:sixam_mart/features/employee/visits/controllers/store_visits_controller.dart';
import 'package:sixam_mart/features/employee/visits/models/store_contact_model.dart';

Map<String, String> _load(String lang) =>
    (jsonDecode(File('assets/language/$lang.json').readAsStringSync()) as Map)
        .map((k, v) => MapEntry(k.toString(), v.toString()));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    Get.addTranslations({'ar': _load('ar'), 'en': _load('en')});
    Get.locale = const Locale('ar');
  });

  StoreContactModel contact(String role, {String lang = 'ar'}) =>
      StoreContactModel(name: 'أحمد', role: role, phone: '0551234567', preferredLanguage: lang);

  test('each role gets its own invitation kind', () {
    expect(StoreVisitsController.inviteKindForRole('owner'), 'owner');
    expect(StoreVisitsController.inviteKindForRole('manager'), 'owner');
    expect(StoreVisitsController.inviteKindForRole('cashier'), 'marketer');
    expect(StoreVisitsController.inviteKindForRole('worker'), 'marketer');
    expect(StoreVisitsController.inviteKindForRole('other'), 'staff');
    expect(StoreVisitsController.inviteKindForRole('driver'), 'driver');
    expect(StoreVisitsController.inviteKindForRole('marketer'), 'marketer');
  });

  test('owner invite carries the merchant app link, store and code', () {
    final c = StoreVisitsController();
    final msg = c.buildInviteMessage(contact('owner'), code: 'SHX1', storeName: 'مطعم بخارى');
    expect(msg, contains('com.captain.shala'));
    expect(msg, contains('مطعم بخارى'));
    expect(msg, contains('SHX1'));
    expect(msg, isNot(contains('@')));
  });

  test('cashier/worker invite uses the marketer app page, driver invite the Captain app', () {
    final c = StoreVisitsController();
    expect(c.buildInviteMessage(contact('cashier'), code: 'A'), contains('shellafood.com/marketer-app'));
    expect(c.buildInviteMessage(contact('worker'), code: 'A'), contains('shellafood.com/marketer-app'));
    expect(c.buildInviteMessage(contact('other'), code: 'A'), contains('com.food.shala'));
    expect(c.buildInviteMessage(contact('driver'), code: 'A'), contains('com.delivery.shala'));
  });

  test('message follows the contact language; unsupported languages fall back to English', () {
    final c = StoreVisitsController();
    expect(c.buildInviteMessage(contact('cashier', lang: 'en'), code: 'A'), startsWith('Hello'));
    expect(c.buildInviteMessage(contact('cashier', lang: 'ur'), code: 'A'), startsWith('Hello'));
    expect(c.buildInviteMessage(contact('cashier', lang: 'ar'), code: 'A'), startsWith('مرحباً'));
  });

  test('contact json carries the onboarding status', () {
    final m = StoreContactModel.fromJson({
      'id': 1, 'name': 'x', 'role': 'driver', 'phone': '05', 'invite_count': 2,
      'onboarding_status': 'registered', 'registered_as': 'driver', 'visit_store_name': 'محل',
    });
    expect(m.inviteCount, 2);
    expect(m.isRegistered, isTrue);
    expect(m.visitStoreName, 'محل');
    expect(StoreContactModel.fromJson({'name': 'x', 'phone': '05', 'invite_count': 1}).onboardingStatus, 'invited');
  });

  test('marketer invite points to the official marketer-app page, not the unpublished Play id', () {
    final msg = StoreVisitsController().buildInviteMessage(contact('marketer'), code: 'SH1');
    expect(msg, contains('https://shellafood.com/marketer-app'));
    expect(msg, isNot(contains('com.food.shala.marketer')));
  });
}
