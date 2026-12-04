import 'package:flutter_test/flutter_test.dart';
import 'package:geocoding/geocoding.dart';
import 'package:mobile/core/location/location_service.dart';

void main() {
  group('LocationService.formatAreaLabel', () {
    test('combines the nearest area and locality without duplicates', () {
      final label = LocationService.formatAreaLabel(
        Placemark(
          subLocality: 'Nugegoda',
          locality: 'Colombo',
          subAdministrativeArea: 'Colombo',
          administrativeArea: 'Western Province',
        ),
      );

      expect(label, 'Nugegoda, Colombo');
    });

    test('uses available administrative areas when locality is missing', () {
      final label = LocationService.formatAreaLabel(
        Placemark(
          subAdministrativeArea: 'Gampaha',
          administrativeArea: 'Western Province',
        ),
      );

      expect(label, 'Gampaha, Western Province');
    });

    test('reports when no area is available', () {
      expect(
        () => LocationService.formatAreaLabel(const Placemark()),
        throwsA(isA<LocationAccessException>()),
      );
    });
  });
}
