import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../comum/comum.dart';
import '../../dados/anotacoes.dart';
import '../../movimento/mola.dart';
import '../../movimento/pecas/pecas.dart';
import '../calendario/tipos.dart' show coresPostit;
import 'abertura.dart';
import 'cartoes.dart';
import 'editor/blocos.dart';
import 'editor/controlador.dart';
import 'editor/editor.dart';
import 'editor/fila.dart';
import 'editor/linha.dart';
import 'folha.dart';
import 'icones_notas.dart';
import 'pagina.dart';
import 'pecas.dart';

/// A nota rápida aberta: o mesmo papel sai do lugar dele, cresce até o meio e
/// volta para lá.
class FolhaRapida extends StatefulWidget {
  const FolhaRapida({super.key, required this.id, required this.dono, required this.raiz, required this.aoSair});
  final String id;
  final PaginaNotasState dono;
  final GlobalKey raiz;
  final ValueChanged<String> aoSair;
  @override
  State<FolhaRapida> createState() => FolhaRapidaState();
}

class FolhaRapidaState extends State<FolhaRapida> with TickerProviderStateMixin {
  LojaAnotacoes get loja => widget.dono.loja;
  Nota? get _n => loja.nota(widget.id);
  late Nota _ultima = _n!;
  Nota get n => _ultima = _n ?? _ultima;
  late final _doc = EditorDaNota(loja, widget.id, aoTrocar: () => setState(() {}));
  final _rola = ScrollController();
  final _foco = FocusNode(debugLabel: 'nota rápida');
  final _papel = GlobalKey();
  final _x = Mola([0], eps: .002, rigidez: Molas.viaja);

  /// De onde sai; nulo: só aparece.
  Rect? _de;
  bool _saindo = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (TickerMode.valuesOf(context).enabled) _doc.aVista();
  }

  @override
  void initState() {
    super.initState();
    loja.addListener(_mudou);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _de = calmo(context) ? null : _origem());
      if (_de != null) widget.dono.naMao.value = widget.id;
      unawaited(_x.vai([1], semMovimento: calmo(context)));
      final e = _doc.editor;
      e.seleciona(Pos(e.blocos.length - 1, e.blocos.last.r.n));
      _foco.requestFocus();
    });
  }

  void _mudou() {
    if (!mounted) return;
    if (_n == null && !_saindo) return _some();
    setState(() {});
  }

  Rect? _origem() {
    final c = widget.dono.folhas[widget.id], r = widget.raiz.currentContext;
    if (c == null || !c.mounted || r == null) return null;
    final a = lugarEm(c, r), s = r.size!;
    return a.left < 0 || a.right > s.width + 8 || a.bottom < 0 || a.top > s.height ? null : a;
  }

  void _solta() {
    if (widget.dono.naMao.value == widget.id) widget.dono.naMao.value = null;
  }

  bool get _vazia => _doc.editor.blocos.every((b) => b.temTexto ? b.r.t.trim().isEmpty : b.t == Tb.risco);

  void fecha() {
    if (_saindo) return;
    if (_vazia) {
      _some();
      loja.apaga(widget.id);
      return;
    }
    loja.colhe();
    setState(() => _saindo = true);
    widget.dono.focaPagina();
    _de = _origem();
    if (calmo(context) || _de == null) return _some();
    widget.dono.naMao.value = widget.id;
    unawaited(_x.vai([0]).then((ok) => ok && mounted ? _fim() : null));
  }

  /// Some no lugar, sem voar.
  void _some() {
    if (!mounted) return;
    setState(() {
      _saindo = true;
      _de = null;
    });
    _solta();
    if (calmo(context)) return _fim();
    unawaited(_x.vai([0]).then((_) => mounted ? _fim() : null));
  }

  void _fim() {
    _solta();
    widget.aoSair(widget.id);
  }

  void _abreComoNota(BuildContext c) {
    final id = widget.id, papel = lugarEm(_papel.currentContext!, widget.raiz.currentContext!), cor = corPostit(n.cor);
    loja.colhe();
    _solta();
    final copia = FolhaNota(n, loja: loja, fundo: cor);
    loja.muda(id, LojaAnotacoes.promove(n));
    widget.aoSair(id);
    widget.dono.abreNota(id, de: Origem(r: papel, raio: 26, copia: copia, fundo: cor));
  }

  @override
  void dispose() {
    loja.removeListener(_mudou);
    _doc.dispose();
    _rola.dispose();
    _foco.dispose();
    _x.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: _saindo,
    child: FocusScope(
      child: LayoutBuilder(
        builder: (_, l) {
          final w = math.min(480.0, l.maxWidth - 40), maxH = math.min(560.0, l.maxHeight - 40);
          return Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: fecha,
                  child: Movido(repinta: _x, opacidade: () => _x.valor.clamp(0, 1), child: const ColoredBox(color: Color(0x57181b2c))),
                ),
              ),
              Center(
                child: _Voo(
                  x: _x,
                  de: _de,
                  area: l.biggest,
                  cor: corPostit(n.cor),
                  copia: _de == null ? null : BilheteRapido(n, loja: loja),
                  pe: _pe(),
                  papel: _papel,
                  largura: w,
                  maximo: maxH,
                  child: EditorNotas(
                    editor: _doc.editor,
                    rola: _rola,
                    foco: _foco,
                    estilo: const EstiloNota.rapida(),
                    alca: false,
                    aoSair: fecha,
                    construtor: (_, e) => CustomScrollView(
                      controller: _rola,
                      shrinkWrap: true,
                      slivers: [
                        const SliverToBoxAdapter(child: SizedBox(height: 26)),
                        FilasDoEditor(e),
                        SliverToBoxAdapter(
                          child: ListenableBuilder(
                            listenable: e.ed,
                            builder: (_, _) {
                              // Depois de uma lista ou imagem sobra uma linha para continuar escrevendo.
                              final u = e.ed.blocos.length - 1;
                              if (e.ed.blocos[u].t == Tb.p) return const SizedBox(height: 14);
                              return GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  e.ed.insereEm(u + 1, Bloco(Tb.p));
                                  e.foco.requestFocus();
                                },
                                child: const SizedBox(height: 66),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );

  Widget _pe() => Padding(
    padding: const EdgeInsets.fromLTRB(22, 12, 14, 14),
    child: Row(
      spacing: 6,
      children: [
        Expanded(
          child: EscolheCor(
            cores: coresPostit,
            atual: n.cor,
            lado: 23,
            aoEscolher: (k) {
              loja.muda(widget.id, {'cor': k});
              _foco.requestFocus();
            },
          ),
        ),
        Redondo('Apagar', IconesNotas.lixo, (_) {
          _some();
          widget.dono.apaga(widget.id);
        }, tamanho: 19),
        BotaoNota('Abrir como nota', _abreComoNota, icone: IconesNotas.amplia),
      ],
    ),
  );
}

/// O papel entre a fileira e o meio da tela. Um número só desenha tudo.
class _Voo extends StatefulWidget {
  const _Voo({required this.x, required this.de, required this.area, required this.cor, required this.copia, required this.pe, required this.papel, required this.largura, required this.maximo, required this.child});
  final Mola x;
  final Rect? de;
  final Size area;
  final Color cor;
  final Widget? copia;
  final Widget pe, child;
  final GlobalKey papel;
  final double largura, maximo;
  @override
  State<_Voo> createState() => _VooState();
}

class _VooState extends State<_Voo> {
  Rect _aqui(Size s) => (Offset((widget.area.width - s.width) / 2, (widget.area.height - s.height) / 2)) & s;

  @override
  Widget build(BuildContext context) {
    final x = widget.x, de = widget.de;
    double u() => x.valor;
    const s0 = 14.5 / 18;
    return Movido(
      repinta: x,
      opacidade: de != null ? null : () => u().clamp(0, 1),
      transforma: de == null
          ? null
          : (s) {
              if (u() == 1) return null;
              final p = Offset.lerp(de.topLeft - _aqui(s).topLeft, Offset.zero, u())!;
              return Matrix4.translationValues(p.dx, p.dy, 0);
            },
      child: SizedBox(
        width: widget.largura,
        child: CustomPaint(
          painter: _Sombra(x, de),
          child: Movido(
            repinta: x,
            recorte: (s) => de == null || u() == 1
                ? RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(26))
                : RRect.fromLTRBR(0, 0, entre(de.width, s.width, u()), entre(de.height, s.height, u()), Radius.circular(entre(18, 26, u()).clamp(0, 40))),
            child: AnimatedContainer(
              key: widget.papel,
              duration: Duration(milliseconds: calmo(context) ? 0 : 250),
              color: widget.cor,
              constraints: BoxConstraints(maxHeight: widget.maximo),
              child: Stack(
                children: [
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 170),
                          child: Movido(
                            repinta: x,
                            opacidade: de == null ? null : () => faixa(u(), .1, .4),
                            transforma: de == null
                                ? null
                                : (_) => u() == 1
                                      ? null
                                      : (Matrix4.translationValues((16 - 28 * s0) * (1 - u()), (15 - 26 * s0) * (1 - u()), 0)..scaleByDouble(entre(s0, 1, u()), entre(s0, 1, u()), 1, 1)),
                            child: widget.child,
                          ),
                        ),
                      ),
                      Movido(repinta: x, opacidade: de == null ? null : () => faixa(u(), .45, 1), child: widget.pe),
                    ],
                  ),
                  if (widget.copia != null)
                    Positioned(
                      left: 0,
                      top: 0,
                      width: de!.width,
                      height: de.height,
                      child: IgnorePointer(child: ExcludeSemantics(child: Movido(repinta: x, opacidade: () => 1 - faixa(u(), .08, .3), child: widget.copia))),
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

class _Sombra extends CustomPainter {
  _Sombra(this.x, this.de) : super(repaint: x);
  final Mola x;
  final Rect? de;
  @override
  void paint(Canvas c, Size s) {
    final u = x.valor, d = de;
    final r = d == null || u == 1 ? RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(26)) : RRect.fromLTRBR(0, 0, entre(d.width, s.width, u), entre(d.height, s.height, u), const Radius.circular(26));
    final k = d == null ? 1.0 : faixa(u, .3, 1);
    if (k > 0) pintaSombraFora(c, r, [BoxShadow(color: Color.fromRGBO(20, 24, 50, .32 * k), offset: const Offset(0, 30), blurRadius: 70)]);
  }

  @override
  bool shouldRepaint(_Sombra o) => o.de != de;
}

