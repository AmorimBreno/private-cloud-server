import 'dart:math' as math;
import 'dart:ui' show PointMode;

import 'package:flutter/painting.dart';

import '../../../comum/tipo.dart';
import '../../../dados/anotacoes.dart' show Mapa;
import '../../calendario/tipos.dart' show coresPostit;

const tintasLousa = ['#22252d', '#e0634f', '#eab42c', '#3f9d6c', '#4f86de', '#8d72cf'];
const nomesTinta = ['Preto', 'Vermelho', 'Amarelo', 'Verde', 'Azul', 'Lilás'];
const postitsLousa = ['amarelo', 'rosa', 'azul', 'verde', 'lilas', 'branco'];

Color corHex(Object? c, [Color ou = const Color(0xff22252d)]) {
  if (c is! String || c.length != 7) return ou;
  final n = int.tryParse(c.substring(1), radix: 16);
  return n == null ? ou : Color(0xff000000 | n);
}

/// Uma coisa no quadro branco. O mapa é o do design e não muda no lugar.
class ItemLousa {
  ItemLousa(this.m);
  final Mapa m;
  String get t => m['t'] as String? ?? '';
  String get txt => '${m['txt'] ?? ''}';
  double n(String k, [double ou = 0]) => (m[k] as num?)?.toDouble() ?? ou;
  ItemLousa com(Mapa x) => ItemLousa({...m, ...x});

  bool get comCaixa => t == 'forma' || t == 'post';
  late final List<Offset> pontos = [
    for (final p in m['p'] as List? ?? const [])
      if (p is List && p.length > 1) Offset((p[0] as num).toDouble(), (p[1] as num).toDouble()),
  ];

  late final Rect caixa = () {
    if (t == 'traco') {
      if (pontos.isEmpty) return Rect.zero;
      var r = Rect.fromPoints(pontos.first, pontos.first);
      for (final p in pontos) {
        r = r.expandToInclude(Rect.fromPoints(p, p));
      }
      return r;
    }
    if (comCaixa) return Rect.fromLTWH(n('x'), n('y'), n('w'), n('h'));
    return Offset(n('x'), n('y')) & _tp.size;
  }();

  /// O que ele suja na tela, com sombra e giro.
  late final Rect alcance = t == 'post' ? caixa.inflate(12 + caixa.longestSide * (n('r') == 0 ? 0 : .1)) : caixa.inflate(math.max(4, n('w', 4)));

  late final TextPainter _tp = TextPainter(
    textDirection: TextDirection.ltr,
    text: t == 'post'
        ? TextSpan(text: txt, style: figtree(20, peso: 600, altura: 1.25, cor: const Color(0xff23262e)))
        : TextSpan(text: txt.isEmpty ? ' ' : txt, style: figtree(n('s', 24), peso: 500, altura: 1.25, cor: corHex(m['c']))),
  )..layout(maxWidth: t == 'post' ? math.max(1, n('w') - 36) : double.infinity);

  late final Path _curva = () {
    final p = Path(), l = pontos;
    if (l.isEmpty) return p;
    p.moveTo(l.first.dx, l.first.dy);
    if (l.length < 3) {
      for (final q in l.skip(1)) {
        p.lineTo(q.dx, q.dy);
      }
      if (l.length == 1) p.relativeLineTo(.1, 0);
      return p;
    }
    for (var i = 1; i < l.length - 1; i++) {
      final z = (l[i] + l[i + 1]) / 2;
      p.quadraticBezierTo(l[i].dx, l[i].dy, z.dx, z.dy);
    }
    return p..lineTo(l.last.dx, l.last.dy);
  }();

  bool pega(Offset p, [double folga = 6]) {
    if (!caixa.inflate(folga + n('w', 4) / 2 * (t == 'traco' ? 1 : 0)).contains(p)) return false;
    if (t != 'traco') return true;
    for (var i = 0; i < pontos.length; i++) {
      final a = pontos[i], b = pontos[math.min(i + 1, pontos.length - 1)], d = b - a, k = d.distanceSquared;
      final f = k == 0 ? 0.0 : (((p - a).dx * d.dx + (p - a).dy * d.dy) / k).clamp(0.0, 1.0);
      if ((a + d * f - p).distance < folga + n('w', 4) / 2) return true;
    }
    return false;
  }

  /// [semTexto] enquanto o texto é editado por cima.
  void pinta(Canvas c, {bool semTexto = false}) {
    switch (t) {
      case 'traco':
        c.drawPath(
          _curva,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = n('w', 4)
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = corHex(m['c']),
        );
      case 'forma':
        final k = corHex(m['c']);
        final cheio = Paint()..color = k.withAlpha(0x22), linha = Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = k;
        if (m['k'] == 'oval') {
          c
            ..drawOval(caixa, cheio)
            ..drawOval(caixa, linha);
        } else {
          final r = RRect.fromRectAndRadius(caixa, const Radius.circular(14));
          c
            ..drawRRect(r, cheio)
            ..drawRRect(r, linha);
        }
      case 'post':
        final o = caixa.center, r = RRect.fromRectAndRadius(caixa, const Radius.circular(16));
        c
          ..save()
          ..translate(o.dx, o.dy)
          ..rotate(n('r') * math.pi / 180)
          ..translate(-o.dx, -o.dy)
          ..drawRRect(r.shift(const Offset(0, 5)), Paint()..color = const Color(0x1a161828))
          ..drawRRect(r, Paint()..color = coresPostit[m['c']] ?? coresPostit['amarelo']!)
          ..drawRRect(r, Paint()..style = PaintingStyle.stroke..color = const Color(0x17161828));
        if (!semTexto) {
          final corta = _tp.height > caixa.height - 18;
          if (corta) c.clipRect(caixa);
          _tp.paint(c, caixa.topLeft + const Offset(18, 18));
        }
        c.restore();
      default:
        if (!semTexto) _tp.paint(c, caixa.topLeft);
    }
  }
}

List<ItemLousa> leItens(Object? v) => [if (v is List) for (final x in v) if (x is Map) ItemLousa(x.cast())];

Rect limitesLousa(Iterable<ItemLousa> l) => l.isEmpty ? const Rect.fromLTRB(0, 0, 600, 260) : l.map((i) => i.caixa).reduce((a, b) => a.expandToInclude(b));

/// O retângulo do mundo que a prévia mostra.
Rect vistaLousa(List<ItemLousa> l) {
  final b = limitesLousa(l);
  return Rect.fromCenter(center: b.center, width: math.max(420, b.width) + 80, height: math.max(180, b.height) + 80);
}

/// Encaixa tudo em [onde], sem deformar.
void pintaVistaLousa(Canvas c, List<ItemLousa> l, Rect onde) {
  final v = vistaLousa(l), k = math.min(onde.width / v.width, onde.height / v.height);
  c
    ..save()
    ..clipRect(onde)
    ..translate(onde.center.dx - v.center.dx * k, onde.center.dy - v.center.dy * k)
    ..scale(k);
  for (final i in l) {
    i.pinta(c);
  }
  c.restore();
}

/// Os pontinhos do fundo.
void pintaPontos(Canvas c, Rect r, double passo, Offset de, {double raio = 1, Color cor = const Color(0xffdcdfe7)}) {
  final pts = <Offset>[];
  for (var y = r.top + (de.dy - r.top) % passo; y < r.bottom; y += passo) {
    for (var x = r.left + (de.dx - r.left) % passo; x < r.right; x += passo) {
      pts.add(Offset(x, y));
    }
  }
  c.drawPoints(PointMode.points, pts, Paint()..color = cor..strokeCap = StrokeCap.round..strokeWidth = raio * 2);
}
