import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../casca/css.dart';
import '../casca/toque.dart' show pintaSombraFora;
import '../dados/envios.dart';
import '../nucleo/nucleo.dart';
import '../secoes/arquivos/previa.dart';

/// A miniatura que enche de cor, de baixo para cima, conforme o arquivo sobe.
/// O que não tem foto aparece como uma folha.
class MiniaturaEnvio extends StatefulWidget {
  const MiniaturaEnvio({super.key, required this.nucleo, required this.envio, required this.lado, required this.raio});
  final Nucleo nucleo;
  final Envio envio;
  final double lado, raio;

  @override
  State<MiniaturaEnvio> createState() => _MiniaturaEnvioState();
}

class _MiniaturaEnvioState extends State<MiniaturaEnvio> with SingleTickerProviderStateMixin {
  late final _cheia = ValorCss(this, widget.envio.parte);
  final _foto = ValueNotifier<ui.Image?>(null);
  ImageInfo? _info;
  ImageStream? _fluxo;
  late final _ouvinte = ImageStreamListener((i, _) {
    _info?.dispose();
    _info = i;
    _foto.value = i.image;
  }, onError: (_, _) {});
  bool _folha = false;

  @override
  void initState() {
    super.initState();
    widget.envio.addListener(_mudou);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _pede();
  }

  @override
  void didUpdateWidget(MiniaturaEnvio v) {
    super.didUpdateWidget(v);
    if (v.envio == widget.envio) return;
    v.envio.removeListener(_mudou);
    widget.envio.addListener(_mudou);
    _larga();
    _cheia.vai(widget.envio.parte, ms: 0, pula: true);
    _pede();
  }

  void _pede() {
    final i = widget.envio.item;
    if (i == null || _fluxo != null) return;
    _folha = !Previa.temMiniatura(i) || i.tipo == TipoItem.pdf;
    if (_folha) return;
    final densidade = MediaQuery.devicePixelRatioOf(context);
    _fluxo = ImagemMiniatura.de(widget.nucleo, i, lado: ladoPrevia(Size.square(widget.lado), densidade))
        .resolve(createLocalImageConfiguration(context))
      ..addListener(_ouvinte);
  }

  void _larga() {
    _fluxo?.removeListener(_ouvinte);
    _fluxo = null;
    _info?.dispose();
    _info = null;
    _foto.value = null;
  }

  void _mudou() {
    if (_fluxo == null && !_folha && widget.envio.item != null) setState(_pede);
    _cheia.vai(widget.envio.parte, ms: 500, curva: Curves.linear, pula: semMovimento(context));
  }

  @override
  void dispose() {
    widget.envio.removeListener(_mudou);
    _larga();
    _foto.dispose();
    _cheia.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: Size.square(widget.lado),
      painter: _folha ? _Folha(widget.raio) : _Enche(_foto, _cheia, widget.raio),
    ),
  );
}

void _caixa(Canvas canvas, Size s, double raio) {
  final r = RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(raio));
  pintaSombraFora(
    canvas,
    Offset.zero & s,
    Path()..addRRect(r),
    const Color.fromRGBO(30, 34, 50, .14),
    4,
    const Offset(0, 1),
  );
  canvas.drawRRect(r, Paint()..color = const Color(0xffffffff));
}

class _Enche extends CustomPainter {
  _Enche(this.foto, this.cheia, this.raio) : super(repaint: Listenable.merge([foto, cheia]));
  final ValueNotifier<ui.Image?> foto;
  final ValorCss cheia;
  final double raio;

  // grayscale(1)
  static const _cinza = ColorFilter.matrix([
    .2126, .7152, .0722, 0, 0, //
    .2126, .7152, .0722, 0, 0, //
    .2126, .7152, .0722, 0, 0, //
    0, 0, 0, 1, 0, //
  ]);

  @override
  void paint(Canvas canvas, Size s) {
    _caixa(canvas, s, raio);
    final p = cheia.value.clamp(0.0, 1.0);
    final f = foto.value;
    canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(raio)));
    final tudo = Offset.zero & s, cor = Rect.fromLTRB(0, s.height * (1 - p), s.width, s.height);
    if (f == null) {
      canvas
        ..drawRect(tudo, Paint()..color = corBase)
        ..drawRect(cor, Paint()..color = const Color(0xffa7abb5));
      return;
    }
    final de = Size(f.width.toDouble(), f.height.toDouble());
    final corte = Alignment.center.inscribe(applyBoxFit(BoxFit.cover, de, s).source, Offset.zero & de);
    if (p < 1) {
      canvas.drawImageRect(
        f,
        corte,
        tudo,
        Paint()
          ..filterQuality = FilterQuality.medium
          ..colorFilter = _cinza
          ..color = const Color.fromRGBO(0, 0, 0, .32),
      );
    }
    if (p > 0) {
      canvas
        ..clipRect(cor)
        ..drawImageRect(f, corte, tudo, Paint()..filterQuality = FilterQuality.medium);
    }
  }

  @override
  bool shouldRepaint(_Enche v) => v.foto != foto || v.cheia != cheia || v.raio != raio;
}

/// A folha: um título azul e três linhas.
class _Folha extends CustomPainter {
  const _Folha(this.raio);
  final double raio;
  @override
  void paint(Canvas canvas, Size s) {
    _caixa(canvas, s, raio);
    canvas
      ..translate(s.width * .2, s.height * .2)
      ..scale(s.width * .6 / 18);
    void barra(double x, double y, double w, double h, Color c) => canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(h / 2)),
      Paint()..color = c,
    );
    const risco = Color.fromRGBO(22, 24, 29, .2);
    barra(1, 1.5, 8, 3, const Color(0xff5b97ee));
    barra(1, 7, 16, 2, risco);
    barra(1, 10.8, 16, 2, risco);
    barra(1, 14.6, 10, 2, risco);
  }

  @override
  bool shouldRepaint(_Folha v) => v.raio != raio;
}

/// A mesma folha, solta: o cabeçalho do conflito também usa.
class FolhaDocumento extends StatelessWidget {
  const FolhaDocumento({super.key, required this.lado, this.raio = 8});
  final double lado, raio;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(lado), painter: _Folha(raio));
}
