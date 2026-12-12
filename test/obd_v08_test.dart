import 'package:flutter_test/flutter_test.dart';
import 'package:ford_diagnostic_pro/obd_v08.dart';
import 'package:ford_diagnostic_pro/ford_uds.dart';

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
  test('MAF e consumo', () {
    expect(mafGramsPerSecond('41 10 01 F4'), 5);
    expect(fuelLitersPerHourFromMaf(5), greaterThan(0));
    expect(instantaneousKmPerLiter(60, 5), 12);
  });
  test('VIN multi-quadro ISO-TP', () {
    // 49 02 01 + "9BFZD55J0J1234567" em formato indexado do ELM327.
    const raw = '014\r\n'
        '0: 49 02 01 39 42 46\r\n'
        '1: 5A 44 35 35 4A 30 4A\r\n'
        '2: 31 32 33 34 35 36 37\r\n>';
    expect(decodeVin(raw), '9BFZD55J0J1234567');
  });
  test('VIN invalido nao inventa', () {
    expect(decodeVin('NO DATA'), isNull);
    expect(decodeVin('49 02 01 00 00'), isNull);
  });
  test('Prontidao: MIL acesa, 2 DTCs, monitores', () {
    // A=0x82 (MIL + 2 DTCs), C=0xFF suportados, D=0x01 (1 incompleto).
    final info = parseReadiness('41 01 82 07 FF 01')!;
    expect(info.milOn, isTrue);
    expect(info.dtcCount, 2);
    expect(info.monitorsTotal, 8);
    expect(info.monitorsReady, 7);
  });
  test('UDS DTC do TCM', () {
    // 59 02 mascara=FF, P2872 tipo 00 status 09 (ativo+confirmado).
    final dtcs = parseUdsDtcResponse('59 02 FF 28 72 00 09', 'TCM');
    expect(dtcs.length, 1);
    expect(dtcs.first.code, 'P2872');
    expect(dtcs.first.moduleId, 'TCM');
    expect(dtcs.first.activeNow, isTrue);
    expect(dtcs.first.confirmed, isTrue);
  });
  test('UDS sem DTC e sem resposta', () {
    expect(parseUdsDtcResponse('59 02 FF', 'PCM'), isEmpty);
    expect(parseUdsDtcResponse('NO DATA', 'ABS'), isEmpty);
    expect(udsModuleResponded('NO DATA'), isFalse);
    expect(udsModuleResponded('59 02 FF'), isTrue);
  });
  test('Marcha estimada DPS6', () {
    expect(estimateGear(3000, 116), 6);
    expect(estimateGear(3000, 51), 3);
    expect(estimateGear(2900, 20), 1);
    expect(estimateGear(800, 0), isNull);
    // Relacao entre 5a e 6a: troca em andamento.
    expect(estimateGear(3000, 105), isNull);
  });
}
