import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../comum/comum.dart';
import '../../../movimento/pecas/pecas.dart';
import '../icones_notas.dart';
import '../pecas.dart';
import 'atomos.dart';
import 'blocos.dart';
import 'controlador.dart';
import 'fila.dart';

/// As páginas de um PDF dentro da nota, lado a lado ou inteiras.
class PdfNaNota extends StatelessWidget {
  const PdfNaNota({super.key, required this.fila, required this.bloco, required this.escolhido});
  final FilaState fila;
  final Bloco bloco;
  final bool escolhido;

  @override
  Widget build(BuildContext context) {
    final a = bloco.attrs, nome = '${a['nome'] ?? ''}', inteira = a['modo'] == 'paginas';
    final ps = [for (final p in a['paginas'] as List? ?? const []) p as String?];
    final prop = a['prop'] as List? ?? const [];
    double k(int i) => i < prop.length ? (prop[i] as num?)?.toDouble() ?? 1.414 : 1.414;
    void abre(int i) => Notas.de(context).cobre?.call((_, fecha) => TelaPdf(nome: nome, paginas: ps, proporcao: k, em: i, aoFechar: () {
      fecha();
      if (fila.e.mounted) fila.e.foco.requestFocus();
    }));
    fila.abre = () => abre(0);
    void modo(String m) => fila.e.passeia(() => fila.e.ed.trocaAttrs(fila.indice, {'modo': m}));

    Widget pagina(int i, double w) => Clicavel(
      rotulo: 'Abrir página ${i + 1}',
      raio: 26,
      escala: 1,
      aoTocar: () {
        fila.e.ed.seleciona(Pos(fila.indice));
        abre(i);
      },
      construtor: (_, _) => contornoAzul(
        escolhido,
        26,
        SizedBox(
          width: w,
          height: w * k(i),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(26), border: Border.all(color: const Color(0x12161828))),
            child: ClipRRect(borderRadius: BorderRadius.circular(26), child: ps[i] == null ? const ColoredBox(color: Color(0xfff3f4f7)) : FotoNota(ps[i]!)),
          ),
        ),
      ),
    );

    Widget opcao(String t, bool on, String m) => Clicavel(
      rotulo: t,
      ligado: on,
      escala: 1,
      aoTocar: () => modo(m),
      construtor: (_, _) => Container(
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 13),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: on ? const Color(0xffffffff) : null, borderRadius: BorderRadius.circular(99), boxShadow: on ? const [BoxShadow(color: Color(0x1f141828), offset: Offset(0, 1), blurRadius: 4)] : null),
        child: Text(t, style: figtree(13, peso: 500, cor: on ? Cores.tinta : const Color(0xff4a4f5b))),
      ),
    );

    return LayoutBuilder(
      builder: (_, l) {
        final w = l.maxWidth, wp = inteira ? w : ps.length > 2 ? w * .46 - 9 : w / 2 - 9;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (inteira)
              for (var i = 0; i < ps.length; i++) Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : 22), child: pagina(i, wp))
            else if (ps.isNotEmpty)
              SizedBox(
                height: [for (var i = 0; i < ps.length; i++) wp * k(i)].reduce(math.max),
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: ps.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 18),
                  itemBuilder: (_, i) => Align(alignment: Alignment.topLeft, child: pagina(i, wp)),
                ),
              ),
            const SizedBox(height: 16),
            Row(
              spacing: 10,
              children: [
                Flexible(child: Text(nome, softWrap: false, overflow: TextOverflow.ellipsis, style: figtree(14, peso: 500, cor: const Color(0xff4b4f5a)))),
                Text(ps.length == 1 ? '1 página' : '${ps.length} páginas', style: figtree(14, cor: cinzaNota)),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(color: tinta(.06), borderRadius: BorderRadius.circular(99)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [opcao('Lado a lado', !inteira, 'faixa'), opcao('Página inteira', inteira, 'paginas')]),
                ),
                Redondo('Tela cheia', IconesNotas.amplia, (_) => abre(0), tamanho: 18, fundo: tinta(.075), sobre: tinta(.13)),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// As páginas em tela cheia.
class TelaPdf extends StatefulWidget {
  const TelaPdf({super.key, required this.nome, required this.paginas, required this.proporcao, required this.em, required this.aoFechar});
  final String nome;
  final List<String?> paginas;
  final double Function(int) proporcao;
  final int em;
  final VoidCallback aoFechar;
  @override
  State<TelaPdf> createState() => _TelaPdfState();
}

class _TelaPdfState extends State<TelaPdf> with SingleTickerProviderStateMixin {
  ScrollController? _rola;
  late final _t = TransicoesCss(this, [Transicao(duracao: 240)], aoParar: () => _sai ? widget.aoFechar() : null);
  final _foco = FocusNode();
  bool _sai = false;
  double _w = 820;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _t.vai(0, 1, seco: calmo(context));
      _foco.requestFocus();
    });
  }

  double _topo(int i) => 4 + [for (var k = 0; k < i; k++) _w * widget.proporcao(k) + 18].fold(0, (a, b) => a + b);
  int get _qual {
    final r = _rola!;
    if (!r.hasClients) return widget.em;
    final y = r.offset + r.position.viewportDimension / 2;
    var n = 0;
    for (var i = 0; i < widget.paginas.length && _topo(i) < y; i++) {
      n = i;
    }
    return n;
  }

  void _fecha() {
    if (_sai) return;
    _sai = true;
    calmo(context) ? widget.aoFechar() : _t.vai(0, 0);
  }

  @override
  void dispose() {
    _rola?.dispose();
    _t.dispose();
    _foco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _foco,
    onKeyEvent: (_, e) {
      if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
      _fecha();
      return KeyEventResult.handled;
    },
    child: Movido(
      repinta: _t,
      opacidade: () => _t[0],
      child: ColoredBox(
        color: const Color(0xffe6e9ef),
        child: LayoutBuilder(
          builder: (_, l) {
            _w = math.min(820, l.maxWidth - 48);
            _rola ??= ScrollController(initialScrollOffset: widget.em == 0 ? 0 : _topo(widget.em) - 20);
            return Column(
              children: [
                SizedBox(
                  height: 62,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 24, 0),
                    child: Row(
                      spacing: 14,
                      children: [
                        BotaoNota('Voltar para a nota', (_) => _fecha(), icone: Icones.esquerda, fundo: const Color(0xd9ffffff), sobre: const Color(0xffffffff)),
                        Expanded(child: Text(widget.nome, softWrap: false, overflow: TextOverflow.ellipsis, style: figtree(15.5, peso: 700))),
                        ListenableBuilder(listenable: _rola!, builder: (_, _) => Text('${_qual + 1} de ${widget.paginas.length}', style: figtree(14, peso: 600, cor: const Color(0xff4a4f5b)))),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    controller: _rola,
                    padding: const EdgeInsets.fromLTRB(0, 4, 0, 50),
                    itemCount: widget.paginas.length,
                    itemBuilder: (_, i) => Center(
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 18),
                        width: _w,
                        height: _w * widget.proporcao(i),
                        decoration: const BoxDecoration(borderRadius: BorderRadius.all(Radius.circular(14)), boxShadow: [BoxShadow(color: Color(0x29141832), offset: Offset(0, 8), blurRadius: 26)]),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: widget.paginas[i] == null ? const ColoredBox(color: Color(0xfff3f4f7)) : FotoNota(widget.paginas[i]!, inteira: true),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}
