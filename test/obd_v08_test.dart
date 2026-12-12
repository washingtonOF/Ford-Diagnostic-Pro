import 'package:flutter_test/flutter_test.dart';
import 'package:ford_diagnostic_pro/obd_v08.dart';

void main() {
  test('DTC confirmado', () {
    final codes = parseDtcResponse('43 08 05 28 72 00 00', '03');
    expect(codes.map((c) => c.code), containsAll(['P0805', 'P2872']));
    expect(codes.first.status, 'Confirmado');
  });
  test('DTC com header CAN e frame curto', () {
    expect(parseDtcResponse('7E8 04 43 08 05 00', '03').first.code, 'P0805');
  });
  test('DTC compacto sem espacos', () {
    expect(parseDtcResponse('4308050000', '03').first.code, 'P0805');
  });
  test('PID compactos e CAN', () {
    expect(fuelLevelPercent('412FFF'), closeTo(100, 0.001));
    expect(mafGramsPerSecond('7E8 04 41 10 01 F4'), 5);
  });
  test('DTC pendente e permanente', () {
    expect(parseDtcResponse('47 08 05', '07').first.status, 'Pendente');
    expect(parseDtcResponse('4A 08 05', '0A').first.status, 'Permanente');
  });
  test('Sem dados não inventa códigos', () {
    expect(parseDtcResponse('NO DATA', '03'), isEmpty);
  });
  test('Nível combustível', () {
    expect(fuelLevelPercent('41 2F FF'), closeTo(100, 0.001));
  });
  test('Seleção de combustível altera estimativa', () {
    final gas = fuelLitersPerHour(10, FuelType.gasoline)!;
    final ethanol = fuelLitersPerHour(10, FuelType.ethanol)!;
    expect(ethanol, greaterThan(gas));
  });
  test('Dados ausentes não produzem estimativas', () {
    expect(fuelLitersPerHour(null, FuelType.gasoline), isNull);
    expect(instantaneousKmPerLiter(0, null), isNull);
  });

  test('PID 01A4 decodifica marcha e relacao quando suportado', () {
    final gear = parseTransmissionGear('41 A4 C0 30 07 D3');
    expect(gear, isNotNull);
    expect(gear!.gearSupported, isTrue);
    expect(gear.ratioSupported, isTrue);
    expect(gear.gear, 3);
    expect(gear.ratio, closeTo(2.003, 0.0001));
  });
  test('PID 01A4 nao inventa marcha quando nao suportado', () {
    final gear = parseTransmissionGear('41 A4 00 00 00 00');
    expect(gear, isNotNull);
    expect(gear!.gearSupported, isFalse);
    expect(gear.gear, isNull);
    expect(gear.ratio, isNull);
  });

  test('MAF e consumo', () {
    expect(mafGramsPerSecond('41 10 01 F4'), 5);
    expect(fuelLitersPerHourFromMaf(5), greaterThan(0));
    expect(instantaneousKmPerLiter(60, 5), 12);
  });

  test('Ignora ISO-TP First Frame incompleto para PID', () {
    expect(mafGramsPerSecond('7E8 10 08 41 10 01 F4'), isNull);
  });
  test('Ignora ISO-TP Consecutive Frame isolado para PID', () {
    expect(fuelLevelPercent('7E8 21 2F FF 00 00 00 00'), isNull);
  });
  test('Ignora ISO-TP segmentado incompleto para DTC', () {
    expect(parseDtcResponse('7E8 10 08 43 08 05 28 72', '03'), isEmpty);
  });
  test('PID valido em single frame CAN continua sendo lido', () {
    expect(mafGramsPerSecond('7E8 04 41 10 01 F4'), 5);
  });
  test('Ignora single frame CAN com comprimento anunciado maior que payload', () {
    expect(parseDtcResponse('7E8 08 43 08 05', '03'), isEmpty);
    expect(mafGramsPerSecond('7E8 06 41 10 01 F4'), isNull);
  });
  test('Aceita cabecalho CAN estendido de 29 bits', () {
    expect(mafGramsPerSecond('18DAF110 04 41 10 01 F4'), 5);
  });
  test('Ignora resposta PID truncada', () {
    expect(mafGramsPerSecond('41 10 01'), isNull);
  });
}
