import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Estado visual de um modulo no modelo 3D.
enum ModuleVisualState { unknown, ok, fault }

class ModuleMarker {
  final String id;
  final String label;
  final Vec3 position;
  final ModuleVisualState state;
  const ModuleMarker(this.id, this.label, this.position, this.state);
}

class Vec3 {
  final double x;
  final double y;
  final double z;
  const Vec3(this.x, this.y, this.z);
  Vec3 operator +(Vec3 o) => Vec3(x + o.x, y + o.y, z + o.z);
  Vec3 operator -(Vec3 o) => Vec3(x - o.x, y - o.y, z - o.z);
}

/// Posicoes aproximadas dos modulos no New Fiesta (x = frente, z = altura).
const modulePositions = <String, Vec3>{
  'PCM': Vec3(1.55, -0.45, 0.88),
  'TCM': Vec3(1.30, 0.18, 0.42),
  'ABS': Vec3(0.92, 0.55, 0.85),
  'PSCM': Vec3(0.52, -0.45, 0.78),
  'RCM': Vec3(0.10, 0, 0.55),
};

const moduleLabels = <String, String>{
  'PCM': 'PCM Motor',
  'TCM': 'TCM Câmbio',
  'ABS': 'ABS Freios',
  'PSCM': 'PSCM Direção',
  'RCM': 'RCM Airbag',
};

/// Modelo 3D procedural do carro, giravel com o dedo.
/// Sem asset externo: geometria desenhada com projecao 3D simples e
/// ordenacao por profundidade (algoritmo do pintor).
class Car3DView extends StatefulWidget {
  final List<ModuleMarker> markers;
  final String? selectedId;
  final ValueChanged<String> onSelect;
  const Car3DView({
    super.key,
    required this.markers,
    required this.selectedId,
    required this.onSelect,
  });

  @override
  State<Car3DView> createState() => _Car3DViewState();
}

class _Car3DViewState extends State<Car3DView> {
  double yaw = -0.7;
  double pitch = 0.45;

  Vec3 rotate(Vec3 p) {
    final cy = math.cos(yaw), sy = math.sin(yaw);
    final cp = math.cos(pitch), sp = math.sin(pitch);
    // Rotacao em torno do eixo vertical (z).
    final x1 = p.x * cy - p.y * sy;
    final y1 = p.x * sy + p.y * cy;
    // Inclinacao da camera.
    final z2 = p.z * cp - y1 * sp;
    final y2 = p.z * sp + y1 * cp;
    return Vec3(x1, y2, z2);
  }

  Offset project(Vec3 p, Size size) {
    final r = rotate(p);
    final scale = size.width / 5.2;
    return Offset(size.width / 2 + r.x * scale,
        size.height * 0.58 - r.z * scale);
  }

  double depthOf(Vec3 p) => rotate(p).y;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final size = Size(constraints.maxWidth, 300);
      return GestureDetector(
        onPanUpdate: (details) {
          setState(() {
            yaw += details.delta.dx * 0.01;
            pitch = (pitch + details.delta.dy * 0.008).clamp(0.08, 1.25);
          });
        },
        onTapDown: (details) {
          String? best;
          var bestDist = 44.0;
          for (final marker in widget.markers) {
            final pos = project(marker.position, size);
            final dist = (pos - details.localPosition).distance;
            if (dist < bestDist) {
              bestDist = dist;
              best = marker.id;
            }
          }
          if (best != null) widget.onSelect(best);
        },
        child: CustomPaint(
          size: size,
          painter: _CarPainter(
            markers: widget.markers,
            selectedId: widget.selectedId,
            project: (p) => project(p, size),
            depthOf: depthOf,
          ),
        ),
      );
    });
  }
}

class _Face {
  final List<Vec3> points;
  final Color color;
  const _Face(this.points, this.color);
}

class _CarPainter extends CustomPainter {
  final List<ModuleMarker> markers;
  final String? selectedId;
  final Offset Function(Vec3) project;
  final double Function(Vec3) depthOf;
  _CarPainter({
    required this.markers,
    required this.selectedId,
    required this.project,
    required this.depthOf,
  });

  List<_Face> buildFaces() {
    final faces = <_Face>[];
    const body = Color(0xFFC7CCD1); // prata
    const bodyDark = Color(0xFF969EA6); // prata sombreado
    const glass = Color(0xFF2E4A5A);
    const trim = Color(0xFF10151D);

    // Carroceria inferior: perfil lateral extrudado na largura.
    // Perfil (x, z) da frente para tras.
    const profile = <List<double>>[
      [2.00, 0.32], [2.02, 0.55], [1.85, 0.72], [1.05, 0.82],
      [0.75, 0.86], [-1.55, 0.88], [-1.95, 0.82], [-2.00, 0.55],
      [-1.98, 0.30],
    ];
    const halfW = 0.86;
    for (var i = 0; i + 1 < profile.length; i++) {
      final a = profile[i], b = profile[i + 1];
      // Laterais.
      faces.add(_Face([
        Vec3(a[0], -halfW, a[1]), Vec3(b[0], -halfW, b[1]),
        Vec3(b[0], -halfW, 0.22), Vec3(a[0], -halfW, 0.22),
      ], body));
      faces.add(_Face([
        Vec3(b[0], halfW, b[1]), Vec3(a[0], halfW, a[1]),
        Vec3(a[0], halfW, 0.22), Vec3(b[0], halfW, 0.22),
      ], bodyDark));
      // Superficie superior do trecho.
      faces.add(_Face([
        Vec3(a[0], -halfW, a[1]), Vec3(a[0], halfW, a[1]),
        Vec3(b[0], halfW, b[1]), Vec3(b[0], -halfW, b[1]),
      ], body));
    }
    // Frente e traseira.
    faces.add(_Face([
      const Vec3(2.02, -halfW, 0.55), const Vec3(2.02, halfW, 0.55),
      const Vec3(2.00, halfW, 0.22), const Vec3(2.00, -halfW, 0.22),
    ], bodyDark));
    faces.add(_Face([
      const Vec3(-2.00, halfW, 0.55), const Vec3(-2.00, -halfW, 0.55),
      const Vec3(-1.98, -halfW, 0.22), const Vec3(-1.98, halfW, 0.22),
    ], bodyDark));

    // Cabine (mais estreita): para-brisa, teto e tampa traseira inclinada.
    const cabW = 0.74;
    const cabProfile = <List<double>>[
      [0.78, 0.86], [0.28, 1.38], [-0.85, 1.42], [-1.62, 0.90],
    ];
    for (var i = 0; i + 1 < cabProfile.length; i++) {
      final a = cabProfile[i], b = cabProfile[i + 1];
      final isRoof = i == 1;
      faces.add(_Face([
        Vec3(a[0], -cabW, a[1]), Vec3(b[0], -cabW, b[1]),
        Vec3(b[0], -cabW, 0.84), Vec3(a[0], -cabW, 0.84),
      ], isRoof ? body : glass));
      faces.add(_Face([
        Vec3(b[0], cabW, b[1]), Vec3(a[0], cabW, a[1]),
        Vec3(a[0], cabW, 0.84), Vec3(b[0], cabW, 0.84),
      ], isRoof ? bodyDark : glass));
      faces.add(_Face([
        Vec3(a[0], -cabW, a[1]), Vec3(a[0], cabW, a[1]),
        Vec3(b[0], cabW, b[1]), Vec3(b[0], -cabW, b[1]),
      ], isRoof ? body : glass));
    }

    // Rodas: discos poligonais nos dois lados.
    for (final wx in [1.32, -1.32]) {
      for (final side in [-1, 1]) {
        final y = side * (halfW + 0.01);
        final tire = <Vec3>[];
        final hub = <Vec3>[];
        for (var i = 0; i < 16; i++) {
          final ang = i * math.pi / 8;
          tire.add(Vec3(wx + 0.33 * math.cos(ang), y,
              0.33 + 0.33 * math.sin(ang)));
          hub.add(Vec3(wx + 0.17 * math.cos(ang), y,
              0.33 + 0.17 * math.sin(ang)));
        }
        faces.add(_Face(tire, trim));
        faces.add(_Face(hub, const Color(0xFFB9C4CE)));
      }
    }

    // Farois e lanternas.
    for (final side in [-1, 1]) {
      faces.add(_Face([
        Vec3(2.03, side * 0.45, 0.68), Vec3(2.03, side * 0.80, 0.68),
        Vec3(2.03, side * 0.80, 0.56), Vec3(2.03, side * 0.45, 0.56),
      ], const Color(0xFFFFE9A8)));
      faces.add(_Face([
        Vec3(-2.01, side * 0.80, 0.78), Vec3(-2.01, side * 0.45, 0.78),
        Vec3(-2.01, side * 0.45, 0.66), Vec3(-2.01, side * 0.80, 0.66),
      ], const Color(0xFFE5484D)));
    }
    return faces;
  }

  Color shade(Color color, double depth) {
    final factor = (1.0 - (depth + 2.2) * 0.07).clamp(0.55, 1.05);
    return Color.fromARGB(
      color.alpha,
      (color.red * factor).round().clamp(0, 255),
      (color.green * factor).round().clamp(0, 255),
      (color.blue * factor).round().clamp(0, 255),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Chao.
    final ground = Paint()..color = Colors.white.withOpacity(0.06);
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(size.width / 2, size.height * 0.86),
            width: size.width * 0.92,
            height: 44),
        ground);

    final faces = buildFaces();
    faces.sort((a, b) {
      double avg(_Face f) =>
          f.points.map(depthOf).reduce((x, y) => x + y) / f.points.length;
      return avg(b).compareTo(avg(a));
    });
    for (final face in faces) {
      final path = Path();
      for (var i = 0; i < face.points.length; i++) {
        final p = project(face.points[i]);
        if (i == 0) {
          path.moveTo(p.dx, p.dy);
        } else {
          path.lineTo(p.dx, p.dy);
        }
      }
      path.close();
      final depth =
          face.points.map(depthOf).reduce((x, y) => x + y) / face.points.length;
      canvas.drawPath(path, Paint()..color = shade(face.color, depth));
      canvas.drawPath(
          path,
          Paint()
            ..color = Colors.black.withOpacity(0.18)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.7);
    }

    // Marcadores dos modulos, do mais distante para o mais proximo.
    final sorted = [...markers]
      ..sort((a, b) => depthOf(b.position).compareTo(depthOf(a.position)));
    for (final marker in sorted) {
      final pos = project(marker.position);
      final color = switch (marker.state) {
        ModuleVisualState.fault => const Color(0xFFE5484D),
        ModuleVisualState.ok => const Color(0xFF3AE3A4),
        ModuleVisualState.unknown => const Color(0xFF9AA7B4),
      };
      final selected = marker.id == selectedId;
      if (marker.state == ModuleVisualState.fault || selected) {
        canvas.drawCircle(pos, selected ? 20 : 16,
            Paint()..color = color.withOpacity(0.28));
      }
      canvas.drawCircle(pos, selected ? 10 : 8, Paint()..color = color);
      canvas.drawCircle(
          pos,
          selected ? 10 : 8,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2);
      final text = TextPainter(
        text: TextSpan(
          text: marker.label,
          style: TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: selected ? FontWeight.bold : FontWeight.w600,
            shadows: const [Shadow(color: Colors.black, blurRadius: 4)],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, pos + Offset(-text.width / 2, -30));
    }
  }

  @override
  bool shouldRepaint(_CarPainter old) =>
      old.markers != markers || old.selectedId != selectedId;
}
