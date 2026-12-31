import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../movimento/pecas/base.dart';
import '../movimento/transicao.dart';
import 'campo.dart';
import 'cores.dart';
import 'dica.dart';
import 'interacao.dart';
import 'superficie.dart';
import 'tipo.dart';
import 'tracos.dart';

class ResultadoBusca {
  const ResultadoBusca({
    required this.titulo,
    required this.sub,
    required this.aoEscolher,
    this.capa,
  });
  final String titulo;
  final String sub;

  /// 32 px de largura.
  final Widget? capa;

  /// Recebe onde a capa está (coordenadas da janela), para o voo até a ficha.
  final void Function(Rect? capa) aoEscolher;
}

/// Lupa que abre em campo de busca (`ENT.busca`): setas escolhem, Enter abre,
/// Esc fecha; vazio e sem foco, fecha sozinho. Precisa de um [Overlay] acima.
class CampoBusca extends StatefulWidget {
  const CampoBusca({
    super.key,
    required this.rotulo,
    required this.resultados,
    this.aoMudar,
    this.aberta = 260,
  });

  /// Ex.: 'Buscar no Entretenimento'.
  final String rotulo;
  final List<ResultadoBusca> Function(String) resultados;
  final ValueChanged<String>? aoMudar;

  /// Largura aberta.
  final double aberta;

  @override
  State<CampoBusca> createState() => _CampoBuscaState();
}

class _CampoBuscaState extends State<CampoBusca> with TickerProviderStateMixin {
  // 0: largura, 1: fundo de campo, 2: opacidade do texto, 3: ponteiro,
  // 4: lista de resultados.
  late final TransicoesCss _t = TransicoesCss(this, [
    Transicao(duracao: 300),
    Transicao(duracao: 200, curva: curvaEase),
    Transicao(duracao: 200, curva: curvaEase),
    Transicao(duracao: 200, curva: curvaEase),
    Transicao(duracao: 220),
  ]);
  final _texto = TextEditingController();
  late final _foco = FocusNode(onKeyEvent: _tecla);
  final _portal = OverlayPortalController();
  final _elo = LayerLink();
  final _capas = <int, BuildContext>{};
  List<ResultadoBusca> _lista = const [];
  int _k = 0;
  bool _on = false;

  bool get _seco => calmo(context) || !TickerMode.valuesOf(context).enabled;
  String get _pergunta => _texto.text.trim();

  @override
  void initState() {
    super.initState();
    _foco.addListener(_focoMudou);
  }

  void _anda(bool on) {
    final v = on ? 1.0 : 0.0;
    for (var i = 0; i < 3; i++) {
      _t.vai(i, v, seco: _seco);
    }
  }

  void _abre() {
    if (!_on) {
      setState(() => _on = true);
      _anda(true);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _on) _foco.requestFocus();
    });
  }

  void fecha() {
    if (!_on) return;
    setState(() {
      _on = false;
      _texto.clear();
      _lista = const [];
      if (_portal.isShowing) _portal.hide();
    });
    _anda(false);
    _foco.unfocus();
    widget.aoMudar?.call('');
  }

  void _focoMudou() {
    if (_foco.hasFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_foco.hasFocus && _texto.text.isEmpty) fecha();
    });
  }

  void _mudou(String _) {
    final q = _pergunta;
    setState(() {
      _lista = q.isEmpty ? const [] : widget.resultados(q).take(6).toList();
      _k = 0;
      _capas.clear();
      if (q.isEmpty) {
        if (_portal.isShowing) _portal.hide();
      } else if (!_portal.isShowing) {
        _portal.show();
        _t.troca(4, 1, duracao: 220, de: 0, seco: _seco);
      }
    });
    widget.aoMudar?.call(q);
  }

  KeyEventResult _tecla(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.escape) {
      fecha();
    } else if (e.logicalKey == LogicalKeyboardKey.arrowDown ||
        e.logicalKey == LogicalKeyboardKey.arrowUp) {
      if (_lista.isEmpty) return KeyEventResult.ignored;
      final d = e.logicalKey == LogicalKeyboardKey.arrowDown ? 1 : -1;
      setState(() => _k = (_k + d).clamp(0, _lista.length - 1));
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _escolhe(int i) {
    if (i < 0 || i >= _lista.length) return;
    final onde = _capas[i];
    final box = onde != null && onde.mounted ? onde.findRenderObject() : null;
    _lista[i].aoEscolher(
      box is RenderBox && box.hasSize
          ? MatrixUtils.transformRect(
              box.getTransformTo(null),
              Offset.zero & box.size,
            )
          : null,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) fecha();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!TickerMode.valuesOf(context).enabled && _on) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) fecha();
      });
    }
  }

  @override
  void dispose() {
    _t.dispose();
    _texto.dispose();
    _foco.dispose();
    super.dispose();
  }

  Widget _botao(
    String rotulo,
    Path traco,
    double tamanho,
    Color cor,
    VoidCallback aoTocar,
  ) => Clicavel(
    rotulo: rotulo,
    aoTocar: aoTocar,
    escala: 1,
    construtor: (_, _) => SizedBox.square(
      dimension: 36,
      child: Center(
        child: IconTheme.merge(
          data: IconThemeData(color: cor),
          child: Traco(traco, tamanho: tamanho),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final campo = TextFieldTapRegion(
      child: MouseRegion(
        onEnter: (_) => _t.vai(3, 1, seco: _seco),
        onExit: (_) => _t.vai(3, 0, seco: _seco),
        child: CustomPaint(
          painter: _FundoBusca(_t),
          child: CustomMultiChildLayout(
            delegate: _Larguras(_t, widget.aberta),
            children: [
              LayoutId(
                id: 'lupa',
                child: Dica(
                  'Buscar',
                  child: _botao(
                    'Buscar',
                    Tracos.lupa,
                    20,
                    Cores.tinta,
                    _abre,
                  ),
                ),
              ),
              LayoutId(
                id: 'texto',
                child: ExcludeFocus(
                  excluding: !_on,
                  child: ExcludeSemantics(
                    excluding: !_on,
                    child: IgnorePointer(
                      ignoring: !_on,
                      child: Movido(
                        repinta: _t,
                        opacidade: () => _t[2],
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: CampoTexto(
                            rotulo: widget.rotulo,
                            controller: _texto,
                            focusNode: _foco,
                            dica: 'Buscar',
                            aoMudar: _mudou,
                            aoEnviar: (_) {
                              _escolhe(_k);
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              LayoutId(
                id: 'x',
                child: ExcludeFocus(
                  excluding: !_on,
                  child: ExcludeSemantics(
                    excluding: !_on,
                    child: IgnorePointer(
                      ignoring: !_on,
                      child: Movido(
                        repinta: _t,
                        opacidade: () => _t[2],
                        child: _botao(
                          'Fechar busca',
                          Tracos.x,
                          16,
                          Cores.apagado,
                          fecha,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return CompositedTransformTarget(
      link: _elo,
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: _resultados,
        child: campo,
      ),
    );
  }

  Widget _resultados(BuildContext context) => Positioned(
    left: 0,
    top: 0,
    child: CompositedTransformFollower(
      link: _elo,
      showWhenUnlinked: false,
      targetAnchor: Alignment.bottomRight,
      followerAnchor: Alignment.topRight,
      offset: const Offset(0, 8),
      child: TextFieldTapRegion(
        child: Semantics(
          explicitChildNodes: true,
          label: 'Resultados',
          child: Vidro(
            repinta: _t,
            opacidade: () => _t[4],
            transforma: (s) {
              final v = _t[4];
              return v == 1
                  ? null
                  : matrizCss(
                      dy: -6 * (1 - v),
                      sx: .94 + .06 * v,
                      centro: Offset(s.width, 0),
                    );
            },
            child: SizedBox(
              width: 300,
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_lista.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 12,
                        ),
                        child: Text(
                          'Nada encontrado',
                          style: figtree(14, cor: Cores.apagado),
                        ),
                      ),
                    for (var i = 0; i < _lista.length; i++) _linha(i),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _linha(int i) {
    final r = _lista[i];
    return Clicavel(
      rotulo: '${r.titulo}, ${r.sub}',
      raio: 14,
      escala: 1,
      escolhido: i == _k,
      aoTocar: () => _escolhe(i),
      construtor: (_, c) => CustomPaint(
        painter: _FundoLinha(c, i == _k),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Row(
            spacing: 12,
            children: [
              if (r.capa != null)
                Builder(
                  builder: (context) {
                    _capas[i] = context;
                    return SizedBox(
                      width: 32,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(5),
                          boxShadow: [
                            sombraCss(2, 5, .2, const Color(0xff141828)),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(5),
                          child: r.capa,
                        ),
                      ),
                    );
                  },
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      r.titulo,
                      style: figtree(14, peso: 600, altura: 1.25),
                    ),
                    // no design a segunda linha herda a altura do texto de 14
                    Text(
                      r.sub,
                      style: figtree(12, cor: Cores.apagado, altura: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 36 px fechada, [aberta] px aberta; o layout acompanha a transição.
class _Larguras extends MultiChildLayoutDelegate {
  _Larguras(this.t, this.aberta) : super(relayout: t);
  final TransicoesCss t;
  final double aberta;

  double get largura => 36 + (aberta - 36) * t[0];

  @override
  Size getSize(BoxConstraints constraints) =>
      constraints.constrain(Size(largura, 36));

  @override
  void performLayout(Size size) {
    layoutChild('lupa', const BoxConstraints.tightFor(width: 36, height: 36));
    positionChild('lupa', Offset.zero);
    final meio = (size.width - 72).clamp(0.0, double.infinity);
    layoutChild('texto', BoxConstraints.tightFor(width: meio, height: 36));
    positionChild('texto', const Offset(36, 0));
    layoutChild('x', const BoxConstraints.tightFor(width: 36, height: 36));
    positionChild('x', Offset(size.width - 36, 0));
  }

  @override
  bool shouldRelayout(_Larguras old) => old.aberta != aberta;
}

class _FundoBusca extends CustomPainter {
  _FundoBusca(this.t) : super(repaint: t);
  final TransicoesCss t;

  @override
  void paint(Canvas canvas, Size size) {
    final caixa = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.height / 2),
    );
    final on = t[1];
    pintaSombraFora(canvas, caixa, [sombraCss(2, 8, .1)], on);
    canvas.drawRRect(
      caixa,
      Paint()
        ..color = Color.lerp(
          Color.fromRGBO(22, 24, 29, .06 * t[3]),
          const Color.fromRGBO(255, 255, 255, .72),
          on,
        )!,
    );
    if (on > 0) {
      canvas.drawRRect(
        caixa.deflate(.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = Color.fromRGBO(255, 255, 255, on),
      );
    }
  }

  @override
  bool shouldRepaint(_FundoBusca old) => false;
}

class _FundoLinha extends CustomPainter {
  _FundoLinha(this.c, this.escolhida) : super(repaint: c.muda);
  final Clique c;
  final bool escolhida;

  @override
  void paint(Canvas canvas, Size size) {
    final a = escolhida ? 1.0 : c.sobre;
    if (a <= 0) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(14)),
      Paint()..color = Color.fromRGBO(22, 24, 29, .06 * a),
    );
  }

  @override
  bool shouldRepaint(_FundoLinha old) => old.escolhida != escolhida;
}
