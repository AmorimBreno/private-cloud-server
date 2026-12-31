import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'capas.dart';
import 'enfeite_contrato.dart';
import 'faces.dart';
import 'tela3d.dart';

/// O desenho guardado de um enfeite: serve ao reflexo e a quem está parado.
class _Foto {
  ui.Image? imagem;
  double escala = 0;
  int versao = -1;

  /// Quadros seguidos sem mudar.
  int parado = 0;
  int quadro = 0;
}

/// Põe as [Faces] de um quadro no canvas, na ordem em que vieram.
class PintorDeCena {
  PintorDeCena(this.tela, this.capas);
  final Tela3D tela;
  final Capas capas;
  final Map<Enfeite, _Foto> _fotos = {};
  int _quadro = 0;

  /// Faces pintadas no último quadro.
  int faces = 0;

  static final ui.Paint _luzTampo = ui.Paint()
    ..shader = ui.Gradient.linear(ui.Offset.zero, const ui.Offset(0, 1), const [
      ui.Color(0x00ffffff),
      ui.Color(0xf2ffffff),
    ]);
  static final ui.Paint _luzBorda = ui.Paint()
    ..shader = ui.Gradient.linear(ui.Offset.zero, const ui.Offset(0, 1), const [
      ui.Color(0xffffffff),
      ui.Color(0x8cffffff),
    ]);
  static final ui.Paint _clarao = ui.Paint()
    ..shader = ui.Gradient.radial(const ui.Offset(.5, .6), .5, const [
      ui.Color(0xf2ffffff),
      ui.Color(0x00ffffff),
    ]);
  final ui.Paint _tintaFoto = ui.Paint()
    ..filterQuality = ui.FilterQuality.medium;
  static const _um = ui.Rect.fromLTWH(0, 0, 1, 1);

  /// Pinta [f] com a origem da câmera em ([cx], [cy]), numa vista de [largo]
  /// por [alto]. [escala] é quantas vezes a prateleira aberta é maior que a
  /// estante inteira.
  void pinta(
    ui.Canvas c,
    Faces f, {
    required double cx,
    required double cy,
    required double largo,
    required double alto,
    required double densidade,
    required double escala,
  }) {
    _quadro++;
    tela.comeca(c, cx, cy, densidade);
    capas.comeca();
    var preso = -1;
    final d = f.d;
    for (var k = 0; k < f.n; k++) {
      final r = f.recorte[k];
      if (r != preso) {
        if (preso >= 0) c.restore();
        preso = r;
        if (r >= 0) {
          c.save();
          _prende(c, f, r, largo, alto);
        }
      }
      final i = k * Faces.passo, m = f.material[k];
      if (m >= Material3D.luzTampo.index) {
        _luz(c, d, i, Material3D.values[m]);
        continue;
      }
      final fonte = Fonte.values[f.fonte[k]];
      if (fonte == Fonte.nenhuma) {
        tela.faceCrua(d, i, m, null);
        continue;
      }
      final b = f.dono[k]!;
      if (fonte == Fonte.enfeite) {
        _enfeite(c, d, i, b, densidade);
        continue;
      }
      // Altura do livro na tela: decide entre a arte da estante e a grande.
      final h = b.h * _altura(d, i) * densidade;
      final base = b.h / escala * densidade, grande = h > base * 1.12;
      final a = capas.pega(
        b.chave,
        b.obra!,
        b.volume,
        switch (fonte) {
          Fonte.lombada => LadoDaArte.lombada,
          Fonte.fatia => LadoDaArte.fatia,
          _ => LadoDaArte.capa,
        },
        (fonte == Fonte.lombada ? b.t : b.w) *
            (grande ? densidade : densidade / escala),
        grande ? b.h * densidade : base,
        aberta: grande,
      );
      tela.faceCrua(d, i, m, a.imagem, a.x, a.y, a.w, a.h);
    }
    if (preso >= 0) c.restore();
    faces = f.n;
    // Quem não aparece há um tempo não guarda desenho.
    if (_quadro % 240 == 0) {
      _fotos.removeWhere((_, p) {
        if (_quadro - p.quadro < 240) return false;
        p.imagem?.dispose();
        return true;
      });
    }
  }

  /// Quantos pixels da tela cabem em uma unidade de altura da face.
  static double _altura(Float64List d, int i) {
    final w = d[i + 9], h = d[i + 10];
    final k = d[i + 2] + d[i + 5] * w / 2 + d[i + 8] * h / 2;
    final vx = d[i + 6] / k, vy = d[i + 7] / k;
    return math.sqrt(vx * vx + vy * vy);
  }

  void _prende(ui.Canvas c, Faces f, int r, double largo, double alto) {
    final q = f.retas, j = r * 4;
    final x0 = q[j], y0 = q[j + 1], x1 = q[j + 2], y1 = q[j + 3];
    if ((y1 - y0).abs() < .01) {
      c.clipRect(ui.Rect.fromLTRB(-9e3, -9e3, 9e3, y0));
      return;
    }
    final k = (y1 - y0) / (x1 - x0);
    c.clipPath(
      ui.Path()
        ..moveTo(-100, -9e3)
        ..lineTo(largo + 100, -9e3)
        ..lineTo(largo + 100, y0 + k * (largo + 100 - x0))
        ..lineTo(-100, y0 + k * (-100 - x0))
        ..close(),
    );
  }

  void _luz(ui.Canvas c, Float64List d, int i, Material3D m) {
    final p = switch (m) {
      Material3D.luzTampo => _luzTampo,
      Material3D.luzBorda => _luzBorda,
      _ => _clarao,
    }..color = ui.Color.fromRGBO(0, 0, 0, d[i + Faces.iAl]);
    c
      ..save()
      ..transform(tela.matriz(d, i))
      ..drawRect(_um, p)
      ..restore();
  }

  /// Quantos enfeites ainda podem ser desenhados pela primeira vez neste
  /// quadro (o primeiro desenho é o caro); `null` não limita. Fica negativo se
  /// sobrou algum.
  int? estreias;

  void _enfeite(
    ui.Canvas c,
    Float64List d,
    int i,
    Caixa3D b,
    double densidade,
  ) {
    final n = b.enfeite;
    if (n == null) return;
    var foto = _fotos[n];
    if (foto == null) {
      if (estreias case final e?) {
        estreias = e - 1;
        if (e <= 0) return;
      }
      foto = _fotos[n] = _Foto();
    }
    final tam = n.tamanho, un = b.h / tam.height; // da cena por unidade dele
    final reflexo = d[i + Faces.iReflexo] != 0;
    final escala = un * _altura(d, i) * densidade;
    if (!reflexo && foto.quadro != _quadro) {
      foto
        ..quadro = _quadro
        ..parado = foto.versao == n.versao ? foto.parado + 1 : 0;
      if (foto.imagem == null ||
          (foto.parado == 0 && foto.versao < 0) ||
          foto.parado == 6 ||
          (foto.parado > 6 &&
              (escala > foto.escala * 1.25 || escala < foto.escala * .5))) {
        _tira(foto, n, escala);
      }
      foto.versao = n.versao;
    }
    if (reflexo) {
      if (foto.imagem == null) _tira(foto, n, escala);
      tela.faceCrua(d, i, Material3D.enfeite.index, foto.imagem);
      return;
    }
    final al = d[i + Faces.iAl], im = foto.imagem;
    c
      ..save()
      ..transform(tela.matriz(d, i));
    if (im != null && (al < 1 || foto.parado >= 6)) {
      c.drawImageRect(
        im,
        ui.Rect.fromLTWH(0, 0, im.width + .0, im.height + .0),
        ui.Rect.fromLTWH(0, 0, d[i + Faces.iW], d[i + Faces.iH]),
        _tintaFoto..color = ui.Color.fromRGBO(0, 0, 0, al),
      );
    } else {
      c
        ..translate(b.w * folgaX, b.h * folgaY)
        ..scale(un);
      n.pinta(c, escala);
    }
    c.restore();
  }

  void _tira(_Foto f, Enfeite n, double escala) {
    final t = n.tamanho, e = math.min(escala, 1400 / t.height);
    final w = (t.width * (1 + 2 * folgaX) * e).ceil();
    final h = (t.height * (1 + folgaY + folgaB) * e).ceil();
    if (w < 1 || h < 1) return;
    final r = ui.PictureRecorder();
    final c = ui.Canvas(r)
      ..scale(
        w / (t.width * (1 + 2 * folgaX)),
        h / (t.height * (1 + folgaY + folgaB)),
      )
      ..translate(t.width * folgaX, t.height * folgaY);
    n.pinta(c, e);
    final p = r.endRecording(), velha = f.imagem;
    f
      ..imagem = p.toImageSync(w, h)
      ..escala = e;
    p.dispose();
    velha?.dispose();
  }

  /// A estante saiu da tela: solta o que o último quadro não usou.
  void descansa() {
    capas.descansa();
    _fotos.removeWhere((_, p) {
      if (p.quadro >= _quadro) return false;
      p.imagem?.dispose();
      return true;
    });
  }

  /// O enfeite saiu da estante.
  void larga(Enfeite n) => _fotos.remove(n)?.imagem?.dispose();

  void solta() {
    for (final f in _fotos.values) {
      f.imagem?.dispose();
    }
    _fotos.clear();
    capas.solta();
    tela.solta();
  }
}
