import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// O material de uma face. O índice é o modo do shader.
enum Material3D {
  liso,
  lombada,
  capa,
  capaLonge,
  verso,
  corte,
  topo,
  tampo,
  borda,
  sombraTampo,
  sombraLivro,
  sombraEnfeite,
  enfeite,
  numero,
}

/// Um retângulo já no espaço da câmera: origem e os dois lados, com x e y
/// multiplicados por w. Dividir por w dá a posição na tela.
class Face3D {
  const Face3D(this.o, this.u, this.v);
  final (double, double, double) o;
  final (double, double, double) u;
  final (double, double, double) v;
}

/// Desenha retângulos em perspectiva com um shader só, direto no canvas.
///
/// Não há buffer de profundidade: quem chama manda as faces de trás para a
/// frente. Livros são caixas que não se atravessam, então a ordem basta.
class Tela3D {
  Tela3D._(this._shader, this._vazia);

  static Future<Tela3D> carrega() async {
    final p = await ui.FragmentProgram.fromAsset('shaders/estante.frag');
    final g = ui.PictureRecorder();
    ui.Canvas(g).drawPaint(ui.Paint()..color = const ui.Color(0xffc8c8cd));
    final f = g.endRecording();
    final im = f.toImageSync(1, 1);
    f.dispose();
    return Tela3D._(p.fragmentShader(), im);
  }

  final ui.FragmentShader _shader;
  final ui.Image _vazia;
  final ui.Paint _tinta = ui.Paint();
  final Float64List _m = Float64List(16)..[10] = 1;

  late ui.Canvas _c;
  double _cx = 0;
  double _cy = 0;
  double _densidade = 1;
  int faces = 0;

  void comeca(ui.Canvas c, double cx, double cy, double densidade) {
    _c = c;
    _cx = cx;
    _cy = cy;
    _densidade = densidade;
    faces = 0;
  }

  void face(
    Face3D f,
    double w,
    double h,
    Material3D material, {
    double opacidade = 1,
    ui.Image? textura,
    double lx = 0,
    double ly = 0,
    double lw = 1,
    double lh = 1,
    double a0 = 0,
    double a1 = 0,
    double a2 = 0,
    double a3 = 0,
    double r = 0,
    double g = 0,
    double b = 0,
    double ca = 0,
    double folhas = 0,
    double reflexo = 0,
  }) {
    if (opacidade <= .002) return;
    final (ox, oy, ow) = f.o;
    final (ux, uy, uw) = f.u;
    final (vx, vy, vw) = f.v;
    final m = _m;
    m[0] = ux + _cx * uw;
    m[1] = uy + _cy * uw;
    m[3] = uw;
    m[4] = vx + _cx * vw;
    m[5] = vy + _cy * vw;
    m[7] = vw;
    m[12] = ox + _cx * ow;
    m[13] = oy + _cy * ow;
    m[15] = ow;

    // Tamanho de um pixel em medidas da face: a derivada da projeção no centro.
    final k = ow + uw * w / 2 + vw * h / 2;
    final px = (m[12] + m[0] * w / 2 + m[4] * h / 2) / k;
    final py = (m[13] + m[1] * w / 2 + m[5] * h / 2) / k;
    final dux = (m[0] - px * uw) / k, duy = (m[1] - py * uw) / k;
    final dvx = (m[4] - px * vw) / k, dvy = (m[5] - py * vw) / k;
    final det = (dux * dvy - duy * dvx).abs() * _densidade;
    if (det < 1e-9) return;
    final fu = math.min(w, (dvy.abs() + dvx.abs()) / det);
    final fv = math.min(h, (duy.abs() + dux.abs()) / det);

    var i = 0;
    void p(double x) => _shader.setFloat(i++, x);
    p(w);
    p(h);
    p(lx);
    p(ly);
    p(lw);
    p(lh);
    p(material.index.toDouble());
    p(opacidade);
    p(folhas);
    p(reflexo);
    p(a0);
    p(a1);
    p(a2);
    p(a3);
    p(r);
    p(g);
    p(b);
    p(ca);
    p(fu);
    p(fv);
    _shader.setImageSampler(
      0,
      textura ?? _vazia,
      filterQuality: ui.FilterQuality.low,
    );
    _tinta.shader = _shader;
    _c.save();
    _c.transform(m);
    _c.drawRect(ui.Rect.fromLTWH(0, 0, w, h), _tinta);
    _c.restore();
    faces++;
  }

  void solta() {
    _shader.dispose();
    _vazia.dispose();
  }
}
