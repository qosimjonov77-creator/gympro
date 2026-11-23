import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import '../data/store.dart';
import 'notifier.dart';

/// null  -> masofa tekshirilmaydi (zal joylashuvi hali o'rnatilmagan)
/// < 0   -> joylashuvni aniqlab bo'lmadi
/// >= 0  -> zalgacha masofa (metr)
Future<double?> distanceToGym() async {
  if (store.gymLat == null || store.gymLng == null) return null;
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return -1;
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
    if (p == LocationPermission.denied || p == LocationPermission.deniedForever) return -1;
    final pos = await Geolocator.getCurrentPosition();
    return Geolocator.distanceBetween(pos.latitude, pos.longitude, store.gymLat!, store.gymLng!);
  } catch (e) {
    debugPrint('distanceToGym: $e');
    return -1;
  }
}

/// Demo: zal joylashuvini hozirgi joyga o'rnatish (haqiqiyda entrance/current dan keladi)
Future<bool> setGymHere() async {
  try {
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
    if (p == LocationPermission.denied || p == LocationPermission.deniedForever) return false;
    final pos = await Geolocator.getCurrentPosition();
    store.setGym(pos.latitude, pos.longitude);
    return true;
  } catch (e) {
    debugPrint('setGymHere: $e');
    return false;
  }
}

Future<void> requestAppPermissions() async {
  try {
    final p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) await Geolocator.requestPermission();
  } catch (_) {}
  await Notifier.requestPermission();
}

Future<String> locationPermissionLabel() async {
  try {
    final p = await Geolocator.checkPermission();
    return switch (p) {
      LocationPermission.always || LocationPermission.whileInUse => 'Ruxsat berilgan',
      LocationPermission.deniedForever => 'Bloklangan (sozlamalardan yoqing)',
      _ => 'Berilmagan',
    };
  } catch (_) {
    return 'Noma\'lum';
  }
}
