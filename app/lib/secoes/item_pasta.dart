import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../movimento/transicao.dart';
import '../vidro/pasta.dart';

/// Uma pasta na grade: papéis que sobem em sequência, aba que abre e toque que
/// afunda. Só tem relógio enquanto se mexe.
class ItemPasta extends StatefulWidget {
  const ItemPasta({
    super.key,
    required this.nome,
    required this.itens,
    required this.pele,
    this.escolhida = false,
    this.aoTocar,
  });
  final String nome;
  final int itens;
  final PelePasta pele;
  final bool escolhida;
  final VoidCallback? aoTocar;

  @override
  State<ItemPasta> createState() => _ItemPastaState();
}

class _ItemPastaState extends State<ItemPasta>
    with SingleTickerProviderStateMixin {
  late final Ticker _relogio = createTicker(_quadro);
  final _pinta = ValueNotifier<int>(0);
  final _papel1 = Transicao(duracao: 400);
  final _papel2 = Transicao(duracao: 400, atraso: 35);
  final _papel3 = Transicao(duracao: 400, atraso: 70);
  final _frente = Transicao(duracao: 400);
  final _escala = Transicao(duracao: 200, valor: 1);
  late final _todas = [_papel1, _papel2, _papel3, _frente, _escala];
  double _agora = 0;
  double _base = 0;
  bool _sobre = false;
  bool _toque = false;

  void _quadro(Duration t) {
    _agora = _base + t.inMicroseconds / 1000;
    _pinta.value++;
    if (!_todas.any((x) => x.anda(_agora))) {
      _base = _agora;
      _relogio.stop();
    }
  }

  void _muda({bool? sobre, bool? toque}) {
    _sobre = sobre ?? _sobre;
    _toque = toque ?? _toque;
    final aberta = _sobre || _toque ? 1.0 : 0.0;
    if (MediaQuery.disableAnimationsOf(context)) {
      _agora += 1e6;
    }
    for (final x in [_papel1, _papel2, _papel3, _frente]) {
      x.vai(aberta, _agora);
    }
    _escala.duracao = _toque ? 90 : 200;
    _escala.vai(_toque ? .97 : 1, _agora);
    if (MediaQuery.disableAnimationsOf(context)) {
      _agora += 1e6;
      _pinta.value++;
      return;
    }
    if (!_relogio.isActive) {
      _base = _agora;
      _relogio.start();
    }
  }

  Abertura _abertura() => Abertura(
    _papel1.em(_agora),
    _papel2.em(_agora),
    _papel3.em(_agora),
    _frente.em(_agora),
  );

  @override
  void dispose() {
    _relogio.dispose();
    _pinta.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: widget.escolhida,
    label: '${widget.nome}, ${widget.itens} itens',
    excludeSemantics: true,
    onTap: widget.aoTocar,
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (e) {
        if (e.kind == PointerDeviceKind.mouse) _muda(sobre: true);
      },
      onExit: (_) => _muda(sobre: false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _muda(toque: true),
        onTapUp: (_) => _muda(toque: false),
        onTapCancel: () => _muda(toque: false),
        onTap: widget.aoTocar,
        child: AnimatedBuilder(
          animation: _pinta,
          builder: (_, filho) =>
              Transform.scale(scale: _escala.em(_agora), child: filho),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            decoration: BoxDecoration(
              color: widget.escolhida
                  ? const Color.fromRGBO(22, 24, 29, .08)
                  : const Color(0x0016181d),
              borderRadius: BorderRadius.circular(16),
            ),
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              children: [
                CustomPaint(
                  size: const Size(165, 132),
                  painter: PintorPasta(
                    pele: widget.pele,
                    abertura: _abertura,
                    densidade: MediaQuery.devicePixelRatioOf(context),
                    repaint: _pinta,
                  ),
                ),
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    widget.nome,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.3,
                      fontVariations: [FontVariation.weight(500)],
                      color: Color(0xff16181d),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color.fromRGBO(22, 24, 29, .07),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 1,
                    ),
                    child: Text(
                      '${widget.itens} itens',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xff575d69),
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

/// `repeat(auto-fill, minmax(165px, 1fr))` com vãos de 8 e 12.
class GradeAuto extends SliverGridDelegate {
  const GradeAuto({this.altura = 189});
  final double altura;

  @override
  SliverGridLayout getLayout(SliverConstraints c) {
    final w = c.crossAxisExtent;
    final n = ((w + 8) / 173).floor().clamp(1, 1000);
    final item = (w - 8 * (n - 1)) / n;
    return SliverGridRegularTileLayout(
      crossAxisCount: n,
      mainAxisStride: altura + 12,
      crossAxisStride: item + 8,
      childMainAxisExtent: altura,
      childCrossAxisExtent: item,
      reverseCrossAxis: false,
    );
  }

  @override
  bool shouldRelayout(GradeAuto v) => v.altura != altura;
}
