import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../comum/cores.dart';
import '../comum/efeitos.dart';
import '../comum/icones.dart';

import '../movimento/transicao.dart';
import 'css.dart';
import 'secao.dart';
import 'toque.dart';

/// O vidro dos menus e do painel do servidor: `blur(24px) saturate(1.5)`.
///
/// [opacidade] vai dentro do próprio desfoque: um `Opacity` por fora faria o
/// filtro olhar para uma camada vazia e o vidro piscaria sem desfoque.
class Vidro extends StatelessWidget {
  const Vidro({
    super.key,
    required this.raio,
    required this.fundo,
    required this.child,
    this.opacidade = 1,
  });
  final double raio;
  final Color fundo;
  final double opacidade;
  final Widget child;

  static ui.ImageFilter filtro(double o) {
    const s = 1.5;
    const r = .213, g = .715, b = .072;
    return ui.ImageFilter.compose(
      // Cor por dentro: por cima do desfoque ela vira quadrados de 8 px no Impeller.
      outer: ui.ImageFilter.blur(
        sigmaX: 24,
        sigmaY: 24,
        tileMode: TileMode.mirror,
      ),
      inner: ColorFilter.matrix([
        r + (1 - r) * s, g - g * s, b - b * s, 0, 0, //
        r - r * s, g + (1 - g) * s, b - b * s, 0, 0, //
        r - r * s, g - g * s, b + (1 - b) * s, 0, 0, //
        0, 0, 0, o, 0,
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final o = opacidade.clamp(0.0, 1.0);
    Color com(Color c) => c.withValues(alpha: c.a * o);
    final leves = Efeitos.saoLeves(context);
    final miolo = ColoredBox(
      color: com(leves ? Efeitos.semVidro(fundo) : fundo),
      child: Opacity(
        opacity: o,
        alwaysIncludeSemantics: true,
        child: child,
      ),
    );
    return CustomPaint(
      foregroundPainter: PintorCaixa(
        raio: raio,
        fio: com(const Color.fromRGBO(255, 255, 255, .9)),
        sombra: com(const Color.fromRGBO(30, 34, 50, .12)),
        desfoque: 24,
        desce: 8,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(raio),
        child: leves ? miolo : BackdropFilter(filter: filtro(o), child: miolo),
      ),
    );
  }
}

/// Qual menu da moldura está aberto. Um por vez.
class ControleMenu extends ChangeNotifier {
  Object? _aberto;
  bool _saindo = false;
  Rect _ancora = Rect.zero;

  Object? get aberto => _aberto;
  bool get saindo => _saindo;
  Rect get ancora => _ancora;
  bool abertoEm(Object quem) => _aberto == quem && !_saindo;

  void alterna(Object quem, Rect ancora) {
    if (_aberto == quem) {
      fecha();
      return;
    }
    _aberto = quem;
    _ancora = ancora;
    _saindo = false;
    notifyListeners();
  }

  /// Sai com a animação de volta.
  void fecha() {
    if (_aberto == null || _saindo) return;
    _saindo = true;
    notifyListeners();
  }

  /// Some na hora: a escolha já levou a pessoa a outro lugar.
  void some() {
    if (_aberto == null) return;
    _aberto = null;
    _saindo = false;
    notifyListeners();
  }
}

/// Um item do menu com o instante em que entra e o em que sai.
typedef PecaMenu = ({Widget filho, double entra, double sai});

/// O corpo de um menu: cresce do canto, as peças entram em cascata e saem na
/// ordem inversa.
class MenuCascata extends StatefulWidget {
  const MenuCascata({
    super.key,
    required this.rotulo,
    required this.controle,
    required this.fundo,
    required this.raio,
    required this.monta,
  });
  final String rotulo;
  final ControleMenu controle;
  final Color fundo;
  final double raio;

  /// Recebe a função que embrulha cada peça na cascata.
  final Widget Function(Widget Function(PecaMenu) entra) monta;

  @override
  State<MenuCascata> createState() => _MenuCascataState();
}

class _MenuCascataState extends State<MenuCascata>
    with SingleTickerProviderStateMixin {
  late final _tempo = LinhaTempo(this);
  final _foco = FocusScopeNode(debugLabel: 'menu');
  bool _saindo = false;
  FocusNode? _antes;

  @override
  void initState() {
    super.initState();
    _antes = FocusManager.instance.primaryFocus;
    widget.controle.addListener(_ouve);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _foco.requestFocus();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_tempo.anda && !_saindo && !_comecou) {
      _comecou = true;
      if (!semMovimento(context)) _tempo.toca(480);
    }
  }

  bool _comecou = false;

  void _ouve() {
    if (!widget.controle.saindo || _saindo) return;
    setState(() => _saindo = true);
    if (semMovimento(context)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _acaba());
    } else {
      _tempo.toca(330, fim: _acaba);
    }
  }

  void _acaba() {
    if (mounted && widget.controle.saindo) widget.controle.some();
  }

  @override
  void dispose() {
    widget.controle.removeListener(_ouve);
    if (_foco.hasFocus) _antes?.requestFocus();
    _foco.dispose();
    _tempo.dispose();
    super.dispose();
  }

  Widget _peca(PecaMenu p) => AnimatedBuilder(
    animation: _tempo,
    child: p.filho,
    builder: (_, filho) {
      final t = _tempo.value;
      final v = _saindo
          ? 1 - trecho(t, 140, atraso: p.sai, curva: curvaSaida)
          : trecho(t, 260, atraso: p.entra, curva: curvaPadrao);
      return Opacity(
        opacity: v,
        alwaysIncludeSemantics: true,
        child: Transform(
          alignment: Alignment.center,
          transform: Matrix4.translationValues(0, -10 * (1 - v), 0)
            ..scaleByDouble(.9 + .1 * v, .9 + .1 * v, 1, 1),
          child: filho,
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) => TapRegion(
    groupId: ControleMenu,
    onTapOutside: (_) => widget.controle.fecha(),
    child: FocusScope(
      node: _foco,
      onKeyEvent: (_, e) {
        if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.escape) {
          widget.controle.fecha();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Semantics(
        role: .menu,
        explicitChildNodes: true,
        label: widget.rotulo,
        child: IgnorePointer(
          ignoring: _saindo,
          child: AnimatedBuilder(
            animation: _tempo,
            child: widget.monta(_peca),
            builder: (_, filho) {
              final t = _tempo.value;
              final v = _saindo
                  ? 1 - trecho(t, 160, atraso: 60, curva: curvaSaida)
                  : trecho(t, 220, curva: curvaPadrao);
              final e = _saindo ? .8 + .2 * v : .7 + .3 * v;
              return Transform(
                origin: const Offset(20, 0),
                transform: Matrix4.diagonal3Values(e, e, 1),
                child: Vidro(
                  raio: widget.raio,
                  fundo: widget.fundo,
                  opacidade: v,
                  child: filho!,
                ),
              );
            },
          ),
        ),
      ),
    ),
  );
}

/// Menu de escolha única dos comandos (Classificar, Filtrar).
class MenuOpcoes extends StatelessWidget {
  const MenuOpcoes({
    super.key,
    required this.rotulo,
    required this.opcoes,
    required this.controle,
  });
  final String rotulo;
  final List<Opcao> opcoes;
  final ControleMenu controle;

  @override
  Widget build(BuildContext context) => MenuCascata(
    rotulo: rotulo,
    controle: controle,
    fundo: const Color.fromRGBO(255, 255, 255, .72),
    raio: 20,
    monta: (entra) => ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 184),
      child: IntrinsicWidth(
        child: Padding(
          padding: const EdgeInsets.all(7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, o) in opcoes.indexed)
                entra((
                  entra: i < 8 ? 30.0 * i : 0,
                  sai: i < 8 ? 84.0 - 12 * i : 0,
                  filho: SizedBox(
                    height: 36,
                    child: BotaoCasca(
                      rotulo: o.rotulo,
                      marcado: o.marcada,
                      papelMenu: true,
                      aoTocar: () {
                        controle.some();
                        o.aoTocar();
                      },
                      filho: (_, _) => Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Linha(
                            o.rotulo,
                            tamanho: 13,
                            peso: o.marcada ? 700 : 500,
                          ),
                        ),
                      ),
                    ),
                  ),
                )),
            ],
          ),
        ),
      ),
    ),
  );
}

/// O menu Novo: um grupo por seção, três botões por linha.
class MenuNovo extends StatelessWidget {
  const MenuNovo({super.key, required this.secoes, required this.controle});
  final List<Secao> secoes;
  final ControleMenu controle;

  // Cada linha entra 25 ms depois da anterior. Como no design, a conta para na
  // quarta linha e a quinta entra com a primeira.
  static const _entra = [0.0, 25.0, 50.0, 75.0];
  static const _sai = [42.0, 28.0, 14.0, 0.0];

  @override
  Widget build(BuildContext context) {
    final grupos = [
      for (final s in secoes)
        if (s.acoesNovo.isNotEmpty) s,
    ]..sort((a, b) => a.lugarNoNovo.compareTo(b.lugarNoNovo));
    var linha = 0;
    return MenuCascata(
      rotulo: 'Adicionar',
      controle: controle,
      fundo: const Color.fromRGBO(255, 255, 255, .86),
      raio: 24,
      monta: (entra) {
        linha = 0;
        return SizedBox(
          width: 300,
          child: SingleChildScrollView(
            primary: false,
            padding: const EdgeInsets.all(11),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 4,
              children: [
                for (final (i, s) in grupos.indexed) ...[
                  if (i > 0)
                    Container(
                      height: 1,
                      margin: const EdgeInsets.fromLTRB(4, 6, 4, 4),
                      color: const Color.fromRGBO(22, 24, 29, .1),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(6, 4, 6, 2),
                    child: Linha(
                      s.nome,
                      tamanho: 13,
                      peso: 600,
                      cor: Cores.apagado,
                    ),
                  ),
                  for (var k = 0; k < s.acoesNovo.length; k += 3)
                    _linha(
                      entra,
                      s.acoesNovo.skip(k).take(3).toList(),
                      linha++,
                    ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _linha(
    Widget Function(PecaMenu) entra,
    List<AcaoNovo> acoes,
    int linha,
  ) => Row(
    spacing: 4,
    children: [
      for (var c = 0; c < 3; c++)
        Expanded(
          child: c >= acoes.length
              ? const SizedBox()
              : entra((
                  entra: linha < 4 ? _entra[linha] : 0,
                  sai: linha < 4 ? _sai[linha] : 0,
                  filho: _BotaoNovo(acoes[c], controle),
                )),
        ),
    ],
  );
}

class _BotaoNovo extends StatelessWidget {
  const _BotaoNovo(this.acao, this.controle);
  final AcaoNovo acao;
  final ControleMenu controle;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 76,
    child: BotaoCasca(
      rotulo: acao.rotulo,
      raio: 14,
      papelMenu: true,
      aoTocar: () {
        final b = context.findRenderObject()! as RenderBox;
        final de = b.localToGlobal(Offset.zero) & b.size;
        controle.fecha();
        acao.aoTocar(de);
      },
      filho: (_, sobre) => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 7,
        children: [
          _Pula(sobre: sobre, child: Icone(acao.icone, tamanho: 26)),
          Linha(acao.rotulo, tamanho: 13, peso: 600),
        ],
      ),
    ),
  );
}

/// O ícone que dá um pulinho sob o ponteiro.
class _Pula extends StatefulWidget {
  const _Pula({required this.sobre, required this.child});
  final bool sobre;
  final Widget child;
  @override
  State<_Pula> createState() => _PulaState();
}

class _PulaState extends State<_Pula> with SingleTickerProviderStateMixin {
  late final _v = ValorCss(this, 0);
  @override
  void didUpdateWidget(_Pula v) {
    super.didUpdateWidget(v);
    _v.vai(
      widget.sobre ? 1 : 0,
      ms: 280,
      curva: const Cubic(.25, 1.4, .4, 1),
      pula: semMovimento(context),
    );
  }

  @override
  void dispose() {
    _v.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _v,
    child: widget.child,
    builder: (_, filho) => Transform(
      alignment: Alignment.center,
      transform: Matrix4.translationValues(0, -3 * _v.value, 0)
        ..scaleByDouble(1 + .08 * _v.value, 1 + .08 * _v.value, 1, 1),
      child: filho,
    ),
  );
}
