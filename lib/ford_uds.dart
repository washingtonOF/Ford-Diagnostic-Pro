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

/// Interpreta a resposta UDS 59 02 <mascara> [DTC 3 bytes + status]...
/// Somente leitura: nenhum comando de limpeza e enviado por aqui.
List<ModuleDtc> parseUdsDtcResponse(String raw, String moduleId) {
  final bytes = elmPayloadBytes(raw);
  // A resposta pode vir com um byte de ruido antes do 59 02 (observado
  // no Fiesta do usuario: ex. 77 59 02 FF 05 8A 00).
  var start = -1;
  for (var i = 0; i + 1 < bytes.length; i++) {
    if (bytes[i] == 0x59 && bytes[i + 1] == 0x02) { start = i; break; }
  }
  if (start < 0 || bytes.length < start + 3) return [];
  // Registros UDS: DTC(3 bytes) + status(1). No Fiesta real, PCM/TCM
  // respondem o ultimo registro com 3 bytes (codigo 2 + status), sem o
  // failure type; aceitar essa cauda final de 3 bytes.
  final recordsStart = start + 3;
  final result = <ModuleDtc>[];
  var i = recordsStart;
  while (i + 2 < bytes.length) {
    final remaining = bytes.length - i;
    final word = bytes[i] * 256 + bytes[i + 1];
    if (remaining == 3) {
      if (word != 0) {
        final prefix = 'PCBU'[(word >> 14) & 3];
        final digit = (word >> 12) & 3;
        final suffix = (word & 0x0FFF).toRadixString(16).toUpperCase().padLeft(3, '0');
        final code = '$prefix$digit$suffix';
        result.add(ModuleDtc(moduleId, code, 0, bytes[i + 2], descriptionForDtc(code)));
      }
      break;
    }
    if (remaining < 4) break;
    if (word != 0) {
      final prefix = 'PCBU'[(word >> 14) & 3];
      final digit = (word >> 12) & 3;
      final suffix = (word & 0x0FFF).toRadixString(16).toUpperCase().padLeft(3, '0');
      final code = '$prefix$digit$suffix';
      result.add(ModuleDtc(moduleId, code, bytes[i + 2], bytes[i + 3], descriptionForDtc(code)));
    }
    i += 4;
  }
  return result;
}

/// A resposta indica modulo presente (59) ou recusa UDS (7F)?
bool udsModuleResponded(String raw) {
  final bytes = elmPayloadBytes(raw);
  return (bytes.length >= 2 && bytes[0] == 0x59 && bytes[1] == 0x02) ||
      (bytes.length >= 3 && bytes[0] == 0x7F && bytes[1] == 0x19);
}
