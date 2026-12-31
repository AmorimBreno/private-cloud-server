import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../pele.dart';
import 'cores.dart';

/// Os giros do livro de pé: acompanha o ponteiro, vira para mostrar as folhas
/// e dá a volta para trocar de volume.
class GiroLivro extends ChangeNotifier {
  GiroLivro(TickerProvider vsync) {
    _relogio = vsync.createTicker(_quadro);
  }
  static const _ty = -30.0, _vy = -61.0;
  late final Ticker _relogio;
  Duration? _antes;

  final _my = MolaSolta(90, 15), _mx = MolaSolta(90, 15);
  final _folhas = MolaSolta(150, 21), _vol = MolaSolta(170, 26);
  double _espera = -1, _troca = -1, _partida = 0;
  VoidCallback? _naTroca;

  /// Passando para o vizinho, o livro gira mais um pouco.
  double extra = 0;

  double giroY(double uu) =>
      (_ty + _my.x * (1 - _folhas.x * .8) + extra + _vol.x + _folhas.x * (_vy - _ty)) * uu;
  double giroX(double uu) => (2 + _mx.x * (1 - _folhas.x * .7) - _folhas.x * 11) * uu;

  void olha(Offset? p) {
    _my.alvo = p == null ? 0 : (p.dx - .3) * 24;
    _mx.alvo = p == null ? 0 : -(p.dy - .45) * 11;
    _liga();
  }

  /// Mexeu na página: o livro vira de lado e, ao soltar, espera um pouco e volta.
  void folheia(bool liga) {
    if (liga) {
      _espera = -1;
      _folhas.alvo = 1;
    } else {
      _espera = 1100;
    }
    _liga();
  }

  /// Gira até ficar de perfil, chama [aoVirar] e volta mostrando o novo.
  void vira(VoidCallback aoVirar) {
    _naTroca = aoVirar;
    if (_troca >= 0) return;
    _troca = 0;
    _partida = _vol.x;
    _espera = -1;
    _folhas.alvo = 0;
    _liga();
  }

  void _liga() {
    if (_relogio.isActive) return;
    _antes = null;
    _relogio.start();
  }

  void _quadro(Duration t) {
    final ms = _antes == null ? 0.0 : math.min(48.0, (t - _antes!).inMicroseconds / 1000);
    _antes = t;
    var anda = false;
    if (_espera >= 0) {
      _espera -= ms;
      if (_espera < 0) _folhas.alvo = 0;
      anda = true;
    }
    for (final m in [_my, _mx, _folhas]) {
      if (m.passo(ms)) anda = true;
    }
    if (_troca >= 0) {
      _troca += ms;
      final k = math.min(1.0, _troca / 130);
      _vol.x = misto(_partida, -90 - _ty - _my.x * (1 - _folhas.x * .8) - _folhas.x * (_vy - _ty), k * k);
      if (k >= 1) {
        _troca = -1;
        _vol
          ..v = 0
          ..alvo = 0;
        _naTroca?.call();
        _naTroca = null;
      }
      anda = true;
    } else if (_vol.passo(ms)) {
      anda = true;
    }
    if (!anda) _relogio.stop();
    notifyListeners();
  }

  @override
  void dispose() {
    _relogio.dispose();
    super.dispose();
  }
}

/// O livro em 3D. Com [uu] em 0 ele está chapado, igual à capa de onde veio.
class Livro3D extends StatefulWidget {
  const Livro3D({super.key, required this.obra, required this.volume, required this.giro, required this.uu, required this.muda, required this.pct, this.fonte = 26});
  final Titulo obra;
  final int? volume;
  final GiroLivro giro;
  final double Function() uu;
  final Listenable muda;

  /// Quanto já foi lido, de 0 a 1.
  final double pct;
  final double fonte;

  @override
  State<Livro3D> createState() => _Livro3DState();
}

class _Livro3DState extends State<Livro3D> with SingleTickerProviderStateMixin {
  late final _t = TransicoesCss(this, [Transicao(duracao: 500, valor: widget.pct)]);

  @override
  void didUpdateWidget(Livro3D old) {
    super.didUpdateWidget(old);
    if (old.pct != widget.pct) _t.vai(0, widget.pct, seco: calmo(context));
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.obra, muda = Listenable.merge([widget.giro, widget.muda, _t]);
    return LayoutBuilder(
      builder: (context, c) {
        final g = c.maxHeight * o.espessura(widget.volume);
        return Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(painter: _Corpo(this, muda, g)),
            Movido(
              repinta: muda,
              transforma: (s) => _face(s, widget.giro, widget.uu())..translateByDouble(0, 0, g / 2, 1),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(borderRadius: cantosDoLivro, child: Capa(o, fonte: widget.fonte, volume: widget.volume)),
                  Movido(
                    repinta: muda,
                    opacidade: () => widget.uu().clamp(0, 1),
                    child: const CustomPaint(painter: _Vinco()),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

const cantosDoLivro = BorderRadius.only(
  topLeft: Radius.circular(3),
  topRight: Radius.circular(7),
  bottomRight: Radius.circular(7),
  bottomLeft: Radius.circular(3),
);

/// `perspective: 1500px` e o giro em torno do meio da capa.
Matrix4 _face(Size s, GiroLivro g, double uu) => Matrix4.translationValues(s.width / 2, s.height / 2, 0)
  ..multiply(Matrix4.identity()..setEntry(3, 2, -1 / 1500))
  ..rotateX(g.giroX(uu) * math.pi / 180)
  ..rotateY(g.giroY(uu) * math.pi / 180)
  ..translateByDouble(-s.width / 2, -s.height / 2, 0, 1);

class _Vinco extends CustomPainter {
  const _Vinco();
  @override
  void paint(Canvas canvas, Size s) {
    final r = Offset.zero & s;
    canvas.drawRRect(
      cantosDoLivro.toRRect(r),
      Paint()
        ..shader = ui.Gradient.linear(
          r.centerLeft,
          r.centerRight,
          const [
            Color.fromRGBO(0, 0, 0, .22),
            Color.fromRGBO(255, 255, 255, .16),
            Color.fromRGBO(0, 0, 0, .14),
            Color.fromRGBO(0, 0, 0, 0),
          ],
          const [0, .022, .042, .07],
        ),
    );
  }

  @override
  bool shouldRepaint(_Vinco old) => false;
}

/// Tudo que não é a capa da frente: sombra no chão, contracapa, miolo, topo,
/// base, fita e lombada.
class _Corpo extends CustomPainter {
  _Corpo(this.e, Listenable muda, this.g) : super(repaint: muda);
  final _Livro3DState e;
  final double g;

  @override
  void paint(Canvas canvas, Size s) {
    final w = e.widget, uu = w.uu(), o = w.obra;
    final m = _face(s, w.giro, uu), alto = s.height * .968, y = s.height * .016, pct = e._t[0].clamp(0.0, 1.0);
    if (uu > .01) {
      final chao = Rect.fromLTWH(s.width * .04, s.height * .96, s.width * 1.08, s.height * .09);
      canvas
        ..save()
        ..translate(chao.center.dx, chao.center.dy)
        ..scale(chao.width / 2, chao.height / 2)
        ..drawCircle(
          Offset.zero,
          1,
          Paint()
            ..shader = ui.Gradient.radial(
              Offset.zero,
              1,
              [
                Color.fromRGBO(20, 16, 24, .5 * uu * uu),
                Color.fromRGBO(20, 16, 24, .18 * uu * uu),
                const Color.fromRGBO(20, 16, 24, 0),
              ],
              const [0, .55, 1],
            ),
        )
        ..restore();
    }
    void face(Matrix4 onde, Size t, void Function(Canvas, Rect) pinta, {bool sempre = false}) {
      final k = m.multiplied(onde);
      if (!sempre) {
        Offset p(double x, double y) => MatrixUtils.transformPoint(k, Offset(x, y));
        final a = p(0, 0), b = p(t.width, 0), c = p(0, t.height);
        if ((b - a).dx * (c - a).dy - (b - a).dy * (c - a).dx <= .01) return;
      }
      canvas
        ..save()
        ..transform(k.storage);
      pinta(canvas, Offset.zero & t);
      canvas.restore();
    }

    Matrix4 em(double x, double y, double z) => Matrix4.translationValues(x, y, z);
    face(
      em(0, 0, -g / 2),
      s,
      (c, r) => c.drawRRect(
        const BorderRadius.only(
          topLeft: Radius.circular(3),
          topRight: Radius.circular(6),
          bottomRight: Radius.circular(6),
          bottomLeft: Radius.circular(3),
        ).toRRect(r),
        Paint()..color = escura(o.cor, .1),
      ),
      sempre: true,
    );
    final fundo = math.max(1.0, g - 5), lida = folhasLidas(o.cor);
    // o miolo, visto de lado: as folhas já lidas ganham a cor da obra
    face(
      em(s.width - 3 - fundo / 2, y, 0)
        ..translateByDouble(fundo / 2, 0, 0, 1)
        ..rotateY(math.pi / 2)
        ..translateByDouble(-fundo / 2, 0, 0, 1),
      Size(fundo, alto),
      (c, r) {
        _folhas(c, r, deitadas: false);
        c.drawRect(
          Rect.fromLTWH(0, 0, r.width * pct, r.height),
          Paint()
            ..color = lida
            ..blendMode = BlendMode.multiply,
        );
        const cor = Color.fromRGBO(60, 40, 20, .32);
        for (final (a, b) in [(0.0, 5.0), (r.width, r.width - 5)]) {
          c.drawRect(r, Paint()..shader = ui.Gradient.linear(Offset(a, 0), Offset(b, 0), [cor, cor.withValues(alpha: 0)]));
        }
      },
    );
    face(
      em(3, y - fundo / 2, 0)
        ..translateByDouble(0, fundo / 2, 0, 1)
        ..rotateX(math.pi / 2)
        ..translateByDouble(0, -fundo / 2, 0, 1),
      Size(s.width - 7, fundo),
      (c, r) {
        _folhas(c, r, deitadas: true);
        c.drawRect(
          Rect.fromLTWH(0, r.height * (1 - pct), r.width, r.height * pct),
          Paint()
            ..color = lida
            ..blendMode = BlendMode.multiply,
        );
      },
    );
    face(
      em(3, y + alto - fundo / 2, 0)
        ..translateByDouble(0, fundo / 2, 0, 1)
        ..rotateX(-math.pi / 2)
        ..translateByDouble(0, -fundo / 2, 0, 1),
      Size(s.width - 7, fundo),
      (c, r) => _folhas(c, r, deitadas: true, sombra: true),
    );
    if (uu > .01) {
      face(
        em(s.width * .2, s.height + 24 - 44, g * (.5 - pct)),
        const Size(15, 44),
        (c, r) => c.drawPath(
          Path()..addPolygon(const [Offset.zero, Offset(15, 0), Offset(15, 44), Offset(7.5, 37), Offset(0, 44)], true),
          Paint()..color = clara(o.cor, .16).withValues(alpha: uu.clamp(0, 1)),
        ),
        sempre: true,
      );
    }
    face(
      em(-g / 2, 0, 0)
        ..translateByDouble(g / 2, 0, 0, 1)
        ..rotateY(-math.pi / 2)
        ..translateByDouble(-g / 2, 0, 0, 1),
      Size(g, s.height),
      (c, r) => pintaLombada(c, r, o, w.volume),
    );
  }

  void _folhas(Canvas c, Rect r, {required bool deitadas, bool sombra = false}) {
    final a = sombra ? const Color(0xffd9cfba) : const Color(0xffefe8d8);
    final b = sombra ? const Color(0xffbfb59f) : const Color(0xffd6ccb6);
    c.drawRect(r, Paint()..color = a);
    final p = Paint()..color = b, fim = deitadas ? r.height : r.width;
    for (var x = 1.4; x < fim; x += 2.3) {
      c.drawRect(deitadas ? Rect.fromLTWH(0, fim - x - .9, r.width, .9) : Rect.fromLTWH(x, 0, .9, r.height), p);
    }
  }

  @override
  bool shouldRepaint(_Corpo old) => true;
}

/// A lombada provisória: a cor da obra, o título de lado e o volume embaixo.
void pintaLombada(Canvas c, Rect r, Titulo o, int? volume) {
  final cor = corDe(volume == null ? o.cor : o.corDoVolume(volume));
  const branco = Color(0xffffffff), preto = Color(0xff000000);
  c
    ..save()
    ..clipRect(r)
    ..drawRect(
      r,
      Paint()
        ..shader = gradienteCss(r, 160, [mistura(cor, branco, .22), cor, mistura(cor, preto, .3)], const [0, .55, 1]),
    );
  TextPainter texto(String t, double f, double peso) => TextPainter(
    text: TextSpan(text: t, style: figtree(f, peso: peso, altura: 1, cor: branco)),
    textDirection: TextDirection.ltr,
  )..layout();
  final t = texto(o.titulo, r.width * .38, 700);
  c
    ..save()
    ..translate(r.center.dx, r.center.dy)
    ..rotate(math.pi / 2);
  t.paint(c, Offset(-t.width / 2, -t.height / 2));
  c.restore();
  t.dispose();
  if (volume != null) {
    final n = texto('$volume', r.width * .52, 800);
    n.paint(c, Offset(r.center.dx - n.width / 2, r.bottom - r.height * .045 - n.height));
    n.dispose();
  }
  c.restore();
}
