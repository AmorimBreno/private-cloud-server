import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/cena/tela3d.dart';

/// Com CENA definida, redesenha a cena gravada do design (quadros.json e as
/// texturas) e grava as imagens para comparar com as do WebGL.
void main() {
  final pasta = Platform.environment['CENA'];
  testWidgets('cena gravada do mergulho', skip: pasta == null, (t) async {
    await t.runAsync(() async {
      final tela = await Tela3D.carrega();
      final tx = <ui.Image>[];
      for (var i = 0; i < 9; i++) {
        final c = await ui.instantiateImageCodec(
          File('$pasta/tx$i.png').readAsBytesSync(),
        );
        tx.add((await c.getNextFrame()).image);
      }
      final quadros =
          jsonDecode(File('$pasta/quadros.json').readAsStringSync()) as List;
      for (var n = 0; n < quadros.length; n++) {
        final f = quadros[n] as Map;
        final w = (f['W'] as num).toDouble(), h = (f['H'] as num).toDouble();
        final g = ui.PictureRecorder();
        final c = Canvas(g);
        tela.comeca(
          c,
          (f['cx'] as num).toDouble(),
          (f['cy'] as num).toDouble(),
          1,
        );
        (double, double, double) v3(Object? l) {
          final v = (l! as List).cast<num>();
          return (v[0].toDouble(), v[1].toDouble(), v[2].toDouble());
        }

        for (final q in f['q'] as List) {
          List<double> l(String k) => ((q as Map)[k] as List)
              .map((x) => (x as num).toDouble())
              .toList();
          final uv = l('L'), k = l('K'), a = l('A'), cor = l('C');
          final reta = (q as Map)['R'] as List?;
          c.save();
          if (reta != null) c.clipPath(_aquem(l('R'), w, h));
          tela.face(
            Face3D(v3(q['o']), v3(q['u']), v3(q['v'])),
            (q['a'] as num).toDouble(),
            (q['b'] as num).toDouble(),
            Material3D.values[k[0].toInt()],
            opacidade: k[2],
            textura: k[1] < 0 ? null : tx[k[1].toInt()],
            lx: uv[0],
            ly: uv[1],
            lw: uv[2],
            lh: uv[3], //
            a0: a[0],
            a1: a[1],
            a2: a[2],
            a3: a[3] < -.5 ? 0 : a[3], //
            r: cor[0],
            g: cor[1],
            b: cor[2],
            ca: cor[3], //
            folhas: k[3],
            reflexo: a[3] < -.5 ? -a[3] : 0,
          );
          c.restore();
        }
        final im = await g.endRecording().toImage(w.toInt(), h.toInt());
        final d = await im.toByteData(format: ui.ImageByteFormat.png);
        File('$pasta/app-$n.png').writeAsBytesSync(d!.buffer.asUint8List());
      }
    });
  });
}

/// O lado de cá da reta a·x + b·(h − y) + c ≥ 0, a borda do vidro.
Path _aquem(List<double> r, double w, double h) {
  double y(double x) => h + (r[0] * x + r[2]) / r[1];
  return Path()
    ..moveTo(-50, y(-50))
    ..lineTo(w + 50, y(w + 50))
    ..lineTo(w + 50, -5000)
    ..lineTo(-50, -5000)
    ..close();
}
