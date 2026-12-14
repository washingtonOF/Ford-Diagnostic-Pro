import 'package:flutter_test/flutter_test.dart';
import 'package:ford_diagnostic_pro/obd_v08.dart';
import 'package:ford_diagnostic_pro/ford_uds.dart';
import 'package:ford_diagnostic_pro/incrementos.dart';

void main() {
  test('Catalogo DPS6 identifica sensores, embreagens e tambores', () {
    expect(descriptionForDtc('P0715'), contains('I1SS'));
    expect(descriptionForDtc('P0716'), contains('I1SS'));
    expect(descriptionForDtc('P0717'), contains('I1SS'));
    expect(descriptionForDtc('P2765'), contains('I2SS'));
    expect(descriptionForDtc('P2766'), contains('I2SS'));
    expect(descriptionForDtc('P2767'), contains('I2SS'));
    expect(descriptionForDtc('P0720'), contains('OSS'));
    expect(descriptionForDtc('P0805'), contains('ATIC'));
    expect(descriptionForDtc('P087A'), contains('ATIC'));
    expect(descriptionForDtc('P2831'), contains('tambor'));
    expect(descriptionForDtc('P2836'), contains('tambor'));
    expect(descriptionForDtc('P072B'), contains('ré'));
    expect(descriptionForDtc('P072C'), contains('1ª marcha'));
    expect(descriptionForDtc('P072D'), contains('2ª marcha'));
    expect(descriptionForDtc('P072E'), contains('3ª marcha'));
    expect(descriptionForDtc('P072F'), contains('4ª marcha'));
    expect(descriptionForDtc('P073A'), contains('5ª marcha'));
    expect(descriptionForDtc('P073B'), contains('6ª marcha'));
    expect(descriptionForDtc('P2801'), contains('B'));
    expect(descriptionForDtc('P2801'), contains('frequência fora da faixa'));
    expect(descriptionForDtc('P0706'), contains('frequência fora da faixa'));
    expect(descriptionForDtc('P2802'), contains('circuito baixo'));
    expect(descriptionForDtc('P2803'), contains('circuito alto'));
    expect(descriptionForDtc('P2805'), contains('A/B'));
    expect(descriptionForDtc('P07A2'), contains('stuck off'));
    expect(descriptionForDtc('P07A3'), contains('stuck on'));
    expect(descriptionForDtc('P06A6'), contains('I1SS'));
    expect(descriptionForDtc('P06A7'), contains('I2SS'));
    expect(descriptionForDtc('P06A8'), contains('OSS'));
    expect(descriptionForDtc('P2872'), contains('A presa engatada'));
    expect(descriptionForDtc('P287A'), contains('B presa engatada'));
    expect(descriptionForDtc('P286F'), contains('embreagem A'));
    expect(descriptionForDtc('P2877'), contains('embreagem B'));
    expect(descriptionForDtc('P287B'), contains('não aprendida'));
    expect(descriptionForDtc('U0100'), contains('ECM/PCM'));
    expect(descriptionForDtc('P0741'), contains('não cadastrada'));
  });
  test('DTC confirmado', () {
    final codes = parseDtcResponse('43 08 05 28 72 00 00', '03');
    expect(codes.map((c) => c.code), containsAll(['P0805', 'P2872']));
    expect(descriptionForDtc('P2872'), contains('A presa engatada'));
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
  test('ISO-TP indexado truncado ou com lacuna e rejeitado', () {
    expect(elmPayloadBytes('014\r\n0: 49 02 01 39 42 46\r\n1: 5A 44'), isEmpty);
    expect(elmPayloadBytes('014\r\n0: 49 02 01 39 42 46\r\n2: 31 32 33'), isEmpty);
  });
  test('ISO-TP indexado completo preserva o comprimento declarado', () {
    const raw = '004\r\n0: 41 0C 1A F8\r\n>';
    expect(elmPayloadBytes(raw), [0x41, 0x0C, 0x1A, 0xF8]);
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
    expect(dtcs.first.testFailed, isTrue);
    expect(dtcs.first.failedThisCycle, isFalse);
    expect(dtcs.first.confirmed, isTrue);
  });
  test('UDS status distingue falha no ciclo atual', () {
    final dtcs = parseUdsDtcResponse('59 02 FF 28 72 00 0B', 'TCM');
    expect(dtcs.single.testFailed, isTrue);
    expect(dtcs.single.failedThisCycle, isTrue);
    expect(dtcs.single.confirmed, isTrue);
    expect(dtcs.single.statusLabel, 'Falha neste ciclo e confirmada');
  });
  test('UDS sem DTC e sem resposta', () {
    expect(parseUdsDtcResponse('59 02 FF', 'PCM'), isEmpty);
    expect(parseUdsDtcResponse('NO DATA', 'ABS'), isEmpty);
    expect(udsModuleResponded('NO DATA'), isFalse);
    expect(udsModuleResponded('59 02 FF'), isTrue);
    expect(udsModuleResponded('7F 19 11'), isTrue);
    expect(udsModuleResponded('7F 22 11'), isFalse);
    expect(udsModuleResponded('00 59 02 FF'), isTrue);
    expect(udsModuleResponded('77 7F 19 11'), isTrue);
    expect(udsHasPositiveDtcResponse('77 59 02 FF'), isTrue);
    expect(udsIsValidDtcResponse('59 02 FF'), isTrue);
    expect(udsIsValidDtcResponse('59 02 FF 28 72 00 09'), isTrue);
    expect(udsIsValidDtcResponse('59 02 FF 28 72 00'), isFalse);
    expect(udsIsValidDtcResponse('77 59 02 FF'), isTrue);
    expect(udsNegativeResponseNrc('7F 19 11'), '11');
    expect(udsNegativeResponseNrc('77 7F 19 31'), '31');
    expect(udsNegativeResponseNrc('59 02 FF'), isNull);
  });
  test('UDS aceita somente registros completos DTC de quatro bytes', () {
    final dtcs = parseUdsDtcResponse('59 02 FF 28 72 00 09 08 05 00 01', 'TCM');
    expect(dtcs.map((d) => d.code), ['P2872', 'P0805']);
    expect(dtcs.map((d) => d.statusByte), [0x09, 0x01]);
    expect(parseUdsDtcResponse('59 02 FF 00 00 00 09 28 72 00 09', 'TCM').map((d) => d.code), ['P2872']);
  });
  test('UDS rejeita cauda truncada sem publicar DTC parcial', () {
    expect(parseUdsDtcResponse('59 02 FF 28 72 00', 'TCM'), isEmpty);
    expect(parseUdsDtcResponse('59 02 FF 28 72 00 09 08 05', 'TCM'), isEmpty);
  });
  test('UDS ignora bytes anteriores a assinatura positiva', () {
    final dtcs = parseUdsDtcResponse('77 59 02 FF 28 72 00 09', 'TCM');
    expect(dtcs.single.code, 'P2872');
  });
  test('Marcha estimada DPS6', () {
    expect(estimateGear(3000, 116), 6);
    expect(estimateGear(3000, 51), 3);
    expect(estimateGear(2900, 20), 1);
    expect(estimateGear(800, 0), isNull);
    // Relacao entre 5a e 6a: troca em andamento.
    expect(estimateGear(3000, 105), isNull);
  });
  test('Saude do carro', () {
    final ok = healthScore(
        milOn: false, dtcCount: 0, moduleFaultCount: 0,
        coolantTemp: 92, voltage: 14.1, fuelPercent: 60);
    expect(ok.score, 100);
    final bad = healthScore(
        milOn: true, dtcCount: 2, moduleFaultCount: 1,
        coolantTemp: 108, voltage: 11.5, fuelPercent: 10);
    expect(bad.score, lessThan(50));
    expect(bad.issues.length, 6);
  });
  test('Calculadora flex', () {
    final ethanol = flexCalculator(
        gasPrice: 6.0, ethanolPrice: 3.9,
        gasKmPerLiter: 11, ethanolKmPerLiter: 7.7);
    expect(ethanol.best, 'Etanol');
    final gas = flexCalculator(
        gasPrice: 5.5, ethanolPrice: 4.4,
        gasKmPerLiter: 11, ethanolKmPerLiter: 7.7);
    expect(gas.best, 'Gasolina');
  });
  test('Lembrete de oleo', () {
    expect(
        oilStatus(currentKm: 50000, lastChangeKm: 45000, intervalKm: 10000)
            .remainingKm,
        5000);
    expect(
        oilStatus(currentKm: 55600, lastChangeKm: 45000, intervalKm: 10000)
            .due,
        isTrue);
    expect(
        oilStatus(currentKm: 54700, lastChangeKm: 45000, intervalKm: 10000)
            .soon,
        isTrue);
  });
}
