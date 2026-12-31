import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../pele.dart';

// saturate(1.4), com os pesos do CSS
const _s = 1.4;
const _saturado = <double>[
  .213 + .787 * _s, .715 - .715 * _s, .072 - .072 * _s, 0, 0, //
  .213 - .213 * _s, .715 + .285 * _s, .072 - .072 * _s, 0, 0, //
  .213 - .213 * _s, .715 - .715 * _s, .072 + .928 * _s, 0, 0, //
  0, 0, 0, 1, 0,
];

/// A mesma conta numa cor só, para o que é liso e dispensa o desfoque.
Color saturada(Color c) {
  double v(int l) => (_saturado[l] * c.r + _saturado[l + 1] * c.g + _saturado[l + 2] * c.b).clamp(0, 1);
  return Color.from(alpha: c.a, red: v(0), green: v(5), blue: v(10));
}

/// A cena como `backdrop-filter: blur(26px) saturate(1.4)` a mostraria.
///
/// É uma imagem pequena feita uma vez, não um desfoque do que está atrás:
/// o motor amplia esse desfoque sem suavizar quando há correção de cor junto
/// (aparecem quadrados de 8 px), mistura o que passa da borda e pede uma
/// cópia da janela inteira a cada quadro.
class CenaEmbacada extends StatefulWidget {
  const CenaEmbacada(this.obra, this.tamanho, {super.key});
  final Titulo obra;

  /// O da cena de verdade, em pontos.
  final Size tamanho;

  @override
  State<CenaEmbacada> createState() => _CenaEmbacadaState();
}

class _CenaEmbacadaState extends State<CenaEmbacada> {
  static const _menor = 8.0;
  ui.Image? _pronta;
  ImageStream? _fluxo;
  late final _ouvinte = ImageStreamListener((i, _) {
    setState(() => _desenha(i.image));
    i.dispose();
  }, onError: (_, _) {});

  @override
  void initState() {
    super.initState();
    _faz();
  }

  @override
  void didUpdateWidget(CenaEmbacada old) {
    super.didUpdateWidget(old);
    if (old.tamanho != widget.tamanho || old.obra.cor != widget.obra.cor || old.obra.fundo != widget.obra.fundo) _faz();
  }

  void _faz() {
    _fluxo?.removeListener(_ouvinte);
    _fluxo = null;
    final f = widget.obra.fundo;
    if (f == null || _pronta == null) _desenha(null);
    if (f == null) return;
    final l = math.max(1, (widget.tamanho.width / _menor).ceil());
    _fluxo = ResizeImage(FileImage(File(f)), width: l, policy: ResizeImagePolicy.fit).resolve(ImageConfiguration.empty)
      ..addListener(_ouvinte);
  }

  void _desenha(ui.Image? im) {
    final t = Size(
      math.max(1, (widget.tamanho.width / _menor).roundToDouble()),
      math.max(1, (widget.tamanho.height / _menor).roundToDouble()),
    );
    final area = Offset.zero & t, g = ui.PictureRecorder();
    final c = Canvas(g)
      ..clipRect(area)
      ..saveLayer(
        area,
        Paint()
          ..imageFilter = ui.ImageFilter.blur(sigmaX: 26 / _menor, sigmaY: 26 / _menor, tileMode: TileMode.clamp)
          ..colorFilter = const ColorFilter.matrix(_saturado),
      );
    if (im == null) {
      PintaCena(widget.obra.cor).paint(c, t);
    } else {
      paintImage(canvas: c, rect: area, image: im, fit: BoxFit.cover);
    }
    c.restore();
    final p = g.endRecording();
    _pronta?.dispose();
    _pronta = p.toImageSync(t.width.toInt(), t.height.toInt());
    p.dispose();
  }

  @override
  void dispose() {
    _fluxo?.removeListener(_ouvinte);
    _pronta?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RawImage(
    image: _pronta,
    width: widget.tamanho.width,
    height: widget.tamanho.height,
    fit: BoxFit.fill,
    filterQuality: FilterQuality.medium,
  );
}
