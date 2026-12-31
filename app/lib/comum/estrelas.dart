import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../movimento/pecas/base.dart';
import '../movimento/transicao.dart';
import 'interacao.dart';
import 'tracos.dart';

/// Como as estrelas respondem ao ponteiro: em onda (ficha, `.fi-est`), as de
/// antes juntas (estante, `.lb-est`) ou só a apontada (cartaz, `.te-es`).
enum EstiloEstrelas { ficha, estante, cartaz }

/// As cinco estrelas de "Minha nota".
class Estrelas extends StatefulWidget {
  const Estrelas({
    super.key,
    required this.nota,
    required this.aoMudar,
    this.estilo = EstiloEstrelas.ficha,
    this.tamanho = 26,
    this.largura = 36,
    this.altura = 40,
    this.vazia = const Color.fromRGBO(22, 24, 29, .13),
    this.cheia = const Color(0xfff2ac17),
  });

  /// 0 (sem nota) a 5.
  final int nota;
  final ValueChanged<int> aoMudar;
  final EstiloEstrelas estilo;
  final double tamanho;
  final double largura;
  final double altura;
  final Color vazia;
  final Color cheia;

  @override
  State<Estrelas> createState() => EstrelasState();
}

class EstrelasState extends State<Estrelas> with TickerProviderStateMixin {
  // 0-4 levantamento, 5-9 cor, 10-14 clique, 15-19 comemoração.
  late final TransicoesCss _t = TransicoesCss(this, [
    for (var i = 0; i < 5; i++) _levanta(),
    for (var i = 0; i < 5; i++)
      Transicao(
        duracao: switch (widget.estilo) {
          EstiloEstrelas.ficha => 160,
          EstiloEstrelas.estante => 150,
          EstiloEstrelas.cartaz => 120,
        },
        curva: curvaEase,
        valor: i < widget.nota ? 1 : 0,
      ),
    for (var i = 0; i < 10; i++) Transicao(duracao: 0, valor: 1),
  ]);
  int _apontada = 0; // 1 a 5; 0 = nenhuma

  Transicao _levanta() => switch (widget.estilo) {
    EstiloEstrelas.ficha => Transicao(
      duracao: 340,
      curva: const Cubic(.3, 1.6, .45, 1),
    ),
    EstiloEstrelas.estante => Transicao(
      duracao: 220,
      curva: const Cubic(.2, .9, .3, 1.3),
    ),
    EstiloEstrelas.cartaz => Transicao(duracao: 200),
  };

  bool get _seco => calmo(context) || !TickerMode.valuesOf(context).enabled;

  void _veste() {
    final h = _apontada;
    final ficha = widget.estilo == EstiloEstrelas.ficha;
    final ate = ficha && h > 0 ? h : widget.nota;
    for (var i = 0; i < 5; i++) {
      final alvo = h == 0
          ? 0.0
          : switch (widget.estilo) {
              EstiloEstrelas.ficha => math.exp(-math.pow(i + 1 - h, 2) / 1.3),
              EstiloEstrelas.estante => i < h ? 1.0 : 0.0,
              EstiloEstrelas.cartaz => i == h - 1 ? 1.0 : 0.0,
            };
      _t.vai(i, alvo.toDouble(), seco: _seco);
      _t.vai(5 + i, i < ate ? 1 : 0, seco: _seco);
    }
  }

  void _aponta(int n, bool dentro) {
    final novo = dentro ? n : (_apontada == n ? 0 : _apontada);
    if (novo == _apontada) return;
    _apontada = novo;
    _veste();
  }

  void _toca(int n) {
    if (widget.estilo == EstiloEstrelas.ficha && !_seco) {
      _t.troca(
        9 + n,
        1,
        de: 0,
        duracao: 380,
        curva: const Cubic(.3, .7, .3, 1),
      );
    }
    // na ficha, tocar a nota atual a retira
    widget.aoMudar(
      widget.estilo == EstiloEstrelas.ficha && widget.nota == n ? 0 : n,
    );
  }

  /// A onda de quem acabou de terminar e ainda não deu nota (`.fi-est.bate`).
  void comemora() {
    if (_seco) return;
    for (var i = 0; i < 5; i++) {
      _t.troca(
        15 + i,
        1,
        de: 0,
        duracao: 500,
        atraso: (i + 1) * 55,
        curva: const Cubic(.3, .7, .3, 1),
      );
    }
  }

  @override
  void didUpdateWidget(Estrelas oldWidget) {
    super.didUpdateWidget(oldWidget);
    _veste();
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  /// Escala, giro (graus) e subida da estrela [i] neste quadro.
  (double, double, double) _forma(int i) {
    final clique = _t[10 + i], bate = _t[15 + i], a = _t[i];
    if (clique > 0 && clique < 1) {
      final p = clique < .45 ? clique / .45 : (clique - .45) / .55;
      return clique < .45
          ? (.7 + .65 * p, 9 * p, 0)
          : (1.35 - .17 * p, 9 * (1 - p), 0);
    }
    if (bate > 0 && bate < 1) {
      final p = bate < .4 ? bate / .4 : 1 - (bate - .4) / .6;
      return (1 + .18 * p, 0, -7 * p);
    }
    return switch (widget.estilo) {
      EstiloEstrelas.ficha => (1 + .24 * a, 0, -5 * a),
      EstiloEstrelas.estante => (1 + .08 * a, 0, -2 * a),
      EstiloEstrelas.cartaz => (1 + .12 * a, 0, -3 * a),
    };
  }

  Color _cor(int i) {
    final bate = _t[15 + i];
    final c = Color.lerp(widget.vazia, widget.cheia, _t[5 + i])!;
    if (bate <= 0 || bate >= 1) return c;
    final p = bate < .4 ? bate / .4 : 1 - (bate - .4) / .6;
    return Color.lerp(c, const Color(0xffffc53d), p)!;
  }

  @override
  Widget build(BuildContext context) => Semantics(
    explicitChildNodes: true,
    label: 'Minha nota',
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: widget.estilo == EstiloEstrelas.cartaz ? 2 : 0,
      children: [
        for (var n = 1; n <= 5; n++)
          Clicavel(
            rotulo: n > 1 ? '$n estrelas' : '1 estrela',
            raio: 10,
            escala: 1,
            escolhido: widget.nota == n,
            aoApontar: (v) => _aponta(n, v),
            aoTocar: () => _toca(n),
            construtor: (_, _) => CustomPaint(
              size: Size(widget.largura, widget.altura),
              painter: _Pintor(this, n - 1),
            ),
          ),
      ],
    ),
  );
}

class _Pintor extends CustomPainter {
  _Pintor(this.e, this.i) : super(repaint: e._t);
  final EstrelasState e;
  final int i;

  @override
  void paint(Canvas canvas, Size size) {
    final (escala, graus, sobe) = e._forma(i);
    final k = e.widget.tamanho / 24;
    canvas
      ..translate(size.width / 2, size.height / 2 + sobe)
      ..rotate(graus * math.pi / 180)
      ..scale(escala * k)
      ..translate(-12, -12);
    canvas.drawPath(Tracos.estrela, Paint()..color = e._cor(i));
  }

  @override
  bool shouldRepaint(_Pintor old) => true;
}
