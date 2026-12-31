import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../pele.dart';

/// Uma coisa no ar entre a lista e o mês. Lugares na janela.
abstract class NoAr {
  NoAr(this.aoFim);
  final void Function(bool chegou) aoFim;
  Widget monta(void Function(bool chegou) fim);
}

/// Capas, anéis e faíscas por cima do calendário. Mudar de dia, de mês ou
/// fechar interrompe tudo onde está.
class CamadaDoAr extends StatefulWidget {
  const CamadaDoAr({super.key});
  @override
  State<CamadaDoAr> createState() => CamadaDoArState();
}

class CamadaDoArState extends State<CamadaDoAr> {
  final _v = <NoAr>[], _efeitos = <Widget>[];

  bool get vazia => _v.isEmpty;

  void leva(NoAr n) => setState(() => _v.add(n));

  void para() {
    for (final n in [..._v]) {
      _fim(n, false);
    }
  }

  void _fim(NoAr n, bool chegou) {
    if (!_v.remove(n)) return;
    if (mounted) setState(() {});
    n.aoFim(chegou);
  }

  void anel(Rect r) => _efeito((k, fim) => _Anel(key: k, centro: r.center, aoFim: fim));
  void festa(Rect r, List<Color> cores) {
    anel(r);
    _efeito((k, fim) => _Festa(key: k, centro: r.center, cores: cores, aoFim: fim));
  }

  void _efeito(Widget Function(Key, VoidCallback) f) {
    if (calmo(context)) return;
    late final Widget w;
    w = f(UniqueKey(), () => mounted ? setState(() => _efeitos.remove(w)) : null);
    setState(() => _efeitos.add(w));
  }

  @override
  void dispose() {
    for (final n in [..._v]) {
      _v.remove(n);
      n.aoFim(false);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: Stack(
        fit: StackFit.expand,
        children: [
          for (final n in _v) KeyedSubtree(key: ObjectKey(n), child: n.monta((c) => _fim(n, c))),
          ..._efeitos,
        ],
      ),
    ),
  );
}

/// Giro de cada capa no monte do dia.
double giroNoDia(int n, int i) => n == 1 ? -5 : const [-9.0, 7.0, 13.0][math.min(i, 2)];

const _sombraNoAr = [BoxShadow(color: Color.fromRGBO(20, 24, 40, .32), offset: Offset(0, 10), blurRadius: 24)];

/// Do dia para a linha: sai de cima do próprio ícone, abre um leque curto e segue.
class SoltaDoDia extends NoAr {
  SoltaDoDia(this.o, {required this.de, required this.para, required this.i, required this.n, required void Function(bool) aoFim}) : super(aoFim);
  final Titulo o;
  final Rect de, para;
  final int i, n;
  @override
  Widget monta(void Function(bool) fim) => _Corpo(
    o: o,
    base: para,
    aoFim: fim,
    comeca: [de.center.dx, de.center.dy, 40 / para.width * 100, giroNoDia(n, i)],
    leva: (m) async {
      final a = -math.pi / 2 + (n > 1 ? (i / (n - 1) - .5) * 1.9 : .45), s = 40 / para.width * 125;
      m
          .vai(
            [de.center.dx + math.cos(a) * 34, de.center.dy + math.sin(a) * 34, s, math.cos(a) * 14],
            rigidez: Molas.dedo,
          )
          .ignore();
      return 110.0 + i * 30;
    },
    depois: (m) => m.vai([para.center.dx, para.center.dy, 100, 0], rigidez: Molas.viaja),
  );
}

/// Da linha de volta para o dia.
class RecolheNoDia extends NoAr {
  RecolheNoDia(this.o, {required this.de, required this.para, required this.i, required this.n, required void Function(bool) aoFim}) : super(aoFim);
  final Titulo o;
  final Rect de, para;
  final int i, n;
  @override
  Widget monta(void Function(bool) fim) => _Corpo(
    o: o,
    base: de,
    aoFim: fim,
    comeca: [de.center.dx, de.center.dy, 100, 0],
    leva: (m) async {
      m
          .vai([para.center.dx, para.center.dy, 36 / de.width * 100, giroNoDia(n, i)], rigidez: Molas.lista, espera: i * 20.0)
          .ignore();
      return 210.0 + i * 20;
    },
    depois: (m) async => true,
  );
}

/// O pôster como corpo: centro, tamanho e giro numa mola só.
class _Corpo extends StatefulWidget {
  const _Corpo({required this.o, required this.base, required this.comeca, required this.leva, required this.depois, required this.aoFim});
  final Titulo o;
  final Rect base;
  final List<double> comeca;

  /// Primeira perna; devolve quando a segunda começa, em ms.
  final Future<double> Function(Mola) leva;
  final Future<bool> Function(Mola) depois;
  final void Function(bool) aoFim;
  @override
  State<_Corpo> createState() => _CorpoState();
}

class _CorpoState extends State<_Corpo> with SingleTickerProviderStateMixin {
  late final _m = Mola(widget.comeca, eps: .9);
  // só marca o tempo da segunda perna, junto com os quadros
  late final AnimationController _hora = AnimationController(vsync: this);

  @override
  void initState() {
    super.initState();
    widget.leva(_m).then((ms) {
      if (!mounted) return;
      _hora
        ..duration = Duration(microseconds: (ms * 1000).round())
        ..forward().then((_) async {
          if (!mounted) return;
          final b = await widget.depois(_m);
          if (mounted && b) widget.aoFim(true);
        });
    });
  }

  @override
  void dispose() {
    _hora.dispose();
    _m.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.base;
    return Stack(
      children: [
        Positioned.fromRect(
          rect: b,
          child: Movido(
            repinta: _m,
            transforma: (z) {
              final [x, y, s, g] = _m.visto;
              return matrizCss(dx: x - b.center.dx, dy: y - b.center.dy, sx: s / 100, graus: g, centro: z.center(Offset.zero));
            },
            child: Capa(widget.o, raio: 9, fonte: 8, sombra: _sombraNoAr),
          ),
        ),
      ],
    );
  }
}

/// A capa encolhe e se recorta até virar o ícone do dia, que assenta.
class PousaNoDia extends NoAr {
  PousaNoDia(this.o, {required this.de, required this.para, required void Function(bool) aoFim}) : super(aoFim);
  final Titulo o;
  final Rect de, para;
  @override
  Widget monta(void Function(bool) fim) => _Pousa(o, de, para, fim);
}

class _Pousa extends StatefulWidget {
  const _Pousa(this.o, this.de, this.para, this.aoFim);
  final Titulo o;
  final Rect de, para;
  final void Function(bool) aoFim;
  @override
  State<_Pousa> createState() => _PousaState();
}

class _PousaState extends State<_Pousa> with SingleTickerProviderStateMixin {
  final _capa = ViajaControle(), _icone = ViajaControle();
  late final _t = TransicoesCss(this, [Transicao(duracao: 110, atraso: 170, curva: curvaEase)]);

  @override
  void initState() {
    super.initState();
    final r = widget.de, q = widget.para;
    final v = Offset(0, -math.min(700.0, 260 + (r.left - q.left).abs() * .7));
    _capa.vai(para: q, modo: ModoViagem.janela, raio: (9, 12), rigidez: Molas.pousa, velocidade: v, inclina: 5);
    _icone
        .vai(de: r, modo: ModoViagem.janela, raio: (9, 12), rigidez: Molas.pousa, velocidade: v, inclina: 5)
        .then((c) => mounted ? widget.aoFim(c) : null);
    _t.vai(0, 1);
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fromRect(rect: widget.para, child: Viaja(controle: _icone, child: IconeDoDia(widget.o))),
      Positioned.fromRect(
        rect: widget.de,
        child: Movido(repinta: _t, opacidade: () => 1 - _t[0], child: Viaja(controle: _capa, child: Capa(widget.o, raio: 9, fonte: 8))),
      ),
    ],
  );
}

/// A cena da obra recortada no quadradinho de um dia.
class IconeDoDia extends StatelessWidget {
  const IconeDoDia(this.o, {super.key});
  final Titulo o;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: OverflowBox(
      alignment: const Alignment(.8, 0),
      maxWidth: double.infinity,
      child: AspectRatio(aspectRatio: 16 / 9, child: Cena(o)),
    ),
  );
}

class _Anel extends StatelessWidget {
  const _Anel({super.key, required this.centro, required this.aoFim});
  final Offset centro;
  final VoidCallback aoFim;
  @override
  Widget build(BuildContext context) => _Toca(
    dura: 380,
    aoFim: aoFim,
    pinta: (c, t) {
      final k = const Cubic(.1, .7, .3, 1).transform(t), s = .7 + 1.1 * k;
      c.drawCircle(
        centro,
        28 * s,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4 * s
          ..color = Color.fromRGBO(22, 24, 29, .28 * (1 - k)),
      );
    },
  );
}

class _Festa extends StatefulWidget {
  const _Festa({super.key, required this.centro, required this.cores, required this.aoFim});
  final Offset centro;
  final List<Color> cores;
  final VoidCallback aoFim;
  @override
  State<_Festa> createState() => _FestaState();
}

class _FestaState extends State<_Festa> {
  late final _p = () {
    final r = math.Random();
    return [
      for (var i = 0; i < 10; i++)
        (a: i / 10 * 6.283 + r.nextDouble() * .4, d: 38 + r.nextDouble() * 34, q: 4 + r.nextDouble() * 4, ms: 400 + r.nextDouble() * 160),
    ];
  }();
  @override
  Widget build(BuildContext context) => _Toca(
    dura: 560,
    aoFim: widget.aoFim,
    pinta: (c, t) {
      for (final (i, p) in _p.indexed) {
        final u = t * 560 / p.ms;
        if (u >= 1) continue;
        final k = const Cubic(.1, .8, .4, 1).transform(u), q = p.q * (1 - .8 * k);
        final e = widget.centro + Offset(math.cos(p.a), math.sin(p.a)) * (p.d * k);
        final tinta = Paint()..color = widget.cores[i % widget.cores.length].withValues(alpha: 1 - k);
        if (i.isOdd) {
          c.drawCircle(e, q / 2, tinta);
        } else {
          c
            ..save()
            ..translate(e.dx, e.dy)
            ..rotate(p.a * math.pi / 2 * k)
            ..drawRRect(RRect.fromRectAndRadius(Rect.fromCircle(center: Offset.zero, radius: q / 2), Radius.circular(2 * q / p.q)), tinta)
            ..restore();
        }
      }
    },
  );
}

class _Toca extends StatefulWidget {
  const _Toca({required this.dura, required this.pinta, required this.aoFim});
  final int dura;
  final void Function(Canvas, double t) pinta;
  final VoidCallback aoFim;
  @override
  State<_Toca> createState() => _TocaState();
}

class _TocaState extends State<_Toca> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: Duration(milliseconds: widget.dura));
  @override
  void initState() {
    super.initState();
    _c.forward().then((_) => mounted ? widget.aoFim() : null);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _Tinta(_c, widget.pinta));
}

class _Tinta extends CustomPainter {
  _Tinta(this.t, this.f) : super(repaint: t);
  final Animation<double> t;
  final void Function(Canvas, double) f;
  @override
  void paint(Canvas canvas, Size size) => f(canvas, t.value);
  @override
  bool shouldRepaint(_Tinta old) => false;
}
