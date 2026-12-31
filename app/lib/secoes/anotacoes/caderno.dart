import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../comum/comum.dart';
import '../../dados/anotacoes.dart';
import '../../movimento/pecas/pecas.dart';
import 'pecas.dart';
import 'previa.dart';

/// Um caderno: a mesma peça serve à grade, à criação e à animação de abrir.
/// Tudo é proporcional à largura [w]; a altura é `w / .76`.
class Caderno extends StatelessWidget {
  const Caderno({
    super.key,
    required this.w,
    required this.nome,
    required this.forma,
    required this.cor,
    this.capa,
    this.etiqueta = true,
    this.abas = const [],
    this.frente,
    this.loja,
    this.angulo,
    this.perspectiva = 900,
    this.centro,
    this.dentro,
    this.pequeno = false,
  });

  Caderno.de(Pasta p, LojaAnotacoes l, {super.key, required this.w, bool? etiqueta, Nota? frente, bool comFrente = true, this.angulo, this.perspectiva = 900, this.centro, this.dentro, this.pequeno = false})
    : nome = p.nome,
      forma = p.forma,
      cor = p.cor,
      capa = p.capa,
      etiqueta = etiqueta ?? p.etiqueta,
      abas = pequeno || p.forma != FormaPasta.fichario ? const [] : [for (final d in l.divisorias(p.id)) d.cor],
      frente = comFrente ? frente ?? l.tudo(p.id).firstOrNull : null,
      loja = l;

  final double w;
  final String nome, cor;
  final FormaPasta forma;
  final String? capa;
  final bool etiqueta;
  final List<String> abas;

  /// A nota que se vê quando a capa levanta.
  final Nota? frente;
  final LojaAnotacoes? loja;

  /// Quantos graus a capa está levantada (0 fechada).
  final Animation<double>? angulo;
  final double perspectiva;

  /// De onde se olha, no espaço do caderno.
  final Offset? centro;

  /// Uma folha solta por cima da primeira página.
  final Widget? dentro;
  final bool pequeno;

  double get h => w / .76;

  /// O giro em volta da lombada, visto de [o].
  static Matrix4 giro(double graus, double d, Offset o) => Matrix4.identity()
    ..translateByDouble(o.dx, o.dy, 0, 1)
    ..multiply(Matrix4.identity()..setEntry(3, 2, -1 / d))
    ..translateByDouble(-o.dx, -o.dy, 0, 1)
    ..rotateY(graus * math.pi / 180);

  Rect get miolo => forma == FormaPasta.fichario
      ? Rect.fromLTRB(w * .04, h * .025, w * 1.01, h * .975)
      : Rect.fromLTRB(w * .02, h * .012, w * 1.018, h * .988);

  @override
  Widget build(BuildContext context) {
    final a = angulo ?? kAlwaysDismissedAnimation, o = centro ?? Offset(w / 2, h / 2), m = miolo;
    return SizedBox(
      width: w,
      height: h,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _Fundo(this)))),
          if (frente != null || dentro != null)
            Positioned.fromRect(
              rect: m,
              child: AnimatedBuilder(
                animation: a,
                child: ClipRect(
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (frente != null)
                        Positioned(
                          left: w * .13,
                          right: w * .07,
                          top: w * .1,
                          child: Previa(frente!, loja: loja!, letra: (_) => w * .058, linha: 1.45, maximo: m.height - w * .1),
                        ),
                      ?dentro,
                    ],
                  ),
                ),
                builder: (_, f) => a.value == 0 ? const SizedBox.shrink() : f!,
              ),
            ),
          Positioned.fill(
            child: Movido(
              repinta: a,
              transforma: (_) => a.value == 0 ? null : giro(a.value, perspectiva, o),
              child: CapaCaderno(this),
            ),
          ),
          if (forma == FormaPasta.espiral) Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _Argolas(w)))),
        ],
      ),
    );
  }

  Radius raio(bool direita) => Radius.circular(switch (forma) {
    FormaPasta.espiral => w * .045,
    FormaPasta.fichario => direita ? w * .035 : w * .025,
    _ => direita ? w * .06 : w * .025,
  });
  RRect rr(Rect r) => RRect.fromRectAndCorners(r, topLeft: raio(false), bottomLeft: raio(false), topRight: raio(true), bottomRight: raio(true));
}

/// A face de fora da capa.
class CapaCaderno extends StatelessWidget {
  const CapaCaderno(this.c, {super.key});
  final Caderno c;

  @override
  Widget build(BuildContext context) {
    final w = c.w, h = c.h, fich = c.forma == FormaPasta.fichario;
    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.horizontal(left: c.raio(false), right: c.raio(true)),
        child: Stack(
          fit: StackFit.expand,
          children: [
            c.capa != null ? FotoNota(c.capa!) : ColoredBox(color: corNota(c.cor)),
            CustomPaint(painter: _LuzDaCapa(c.forma, corNota(c.cor), w)),
            if (c.etiqueta)
              Positioned(
                left: w * (fich ? .31 : .2),
                right: w * (fich ? .12 : .24),
                top: h * .17,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xfffdfbf4),
                    borderRadius: BorderRadius.circular(w * .025),
                    boxShadow: const [BoxShadow(color: Color(0x33000000), offset: Offset(0, 1), blurRadius: 2)],
                  ),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(w * .05, w * .05, w * .05, w * .06),
                    child: Text(c.nome.isEmpty ? 'Sem nome' : c.nome, maxLines: 3, overflow: TextOverflow.ellipsis, style: figtree(w * .082, peso: 700, altura: 1.14, cor: const Color(0xff23262e))),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Fundo extends CustomPainter {
  _Fundo(this.c);
  final Caderno c;

  @override
  void paint(Canvas k, Size s) {
    final w = c.w, h = c.h, m = c.miolo;
    var y = h * .09;
    for (final a in c.abas.take(5)) {
      final r = RRect.fromRectAndCorners(Rect.fromLTWH(w * .955, y, w * .12, w * .15), topRight: Radius.circular(w * .035), bottomRight: Radius.circular(w * .035));
      k
        ..drawRRect(r.shift(const Offset(1, 1)), Paint()..color = const Color(0x38141828)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5))
        ..drawRRect(r, Paint()..color = corNota(a));
      y += w * .18;
    }
    final r = c.forma == FormaPasta.fichario ? RRect.fromRectAndRadius(m, Radius.circular(w * .02)) : c.rr(m);
    final grande = c.perspectiva > 1000;
    void sombra(double dy, double b, Color cor) => k.drawRRect(r.shift(Offset(0, dy)), Paint()..color = cor..maskFilter = MaskFilter.blur(BlurStyle.normal, b / 2));
    if (c.pequeno) {
      sombra(2, 5, const Color(0x381a1e36));
      k.drawRRect(r.shift(const Offset(1.5, 0)), Paint()..color = const Color(0xffe4e4e1));
    } else {
      sombra(grande ? 30 : 8, grande ? 60 : 18, grande ? const Color(0x3d1a1e36) : const Color(0x331a1e36));
      sombra(grande ? 6 : 2, grande ? 14 : 4, const Color(0x241a1e36));
      final fios = [if (grande) (5.0, 0xfff1f1ee), if (grande) (4.0, 0xffcfcfcc) else (3.5, 0xffcfcfcc), (3.0, 0xfff6f6f3), (2.0, 0xffd9d9d6), (1.0, 0xfff1f1ee)];
      for (final (x, cor) in fios) {
        k.drawRRect(r.shift(Offset(x, 0)), Paint()..color = Color(cor));
      }
    }
    k
      ..drawRRect(r.inflate(.5), Paint()..color = const Color(0x29161828))
      ..drawRRect(r, Paint()..color = const Color(0xffffffff))
      ..save()
      ..clipRRect(r);
    pautas(k, m, w, const Color(0xffe3e8f2));
    k.restore();
  }

  static void pautas(Canvas k, Rect m, double w, Color cor) {
    final p = Paint()..color = cor;
    for (var y = m.top + w * .058; y < m.bottom; y += w * .062) {
      k.drawRect(Rect.fromLTWH(m.left, y, m.width, w * .004), p);
    }
  }

  @override
  bool shouldRepaint(_Fundo o) => o.c.w != c.w || o.c.forma != c.forma || o.c.abas.join() != c.abas.join();
}

class _LuzDaCapa extends CustomPainter {
  _LuzDaCapa(this.forma, this.cor, this.w);
  final FormaPasta forma;
  final Color cor;
  final double w;

  static const _p = Color(0x000a0c18), _b = Color(0x00ffffff);
  static Color _e(double a) => Color.fromRGBO(10, 12, 24, a);
  static Color _c(double a) => Color.fromRGBO(255, 255, 255, a);

  @override
  void paint(Canvas k, Size s) {
    final r = Offset.zero & s;
    void faixa(List<Color> cs, List<double> ps) => k.drawRect(r, Paint()..shader = LinearGradient(colors: cs, stops: ps).createShader(r));
    k.drawRect(
      r,
      Paint()..shader = LinearGradient(begin: const Alignment(-.45, -1), end: const Alignment(.45, 1), colors: [_c(forma == FormaPasta.espiral ? .22 : .2), _b, _p, _e(.12)], stops: const [0, .45, .45, 1]).createShader(r),
    );
    if (forma == FormaPasta.fichario) {
      faixa([_c(.28), _e(.16), _e(.1), _e(.36), _c(.3), _b], const [0, .03, .19, .205, .22, .26]);
      final l = Rect.fromLTWH(s.width * .04, s.height * .09, s.width * .125, s.height * .81);
      k.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(l.left, l.top, l.width, l.height * .36), Radius.circular(w * .02)), Paint()..color = const Color(0xfffdfbf4));
      final o = Offset(l.center.dx, l.bottom - l.height * .01 - w * .055), e = w * .055;
      k
        ..drawCircle(o, e * .97, Paint()..color = const Color(0xff8d919d))
        ..drawCircle(o, e * .84, Paint()..color = const Color(0xfff4f5f8))
        ..drawCircle(o, e * .68, Paint()..color = const Color(0xff1b1d26));
    } else if (forma != FormaPasta.espiral) {
      faixa([_e(.26), _c(.22), _c(.05), _e(.2), _c(.2), _b, _p, _e(.1)], const [0, .018, .05, .09, .102, .14, .94, 1]);
      final f = Rect.fromLTWH(s.width * .844, 0, s.width * .046, s.height);
      k
        ..drawRect(f.inflate(1), Paint()..color = const Color(0x2e000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5))
        ..drawRect(f, Paint()..color = mistura(cor, .62, const Color(0xff0c0e16)))
        ..drawRect(f, Paint()..shader = LinearGradient(colors: [const Color(0x57000000), _c(.14), const Color(0x3d000000)], stops: const [0, .4, 1]).createShader(f));
    }
    k.drawRect(r.deflate(.25), Paint()..style = PaintingStyle.stroke..strokeWidth = .5..color = _e(.14));
  }

  @override
  bool shouldRepaint(_LuzDaCapa o) => o.forma != forma || o.cor != cor || o.w != w;
}

class _Argolas extends CustomPainter {
  _Argolas(this.w);
  final double w;
  @override
  void paint(Canvas k, Size s) {
    final top = s.height * .05, area = s.height * .9 - w * .042, x = -w * .05, l = w * .15;
    for (var i = 0; i < 9; i++) {
      final y = top + area * i / 8;
      k.drawCircle(Offset(x + l - w * .021, y + w * .021), w * .021, Paint()..color = const Color(0x9e0c0e18));
      final r = Rect.fromLTWH(x, y + w * .007, l - w * .018, w * .027), rr = RRect.fromRectAndRadius(r, Radius.circular(w * .0135));
      k
        ..drawRRect(rr.shift(Offset(0, w * .006)), Paint()..color = const Color(0x470c0e18)..maskFilter = MaskFilter.blur(BlurStyle.normal, w * .005))
        ..drawRRect(rr, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xfffbfbfd), Color(0xffa9adb8), Color(0xff6d717d), Color(0xffc9ccd4)], stops: [0, .45, .7, 1]).createShader(r));
    }
  }

  @override
  bool shouldRepaint(_Argolas o) => o.w != w;
}

/// O avesso da capa e as duas faces de uma folha, para a animação de abrir.
class Avesso extends CustomPainter {
  Avesso(this.c, {required this.folha, this.verso = true});
  final Caderno c;
  final bool folha, verso;
  @override
  void paint(Canvas k, Size s) {
    final w = c.w;
    if (!folha) {
      final r = Offset.zero & s;
      // Visto de trás: a lombada fica do lado de fora do giro.
      final rr = RRect.fromRectAndCorners(r, topLeft: c.raio(false), bottomLeft: c.raio(false), topRight: c.raio(true), bottomRight: c.raio(true));
      k
        ..drawRRect(rr, Paint()..color = const Color(0xfff3f1ec))
        ..drawRRect(rr, Paint()..shader = const LinearGradient(begin: Alignment.centerRight, end: Alignment.centerLeft, colors: [Color(0x0f000000), Color(0x00000000)], stops: [0, .3]).createShader(r));
      return;
    }
    final m = Rect.fromLTRB(w * .01, s.height * .012, w * 1.006, s.height * .988);
    final rr = RRect.fromRectAndCorners(m, topLeft: Radius.circular(w * .02), bottomLeft: Radius.circular(w * .02), topRight: Radius.circular(w * .05), bottomRight: Radius.circular(w * .05));
    k
      ..drawRRect(rr.inflate(.5), Paint()..color = const Color(0x1a161828))
      ..drawRRect(rr, Paint()..color = const Color(0xffffffff))
      ..save()
      ..clipRRect(rr);
    _Fundo.pautas(k, m, w, const Color(0xffe6eaf3));
    k
      ..drawRect(m, Paint()..shader = const LinearGradient(colors: [Color(0x21141832), Color(0x00141832)], stops: [0, .16]).createShader(m))
      ..restore();
  }

  @override
  bool shouldRepaint(Avesso o) => o.c.w != c.w;
}

/// O caderno grande da animação: capa e folhas viram conforme [t] (0 a 1).
class LivroAbrindo extends StatelessWidget {
  const LivroAbrindo(this.c, {super.key, required this.t, required this.tempos, required this.lugar, required this.tela});
  final Caderno c;
  final Animation<double> t;

  /// Quando a capa começa e termina de abrir, e de fechar.
  final (double, double, double, double) tempos;

  /// Onde o caderno está: canto e largura, a cada instante.
  final (Offset, double) Function(double t) lugar;
  final Size tela;

  static const _abre = Cubic(.42, 0, .2, 1), _fecha = Cubic(.5, 0, .35, 1);

  double _ang(double k, double a, double b, double alvo) {
    final (_, _, x, y) = tempos;
    if (k <= a) return 0;
    if (k < b) return alvo * _abre.transform((k - a) / (b - a));
    if (k <= x) return alvo;
    if (k < y) return alvo * (1 - _fecha.transform((k - x) / (y - x)));
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final (a, b, _, _) = tempos;
    final fundo = RepaintBoundary(child: CustomPaint(size: Size(c.w, c.h), painter: _Fundo(c), child: c.frente == null ? null : Padding(
      padding: EdgeInsets.fromLTRB(c.w * .15, c.miolo.top + c.w * .1, c.w * .05, 0),
      child: Align(alignment: Alignment.topLeft, child: Previa(c.frente!, loja: c.loja!, letra: (_) => c.w * .058, linha: 1.45, maximo: c.h * .85)),
    )));
    final capa = CapaCaderno(c);
    final verso = RepaintBoundary(child: CustomPaint(painter: Avesso(c, folha: false)));
    final folha = RepaintBoundary(child: CustomPaint(painter: Avesso(c, folha: true)));
    final argolas = c.forma == FormaPasta.espiral ? CustomPaint(painter: _Argolas(c.w)) : null;
    final olho = Offset(tela.width * .5, tela.height * .42);
    Widget lamina(double ang, Widget w, Offset p, double e) => Positioned(
      left: 0,
      top: 0,
      width: c.w,
      height: c.h,
      child: Transform(
        transform: (Matrix4.identity()
          ..translateByDouble(olho.dx, olho.dy, 0, 1)
          ..multiply(Matrix4.identity()..setEntry(3, 2, -1 / 1700))
          ..translateByDouble(p.dx - olho.dx, p.dy - olho.dy, 0, 1)
          ..scaleByDouble(e, e, e, 1)
          ..rotateY(ang * math.pi / 180)),
        child: w,
      ),
    );
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: t,
        builder: (_, _) {
          final k = t.value;
          final (p, larg) = lugar(k);
          final e = larg / c.w;
          final l = [
            (_ang(k, a, b, -174), true),
            for (var i = 0; i < 2; i++) (_ang(k, a + .05 * (i + 1), b + .035 * (i + 1), -170.0 + i * 5), false),
          ];
          final frente = l.where((x) => x.$1 > -90).toList()..sort((x, y) => x.$1 == y.$1 ? (x.$2 ? 1 : -1) : y.$1.compareTo(x.$1));
          final tras = l.where((x) => x.$1 <= -90).toList()..sort((x, y) => x.$1.compareTo(y.$1));
          return Stack(
            clipBehavior: Clip.none,
            children: [
              lamina(0, fundo, p, e),
              for (final (ang, ehCapa) in [...tras, ...frente])
                if (ang != 0 || ehCapa) lamina(ang, ehCapa ? (ang <= -90 ? verso : capa) : folha, p, e),
              if (argolas != null) lamina(0, argolas, p, e),
            ],
          );
        },
      ),
    );
  }
}
