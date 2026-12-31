import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../movimento/mola.dart';
import '../cartoes/base.dart';
import 'controle.dart';
import 'criar.dart';
import 'espia.dart';

/// A janela que nasce do cartão (ou do dia) e volta para ele.
class CamadaDaJanela extends StatefulWidget {
  const CamadaDaJanela(this.c, {super.key});
  final ControleCalendario c;
  @override
  State<CamadaDaJanela> createState() => _CamadaDaJanelaState();
}

class _CamadaDaJanelaState extends State<CamadaDaJanela> {
  final _abertas = <Pedido>[];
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
    final p = c.janela.value;
    if (p != null) _abertas.add(p);
  });

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      for (final p in _abertas)
        Positioned.fill(
          key: ObjectKey(p),
          child: _Janela(c, p, aberta: c.janela.value == p, aoSumir: () => setState(() => _abertas.remove(p))),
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
  final _m = Mola([0], eps: .001);
  final _escopo = FocusScopeNode(debugLabel: 'janela');
  final _antes = FocusManager.instance.primaryFocus;
  final _treme = Mola([0], eps: .05);
  final _final = ValueNotifier<Rect>(Rect.zero);
  final _criar = GlobalKey<CriarState>();
  VistaViva? _vista;
  Rect? _de;

  bool get _encaixa => switch (widget.p) {
    PedeEspia(:final cheio, :final de?) => cheio && de.width > 250,
    _ => false,
  };

  @override
  void initState() {
    super.initState();
    if (_encaixa) {
      _vista = widget.c.viva;
      _vista?.esconde(_vista?.lugar((widget.p as PedeEspia).id)?.$2);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _m.vai([1], semMovimento: calmo(context));
      if (_escopo.focusedChild == null) _escopo.requestFocus();
    });
  }

  @override
  void didUpdateWidget(_Janela oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.aberta || widget.aberta) return;
    final a = _antes;
    if (a?.context != null && _escopo.hasFocus) a!.requestFocus();
    _m.vai([0], rigidez: const Rigidez(340, 36), semMovimento: calmo(context)).then((b) {
      if (!b) return;
      _vista?.esconde(null);
      if (mounted) widget.aoSumir();
    });
  }

  @override
  void dispose() {
    _m.dispose();
    _treme.dispose();
    _final.dispose();
    _escopo.dispose();
    super.dispose();
  }

  void _fora() {
    if (!widget.aberta || widget.c.folhas.value.isNotEmpty) return;
    if (_criar.currentState?.deixa() ?? false) return;
    if (widget.c.janela.value == widget.p) widget.c.janela.value = null;
  }

  Rect _lugar(Size tela, Size z) {
    final a = _de;
    if (a == null) return Offset((tela.width - z.width) / 2, max<double>(12, (tela.height - z.height) * .32)) & z;
    if (_encaixa) {
      return Offset(
            (a.left - 8).clamp(12.0, max(12.0, tela.width - z.width - 12)),
            (a.top - 8).clamp(12.0, max(12.0, tela.height - z.height - 12)),
          ) &
          z;
    }
    const g = 10.0, b = 12.0;
    final double y = (a.top - 6).clamp(b, max(b, tela.height - z.height - b));
    if (a.right + g + z.width <= tela.width - b) return Offset(a.right + g, y) & z;
    if (a.left - g - z.width >= b) return Offset(a.left - g - z.width, y) & z;
    final double x = (a.center.dx - z.width / 2).clamp(b, max(b, tela.width - z.width - b));
    if (a.bottom + g + z.height <= tela.height - b) return Offset(x, a.bottom + g) & z;
    return Offset(x, max<double>(b, min(a.top - g - z.height, tela.height - z.height - b))) & z;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, tela) {
      final t = context.findRenderObject();
      final p = widget.p;
      if (p.de case final de? when _de == null) {
        final r = _caixa(context) ?? (t is RenderBox && t.hasSize ? t : null);
        _de = r == null ? de : r.globalToLocal(de.topLeft) & de.size;
      }
      final largura = _encaixa
          ? (_de!.width + 16).clamp(340.0, 640.0)
          : min(p is PedeCria ? 416.0 : 372.0, tela.maxWidth - 24);
      final raio = _encaixa ? 26.0 : 24.0;
      final junto = Listenable.merge([_m, _treme, _final]);
      Rect rect(Size z) {
        final f = _final.value, k = _m.visto[0], a = _de ?? f.deflate(20);
        return Rect.lerp(_encaixa ? a : Rect.fromLTWH(a.left, a.top, min(a.width, f.width), min(a.height, f.height)), f, k)!;
      }

      return CustomSingleChildLayout(
        delegate: _NoLugar(_lugar, largura, _final),
        child: IgnorePointer(
          ignoring: !widget.aberta,
          child: Movido(
            repinta: junto,
            opacidade: () => (_m.visto[0] * 3).clamp(0, 1),
            transforma: (z) {
              final r = rect(z), f = _final.value, s = r.width / z.width;
              return matrizCss(dx: r.left - f.left + _treme.visto[0], dy: r.top - f.top, sx: s <= 0 ? .01 : s);
            },
            child: CustomPaint(
              painter: Pinta((c, z) {
                final rr = RRect.fromRectAndRadius(_vista0(rect(z), z), Radius.circular(raio)), k = _m.visto[0].clamp(0.0, 1.0);
                pintaSombraFora(c, rr, [sombraCss(4, 12, .07 * k), sombraCss(22, 60, .2 * k)]);
                c
                  ..drawRRect(rr.inflate(1), Paint()..color = const Color.fromRGBO(22, 24, 29, .055))
                  ..drawRRect(rr, Paint()..color = const Color(0xfffcfcfd));
              }, raio, repaint: junto),
              child: Movido(
                repinta: junto,
                recorte: (z) => RRect.fromRectAndRadius(_vista0(rect(z), z), Radius.circular(raio)),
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
                              PedeEspia(:final id) => Espia(widget.c, id, largo: _encaixa),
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

  /// O quanto da janela se vê: a altura do cartão de origem, na escala dela.
  Rect _vista0(Rect r, Size z) {
    final s = r.width / z.width;
    return Rect.fromLTWH(0, 0, z.width, s <= 0 ? z.height : max(1, r.height / s));
  }

  static RenderBox? _caixa(BuildContext c) => c.findAncestorRenderObjectOfType<RenderBox>();
}

class _NoLugar extends SingleChildLayoutDelegate {
  _NoLugar(this.lugar, this.largura, this.onde);
  final Rect Function(Size tela, Size z) lugar;
  final double largura;
  final ValueNotifier<Rect> onde;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) =>
      BoxConstraints(minWidth: largura, maxWidth: largura, maxHeight: max(40, c.maxHeight - 24));

  @override
  Offset getPositionForChild(Size size, Size z) {
    final r = lugar(size, z);
    if (r != onde.value) WidgetsBinding.instance.addPostFrameCallback((_) => _avisa(r));
    return r.topLeft;
  }

  void _avisa(Rect r) {
    try {
      onde.value = r;
    } on FlutterError {
      // a janela já se foi
    }
  }

  @override
  bool shouldRelayout(_NoLugar o) => true;
}
