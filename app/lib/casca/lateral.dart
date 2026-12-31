import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../comum/cores.dart';
import '../comum/icones.dart';
import '../movimento/transicao.dart';
import 'controle.dart';
import 'css.dart';
import 'secao.dart';
import 'toque.dart';
import 'troca.dart';

/// Quanto a barra lateral está recolhida. As peças daqui leem isto para
/// acompanhar o movimento sem reconstruir a coluna.
class Recolhe extends InheritedWidget {
  const Recolhe({
    super.key,
    required this.largura,
    required this.rotulos,
    required this.blocos,
    required super.child,
  });

  /// 0 aberta, 1 recolhida: larguras e recuos.
  final ValueListenable<double> largura;

  /// Opacidade dos nomes ao lado dos ícones.
  final ValueListenable<double> rotulos;

  /// Opacidade do que some inteiro.
  final ValueListenable<double> blocos;

  static Recolhe de(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<Recolhe>()!;

  @override
  bool updateShouldNotify(Recolhe v) => v.largura != largura;
}

const _brilho = Color.fromRGBO(255, 255, 255, .34);
const _clara = Color.fromRGBO(255, 255, 255, .72);

/// A pílula branca que corre entre itens da barra.
class _PilulaLado extends StatefulWidget {
  const _PilulaLado({required this.y, this.pula = false});
  final double y;
  final bool pula;
  @override
  State<_PilulaLado> createState() => _PilulaLadoState();
}

class _PilulaLadoState extends State<_PilulaLado>
    with SingleTickerProviderStateMixin {
  late final _y = ValorCss(this, widget.y);

  @override
  void didUpdateWidget(_PilulaLado v) {
    super.didUpdateWidget(v);
    _y.vai(
      widget.y,
      ms: 340,
      curva: curvaQuica,
      pula: widget.pula || semMovimento(context),
    );
  }

  @override
  void dispose() {
    _y.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _y,
    builder: (_, filho) =>
        Transform.translate(offset: Offset(0, _y.value), child: filho),
    child: const RepaintBoundary(
      child: SizedBox(
        height: 36,
        width: double.infinity,
        child: CustomPaint(painter: PintorCaixa(raio: 12, fundo: _clara)),
      ),
    ),
  );
}

/// Ícone e nome de uma linha da barra; o nome some quando ela recolhe.
class _Miolo extends StatelessWidget {
  const _Miolo({
    required this.icone,
    required this.nome,
    this.recuo = 12,
    this.sobra = 10,
  });
  final DadoIcone icone;
  final String nome;
  final double recuo;

  /// Espaço reservado depois do nome.
  final double sobra;

  @override
  Widget build(BuildContext context) {
    final r = Recolhe.de(context);
    return SizedBox(
      height: 36,
      child: ClipRect(
        child: AnimatedBuilder(
          animation: r.largura,
          builder: (_, filhos) {
            final p = mistura(recuo, 9, r.largura.value);
            return Stack(
              children: [
                Positioned(left: p, top: 7, child: Icone(icone, tamanho: 22)),
                Positioned(
                  left: p + 32,
                  right: mistura(12, 9, r.largura.value) + sobra,
                  top: 9,
                  child: filhos!,
                ),
              ],
            );
          },
          child: FadeListenable(
            opacidade: r.rotulos,
            child: Linha(nome, tamanho: 15),
          ),
        ),
      ),
    );
  }
}

/// `FadeTransition` para um [ValueListenable] qualquer.
class FadeListenable extends StatelessWidget {
  const FadeListenable({
    super.key,
    required this.opacidade,
    required this.child,
  });
  final ValueListenable<double> opacidade;
  final Widget child;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: opacidade,
    child: child,
    builder: (_, filho) =>
        Opacity(opacity: opacidade.value.clamp(0, 1), child: filho),
  );
}

/// Os itens das seções, com a pílula atrás do atual.
class ItensSecoes extends StatelessWidget {
  const ItensSecoes({super.key, required this.controle});
  final ControleCasca controle;

  @override
  Widget build(BuildContext context) {
    final secoes = controle.secoes;
    final atual = secoes.indexOf(controle.secao);
    return SizedBox(
      height: secoes.length * 38 - 2,
      child: Stack(
        children: [
          // Em Lixeira e Ajustes nenhuma das quatro está acesa.
          if (atual >= 0)
            _PilulaLado(y: atual * 38.0, pula: controle.porAba),
          for (final (i, s) in secoes.indexed)
            Positioned(
              left: 0,
              right: 0,
              top: i * 38,
              child: BotaoCasca(
                rotulo: s.nome,
                sobre: const Color(0x00000000),
                afunda: 1,
                dica: controle.recolhida,
                marcado: s == controle.secao,
                aoPousar: () => controle.prepara(s),
                aoTocar: () => controle.tocaItem(s),
                filho: (_, _) =>
                    _Miolo(icone: s.icone, nome: s.nome, sobra: 20),
              ),
            ),
        ],
      ),
    );
  }
}

/// Um item de [ListaLateral].
@immutable
class ItemLista {
  const ItemLista({
    required this.id,
    required this.nome,
    required this.icone,
    required this.aoTocar,
    this.sub = false,
    this.aoPousar,
  });
  final Object id;
  final String nome;
  final DadoIcone icone;
  final VoidCallback aoTocar;
  final VoidCallback? aoPousar;

  /// Recuado, debaixo de outro.
  final bool sub;
}

/// Lista de filtros da seção (Estante, Livros, Mangás...), com risco antes de
/// cada grupo e a pílula que corre. Entra em escada quando a seção chega.
class ListaLateral extends StatefulWidget {
  const ListaLateral({
    super.key,
    required this.grupos,
    required this.ativo,
    this.rodape,
  });
  final List<List<ItemLista>> grupos;
  final Object? ativo;
  final Widget? rodape;
  @override
  State<ListaLateral> createState() => _ListaLateralState();
}

class _ListaLateralState extends State<ListaLateral>
    with SingleTickerProviderStateMixin {
  late final _tempo = LinhaTempo(this);
  bool _entrou = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_entrou) return;
    _entrou = true;
    if (!chegaPronta(context)) _tempo.toca(480);
  }

  @override
  void dispose() {
    _tempo.dispose();
    super.dispose();
  }

  Widget _sobe(int filho, Widget child) => AnimatedBuilder(
    animation: _tempo,
    child: child,
    builder: (_, c) {
      final v = trecho(
        _tempo.value,
        260,
        atraso: filho <= 12 ? 60 + (filho - 2) * 14 : 0,
        curva: curvaPadrao,
      );
      return Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, 12 * (1 - v)), child: c),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    double? onde;
    var y = 0.0;
    var filho = 1;
    final linhas = <Widget>[];
    for (final g in widget.grupos) {
      linhas.add(const RiscoLateral());
      y += 17;
      filho++;
      for (final it in g) {
        filho++;
        if (it.id == widget.ativo) onde = y;
        linhas.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: _sobe(
              filho,
              _BotaoLista(it, marcado: it.id == widget.ativo),
            ),
          ),
        );
        y += 38;
      }
    }
    return Stack(
      children: [
        if (onde != null)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: AnimatedBuilder(
              animation: _tempo,
              child: _PilulaLado(y: onde),
              builder: (_, c) => Opacity(
                opacity: trecho(
                  _tempo.value,
                  240,
                  atraso: 60,
                  curva: Curves.easeOut,
                ),
                child: c,
              ),
            ),
          ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...linhas,
            if (widget.rodape case final r?) BlocoLateral(child: r),
          ],
        ),
      ],
    );
  }
}

class _BotaoLista extends StatelessWidget {
  const _BotaoLista(this.item, {required this.marcado});
  final ItemLista item;
  final bool marcado;
  @override
  Widget build(BuildContext context) => BotaoCasca(
    rotulo: item.nome,
    sobre: marcado ? const Color(0x00000000) : _brilho,
    msSobre: 200,
    afunda: .98,
    dica: true,
    marcado: marcado,
    aoPousar: item.aoPousar,
    aoTocar: item.aoTocar,
    filho: (_, _) => _Miolo(
      icone: item.icone,
      nome: item.nome,
      recuo: item.sub ? 26 : 12,
      sobra: 0,
    ),
  );
}

/// O risco entre grupos: 15 de altura, mais os 2 do espaço seguinte.
class RiscoLateral extends StatelessWidget {
  const RiscoLateral({super.key});
  @override
  Widget build(BuildContext context) {
    final r = Recolhe.de(context);
    return AnimatedBuilder(
      animation: r.largura,
      builder: (_, _) => Container(
        height: 1,
        margin: EdgeInsets.fromLTRB(
          mistura(12, 8, r.largura.value),
          7,
          mistura(12, 8, r.largura.value),
          9,
        ),
        color: Cores.linha,
      ),
    );
  }
}

/// O que some inteiro quando a barra recolhe (Fixados, Recentes, Em andamento).
/// Mantém a largura de aberta para nada quebrar linha no caminho.
class BlocoLateral extends StatelessWidget {
  const BlocoLateral({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final r = Recolhe.de(context);
    return AnimatedBuilder(
      animation: r.blocos,
      child: OverflowBox(
        fit: OverflowBoxFit.deferToChild,
        alignment: Alignment.topLeft,
        minWidth: 208,
        maxWidth: 208,
        child: child,
      ),
      builder: (_, filho) {
        final o = r.blocos.value.clamp(0.0, 1.0);
        return ExcludeSemantics(
          excluding: o == 0,
          child: ExcludeFocus(
            excluding: o == 0,
            child: IgnorePointer(
              ignoring: o < 1,
              child: Opacity(opacity: o, child: filho),
            ),
          ),
        );
      },
    );
  }
}

class TituloLateral extends StatelessWidget {
  const TituloLateral(this.texto, {super.key});
  final String texto;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 16, 12, 4),
    child: Semantics(
      header: true,
      child: Linha(texto, tamanho: 13, peso: 600, cor: Cores.apagado),
    ),
  );
}

/// Um atalho da barra (fixado, recente), com um detalhe à direita.
class AtalhoLateral extends StatelessWidget {
  const AtalhoLateral({
    super.key,
    required this.icone,
    required this.nome,
    required this.aoTocar,
    this.detalhe,
  });
  final DadoIcone icone;
  final String nome;
  final String? detalhe;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) => BotaoCasca(
    rotulo: detalhe == null ? nome : '$nome, $detalhe',
    sobre: _brilho,
    msSobre: 0,
    afunda: 1,
    aoTocar: aoTocar,
    filho: (_, _) => SizedBox(
      height: 36,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          spacing: 10,
          children: [
            Icone(icone, tamanho: 22),
            Expanded(
              child: Linha(nome, tamanho: 15, corta: TextOverflow.ellipsis),
            ),
            Linha(detalhe ?? '', tamanho: 12, cor: Cores.apagado),
          ],
        ),
      ),
    ),
  );
}

/// `true` quando o que a seção põe na barra deve nascer já no lugar: a pessoa
/// pediu menos movimento ou veio de outra aba.
bool chegaPronta(BuildContext c) =>
    semMovimento(c) ||
    (c.getInheritedWidgetOfExactType<_Chegada>()?.pronta ?? false);

class _Chegada extends InheritedWidget {
  const _Chegada({required this.pronta, required super.child});
  final bool pronta;
  @override
  bool updateShouldNotify(_Chegada v) => false;
}

/// A coluna das seções com o que a seção à vista põe embaixo.
class NavLateral extends StatelessWidget {
  const NavLateral({super.key, required this.controle, required this.tempo});
  final ControleCasca controle;

  /// O da troca em curso.
  final LinhaTempo tempo;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    label: 'Principal',
    child: ScrollConfiguration(
      behavior: const _SemBarra(),
      child: CustomScrollView(
        primary: false,
        slivers: [
          SliverToBoxAdapter(child: ItensSecoes(controle: controle)),
          // Uma por aba: a árvore de notas e o mês pequeno também são só dela.
          _DaSecao(
            key: ValueKey(controle.chave(controle.secao)),
            secao: controle.secao,
            tempo: controle.porAba && controle.secao.alta ? tempo : null,
          ),
        ],
      ),
    ),
  );
}

class _DaSecao extends StatelessWidget {
  const _DaSecao({super.key, required this.secao, this.tempo});
  final Secao secao;
  final LinhaTempo? tempo;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: secao,
    builder: (context, _) {
      final dela = secao.lateral(context);
      if (dela == null) return const SliverToBoxAdapter();
      final t = tempo;
      final l = _Chegada(
        pronta: t != null,
        child: AnimatedBuilder(
          animation: t ?? kAlwaysCompleteAnimation,
          child: dela,
          builder: (_, c) => Opacity(
            opacity: t != null && t.anda ? Troca.aparece(t.value) : 1,
            child: c,
          ),
        ),
      );
      return secao.lateralRola
          ? SliverFillRemaining(
              child: Padding(padding: const EdgeInsets.only(top: 2), child: l),
            )
          : SliverPadding(
              padding: const EdgeInsets.only(top: 2),
              sliver: SliverToBoxAdapter(child: l),
            );
    },
  );
}

class _SemBarra extends ScrollBehavior {
  const _SemBarra();
  @override
  Widget buildScrollbar(BuildContext c, Widget child, ScrollableDetails d) =>
      child;
  @override
  Widget buildOverscrollIndicator(
    BuildContext c,
    Widget child,
    ScrollableDetails d,
  ) => child;
  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const ClampingScrollPhysics();
}
