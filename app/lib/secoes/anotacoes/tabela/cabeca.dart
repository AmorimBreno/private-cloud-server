import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../comum/comum.dart';
import '../../../dados/anotacoes.dart';
import '../../../movimento/pecas/pecas.dart';
import '../icones_notas.dart';
import '../pecas.dart';
import 'bloco.dart';
import 'menus.dart';

/// Nome, vistas, filtro, ordem, colunas e Nova; embaixo, os filtros ligados.
class CabecaDaTabela extends StatefulWidget {
  const CabecaDaTabela({super.key, required this.tabela, required this.dono});
  final Tabela tabela;
  final TabelaNoTextoState dono;
  @override
  State<CabecaDaTabela> createState() => _CabecaDaTabelaState();
}

class _CabecaDaTabelaState extends State<CabecaDaTabela> {
  Tabela get t => widget.tabela;
  TabelaNoTextoState get d => widget.dono;
  late final _nome = TextEditingController(text: t.nome);
  late final _foco = FocusNode(onKeyEvent: _tecla);
  final _filtros = GlobalKey();

  KeyEventResult _tecla(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.escape) {
      d.escolheBloco();
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.enter) {
      final v = d.vistas;
      if (t.vista == VistaTabela.tabela && v.isNotEmpty) {
        d
          ..poeCelula(v.first.id, t.visiveis.first.id)
          ..foco.requestFocus();
      } else {
        _foco.unfocus();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void didUpdateWidget(CabecaDaTabela old) {
    super.didUpdateWidget(old);
    if (_nome.text != t.nome && !_foco.hasFocus) _nome.text = t.nome;
  }

  @override
  void dispose() {
    _nome.dispose();
    _foco.dispose();
    super.dispose();
  }

  void _vista(VistaTabela v) => d.loja.mudaTabela(t, guarda: false, (t) => t.vista = v);

  @override
  Widget build(BuildContext context) {
    final loja = d.loja;
    Widget redondo(String r, DadoIcone i, bool on, void Function(BuildContext) f) =>
        Redondo(r, i, f, lado: 34, tamanho: 18, cor: on ? const Color(0xff2f62b8) : const Color(0xff5f6470), fundo: on ? const Color(0x214f86de) : null, sobre: on ? const Color(0x214f86de) : null);
    return LayoutBuilder(
      builder: (context, l) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.only(left: t.vista == VistaTabela.tabela ? 12 : 2, bottom: 14),
            child: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 36,
                    child: Center(
                      child: CampoTexto(rotulo: 'Nome da tabela', dica: 'Tabela sem nome', controller: _nome, focusNode: _foco, estilo: figtree(21, peso: 500, altura: 1.3, espaco: -.014), aoMudar: (v) => loja.mudaTabela(t, guarda: false, avisa: false, (t) => t.nome = v)),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                DecoratedBox(
                  decoration: BoxDecoration(color: tinta(.05), borderRadius: BorderRadius.circular(99)),
                  child: Pilula(
                  ativo: t.vista,
                  cor: const Color(0xffffffff),
                  sombra: const [BoxShadow(color: Color(0x1f141828), offset: Offset(0, 1), blurRadius: 4)],
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    child: Row(
                      children: [
                        for (final (v, nome, i) in [(VistaTabela.tabela, 'Tabela', IconesNotas.vistaTabela), (VistaTabela.galeria, 'Galeria', IconesNotas.vistaGaleria), (VistaTabela.quadro, 'Quadro', IconesNotas.vistaQuadro)])
                          PilulaAlvo(
                            id: v,
                            child: Clicavel(
                              rotulo: nome,
                              ligado: t.vista == v,
                              escala: 1,
                              aoTocar: () => _vista(v),
                              construtor: (_, c) => Container(
                                height: 30,
                                padding: const EdgeInsets.only(left: 10, right: 13),
                                child: Row(
                                  spacing: 6,
                                  children: [
                                    Icone(i, tamanho: 17, cor: t.vista == v || c.apontado ? Cores.tinta : const Color(0xff5f6470)),
                                    if (l.maxWidth > 620) Text(nome, style: figtree(13.5, peso: 500, cor: t.vista == v || c.apontado ? Cores.tinta : const Color(0xff5f6470))),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                ),
                const SizedBox(width: 12),
                redondo('Filtrar', IconesNotas.filtrar, t.filtros.isNotEmpty, (c) {
                  final r = lugarDe(c);
                  abreMenu(context, r, [
                    for (final k in t.colunas)
                      if (k.tipo != TipoColuna.foto && k.tipo != TipoColuna.criada) Item(k.nome, () => novoFiltro(context, r, t, k), icone: IconesNotas.tipo(k.tipo)),
                  ]);
                }),
                const SizedBox(width: 4),
                redondo('Ordenar', IconesNotas.ordenar, t.ordem != null, (c) => abreMenu(context, lugarDe(c), [
                  for (final k in t.colunas)
                    if (k.tipo != TipoColuna.foto) Item(k.nome, () => loja.mudaTabela(t, (t) => t.ordem = Ordem(k.id, true)), icone: IconesNotas.tipo(k.tipo), on: t.ordem?.coluna == k.id ? true : null),
                ])),
                const SizedBox(width: 4),
                redondo('Colunas', IconesNotas.mais3, false, (c) => menuColunas(context, lugarDe(c), t, quadro: t.vista == VistaTabela.quadro, grupo: d.grupo, onde: d.ondeColuna)),
                const SizedBox(width: 12),
                BotaoNota('Nova', (_) => d.novaLinha(), escuro: true, altura: 34, lados: 16, peso: 500),
              ],
            ),
          ),
          if (t.filtros.isNotEmpty || t.ordem != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Wrap(
                key: _filtros,
                spacing: 7,
                runSpacing: 7,
                children: [
                  if (t.ordem case final o? when t.coluna(o.coluna) != null)
                    _chip('${t.coluna(o.coluna)!.nome}: inverter a ordem', t.coluna(o.coluna)!.nome, 'Tirar a ordem', icone: o.sobe ? IconesNotas.sobeSo : IconesNotas.desceSo, (_) => loja.mudaTabela(t, (t) => t.ordem = Ordem(o.coluna, !o.sobe)), () => loja.mudaTabela(t, (t) => t.ordem = null)),
                  for (final (i, f) in t.filtros.indexed)
                    if (t.coluna(f.coluna) case final c?)
                      _chip(filtroTexto(f, c), filtroTexto(f, c), 'Tirar o filtro', (r) => editaFiltro(context, r, t, i), () {
                        t.novas.clear();
                        loja.mudaTabela(t, (t) => t.filtros = [...t.filtros]..removeAt(i));
                      }),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _chip(String rotulo, String texto, String tira, void Function(Rect) f, VoidCallback aoTirar, {DadoIcone? icone}) {
    const cor = Color(0xff2b5aa8);
    return Container(
      height: 32,
      decoration: BoxDecoration(color: const Color(0x1c4f86de), borderRadius: BorderRadius.circular(99)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Builder(
            builder: (c) => Clicavel(
              rotulo: rotulo,
              escala: 1,
              aoTocar: () => f(lugarDe(c)),
              construtor: (_, k) => Container(
                constraints: const BoxConstraints(maxWidth: 340),
                padding: const EdgeInsets.only(left: 13, right: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    if (icone != null) Icone(icone, tamanho: 14, cor: k.apontado ? Cores.tinta : cor),
                    Flexible(child: Text(texto, softWrap: false, overflow: TextOverflow.ellipsis, style: figtree(13.5, peso: 500, cor: k.apontado ? Cores.tinta : cor))),
                  ],
                ),
              ),
            ),
          ),
          Redondo(tira, Icones.fechar, (_) => aoTirar(), lado: 30, tamanho: 13, traco: 2.4, cor: cor),
        ],
      ),
    );
  }
}
