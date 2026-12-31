/// O que as telas do Entretenimento desenham igual: capa, cena, cores e textos.
library;

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../comum/comum.dart';
import '../../dados/entretenimento.dart';

export '../../comum/comum.dart';
export '../../dados/entretenimento.dart';
export '../../movimento/pecas/pecas.dart';

const curvaTe = Cubic(.22, 1, .36, 1);

Color corDe(int c) => Color(0xff000000 | c);
Color mistura(Color a, Color b, double t) => Color.lerp(a, b, t)!;

/// `linear-gradient(graus, ...)` do CSS sobre [r].
ui.Shader gradienteCss(Rect r, double graus, List<Color> cores, List<double> paradas) {
  final a = graus * math.pi / 180, d = Offset(math.sin(a), -math.cos(a));
  final m = (r.width * d.dx.abs() + r.height * d.dy.abs()) / 2;
  return ui.Gradient.linear(r.center - d * m, r.center + d * m, cores, paradas);
}

/// Tom escuro por cima da cena grande.
Color tomDe(Titulo o) => corDe(o.tom ?? 0x14151c);

/// `color-mix(in srgb, c k, rgba(6,7,12,alfa))`, para os véus dos cartões.
Color veu(Color c, double k, double alfa) {
  final a = k + (1 - k) * alfa, w = k / a;
  return mistura(const Color(0xff06070c), c, w).withValues(alpha: a);
}

/// Capa ou pôster 2:3. Sem arquivo, a capa é desenhada com a cor e o título.
class Capa extends StatelessWidget {
  const Capa(this.obra, {super.key, this.raio = 0, this.fonte = 0, this.volume, this.sombra});
  final Titulo obra;
  final double raio;

  /// Tamanho do texto em volta (`font-size` do design); 0 dá o menor título.
  final double fonte;
  final int? volume;
  final List<BoxShadow>? sombra;

  @override
  Widget build(BuildContext context) {
    final c = obra.capa;
    final cor = volume == null ? obra.cor : obra.corDoVolume(volume!);
    final desenhada = CustomPaint(
      painter: PintaCapa(obra.titulo, cor, (fonte * 1.05).clamp(9, 30), raio, sombra),
      child: const SizedBox.expand(),
    );
    if (c == null) return desenhada;
    return DecoratedBox(
      decoration: BoxDecoration(boxShadow: sombra, borderRadius: BorderRadius.circular(raio)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(raio),
        child: _DoArquivo(c, reserva: desenhada),
      ),
    );
  }
}

class _DoArquivo extends StatelessWidget {
  const _DoArquivo(this.caminho, {required this.reserva});
  final String caminho;
  final Widget reserva;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final l = (c.maxWidth * MediaQuery.devicePixelRatioOf(context)).ceil();
      return Image(
        image: ResizeImage(FileImage(File(caminho)), width: math.max(1, l), policy: ResizeImagePolicy.fit),
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        gaplessPlayback: true,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => reserva,
        frameBuilder: (_, filho, quadro, ja) => quadro == null && !ja ? reserva : filho,
      );
    },
  );
}

/// Capa provisória do design: degradê de 160 graus e o título em cima.
class PintaCapa extends CustomPainter {
  PintaCapa(this.titulo, this.cor, this.fonte, this.raio, [this.sombra]);
  final String titulo;
  final int cor;
  final double fonte;
  final double raio;
  final List<BoxShadow>? sombra;
  TextPainter? _texto;
  double _larg = -1;

  TextStyle get _estilo => figtree(fonte, peso: 800, altura: 1.1, cor: const Color(0xffffffff));

  /// Quebra só entre palavras: a que não cabe passa da borda, sem se partir.
  String _emLinhas(double w) {
    final linhas = <String>[];
    for (final x in titulo.split(' ')) {
      if (linhas.isNotEmpty && larguraDe('${linhas.last} $x', _estilo) <= w) {
        linhas.last += ' $x';
      } else {
        linhas.add(x);
      }
    }
    return linhas.join('\n');
  }

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size, rr = RRect.fromRectAndRadius(r, Radius.circular(raio));
    if (sombra case final s?) pintaSombraFora(canvas, rr, s);
    final c = corDe(cor);
    const branco = Color(0xffffffff), preto = Color(0xff000000);
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = gradienteCss(r, 160, [mistura(c, branco, .22), c, mistura(c, preto, .3)], const [0, .55, 1]),
    );
    final w = size.width * .82;
    if (w < 8) return;
    if (_texto == null || (_larg - w).abs() > .5) {
      _larg = w;
      _texto?.dispose();
      _texto = TextPainter(
        text: TextSpan(text: _emLinhas(w), style: _estilo),
        textDirection: TextDirection.ltr,
      )..layout();
    }
    canvas
      ..save()
      ..clipRRect(rr);
    // padding em % é sempre da largura
    _texto!.paint(canvas, Offset(size.width * .09, size.width * .1));
    canvas.restore();
  }

  @override
  bool shouldRepaint(PintaCapa old) {
    final igual = old.titulo == titulo && old.cor == cor && old.fonte == fonte && old.raio == raio;
    if (igual) {
      _texto = old._texto;
      _larg = old._larg;
    } else {
      old._texto?.dispose();
      old._texto = null;
    }
    return !igual || old.sombra != sombra;
  }
}

/// A cena 16:9 da obra. Preenche a caixa, cortando o que sobra.
class Cena extends StatelessWidget {
  const Cena(this.obra, {super.key});
  final Titulo obra;

  @override
  Widget build(BuildContext context) {
    final f = obra.fundo;
    final desenhada = CustomPaint(painter: PintaCena(obra.cor), child: const SizedBox.expand());
    return f == null ? desenhada : _DoArquivo(f, reserva: desenhada);
  }
}

class PintaCena extends CustomPainter {
  const PintaCena(this.cor);
  final int cor;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final k = math.max(size.width / 1440, size.height / 810);
    canvas
      ..save()
      ..clipRect(Offset.zero & size, doAntiAlias: false)
      ..translate((size.width - 1440 * k) / 2, (size.height - 810 * k) / 2)
      ..scale(1440 * k, 810 * k)
      ..drawRect(
        const Rect.fromLTWH(0, 0, 1, 1),
        Paint()
          ..shader = ui.Gradient.linear(Offset.zero, const Offset(1, 1), [
            corDe(cor),
            const Color(0xff15161c),
          ]),
      )
      ..scale(1 / 1440, 1 / 810)
      ..drawCircle(const Offset(1040, 330), 190, Paint()..color = const Color.fromRGBO(255, 255, 255, .14))
      ..restore();
  }

  @override
  bool shouldRepaint(PintaCena old) => old.cor != cor;
}

String virgula(double v) => v.toStringAsFixed(1).replaceAll('.', ',');

/// Quanto dura, curto: "2h 01min", "8 eps." ou "2 temporadas".
String? duraDe(Titulo o) {
  if (!o.serial) return o.dur == null ? null : horas(o.dur!);
  if (o.temps.length > 1) return '${o.temps.length} temporadas';
  return o.temps.first.eps > 0 ? '${o.temps.first.eps} eps.' : null;
}

/// Ano, gêneros, duração e onde passa, numa linha.
String dadosDe(Titulo o) => [
  if (o.ano != null) '${o.ano}',
  if (o.genero.isNotEmpty) o.genero.take(2).join(', '),
  if (o.serial && o.temps.length > 1)
    '${o.temps.length} temporadas'
  else if (o.serial && o.temps.first.eps > 0)
    '${o.temps.first.eps} episódios'
  else if (!o.serial && o.dur != null)
    horas(o.dur!),
  if (o.onde.isNotEmpty) o.onde.first == 'Cinema' ? 'No cinema' : o.onde.join(' e '),
].join(' · ');

/// Anel de foco claro para o que fica por cima das cenas.
class Anel extends StatelessWidget {
  const Anel({super.key, required this.aceso, required this.raio, required this.child});
  final bool aceso;
  final double raio;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    position: DecorationPosition.foreground,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(raio),
      border: aceso ? Border.all(color: const Color(0xffffffff), width: 3) : null,
    ),
    child: child,
  );
}

/// Rolagem que chega macia; na hora, para quem pede menos movimento.
Future<void> rolaAte(ScrollController c, double y, {required bool seco, double ms = 420}) async {
  if (!c.hasClients) return;
  final p = c.position, a = y.clamp(p.minScrollExtent, p.maxScrollExtent);
  if ((a - p.pixels).abs() < .5) return;
  if (seco) return p.jumpTo(a);
  return p.animateTo(a, duration: Duration(milliseconds: ms.round()), curve: Curves.easeInOutCubic);
}

/// `backdrop-filter: blur(26px) saturate(1.4)` sobre as cenas.
final vidroEscuro = ui.ImageFilter.compose(
  outer: const ColorFilter.matrix(_saturado),
  inner: ui.ImageFilter.blur(sigmaX: 26, sigmaY: 26, tileMode: TileMode.mirror),
);
// saturate(1.4), com os pesos do CSS
const _s = 1.4;
const _saturado = <double>[
  .213 + .787 * _s, .715 - .715 * _s, .072 - .072 * _s, 0, 0, //
  .213 - .213 * _s, .715 + .285 * _s, .072 - .072 * _s, 0, 0, //
  .213 - .213 * _s, .715 - .715 * _s, .072 + .928 * _s, 0, 0, //
  0, 0, 0, 1, 0,
];

/// `text-wrap: balance`: a caixa mais estreita que não muda o número de linhas.
class TextoEquilibrado extends StatelessWidget {
  const TextoEquilibrado(this.texto, this.estilo, {super.key, this.linhas = 2});
  final String texto;
  final TextStyle estilo;
  final int linhas;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final p = TextPainter(
        text: TextSpan(text: texto, style: estilo),
        maxLines: linhas,
        ellipsis: '…',
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: c.maxWidth);
      final n = p.computeLineMetrics().length;
      var a = 0.0, b = c.maxWidth;
      if (n > 1 && b.isFinite && !p.didExceedMaxLines) {
        while (b - a > 1) {
          final m = (a + b) / 2;
          p.layout(maxWidth: m);
          (p.computeLineMetrics().length > n || p.didExceedMaxLines) ? a = m : b = m;
        }
      }
      p.dispose();
      return ConstrainedBox(
        constraints: BoxConstraints(maxWidth: b.ceilToDouble()),
        child: Text(texto, maxLines: linhas, overflow: TextOverflow.ellipsis, style: estilo),
      );
    },
  );
}

/// Largura de [t] numa linha.
double larguraDe(String t, TextStyle estilo, [TextScaler escala = TextScaler.noScaling]) {
  final p = TextPainter(
    text: TextSpan(text: t, style: estilo),
    textDirection: TextDirection.ltr,
    textScaler: escala,
  )..layout();
  final w = p.width;
  p.dispose();
  return w;
}
