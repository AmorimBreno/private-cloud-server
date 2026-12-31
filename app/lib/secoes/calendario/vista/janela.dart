import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../movimento/mola.dart';
import '../cartoes/base.dart';
import 'controle.dart';
import 'criar.dart';
import 'espia.dart';
import 'fluxo.dart' show TemCenario;

/// A janela que nasce do cartão (ou do dia) e volta para ele.
class CamadaDaJanela extends StatefulWidget {
  const CamadaDaJanela(this.c, {super.key});
  final ControleCalendario c;
  @override
  State<CamadaDaJanela> createState() => _CamadaDaJanelaState();
}

/// Uma janela na tela: o pedido pode mudar enquanto ela viaja.
class _Aberta {
  _Aberta(this.p);
  Pedido p;
}

class _CamadaDaJanelaState extends State<CamadaDaJanela> {
  final _abertas = <_Aberta>[];
  _Aberta? _atual;
  ControleCalendario get c => widget.c;

  @override
  void initState() {
    super.initState();
    c.janela.addListener(_muda);
    c.loja.addListener(_loja);
  }

  @override
  void dispose() {
    c.janela.removeListener(_muda);
    c.loja.removeListener(_loja);
    super.dispose();
  }

  void _loja() {
    if (c.janela.value case PedeEspia(:final id) when c.loja.evento(id) == null) c.janela.value = null;
  }

  void _muda() => setState(() {
    final p = c.janela.value, a = _atual;
    if (p == null) {
      _atual = null;
    } else if (p is PedeEspia && a != null && a.p is PedeEspia) {
      a.p = p; // outro cartão: a mesma janela viaja até ele
    } else {
      _abertas.add(_atual = _Aberta(p));
    }
  });

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      for (final a in _abertas)
        Positioned.fill(
          key: ObjectKey(a),
          child: _Janela(c, a.p, aberta: a == _atual, aoSumir: () => setState(() => _abertas.remove(a))),
        ),
    ],
  );
}

class _Janela extends StatefulWidget {
  const _Janela(this.c, this.p, {required this.aberta, required this.aoSumir});
  final ControleCalendario c;
  final Pedido p;
  final bool aberta;
  final VoidCallback aoSumir;
  @override
  State<_Janela> createState() => _JanelaState();
}

class _JanelaState extends State<_Janela> {
  /// x, y, largura, altura, raio e presença (de 0 a 100).
  Mola? _m;
  final _nasce = ValueNotifier<int>(0);
  final _escopo = FocusScopeNode(debugLabel: 'janela');
  final _antes = FocusManager.instance.primaryFocus;
  final _treme = Mola([0], eps: .05);
  final _criar = GlobalKey<CriarState>();
  TemCenario? _vista;
  String? _marca, _oculto, _lado;
  Rect? _de;
  Size _tela = Size.zero, _z = Size.zero;
  bool _pediu = false;

  ControleCalendario get c => widget.c;
  String? get _id => switch (widget.p) {
    PedeEspia(:final id) => id,
    _ => c.rascunho.value?.id,
  };

  RenderBox? get _caixa {
    final r = context.findRenderObject();
    return r is RenderBox && r.attached && r.hasSize ? r : null;
  }

  @override
  void initState() {
    super.initState();
    _prende();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _escopo.focusedChild == null) _escopo.requestFocus();
      _acompanha();
    });
  }

  /// O cartão (ou o lugar) de onde ela nasce, e se ela se veste dele.
  void _prende() {
    final p = widget.p, v = c.viva;
    _vista = v is TemCenario ? v! as TemCenario : null;
    _lado = null;
    final de = switch (p) {
      PedeEspia(:final de) => de,
      PedeCria(:final de) => de,
    };
    _marca = _id == null ? null : _vista?.cena.fluxo.marcaDe(_id!, de);
    _encaixa = p is PedeEspia && p.cheio && de != null && de.width > 250;
    _esconde(_encaixa ? _marca : null);
    _deGlobal = de;
  }

  Rect? _deGlobal;
  bool _encaixa = false;

  void _esconde(String? k) {
    final f = _vista?.cena.fluxo;
    if (_oculto case final v? when v != k) f?.mostra(v);
    _oculto = k;
    if (k != null) f?.esconde(k);
  }

  double get _largura => _encaixa
      ? ((_de ?? _deGlobal)!.width + 16).clamp(340.0, 640.0)
      : min(widget.p is PedeCria ? 416.0 : 372.0, _tela.width - 24);

  /// Um pedido para depois de cada quadro: o cartão andou, ela vai junto.
  void _acompanha() {
    if (_pediu || !mounted) return;
    _pediu = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pediu = false;
      if (!mounted || !widget.aberta) return;
      _acompanha();
      final f = _vista?.cena.fluxo, caixa = _caixa;
      if (f == null || caixa == null || _m == null) return;
      final id = _id;
      var g = _marca == null ? null : f.lugarDaMarca(_marca!);
      if (g == null && id != null) {
        // mudou de dia ou de semana: o cartão é outro, o evento é o mesmo
        final k = f.marcaDe(id, null);
        if (k != null) {
          _marca = k;
          if (_oculto != null) _esconde(k);
          g = f.lugarDaMarca(k);
        }
      }
      if (g == null) return;
      final r = caixa.globalToLocal(g.topLeft) & g.size, v = _de;
      if (v != null && (r.left - v.left).abs() + (r.top - v.top).abs() <= 1) return;
      _de = r;
      if ((r.bottom < 0 || r.top > caixa.size.height) && widget.p is PedeEspia) {
        if (c.janela.value == widget.p) c.janela.value = null;
        return;
      }
      _vai(Molas.dedo);
    });
  }

  void _vai(Rigidez r) => _m?.vai(_casa(), rigidez: r, semMovimento: calmo(context));

  /// O conteúdo mediu [z] numa tela deste tamanho.
  void _mediu(Size z, Size tela) {
    if (!mounted || (z == _z && tela == _tela && _m != null)) return;
    final outraTela = tela != _tela;
    _z = z;
    _tela = tela;
    if (_m != null) {
      if (widget.aberta) _vai(outraTela ? Molas.dedo : Molas.lista);
      return;
    }
    if (_deGlobal case final g? when _de == null) {
      final caixa = _caixa;
      _de = caixa == null ? g : caixa.globalToLocal(g.topLeft) & g.size;
    }
    final a = _de, f = _casa();
    _m = Mola(
      a != null && a.width > 2
          ? [a.left, a.top, a.width, a.height, 8, 0]
          : [f[0] + z.width * .02, f[1] + 14, z.width * .96, f[3] * .96, 24, 0],
      rigidez: Molas.viaja,
      eps: .15,
    )..vai(f, semMovimento: calmo(context));
    _nasce.value++;
  }

  @override
  void didUpdateWidget(_Janela oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.p != widget.p) {
      _de = null;
      _prende();
      if (_deGlobal case final g?) _de = _caixa == null ? g : _caixa!.globalToLocal(g.topLeft) & g.size;
      // a altura nova chega com a medida; o caminho começa já
      _vai(Molas.viaja);
      _acompanha();
    }
    if (!oldWidget.aberta || widget.aberta) return;
    final a = _antes;
    if (a?.context != null && _escopo.hasFocus) a!.requestFocus();
    _esconde(null);
    final m = _m, r = _de;
    if (m == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? widget.aoSumir() : null);
      return;
    }
    final vivo = r != null && r.width > 2, w = _z.width;
    m
        .vai(
          vivo
              ? [r.left, r.top, r.width, r.height, 8, 0]
              : [m.x[0] + w * .02, m.x[1] + 10, w * .96, m.x[3] * .96, 24, 0],
          rigidez: vivo ? Molas.viaja : Molas.pilula,
          semMovimento: calmo(context),
        )
        .then((b) => b && mounted ? widget.aoSumir() : null);
  }

  @override
  void dispose() {
    _esconde(null);
    _m?.dispose();
    _nasce.dispose();
    _treme.dispose();
    _escopo.dispose();
    super.dispose();
  }

  void _fora() {
    if (!widget.aberta || c.folhas.value.isNotEmpty) return;
    if (_criar.currentState?.deixa() ?? false) return;
    final p = widget.p;
    if (p is! PedeEspia) {
      if (c.janela.value == p) c.janela.value = null;
      return;
    }
    // em outro cartão, espera para ver se ele pede a mesma janela
    void solta(PointerEvent e) {
      if (e is! PointerUpEvent && e is! PointerCancelEvent) return;
      GestureBinding.instance.pointerRouter.removeGlobalRoute(solta);
      scheduleMicrotask(() {
        if (mounted && c.janela.value == p) c.janela.value = null;
      });
    }

    GestureBinding.instance.pointerRouter.addGlobalRoute(solta);
  }

  /// Do lado que tiver espaço, sem trocar de lado à toa; nunca passa da borda.
  List<double> _casa() {
    final o = _onde();
    return [o.dx.roundToDouble(), o.dy.roundToDouble(), _z.width, _z.height, _encaixa ? 26 : 24, 100];
  }

  Offset _onde() {
    final a = _de, tela = _tela, z = _z;
    const g = 10.0, b = 12.0;
    double cabe(double v, double ate) => v.clamp(b, max(b, ate - b));
    if (a == null) return Offset((tela.width - z.width) / 2, max<double>(b, (tela.height - z.height) * .32));
    if (_encaixa) return Offset(cabe(a.left - 8, tela.width - z.width), cabe(a.top - 8, tela.height - z.height));
    final x = cabe(a.left, tela.width - z.width), y = cabe(a.top - 6, tela.height - z.height);
    final lados = {
      'dir': (a.right + g + z.width + b <= tela.width, Offset(a.right + g, y)),
      'esq': (a.left - g - z.width >= b, Offset(a.left - g - z.width, y)),
      'baixo': (a.bottom + g + z.height + b <= tela.height, Offset(x, a.bottom + g)),
      'cima': (a.top - g - z.height >= b, Offset(x, a.top - g - z.height)),
    };
    if (!(lados[_lado]?.$1 ?? false)) _lado = lados.entries.where((l) => l.value.$1).firstOrNull?.key;
    return lados[_lado]?.$2 ?? Offset(cabe(a.right - z.width - 16, tela.width - z.width), y);
  }

  // ---- o que a mola diz em cada quadro

  static double _faixa(double t, double a, double b) {
    final x = ((t - a) / (b - a)).clamp(0.0, 1.0);
    return x * x * (3 - 2 * x);
  }

  double get _a => (_m?.visto[5] ?? 0) / 100;
  double get _escala => _z.width <= 0 ? 1 : max(.02, (_m?.visto[2] ?? 1) / _z.width);

  /// O quanto dela se vê, na régua do conteúdo.
  RRect _corte(Size z) {
    final m = _m;
    if (m == null) return RRect.zero;
    final s = _escala, h = max(1.0, m.visto[3]) / s;
    return RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, z.width, h), Radius.circular(max(0, m.visto[4]) / s));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, tela) {
      if (_tela.isEmpty) _tela = tela.biggest;
      final p = widget.p;
      return ValueListenableBuilder(
        valueListenable: _nasce,
        builder: (context, _, _) {
          final junto = Listenable.merge([?_m, _treme]);
          return CustomSingleChildLayout(
            delegate: _NoLugar(_largura, _mediu),
            // o movimento por fora: quem está dentro só acerta o toque depois dele
            child: Movido(
              repinta: junto,
              transforma: (z) => matrizCss(
                dx: (_m?.visto[0] ?? 0) + _treme.visto[0],
                dy: _m?.visto[1] ?? 0,
                sx: _escala,
              ),
              child: IgnorePointer(
                ignoring: !widget.aberta,
                child: CustomPaint(
                  painter: Pinta((c, z) {
                    final k = _faixa(_a, 0, .3), rr = _corte(z);
                    if (k <= 0) return;
                    pintaSombraFora(c, rr, [sombraCss(4, 12, .07 * k), sombraCss(22, 60, .2 * k)]);
                    c
                      ..drawRRect(rr.inflate(1), Paint()..color = Color.fromRGBO(22, 24, 40, .055 * k))
                      ..drawRRect(rr, Paint()..color = branco.withValues(alpha: k));
                  }, p, repaint: junto),
                  child: Movido(
                    repinta: junto,
                    opacidade: () => _faixa(_a, .12, .7),
                    recorte: _corte,
                    child: TapRegion(
                      groupId: widget.c,
                      onTapOutside: (_) => _fora(),
                      child: FocusScope(
                        node: _escopo,
                        child: CallbackShortcuts(
                          bindings: {
                            const SingleActivator(LogicalKeyboardKey.escape): () {
                              if (widget.c.janela.value == p) widget.c.janela.value = null;
                            },
                          },
                          child: Focus(
                            autofocus: p is PedeEspia,
                            child: Semantics(
                              scopesRoute: true,
                              namesRoute: true,
                              explicitChildNodes: true,
                              label: p is PedeCria ? 'Novo evento' : 'Evento',
                              child: SingleChildScrollView(
                                child: switch (p) {
                                  PedeEspia(:final id) => _Acende(
                                    key: ValueKey(id),
                                    child: Espia(widget.c, id, largo: _encaixa),
                                  ),
                                  final PedeCria q => Criar(
                                    widget.c,
                                    q,
                                    key: _criar,
                                    treme: () => _treme.vai([0], v: [900], rigidez: const Rigidez(900, 22)),
                                  ),
                                },
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
    },
  );
}

/// O conteúdo do outro cartão acende quando a janela viaja até ele.
class _Acende extends StatefulWidget {
  const _Acende({super.key, required this.child});
  final Widget child;
  static Object? _dono;
  @override
  State<_Acende> createState() => _AcendeState();
}

class _AcendeState extends State<_Acende> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 250), value: 1);
  late final Animation<double> _v = CurvedAnimation(parent: _c, curve: const Interval(.2, 1, curve: Curves.easeOut));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // só quem toma o lugar de outro conteúdo, na mesma janela
    final j = context.findAncestorStateOfType<_JanelaState>();
    if (_Acende._dono == j && _c.value == 1 && !calmo(context) && !_foi) _c.forward(from: 0);
    _Acende._dono = j;
    _foi = true;
  }

  bool _foi = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(opacity: _v, child: widget.child);
}

/// Mede o conteúdo; quem põe no lugar é a mola.
class _NoLugar extends SingleChildLayoutDelegate {
  _NoLugar(this.largura, this.mediu);
  final double largura;
  final void Function(Size z, Size tela) mediu;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) =>
      BoxConstraints(minWidth: largura, maxWidth: largura, maxHeight: max(40, c.maxHeight - 24));

  @override
  Offset getPositionForChild(Size size, Size z) {
    WidgetsBinding.instance.addPostFrameCallback((_) => mediu(z, size));
    return Offset.zero;
  }

  @override
  bool shouldRelayout(_NoLugar o) => true;
}
