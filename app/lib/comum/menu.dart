import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../movimento/pecas/base.dart';
import '../movimento/transicao.dart';
import 'cores.dart';
import 'interacao.dart';
import 'superficie.dart';
import 'tipo.dart';
import 'tracos.dart';

/// Atrasos (ms) da cascata do `.md`: entram de cima para baixo, saem ao
/// contrário.
(double, double) cascataMenu(int i) => (i * 30.0, i < 8 ? (7 - i) * 12.0 : 0);

/// Menu de vidro preso a um botão (`.md`): abre em cascata, sai ao contrário,
/// fecha com Esc ou clique fora e devolve o foco. Precisa de um [Overlay] acima.
class MenuAncorado extends StatefulWidget {
  const MenuAncorado({
    super.key,
    required this.rotulo,
    required this.ancora,
    required this.itens,
    this.monta,
    this.largura,
    this.larguraMinima = 170,
    this.padding = const EdgeInsets.all(6),
    this.raio = 20,
    this.cor = Cores.menu,
    this.aDireita = false,
    this.distancia = 8,
    this.atrasos = cascataMenu,
    this.aoMudar,
  });

  /// Nome do menu para leitor de tela.
  final String rotulo;

  /// O botão; `alterna` abre e fecha.
  final Widget Function(BuildContext, bool aberto, VoidCallback alterna)
  ancora;

  /// Um widget por linha; cada um entra na sua vez.
  final List<Widget> Function(BuildContext) itens;

  /// Arruma os itens (grade, títulos). Sem isso, coluna.
  final Widget Function(List<Widget>)? monta;
  final double? largura;
  final double larguraMinima;
  final EdgeInsets padding;
  final double raio;
  final Color cor;

  /// Alinha pela direita do botão.
  final bool aDireita;
  final double distancia;

  /// (atraso de entrada, atraso de saída) do item.
  final (double, double) Function(int) atrasos;
  final ValueChanged<bool>? aoMudar;

  @override
  State<MenuAncorado> createState() => MenuAncoradoState();
}

class MenuAncoradoState extends State<MenuAncorado>
    with TickerProviderStateMixin {
  final _portal = OverlayPortalController();
  final _elo = LayerLink();
  final _escopo = FocusScopeNode(debugLabel: 'menu');
  // 0: opacidade do painel, 1: escala; depois um por item.
  late final TransicoesCss _t = TransicoesCss(this, [
    Transicao(duracao: 220),
    Transicao(duracao: 220, valor: .7),
  ], aoParar: _parou);
  bool _aberto = false;
  FocusNode? _antes;

  bool get aberto => _aberto;

  bool get _seco =>
      calmo(context) || !TickerMode.valuesOf(context).enabled;

  void alterna() => _aberto ? fecha() : abre();

  void abre() {
    if (_aberto) return;
    _antes = FocusManager.instance.primaryFocus;
    final novo = !_portal.isShowing;
    setState(() {
      _aberto = true;
      _portal.show();
    });
    final seco = _seco;
    _t
      ..troca(0, 1, duracao: 220, de: novo ? 0 : null, seco: seco)
      ..troca(1, 1, duracao: 220, de: novo ? .7 : null, seco: seco);
    for (var i = 2; i < _t.quantas; i++) {
      _entra(i - 2, seco, novo ? 0 : null);
    }
    widget.aoMudar?.call(true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_aberto) return;
      _escopo.requestFocus();
      _escopo.nextFocus();
    });
  }

  void _entra(int i, bool seco, double? de) => _t.troca(
    i + 2,
    1,
    duracao: 260,
    atraso: widget.atrasos(i).$1,
    de: de,
    seco: seco,
  );

  /// Fecha com a saída em cascata; [devolve] volta o foco para onde estava.
  void fecha({bool devolve = false}) {
    if (!_aberto) return;
    setState(() => _aberto = false);
    final seco = _seco;
    _t
      ..troca(0, 0, duracao: 160, atraso: 60, curva: curvaSaida, seco: seco)
      ..troca(1, .8, duracao: 160, atraso: 60, curva: curvaSaida, seco: seco);
    for (var i = 2; i < _t.quantas; i++) {
      _t.troca(
        i,
        0,
        duracao: 140,
        atraso: widget.atrasos(i - 2).$2,
        curva: curvaSaida,
        seco: seco,
      );
    }
    if (devolve && _antes?.context != null) _antes!.requestFocus();
    widget.aoMudar?.call(false);
    if (seco) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _parou());
    }
  }

  void _parou() {
    if (mounted && !_aberto && _portal.isShowing) setState(_portal.hide);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!TickerMode.valuesOf(context).enabled && _portal.isShowing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        fecha();
        _parou();
      });
    }
  }

  @override
  void dispose() {
    _t.dispose();
    _escopo.dispose();
    super.dispose();
  }

  Widget _painel(BuildContext context) {
    final itens = widget.itens(context);
    final de = _t.quantas - 2;
    _t.mede(itens.length + 2, (_) => Transicao(duracao: 260));
    for (var i = de; i < itens.length; i++) {
      if (_aberto) _entra(i, _seco, 0);
    }
    final animados = [
      for (final (i, item) in itens.indexed)
        Movido(
          repinta: _t,
          opacidade: () => _t[i + 2],
          transforma: (s) {
            final v = _t[i + 2];
            return v == 1
                ? null
                : matrizCss(
                    dy: (1 - v) * -10,
                    sx: .9 + .1 * v,
                    centro: s.center(Offset.zero),
                  );
          },
          child: item,
        ),
    ];
    Widget corpo =
        widget.monta?.call(animados) ??
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: animados,
        );
    corpo = widget.largura != null
        ? SizedBox(width: widget.largura, child: _rola(corpo))
        : ConstrainedBox(
            constraints: BoxConstraints(minWidth: widget.larguraMinima),
            child: IntrinsicWidth(child: _rola(corpo)),
          );
    final origem = widget.aDireita;
    return Positioned(
      left: 0,
      top: 0,
      child: CompositedTransformFollower(
        link: _elo,
        showWhenUnlinked: false,
        targetAnchor: origem ? Alignment.bottomRight : Alignment.bottomLeft,
        followerAnchor: origem ? Alignment.topRight : Alignment.topLeft,
        offset: Offset(0, widget.distancia),
        child: TapRegion(
          groupId: this,
          child: FocusScope(
            node: _escopo,
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.escape): () =>
                    fecha(devolve: true),
                const SingleActivator(LogicalKeyboardKey.arrowDown):
                    _escopo.nextFocus,
                const SingleActivator(LogicalKeyboardKey.arrowUp):
                    _escopo.previousFocus,
              },
              child: IgnorePointer(
                ignoring: !_aberto,
                child: Semantics(
                  scopesRoute: true,
                  explicitChildNodes: true,
                  namesRoute: true,
                  label: widget.rotulo,
                  child: _EscopoMenu(
                    this,
                    Vidro(
                      raio: widget.raio,
                      cor: widget.cor,
                      repinta: _t,
                      opacidade: () => _t[0],
                      transforma: (s) => _t[1] == 1
                          ? null
                          : matrizCss(
                              sx: _t[1],
                              centro: Offset(origem ? s.width - 20 : 20, 0),
                            ),
                      child: Padding(padding: widget.padding, child: corpo),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _rola(Widget filho) => ConstrainedBox(
    constraints: const BoxConstraints(maxHeight: 440),
    child: SingleChildScrollView(child: filho),
  );

  @override
  Widget build(BuildContext context) => TapRegion(
    groupId: this,
    onTapOutside: _aberto ? (_) => fecha() : null,
    child: CompositedTransformTarget(
      link: _elo,
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: _painel,
        child: widget.ancora(context, _aberto, alterna),
      ),
    ),
  );
}

class _EscopoMenu extends InheritedWidget {
  const _EscopoMenu(this.menu, Widget child) : super(child: child);
  final MenuAncoradoState menu;
  @override
  bool updateShouldNotify(_EscopoMenu old) => old.menu != menu;
}

/// Uma linha de menu (`.nt-mn button`; com [compacto], a dos menus da barra).
/// Escolher fecha o menu e depois chama [aoTocar].
class ItemMenu extends StatelessWidget {
  const ItemMenu(
    this.texto, {
    super.key,
    required this.aoTocar,
    this.icone,
    this.marcado,
    this.perigo = false,
    this.compacto = false,
  });

  final String texto;
  final VoidCallback? aoTocar;
  final Widget? icone;

  /// Não nulo: item de escolha (o marcado ganha peso ou o visto).
  final bool? marcado;
  final bool perigo;
  final bool compacto;

  @override
  Widget build(BuildContext context) {
    final menu = context
        .dependOnInheritedWidgetOfExactType<_EscopoMenu>()
        ?.menu;
    final cor = perigo ? Cores.perigoTexto : Cores.tinta;
    final visto = !compacto && (marcado ?? false);
    return Clicavel(
      rotulo: texto,
      raio: 12,
      escala: 1,
      anel: false,
      marcado: marcado,
      aoTocar: aoTocar == null
          ? null
          : () {
              menu?.fecha(devolve: true);
              aoTocar!();
            },
      construtor: (context, c) => Opacity(
        opacity: aoTocar == null ? .4 : 1,
        child: CustomPaint(
          painter: _FundoItem(c, c.foco),
          child: SizedBox(
            height: compacto ? 36 : 38,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: compacto ? 10 : 12),
              child: IconTheme.merge(
                data: IconThemeData(color: cor, size: 18),
                child: Row(
                  spacing: 11,
                  children: [
                    ?icone,
                    Flexible(
                      child: Text(
                        texto,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: compacto
                            ? figtree(
                                13,
                                peso: (marcado ?? false) ? 700 : 500,
                                cor: cor,
                              )
                            : figtree(14.5, peso: 500, cor: cor),
                      ),
                    ),
                    if (visto) ...[
                      const Spacer(),
                      const Traco(Tracos.certo, tamanho: 17, grossura: 2.3),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FundoItem extends CustomPainter {
  _FundoItem(this.c, this.foco) : super(repaint: c.muda);
  final Clique c;
  final bool foco;

  @override
  void paint(Canvas canvas, Size size) {
    final a = foco ? .07 : .08 * c.sobre;
    if (a <= 0) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12)),
      Paint()..color = Color.fromRGBO(22, 24, 29, a),
    );
  }

  @override
  bool shouldRepaint(_FundoItem old) => old.foco != foco;
}

/// O risco entre grupos de itens.
class SeparadorMenu extends StatelessWidget {
  const SeparadorMenu({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    child: SizedBox(
      height: 1,
      child: ColoredBox(color: Color.fromRGBO(22, 24, 29, .09)),
    ),
  );
}
