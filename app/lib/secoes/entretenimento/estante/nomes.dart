import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../../cena/geral.dart';
import '../../../cena/motor.dart';
import '../../../comum/cores.dart';
import '../../../comum/tipo.dart';
import 'textos.dart';

/// A cena e o que está escrito nela: os nomes dos trechos e o contorno de
/// quem tem o foco do teclado.
class PintorDaVista extends CustomPainter {
  PintorDaVista(
    this.motor, {
    required this.leitura,
    required this.aoTocar,
    required this.aoAbrir,
  }) : super(repaint: motor.quadros);

  final MotorEstante motor;

  /// Sobe quando a cena para: hora de refazer a lista de quem lê a tela.
  final int leitura;
  final void Function(Corpo c) aoTocar;
  final VoidCallback aoAbrir;

  static final Map<(Secao, int), (TextPainter, TextPainter)> _feitos = {};

  static (TextPainter, TextPainter) _nome(Secao s, int n) =>
      _feitos[(s, n)] ??= () {
        if (_feitos.length > 60) {
          for (final (a, b) in _feitos.values) {
            a.dispose();
            b.dispose();
          }
          _feitos.clear();
        }
        TextPainter t(String s, TextStyle e) => TextPainter(
          text: TextSpan(text: s, style: e),
          textDirection: TextDirection.ltr,
        )..layout();
        return (
          t(nomeDoTrecho(s), figtree(19, peso: 700, espaco: -.015, altura: 1)),
          t(
            n == 1 ? '1 obra' : '$n obras',
            figtree(
              14,
              peso: 500,
              cor: Cores.apagado,
              altura: 1,
              numerosIguais: true,
            ),
          ),
        );
      }();

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    motor.pinta(canvas);
    final v = motor.nomes, g = motor.geral;
    if (v > .004) {
      final xa = g.larg / 2 - g.largTampo / 2 * g.crescimento;
      g.cadaPrateleira((i, p, y, alfa) {
        if (p == null || !p.abre) return;
        final topo = y - g.u - alturaDoNome + 1;
        if (topo > size.height || topo < -50) return;
        final (a, b) = _nome(p.secao, g.quantas(p.secao));
        // Uma camada por linha: a da vista inteira custaria outra janela.
        if (v < 1) {
          canvas.saveLayer(
            Rect.fromLTRB(0, topo - 21, size.width, topo + 34),
            Paint()..color = Color.fromRGBO(0, 0, 0, v),
          );
        }
        if (i > 0) {
          canvas.drawRRect(
            RRect.fromLTRBR(
              xa,
              topo - 20,
              size.width - xa,
              topo - 18,
              const Radius.circular(2),
            ),
            Paint()..color = const Color.fromRGBO(22, 24, 29, .2),
          );
        }
        // Os dois na mesma linha de base, numa linha de 26.
        final base =
            topo +
            (26 - a.height) / 2 +
            a.computeDistanceToActualBaseline(TextBaseline.alphabetic);
        void poe(TextPainter t, double x) => t.paint(
          canvas,
          Offset(
            x,
            base - t.computeDistanceToActualBaseline(TextBaseline.alphabetic),
          ),
        );
        final x = xa > 28 ? xa : 28.0;
        poe(a, x);
        poe(b, x + a.width + 9);
        if (v < 1) canvas.restore();
      });
    }
    final c = g.comFoco;
    if (c != null && motor.modo == ModoEstante.estante && !motor.voando) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          g.caixaDe(c).inflate(4),
          const Radius.circular(3),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Cores.tinta,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(PintorDaVista oldDelegate) => oldDelegate.motor != motor;

  @override
  bool shouldRebuildSemantics(PintorDaVista oldDelegate) =>
      oldDelegate.leitura != leitura || oldDelegate.motor != motor;

  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) {
    const de = TextDirection.ltr;
    if (motor.voando) return const [];
    if (motor.modo == ModoEstante.fileira) {
      final f = motor.aberta.foco, r = motor.capaAberta();
      return [
        if (f != null && r != null)
          CustomPainterSemantics(
            rect: r,
            properties: SemanticsProperties(
              label: 'Abrir ficha de ${f.obra.titulo}',
              button: true,
              textDirection: de,
              onTap: aoAbrir,
            ),
          ),
      ];
    }
    final g = motor.geral;
    final l = [
      for (final c in g.vivos)
        if (!c.saindo) c,
    ]..sort((a, b) => a.i != b.i ? a.i - b.i : a.cx.compareTo(b.cx));
    return [
      for (final (n, c) in l.indexed)
        CustomPainterSemantics(
          key: ValueKey(c.chave),
          rect: g.caixaDe(c),
          properties: SemanticsProperties(
            label: rotuloDe(c),
            button: true,
            textDirection: de,
            sortKey: OrdinalSortKey(n + .0),
            onTap: () => aoTocar(c),
          ),
        ),
    ];
  };
}
