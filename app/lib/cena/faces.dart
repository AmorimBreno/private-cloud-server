import 'dart:math' as math;
import 'dart:typed_data';

import 'enfeite_contrato.dart';
import 'lente.dart';
import 'obra.dart';
import 'tela3d.dart';

const double rad = math.pi / 180;

/// O giro de um livro que mostra a capa: o mesmo nas duas vistas.
const double giroDeCapa = -15;

/// Quanto o desenho de um enfeite pode passar da própria caixa.
const double folgaX = .28, folgaY = .38, folgaB = .04;

/// Altura do reflexo no vidro, na escala da prateleira aberta.
const double alturaReflexo = 84;

/// De onde sai a imagem de uma face.
enum Fonte { nenhuma, capa, fatia, lombada, enfeite }

/// Uma caixa em pé no tampo: um livro, um volume ou um enfeite.
///
/// Guarda as medidas na escala da prateleira aberta e a pose deste quadro. As
/// duas vistas usam a mesma, só com a câmera em outro lugar.
abstract class Caixa3D {
  Obra? obra;

  /// 0 para livro único.
  int volume = 0;
  Enfeite? enfeite;
  String? chaveEnfeite;
  double w = 0, h = 0, t = 0;

  bool get ehEnfeite => chaveEnfeite != null;
  String get chave =>
      chaveEnfeite ?? (volume == 0 ? obra!.id : '${obra!.id}:$volume');

  /// Quebrado não reflete no vidro.
  bool get semReflexo => enfeite?.mal ?? false;

  // ---- a pose, no mundo
  double giro = 90;

  /// O meio da base e os três eixos da caixa.
  double ox = 0, oy = 0, oz = 0;
  double xx = 0, xy = 0, xz = -1;
  double yx = 0, yy = 1, yz = 0;
  double zx = 1, zy = 0, zz = 0;

  /// Onde ela toca o tampo: sombra e reflexo ficam aqui.
  double chaoX = 0, chaoY = 0, chaoZ = 0, escalaSombra = 1;

  /// Quanto o reflexo afunda quando a caixa sobe.
  double afunda = 0;

  double alfa = 1, sombra = 1, reflexo = 1;
  double miolo = 0;

  /// Quanto da cor das páginas lidas aparece no corte.
  double lido = 0;
  bool fita = false;
  double fitaEscala = 1;

  /// Posição do reflexo de luz na capa; abaixo de −9, apagado.
  double brilho = -99;
  bool temProximo = false;
  int z = 0;
  int ordemZ = 0;

  /// Em qual tampo está, para prender sombra e reflexo dentro do vidro.
  int tampo = 0;

  /// Gira em volta do eixo em pé, sem inclinar.
  void ficaDePe(double x, double y, double puxa, double levanta) {
    final c = math.cos(giro * rad), s = math.sin(giro * rad);
    final zt = w / 2 * s.abs() + t / 2 * c.abs();
    xx = c;
    xy = 0;
    xz = -s;
    yx = 0;
    yy = 1;
    yz = 0;
    zx = s;
    zy = 0;
    zz = c;
    ox = x;
    oy = y - levanta;
    oz = puxa - zt;
    chaoX = x;
    chaoY = y;
    chaoZ = oz;
    escalaSombra = 1;
  }
}

/// A lente e onde ela está.
class Camera {
  final Float64List r = Float64List(9)
    ..[0] = 1
    ..[4] = 1
    ..[8] = 1;
  double ex = 0, ey = 0, ez = 0;
  double f = 1, oy = 0, olho = 0, z = 1;

  // resultado de [naTela]
  double px = 0, py = 0, pk = 1;

  void mira(
    double yaw,
    double pitch,
    double ex,
    double ey,
    double ez,
    double oy,
    double z,
  ) {
    final cy = math.cos(yaw), sy = math.sin(yaw);
    final cp = math.cos(pitch), sp = math.sin(pitch);
    r[0] = cy;
    r[1] = 0;
    r[2] = sy;
    r[3] = sp * sy;
    r[4] = cp;
    r[5] = -sp * cy;
    r[6] = -cp * sy;
    r[7] = sp;
    r[8] = cp * cy;
    this.ex = ex;
    this.ey = ey;
    this.ez = ez;
    this.oy = oy;
    this.z = z;
    olho = -(r[0] * ex + r[3] * ey + r[6] * ez);
  }

  void naTela(double x, double y, double z) {
    final a = r[0] * x + r[1] * y + r[2] * z;
    final b = r[3] * x + r[4] * y + r[5] * z;
    final c = r[6] * x + r[7] * y + r[8] * z;
    pk = -(c + ez) / f;
    px = (a + ex) / pk;
    py = (b + ey) / pk + oy;
  }

  /// Leva um vetor (ou um ponto) para o espaço em que dividir por w dá a tela.
  void _leva(
    Float64List h,
    int i,
    double x,
    double y,
    double z, [
    bool ponto = false,
  ]) {
    var a = r[0] * x + r[1] * y + r[2] * z;
    var b = r[3] * x + r[4] * y + r[5] * z;
    var c = r[6] * x + r[7] * y + r[8] * z;
    if (ponto) {
      a += ex;
      b += ey;
      c += ez;
    }
    final w = -c / f;
    h[i] = a;
    h[i + 1] = b + oy * w;
    h[i + 2] = w;
  }
}

/// As faces de um quadro, de trás para a frente, em memória corrida: montar um
/// quadro não cria nenhum objeto.
class Faces {
  static const passo = 26;
  static const iW = 9, iH = 10, iAl = 11, iL = 12, iA = 16, iCor = 20;
  static const iFolhas = 24, iReflexo = 25;

  Float64List d = Float64List(passo * 1024);
  Uint8List material = Uint8List(1024);
  Uint8List fonte = Uint8List(1024);
  Int16List recorte = Int16List(1024);
  final List<Caixa3D?> dono = List.filled(1024, null, growable: true);
  int n = 0;

  /// As bordas do vidro que prendem sombra e reflexo: dois pontos na tela.
  final Float64List retas = Float64List(4 * 64);
  int nRetas = 0;

  void zera() {
    n = 0;
    nRetas = 0;
  }

  void _cresce() {
    final m = material.length * 2;
    d = Float64List(m * passo)..setAll(0, d);
    material = Uint8List(m)..setAll(0, material);
    fonte = Uint8List(m)..setAll(0, fonte);
    recorte = Int16List(m)..setAll(0, recorte);
    dono.addAll(List.filled(m - dono.length, null));
  }
}

/// Escreve as faces de livros, enfeites e tampos numa lista [Faces].
///
/// Toda medida está na escala da prateleira aberta; de longe é a câmera que
/// se afasta, então as duas vistas saem da mesma conta.
class Montador {
  final Faces f = Faces();
  final Camera cam = Camera();

  /// Fração do reflexo que cabe no vidro, contada na altura dele.
  double vidro = 1;

  // O (0), X (3), Y (6), Z (9) da caixa atual, já no espaço da câmera.
  final Float64List _h = Float64List(12);
  double _largura = 0;
  double _cr = 0, _cg = 0, _cb = 0;

  void comeca() => f.zera();

  /// Prepara uma face na próxima vaga. Devolve se ela está de frente e na
  /// frente da câmera; [_poe] é que a guarda.
  bool _face(
    double w,
    double h,
    double a,
    double b,
    double c,
    int iu,
    double su,
    int iv,
    double sv, {
    bool livre = false,
  }) {
    if (f.n == f.material.length) f._cresce();
    final m = _h, d = f.d, i = f.n * Faces.passo;
    final x = m[0] + a * m[3] + b * m[6] + c * m[9];
    final y = m[1] + a * m[4] + b * m[7] + c * m[10];
    final k = m[2] + a * m[5] + b * m[8] + c * m[11];
    final ux = su * m[iu], uy = su * m[iu + 1], uw = su * m[iu + 2];
    final vx = sv * m[iv], vy = sv * m[iv + 1], vw = sv * m[iv + 2];
    final kb = k + w * uw, kc = k + h * vw;
    if (k < .06 || kb < .06 || kc < .06 || kb + h * vw < .06) return false;
    if (!livre) {
      final ax = x / k, ay = y / k;
      final dx = (x + w * ux) / kb - ax, dy = (y + w * uy) / kb - ay;
      final ex = (x + h * vx) / kc - ax, ey = (y + h * vy) / kc - ay;
      if ((dx * ey - dy * ex) / h < .12) return false;
      _largura = math.sqrt(dx * dx + dy * dy);
    }
    d[i] = x;
    d[i + 1] = y;
    d[i + 2] = k;
    d[i + 3] = ux;
    d[i + 4] = uy;
    d[i + 5] = uw;
    d[i + 6] = vx;
    d[i + 7] = vy;
    d[i + 8] = vw;
    d[i + 9] = w;
    d[i + 10] = h;
    return true;
  }

  int _poe(
    Material3D m,
    double al, {
    Fonte fonte = Fonte.nenhuma,
    Caixa3D? dono,
    int recorte = -1,
    double lx = 0,
    double ly = 0,
    double lw = 1,
    double lh = 1,
    double a0 = 0,
    double a1 = 0,
    double a2 = 0,
    double a3 = 0,
    double ca = 0,
    double folhas = 0,
    double reflexo = 0,
    bool cor = false,
  }) {
    if (al <= .002) return -1;
    final k = f.n++, d = f.d, i = k * Faces.passo;
    d[i + 11] = al;
    d[i + 12] = lx;
    d[i + 13] = ly;
    d[i + 14] = lw;
    d[i + 15] = lh;
    d[i + 16] = a0;
    d[i + 17] = a1;
    d[i + 18] = a2;
    d[i + 19] = a3;
    d[i + 20] = cor ? _cr : 0;
    d[i + 21] = cor ? _cg : 0;
    d[i + 22] = cor ? _cb : 0;
    d[i + 23] = ca;
    d[i + 24] = folhas;
    d[i + 25] = reflexo;
    f.material[k] = m.index;
    f.fonte[k] = fonte.index;
    f.recorte[k] = recorte;
    f.dono[k] = dono;
    return k;
  }

  void _tinta(int c, double escuro) {
    final k = (1 - escuro) / 255;
    _cr = ((c >> 16) & 255) * k;
    _cg = ((c >> 8) & 255) * k;
    _cb = (c & 255) * k;
  }

  void _chapada(Caixa3D b, double y) {
    // Sombra e reflexo ignoram a inclinação: giram junto, deitados no tampo.
    final c = math.cos(b.giro * rad), s = math.sin(b.giro * rad);
    cam._leva(_h, 0, b.chaoX, y, b.chaoZ, true);
    cam._leva(_h, 3, c, 0, -s);
    cam._leva(_h, 6, 0, 1, 0);
    cam._leva(_h, 9, s, 0, c);
  }

  void sombra(Caixa3D b) {
    final r = b.tampo;
    if (r < 0) return;
    if (b.ehEnfeite) {
      final q = b.sombra * b.alfa, w = b.w, t = b.t;
      cam._leva(_h, 0, b.chaoX, b.chaoY, b.chaoZ, true);
      cam._leva(_h, 3, .92, 0, 0);
      cam._leva(_h, 6, 0, 0, 1);
      if (_face(w, t, -w * .5, -t / 2, 0, 3, 1, 6, 1, livre: true)) {
        _poe(Material3D.sombraEnfeite, q, recorte: r);
      }
      return;
    }
    const q = 74.0;
    final e = b.escalaSombra, w = b.w * e, t = b.t * e;
    _chapada(b, b.chaoY);
    if (!_face(
      w + 2 * q,
      t + 2 * q,
      -w / 2 - q,
      0,
      -t / 2 - q,
      3,
      1,
      9,
      1,
      livre: true,
    )) {
      return;
    }
    _poe(
      Material3D.sombraLivro,
      b.sombra * b.alfa,
      lx: -w / 2 - q,
      ly: -t / 2 - q,
      lw: w + 2 * q,
      lh: t + 2 * q,
      a0: w / 2,
      a1: t / 2,
      a2: 1,
      recorte: r,
    );
  }

  void reflexo(Caixa3D b) {
    final r = b.tampo, al = b.reflexo * b.alfa;
    if (r < 0 || al <= .002) return;
    final w = b.w, t = b.t;
    if (b.ehEnfeite) {
      if (b.semReflexo) return;
      cam._leva(_h, 0, b.chaoX, b.chaoY + b.afunda, b.chaoZ, true);
      cam._leva(_h, 3, 1, 0, 0);
      cam._leva(_h, 6, 0, 1, 0);
      if (_face(w, alturaReflexo, -w / 2, 0, 0, 3, 1, 6, 1, livre: true)) {
        const a = 1 + 2 * folgaX, h = 1 + folgaY + folgaB;
        _poe(
          Material3D.enfeite,
          al,
          fonte: Fonte.enfeite,
          dono: b,
          lx: folgaX / a,
          ly: (1 + folgaY) / h,
          lw: 1 / a,
          lh: -alturaReflexo / b.h / h,
          reflexo: vidro,
          recorte: r,
        );
      }
      return;
    }
    final w2 = w / 2, t2 = t / 2, lh = -alturaReflexo / b.h;
    _chapada(b, b.chaoY + b.afunda - 1.5);
    if (_face(w, alturaReflexo, w2, 0, -t2, 3, -1, 6, 1)) {
      _tinta(b.obra!.corDo(b.volume), .4);
      _poe(Material3D.liso, al, cor: true, ca: 1, reflexo: vidro, recorte: r);
    }
    if (_face(t, alturaReflexo, -w2, 0, -t2, 9, 1, 6, 1)) {
      _poe(
        Material3D.capaLonge,
        al,
        fonte: Fonte.lombada,
        dono: b,
        ly: 1,
        lh: lh,
        reflexo: vidro,
        recorte: r,
      );
    }
    if (_face(w, alturaReflexo, -w2, 0, t2, 3, 1, 6, 1)) {
      final longe = _largura * cam.z / w < .24;
      _poe(
        Material3D.capaLonge,
        al,
        fonte: longe ? Fonte.fatia : Fonte.capa,
        dono: b,
        ly: 1,
        lh: lh,
        reflexo: vidro,
        recorte: r,
      );
    }
  }

  void corpo(Caixa3D b) {
    if (b.alfa <= .002) return;
    if (b.ehEnfeite) return _enfeite(b);
    cam._leva(_h, 0, b.ox, b.oy, b.oz, true);
    cam._leva(_h, 3, b.xx, b.xy, b.xz);
    cam._leva(_h, 6, b.yx, b.yy, b.yz);
    cam._leva(_h, 9, b.zx, b.zy, b.zz);
    final o = b.obra!, al = b.alfa, giro = b.giro;
    final w = b.w, h = b.h, t = b.t, w2 = w / 2, t2 = t / 2;
    final cor = o.corDo(b.volume);
    final bd = o.manga ? 1.5 : math.max(2.0, h * .009);
    final emPe = giro > 45;
    final topo = emPe
        ? _face(w, t + 5, -w2, -h, -t2 - 2.5, 3, 1, 9, 1)
        : _face(w + 2.4, t + 2.4, -w2 - 1.2, -h, -t2 - 1.2, 3, 1, 9, 1);
    if (topo) {
      _tinta(cor, .32);
      _poe(
        Material3D.topo,
        al,
        folhas: 1,
        cor: true,
        ca: emPe ? 2.5 : 1.2,
        a0: emPe ? t + 5 : t + 2.4,
        a1: bd,
        a2: b.miolo,
        a3: b.lido,
      );
    }
    final fundo = .84 * suave((giro - 60) / 28);
    if (_face(w, h, w2, -h, -t2, 3, -(w + 1.2) / w, 6, 1)) {
      _tinta(cor, .1);
      _poe(
        Material3D.verso,
        al,
        a0: b.volume > 1 ? math.max(.34, fundo) : .34,
        cor: true,
        ca: 1,
      );
    }
    if (_face(t + 2.4, h, w2, -h, t2 + 1.2, 9, -1, 6, 1)) {
      _tinta(cor, .32);
      _poe(
        Material3D.corte,
        al,
        folhas: 1,
        cor: true,
        a0: t + 2.4,
        a1: bd,
        a2: b.miolo,
        a3: b.lido,
      );
    }
    if (b.fita && giro < 82) {
      final mw = arredonda(h * .036), mh = arredonda(h * .05);
      if (_face(
        mw,
        mh,
        w2 - mw * 2.6,
        -h - mh * b.fitaEscala,
        t2 - 2 - b.miolo * (t - 4),
        3,
        1,
        6,
        1,
        livre: true,
      )) {
        _tinta(corDaFita(o.cor), 0);
        _poe(
          Material3D.liso,
          al * prende((82 - giro) / 16, 0, 1),
          cor: true,
          ca: 1,
        );
      }
    }
    if (_face(t + 2.4, h, -w2, -h, -t2 - 1.2, 9, 1, 6, 1)) {
      _poe(
        Material3D.lombada,
        al,
        fonte: Fonte.lombada,
        dono: b,
        a0: .5 * suave((90 - giro) / 90),
      );
    }
    if (_face(w, h, -w2, -h, t2, 3, 1, 6, 1)) {
      final sombra = .46 * suave((giro - 14) / 76);
      if (_largura * cam.z / w < .24) {
        _poe(
          Material3D.capaLonge,
          al,
          fonte: Fonte.fatia,
          dono: b,
          a0: b.temProximo ? math.max(sombra, fundo) : sombra,
        );
      } else {
        _poe(
          Material3D.capa,
          al,
          fonte: Fonte.capa,
          dono: b,
          a0: sombra,
          a1: o.manga ? 1 : 0,
          a2: b.brilho,
        );
      }
    }
  }

  void _enfeite(Caixa3D b) {
    cam._leva(_h, 0, b.ox, b.oy, b.oz, true);
    cam._leva(_h, 3, b.xx, b.xy, b.xz);
    cam._leva(_h, 6, b.yx, b.yy, b.yz);
    final w = b.w, h = b.h;
    if (_face(
      w * (1 + 2 * folgaX),
      h * (1 + folgaY + folgaB),
      -w * (.5 + folgaX),
      -h * (1 + folgaY),
      0,
      3,
      1,
      6,
      1,
      livre: true,
    )) {
      _poe(Material3D.enfeite, b.alfa, fonte: Fonte.enfeite, dono: b);
    }
  }

  // ---- tampo de vidro

  /// Tampo e sombra na parede de uma prateleira, de [xa] a [xb]. Devolve o
  /// número da borda, para prender sombras e reflexos; −1 se não aparece.
  int tampo(
    Lente g,
    double cx,
    double cy,
    double xa,
    double xb,
    double y,
    double borda,
    double alfa,
  ) {
    if (alfa < .01 || f.nRetas >= 64) return -1;
    final w = xb - xa;
    cam.naTela(prende(cam.olho, xa, xb), y, g.zFrente);
    final k = cam.pk;
    if (k < .06) return -1;
    _plano(xa, y, -g.zFundo, w, 0, g.zFundo + g.zFrente);
    if (_face(1, 1, 0, 0, 0, 3, 1, 6, 1, livre: true)) {
      _poe(Material3D.tampo, alfa);
    }
    _plano(xa, y + borda * k, g.zFrente, w, (borda * .5 + 28) * k, 0);
    if (_face(1, 1, 0, 0, 0, 3, 1, 6, 1, livre: true)) {
      _poe(Material3D.sombraTampo, alfa);
    }
    final m = math.max(xa, math.min(xb - 40, cam.olho - 300));
    final i = f.nRetas++, r = f.retas;
    cam.naTela(m, y, g.zFrente);
    r[i * 4] = cam.px + cx;
    r[i * 4 + 1] = cam.py + cy;
    cam.naTela(m + 40, y, g.zFrente);
    r[i * 4 + 2] = cam.px + cx;
    r[i * 4 + 3] = cam.py + cy;
    return i;
  }

  /// A borda da frente, por cima de sombras e reflexos.
  void borda(
    Lente g,
    double xa,
    double xb,
    double y,
    double borda,
    double alfa,
  ) {
    if (alfa < .01) return;
    cam.naTela(prende(cam.olho, xa, xb), y, g.zFrente);
    if (cam.pk < .06) return;
    _plano(xa, y, g.zFrente, xb - xa, borda * cam.pk, 0);
    if (_face(1, 1, 0, 0, 0, 3, 1, 6, 1, livre: true)) {
      _poe(Material3D.borda, alfa);
    }
  }

  /// Uma luz por cima do tampo ou da borda, sem shader.
  void luz(
    Material3D m,
    Lente g,
    double xa,
    double xb,
    double y,
    double alto,
    double baixo,
    double alfa,
  ) {
    if (alfa < .004) return;
    if (m == Material3D.luzTampo) {
      _plano(xa, y, -g.zFundo, xb - xa, 0, g.zFundo + g.zFrente);
    } else {
      cam.naTela(prende(cam.olho, xa, xb), y, g.zFrente);
      final k = cam.pk;
      _plano(xa, y - alto * k, g.zFrente, xb - xa, (alto + baixo) * k, 0);
    }
    if (_face(1, 1, 0, 0, 0, 3, 1, 6, 1, livre: true)) _poe(m, alfa);
  }

  void _plano(double x, double y, double z, double w, double vy, double vz) {
    cam._leva(_h, 0, x, y, z, true);
    cam._leva(_h, 3, w, 0, 0);
    cam._leva(_h, 6, 0, vy, vz);
  }
}
