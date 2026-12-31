import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'itens.dart';

/// Os itens em grupos já gravados: mexer em um só regrava o grupo dele, e o
/// que está fora da tela não é pintado.
class TintaDaLousa {
  static const _n = 32;
  final _grupos = <_Grupo>[];
  int _escondido = -1;

  void veste(List<ItemLousa> l, {int escondido = -1}) {
    final k = (l.length + _n - 1) ~/ _n;
    while (_grupos.length > k) {
      _grupos.removeLast().solta();
    }
    for (var g = 0; g < k; g++) {
      final a = g * _n, z = math.min(l.length, a + _n);
      if (g == _grupos.length) _grupos.add(_Grupo());
      final q = _grupos[g], muda = escondido != _escondido && ((escondido >= a && escondido < z) || (_escondido >= a && _escondido < z));
      var igual = !muda && q.itens.length == z - a;
      for (var i = a; igual && i < z; i++) {
        igual = identical(q.itens[i - a], l[i]);
      }
      if (!igual) q.veste(l.sublist(a, z), escondido - a);
    }
    _escondido = escondido;
  }

  void pinta(Canvas c, Rect vista) {
    for (final g in _grupos) {
      if (g.alcance.overlaps(vista)) c.drawPicture(g.foto);
    }
  }

  void solta() {
    for (final g in _grupos) {
      g.solta();
    }
    _grupos.clear();
  }
}

class _Grupo {
  List<ItemLousa> itens = const [];
  late Rect alcance;
  int _sem = -1;
  ui.Picture? _foto;

  void veste(List<ItemLousa> l, int sem) {
    solta();
    itens = l;
    _sem = sem;
    alcance = l.map((i) => i.alcance).reduce((a, b) => a.expandToInclude(b));
  }

  ui.Picture get foto => _foto ??= () {
    final r = ui.PictureRecorder(), c = Canvas(r);
    for (final (i, x) in itens.indexed) {
      x.pinta(c, semTexto: i == _sem);
    }
    return r.endRecording();
  }();

  void solta() {
    _foto?.dispose();
    _foto = null;
  }
}

/// Onde a tela está: um ponto do mundo aparece em `ponto * z + (tx, ty)`.
class Camera extends ChangeNotifier {
  double z = 1, tx = 0, ty = 0;
  void poe(double z, double tx, double ty) {
    this
      ..z = z
      ..tx = tx
      ..ty = ty;
    notifyListeners();
  }

  void anda(Offset d) => poe(z, tx + d.dx, ty + d.dy);
  Offset mundo(Offset p) => Offset((p.dx - tx) / z, (p.dy - ty) / z);

  /// Muda o zoom mantendo parado o que está embaixo de [p].
  void zoom(double para, Offset p) {
    final n = para.clamp(.2, 4.0);
    poe(n, p.dx - (p.dx - tx) * n / z, p.dy - (p.dy - ty) * n / z);
  }
}

class PintorLousa extends CustomPainter {
  PintorLousa(this.cam, this.tinta, this.moldura, this.versao) : super(repaint: cam);
  final Camera cam;
  final TintaDaLousa tinta;

  /// Volta do item escolhido, no mundo.
  final Rect? moldura;
  final int versao;

  @override
  void paint(Canvas c, Size s) {
    final z = cam.z;
    if (26 * z > 8) pintaPontos(c, Offset.zero & s, 26 * z, Offset(cam.tx + 13 * z, cam.ty + 13 * z), raio: 1.25, cor: const Color(0xffd3d7e0));
    c
      ..save()
      ..translate(cam.tx, cam.ty)
      ..scale(z);
    tinta.pinta(c, Rect.fromPoints(cam.mundo(Offset.zero), cam.mundo(s.bottomRight(Offset.zero))));
    c.restore();
    if (moldura case final m?) {
      final r = m.inflate(8);
      c.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(r.left * z + cam.tx, r.top * z + cam.ty, r.width * z, r.height * z), Radius.circular(18 * z)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0xff4f86de),
      );
    }
  }

  @override
  bool shouldRepaint(PintorLousa old) => old.versao != versao || old.moldura != moldura;
}
