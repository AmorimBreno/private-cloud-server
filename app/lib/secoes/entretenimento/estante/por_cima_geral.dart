import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../cena/enfeite_contrato.dart';
import '../../../cena/geral.dart';
import '../../../cena/lente.dart';
import '../../../cena/motor.dart';
import '../../../comum/botao.dart';
import '../../../comum/cores.dart';
import '../../../comum/icones.dart';
import '../../../comum/superficie.dart';
import '../../../comum/tipo.dart';
import '../../../movimento/pecas/base.dart';
import '../../../movimento/pecas/rola.dart';
import '../../../movimento/transicao.dart';
import 'bandeja.dart';
import 'controle_pagina.dart';
import 'olho.dart';
import 'textos.dart';

/// Tudo o que fica por cima da estante inteira.
class PorCimaGeral extends StatefulWidget {
  const PorCimaGeral({
    super.key,
    required this.motor,
    required this.bandeja,
    required this.foco,
    required this.hoje,
    this.busca,
    this.loja,
  });
  final MotorEstante motor;
  final ValueNotifier<bool> bandeja;
  final FocusNode foco;
  final DateTime Function() hoje;
  final Widget? busca;
  final LojaDeEnfeites? loja;

  @override
  State<PorCimaGeral> createState() => _PorCimaGeralState();
}

class _PorCimaGeralState extends State<PorCimaGeral> {
  final GlobalKey _lixo = GlobalKey(), _bandeja = GlobalKey();
  EstanteGeral get g => widget.motor.geral;

  @override
  void initState() {
    super.initState();
    g.sobreLixeira = _naLixeira;
  }

  @override
  void dispose() {
    if (g.sobreLixeira == _naLixeira) g.sobreLixeira = null;
    super.dispose();
  }

  Rect? _onde(GlobalKey k) {
    final a = k.currentContext?.findRenderObject();
    final b = context.findRenderObject();
    if (a is! RenderBox || b is! RenderBox || !a.hasSize) return null;
    return a.localToGlobal(Offset.zero, ancestor: b) & a.size;
  }

  /// A lixeira é o botão, com folga em volta, ou a bandeja aberta.
  bool _naLixeira(double x, double y) {
    final r = _onde(_lixo), p = Offset(x, y);
    if (r != null && (r.center - p).distance < 46) return true;
    return widget.bandeja.value && (_onde(_bandeja)?.contains(p) ?? false);
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.motor;
    return ValueListenableBuilder(
      valueListenable: m.geralLivre,
      builder: (context, livre, filhos) => Some(visivel: livre, child: filhos!),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            left: 28,
            top: 20,
            child: IgnorePointer(
              child: Movido(
                repinta: m.quadros,
                transforma: (_) => Matrix4.translationValues(0, -g.s, 0),
                child: Olho(
                  em: m.avisos,
                  ve: () => (g.filtro, g.total),
                  construtor: (_, v) => _Titulo(nomeDaEstante(v.$1), v.$2),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: ControleDePagina(
              motor: m,
              foco: widget.foco,
              hoje: widget.hoje,
            ),
          ),
          _Rotulo(motor: m, hoje: widget.hoje),
          _Barra(m),
          Positioned(
            right: 24,
            bottom: 22,
            child: Olho(
              em: m.quadros,
              ve: () => g.longeDosLivros,
              construtor: (_, v) =>
                  _Topo(visivel: v, aoTocar: () => g.vai(0, 8)),
            ),
          ),
          Bandeja(
            chave: _bandeja,
            aberta: widget.bandeja,
            loja: widget.loja,
            geral: g,
            foco: widget.foco,
            naVista: (p) =>
                (context.findRenderObject()! as RenderBox).globalToLocal(p),
          ),
          Positioned(
            top: 14,
            right: 18,
            child: Olho(
              em: m.quadros,
              ve: () => (g.s > 26, g.levandoEnfeite, g.noLixo),
              construtor: (_, v) => _Botoes(
                alto: v.$1,
                lixo: v.$2,
                em: v.$3,
                chaveDoLixo: _lixo,
                busca: widget.busca,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Titulo extends StatelessWidget {
  const _Titulo(this.nome, this.n);
  final String nome;
  final int n;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 36,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Semantics(
          header: true,
          child: Rola(
            nome,
            estilo: figtree(26, peso: 700, espaco: -.02, altura: 36 / 26),
          ),
        ),
        const SizedBox(width: 10),
        Rola(
          n == 1 ? '1 obra' : '$n obras',
          estilo: figtree(14, peso: 500, cor: Cores.apagado, altura: 36 / 14),
        ),
      ],
    ),
  );
}

/// A busca e, com um enfeite na mão, a lixeira.
class _Botoes extends StatelessWidget {
  const _Botoes({
    required this.alto,
    required this.lixo,
    required this.em,
    required this.chaveDoLixo,
    this.busca,
  });
  final bool alto, lixo, em;
  final GlobalKey chaveDoLixo;
  final Widget? busca;

  @override
  Widget build(BuildContext context) {
    final seco = calmo(context);
    Duration t(int ms) => Duration(milliseconds: seco ? 0 : ms);
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: alto && (busca != null || lixo) ? 1 : 0,
              duration: t(250),
              curve: curvaEase,
              child: const Vidro(
                raio: 999,
                cor: Color.fromRGBO(255, 255, 255, .7),
                borda: Color.fromRGBO(255, 255, 255, .95),
                sombras: [
                  BoxShadow(
                    color: Color.fromRGBO(30, 34, 50, .12),
                    blurRadius: 10,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 2,
            children: [
              ?busca,
              IgnorePointer(
                child: AnimatedScale(
                  scale: em
                      ? 1.4
                      : lixo
                      ? 1.12
                      : 1,
                  duration: t(250),
                  curve: curvaPadrao,
                  child: AnimatedOpacity(
                    opacity: lixo ? 1 : 0,
                    duration: t(160),
                    curve: curvaEase,
                    child: AnimatedContainer(
                      key: chaveDoLixo,
                      duration: t(220),
                      curve: curvaPadrao,
                      width: lixo ? 36 : 0,
                      height: 36,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        color: em ? Cores.tinta : Cores.sobre,
                      ),
                      child: OverflowBox(
                        minWidth: 0,
                        minHeight: 0,
                        maxWidth: 36,
                        child: Icone(
                          Icones.lixo,
                          cor: em ? const Color(0xffffffff) : Cores.tinta,
                          rotulo: lixo ? 'Lixeira' : null,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Topo extends StatelessWidget {
  const _Topo({required this.visivel, required this.aoTocar});
  final bool visivel;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) => Some(
    visivel: visivel,
    child: AnimatedSlide(
      offset: Offset(0, visivel ? 0 : 1 / 3),
      duration: Duration(milliseconds: calmo(context) ? 0 : 300),
      curve: curvaPadrao,
      child: Botao(
        rotulo: 'Voltar aos livros',
        icone: const Icone(Icones.cima, tamanho: 18, traco: 2),
        aoTocar: aoTocar,
      ),
    ),
  );
}

/// Nome e situação do livro de lombada sob o mouse.
class _Rotulo extends StatefulWidget {
  const _Rotulo({required this.motor, required this.hoje});
  final MotorEstante motor;
  final DateTime Function() hoje;

  @override
  State<_Rotulo> createState() => _RotuloState();
}

class _RotuloState extends State<_Rotulo> {
  Corpo? _c;
  bool _on = false;

  @override
  void initState() {
    super.initState();
    widget.motor.quadros.addListener(_olha);
  }

  @override
  void dispose() {
    widget.motor.quadros.removeListener(_olha);
    super.dispose();
  }

  void _olha() {
    final g = widget.motor.geral, h = g.sobre;
    final c = h != null && h.obra != null && !h.deCapa && !g.arrastando
        ? h
        : null;
    if (c == null ? !_on : _on && identical(c, _c)) return;
    // Ao sumir, o texto fica até a opacidade acabar.
    setState(() {
      _on = c != null;
      _c = c ?? _c;
    });
  }

  Matrix4? _lugar(Size t) {
    final c = _c, g = widget.motor.geral;
    if (c == null) return null;
    final x = prende(c.cx - t.width / 2, 28, g.larg - 28 - t.width);
    final topo = g.topoEm(c, x + t.width / 2, t.width / 2);
    return Matrix4.translationValues(x, g.linhaDe(c) - topo - 41, 0);
  }

  @override
  Widget build(BuildContext context) {
    final c = _c, o = c?.obra;
    if (o == null) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.topLeft,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: Movido(
            repinta: widget.motor.quadros,
            transforma: _lugar,
            child: Some(
              visivel: _on,
              entra: 140,
              sai: 140,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    o.titulo + (c!.volume > 0 ? ', vol. ${c.volume}' : ''),
                    style: figtree(13.5, peso: 700, altura: 17 / 13.5),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 5,
                    children: [
                      Text(
                        situacaoDe(o, c.volume, widget.hoje()),
                        style: figtree(
                          12,
                          peso: 500,
                          cor: Cores.apagado,
                          altura: 16 / 12,
                        ),
                      ),
                      if (o.terminada && o.nota > 0)
                        Row(
                          children: [
                            for (var i = 0; i < o.nota; i++)
                              const Icone(
                                Icones.estrela,
                                tamanho: 12,
                                cor: Cores.tinta2,
                              ),
                          ],
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A barra de rolagem.
class _Barra extends StatefulWidget {
  const _Barra(this.motor);
  final MotorEstante motor;

  @override
  State<_Barra> createState() => _BarraState();
}

class _BarraState extends State<_Barra> {
  bool _sobre = false, _pega = false;
  double _y0 = 0, _s0 = 0, _f = 0;
  EstanteGeral get g => widget.motor.geral;
  double get _alto => math.max(1, g.alto - 96);

  @override
  Widget build(BuildContext context) => Positioned(
    right: 2,
    top: 76,
    bottom: 20,
    width: 16,
    child: MouseRegion(
      onEnter: (_) => setState(() => _sobre = true),
      onExit: (_) => setState(() => _sobre = false),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          final b = g.barra(_alto), y = e.localPosition.dy;
          if (y < b.y || y > b.y + b.a) {
            g.rola((y < b.y ? -1 : 1) * g.alto * .8);
            return;
          }
          _y0 = y;
          _s0 = g.s;
          _f = b.f;
          setState(() => _pega = true);
        },
        onPointerMove: (e) {
          if (_pega) g.vai(_s0 + (e.localPosition.dy - _y0) * _f, 22);
        },
        onPointerUp: (_) => setState(() => _pega = false),
        onPointerCancel: (_) => setState(() => _pega = false),
        child: AnimatedOpacity(
          opacity: _sobre || _pega ? 1 : .45,
          duration: Duration(milliseconds: calmo(context) ? 0 : 200),
          curve: curvaEase,
          child: CustomPaint(painter: _PintorDaBarra(widget.motor)),
        ),
      ),
    ),
  );
}

class _PintorDaBarra extends CustomPainter {
  _PintorDaBarra(this.motor) : super(repaint: motor.quadros);
  final MotorEstante motor;

  @override
  void paint(Canvas canvas, Size size) {
    final b = motor.geral.barra(size.height);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width - 9, b.y, 4, b.a),
        const Radius.circular(9),
      ),
      Paint()..color = const Color.fromRGBO(22, 24, 29, .34),
    );
  }

  @override
  bool shouldRepaint(_PintorDaBarra velho) => velho.motor != motor;
}
