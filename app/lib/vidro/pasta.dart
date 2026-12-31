import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// Medidas da pasta no design, antes da escala.
const tamanhoPasta = Size(220, 176);

@immutable
class CorPasta {
  const CorPasta(this.id, this.fundo, this.tinta);
  final String id;
  final Color fundo;
  final Color tinta;

  static const vidro = CorPasta('vidro', Color(0xffcdd1da), Color(0xfff3f4f7));
  static const azul = CorPasta('azul', Color(0xff5b97ee), Color(0xffaaccff));
  static const rosa = CorPasta('rosa', Color(0xffee78a6), Color(0xffffbed4));
  static const amarelo = CorPasta(
    'amarelo',
    Color(0xffefb91f),
    Color(0xffffde7a),
  );
  static const lilas = CorPasta('lilas', Color(0xff9d7fdc), Color(0xffd6c5f7));
  static const turquesa = CorPasta(
    'turquesa',
    Color(0xff2cada8),
    Color(0xff9ee6e2),
  );
  static const coral = CorPasta('coral', Color(0xffec6655), Color(0xffffb8ac));
  static const verde = CorPasta('verde', Color(0xff33b57c), Color(0xffa8e9c7));

  static const todas = [
    vidro,
    azul,
    rosa,
    amarelo,
    lilas,
    turquesa,
    coral,
    verde,
  ];
}

/// Uma figurinha colada na frente: centro em medidas da pasta e giro em graus.
@immutable
class Figurinha {
  const Figurinha(this.imagem, this.x, this.y, this.giro);
  final ui.Image imagem;
  final double x;
  final double y;
  final double giro;

  @override
  bool operator ==(Object other) =>
      other is Figurinha &&
      identical(other.imagem, imagem) &&
      other.x == x &&
      other.y == y &&
      other.giro == giro;
  @override
  int get hashCode => Object.hash(imagem, x, y, giro);
}

/// Tudo o que define a aparência de uma pasta. Pastas iguais dividem a imagem.
@immutable
class PelePasta {
  const PelePasta({
    required this.cor,
    this.papel1,
    this.papel2,
    this.papel3,
    this.figurinhas = const [],
  });
  final CorPasta cor;
  final ui.Image? papel1;
  final ui.Image? papel2;
  final ui.Image? papel3;
  final List<Figurinha> figurinhas;

  @override
  bool operator ==(Object other) {
    final o = other;
    if (o is! PelePasta ||
        o.cor.id != cor.id ||
        !identical(o.papel1, papel1) ||
        !identical(o.papel2, papel2) ||
        !identical(o.papel3, papel3) ||
        o.figurinhas.length != figurinhas.length) {
      return false;
    }
    for (var i = 0; i < figurinhas.length; i++) {
      if (o.figurinhas[i] != figurinhas[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode =>
      Object.hash(cor.id, papel1, papel2, papel3, Object.hashAll(figurinhas));
}

/// Quanto cada parte já abriu, de 0 (fechada) a 1 (aberta).
@immutable
class Abertura {
  const Abertura(this.papel1, this.papel2, this.papel3, this.frente);
  static const fechada = Abertura(0, 0, 0, 0);
  final double papel1;
  final double papel2;
  final double papel3;
  final double frente;
  bool get parada => papel1 == 0 && papel2 == 0 && papel3 == 0 && frente == 0;
}

final Path _costas = _caminhoCostas();
final Path _aba = _caminhoAba();
final Rect _tudo = Offset.zero & tamanhoPasta;

Path _caminhoCostas() => Path()
  ..moveTo(24, 34)
  ..quadraticBezierTo(24, 20, 38, 20)
  ..lineTo(92, 20)
  ..cubicTo(104, 20, 106, 34, 120, 34)
  ..lineTo(182, 34)
  ..quadraticBezierTo(196, 34, 196, 48)
  ..lineTo(196, 152)
  ..quadraticBezierTo(196, 166, 182, 166)
  ..lineTo(38, 166)
  ..quadraticBezierTo(24, 166, 24, 152)
  ..close();

Path _caminhoAba() => Path()
  ..moveTo(0, 14)
  ..quadraticBezierTo(0, 0, 14, 0)
  ..lineTo(72, 0)
  ..cubicTo(88, 0, 90, 20, 108, 20)
  ..lineTo(170, 20)
  ..quadraticBezierTo(184, 20, 184, 34)
  ..lineTo(184, 106)
  ..quadraticBezierTo(184, 120, 170, 120)
  ..lineTo(14, 120)
  ..quadraticBezierTo(0, 120, 0, 106)
  ..close();

/// `saturate(s)` do CSS.
ColorFilter _satura(double s) => ColorFilter.matrix([
  .213 + .787 * s, .715 - .715 * s, .072 - .072 * s, 0, 0, //
  .213 - .213 * s, .715 + .285 * s, .072 - .072 * s, 0, 0,
  .213 - .213 * s, .715 - .715 * s, .072 + .928 * s, 0, 0,
  0, 0, 0, 1, 0,
]);

ui.ImageFilter _borra(double s) =>
    ui.ImageFilter.blur(sigmaX: s, sigmaY: s, tileMode: TileMode.decal);

/// `drop-shadow(0 dy sigma cor)` do CSS: sombra da silhueta de [desenha].
void _comSombra(
  Canvas c,
  double dy,
  double sigma,
  Color cor,
  void Function(Canvas) desenha,
) {
  c.saveLayer(
    null,
    Paint()
      ..imageFilter = _borra(sigma)
      ..colorFilter = ColorFilter.mode(cor, BlendMode.srcIn),
  );
  c.translate(0, dy);
  desenha(c);
  c.restore();
  desenha(c);
}

void _papel(
  Canvas c,
  ui.Image? im,
  double x,
  double y,
  double giro,
  Offset anda,
  double giraMais,
  double t,
) {
  if (im == null) return;
  c.save();
  c.translate(x + 40 + anda.dx * t, y + 48 + anda.dy * t);
  c.rotate((giro + giraMais * t) * math.pi / 180);
  c.translate(-40, -48);
  const r = Rect.fromLTWH(0, 0, 80, 96);
  // A sombra do CSS nasce antes do giro: por isso fica dentro do save.
  c.drawRect(
    r.shift(const Offset(0, 2)),
    Paint()
      ..color = const Color.fromRGBO(20, 24, 40, .16)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
  );
  _imagem(c, im, r);
  c.restore();
}

void _imagem(Canvas c, ui.Image im, Rect r) => c.drawImageRect(
  im,
  Offset.zero & Size(im.width.toDouble(), im.height.toDouble()),
  r,
  Paint()..filterQuality = FilterQuality.medium,
);

void _fundoEPapeis(Canvas c, PelePasta p, Abertura a) {
  c.drawPath(_costas, Paint()..color = p.cor.fundo);
  _papel(c, p.papel1, 36, 12, -8, const Offset(-2, -12), -4, a.papel1);
  _papel(c, p.papel3, 104, 18, 8, const Offset(3, -13), 4, a.papel3);
  _papel(c, p.papel2, 70, 4, -1, const Offset(0, -10), 0, a.papel2);
}

/// `perspective(520px) rotateX(-14deg)` em torno de 50% 96%.
Matrix4 _giroDaAba(double t) {
  const ox = 110.0, oy = 176 * .96;
  return Matrix4.translationValues(ox, oy, 0)
    ..multiply(Matrix4.identity()..setEntry(3, 2, -t / 520))
    ..multiply(Matrix4.rotationX(-14 * t * math.pi / 180))
    ..multiply(Matrix4.translationValues(-ox, -oy, 0));
}

void _frente(Canvas c, PelePasta p, ui.Image vidro) {
  final Color tinta = p.cor.tinta;
  c.save();
  c.translate(18, 50);
  c.save();
  c.clipPath(_aba);
  const r = Rect.fromLTWH(0, 0, 184, 120);
  c.drawRect(r, Paint()..color = tinta);
  _imagem(c, vidro, r);
  c.drawRect(
    r,
    Paint()
      ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, 120), [
        tinta.withValues(alpha: .52),
        tinta.withValues(alpha: .82),
      ]),
  );
  c.restore();
  c.drawPath(
    _aba,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color.fromRGBO(120, 128, 148, .2),
  );
  c.restore();
  for (final f in p.figurinhas) {
    c.save();
    c.translate(f.x, f.y);
    c.rotate(f.giro * math.pi / 180);
    _imagem(c, f.imagem, const Rect.fromLTWH(-32, -32, 64, 64));
    c.restore();
  }
}

/// Imagens prontas de pastas, por aparência e densidade de tela.
///
/// O vidro fosco é um desfoque de uma cena parada, então é calculado uma vez.
/// Uma pasta em repouso é uma imagem só; o desfoque nunca roda por quadro.
class CachePastas {
  CachePastas({this.limite = 96});
  static final CachePastas instancia = CachePastas();
  final int limite;
  final LinkedHashMap<(PelePasta, double), _Pronta> _itens = LinkedHashMap();

  /// Folga em volta da pasta para a sombra caber.
  static const folga = EdgeInsets.fromLTRB(40, 40, 40, 50);

  int get quantas => _itens.length;

  _Pronta _pega(PelePasta p, double escala) {
    final k = (p, escala);
    final ja = _itens.remove(k);
    if (ja != null) return _itens[k] = ja;
    final nova = _faz(p, escala);
    _itens[k] = nova;
    while (_itens.length > limite) {
      _itens.remove(_itens.keys.first)!.solta();
    }
    return nova;
  }

  static _Pronta _faz(PelePasta p, double e) {
    final g = ui.PictureRecorder();
    final c = Canvas(g)..scale(e);
    c.translate(-18, -50);
    c.saveLayer(null, Paint()..colorFilter = _satura(1.2));
    c.saveLayer(null, Paint()..imageFilter = _borra(9));
    _fundoEPapeis(c, p, Abertura.fechada);
    c.restore();
    c.restore();
    final vidro = _tira(g, 184 * e, 120 * e);

    final g2 = ui.PictureRecorder();
    final c2 = Canvas(g2)..scale(e);
    c2.translate(folga.left, folga.top);
    pintaPasta(c2, p, Abertura.fechada, vidro);
    final t = folga.inflateSize(tamanhoPasta);
    return _Pronta(vidro, _tira(g2, t.width * e, t.height * e));
  }

  static ui.Image _tira(ui.PictureRecorder g, double w, double h) {
    final f = g.endRecording();
    final im = f.toImageSync(w.ceil(), h.ceil());
    f.dispose();
    return im;
  }

  void limpa() {
    for (final p in _itens.values) {
      p.solta();
    }
    _itens.clear();
  }
}

class _Pronta {
  _Pronta(this.vidro, this.repouso);
  final ui.Image vidro;
  final ui.Image repouso;
  void solta() {
    vidro.dispose();
    repouso.dispose();
  }
}

/// Desenha a pasta inteira, com a sombra, em qualquer ponto da abertura.
void pintaPasta(Canvas c, PelePasta p, Abertura a, ui.Image vidro) {
  _comSombra(c, 10, 12, const Color.fromRGBO(30, 36, 60, .12), (c) {
    _fundoEPapeis(c, p, a);
    c.save();
    if (a.frente != 0) c.transform(_giroDaAba(a.frente).storage);
    _frente(c, p, vidro);
    c.restore();
  });
}

class PintorPasta extends CustomPainter {
  PintorPasta({
    required this.pele,
    required this.abertura,
    required this.densidade,
    super.repaint,
  });
  final PelePasta pele;
  final ValueGetter<Abertura> abertura;
  final double densidade;

  @override
  void paint(Canvas canvas, Size size) {
    final e = size.width / tamanhoPasta.width;
    final pronta = CachePastas.instancia._pega(pele, e * densidade);
    canvas.save();
    canvas.scale(e);
    final a = abertura();
    if (a.parada) {
      const f = CachePastas.folga;
      final im = pronta.repouso, d = e * densidade;
      canvas.drawImageRect(
        im,
        Offset.zero & Size(im.width.toDouble(), im.height.toDouble()),
        Rect.fromLTWH(-f.left, -f.top, im.width / d, im.height / d),
        Paint()..filterQuality = FilterQuality.low,
      );
    } else {
      pintaPasta(canvas, pele, a, pronta.vidro);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(PintorPasta v) =>
      v.pele != pele || v.densidade != densidade;

  @override
  bool hitTest(Offset position) => _tudo.contains(position);
}
