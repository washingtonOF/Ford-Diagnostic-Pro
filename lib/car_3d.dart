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
  Vec3 cross(Vec3 o) => Vec3(
      y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);
  double dot(Vec3 o) => x * o.x + y * o.y + z * o.z;
  double get length => math.sqrt(dot(this));
  Vec3 normalized() {
    final l = length;
    return l == 0 ? this : Vec3(x / l, y / l, z / l);
  }
}

/// Posicoes aproximadas dos modulos no New Fiesta (x = frente, z = altura).
const modulePositions = <String, Vec3>{
  'PCM': Vec3(1.45, -0.42, 0.82),
  'TCM': Vec3(1.20, 0.15, 0.40),
  'ABS': Vec3(0.85, 0.50, 0.80),
  'PSCM': Vec3(0.45, -0.42, 0.72),
  'RCM': Vec3(0.05, 0, 0.52),
};

const moduleLabels = <String, String>{
  'PCM': 'PCM Motor',
  'TCM': 'TCM Câmbio',
  'ABS': 'ABS Freios',
  'PSCM': 'PSCM Direção',
  'RCM': 'RCM Airbag',
};

/// Modelo 3D procedural de hatch prata estilo New Fiesta, giravel com o
/// dedo. Geometria com sombreamento por normal e ordenacao por
/// profundidade, sem asset externo.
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
  double yaw = -0.65;
  double pitch = 0.38;

  Vec3 rotate(Vec3 p) {
    final cy = math.cos(yaw), sy = math.sin(yaw);
    final cp = math.cos(pitch), sp = math.sin(pitch);
    final x1 = p.x * cy - p.y * sy;
    final y1 = p.x * sy + p.y * cy;
    final z2 = p.z * cp - y1 * sp;
    final y2 = p.z * sp + y1 * cp;
    return Vec3(x1, y2, z2);
  }

  Offset project(Vec3 p, Size size) {
    final r = rotate(p);
    final scale = size.width / 5.0;
    return Offset(
        size.width / 2 + r.x * scale, size.height * 0.60 - r.z * scale);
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
          var bestDist = 48.0;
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
            rotate: rotate,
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
  final Vec3 Function(Vec3) rotate;
  _CarPainter({
    required this.markers,
    required this.selectedId,
    required this.project,
    required this.depthOf,
    required this.rotate,
  });

  /// Extruda um perfil lateral (x,z) entre duas larguras, com topo mais
  /// estreito que a base para dar volume de carroceria.
  void extrude(List<_Face> faces, List<List<double>> profile,
      double halfBase, double halfTop, Color side, Color top,
      {double baseZ = 0.20}) {
    for (var i = 0; i + 1 < profile.length; i++) {
      final a = profile[i], b = profile[i + 1];
      faces.add(_Face([
        Vec3(a[0], -halfTop, a[1]), Vec3(b[0], -halfTop, b[1]),
        Vec3(b[0], -halfBase, baseZ), Vec3(a[0], -halfBase, baseZ),
      ], side));
      faces.add(_Face([
        Vec3(b[0], halfTop, b[1]), Vec3(a[0], halfTop, a[1]),
        Vec3(a[0], halfBase, baseZ), Vec3(b[0], halfBase, baseZ),
      ], side));
      faces.add(_Face([
        Vec3(a[0], -halfTop, a[1]), Vec3(a[0], halfTop, a[1]),
        Vec3(b[0], halfTop, b[1]), Vec3(b[0], -halfTop, b[1]),
      ], top));
    }
    final first = profile.first, last = profile.last;
    faces.add(_Face([
      Vec3(first[0], -halfTop, first[1]), Vec3(first[0], halfTop, first[1]),
      Vec3(first[0], halfBase, baseZ), Vec3(first[0], -halfBase, baseZ),
    ], side));
    faces.add(_Face([
      Vec3(last[0], halfTop, last[1]), Vec3(last[0], -halfTop, last[1]),
      Vec3(last[0], -halfBase, baseZ), Vec3(last[0], halfBase, baseZ),
    ], side));
  }

  List<_Face> buildFaces() {
    final faces = <_Face>[];
    const silver = Color(0xFFD3D8DD);
    const silverTop = Color(0xFFE8ECEF);
    const glass = Color(0xFF1D3442);
    const trim = Color(0xFF14181E);

    // Carroceria inferior: silhueta de hatch compacto, capô curto e
    // inclinado, traseira curta e alta.
    const bodyProfile = <List<double>>[
      [1.98, 0.34], [2.00, 0.52], [1.88, 0.66], [1.55, 0.74],
      [1.05, 0.80], [0.72, 0.84], [-1.45, 0.86], [-1.80, 0.84],
      [-1.94, 0.74], [-1.96, 0.50], [-1.92, 0.32],
    ];
    extrude(faces, bodyProfile, 0.86, 0.78, silver, silverTop);

    // Cabine: para-brisa bem inclinado, teto curvo, tampa traseira
    // inclinada de hatch.
    const cabProfile = <List<double>>[
      [0.80, 0.84], [0.45, 1.18], [0.10, 1.36], [-0.70, 1.40],
      [-1.15, 1.30], [-1.58, 0.90],
    ];
    // Laterais de vidro e teto prata por trecho.
    for (var i = 0; i + 1 < cabProfile.length; i++) {
      final a = cabProfile[i], b = cabProfile[i + 1];
      final isRoof = i == 2;
      const cabBase = 0.76, cabTop = 0.62;
      faces.add(_Face([
        Vec3(a[0], -cabTop, a[1]), Vec3(b[0], -cabTop, b[1]),
        Vec3(b[0], -cabBase, 0.84), Vec3(a[0], -cabBase, 0.84),
      ], isRoof ? silver : glass));
      faces.add(_Face([
        Vec3(b[0], cabTop, b[1]), Vec3(a[0], cabTop, a[1]),
        Vec3(a[0], cabBase, 0.84), Vec3(b[0], cabBase, 0.84),
      ], isRoof ? silver : glass));
      faces.add(_Face([
        Vec3(a[0], -cabTop, a[1]), Vec3(a[0], cabTop, a[1]),
        Vec3(b[0], cabTop, b[1]), Vec3(b[0], -cabTop, b[1]),
      ], isRoof ? silverTop : glass));
    }

    // Grade dianteira escura estilo Fiesta.
    faces.add(_Face([
      const Vec3(2.01, -0.42, 0.58), const Vec3(2.01, 0.42, 0.58),
      const Vec3(2.01, 0.34, 0.38), const Vec3(2.01, -0.34, 0.38),
    ], trim));

    // Rodas com caixa de roda escura, pneu e aro.
    for (final wx in [1.28, -1.28]) {
      for (final side in [-1, 1]) {
        final yArch = side * 0.865;
        final yTire = side * 0.885;
        List<Vec3> disc(double y, double radius, double cz) => [
              for (var i = 0; i < 20; i++)
                Vec3(wx + radius * math.cos(i * math.pi / 10), y,
                    cz + radius * math.sin(i * math.pi / 10))
            ];
        faces.add(_Face(disc(yArch, 0.40, 0.34), trim));
        faces.add(_Face(disc(yTire, 0.34, 0.34), const Color(0xFF0B0D10)));
        faces.add(_Face(disc(yTire, 0.20, 0.34), const Color(0xFF8E979F)));
        faces.add(_Face(disc(yTire, 0.07, 0.34), trim));
      }
    }

    // Faróis alongados e lanternas.
    for (final side in [-1, 1]) {
      faces.add(_Face([
        Vec3(1.97, side * 0.48, 0.70), Vec3(1.86, side * 0.80, 0.68),
        Vec3(1.88, side * 0.80, 0.58), Vec3(1.99, side * 0.48, 0.58),
      ], const Color(0xFFBFE9FF)));
      faces.add(_Face([
        Vec3(-1.95, side * 0.78, 0.80), Vec3(-1.90, side * 0.42, 0.80),
        Vec3(-1.92, side * 0.42, 0.68), Vec3(-1.97, side * 0.78, 0.68),
      ], const Color(0xFFE5484D)));
      // Retrovisores.
      faces.add(_Face([
        Vec3(0.62, side * 0.86, 0.98), Vec3(0.48, side * 0.86, 0.98),
        Vec3(0.48, side * 0.86, 0.86), Vec3(0.62, side * 0.86, 0.86),
      ], silver));
    }
    return faces;
  }

  Color shaded(Color color, _Face face) {
    if (face.points.length < 3) return color;
    final normal = (face.points[1] - face.points[0])
        .cross(face.points[2] - face.points[0])
        .normalized();
    final rotated = rotate(normal);
    const light = Vec3(-0.4, -0.6, 0.8);
    final intensity = (rotated.dot(light.normalized())).abs();
    final factor = 0.62 + 0.45 * intensity;
    return Color.fromARGB(
      color.alpha,
      (color.red * factor).round().clamp(0, 255),
      (color.green * factor).round().clamp(0, 255),
      (color.blue * factor).round().clamp(0, 255),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final ground = Paint()..color = Colors.black.withOpacity(0.35);
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(size.width / 2, size.height * 0.88),
            width: size.width * 0.90,
            height: 40),
        ground);

    final faces = buildFaces();
    double avgDepth(_Face f) =>
        f.points.map(depthOf).reduce((x, y) => x + y) / f.points.length;
    faces.sort((a, b) => avgDepth(b).compareTo(avgDepth(a)));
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
      canvas.drawPath(path, Paint()..color = shaded(face.color, face));
      canvas.drawPath(
          path,
          Paint()
            ..color = Colors.black.withOpacity(0.10)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.6);
    }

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
        canvas.drawCircle(pos, selected ? 19 : 15,
            Paint()..color = color.withOpacity(0.30));
      }
      canvas.drawCircle(pos, selected ? 9 : 7, Paint()..color = color);
      canvas.drawCircle(
          pos,
          selected ? 9 : 7,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2);
      // Rotulo apenas do selecionado ou com falha, para nao poluir.
      if (selected || marker.state == ModuleVisualState.fault) {
        final text = TextPainter(
          text: TextSpan(
            text: marker.label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.bold,
              shadows: [Shadow(color: Colors.black, blurRadius: 5)],
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final labelPos = pos + Offset(-text.width / 2, -32);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(labelPos.dx - 5, labelPos.dy - 2,
                  text.width + 10, text.height + 4),
              const Radius.circular(6)),
          Paint()..color = Colors.black.withOpacity(0.55),
        );
        text.paint(canvas, labelPos);
      }
    }
  }

  @override
  bool shouldRepaint(_CarPainter old) =>
      old.markers != markers || old.selectedId != selectedId;
}
