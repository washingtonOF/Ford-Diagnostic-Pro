import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Modo de conducao escolhido pelo motorista. Afeta a sugestao de troca
/// de marcha e a leitura de economia; nao altera o carro.
enum DriveMode { eco, normal, sport }

extension DriveModeInfo on DriveMode {
  String get label => switch (this) {
        DriveMode.eco => 'Eco',
        DriveMode.normal => 'Normal',
        DriveMode.sport => 'Esportivo',
      };

  /// Rotacao sugerida para subir de marcha em cada modo.
  int get shiftRpm => switch (this) {
        DriveMode.eco => 2500,
        DriveMode.normal => 3500,
        DriveMode.sport => 5500,
      };

  Color get color => switch (this) {
        DriveMode.eco => const Color(0xFF3AE3A4),
        DriveMode.normal => const Color(0xFF42CFFF),
        DriveMode.sport => const Color(0xFFFFB020),
      };
}

/// Resultado da avaliacao de saude do carro.
class HealthReport {
  final int score;
  final List<String> issues;
  const HealthReport(this.score, this.issues);
  String get label => score >= 90
      ? 'Excelente'
      : score >= 75
          ? 'Boa'
          : score >= 50
              ? 'Atencao'
              : 'Critica';
}

/// Pontuacao simples e transparente a partir dos dados ja lidos do carro.
HealthReport healthScore({
  required bool milOn,
  required int dtcCount,
  required int moduleFaultCount,
  double? coolantTemp,
  double? voltage,
  double? fuelPercent,
}) {
  var score = 100;
  final issues = <String>[];
  if (milOn) {
    score -= 25;
    issues.add('Luz de injecao acesa');
  }
  if (dtcCount > 0) {
    score -= math.min(20, dtcCount * 5);
    issues.add('$dtcCount falha(s) generica(s) confirmada(s)');
  }
  if (moduleFaultCount > 0) {
    score -= math.min(20, moduleFaultCount * 5);
    issues.add('$moduleFaultCount falha(s) em modulos Ford');
  }
  if (coolantTemp != null && coolantTemp >= 105) {
    score -= 15;
    issues.add('Temperatura do motor alta (${coolantTemp.round()} °C)');
  } else if (coolantTemp != null && coolantTemp >= 100) {
    score -= 5;
    issues.add('Temperatura do motor elevada (${coolantTemp.round()} °C)');
  }
  if (voltage != null && (voltage < 12.0 || voltage > 15.0)) {
    score -= 10;
    issues.add('Tensao eletrica fora do normal (${voltage.toStringAsFixed(1)} V)');
  }
  if (fuelPercent != null && fuelPercent < 15) {
    score -= 5;
    issues.add('Combustivel baixo (${fuelPercent.round()}%)');
  }
  return HealthReport(score.clamp(0, 100), issues);
}

/// Calculadora flex: compara custo por km de gasolina e etanol.
class FlexResult {
  final String best;
  final double gasCostPerKm;
  final double ethanolCostPerKm;
  final double priceRatio;
  const FlexResult(
      this.best, this.gasCostPerKm, this.ethanolCostPerKm, this.priceRatio);
}

FlexResult flexCalculator({
  required double gasPrice,
  required double ethanolPrice,
  required double gasKmPerLiter,
  required double ethanolKmPerLiter,
}) {
  final gasCost = gasPrice / gasKmPerLiter;
  final ethanolCost = ethanolPrice / ethanolKmPerLiter;
  return FlexResult(
    ethanolCost < gasCost ? 'Etanol' : 'Gasolina',
    gasCost,
    ethanolCost,
    gasPrice == 0 ? 0 : ethanolPrice / gasPrice,
  );
}

/// Situacao da troca de oleo por quilometragem.
class OilStatus {
  final int remainingKm;
  final bool due;
  final bool soon;
  const OilStatus(this.remainingKm, this.due, this.soon);
}

OilStatus oilStatus({
  required int currentKm,
  required int lastChangeKm,
  required int intervalKm,
}) {
  final remaining = lastChangeKm + intervalKm - currentKm;
  return OilStatus(remaining, remaining <= 0, remaining <= 500);
}

/// Medidor circular (RPM / velocimetro) desenhado sem dependencias.
class Gauge extends StatelessWidget {
  final double value;
  final double max;
  final String label;
  final String unit;
  final Color color;
  const Gauge({
    super.key,
    required this.value,
    required this.max,
    required this.label,
    required this.unit,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 150,
      height: 150,
      child: CustomPaint(
        painter: _GaugePainter(value: value, max: max, color: color),
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(value.round().toString(),
                style:
                    const TextStyle(fontSize: 30, fontWeight: FontWeight.w900)),
            Text('$label • $unit',
                style: const TextStyle(color: Colors.white60, fontSize: 11)),
          ]),
        ),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  final double value;
  final double max;
  final Color color;
  _GaugePainter({required this.value, required this.max, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 10;
    const start = math.pi * 0.75;
    const sweep = math.pi * 1.5;
    final bg = Paint()
      ..color = Colors.white.withOpacity(0.12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Rect.fromCircle(center: center, radius: radius), start,
        sweep, false, bg);
    final fraction = (value / max).clamp(0.0, 1.0);
    final fg = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Rect.fromCircle(center: center, radius: radius), start,
        sweep * fraction, false, fg);
    // Ponteiro.
    final angle = start + sweep * fraction;
    final tip = center +
        Offset(math.cos(angle), math.sin(angle)) * (radius - 16);
    canvas.drawLine(
        center,
        tip,
        Paint()
          ..color = Colors.white
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round);
    canvas.drawCircle(center, 5, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_GaugePainter old) =>
      old.value != value || old.max != max || old.color != color;
}

/// Interpretacao eletrica simples a partir da tensao e do RPM.
String electricalStatus({double? voltage, double? rpm}) {
  if (voltage == null) return 'Sem leitura de tensao.';
  final running = (rpm ?? 0) > 400;
  if (running) {
    if (voltage >= 13.2 && voltage <= 14.8) {
      return 'Alternador carregando bem (${voltage.toStringAsFixed(1)} V).';
    }
    if (voltage < 13.2) {
      return 'Motor ligado e tensao baixa (${voltage.toStringAsFixed(1)} V): possivel alternador, correia ou bateria fraca.';
    }
    return 'Tensao alta com motor ligado (${voltage.toStringAsFixed(1)} V): possivel regulador do alternador.';
  }
  if (voltage >= 12.4) return 'Bateria em repouso boa (${voltage.toStringAsFixed(1)} V).';
  if (voltage >= 12.0) return 'Bateria em repouso regular (${voltage.toStringAsFixed(1)} V); observe a partida.';
  return 'Bateria em repouso fraca (${voltage.toStringAsFixed(1)} V): pode falhar na partida.';
}

/// Interpretacao mecanica simples: arrefecimento e carga do motor.
String mechanicalStatus({double? coolant, double? intake, double? load}) {
  final parts = <String>[];
  if (coolant != null) {
    if (coolant < 70) {
      parts.add('Motor ainda frio (${coolant.round()} °C).');
    } else if (coolant <= 100) {
      parts.add('Arrefecimento normal (${coolant.round()} °C).');
    } else if (coolant < 105) {
      parts.add('Arrefecimento alto (${coolant.round()} °C): observe ventoinha e nivel.');
    } else {
      parts.add('SUPERAQUECIMENTO (${coolant.round()} °C): pare e nao abra a tampa quente.');
    }
  }
  if (intake != null && coolant != null && intake > coolant + 5) {
    parts.add('Ar de admissao muito quente para o motor atual.');
  }
  if (load != null) parts.add('Carga do motor: ${load.round()}%.');
  return parts.isEmpty ? 'Sem leitura mecanica.' : parts.join(' ');
}

/// Avalia o arrefecimento/ventoinha pelo pico e pela temperatura atual.
String coolingFanStatus({double? coolant, double? coolantMax}) {
  if (coolant == null) return 'Sem leitura de arrefecimento.';
  final peak = coolantMax ?? coolant;
  if (peak >= 105) {
    return 'Pico de ${peak.round()} °C: alto. Confira ventoinha, nivel e valvula termostatica.';
  }
  if (peak >= 98 && coolant <= peak - 5) {
    return 'Ventoinha provavelmente atuou: pico ${peak.round()} °C, agora ${coolant.round()} °C.';
  }
  if (coolant >= 98) {
    return 'Perto da temperatura da ventoinha (${coolant.round()} °C). Observe se ela liga e a temperatura cai.';
  }
  return 'Ainda nao chegou na temperatura da ventoinha (${coolant.round()} °C).';
}

/// Queda de tensao com o carro parado indica consumo parasita ou bateria.
String parasiticStatus({double? voltageStart, double? voltageNow}) {
  if (voltageStart == null || voltageNow == null) {
    return 'Conecte com o motor desligado e deixe alguns minutos para avaliar.';
  }
  final drop = voltageStart - voltageNow;
  if (drop >= 0.3) {
    return 'Tensao caiu ${drop.toStringAsFixed(1)} V parado: possivel consumo parasita ou bateria fraca.';
  }
  return 'Tensao estavel parado (queda de ${drop.toStringAsFixed(1)} V).';
}
