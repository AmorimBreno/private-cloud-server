import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../comum/tipo.dart';
import '../envios/selo_pasta.dart';
import '../movimento/transicao.dart';
import '../vidro/pasta.dart';
import 'arquivos/item_arquivo.dart' show NomeItem;

/// Uma pasta na grade: papéis que sobem em sequência, aba que abre e toque que
/// afunda. Só tem relógio enquanto se mexe.
class ItemPasta extends StatefulWidget {
  const ItemPasta({
    super.key,
    required this.nome,
    required this.itens,
    required this.pele,
    this.escolhida = false,
    this.recebe = false,
    this.cursor = false,
    this.rotulo,
    this.envio,
    this.aoVerEnvio,
    this.aoTocar,
  });
  final String nome;

  /// Nulo enquanto não se sabe quantos são.
  final int? itens;
  final PelePasta pele;
  final bool escolhida;

  /// Algo está sendo arrastado por cima: fica aberta.
  final bool recebe;

  /// O teclado está nela: mostra o anel de foco.
  final bool cursor;

  /// No lugar do nome (o campo de renomear).
  final Widget? rotulo;

  /// Quantos já chegaram e quantos estão vindo, no lugar da conta.
  final (int, int)? envio;
  final VoidCallback? aoVerEnvio;

  /// Sem isso, quem envolve a pasta cuida do toque e da semântica.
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
    final aberta = _sobre || _toque || widget.recebe ? 1.0 : 0.0;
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
  void didUpdateWidget(ItemPasta v) {
    super.didUpdateWidget(v);
    if (v.recebe != widget.recebe) _muda();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Saiu da vista com o ponteiro em cima: volta fechada.
    if (!TickerMode.valuesOf(context).enabled && (_sobre || _toque)) _muda(sobre: false, toque: false);
  }

  @override
  void dispose() {
    _relogio.dispose();
    _pinta.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final corpo = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (e) {
        if (e.kind == PointerDeviceKind.mouse) _muda(sobre: true);
      },
      onExit: (_) => _muda(sobre: false),
      child: Listener(
        onPointerDown: (_) => _muda(toque: true),
        onPointerUp: (_) => _muda(toque: false),
        onPointerCancel: (_) => _muda(toque: false),
        child: AnimatedBuilder(
          animation: _pinta,
          builder: (_, filho) =>
              Transform.scale(scale: _escala.em(_agora), child: filho),
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 150),
            curve: const Cubic(.25, .1, .25, 1),
            decoration: BoxDecoration(
              color: widget.escolhida
                  ? const Color.fromRGBO(157, 127, 220, .2)
                  : const Color(0x009d7fdc),
              borderRadius: BorderRadius.circular(16),
            ),
            foregroundDecoration: widget.cursor
                ? BoxDecoration(
                    border: Border.all(color: const Color(0xff16181d), width: 2),
                    borderRadius: BorderRadius.circular(16),
                  )
                : null,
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
                widget.rotulo ?? NomeItem(widget.nome, escolhido: widget.escolhida),
                const SizedBox(height: 4),
                if (widget.envio case final e?)
                  SeloPasta(
                    conta: e,
                    pronta: _itens(widget.itens ?? e.$2),
                    cor: widget.pele.cor.fundo,
                    aoVer: widget.aoVerEnvio ?? () {},
                  )
                else if (widget.itens case final n?)
                  _conta(n),
              ],
            ),
          ),
        ),
      ),
    );
    if (widget.aoTocar == null) return corpo;
    return Semantics(
      button: true,
      selected: widget.escolhida,
      label: widget.itens == null
          ? widget.nome
          : '${widget.nome}, ${_itens(widget.itens!)}',
      excludeSemantics: true,
      onTap: widget.aoTocar,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.aoTocar,
        child: corpo,
      ),
    );
  }

  static String _itens(int n) => n == 1 ? '1 item' : '$n itens';

  Widget _conta(int n) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color.fromRGBO(22, 24, 29, .07),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
      child: Text(
        _itens(n),
        style: figtree(12, cor: const Color(0xff575d69), altura: 14 / 12),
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
