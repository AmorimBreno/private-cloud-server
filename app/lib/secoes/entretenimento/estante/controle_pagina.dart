import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../cena/geral.dart';
import '../../../cena/lente.dart';
import '../../../cena/motor.dart';
import '../../../cena/obra.dart';
import '../../../comum/cores.dart';
import '../../../comum/icones.dart';
import '../../../comum/interacao.dart';
import '../../../comum/superficie.dart';
import '../../../comum/tipo.dart';
import '../../../movimento/mola.dart';
import '../../../movimento/pecas/base.dart';
import '../../../movimento/pecas/rola.dart';
import '../../../movimento/transicao.dart';
import 'campo_pagina.dart';
import 'folhas.dart';

/// Leva [m] até o destino e diz se ainda anda.
bool andaMola(MolaSolta m, double ms, double e, {bool calmo = false}) {
  if (m.x == m.alvo && m.v == 0) return false;
  if (!calmo) {
    m.passo(ms);
    if ((m.x - m.alvo).abs() >= e || m.v.abs() >= e * 30) return true;
  }
  m
    ..x = m.alvo
    ..v = 0;
  return false;
}

/// O controle de leitura embaixo do livro que está sob o mouse.
class ControleDePagina extends StatefulWidget {
  const ControleDePagina({
    super.key,
    required this.motor,
    required this.foco,
    required this.hoje,
  });
  final MotorEstante motor;
  final FocusNode foco;
  final DateTime Function() hoje;

  @override
  State<ControleDePagina> createState() => _ControleDePaginaState();
}

class _ControleDePaginaState extends State<ControleDePagina> {
  final List<String> _ids = [];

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
    final g = widget.motor.geral, h = g.sobre, o = h?.obra;
    if (o == null || !o.lendo || g.arrastando || _ids.contains(o.id)) return;
    if (identical(g.daVez(o.id), h)) setState(() => _ids.add(o.id));
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      for (final id in _ids)
        _Um(
          key: ValueKey(id),
          id: id,
          motor: widget.motor,
          foco: widget.foco,
          hoje: widget.hoje,
          aoSumir: () => setState(() => _ids.remove(id)),
        ),
    ],
  );
}

class _Um extends StatefulWidget {
  const _Um({
    super.key,
    required this.id,
    required this.motor,
    required this.foco,
    required this.hoje,
    required this.aoSumir,
  });
  final String id;
  final MotorEstante motor;
  final FocusNode foco;
  final DateTime Function() hoje;
  final VoidCallback aoSumir;

  @override
  State<_Um> createState() => _UmState();
}

class _UmState extends State<_Um> with SingleTickerProviderStateMixin {
  EstanteGeral get g => widget.motor.geral;
  Obra? get _o => g.obra(widget.id);
  Corpo? get _c => g.daVez(widget.id);

  late final MolaSolta _f = MolaSolta(260, 30, _o!.pagina / _o!.paginas);
  final MolaSolta _ab = MolaSolta(260, 26), _gi = MolaSolta(190, 13);
  final FocusNode _foco = FocusNode(debugLabel: 'página');
  final FocusScopeNode _escopo = FocusScopeNode(
    debugLabel: 'leitura',
    skipTraversal: true,
  );
  late final TransicoesCss _t = TransicoesCss(this, [
    Transicao(duracao: 160, curva: curvaEase),
    Transicao(duracao: 260),
  ]);
  bool _dentro = false, _digita = false, _certo = false, _painel = false;
  bool _saindo = false;
  int? _p;
  int _espera = 0;
  late int _volume = _o!.volumeAtual;
  double _folga = 0;

  @override
  void initState() {
    super.initState();
    widget.motor
      ..juntos.add(_anda)
      ..quadros.addListener(_ve);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _aparece(true);
    });
  }

  @override
  void dispose() {
    widget.motor
      ..juntos.remove(_anda)
      ..quadros.removeListener(_ve);
    if (_p != null) g.folheia(widget.id, null);
    _foco.dispose();
    _escopo.dispose();
    _t.dispose();
    super.dispose();
  }

  bool _anda(double ms) {
    final o = _o;
    if (o == null) return false;
    if (_volume != o.volumeAtual) {
      _volume = o.volumeAtual;
      _f
        ..x = (_p ?? o.pagina) / o.paginas
        ..v = 0;
    }
    _f.alvo = (_p ?? o.pagina) / o.paginas;
    _ab.alvo = _p != null
        ? 1
        : _dentro || _foco.hasPrimaryFocus
        ? .5
        : 0;
    final c = g.calmo;
    var m = andaMola(_f, ms, .0004, calmo: c);
    m = andaMola(_ab, ms, .004, calmo: c) || m;
    return andaMola(_gi, ms, .05, calmo: c) || m;
  }

  /// À vista enquanto o mouse está no livro ou aqui, ou no meio de uma ação.
  /// A demora ao sair dá tempo de descer do livro até ele.
  void _ve() {
    final o = _o, c = _c;
    if (o == null || !o.lendo || c == null || g.arrastando) {
      if (!_saindo) _aparece(false);
      return;
    }
    final quer =
        identical(g.sobre, c) ||
        _dentro ||
        _p != null ||
        _painel ||
        _digita ||
        _escopo.hasFocus;
    if (quer) {
      _espera++;
      if (_saindo) _aparece(true);
      _marcado = false;
    } else if (!_marcado && !_saindo) {
      _marcado = true;
      final n = ++_espera;
      g.depois(420, () {
        if (mounted && n == _espera) _aparece(false);
      });
    }
  }

  bool _marcado = false;

  void _aparece(bool sim) {
    _saindo = !sim;
    final seco = calmo(context);
    _t
      ..vai(0, sim ? 1 : 0, seco: seco)
      ..vai(1, sim ? 1 : 0, seco: seco);
    if (sim) return;
    void acaba() {
      if (_t[0] > .001) return;
      _t.removeListener(acaba);
      if (mounted && _saindo) widget.aoSumir();
    }

    _t.addListener(acaba);
    if (seco) WidgetsBinding.instance.addPostFrameCallback((_) => acaba());
  }

  void _muda(int p) {
    final o = _o!;
    if (p != o.pagina) widget.motor.muda(o.naPagina(p, widget.hoje()));
    widget.motor.acorda();
    setState(() {});
  }

  void _passo(int d) {
    final o = _o!;
    _muda((o.pagina + d).clamp(0, o.paginas - 1));
  }

  double get _w => math.max(_c?.largura ?? 120, 118);
  double get _cw => _c?.largura ?? _w;

  int _deX(double x) =>
      (prende((x - _folga - 4) / (_cw - 8), 0, 1) * _o!.paginas).round();

  void _pega(PointerDownEvent e) {
    if (e.buttons & kPrimaryButton == 0) return;
    _foco.requestFocus();
    final x = e.localPosition.dx, d = x - 4 - (_cw - 8) * _f.x;
    _folga = d.abs() < 14 ? d : 0;
    _leva(_folga != 0 ? _o!.pagina : _deX(x));
  }

  void _leva(int p) {
    setState(() => _p = p);
    if (!g.calmo) {
      _gi.v += prende((p / _o!.paginas - _f.x) * -260, -60, 60);
    }
    g.folheia(widget.id, p);
  }

  void _larga(bool vale) {
    final p = _p;
    if (p == null) return;
    setState(() => _p = null);
    g.folheia(widget.id, null);
    if (vale) _muda(p);
  }

  KeyEventResult _tecla(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final d = switch (e.logicalKey) {
      LogicalKeyboardKey.arrowRight || LogicalKeyboardKey.arrowUp => 1,
      LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.arrowDown => -1,
      LogicalKeyboardKey.pageUp => 10,
      LogicalKeyboardKey.pageDown => -10,
      _ => 0,
    };
    if (d == 0) return KeyEventResult.ignored;
    _passo(d);
    return KeyEventResult.handled;
  }

  Matrix4? _lugar(Size t) {
    final c = _c;
    if (c == null) return null;
    final y = g.linhaDe(c), r = g.caixaDe(c);
    return Matrix4.translationValues(
      r.center.dx - _w / 2,
      y + g.descida(y) + bordaGeral - 14 - 7 * (1 - _t[1]),
      0,
    );
  }

  @override
  Widget build(BuildContext context) {
    final o = _o, w = _w, cw = _cw;
    if (o == null) return const SizedBox.shrink();
    final p = _p ?? o.pagina, vols = o.volumes, mg = (w - cw) / 2;
    final falta = vols != null && o.volumeAtual < vols;
    final acaba = _p != null ? p >= o.paginas : _certo;
    final miudo = figtree(
      13,
      peso: 500,
      cor: Cores.apagado,
      numerosIguais: true,
    );
    return Align(
      alignment: Alignment.topLeft,
      child: Movido(
        repinta: Listenable.merge([widget.motor.quadros, _t]),
        transforma: _lugar,
        opacidade: () => _t[0],
        child: IgnorePointer(
          ignoring: _saindo,
          child: FocusScope(
            node: _escopo,
            child: SizedBox(
              width: w + 28,
              height: 80 + (_painel ? 260 : 0),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: 0,
                    top: 0,
                    width: w + 28,
                    height: 80,
                    child: MouseRegion(
                      onEnter: (_) => setState(() => _dentro = true),
                      onExit: (_) => setState(() => _dentro = false),
                    ),
                  ),
                  Positioned(
                    left: mg,
                    top: 14,
                    width: cw,
                    height: 40,
                    child: _regua(o, p),
                  ),
                  Positioned(
                    left: mg + cw - 6,
                    top: 15,
                    child: _feito(o, falta),
                  ),
                  Positioned(
                    top: 52,
                    height: 28,
                    width: w,
                    child: Center(
                      child: OverflowBox(
                        maxWidth: 260,
                        child: acaba
                            ? Text(
                                falta
                                    ? 'Terminei o vol. ${o.volumeAtual}'
                                    : 'Terminei',
                                style: figtree(13, peso: 700),
                              )
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (vols != null) _bvolume(o, miudo),
                                  _digita ? _campo(o) : _numero(p, miudo),
                                ],
                              ),
                      ),
                    ),
                  ),
                  if (_painel) _volumes(o, w),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _regua(Obra o, int p) => Focus(
    focusNode: _foco,
    onKeyEvent: _tecla,
    child: Semantics(
      slider: true,
      label: 'Página de ${o.titulo}',
      value: 'página $p de ${o.paginas}',
      increasedValue: 'página ${p + 1}',
      decreasedValue: 'página ${math.max(0, p - 1)}',
      onIncrease: () => _passo(1),
      onDecrease: () => _passo(-1),
      child: MouseRegion(
        cursor: _p != null
            ? SystemMouseCursors.grabbing
            : SystemMouseCursors.grab,
        opaque: false,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _pega,
          onPointerMove: (e) {
            if (_p != null) _leva(_deX(e.localPosition.dx));
          },
          onPointerUp: (_) => _larga(true),
          onPointerCancel: (_) => _larga(false),
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: CustomPaint(
              painter: PintorDeFolhas(
                medida: MedidaDasFolhas.estante,
                cor: o.cor,
                lido: () => _f.x,
                aberto: () => _ab.x,
                gira: () => _gi.x,
                comFita: true,
                repinta: widget.motor.quadros,
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _feito(Obra o, bool falta) => AnimatedOpacity(
    opacity: (_dentro || _escopo.hasFocus) && _p == null ? 1 : 0,
    duration: Duration(milliseconds: calmo(context) ? 0 : 150),
    curve: curvaEase,
    child: IgnorePointer(
      ignoring: _p != null,
      child: Clicavel(
        rotulo: falta
            ? 'Terminei o volume ${o.volumeAtual} de ${o.titulo}'
            : 'Terminei ${o.titulo}',
        aoTocar: () => _muda(o.paginas),
        aoApontar: (v) => setState(() {
          _certo = v;
          if (v) _dentro = true;
        }),
        escala: 1,
        construtor: (_, c) => SizedBox.square(
          dimension: 32,
          child: Center(
            child: ListenableBuilder(
              listenable: c.muda,
              builder: (_, _) => Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color.lerp(
                    const Color(0xffffffff),
                    Cores.tinta,
                    c.sobre,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color.fromRGBO(20, 24, 40, .28),
                      blurRadius: 3,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
                child: Icone(
                  Icones.certo,
                  tamanho: 15,
                  traco: 2.6,
                  cor: Color.lerp(
                    Cores.tinta2,
                    const Color(0xffffffff),
                    c.sobre,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _miudo(String rotulo, VoidCallback aoTocar, Widget filho) => Clicavel(
    rotulo: rotulo,
    aoTocar: aoTocar,
    raio: 8,
    escala: 1,
    aoApontar: (v) {
      if (v) setState(() => _dentro = true);
    },
    construtor: (_, c) => ListenableBuilder(
      listenable: c.muda,
      builder: (_, filho) => Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 5),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          color: Cores.sobre.withValues(alpha: Cores.sobre.a * c.sobre),
        ),
        child: filho,
      ),
      child: filho,
    ),
  );

  Widget _bvolume(Obra o, TextStyle e) => _miudo(
    'Volume ${o.volumeAtual} de ${o.volumes}, trocar',
    () => setState(() => _painel = !_painel),
    Text('vol. ${o.volumeAtual}', style: e),
  );

  Widget _numero(int p, TextStyle e) => _miudo(
    'Página $p, digitar',
    () => setState(() => _digita = true),
    Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text('pág. ', style: e),
        if (_p != null)
          Text('$p', style: figtree(15, peso: 700, numerosIguais: true))
        else
          Rola('$p', estilo: figtree(15, peso: 700, numerosIguais: true)),
      ],
    ),
  );

  Widget _campo(Obra o) => CampoDePagina(
    rotulo: 'Página em que parei',
    pagina: o.pagina,
    largura: 44,
    altura: 26,
    letra: 13,
    fundo: const Color(0xffffffff),
    anel: Cores.tinta,
    aoFechar: (p, _) {
      if (!mounted) return;
      setState(() => _digita = false);
      if (p != null) _muda(math.min(p, o.paginas));
    },
  );

  // ---- escolher o volume

  void _fechaPainel() {
    if (_painel) setState(() => _painel = false);
  }

  Widget _volumes(Obra o, double w) {
    final n = o.volumes!, nc = n <= 6 ? n : math.min(6, (n / 2).ceil());
    final larg = nc * 38.0 + 12, linhas = (n / nc).ceil();
    // Muitos volumes rolam dentro do painel.
    final alto = math.min(linhas * 38.0 + 12, 240.0);
    final meio = (_c == null ? 0.0 : g.caixaDe(_c!).center.dx) - w / 2;
    final x = prende(w / 2 - larg / 2, 8 - meio, g.larg - larg - 8 - meio);
    return Positioned(
      left: x,
      top: 84,
      width: larg,
      height: alto,
      child: TapRegion(
        onTapOutside: (_) => _fechaPainel(),
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape): _fechaPainel,
          },
          child: Vidro(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(5),
              child: Wrap(
                spacing: 2,
                runSpacing: 2,
                children: [
                  for (var v = 1; v <= n; v++)
                    Clicavel(
                      key: ValueKey(v),
                      rotulo: 'Volume $v',
                      escolhido: v == o.volumeAtual,
                      autofocus: v == o.volumeAtual,
                      raio: 11,
                      escala: 1,
                      aoTocar: () {
                        _fechaPainel();
                        if (v != o.volumeAtual) {
                          widget.motor.muda(o.noVolume(v));
                        }
                      },
                      construtor: (_, c) => ListenableBuilder(
                        listenable: c.muda,
                        builder: (_, _) => Container(
                          width: 36,
                          height: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(11),
                            color: v == o.volumeAtual
                                ? Cores.tinta
                                : Cores.sobre.withValues(
                                    alpha: Cores.sobre.a * c.sobre,
                                  ),
                          ),
                          child: Text(
                            '$v',
                            style: figtree(
                              14,
                              peso: 600,
                              numerosIguais: true,
                              cor: v == o.volumeAtual
                                  ? const Color(0xffffffff)
                                  : v < o.volumeAtual
                                  ? Cores.tinta
                                  : Cores.apagado,
                            ),
                          ),
                        ),
                      ),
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
