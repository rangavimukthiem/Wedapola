import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/jobs/data/job_models.dart';

void main() {
  test('parses nearby job location and server-calculated distance', () {
    final lead = OpenJobLead.fromJson({
      'id': 42,
      'category_name_en': 'Electrical & Wiring',
      'description': 'Repair a faulty switch',
      'location_label': 'Colombo 05',
      'distance_km': 2.4,
      'equipment_provided': 1,
      'near_hazard': 0,
      'urgency': 'HIGH',
    });

    expect(lead.requestId, 42);
    expect(lead.areaName, 'Colombo 05');
    expect(lead.distanceKm, 2.4);
    expect(lead.equipmentProvided, isTrue);
    expect(lead.nearHazard, isFalse);
    expect(lead.urgency, 'HIGH');
  });

  test('does not invent a distance when the API omits it', () {
    final lead = OpenJobLead.fromJson({
      'id': 7,
      'description': 'Repair a leaking tap',
    });

    expect(lead.distanceKm, isNull);
    expect(lead.areaName, 'Job site');
  });
}
