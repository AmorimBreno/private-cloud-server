import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../comum/cores.dart';
import '../comum/icones.dart';
import '../comum/tipo.dart';
import 'controle.dart';
import 'css.dart';
import 'desenho.dart';
import 'janela.dart';
import 'menu.dart';
import 'secao.dart';
import 'toque.dart';
import 'trilha.dart';

/// A linha das abas, com os botões da janela. Arrastar qualquer lugar dela
/// leva a janela junto; dois cliques maximizam.
class LinhaAbas extends StatelessWidget {
  const LinhaAbas({
    super.key,
    required this.controle,
    required this.janela,
    required this.barraCheia,
  });
  final ControleCasca controle;
  final Janela janela;

  /// Opacidade da parte cheia do ícone da barra lateral.
  final ValorCss barraCheia;

  @override
  Widget build(BuildContext context) => _Arrasta(
    janela: janela,
    child: SizedBox(
      height: 40,
      child: Row(
        children: [
          _Quadrado(
            rotulo: controle.recolhida
                ? 'Abrir barra lateral'
                : 'Recolher barra lateral',
            aberto: !controle.recolhida,
            aoTocar: controle.recolhe,
            child: Stack(
              children: [
                const Icone(IconesCasca.barra, tamanho: 21),
                AnimatedBuilder(
                  animation: barraCheia,
                  child: const Icone(IconesCasca.barraCheia, tamanho: 21),
                  builder: (_, c) =>
                      Opacity(opacity: barraCheia.value, child: c),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          _Quadrado(
            rotulo: 'Nova aba',
            aoTocar: controle.novaAba,
            child: const Icone(Icones.mais, tamanho: 21, traco: 1.7),
          ),
          for (final a in controle.abas) ...[
            const SizedBox(width: 6),
            Expanded(child: _BotaoAba(controle, a, key: ValueKey(a.numero))),
          ],
          const SizedBox(width: 8),
          ListenableBuilder(
            listenable: janela,
            builder: (_, _) => Row(
              spacing: 2,
              children: [
                _daJanela('Minimizar', Icones.minimizar, janela.minimiza),
                janela.maximizada
                    ? _daJanela(
                        'Restaurar',
                        IconesCasca.restaurar,
                        janela.alterna,
                      )
                    : _daJanela(
                        'Maximizar',
                        IconesCasca.maximizar,
                        janela.alterna,
                      ),
                _daJanela('Fechar', Icones.fechar2, janela.fecha, fecha: true),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  static Widget _daJanela(
    String rotulo,
    DadoIcone icone,
    VoidCallback f, {
    bool fecha = false,
  }) => SizedBox(
    width: 46,
    height: 36,
    child: BotaoCasca(
      rotulo: rotulo,
      dica: true,
      sobre: fecha ? const Color(0xffc93b32) : const Color(0x1416181d),
      aoTocar: f,
      filho: (_, sobre) => Center(
        child: Icone(
          icone,
          tamanho: 18,
          traco: 1.6,
          cor: fecha && sobre ? const Color(0xffffffff) : Cores.tinta,
        ),
      ),
    ),
  );
}

class _Quadrado extends StatelessWidget {
  const _Quadrado({
    required this.rotulo,
    required this.child,
    required this.aoTocar,
    this.aberto,
    this.lado = 40,
  });
  final String rotulo;
  final Widget child;
  final VoidCallback aoTocar;
  final bool? aberto;
  final double lado;
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: lado,
    child: BotaoCasca(
      rotulo: rotulo,
      dica: true,
      aberto: aberto,
      aoTocar: aoTocar,
      filho: (_, _) => Center(child: child),
    ),
  );
}

class _BotaoAba extends StatelessWidget {
  const _BotaoAba(this.controle, this.aba, {super.key});
  final ControleCasca controle;
  final Aba aba;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: aba,
    builder: (_, _) => ListenableBuilder(listenable: aba.secao, builder: _botao),
  );

  Widget _botao(BuildContext context, Widget? _) {
      final atual = aba == controle.aba;
      final emOutra = aba.secao != controle.secoes.first;
      final titulo = emOutra
          ? aba.secao.titulo(aba)
          : aba.lugar.isEmpty
          ? 'Início'
          : aba.lugar.last.nome;
      final cor = atual ? Cores.tinta : Cores.apagado;
      final fundo = Color.fromRGBO(255, 255, 255, atual ? .45 : .18);
      return SizedBox(
        height: 40,
        child: Stack(
          fit: StackFit.expand,
          children: [
            BotaoCasca(
              rotulo: titulo,
              marcado: atual,
              repouso: fundo,
              sobre: fundo,
              afunda: 1,
              aoTocar: () => controle.escolheAba(aba),
              filho: (_, _) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 40),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 9,
                  children: [
                    if (controle.extras.contains(aba.secao))
                      Opacity(
                        opacity: atual ? 1 : .6,
                        child: Icone(aba.secao.icone, tamanho: 20),
                      )
                    else if (!emOutra)
                      Icone(
                        aba.lugar.isEmpty
                            ? IconesCasca.casa
                            : IconesCasca.pasta,
                        tamanho: 20,
                        traco: 1.7,
                        cor: cor,
                      ),
                    Flexible(
                      child: Linha(
                        titulo,
                        tamanho: 15,
                        peso: 600,
                        cor: cor,
                        corta: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (controle.abas.length > 1)
              Positioned(
                right: 5,
                top: 5,
                width: 30,
                height: 30,
                child: BotaoCasca(
                  rotulo: 'Fechar aba $titulo',
                  aoTocar: () => controle.fechaAba(aba),
                  filho: (_, _) => const Center(
                    child: Icone(
                      IconesCasca.xis,
                      tamanho: 18,
                      cor: Cores.apagado,
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
  }
}

/// Arraste e clique duplo da barra, sem atrasar o clique simples das abas.
class _Arrasta extends StatefulWidget {
  const _Arrasta({required this.janela, required this.child});
  final Janela janela;
  final Widget child;
  @override
  State<_Arrasta> createState() => _ArrastaState();
}

class _ArrastaState extends State<_Arrasta> {
  Offset? _onde;
  Duration _quando = Duration.zero;

  // Só o que não é botão conta; as abas contam, porque ocupam a barra toda.
  bool _vale(Offset p) {
    final w = context.size!.width;
    return p.dx > 92 && p.dx < w - 150;
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (e) {
      if (!_vale(e.localPosition)) return;
      final o = _onde;
      if (o != null &&
          e.timeStamp - _quando < const Duration(milliseconds: 400) &&
          (e.localPosition - o).distance < 6) {
        _onde = null;
        widget.janela.alterna();
        return;
      }
      _onde = e.localPosition;
      _quando = e.timeStamp;
    },
    child: GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanStart: (d) {
        if (_vale(d.localPosition)) {
          _onde = null;
          widget.janela.arrasta();
        }
      },
      child: widget.child,
    ),
  );
}

/// Voltar, avançar, caminho e busca.
class LinhaCaminho extends StatefulWidget {
  const LinhaCaminho({super.key, required this.controle, required this.secao});
  final ControleCasca controle;
  final Secao secao;
  @override
  State<LinhaCaminho> createState() => _LinhaCaminhoState();
}

class _LinhaCaminhoState extends State<LinhaCaminho>
    with SingleTickerProviderStateMixin {
  late final _abre = LinhaTempo(this);
  final _foco = FocusNode(debugLabel: 'busca');
  final _texto = TextEditingController();
  bool _buscando = false;
  Object? _lugar;

  @override
  void initState() {
    super.initState();
    _lugar = widget.controle.aba;
    widget.controle.addListener(_confere);
  }

  // Mudou de pasta ou de aba: a busca recomeça vazia, como no design.
  void _confere() {
    final c = widget.controle;
    final l = (c.aba, c.aba.lugar);
    if (l == _lugar) return;
    _lugar = l;
    if (_texto.text.isNotEmpty) {
      _texto.clear();
      widget.secao.busca?.texto.value = '';
    }
  }

  void _alterna() {
    setState(() => _buscando = !_buscando);
    _texto.clear();
    widget.secao.busca?.texto.value = '';
    if (_buscando) {
      if (!semMovimento(context)) _abre.toca(220);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _foco.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    widget.controle.removeListener(_confere);
    final b = widget.secao.busca;
    if (b != null && b.texto.value.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => b.texto.value = '');
    }
    _abre.dispose();
    _foco.dispose();
    _texto.dispose();
    super.dispose();
  }

  Widget _seta(String rotulo, DadoIcone icone, bool pode, VoidCallback f) =>
      SizedBox(
        width: 32,
        height: 36,
        child: Opacity(
          opacity: pode ? 1 : .3,
          child: BotaoCasca(
            rotulo: rotulo,
            sobre: const Color(0x00000000),
            afunda: 1,
            aoTocar: pode ? f : null,
            filho: (_, _) =>
                Center(child: Icone(icone, tamanho: 22, traco: 1.9)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final c = widget.controle, busca = widget.secao.busca;
    return SizedBox(
      height: 36,
      child: LayoutBuilder(
        builder: (context, cx) => Row(
          children: [
            _seta('Voltar', Icones.esquerda, c.podeVoltar, c.voltar),
            const SizedBox(width: 4),
            _seta('Avançar', Icones.direita, c.podeAvancar, c.avancar),
            const SizedBox(width: 12),
            Expanded(
              child: Semantics(
                container: true,
                explicitChildNodes: true,
                label: 'Caminho',
                child: widget.secao == c.secoes.first
                    ? Trilha(
                        caminho: c.destino,
                        serie: c.aba.numero,
                        aoTocar: (i) => c.vai(c.destino.take(i).toList()),
                      )
                    : Row(
                        spacing: 8,
                        children: [
                          Icone(widget.secao.icone, tamanho: 21),
                          Linha(widget.secao.nome, tamanho: 16, peso: 700),
                        ],
                      ),
              ),
            ),
            if (busca != null) ...[
              const SizedBox(width: 12),
              if (_buscando)
                AnimatedBuilder(
                  animation: _abre,
                  child: _campo(busca),
                  builder: (_, filho) {
                    final v = trecho(_abre.value, 220, curva: Curves.easeOut);
                    final w = (cx.maxWidth - 200).clamp(36.0, 340.0);
                    return Opacity(
                      opacity: v,
                      child: SizedBox(width: mistura(36, w, v), child: filho),
                    );
                  },
                )
              else
                _Quadrado(
                  rotulo: 'Buscar',
                  lado: 36,
                  aberto: false,
                  aoTocar: _alterna,
                  child: const Icone(Icones.busca, tamanho: 21),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _campo(Busca busca) => CustomPaint(
    painter: const PintorCaixa(
      raio: 18,
      fundo: Color.fromRGBO(255, 255, 255, .62),
      fio: Color.fromRGBO(255, 255, 255, .9),
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: OverflowBox(
        alignment: Alignment.centerLeft,
        minWidth: 110,
        maxWidth: 340,
        child: Padding(
          padding: const EdgeInsets.only(left: 15, right: 5),
          child: Row(
            children: [
              const Icone(Icones.busca, tamanho: 17, cor: Cores.apagado),
              const SizedBox(width: 8),
              Expanded(child: _entrada(busca)),
              const SizedBox(width: 8),
              SizedBox.square(
                dimension: 30,
                child: BotaoCasca(
                  rotulo: 'Fechar busca',
                  aoTocar: _alterna,
                  filho: (_, _) => const Center(
                    child: Icone(
                      IconesCasca.xis,
                      tamanho: 18,
                      cor: Cores.apagado,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _entrada(Busca busca) => CallbackShortcuts(
    bindings: {const SingleActivator(LogicalKeyboardKey.escape): _alterna},
    child: Semantics(
      label: busca.rotulo,
      textField: true,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          ValueListenableBuilder(
            valueListenable: _texto,
            builder: (_, v, _) => ExcludeSemantics(
              child: Linha(
                v.text.isEmpty ? 'Buscar' : '',
                tamanho: 14,
                cor: const Color(0xff757575),
              ),
            ),
          ),
          EditableText(
            controller: _texto,
            focusNode: _foco,
            style: figtree(14),
            cursorColor: Cores.tinta,
            backgroundCursorColor: Cores.apagado,
            selectionColor: const Color.fromRGBO(157, 127, 220, .3),
            onChanged: (t) => busca.texto.value = t,
          ),
        ],
      ),
    ),
  );
}

/// Largura do Novo pequeno: ícone, vão, palavra e recuos.
double larguraNovoPequeno() {
  final p = TextPainter(
    text: TextSpan(text: 'Novo', style: figtree(13, peso: 700)),
    textDirection: TextDirection.ltr,
  )..layout();
  final w = 9 + 17 + 6 + p.width + 12;
  p.dispose();
  return w;
}

/// Os comandos da seção. Começa depois do Novo, que é da moldura.
class LinhaComandos extends StatelessWidget {
  const LinhaComandos({
    super.key,
    required this.secao,
    required this.menu,
    required this.recuo,
  });
  final Secao secao;
  final ControleMenu menu;
  final double recuo;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([secao, menu]),
    builder: (context, _) => SizedBox(
      height: 36,
      child: Row(
        children: [
          SizedBox(width: recuo),
          Expanded(
            // Janela estreita: os comandos rolam em vez de estourar.
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.hardEdge,
              child: Row(
                children: [
                  for (final (i, g) in secao.comandos.indexed)
                    if (g.isNotEmpty) ...[
                      // Sem o Novo antes, o primeiro grupo não tem risco.
                      if (i > 0 || recuo > 0) const SizedBox(width: 2),
                      if (i > 0 || recuo > 0) Container(
                        width: 1,
                        height: 16,
                        margin: const EdgeInsets.symmetric(horizontal: 5),
                        color: const Color.fromRGBO(22, 24, 29, .14),
                      ),
                      for (final (j, c) in g.indexed) ...[
                        if (i > 0 || j > 0 || recuo > 0) const SizedBox(width: 2),
                        BotaoComando(c, menu),
                      ],
                    ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 16),
          for (final (i, c) in secao.comandosDireita.indexed) ...[
            if (i > 0) const SizedBox(width: 2),
            BotaoComando(c, menu),
          ],
        ],
      ),
    ),
  );
}

class BotaoComando extends StatelessWidget {
  const BotaoComando(this.comando, this.menu, {super.key});
  final Comando comando;
  final ControleMenu menu;

  @override
  Widget build(BuildContext context) {
    final c = comando;
    final cor = c.perigo ? const Color(0xffa5261e) : Cores.tinta;
    final aceso = c.aceso ?? false;
    final fundo = aceso
        ? const Color.fromRGBO(22, 24, 29, .12)
        : const Color(0x00000000);
    final texto = c.texto ?? c.rotulo;
    Widget b = SizedBox(
      height: 28,
      child: BotaoCasca(
        rotulo: c.rotulo,
        dica: texto != c.rotulo,
        raio: 14,
        repouso: fundo,
        sobre: c.aceso != null ? fundo : const Color(0x1416181d),
        afunda: c.aceso != null ? 1 : .96,
        marcado: c.aceso,
        aberto: c.opcoes == null ? null : menu.abertoEm(c.rotulo),
        aoTocar: !c.ligado
            ? null
            : c.opcoes == null
            ? c.aoTocar
            : () {
                final r = context.findRenderObject()! as RenderBox;
                menu.alterna(c.rotulo, r.localToGlobal(Offset.zero) & r.size);
              },
        filho: (_, _) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              Icone(c.icone, tamanho: 18, traco: 1.7, cor: cor),
              if (texto.isNotEmpty)
                Linha(texto, tamanho: 13, peso: 600, cor: cor),
            ],
          ),
        ),
      ),
    );
    if (c.opcoes != null) b = TapRegion(groupId: ControleMenu, child: b);
    return c.ligado ? b : Opacity(opacity: .38, child: b);
  }
}

/// O `+` que gira ao abrir o menu Novo.
class MaisGira extends StatefulWidget {
  const MaisGira({super.key, required this.aberto, required this.tamanho});
  final bool aberto;
  final double tamanho;
  @override
  State<MaisGira> createState() => _MaisGiraState();
}

class _MaisGiraState extends State<MaisGira>
    with SingleTickerProviderStateMixin {
  late final _v = ValorCss(this, widget.aberto ? 1 : 0);
  @override
  void didUpdateWidget(MaisGira v) {
    super.didUpdateWidget(v);
    _v.vai(
      widget.aberto ? 1 : 0,
      ms: 340,
      curva: const Cubic(.34, 1.56, .64, 1),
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
    child: Icone(
      Icones.mais,
      tamanho: widget.tamanho,
      traco: widget.tamanho > 18 ? 1.9 : 1.7,
    ),
    builder: (_, c) => Transform.rotate(angle: _v.value * 2.356194, child: c),
  );
}
