import 'package:flutter/widgets.dart';

import '../../../comum/comum.dart';
import '../../../movimento/pecas/pecas.dart';
import '../icones_notas.dart';
import '../lousa/itens.dart';
import '../lousa/lousa.dart';
import '../pecas.dart';
import 'blocos.dart';
import 'controlador.dart';
import 'fila.dart';
import 'pdf.dart';
import 'tabela_simples.dart';

/// O contorno azul de quem está escolhido.
Widget contornoAzul(bool on, double raio, Widget w) => DecoratedBox(
  position: DecorationPosition.foreground,
  decoration: BoxDecoration(
    borderRadius: BorderRadius.circular(raio),
    border: on ? Border.all(color: const Color(0xffa8c5f5), width: 3, strokeAlign: BorderSide.strokeAlignOutside) : null,
  ),
  child: w,
);

/// O que não é texto: linha, imagem, quadro, PDF e tabela simples.
class AtomoDoBloco extends StatelessWidget {
  const AtomoDoBloco({super.key, required this.fila, required this.bloco, required this.escolhido});
  final FilaState fila;
  final Bloco bloco;
  final bool escolhido;

  void _escolhe() {
    fila.e.ed.seleciona(Pos(fila.indice));
    fila.e.foco.requestFocus();
  }

  @override
  Widget build(BuildContext context) => switch (bloco.t) {
    Tb.risco => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _escolhe,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Container(height: escolhido ? 3 : 1, color: escolhido ? const Color(0xffa8c5f5) : tinta(.1)),
      ),
    ),
    Tb.imagem => GestureDetector(
      onTap: _escolhe,
      child: Semantics(
        image: true,
        label: 'Imagem',
        child: contornoAzul(escolhido, 32, ClipRRect(borderRadius: BorderRadius.circular(30), child: FotoNota('${bloco.attrs['src']}', inteira: true))),
      ),
    ),
    Tb.lousa => QuadroNaNota(fila: fila, bloco: bloco, escolhido: escolhido),
    Tb.pdf => PdfNaNota(fila: fila, bloco: bloco, escolhido: escolhido),
    Tb.tabela => TabelaSimples(fila: fila, bloco: bloco, escolhido: escolhido),
    _ => GestureDetector(onTap: _escolhe, child: contornoAzul(escolhido, 8, const SizedBox(height: 24, width: double.infinity))),
  };
}

/// O quadro branco dentro da nota. Tocar abre em tela cheia.
class QuadroNaNota extends StatefulWidget {
  const QuadroNaNota({super.key, required this.fila, required this.bloco, required this.escolhido});
  final FilaState fila;
  final Bloco bloco;
  final bool escolhido;
  @override
  State<QuadroNaNota> createState() => _QuadroNaNotaState();
}

class _QuadroNaNotaState extends State<QuadroNaNota> with SingleTickerProviderStateMixin {
  late var _itens = leItens(widget.bloco.attrs['itens']);
  late final _t = TransicoesCss(this, [Transicao(duracao: 180)]);

  @override
  void initState() {
    super.initState();
    widget.fila.abre = _abre;
  }

  @override
  void didUpdateWidget(QuadroNaNota old) {
    super.didUpdateWidget(old);
    widget.fila.abre = _abre;
    if (!identical(old.bloco, widget.bloco)) _itens = leItens(widget.bloco.attrs['itens']);
  }

  @override
  void dispose() {
    if (widget.fila.abre == _abre) widget.fila.abre = null;
    _t.dispose();
    super.dispose();
  }

  void _abre() {
    final e = widget.fila.e, id = widget.bloco.id, n = Notas.de(context), grupo = 'lousa${identityHashCode(Object())}';
    e.ed.seleciona(Pos(widget.fila.indice));
    n.cobre?.call((c, fecha) => QuadroBranco(
      itens: _itens,
      de: mounted ? lugarDe(context) : null,
      aoMudar: (l) {
        final i = e.ed.blocos.indexWhere((b) => b.id == id);
        if (i >= 0) e.ed.trocaAttrs(i, {'itens': [for (final x in l) x.m], 'nova': false}, grupo: grupo);
      },
      aoFechar: () {
        fecha();
        if (e.mounted) e.foco.requestFocus();
      },
    ));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, l) {
      final v = vistaLousa(_itens), w = l.maxWidth - 36, h = _itens.isEmpty ? 148.0 : (w * v.height / v.width).clamp(40.0, 430.0);
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => _t.vai(0, 1, seco: calmo(context)),
        onExit: (_) => _t.vai(0, 0, seco: calmo(context)),
        child: GestureDetector(
          onTap: _abre,
          child: contornoAzul(
            widget.escolhido,
            32,
            ClipRRect(
              borderRadius: BorderRadius.circular(32),
              child: Stack(
                children: [
                  CustomPaint(
                    painter: _Quadro(_itens),
                    child: SizedBox(
                      width: double.infinity,
                      height: h + 36,
                      child: _itens.isEmpty ? Center(child: Text('Quadro vazio', style: figtree(17, cor: cinzaNota))) : null,
                    ),
                  ),
                  Positioned(
                    right: 18,
                    top: 18,
                    child: Movido(
                      repinta: _t,
                      opacidade: () => _t[0],
                      child: BotaoNota('Abrir quadro', (_) => _abre(), icone: IconesNotas.amplia, fundo: const Color(0xf2ffffff), sobre: const Color(0xffffffff), sombras: const [BoxShadow(color: Color(0x1f141832), offset: Offset(0, 2), blurRadius: 10)]),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _Quadro extends CustomPainter {
  const _Quadro(this.l);
  final List<ItemLousa> l;
  @override
  void paint(Canvas c, Size s) {
    final r = Offset.zero & s;
    c.drawRect(r, Paint()..color = const Color(0xfff8f9fb));
    pintaPontos(c, r, 20, const Offset(10, 10));
    if (l.isNotEmpty) pintaVistaLousa(c, l, r.deflate(18));
  }

  @override
  bool shouldRepaint(_Quadro o) => !identical(o.l, l);
}
