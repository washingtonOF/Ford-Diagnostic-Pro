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
/// dedo. Silhuetas laterais inteiras, descarte das faces voltadas para
/// tras e sombreamento por normal, sem asset externo.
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
  double yaw = 0.65;
  double pitch = 0.38;

  Vec3 rotate(Vec3 p) {
    final cy = math.cos(yaw), sy = math.sin(yaw);
    final cp = math.cos(pitch), sp = math.sin(pitch);
    final x1 = p.x * cy - p.y * sy;
    final y1 = p.x * sy + p.y * cy;
    return Vec3(x1, p.z * sp + y1 * cp, p.z * cp - y1 * sp);
  }

  Offset project(Vec3 p, Size size) {
    final r = rotate(p);
    final scale = size.width / 5.0;
    return Offset(
        size.width / 2 + r.x * scale, size.height * 0.62 - r.z * scale);
  }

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
  final bool noCull;
  const _Face(this.points, this.color, {this.noCull = false});
}

class _CarPainter extends CustomPainter {
  final List<ModuleMarker> markers;
  final String? selectedId;
  final Offset Function(Vec3) project;
  final Vec3 Function(Vec3) rotate;
  _CarPainter({
    required this.markers,
    required this.selectedId,
    required this.project,
    required this.rotate,
  });

  static const silver = Color(0xFFCDD4DA);
  static const top = Color(0xFFE9EDEF);
  static const glass = Color(0xFF182C3A);
  static const trim = Color(0xFF12161C);

  double depthOf(Vec3 p) => rotate(p).y;

  void extruded(List<_Face> faces, List<List<double>> profile,
      double halfBase, double halfTop, Color side, Color topColor,
      double baseZ) {
    for (final sgn in [-1, 1]) {
      final pts = <Vec3>[
        for (final p in profile) Vec3(p[0], sgn * halfBase, p[1]),
        Vec3(profile.last[0], sgn * halfBase, baseZ),
        Vec3(profile.first[0], sgn * halfBase, baseZ),
      ];
      faces.add(_Face(sgn > 0 ? pts.reversed.toList() : pts, side));
      for (var i = 0; i + 1 < profile.length; i++) {
        final a = profile[i], b = profile[i + 1];
        faces.add(_Face([
          Vec3(a[0], sgn * halfTop, a[1]), Vec3(b[0], sgn * halfTop, b[1]),
          Vec3(b[0], sgn * halfBase, b[1]), Vec3(a[0], sgn * halfBase, a[1]),
        ], topColor));
      }
    }
    for (var i = 0; i + 1 < profile.length; i++) {
      final a = profile[i], b = profile[i + 1];
      faces.add(_Face([
        Vec3(a[0], -halfTop, a[1]), Vec3(a[0], halfTop, a[1]),
        Vec3(b[0], halfTop, b[1]), Vec3(b[0], -halfTop, b[1]),
      ], topColor));
    }
    final f = profile.first, l = profile.last;
    faces.add(_Face([
      Vec3(f[0], -halfBase, f[1]), Vec3(f[0], halfBase, f[1]),
      Vec3(f[0], halfBase, baseZ), Vec3(f[0], -halfBase, baseZ),
    ], side));
    faces.add(_Face([
      Vec3(l[0], halfBase, l[1]), Vec3(l[0], -halfBase, l[1]),
      Vec3(l[0], -halfBase, baseZ), Vec3(l[0], halfBase, baseZ),
    ], side));
  }

  List<_Face> buildFaces() {
    final faces = <_Face>[];
    const body = <List<double>>[
      [1.98, 0.36], [2.00, 0.54], [1.90, 0.68], [1.58, 0.76],
      [1.08, 0.82], [0.74, 0.86], [-1.42, 0.88], [-1.78, 0.86],
      [-1.93, 0.76], [-1.96, 0.52], [-1.92, 0.34],
    ];
    extruded(faces, body, 0.85, 0.74, silver, top, 0.22);

    const cab = <List<double>>[
      [0.82, 0.86], [0.48, 1.20], [0.12, 1.38], [-0.68, 1.42],
      [-1.12, 1.32], [-1.56, 0.90],
    ];
    for (final sgn in [-1, 1]) {
      final pts = <Vec3>[
        for (final p in cab) Vec3(p[0], sgn * 0.72, p[1]),
        Vec3(cab.last[0], sgn * 0.72, 0.86),
        Vec3(cab.first[0], sgn * 0.72, 0.86),
      ];
      faces.add(_Face(sgn > 0 ? pts.reversed.toList() : pts, glass));
    }
    for (var i = 0; i + 1 < cab.length; i++) {
      final a = cab[i], b = cab[i + 1];
      faces.add(_Face([
        Vec3(a[0], -0.60, a[1]), Vec3(a[0], 0.60, a[1]),
        Vec3(b[0], 0.60, b[1]), Vec3(b[0], -0.60, b[1]),
      ], i == 2 ? top : glass));
      for (final sgn in [-1, 1]) {
        faces.add(_Face([
          Vec3(a[0], sgn * 0.60, a[1]), Vec3(b[0], sgn * 0.60, b[1]),
          Vec3(b[0], sgn * 0.72, b[1]), Vec3(a[0], sgn * 0.72, a[1]),
        ], i == 2 ? silver : glass));
      }
    }

    final near = rotate(const Vec3(0, 1, 0)).y > 0 ? 1 : -1;
    // Detalhes do lado da camera: saia, linha de cintura e pilares.
    final y = near * 0.856;
    faces.add(_Face([
      Vec3(1.85, y, 0.30), Vec3(-1.85, y, 0.30),
      Vec3(-1.85, y, 0.22), Vec3(1.85, y, 0.22),
    ], trim, noCull: true));
    faces.add(_Face([
      Vec3(1.80, y, 0.62), Vec3(-1.80, y, 0.66),
      Vec3(-1.80, y, 0.62), Vec3(1.80, y, 0.58),
    ], const Color(0xFFA0A8AF), noCull: true));
    for (final pillar in [
      [0.60, 0.46, 0.86, 1.24],
      [-0.22, -0.36, 0.86, 1.40],
      [-1.02, -1.18, 0.86, 1.30],
    ]) {
      faces.add(_Face([
        Vec3(pillar[0], near * 0.726, pillar[2]),
        Vec3(pillar[1], near * 0.726, pillar[3]),
        Vec3(pillar[1] - 0.10, near * 0.726, pillar[3]),
        Vec3(pillar[0] - 0.10, near * 0.726, pillar[2]),
      ], silver, noCull: true));
    }

    // Grade dianteira.
    faces.add(const _Face([
      Vec3(2.01, -0.40, 0.60), Vec3(2.01, 0.40, 0.60),
      Vec3(2.01, 0.32, 0.40), Vec3(2.01, -0.32, 0.40),
    ], trim));

    // Rodas somente do lado da camera.
    for (final wx in [1.26, -1.26]) {
      for (final spec in [
        [0.855, 0.41, trim],
        [0.875, 0.345, const Color(0xFF0A0C0F)],
        [0.88, 0.205, const Color(0xFF969EA6)],
        [0.885, 0.075, trim],
      ]) {
        final yy = near * (spec[0] as double);
        final r = spec[1] as double;
        faces.add(_Face([
          for (var i = 0; i < 24; i++)
            Vec3(wx + r * math.cos(i * math.pi / 12), yy,
                0.345 + r * math.sin(i * math.pi / 12))
        ], spec[2] as Color, noCull: true));
      }
    }

    for (final sgn in [-1, 1]) {
      faces.add(_Face([
        Vec3(1.96, sgn * 0.46, 0.72), Vec3(1.84, sgn * 0.82, 0.70),
        Vec3(1.86, sgn * 0.82, 0.60), Vec3(1.98, sgn * 0.46, 0.60),
      ], const Color(0xFFAFE1FA)));
      faces.add(_Face([
        Vec3(-1.94, sgn * 0.80, 0.82), Vec3(-1.88, sgn * 0.44, 0.82),
        Vec3(-1.90, sgn * 0.44, 0.70), Vec3(-1.96, sgn * 0.80, 0.70),
      ], const Color(0xFFDC3C42)));
      faces.add(_Face([
        Vec3(0.64, sgn * 0.88, 1.00), Vec3(0.48, sgn * 0.88, 1.00),
        Vec3(0.48, sgn * 0.88, 0.88), Vec3(0.64, sgn * 0.88, 0.88),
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
    const light = Vec3(-0.35, -0.55, 0.75);
    final intensity = rotated.dot(light.normalized()).abs();
    final factor = 0.60 + 0.48 * intensity;
    return Color.fromARGB(
      color.alpha,
      (color.red * factor).round().clamp(0, 255),
      (color.green * factor).round().clamp(0, 255),
      (color.blue * factor).round().clamp(0, 255),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(size.width / 2, size.height * 0.86),
            width: size.width * 0.84,
            height: 36),
        Paint()..color = Colors.black.withOpacity(0.35));

    final faces = buildFaces();
    double sortKey(_Face f) =>
        f.points.map(depthOf).reduce((x, y) => x + y) / f.points.length +
        (f.noCull ? 10 : 0);
    faces.sort((a, b) => sortKey(a).compareTo(sortKey(b)));
    for (final face in faces) {
      if (!face.noCull) {
        final c = face.points.reduce((x, y) => x + y);
        final center = Vec3(c.x / face.points.length,
            c.y / face.points.length, c.z / face.points.length);
        final outward = Vec3(center.x, center.y, center.z - 0.55);
        if (rotate(outward).y <= 0) continue;
      }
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
    }

    final sorted = [...markers]
      ..sort((a, b) => depthOf(a.position).compareTo(depthOf(b.position)));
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
  bool shouldRepaint(_CarPainter old) => true;
}
