import 'dart:math' as math;
import 'package:flutter/widgets.dart';
import 'package:path_parsing/path_parsing.dart';

import 'cores.dart';
import 'icones_dados.dart';

export 'icones_dados.dart';

/// Um ícone de interface do design, desenhado com [CustomPainter].
///
/// [traco] substitui a espessura do design em todas as formas com traço; nulo
/// mantém a do design. [cor] pinta as partes de cor atual e a escura (#22252d);
/// [cor2] pinta a parte clara (#a7abb5). Sem elas, valem as cores do design.
/// Cores fixas do design (ex.: as de tipos e de notas) não mudam.
/// [rotulo] dá nome ao ícone para leitores de tela; sem ele o ícone é decorativo.
class Icone extends StatelessWidget {
  const Icone(
    this.icone, {
    super.key,
    this.tamanho = 20,
    this.traco,
    this.cor,
    this.cor2,
    this.rotulo,
  });

  final DadoIcone icone;
  final double tamanho;
  final double? traco;
  final Color? cor;
  final Color? cor2;
  final String? rotulo;

  @override
  Widget build(BuildContext context) {
    final desenho = CustomPaint(
      size: Size.square(tamanho),
      painter: _PintorIcone(icone, traco, cor, cor2),
    );
    if (rotulo == null) return ExcludeSemantics(child: desenho);
    return Semantics(
      label: rotulo,
      image: true,
      child: ExcludeSemantics(child: desenho),
    );
  }
}

/// Forma já analisada: o caminho sai do texto SVG uma vez só, e fica guardado.
final class _Peca {
  const _Peca(this.caminho, this.forma);

  final Path caminho;
  final Forma forma;
}

final Map<DadoIcone, List<_Peca>> _guardadas = {};

List<_Peca> _pecas(DadoIcone icone) => _guardadas.putIfAbsent(icone, () {
  return [
    for (final f in icone.formas)
      _Peca(_analisa(f.d, f.tracejado), f),
  ];
});

Path _analisa(String d, List<double>? tracejado) {
  final p = Path();
  writeSvgPathDataToPath(d, _PonteCaminho(p));
  if (tracejado == null || tracejado.isEmpty) return p;
  final trecho = tracejado.length.isOdd
      ? [...tracejado, ...tracejado]
      : tracejado;
  final soma = trecho.fold<double>(0, (a, b) => a + b);
  if (soma <= 0) return p;
  final r = Path();
  for (final m in p.computeMetrics()) {
    var d0 = 0.0;
    var k = 0;
    while (d0 < m.length) {
      final fim = math.min(d0 + trecho[k % trecho.length], m.length);
      if (k.isEven) r.addPath(m.extractPath(d0, fim), Offset.zero);
      d0 = fim;
      k++;
    }
  }
  return r;
}

final class _PonteCaminho implements PathProxy {
  _PonteCaminho(this._p);

  final Path _p;

  @override
  void moveTo(double x, double y) => _p.moveTo(x, y);

  @override
  void lineTo(double x, double y) => _p.lineTo(x, y);

  @override
  void cubicTo(
    double x1,
    double y1,
    double x2,
    double y2,
    double x3,
    double y3,
  ) => _p.cubicTo(x1, y1, x2, y2, x3, y3);

  @override
  void close() => _p.close();
}

Color _corDe(Pintura p, Color? cor, Color? cor2) => switch (p.papel) {
  Papel.atual => cor ?? Cores.tinta,
  Papel.escura => cor ?? Cores.tinta2,
  Papel.clara => cor2 ?? Cores.icone2,
  null => Color(p.argb),
};

Color _comOpacidade(Color c, double op) =>
    op == 1 ? c : c.withValues(alpha: c.a * op);

final class _PintorIcone extends CustomPainter {
  _PintorIcone(this.icone, this.traco, this.cor, this.cor2);

  final DadoIcone icone;
  final double? traco;
  final Color? cor;
  final Color? cor2;

  @override
  void paint(Canvas canvas, Size size) {
    // Como o <svg> do design: cabe no quadrado (meio a meio) e corta o que passa do viewBox.
    final k = math.min(size.width / icone.largura, size.height / icone.altura);
    canvas.save();
    canvas.translate(
      (size.width - icone.largura * k) / 2,
      (size.height - icone.altura * k) / 2,
    );
    canvas.clipRect(Rect.fromLTWH(0, 0, icone.largura * k, icone.altura * k));
    canvas.scale(k);
    for (final peca in _pecas(icone)) {
      final f = peca.forma;
      final pre = f.preenchimento;
      if (pre != null) {
        canvas.drawPath(
          peca.caminho,
          Paint()
            ..style = PaintingStyle.fill
            ..color = _comOpacidade(_corDe(pre, cor, cor2), f.opacidade),
        );
      }
      final tra = f.tracado;
      if (tra != null) {
        canvas.drawPath(
          peca.caminho,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = traco ?? f.espessura ?? icone.espessura ?? 1.8
            ..strokeCap = f.arredondado ? StrokeCap.round : StrokeCap.butt
            ..strokeJoin = f.juncaoArredondada
                ? StrokeJoin.round
                : StrokeJoin.miter
            ..color = _comOpacidade(_corDe(tra, cor, cor2), f.opacidade),
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PintorIcone velho) =>
      velho.icone != icone ||
      velho.traco != traco ||
      velho.cor != cor ||
      velho.cor2 != cor2;
}
