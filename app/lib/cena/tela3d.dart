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

  // Daqui para baixo não são do shader: degradês simples, pintados direto.
  /// A prateleira sob o mouse acende.
  luzTampo,

  /// A borda da prateleira que vai receber o que está sendo arrastado.
  luzBorda,

  /// O clarão em volta dela.
  clarao,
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
  Tela3D._(this._shader, this._vazia) {
    // O pincel só aceita o shader com a amostra já posta.
    _shader.setImageSampler(0, _vazia);
    _tinta.shader = _shader;
  }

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
  final ui.Paint _lisa = ui.Paint();
  ui.Image? _presa; // a textura que está no shader agora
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
    final d = _solta
      ..[0] = ox
      ..[1] = oy
      ..[2] = ow
      ..[3] = ux
      ..[4] = uy
      ..[5] = uw
      ..[6] = vx
      ..[7] = vy
      ..[8] = vw
      ..[9] = w
      ..[10] = h
      ..[11] = opacidade
      ..[12] = lx
      ..[13] = ly
      ..[14] = lw
      ..[15] = lh
      ..[16] = a0
      ..[17] = a1
      ..[18] = a2
      ..[19] = a3
      ..[20] = r
      ..[21] = g
      ..[22] = b
      ..[23] = ca
      ..[24] = folhas
      ..[25] = reflexo;
    faceCrua(d, 0, material.index, textura);
  }

  final Float64List _solta = Float64List(26);

  /// A mesma face, com os números na ordem de [Faces] a partir de [i].
  ///
  /// [tx], [ty], [tl] e [ta] são o pedaço da [textura] em que a arte está.
  void faceCrua(
    Float64List d,
    int i,
    int material,
    ui.Image? textura, [
    double tx = 0,
    double ty = 0,
    double tl = 1,
    double ta = 1,
  ]) {
    final uw = d[i + 5], vw = d[i + 8], ow = d[i + 2];
    final w = d[i + 9], h = d[i + 10];
    final m = matriz(d, i);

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

    final al = d[i + 11], sh = _shader;
    if (material == 0 && d[i + 25] == 0) {
      // Cor lisa não precisa do shader.
      _lisa.color = ui.Color.from(
        alpha: al,
        red: d[i + 20],
        green: d[i + 21],
        blue: d[i + 22],
      );
      _c.save();
      _c.transform(m);
      _c.drawRect(ui.Rect.fromLTWH(0, 0, w, h), _lisa);
      _c.restore();
      faces++;
      return;
    }
    sh.setFloat(0, w);
    sh.setFloat(1, h);
    sh.setFloat(2, tx + d[i + 12] * tl);
    sh.setFloat(3, ty + d[i + 13] * ta);
    sh.setFloat(4, d[i + 14] * tl);
    sh.setFloat(5, d[i + 15] * ta);
    sh.setFloat(6, material.toDouble());
    sh.setFloat(7, al);
    sh.setFloat(8, d[i + 24]);
    sh.setFloat(9, d[i + 25]);
    for (var k = 0; k < 8; k++) {
      sh.setFloat(10 + k, d[i + 16 + k]);
    }
    sh.setFloat(18, fu);
    sh.setFloat(19, fv);
    final im = textura ?? _vazia;
    if (!identical(im, _presa)) {
      sh.setImageSampler(0, im, filterQuality: ui.FilterQuality.low);
      _presa = im;
    }
    _c.save();
    _c.transform(m);
    _c.drawRect(ui.Rect.fromLTWH(0, 0, w, h), _tinta);
    _c.restore();
    faces++;
  }

  /// A matriz que leva a face para a tela. Vale até a próxima chamada.
  Float64List matriz(Float64List d, int i) {
    final uw = d[i + 5], vw = d[i + 8], ow = d[i + 2], m = _m;
    m[0] = d[i + 3] + _cx * uw;
    m[1] = d[i + 4] + _cy * uw;
    m[3] = uw;
    m[4] = d[i + 6] + _cx * vw;
    m[5] = d[i + 7] + _cy * vw;
    m[7] = vw;
    m[12] = d[i] + _cx * ow;
    m[13] = d[i + 1] + _cy * ow;
    m[15] = ow;
    return m;
  }

  /// Esquece a textura presa: chame antes de descartar imagens.
  void largaTextura() => _presa = null;

  void solta() {
    _shader.dispose();
    _vazia.dispose();
    _presa = null;
  }
}
