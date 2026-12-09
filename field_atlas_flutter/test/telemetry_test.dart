import 'package:field_atlas_companion/models/survey_repository.dart';
import 'package:field_atlas_companion/models/telemetry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ScannerTelemetry', () {
    test('parses v1 SPP telemetry including numeric measurements', () {
      const line =
          '{"protocolVersion":1,"seq":8,"deviceId":"AA01","firmwareVersion":"v8.0","magSensor":"RM3100-SPI","magXG":0.12,"magYG":-0.01,"magZG":0.88,"magDeltaG":0.04,"rxEnvelopeMv":723.0,"rxExcessMv":48.0,"signalPct":67,"anomalyPct":31,"targetHit":true,"mode":"NON-FERROUS","profileId":0,"profileName":"Gold","profileColor":"#FFD700","frequency":10000,"txEnabled":false,"dutyPct":10,"digitalGain":1.5,"rxThresholdMv":80,"classifiedProfileId":0,"similarityPct":74}';
      final state = ScannerTelemetry.tryParse(line);
      expect(state, isNotNull);
      expect(state!.magSensor, 'RM3100-SPI');
      expect(state.signalPct, 67);
      expect(state.profileName, 'Gold');
      expect(state.similarityPct, 74);
      expect(state.targetHit, isTrue);
    });

    test(
        'keeps unavailable sensor measurements null and rejects other protocol versions',
        () {
      final state = ScannerTelemetry.tryParse(
          '{"protocolVersion":1,"magSensor":"NONE","magXG":null,"magDeltaG":null,"signalPct":null,"anomalyPct":null}');
      expect(state, isNotNull);
      expect(state!.magXG, isNull);
      expect(state.signalPct, isNull);
      expect(ScannerTelemetry.tryParse('{"protocolVersion":2}'), isNull);
      expect(ScannerTelemetry.tryParse('not json'), isNull);
    });
  });

  test('exports a CSV with quoted fields and doubled embedded quotes', () {
    final session = SurveySession(
      id: 's1',
      name: 'Test "north"',
      startedAt: DateTime.utc(2026, 1, 1),
      points: [
        SurveyPoint(
            cell: 9,
            value: 42,
            profile: 'Gold',
            sensor: 'RM3100-SPI',
            time: DateTime.utc(2026, 1, 1, 0, 1))
      ],
    );
    final csv = SurveyRepository().toCsv(session);
    expect(csv, contains('"Test ""north"""'));
    expect(csv, contains('"9","42","Gold","RM3100-SPI"'));
  });
}
