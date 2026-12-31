import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../comum/efeitos.dart';
import '../movimento/transicao.dart';
import 'css.dart';

/// Os jeitos de trocar o que está à vista.
enum Jeito {
  /// De Arquivos para uma seção alta: o painel sobe até as abas.
  sobe(640),

  /// De uma seção alta para Arquivos: o painel desce.
  desce(520),

  /// Entre seções altas: a velha apaga e a nova acende.
  simples(230),

  /// Outra aba: tudo já está no lugar e o conteúdo só aparece.
  aba(200);

  const Jeito(this.dura);
  final double dura;
}

/// Medidas fixas da moldura.
abstract final class Medidas {
  static const alto = 56.0; // topo do painel numa seção alta
  static const baixo = 144.0; // topo do painel em Arquivos
  static const aberta = 232.0;
  static const recolhida = 64.0;
  static const raio = 28.0;
  static const desce = baixo - alto;
}

double _entraSai(double x) {
  final u = x.clamp(0.0, 1.0);
  return u < .5 ? 8 * u * u * u * u : 1 - math.pow(-2 * u + 2, 4) / 2;
}

/// A troca em curso: diz, para cada instante, onde está cada peça.
class Troca {
  const Troca(this.jeito);
  final Jeito jeito;
  bool get sobe => jeito == Jeito.sobe;

  /// A borda do painel se mexe.
  bool get molda => jeito == Jeito.sobe || jeito == Jeito.desce;

  /// Altura da borda de cima. O meio puxa, a direita vai atrás e o canto
  /// arredondado chega por último: cada um pergunta com o seu [atraso].
  double borda(double t0, double atraso, double fundo) {
    final t = t0 - atraso;
    if (sobe) {
      const a = 190.0;
      return t < a
          ? mistura(
              Medidas.baixo,
              Medidas.baixo + fundo,
              math.sin((t / a).clamp(0.0, 1.0) * math.pi / 2),
            )
          : mistura(
              Medidas.baixo + fundo,
              Medidas.alto,
              _entraSai((t - a) / (jeito.dura - a - 70)),
            );
    }
    return mistura(
      Medidas.alto,
      Medidas.baixo,
      _entraSai(t / (jeito.dura - 70)),
    );
  }

  /// As linhas de caminho e comandos: opacidade e deslocamento da linha [i].
  (double, double) linha(double t, int i) {
    if (sobe) {
      final p = trecho(t, 170, curva: const Cubic(.4, 0, 1, 1));
      return (1 - p, (8 + i * 4) * p);
    }
    if (jeito == Jeito.simples) return (0, 0);
    if (jeito == Jeito.aba) return (aparece(t), 0);
    final p = trecho(t, 240, atraso: 270, curva: curvaPadrao);
    return (p, -8 * (1 - p));
  }

  /// Quanto a lista de seções está fora do lugar.
  double nav(double t) {
    const c = Cubic(.65, 0, .25, 1);
    switch (jeito) {
      case Jeito.simples || Jeito.aba:
        return 0;
      case Jeito.desce:
        return -32 * (1 - trecho(t, 420, curva: c));
      case Jeito.sobe:
        final p = trecho(t, 610, curva: c);
        return p < .36
            ? mistura(32, 39, const Cubic(.3, 0, .3, 1).transform(p / .36))
            : mistura(
                39,
                0,
                const Cubic(.6, 0, .25, 1).transform((p - .36) / .64),
              );
    }
  }

  /// Opacidade e descida da página que chega.
  (double, double) chega(double t) {
    switch (jeito) {
      case Jeito.sobe:
        final p = trecho(t, 400, atraso: 170, curva: curvaPadrao);
        return (p, 34 * (1 - p));
      case Jeito.desce:
        return (trecho(t, 260, atraso: 200, curva: Curves.easeOut), 0);
      case Jeito.simples:
        return (trecho(t, 180, atraso: 50, curva: Curves.easeOut), 0);
      case Jeito.aba:
        return (aparece(t), 0);
    }
  }

  static double aparece(double t) => trecho(t, Jeito.aba.dura, curva: Curves.easeOut);

  /// Opacidade da foto da página que sai.
  double velha(double t) =>
      1 -
      switch (jeito) {
        Jeito.sobe => trecho(t, 200, curva: Curves.easeOut),
        Jeito.desce => trecho(t, 180, curva: Curves.easeOut),
        Jeito.simples => trecho(t, 120, curva: curvaSaida),
        Jeito.aba => 1,
      };

  /// A borda de cima do painel neste instante, aberta embaixo.
  Path cima(double t, double x0, Size s) {
    final m = borda(t, 0, 20), d = borda(t, 26, 12), e = borda(t, 52, 12);
    const r = Medidas.raio;
    final x = x0 + .5, w = s.width, cy = 2 * m - (e + d) / 2;
    return Path()
      ..moveTo(x, s.height + 2)
      ..lineTo(x, e + r)
      ..quadraticBezierTo(x, e, x + r, e)
      ..quadraticBezierTo((x + r + w) / 2, cy, w, d);
  }

  /// O recorte do conteúdo, que acompanha a borda.
  Path corte(double t, double x0, Size s) {
    final m = borda(t, 0, 20), d = borda(t, 26, 12), e = borda(t, 52, 12);
    const r = Medidas.raio;
    final w = s.width, cy = 2 * m - (e + d) / 2;
    return Path()
      ..moveTo(x0, s.height)
      ..lineTo(x0, e + r)
      ..quadraticBezierTo(x0, e, x0 + r, e)
      ..quadraticBezierTo(x0 + (r + w - x0) / 2, cy, w, d)
      ..lineTo(w, s.height)
      ..close();
  }
}

/// Pinta o painel branco translúcido: parado, um retângulo com o canto
/// arredondado; na troca, a forma que puxa.
class PintorPainel extends CustomPainter {
  PintorPainel({
    required this.tempo,
    required this.lado,
    required this.alta,
    required this.troca,
    this.leves = false,
  }) : super(repaint: Listenable.merge([tempo, lado]));

  final LinhaTempo tempo;
  final ValueListenable<double> lado;
  final bool alta;
  final Troca? troca;
  final bool leves;

  Color get _fundo =>
      leves ? Efeitos.painel : const Color.fromRGBO(255, 255, 255, .62);
  static const _sombra = Color.fromRGBO(30, 34, 50, .09);

  @override
  void paint(Canvas canvas, Size s) {
    final x = larguraLado(lado.value), t = troca;
    canvas.clipRect(Offset.zero & s);
    if (tempo.anda && t != null && t.molda) {
      final cima = t.cima(tempo.value, x, s);
      final corpo = Path.from(cima)
        ..lineTo(s.width, s.height + 2)
        ..close();
      final fio = Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color.fromRGBO(255, 255, 255, .95);
      // `drop-shadow`: a sombra nasce do que está pintado e fica por baixo.
      final sigma = const MaskFilter.blur(BlurStyle.normal, 12);
      canvas
        ..drawPath(
          corpo,
          Paint()
            ..color = _sombra.withValues(alpha: .09 * .62)
            ..maskFilter = sigma,
        )
        ..drawPath(corpo, Paint()..color = _fundo)
        ..drawPath(cima, fio);
      return;
    }
    final y = alta ? Medidas.alto : Medidas.baixo;
    final area = Rect.fromLTRB(x, y, s.width, s.height);
    final fora = Path()
      ..addRRect(
        RRect.fromRectAndCorners(
          area,
          topLeft: const Radius.circular(Medidas.raio),
        ),
      );
    final dentro = Path()
      ..addRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(x + 1, y + 1, s.width, s.height),
          topLeft: const Radius.circular(Medidas.raio - 1),
        ),
      );
    canvas
      ..save()
      ..clipPath(
        Path.combine(
          PathOperation.difference,
          Path()..addRect(area.inflate(48)),
          fora,
        ),
      )
      ..drawPath(
        fora,
        Paint()
          ..color = _sombra
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
      )
      ..restore()
      ..drawPath(fora, Paint()..color = _fundo)
      ..drawPath(
        Path.combine(PathOperation.difference, fora, dentro),
        Paint()..color = const Color.fromRGBO(255, 255, 255, .9),
      );
  }

  @override
  bool shouldRepaint(PintorPainel v) =>
      v.alta != alta || v.troca != troca || v.leves != leves;
}

double larguraLado(double recolhe) =>
    mistura(Medidas.aberta, Medidas.recolhida, recolhe);

/// O recorte do conteúdo do painel, em coordenadas da janela.
class CortePainel extends CustomClipper<Path> {
  CortePainel({
    required this.tempo,
    required this.lado,
    required this.alta,
    required this.troca,
  }) : super(reclip: Listenable.merge([tempo, lado]));

  final LinhaTempo tempo;
  final ValueListenable<double> lado;
  final bool alta;
  final Troca? troca;

  @override
  Path getClip(Size s) {
    final x = larguraLado(lado.value), t = troca;
    if (tempo.anda && t != null && t.molda) {
      return t.corte(tempo.value, x, s);
    }
    final y = alta ? Medidas.alto : Medidas.baixo;
    return Path()..addRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTRB(x + 1, y + 1, s.width, s.height),
        topLeft: const Radius.circular(Medidas.raio - 1),
      ),
    );
  }

  @override
  bool shouldReclip(CortePainel v) => v.alta != alta || v.troca != troca;
}

/// Camada da página à vista, que sabe virar foto sem repintar nada.
class Fotografavel extends SingleChildRenderObjectWidget {
  const Fotografavel({super.key, super.child});
  @override
  RenderFotografavel createRenderObject(BuildContext context) =>
      RenderFotografavel();
}

class RenderFotografavel extends RenderRepaintBoundary {
  /// A última imagem pintada, direto da placa de vídeo.
  ui.Image? foto(double densidade) {
    final c = layer;
    if (c is! OffsetLayer || !hasSize || size.isEmpty) return null;
    return c.toImageSync(Offset.zero & size, pixelRatio: densidade);
  }
}
