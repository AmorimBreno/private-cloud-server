import 'package:flutter/widgets.dart';

import '../../comum/cores.dart';
import '../../comum/icones.dart';
import '../../comum/tipo.dart';
import '../../movimento/pecas/pecas.dart';
import 'quadro.dart';
import 'textos.dart';

/// A linha de baixo: quantos itens há, ou o que está escolhido.
class Rodape extends StatelessWidget {
  const Rodape({super.key, required this.quadro});
  final QuadroArquivos quadro;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: Color.fromRGBO(22, 24, 29, .08))),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(18, 5, 18, 4),
      child: SizedBox(
        height: 44,
        child: DefaultTextStyle.merge(
          style: figtree(12, cor: Cores.apagado),
          child: ListenableBuilder(
            listenable: Listenable.merge([quadro, quadro.selecao, quadro.loja.recado]),
            builder: (context, _) => Row(children: _linha()),
          ),
        ),
      ),
    ),
  );

  List<Widget> _linha() {
    final recado = quadro.loja.recado.value;
    if (recado.isNotEmpty) {
      return [
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: Text(recado, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ),
      ];
    }
    final s = quadro.selecao;
    if (s.vazia) {
      final n = quadro.lista.total;
      return [
        Semantics(
          label: itens(n),
          excludeSemantics: true,
          child: Row(children: [Rola('$n'), Text(n == 1 ? ' item' : ' itens')]),
        ),
      ];
    }
    final x = s.itens, total = x.fold(0, (a, i) => a + i.tamanho);
    final conta = x.length == 1 ? '1 item selecionado' : '${x.length} itens selecionados';
    return [
      Text(total == 0 || x.every((i) => i.ehPasta) ? conta : '$conta · ${tamanho(total)}'),
      if (x.length == 1 && !x.first.ehPasta)
        const Padding(
          padding: EdgeInsets.only(left: 22),
          child: ExcludeSemantics(child: _TeclaVer()),
        ),
    ];
  }
}

/// A tecla de espaço e o olho.
class _TeclaVer extends StatelessWidget {
  const _TeclaVer();
  @override
  Widget build(BuildContext context) => const Row(
    spacing: 6,
    children: [
      CustomPaint(
        painter: _Tecla(),
        child: SizedBox(
          width: 34,
          height: 18,
          child: Center(child: Icone(Icones.casca58, tamanho: 16, cor: Cores.apagado)),
        ),
      ),
      Icone(Icones.casca59, tamanho: 16, cor: Cores.apagado),
    ],
  );
}

class _Tecla extends CustomPainter {
  const _Tecla();
  @override
  void paint(Canvas canvas, Size s) {
    final r = RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(6));
    canvas
      ..drawRRect(r.shift(const Offset(0, 1.5)), Paint()..color = const Color.fromRGBO(22, 24, 29, .16))
      ..drawRRect(r, Paint()..color = const Color(0xffffffff))
      ..drawRRect(
        r.deflate(.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = const Color.fromRGBO(22, 24, 29, .14),
      );
  }

  @override
  bool shouldRepaint(_Tecla v) => false;
}
