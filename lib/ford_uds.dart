import 'obd_v08.dart';

/// Modulo Ford acessivel pela rede HS-CAN com o ELM327 comum.
/// Enderecamento CAN de 11 bits usado nos Ford da plataforma do New Fiesta:
/// tx = endereco de requisicao, rx = endereco de resposta.
class FordModuleTarget {
  final String id;
  final String name;
  final String txId;
  final String rxId;
  const FordModuleTarget(this.id, this.name, this.txId, this.rxId);
}

/// Modulos HS-CAN (alcancaveis sem adaptador MS-CAN).
/// BCM e IPC ficam na MS-CAN e exigem adaptador com comutacao HS/MS.
const hsCanModules = <FordModuleTarget>[
  FordModuleTarget('PCM', 'Motor e injecao', '7E0', '7E8'),
  FordModuleTarget('TCM', 'Transmissao PowerShift DPS6', '7E1', '7E9'),
  FordModuleTarget('ABS', 'Freios e estabilidade', '760', '768'),
  FordModuleTarget('PSCM', 'Direcao eletrica', '730', '738'),
  FordModuleTarget('RCM', 'Airbag e retencao', '737', '73F'),
];

/// Modulos MS-CAN (exigem adaptador com chave HS/MS na posicao MS).
const msCanModules = <FordModuleTarget>[
  FordModuleTarget('BCM', 'Carroceria e eletrica', '726', '72E'),
  FordModuleTarget('IPC', 'Painel de instrumentos', '720', '728'),
  FordModuleTarget('HVAC', 'Ar-condicionado', '733', '73B'),
  FordModuleTarget('PAM', 'Sensores de estacionamento', '736', '73E'),
  FordModuleTarget('APIM', 'Multimidia e Sync', '7D0', '7D8'),
];

/// DTC lido de um modulo via UDS (servico 0x19).
class ModuleDtc {
  final String moduleId;
  final String code;
  final int failureType;
  final int statusByte;
  final String description;
  const ModuleDtc(this.moduleId, this.code, this.failureType,
      this.statusByte, this.description);

  /// Bit 0 (testFailed): o ultimo teste relevante detectou falha.
  /// Nao significa, isoladamente, que a falha esteja ativa neste instante.
  bool get testFailed => (statusByte & 0x01) != 0;

  /// Bit 1 (testFailedThisOperationCycle): falha detectada neste ciclo.
  bool get failedThisCycle => (statusByte & 0x02) != 0;

  /// Bit 3 (confirmedDTC): DTC confirmado pelo modulo.
  bool get confirmed => (statusByte & 0x08) != 0;

  String get statusLabel {
    if (failedThisCycle && confirmed) return 'Falha neste ciclo e confirmada';
    if (failedThisCycle) return 'Falha neste ciclo';
    if (testFailed && confirmed) return 'Falha detectada e confirmada';
    if (testFailed) return 'Falha detectada no ultimo teste';
    if (confirmed) return 'Confirmada (historico)';
    return 'Historico / sem bits de falha ativos';
  }
}

/// Interpreta a resposta UDS 59 02 <mascara> [DTC 3 bytes + status].
/// Cada registro deve conter exatamente quatro bytes: DTC(3) + status(1).
/// Respostas com cauda incompleta sao rejeitadas para evitar DTCs inventados.
List<ModuleDtc> parseUdsDtcResponse(String raw, String moduleId) {
  final bytes = elmPayloadBytes(raw);
  // Aceita bytes de cabecalho/ruido antes da resposta positiva, mas exige
  // o par de servico/subfuncao 59 02 completo.
  var start = -1;
  for (var i = 0; i + 2 < bytes.length; i++) {
    if (bytes[i] == 0x59 && bytes[i + 1] == 0x02) {
      start = i;
      break;
    }
  }
  if (start < 0) return [];
  final recordsStart = start + 3; // 59 02 + DTCStatusAvailabilityMask
  final remaining = bytes.length - recordsStart;
  if (remaining < 0 || remaining % 4 != 0) return [];

  final result = <ModuleDtc>[];
  for (var i = recordsStart; i < bytes.length; i += 4) {
    final word = bytes[i] * 256 + bytes[i + 1];
    if (word == 0) continue; // 0000 nao e um codigo DTC utilizavel.
    final prefix = 'PCBU'[(word >> 14) & 3];
    final digit = (word >> 12) & 3;
    final suffix = (word & 0x0FFF).toRadixString(16).toUpperCase().padLeft(3, '0');
    final code = '$prefix$digit$suffix';
    result.add(ModuleDtc(moduleId, code, bytes[i + 2], bytes[i + 3],
        descriptionForDtc(code)));
  }
  return result;
}

/// Resposta positiva do servico UDS 19 02 (59 02).
bool udsHasPositiveDtcResponse(String raw) {
  final bytes = elmPayloadBytes(raw);
  for (var i = 0; i + 1 < bytes.length; i++) {
    if (bytes[i] == 0x59 && bytes[i + 1] == 0x02) return true;
  }
  return false;
}

/// Confirma que a resposta positiva 59 02 tem mascara e registros completos.
/// Uma resposta sem DTC (59 02 + mascara) e valida; cauda truncada nao e.
bool udsIsValidDtcResponse(String raw) {
  final bytes = elmPayloadBytes(raw);
  for (var i = 0; i + 2 < bytes.length; i++) {
    if (bytes[i] == 0x59 && bytes[i + 1] == 0x02) {
      final remaining = bytes.length - (i + 3);
      return remaining >= 0 && remaining % 4 == 0;
    }
  }
  return false;
}

/// Retorna o NRC de uma resposta negativa ao servico UDS 19, se presente.
/// O codigo e hexadecimal com dois digitos; null significa sem 7F 19.
String? udsNegativeResponseNrc(String raw) {
  final bytes = elmPayloadBytes(raw);
  for (var i = 0; i + 2 < bytes.length; i++) {
    if (bytes[i] == 0x7F && bytes[i + 1] == 0x19) {
      return bytes[i + 2].toRadixString(16).toUpperCase().padLeft(2, '0');
    }
  }
  return null;
}

/// A ECU respondeu ao servico 19, positivamente ou com recusa UDS.
/// Isso indica comunicacao, nao significa que a consulta foi aceita.
bool udsModuleResponded(String raw) =>
    udsHasPositiveDtcResponse(raw) || udsNegativeResponseNrc(raw) != null;
