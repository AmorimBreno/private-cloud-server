import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../nucleo/nucleo.dart';

/// A cor que segura o lugar da imagem até ela chegar.
const corBase = Color(0xffe4e6ee);

/// Tamanho da capa de um arquivo na grade.
Size tamanhoPrevia(ItemArquivo i) {
  final w = i.largura, h = i.altura;
  final deitado = w == null || h == null || w >= h;
  switch (i.tipo) {
    case TipoItem.imagem:
      if (w == null || h == null || w <= 0 || h <= 0) return const Size(148, 111);
      return applyBoxFit(BoxFit.contain, Size(w.toDouble(), h.toDouble()), const Size(148, 115)).destination;
    case TipoItem.video:
      return deitado ? const Size(148, 100) : const Size(86, 113);
    case TipoItem.audio:
      return const Size(104, 104);
    default:
      return const Size(86, 113);
  }
}

/// Lado pedido ao núcleo: poucos tamanhos, para a mesma imagem servir a mais
/// de um lugar.
int ladoPrevia(Size t, double densidade) {
  final px = t.longestSide * densidade;
  return px <= 160
      ? 160
      : px <= 320
      ? 320
      : px <= 640
      ? 640
      : 1280;
}

/// Capa de um arquivo: a cor de base (ou o desenho do tipo) aparece já no
/// primeiro quadro e a miniatura entra por cima quando chegar.
class Previa extends StatelessWidget {
  const Previa({
    super.key,
    required this.nucleo,
    required this.item,
    required this.tamanho,
    required this.raio,
    this.sombra = const (4, 8, .16),
  });
  final Nucleo nucleo;
  final ItemArquivo item;
  final Size tamanho;
  final double raio;

  /// `drop-shadow(0 y sigma rgba(20,24,40,alfa))`. Nula: sem sombra.
  final (double, double, double)? sombra;

  static bool temMiniatura(ItemArquivo i) => switch (i.tipo) {
    TipoItem.imagem || TipoItem.video || TipoItem.pdf => true,
    _ => false,
  };

  @override
  Widget build(BuildContext context) {
    final base = CustomPaint(size: tamanho, painter: PintorCapa(item.tipo, raio, sombra));
    if (!temMiniatura(item)) return base;
    final lado = ladoPrevia(tamanho, MediaQuery.devicePixelRatioOf(context));
    return Stack(
      children: [
        base,
        ClipRRect(
          borderRadius: BorderRadius.circular(raio),
          child: Image(
            image: ImagemMiniatura.de(nucleo, item, lado: lado),
            width: tamanho.width,
            height: tamanho.height,
            fit: BoxFit.cover,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => const SizedBox(),
          ),
        ),
      ],
    );
  }
}

/// O desenho de cada tipo, no vocabulário do visualizador do design: folha
/// branca com linhas, planilha com cabeçalho lilás, barras de som, tela com
/// o triângulo.
class PintorCapa extends CustomPainter {
  const PintorCapa(this.tipo, this.raio, this.sombra);
  final TipoItem tipo;
  final double raio;
  final (double, double, double)? sombra;

  static const _linha = Color(0xffdfe1e8), _lilas = Color(0xff9d7fdc), _cabeca = Color(0xfff1ecfb);

  @override
  void paint(Canvas canvas, Size s) {
    final caixa = RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(raio));
    if (sombra case (final y, final sigma, final a)?) {
      canvas.drawRRect(
        caixa.shift(Offset(0, y)),
        Paint()
          ..color = Color.fromRGBO(20, 24, 40, a)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma),
      );
    }
    final papel = switch (tipo) {
      TipoItem.imagem || TipoItem.video => corBase,
      TipoItem.audio => _cabeca,
      _ => const Color(0xffffffff),
    };
    canvas.drawRRect(caixa, Paint()..color = papel);
    canvas.save();
    canvas.clipRRect(caixa);
    final u = s.width / 86;
    void barra(double x, double y, double w, double h, [Color c = _linha]) => canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(x * u, y * u, w * u, h * u), Radius.circular(h * u / 2)),
      Paint()..color = c,
    );
    switch (tipo) {
      case TipoItem.imagem:
        break;
      case TipoItem.video:
        final r = s.shortestSide * .16;
        canvas.drawPath(
          Path()
            ..moveTo(s.width / 2 - r * .7, s.height / 2 - r)
            ..lineTo(s.width / 2 + r, s.height / 2)
            ..lineTo(s.width / 2 - r * .7, s.height / 2 + r)
            ..close(),
          Paint()..color = const Color(0xffa7abb5),
        );
      case TipoItem.audio:
        final p = Paint()..color = _lilas;
        for (var k = 0; k < 9; k++) {
          final h = s.height * (.14 + .42 * math.sin(k * .7 + 1).abs());
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset(s.width * (.18 + k * .08), s.height / 2), width: s.width * .04, height: h),
              Radius.circular(s.width * .02),
            ),
            p,
          );
        }
      case TipoItem.planilha:
        canvas.drawRect(Rect.fromLTWH(0, 0, s.width, 20 * u), Paint()..color = _cabeca);
        for (var l = 0; l < 7; l++) {
          for (var c = 0; c < 3; c++) {
            barra(10 + c * 24, 9.0 + l * 15, 16, 4, l == 0 ? const Color(0xffcbbcf3) : _linha);
          }
        }
      case TipoItem.compactado:
        for (var l = 0; l < 6; l++) {
          barra(10, 14.0 + l * 16, 8, 8, const Color(0xffcbbcf3));
          barra(24, 16.0 + l * 16, 30 + (l * 13 % 20), 4);
        }
      default:
        barra(10, 12, 44, 6, const Color(0xffc3c7d2));
        for (var l = 0; l < 9; l++) {
          barra(10, 27.0 + l * 8.5 + (l > 4 ? 5 : 0), l % 5 == 4 ? 30 : 52.0 + (l * 17 % 14), 3.6);
        }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(PintorCapa v) => v.tipo != tipo || v.raio != raio || v.sombra != sombra;
}
