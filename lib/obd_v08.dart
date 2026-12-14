/// Leitura OBD-II genérica. Não acessa parâmetros proprietários do TCM Ford.
class DiagnosticCode {
  final String code;
  final String status;
  final String description;
  const DiagnosticCode(this.code, this.status, this.description);
  String get googleUrl => Uri.https('www.google.com', '/search', {
    'q': '$code Ford New Fiesta PowerShift significado diagnostico'
  }).toString();
}
const dtcDescriptionsPt = <String, String>{
  'P0087': 'Pressão do trilho de combustível muito baixa',
  'P0101': 'Desempenho/faixa do sensor de fluxo de ar (MAF)',
  'P0102': 'Sinal baixo do sensor de fluxo de ar (MAF)',
  'P0113': 'Sinal alto do sensor de temperatura do ar de admissão',
  'P0128': 'Temperatura do líquido de arrefecimento abaixo do esperado (termostato)',
  'P0131': 'Sinal baixo da sonda de oxigênio (banco 1, sensor 1)',
  'P0171': 'Mistura pobre (banco 1)',
  'P0172': 'Mistura rica (banco 1)',
  'P0219': 'Condição de rotação excessiva do motor',
  'P0232': 'Sinal alto no circuito secundário da bomba de combustível',
  'P0300': 'Falhas de ignição aleatórias/múltiplas detectadas',
  'P0301': 'Falha de ignição no cilindro 1',
  'P0302': 'Falha de ignição no cilindro 2',
  'P0303': 'Falha de ignição no cilindro 3',
  'P0304': 'Falha de ignição no cilindro 4',
  'P0325': 'Circuito do sensor de detonação',
  'P0335': 'Circuito do sensor de posição do virabrequim',
  'P0340': 'Circuito do sensor de posição do comando de válvulas',
  'P0401': 'Fluxo insuficiente de recirculação de gases (EGR)',
  'P0420': 'Eficiência do catalisador abaixo do limite (banco 1)',
  'P0442': 'Vazamento pequeno no sistema de emissões evaporativas',
  'P0455': 'Vazamento grande no sistema de emissões evaporativas',
  'P0500': 'Sensor de velocidade do veículo',
  'P0562': 'Tensão do sistema muito baixa',
  'P0563': 'Tensão do sistema muito alta',
  'P0606': 'Falha interna do processador do módulo de controle (identificar qual ECU registrou)',
  'P0700': 'Falha solicitada pelo módulo de controle da transmissão',
  'P0706': 'Sinal/frequência do sensor de faixa da transmissão fora da faixa',
  'P0707': 'Sinal baixo do sensor de faixa da transmissão',
  'P0708': 'Sinal alto do sensor de faixa da transmissão',
  'P0715': 'Falha no circuito do sensor de velocidade do eixo de entrada 1 (I1SS)',
  'P0716': 'Sinal errático do sensor de velocidade do eixo de entrada 1 (I1SS)',
  'P0717': 'Ausência de sinal do sensor de velocidade do eixo de entrada 1 (I1SS)',
  'P2765': 'Falha no circuito do sensor de velocidade do eixo de entrada 2 (I2SS)',
  'P2766': 'Sinal errático do sensor de velocidade do eixo de entrada 2 (I2SS)',
  'P2767': 'Ausência de sinal do sensor de velocidade do eixo de entrada 2 (I2SS)',
  'P0720': 'Falha no circuito do sensor de velocidade do eixo de saída (OSS)',
  'P0721': 'Sinal errático do sensor de velocidade do eixo de saída (OSS)',
  'P0722': 'Ausência de sinal do sensor de velocidade do eixo de saída (OSS)',
  'P072B': 'Tambor de seleção B preso na posição correspondente à marcha',
  'P072C': 'Tambor de seleção A preso na posição correspondente à marcha',
  'P072D': 'Tambor de seleção B preso na posição correspondente à marcha',
  'P072E': 'Tambor de seleção A preso na posição correspondente à marcha',
  'P072F': 'Tambor de seleção B preso na posição correspondente à marcha',
  'P0730': 'Relação de marcha incorreta',
  'P073A': 'Tambor de seleção A preso na posição correspondente à marcha',
  'P073B': 'Tambor de seleção B preso na posição correspondente à marcha',
  'P0741': 'Desempenho do embreagem do conversor de torque',
  'P0805': 'Falha interna do controle de corrente do motor da embreagem A (ATIC do TCM)',
  'P0806': 'Falha no sensor Hall do motor da embreagem A',
  'P0809': 'Falha na sequência dos sinais Hall do motor da embreagem A',
  'P087A': 'Falha interna do controle de corrente do motor da embreagem B (ATIC do TCM)',
  'P087B': 'Falha no sensor Hall do motor da embreagem B',
  'P087E': 'Falha na sequência dos sinais Hall do motor da embreagem B',
  'P0882': 'Tensão de alimentação do TCM abaixo da faixa',
  'P0883': 'Tensão de alimentação do TCM acima da faixa',
  'P0900': 'Circuito aberto do motor da embreagem A',
  'P0902': 'Curto à massa no motor da embreagem A',
  'P0903': 'Curto à alimentação no motor da embreagem A',
  'P090A': 'Circuito aberto do motor da embreagem B',
  'P090C': 'Curto à massa no motor da embreagem B',
  'P090D': 'Curto à alimentação no motor da embreagem B',
  'P07A2': 'Embreagem A funcionalmente presa aberta',
  'P07A3': 'Embreagem A funcionalmente presa fechada',
  'P07A4': 'Embreagem B funcionalmente presa aberta',
  'P07A5': 'Embreagem B funcionalmente presa fechada',
  'P2801': 'Frequência do sensor de faixa da transmissão fora da faixa',
  'P2802': 'Sinal baixo do sensor de faixa da transmissão',
  'P2803': 'Sinal alto do sensor de faixa da transmissão',
  'P2805': 'Correlação incorreta dos sinais do sensor de faixa da transmissão',
  'P2831': 'Falha interna do controle de corrente do motor do tambor de seleção A (ATIC do TCM)',
  'P2832': 'Erro de posição do tambor de seleção A',
  'P2835': 'Falha na sequência dos sinais Hall do motor do tambor de seleção A',
  'P2836': 'Falha interna do controle de corrente do motor do tambor de seleção B (ATIC do TCM)',
  'P2837': 'Erro de posição do tambor de seleção B',
  'P283A': 'Falha na sequência dos sinais Hall do motor do tambor de seleção B',
  'P285B': 'Circuito aberto do motor do tambor de seleção A',
  'P285D': 'Curto à massa no motor do tambor de seleção A',
  'P285E': 'Curto à alimentação no motor do tambor de seleção A',
  'P285F': 'Circuito aberto do motor do tambor de seleção B',
  'P2861': 'Curto à massa no motor do tambor de seleção B',
  'P2862': 'Curto à alimentação no motor do tambor de seleção B',
  'U0073': 'Barramento de comunicação CAN desligado',
  'U0100': 'Perda de comunicação entre TCM e PCM',
  'U0401': 'Dados inválidos recebidos do PCM pelo TCM',
  'P0850': 'Circuito do interruptor de ponto morto',
  'P2122': 'Sinal baixo do sensor de posição do pedal do acelerador',
  'P2138': 'Correlação de tensão do sensor de posição do pedal do acelerador',
  'P2610': 'Desempenho do temporizador interno de desligamento do módulo do motor',
  'P2872': 'Embreagem A presa na posição engatada',
  'P0043': 'Circuito de controle do aquecedor da sonda de oxigênio com sinal baixo (banco 1, sensor 3)',
  'P0806': 'Desempenho/faixa do sensor de posicao da embreagem',
  'P0807': 'Sinal baixo do sensor de posicao da embreagem',
  'P0808': 'Sinal alto do sensor de posicao da embreagem',
  'P0810': 'Erro de controle da posicao da embreagem',
  'P0900': 'Circuito do atuador da embreagem aberto',
  'P0901': 'Desempenho/faixa do atuador da embreagem',
  'P2787': 'Temperatura da embreagem muito alta',
  'P2831': 'Falha no garfo de mudanca A',
  'P2832': 'Falha no garfo de mudanca B',
  'P2871': 'Embreagem B presa na posicao engatada',
  'P058A': 'Monitor de vacuo do servofreio (registrado no PCM)',
  'P06A6': 'Tensao de referencia do sensor (registrado no TCM)',
  'U0100': 'Perda de comunicação com o módulo de controle do motor (PCM)',
  'U0101': 'Perda de comunicação com o módulo de controle da transmissão (TCM)',
  'U0121': 'Perda de comunicação com o módulo do ABS',
  'U0140': 'Perda de comunicação com o módulo de carroceria (BCM)',
};
String descriptionForDtc(String code) =>
    dtcDescriptionsPt[code] ?? 'Descrição não cadastrada. Consulte a documentação técnica.';

/// Extrai bytes de respostas ELM327 sem confundir eco, cabeçalho CAN
/// ou índice de linha com dados. Quadros ISO-TP segmentados não são
/// reconstruídos aqui; não interpreta payloads incompletos.
List<int> _elmBytes(String rawLine) {
  var line = rawLine.trim().toUpperCase();
  if (line.isEmpty || line.contains('NO DATA') || line.contains('SEARCHING') ||
      line.contains('STOPPED') || line.contains('ERROR') || line == '?') return [];
  line = line.replaceFirst(RegExp(r'^\d+:\s*'), '');
  final parts = line.split(RegExp(r'\s+'));
  if (parts.isNotEmpty && RegExp(r'^[0-9A-F]{3}$|^[0-9A-F]{8}$').hasMatch(parts.first)) {
    parts.removeAt(0); // CAN header, e.g. 7E8 or 18DAF110
  }
  final hex = parts.join();
  if (hex.isEmpty || hex.length.isOdd || !RegExp(r'^[0-9A-F]+$').hasMatch(hex)) return [];
  final bytes = <int>[];
  for (var i = 0; i < hex.length; i += 2) {
    bytes.add(int.parse(hex.substring(i, i + 2), radix: 16));
  }
  // CAN ISO-TP single frame: 04 43 01 33 00
  if (bytes.length > 2 && bytes[0] <= 7 && bytes[1] >= 0x40 && bytes[1] <= 0x4F) {
    final length = bytes[0];
    if (length == 0 || length > bytes.length - 1) return [];
    return bytes.sublist(1, length + 1);
  }
  return bytes;
}

List<DiagnosticCode> parseDtcResponse(String raw, String mode) {
  final service = {'03': 0x43, '07': 0x47, '0A': 0x4A}[mode];
  if (service == null) throw ArgumentError.value(mode, 'mode');
  final status = {'03': 'Confirmado', '07': 'Pendente', '0A': 'Permanente'}[mode]!;
  final found = <String>{};
  for (final line in raw.split(RegExp(r'[\r\n>]+'))) {
    final bytes = _elmBytes(line);
    if (bytes.isEmpty) continue;
    final start = bytes.indexOf(service);
    if (start < 0) continue;
    // Do not decode multi-frame ISO-TP as individual DTCs.
    if (bytes[0] >= 0x10 && bytes[0] <= 0x2F && start > 0) continue;
    for (var i = start + 1; i + 1 < bytes.length; i += 2) {
      final word = bytes[i] * 256 + bytes[i + 1];
      if (word == 0) continue;
      final prefix = 'PCBU'[(word >> 14) & 3];
      final digit = (word >> 12) & 3;
      final suffix = (word & 0x0FFF).toRadixString(16).toUpperCase().padLeft(3, '0');
      found.add('$prefix$digit$suffix');
    }
  }
  return found.map((code) => DiagnosticCode(code, status, descriptionForDtc(code))).toList();
}

List<int>? _pidData(String raw, int pid, int length) {
  for (final line in raw.split(RegExp(r'[\r\n>]+'))) {
    final bytes = _elmBytes(line);
    for (var i = 0; i + 1 + length < bytes.length; i++) {
      if (bytes[i] == 0x41 && bytes[i + 1] == pid) {
        return bytes.sublist(i + 2, i + 2 + length);
      }
    }
  }
  return null;
}
double? fuelLevelPercent(String raw) {
  final data = _pidData(raw, 0x2F, 1);
  return data == null ? null : data[0] * 100 / 255;
}
double? mafGramsPerSecond(String raw) {
  final data = _pidData(raw, 0x10, 2);
  return data == null ? null : (data[0] * 256 + data[1]) / 100;
}
/// Aproximação para gasolina: AFR estequiométrica 14,7; densidade 745 g/L.
/// Não é válida para etanol puro ou condições não estequiométricas.
double? fuelLitersPerHourFromMaf(double? maf) =>
    maf == null || maf < 0 ? null : maf * 3600 / (14.7 * 745);
double? instantaneousKmPerLiter(double? speedKmh, double? litersPerHour) =>
    speedKmh == null || litersPerHour == null || litersPerHour <= 0
      ? null : speedKmh / litersPerHour;

enum FuelType { gasoline, ethanol }

/// Estimativa por MAF. AFR/densidade são valores de referência,
/// não medição de vazão de combustível. Misturas flex exigem calibração.
double? fuelLitersPerHour(double? maf, FuelType type) {
  if (maf == null || maf < 0) return null;
  final afr = type == FuelType.gasoline ? 14.7 : 9.0;
  final densityGramsPerLiter = type == FuelType.gasoline ? 745.0 : 789.0;
  return maf * 3600 / (afr * densityGramsPerLiter);
}

/// Remonta o payload de uma resposta ELM327, incluindo mensagens
/// ISO-TP de multiplos quadros no formato indexado do ELM327:
///   014
///   0: 49 02 01 57 46 30
///   1: 58 58 ...
/// Retorna os bytes do payload (sem cabecalho CAN nem PCI ISO-TP),
/// ou lista vazia se a resposta nao for reconhecida.
List<int> elmPayloadBytes(String raw) {
  final lines = raw
      .toUpperCase()
      .split(RegExp(r'[\r\n>]+'))
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList();
  if (lines.isEmpty) return [];
  // Formato multi-quadro indexado: primeira linha e o comprimento total.
  final indexed = <int, List<int>>{};
  int? totalLength;
  for (final line in lines) {
    final match = RegExp(r'^([0-9A-F]+):\s*(.*)$').firstMatch(line);
    if (match != null) {
      final index = int.parse(match.group(1)!, radix: 16);
      indexed[index] = _hexBytes(match.group(2)!);
    } else if (RegExp(r'^[0-9A-F]{3}$').hasMatch(line.replaceAll(' ', ''))) {
      totalLength = int.parse(line.replaceAll(' ', ''), radix: 16);
    }
  }
  if (indexed.isNotEmpty) {
    final keys = indexed.keys.toList()..sort();
    // Uma sequência com lacunas não pode ser tratada como payload completo.
    for (var i = 0; i < keys.length; i++) {
      if (keys[i] != i || indexed[keys[i]]!.isEmpty) return [];
    }
    final bytes = <int>[for (final k in keys) ...indexed[k]!];
    // O comprimento anunciado pelo ELM327 é necessário para detectar
    // respostas truncadas; nunca entregar fragmentos como se fossem completos.
    if (totalLength == null || totalLength <= 0 || totalLength > bytes.length) {
      return [];
    }
    return bytes.sublist(0, totalLength);
  }
  // Quadro unico ou resposta simples: primeira linha valida.
  for (final line in lines) {
    final bytes = _elmBytes(line);
    if (bytes.isNotEmpty) return bytes;
  }
  return [];
}

List<int> _hexBytes(String text) {
  final hex = text.replaceAll(RegExp(r'[^0-9A-F]'), '');
  if (hex.length.isOdd) return [];
  return [
    for (var i = 0; i < hex.length; i += 2)
      int.parse(hex.substring(i, i + 2), radix: 16)
  ];
}

/// Decodifica o VIN da resposta ao modo 09 PID 02 (49 02 01 + 17 caracteres).
/// Retorna null se a resposta nao contiver um VIN valido.
String? decodeVin(String raw) {
  final bytes = elmPayloadBytes(raw);
  for (var i = 0; i + 2 < bytes.length; i++) {
    if (bytes[i] == 0x49 && bytes[i + 1] == 0x02) {
      final start = i + 3; // 49 02 <quantidade de mensagens>
      if (start + 17 > bytes.length) return null;
      final vin = String.fromCharCodes(bytes.sublist(start, start + 17));
      if (RegExp(r'^[A-HJ-NPR-Z0-9]{17}$').hasMatch(vin)) return vin;
      return null;
    }
  }
  return null;
}

/// Estado dos monitores de prontidao (PID 0101).
class ReadinessInfo {
  final bool milOn;
  final int dtcCount;
  final int monitorsReady;
  final int monitorsTotal;
  const ReadinessInfo(
      this.milOn, this.dtcCount, this.monitorsReady, this.monitorsTotal);
}

/// Interpreta a resposta 41 01 A B C D: bit 7 de A = MIL acesa,
/// bits 0-6 de A = numero de DTCs, C/D = monitores suportados/prontos.
ReadinessInfo? parseReadiness(String raw) {
  final data = _pidData(raw, 0x01, 4);
  if (data == null) return null;
  final a = data[0];
  final supported = data[2];
  final ready = data[3];
  var total = 0;
  var done = 0;
  for (var bit = 0; bit < 8; bit++) {
    if ((supported & (1 << bit)) != 0) {
      total++;
      if ((ready & (1 << bit)) == 0) done++;
    }
  }
  return ReadinessInfo((a & 0x80) != 0, a & 0x7F, done, total);
}

/// Relacoes totais (marcha x diferencial) do PowerShift DPS6 do
/// New Fiesta 1.6: marchas 3,917/2,429/1,436/1,021/0,867/0,702,
/// diferencial 4,105 (1a, 2a, 5a, 6a) e 4,588 (3a, 4a, re).
const dps6TotalRatios = <double>[16.079, 9.971, 6.588, 4.684, 3.559, 2.882];

/// Estima a marcha engatada (1 a 6) pela relacao entre rotacao do motor
/// e velocidade do veiculo. Retorna null parado, em neutro ou durante a
/// troca (embreagem deslizando, relacao entre duas marchas).
/// [tireCircumferenceM] e a circunferencia efetiva do pneu; calibrar apos
/// teste real se o indicador errar de forma consistente.
int? estimateGear(double rpm, double speedKmh,
    {double tireCircumferenceM = 1.86}) {
  if (speedKmh < 5 || rpm < 900) return null;
  final ratio = rpm * tireCircumferenceM * 60 / (speedKmh * 1000);
  var bestGear = 0;
  var bestDiff = double.infinity;
  for (var i = 0; i < dps6TotalRatios.length; i++) {
    final diff = (ratio - dps6TotalRatios[i]).abs() / dps6TotalRatios[i];
    if (diff < bestDiff) {
      bestDiff = diff;
      bestGear = i + 1;
    }
  }
  // Tolerancia de 10%: a menor distancia entre marchas vizinhas e ~23%.
  return bestDiff <= 0.10 ? bestGear : null;
}
