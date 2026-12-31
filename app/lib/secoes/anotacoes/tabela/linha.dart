import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../comum/comum.dart';
import '../../../dados/anotacoes.dart';
import '../icones_notas.dart';
import '../pecas.dart';
import 'editores.dart';
import 'menus.dart';
import 'valores.dart';

/// As propriedades no alto da página de uma linha.
class PropsDaLinha extends StatefulWidget {
  const PropsDaLinha({super.key, required this.nota, required this.tabela});
  final Nota nota;
  final Tabela tabela;
  @override
  State<PropsDaLinha> createState() => _PropsDaLinhaState();
}

class _PropsDaLinhaState extends State<PropsDaLinha> {
  LojaAnotacoes? _loja;
  Sino? _sino;
  final _nomes = <String, GlobalKey>{};
  final _focos = <String, FocusNode>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loja != null) return;
    _loja = Notas.de(context).loja;
    _sino = _loja!.sino(widget.tabela.id)..addListener(_mudou);
  }

  void _mudou() => mounted ? setState(() {}) : null;

  @override
  void dispose() {
    _sino?.removeListener(_mudou);
    for (final f in _focos.values) {
      f.dispose();
    }
    super.dispose();
  }

  void _edita(BuildContext x, Nota n, Coluna c, [String? tecla]) => editaValor(context, lugarDe(x), n, c, tecla: tecla, fim: (s) {
    if (s != null && mounted) _focos[c.id]?.requestFocus();
  });

  @override
  Widget build(BuildContext context) {
    final t = _loja!.tabela(widget.tabela.id) ?? widget.tabela, n = _loja!.nota(widget.nota.id) ?? widget.nota;
    return LayoutBuilder(
      builder: (_, l) {
        final rotulo = l.maxWidth < 520 ? 132.0 : 178.0;
        return Transform.translate(
          offset: const Offset(-10, 0),
          child: Padding(
            padding: const EdgeInsets.only(top: 26),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final c in t.colunas)
                  if (c.tipo != TipoColuna.nome)
                    Padding(
                      key: ValueKey(c.id),
                      padding: const EdgeInsets.only(bottom: 1),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            key: _nomes[c.id] ??= GlobalKey(),
                            width: rotulo,
                            child: Builder(
                              builder: (x) => Clicavel(
                                rotulo: 'Propriedade ${c.nome}',
                                raio: 10,
                                escala: 1,
                                aoTocar: () => menuColuna(context, lugarDe(x), t, c.id),
                                construtor: (_, k) => CustomPaint(
                                  painter: FundoToque(k, cor: tinta(0), sobre: tinta(.04), raio: 10),
                                  child: Container(
                                    height: 36,
                                    padding: const EdgeInsets.symmetric(horizontal: 10),
                                    child: Row(
                                      spacing: 9,
                                      children: [
                                        Icone(IconesNotas.tipo(c.tipo), tamanho: 17, cor: const Color(0xcc6a6f7b)),
                                        Flexible(child: Text(c.nome, softWrap: false, overflow: TextOverflow.ellipsis, style: figtree(14.5, cor: const Color(0xff6a6f7b)))),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Expanded(child: _valor(n, c)),
                        ],
                      ),
                    ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Builder(
                    builder: (x) => Clicavel(
                      rotulo: 'Nova propriedade',
                      raio: 10,
                      escala: 1,
                      aoTocar: () => criaColuna(context, lugarDe(x), t, onde: (id) => _nomes[id]?.currentContext == null ? null : lugarDe(_nomes[id]!.currentContext!)),
                      construtor: (_, k) {
                        final cor = k.apontado ? Cores.tinta : const Color(0xff757a87);
                        return CustomPaint(
                          painter: FundoToque(k, cor: tinta(0), sobre: tinta(.04), raio: 10),
                          child: Container(
                            height: 36,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Row(mainAxisSize: MainAxisSize.min, spacing: 9, children: [Icone(Icones.mais, tamanho: 16, traco: 2, cor: cor), Text('Nova propriedade', style: figtree(14.5, cor: cor))]),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _valor(Nota n, Coluna c) => Builder(
    builder: (x) {
      final v = valorDe(n, c);
      return Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: (_, e) {
          final k = e.character;
          if (e is! KeyDownEvent || c.tipo != TipoColuna.nota || k == null || !RegExp(r'^[1-5]$').hasMatch(k)) return KeyEventResult.ignored;
          _edita(x, n, c, k);
          return KeyEventResult.handled;
        },
        child: Clicavel(
          rotulo: vazio(v) ? '${c.nome}: vazio' : '${c.nome}: ${c.tipo == TipoColuna.foto ? 'foto' : valorTexto(v, c)}',
          raio: 10,
          escala: 1,
          focusNode: _focos[c.id] ??= FocusNode(),
          aoTocar: () => _edita(x, n, c),
          construtor: (_, k) => CustomPaint(
            painter: FundoToque(k, cor: tinta(0), sobre: tinta(.04), raio: 10),
            child: Container(
              constraints: const BoxConstraints(minHeight: 36),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              alignment: Alignment.centerLeft,
              child: Valor(n, c, vazioDiz: 'Vazio', foto: const Size(104, 72), aoAvaliar: (k) => _loja!.poe(n, c, k == v ? null : k)),
            ),
          ),
        ),
      );
    },
  );
}

/// A linha como estava na tabela, enquanto a página cresce dela.
class CopiaDaLinha extends StatelessWidget {
  const CopiaDaLinha(this.nota, {super.key, required this.loja});
  final Nota nota;
  final LojaAnotacoes loja;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, l) => l.maxHeight > 80
        ? (nota.capa == null ? const SizedBox.expand() : FotoNota(nota.capa!))
        : Container(
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(nota.titulo.isEmpty ? 'Sem nome' : nota.titulo, softWrap: false, overflow: TextOverflow.ellipsis, style: figtree(15, peso: 500)),
          ),
  );
}
