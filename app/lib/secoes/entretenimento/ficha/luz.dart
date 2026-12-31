import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../pele.dart';
import 'cores.dart';

/// A luz que a obra joga na página: a imagem dela numa figura minúscula,
/// borrada uma vez só e esticada.
class LuzDaObra extends StatefulWidget {
  const LuzDaObra({super.key, required this.obra, required this.clara});
  final Titulo obra;

  /// Fundo claro, dos livros.
  final bool clara;

  @override
  State<LuzDaObra> createState() => _LuzDaObraState();
}

class _LuzDaObraState extends State<LuzDaObra> {
  ui.Image? _luz;

  @override
  void initState() {
    super.initState();
    final o = widget.obra, arquivo = widget.clara ? o.capa : o.fundo;
    _desenha(null);
    if (arquivo != null) _le(arquivo);
  }

  Future<void> _le(String caminho) async {
    try {
      final c = await ui.instantiateImageCodec(await File(caminho).readAsBytes(), targetWidth: 212);
      final q = await c.getNextFrame();
      c.dispose();
      if (mounted) setState(() => _desenha(q.image));
      q.image.dispose();
    } catch (_) {
      // sem a imagem, fica a luz da cor
    }
  }

  void _desenha(ui.Image? im) {
    const area = Rect.fromLTWH(0, 0, 160, 125);
    final g = ui.PictureRecorder(), c = Canvas(g), o = widget.obra;
    if (im == null && widget.clara) {
      c.drawRect(
        area,
        Paint()..shader = ui.Gradient.linear(Offset.zero, const Offset(160, 125), [clara(o.cor, .6), corDe(o.cor)]),
      );
    } else {
      c
        ..clipRect(area)
        ..saveLayer(
          area,
          Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: 17, sigmaY: 17, tileMode: TileMode.clamp),
        )
        ..translate(-26, -26);
      if (im == null) {
        PintaCena(o.cor).paint(c, const Size(212, 177));
      } else {
        paintImage(canvas: c, rect: const Rect.fromLTWH(0, 0, 212, 177), image: im, fit: BoxFit.fill);
      }
      c.restore();
    }
    final p = g.endRecording();
    _luz?.dispose();
    _luz = p.toImageSync(160, 125);
    p.dispose();
  }

  @override
  void dispose() {
    _luz?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _Luz(_luz!, widget.clara), child: const SizedBox.expand());
}

class _Luz extends CustomPainter {
  const _Luz(this.im, this.clara);
  final ui.Image im;
  final bool clara;

  @override
  void paint(Canvas canvas, Size s) {
    final r = Offset.zero & s;
    final p = Paint()
      ..filterQuality = FilterQuality.medium
      ..color = Color.fromRGBO(0, 0, 0, clara ? .42 : .34);
    if (clara) {
      canvas.drawImageRect(im, const Rect.fromLTWH(0, 0, 160, 125), r, p);
      return;
    }
    // na ficha escura a luz só aparece abaixo da cena
    final y = s.width * .5625 > s.height * .66 ? s.width * .5625 : s.height * .66;
    if (y >= s.height) return;
    canvas
      ..saveLayer(r, Paint())
      ..drawImageRect(im, const Rect.fromLTWH(0, 0, 160, 125), r, p)
      ..drawRect(
        r,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = ui.Gradient.linear(
            Offset(0, y),
            Offset(0, y + s.height * .26),
            const [Color(0x00000000), Color(0xff000000)],
          ),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_Luz old) => old.im != im;
}
