import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

class LocationAccessException implements Exception {
  final String message;

  const LocationAccessException(this.message);

  @override
  String toString() => message;
}

class LocationService {
  static Future<Position> getCurrentPosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationAccessException(
        'Turn on device location to use nearby job features.',
      );
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      throw const LocationAccessException(
        'Allow location access to post or find nearby jobs.',
      );
    }
    if (permission == LocationPermission.deniedForever) {
      throw const LocationAccessException(
        'Enable location permission for Wedapola in device settings.',
      );
    }

    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 20),
      ),
    );
  }

  static Future<String> getAreaLabel(Position position) async {
    final placemarks = await Geocoding().placemarkFromCoordinates(
      position.latitude,
      position.longitude,
    );
    if (placemarks.isEmpty) {
      throw const LocationAccessException(
        'Could not identify an area for this location.',
      );
    }

    return formatAreaLabel(placemarks.first);
  }

  static String formatAreaLabel(Placemark placemark) {
    final candidates = [
      placemark.subLocality,
      placemark.locality,
      placemark.subAdministrativeArea,
      placemark.administrativeArea,
    ];
    final parts = <String>[];

    for (final candidate in candidates) {
      final value = candidate?.trim();
      if (value == null ||
          value.isEmpty ||
          parts.any((part) => part.toLowerCase() == value.toLowerCase())) {
        continue;
      }

      parts.add(value);
      if (parts.length == 2) break;
    }

    if (parts.isEmpty) {
      throw const LocationAccessException(
        'Could not identify an area for this location.',
      );
    }

    return parts.join(', ');
  }
}
