import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../comum/comum.dart';
import '../../../dados/anotacoes.dart' show Mapa;
import '../cartoes.dart' show CampoLivre;
import '../pecas.dart';
import 'atomos.dart';
import 'barras.dart' show celulaVazia;
import 'blocos.dart';
import 'fila.dart';
import 'rico.dart';

/// A tabela de texto: linhas e colunas iguais, sem tipos.
class TabelaSimples extends StatefulWidget {
  const TabelaSimples({super.key, required this.fila, required this.bloco, required this.escolhido});
  final FilaState fila;
  final Bloco bloco;
  final bool escolhido;
  @override
  State<TabelaSimples> createState() => _TabelaSimplesState();
}

class _TabelaSimplesState extends State<TabelaSimples> {
  (int, int)? _em;
  final _texto = TextEditingController();

  /// O mesmo campo passa de célula em célula: o teclado não fecha no caminho.
  final _campo = GlobalKey();
  late final _foco = FocusNode(onKeyEvent: _tecla)..addListener(_mudouFoco);
  int _colunas = 1;

  static List<Mapa> _filhos(Object? n) => [for (final x in (n as Map?)?['content'] as List? ?? const []) if (x is Map) x.cast()];
  List<List<Mapa>> get _celulas => [for (final l in _filhos(widget.bloco.no)) _filhos(l)];
  static Rico _rico(Mapa c) {
    final ps = _filhos(c);
    var r = Rico.vazio;
    for (final (i, p) in ps.indexed) {
      r = r + (i == 0 ? Rico.vazio : const Rico('\n')) + Rico.le(p['content']);
    }
    return r;
  }

  @override
  void initState() {
    super.initState();
    widget.fila.abre = () => _entra(0, 0);
  }

  @override
  void dispose() {
    _texto.dispose();
    _foco.dispose();
    super.dispose();
  }

  void _mudouFoco() {
    if (!_foco.hasFocus && _em != null && mounted) setState(() => _em = null);
  }

  void _entra(int l, int c) {
    final m = _celulas;
    if (l >= m.length || c >= m[l].length) return;
    _texto.text = _rico(m[l][c]).t;
    _texto.selection = TextSelection.collapsed(offset: _texto.text.length);
    setState(() => _em = (l, c));
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _foco.requestFocus() : null);
  }

  void _escreve(String t) {
    final (l, c) = _em!;
    final m = _celulas;
    m[l][c] = {
      ...m[l][c],
      'content': [
        for (final p in t.split('\n')) {'type': 'paragraph', if (p.isNotEmpty) 'content': [{'type': 'text', 'text': p}]},
      ],
    };
    _guarda(m);
  }

  void _guarda(List<List<Mapa>> m) => widget.fila.e.ed.trocaNo(widget.fila.indice, {
    ...widget.bloco.no!,
    'content': [for (final l in m) {'type': 'tableRow', 'content': l}],
  });

  KeyEventResult _tecla(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent || _em == null) return KeyEventResult.ignored;
    final (l, c) = _em!;
    final m = _celulas;
    switch (e.logicalKey) {
      case LogicalKeyboardKey.escape:
        widget.fila.e.foco.requestFocus();
      case LogicalKeyboardKey.tab when HardwareKeyboard.instance.isShiftPressed:
        c > 0 ? _entra(l, c - 1) : l > 0 ? _entra(l - 1, _colunas - 1) : null;
      case LogicalKeyboardKey.tab:
        if (c + 1 < m[l].length) {
          _entra(l, c + 1);
        } else {
          // Tab na última célula cria uma linha.
          if (l + 1 == m.length) {
            _guarda([...m, [for (var k = 0; k < _colunas; k++) celulaVazia()]]);
            WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _entra(l + 1, 0) : null);
          } else {
            _entra(l + 1, 0);
          }
        }
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final m = _celulas;
    _colunas = m.fold(1, (a, l) => l.length > a ? l.length : a);
    return contornoAzul(
      widget.escolhido,
      8,
      Table(
        defaultColumnWidth: const FlexColumnWidth(),
        children: [
          for (final (i, l) in m.indexed)
            TableRow(
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: tinta(.075)))),
              children: [
                for (var k = 0; k < _colunas; k++)
                  if (k >= l.length)
                    const SizedBox.shrink()
                  else
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _entra(i, k),
                      child: MouseRegion(
                        cursor: SystemMouseCursors.text,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Builder(builder: (_) {
                            final cab = l[k]['type'] == 'tableHeader';
                            final st = figtree(15, altura: 1.5, peso: cab ? 500 : 400, cor: cab ? cinzaNota : const Color(0xff4b4f5a));
                            if (_em == (i, k)) return CampoLivre(key: _campo, controle: _texto, foco: _foco, estilo: st, aoMudar: _escreve);
                            return Text.rich(_rico(l[k]).span(st));
                          }),
                        ),
                      ),
                    ),
              ],
            ),
        ],
      ),
    );
  }
}
