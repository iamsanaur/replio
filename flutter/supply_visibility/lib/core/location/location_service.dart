import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// Default: Mumbai — used when permission denied or unavailable.
const kDefaultLat = 19.076;
const kDefaultLng = 72.8777;

Future<({double lat, double lng})> resolveLocation() async {
  try {
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      return (lat: kDefaultLat, lng: kDefaultLng);
    }
    final p = await Geolocator.getCurrentPosition();
    return (lat: p.latitude, lng: p.longitude);
  } catch (e) {
    debugPrint('Location: $e');
    return (lat: kDefaultLat, lng: kDefaultLng);
  }
}
