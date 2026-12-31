import 'dart:async';

import 'package:flutter/widgets.dart';

import '../comum/tipo.dart';
import '../casca/css.dart';

/// A etiqueta da pasta que está recebendo envios: "3 de 8" sobre uma barra na
/// cor dela. Cheia, mostra a conta normal e logo avisa que já foi vista.
class SeloPasta extends StatefulWidget {
  const SeloPasta({super.key, required this.conta, required this.pronta, required this.cor, required this.aoVer});
  final (int, int) conta;

  /// O texto depois que tudo chegou: "13 itens".
  final String pronta;
  final Color cor;
  final VoidCallback aoVer;

  static String texto((int, int) c) => '${c.$1} de ${c.$2}';

  @override
  State<SeloPasta> createState() => _SeloPastaState();
}

class _SeloPastaState extends State<SeloPasta> with SingleTickerProviderStateMixin {
  late final _v = ValorCss(this, _parte);
  Timer? _some;

  double get _parte => widget.conta.$2 == 0 ? 0 : widget.conta.$1 / widget.conta.$2;
  bool get _cheia => widget.conta.$1 >= widget.conta.$2;

  void _marca() {
    _some?.cancel();
    _some = _cheia ? Timer(const Duration(seconds: 6), () => widget.aoVer()) : null;
  }

  @override
  void initState() {
    super.initState();
    _marca();
  }

  @override
  void didUpdateWidget(SeloPasta v) {
    super.didUpdateWidget(v);
    if (v.conta == widget.conta) return;
    _v.vai(_parte, ms: 500, curva: Curves.ease, pula: semMovimento(context));
    _marca();
  }

  @override
  void dispose() {
    _some?.cancel();
    _v.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _Barra(_v, widget.cor),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 1),
      child: Text(
        _cheia ? widget.pronta : SeloPasta.texto(widget.conta),
        style: figtree(12, peso: 600, altura: 14 / 12, numerosIguais: true),
      ),
    ),
  );
}

class _Barra extends CustomPainter {
  _Barra(this.v, this.cor) : super(repaint: v);
  final ValorCss v;
  final Color cor;
  @override
  void paint(Canvas canvas, Size s) => canvas
    ..clipRRect(RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(s.height / 2)))
    ..drawRect(Offset.zero & s, Paint()..color = cor.withValues(alpha: .2))
    ..drawRect(Rect.fromLTWH(0, 0, s.width * v.value, s.height), Paint()..color = cor.withValues(alpha: .42));

  @override
  bool shouldRepaint(_Barra o) => o.v != v || o.cor != cor;
}
