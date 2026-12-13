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

  /// Bit 0 do byte de status UDS: falha presente no momento do teste.
  bool get activeNow => (statusByte & 0x01) != 0;

  /// Bit 3: falha confirmada.
  bool get confirmed => (statusByte & 0x08) != 0;

  String get statusLabel {
    if (activeNow && confirmed) return 'Ativa e confirmada';
    if (activeNow) return 'Ativa';
    if (confirmed) return 'Confirmada (historico)';
    return 'Historico';
  }
}

/// Interpreta a resposta UDS 59 02 <mascara> [DTC 3 bytes + status]...
/// Somente leitura: nenhum comando de limpeza e enviado por aqui.
List<ModuleDtc> parseUdsDtcResponse(String raw, String moduleId) {
  final bytes = elmPayloadBytes(raw);
  var start = -1;
  for (var i = 0; i + 1 < bytes.length; i++) {
    if (bytes[i] == 0x59 && bytes[i + 1] == 0x02) {
      start = i;
      break;
    }
  }
  if (start < 0 || start + 2 >= bytes.length) return [];
  final result = <ModuleDtc>[];
  // Apos 59 02 vem a mascara de disponibilidade de status (1 byte).
  for (var i = start + 3; i + 2 < bytes.length; i += 4) {
    final word = bytes[i] * 256 + bytes[i + 1];
    if (word == 0) continue;
    final prefix = 'PCBU'[(word >> 14) & 3];
    final digit = (word >> 12) & 3;
    final suffix =
        (word & 0x0FFF).toRadixString(16).toUpperCase().padLeft(3, '0');
    final code = '$prefix$digit$suffix';
    // Registro completo: codigo(2) + subtipo(1) + status(1). Alguns
    // modulos Ford respondem so codigo(2) + status(1) no ultimo registro.
    final hasSubtype = i + 3 < bytes.length;
    result.add(ModuleDtc(moduleId, code, hasSubtype ? bytes[i + 2] : 0,
        hasSubtype ? bytes[i + 3] : bytes[i + 2], descriptionForDtc(code)));
  }
  return result;
}

/// A resposta indica modulo presente (59) ou recusa UDS (7F)?
bool udsModuleResponded(String raw) {
  final bytes = elmPayloadBytes(raw);
  return bytes.contains(0x59) || bytes.contains(0x7F);
}
