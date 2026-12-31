import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../casca/casca.dart' show Aba;
import '../../comum/cores.dart';
import '../../comum/dica.dart';
import '../../comum/interacao.dart';
import '../../comum/tipo.dart';
import '../../movimento/pecas/pecas.dart';
import '../../nucleo/nucleo.dart';
import '../arquivos/item_arquivo.dart' show FundoItem;
import '../arquivos/textos.dart' show hora, itens, tamanho;
import 'arte.dart';
import 'quadro.dart';
import 'secao.dart';
import 'textos.dart';
import 'vazia.dart';

class PaginaLixeira extends StatefulWidget {
  const PaginaLixeira({super.key, required this.secao, required this.aba});
  final SecaoLixeira secao;
  final Aba aba;

  @override
  State<PaginaLixeira> createState() => _PaginaState();
}

class _PaginaState extends State<PaginaLixeira> {
  late final _q = widget.secao.quadroDe(widget.aba);
  late final _rolagem = ScrollController(initialScrollOffset: _q.rolagem, keepScrollOffset: false);
  final _foco = FocusNode(debugLabel: 'lixeira');

  @override
  void initState() {
    super.initState();
    widget.secao.telas[widget.aba] = context;
    _q.mostra = _mostra;
    _rolagem.addListener(() => _q.rolagem = _rolagem.offset);
    if (!widget.secao.loja.pronta) unawaited(widget.secao.loja.carrega());
  }

  @override
  void dispose() {
    if (widget.secao.telas[widget.aba] == context) widget.secao.telas.remove(widget.aba);
    if (_q.mostra == _mostra) _q.mostra = null;
    _rolagem.dispose();
    _foco.dispose();
    super.dispose();
  }

  void _mostra(double de, double ate) {
    if (!_rolagem.hasClients) return;
    final p = _rolagem.position, h = p.viewportDimension;
    final y = de - 12 < p.pixels
        ? de - 12
        : ate + 12 > p.pixels + h
        ? ate + 12 - h
        : p.pixels;
    final alvo = y.clamp(0.0, p.maxScrollExtent);
    if (alvo != p.pixels) p.jumpTo(alvo);
  }

  static bool get _ctrl => HardwareKeyboard.instance.isControlPressed;
  static bool get _shift => HardwareKeyboard.instance.isShiftPressed;

  void _toca(int k) {
    _foco.requestFocus();
    _q.escolhe(k, soma: _ctrl, ate: _shift);
  }

  void _tocaFora() {
    _foco.requestFocus();
    if (!_ctrl && !_shift) _q.selecao.limpa();
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _foco,
    autofocus: true,
    child: Stack(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTap: _tocaFora,
                child: ListenableBuilder(listenable: _q, builder: (context, _) => _meio()),
              ),
            ),
            _Resumo(_q),
          ],
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 60,
          child: ValueListenableBuilder(
            valueListenable: _q.aviso,
            builder: (context, a, _) => a == null
                ? const SizedBox.shrink()
                : Center(
                    child: _Pilula(
                      key: ObjectKey(a),
                      aviso: a,
                      aoDesfazer: () => unawaited(widget.secao.desfaz()),
                    ),
                  ),
          ),
        ),
      ],
    ),
  );

  Widget _meio() {
    final loja = widget.secao.loja;
    if (loja.pronta && loja.itens.isEmpty) return const Vazia();
    if (loja.pronta && _q.itens.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 66),
        child: Text('Nada encontrado com esse nome.', textAlign: TextAlign.center, style: figtree(14, cor: Cores.apagado)),
      );
    }
    _q.alturaVista = MediaQuery.sizeOf(context).height;
    final dias = _q.dias;
    return CustomScrollView(
      controller: _rolagem,
      slivers: [
        const SliverToBoxAdapter(child: SizedBox(height: Medidas.topo)),
        for (final (n, d) in dias.indexed) ...[
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: Medidas.lado),
            sliver: SliverToBoxAdapter(child: _Titulo(d.nome)),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: Medidas.lado),
            sliver: SliverFixedExtentList(
              itemExtent: Medidas.linha,
              delegate: SliverChildBuilderDelegate(
                (context, k) => _Linha(
                  key: ValueKey(_q.itens[d.de + k].id),
                  nucleo: loja.nucleo,
                  quadro: _q,
                  indice: d.de + k,
                  item: _q.itens[d.de + k],
                  dias: loja.faltam(_q.itens[d.de + k]),
                  aoTocar: _toca,
                ),
                childCount: d.quantos,
                addAutomaticKeepAlives: false,
              ),
            ),
          ),
          if (n < dias.length - 1) const SliverToBoxAdapter(child: SizedBox(height: Medidas.entreDias)),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: Medidas.fim)),
      ],
    );
  }
}

class _Titulo extends StatelessWidget {
  const _Titulo(this.texto);
  final String texto;
  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        height: 26,
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Color.fromRGBO(22, 24, 29, .08))),
        ),
        child: Text(texto, style: figtree(14, peso: 700, cor: Cores.apagado, altura: 17 / 14)),
      ),
    ),
  );
}

/// Uma linha: nome, de onde saiu, hora e tamanho. Os dias que faltam vêm na
/// dica.
class _Linha extends StatelessWidget {
  const _Linha({
    super.key,
    required this.nucleo,
    required this.quadro,
    required this.indice,
    required this.item,
    required this.dias,
    required this.aoTocar,
  });
  final Nucleo nucleo;
  final QuadroLixeira quadro;
  final int indice, dias;
  final ItemLixeira item;
  final ValueChanged<int> aoTocar;

  static final _claro = figtree(13, cor: Cores.apagado), _nome = figtree(13, peso: 500), _forte = figtree(13, peso: 700);

  @override
  Widget build(BuildContext context) {
    final quando = hora(item.apagadoEm.toLocal()), ocupa = tamanho(item.tamanho), lugar = onde(item);
    Text texto(String t, TextStyle e, [TextAlign? a]) =>
        Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: a, style: e);
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Dica(
        some(dias),
        child: ListenableBuilder(
          listenable: quadro.selecao,
          builder: (context, _) {
            final s = quadro.selecao, escolhido = s.tem(item.id);
            return Semantics(
              button: true,
              selected: escolhido,
              label: '${item.nome}, $lugar, $quando, $ocupa. ${some(dias)}',
              excludeSemantics: true,
              onTap: () => aoTocar(indice),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTap: () => aoTocar(indice),
                child: FundoItem(
                  escolhido: escolhido,
                  raio: 12,
                  passa: true,
                  cursor: s.teclado && s.cursor == indice,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Row(
                      spacing: 10,
                      children: [
                        Expanded(
                          flex: 24,
                          child: Row(
                            spacing: 12,
                            children: [
                              IconeLixeira(nucleo: nucleo, item: item),
                              Expanded(child: texto(item.nome, escolhido ? _forte : _nome)),
                            ],
                          ),
                        ),
                        Expanded(flex: 12, child: texto(lugar, _claro)),
                        Expanded(flex: 10, child: texto(quando, _claro)),
                        SizedBox(width: 72, child: texto(ocupa, _claro, TextAlign.right)),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// A linha de baixo: quantos há, ou o que está escolhido.
class _Resumo extends StatelessWidget {
  const _Resumo(this.quadro);
  final QuadroLixeira quadro;

  String _texto() {
    if (!quadro.loja.pronta) return quadro.loja.erro;
    final s = quadro.escolhidos;
    if (s.isNotEmpty) {
      final conta = s.length == 1 ? '1 item selecionado' : '${s.length} itens selecionados';
      return '$conta · ${tamanho(s.fold(0, (a, i) => a + i.tamanho))}';
    }
    final n = quadro.itens.length;
    return n == 0 ? '' : '${itens(n)} · ${tamanho(quadro.bytes)}';
  }

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: Color.fromRGBO(22, 24, 29, .08))),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(28, 5, 28, 4),
      child: SizedBox(
        height: 44,
        child: Align(
          alignment: Alignment.centerLeft,
          child: ListenableBuilder(
            listenable: Listenable.merge([quadro, quadro.selecao]),
            builder: (context, _) => Semantics(
              liveRegion: true,
              child: Text(_texto(), maxLines: 1, overflow: TextOverflow.ellipsis, style: figtree(12, cor: Cores.apagado)),
            ),
          ),
        ),
      ),
    ),
  );
}

/// O recado escuro que sobe (`.sobe`: 16 px em 300 ms).
class _Pilula extends StatelessWidget {
  const _Pilula({super.key, required this.aviso, required this.aoDesfazer});
  final Aviso aviso;
  final VoidCallback aoDesfazer;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: calmo(context) ? 1 : 0, end: 1),
    duration: const Duration(milliseconds: 300),
    curve: curvaPadrao,
    builder: (_, v, c) => Opacity(
      opacity: v,
      child: Transform.translate(offset: Offset(0, 16 * (1 - v)), child: c),
    ),
    child: Semantics(
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: Cores.tinta,
          borderRadius: BorderRadius.all(Radius.circular(24)),
          boxShadow: [BoxShadow(color: Color.fromRGBO(20, 24, 50, .3), offset: Offset(0, 14), blurRadius: 30)],
        ),
        child: SizedBox(
          height: 48,
          child: Padding(
            padding: EdgeInsets.only(left: 20, right: aviso.desfaz.isEmpty ? 20 : 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 16,
              children: [
                Flexible(
                  child: Text(
                    aviso.texto,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: figtree(14, peso: 500, cor: const Color(0xffffffff)),
                  ),
                ),
                if (aviso.desfaz.isNotEmpty)
                  Clicavel(
                    rotulo: 'Desfazer',
                    aoTocar: aoDesfazer,
                    escala: 1,
                    construtor: (_, _) => DecoratedBox(
                      decoration: const BoxDecoration(
                        color: Color.fromRGBO(255, 255, 255, .16),
                        borderRadius: BorderRadius.all(Radius.circular(17)),
                      ),
                      child: SizedBox(
                        height: 34,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 15),
                          child: Center(
                            widthFactor: 1,
                            child: Text('Desfazer', style: figtree(14, peso: 600, cor: const Color(0xffffffff))),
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
