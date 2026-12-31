import 'dart:math' as math;

import '../movimento/mola.dart';
import 'lente.dart';
import 'tela3d.dart';

typedef V3 = (double, double, double);

const double _rad = math.pi / 180;
const double _giro = -15; // de um livro que mostra a capa
const double _reflexo = 84; // altura do reflexo no vidro
const double _vaoVolumes = 4;
const double _folgaX = .28, _folgaY = .38, _folgaB = .04;

/// Uma obra da estante.
class Obra {
  Obra.json(Map<String, dynamic> j)
    : id = j['id'] as String,
      titulo = j['titulo'] as String,
      autor = j['autor'] as String,
      manga = j['tipo'] == 'manga',
      volumes = j['vols'] as int?,
      paginas = (j['pag'] as num).toDouble(),
      volumeAtual = ((j['em'] as Map)['v'] as int?) ?? 1,
      pagina = ((j['em'] as Map)['p'] as num).toDouble(),
      situacao = j['status'] as String,
      cor = _cor(j['cor'] as String),
      cores = (j['cores'] as List?)?.map((c) => _cor(c as String)).toList(),
      altura = (j['alt'] as num).toDouble(),
      _esp = j['esp'];

  final String id;
  final String titulo;
  final String autor;
  final bool manga;
  final int? volumes;
  final double paginas;
  final int volumeAtual;
  final double pagina;
  final String situacao;
  final V3 cor;
  final List<V3>? cores;
  final double altura;
  final Object? _esp;

  bool get terminada => situacao == 'fim';
  bool get lendo => situacao == 'andamento';

  /// Espessura da lombada em relação à altura.
  double espessura(int volume) {
    final e = _esp;
    if (e is num) return e.toDouble();
    if (e is List) {
      final v = volume == 0 ? volumeAtual : volume;
      return (e[v.clamp(1, e.length) - 1] as num).toDouble();
    }
    if (manga) return .115;
    return ((.085 + paginas / 704 * .1) * 1000).round() / 1000;
  }

  V3 corDo(int volume) =>
      cores != null && volume > 0 ? cores![volume - 1] : cor;

  static V3 _cor(String h) {
    double p(int i) => int.parse(h.substring(i, i + 2), radix: 16).toDouble();
    return (p(1), p(3), p(5));
  }
}

/// Uma obra na fileira, com as molas que movem o conjunto.
class ItemFila {
  ItemFila(this.obra)
    : volume = MolaSolta(
        170,
        26,
        obra.volumes == null ? 0 : obra.volumeAtual - 1,
      ),
      pagina = MolaSolta(
        200,
        28,
        obra.terminada ? 1 : obra.pagina / obra.paginas,
      ) {
    caixas = [
      for (var j = 0; j < (obra.volumes ?? 1); j++) Caixa.livro(this, j),
    ];
  }
  final Obra obra;
  late final List<Caixa> caixas;
  final MolaSolta abre = MolaSolta(170, 26, 1);
  final MolaSolta volume;
  final MolaSolta pagina;
  int indice = -1;
  bool naFila = false;
  double a = 0;
  double cx = 0;
  Prateleira? prateleira;

  Caixa get daVez =>
      caixas[prende(arredonda(volume.alvo), 0, caixas.length - 1.0).toInt()];
}

/// Um livro ou um enfeite em pé no tampo.
class Caixa {
  Caixa.livro(ItemFila this.item, this.j) : chaveEnfeite = null;
  Caixa.enfeite(String this.chaveEnfeite) : item = null, j = 0;

  final ItemFila? item;
  final String? chaveEnfeite;
  final int j;
  final MolaSolta sobre = MolaSolta(260, 30);

  double w = 0, h = 0, t = 0;
  double x = 0, x0 = 0, a = 0, giro = 90, e = 0;
  double puxa = 0, sobe = 0, py = 0;
  double vao = 0, cd = 0, ce = 0;
  double alfa = 1, chega = 1, miolo = 0, fitaEscala = 1;
  double? brilho;
  bool fita = false;

  /// O enfeite caiu com força e quebrou; quebrado, não reflete no vidro.
  bool quebrado = false;
  bool daCasa = false; // mora na prateleira do mergulho
  int ordem = 0;
  int? li; // índice da prateleira na estante
  Prateleira? prateleira;
  final List<double> _qx = List.filled(4, 0), _qz = List.filled(4, 0);
  int _nq = 4;

  bool get enfeite => chaveEnfeite != null;
  int get volume => item!.obra.volumes == null ? 0 : j + 1;
  String get chave =>
      chaveEnfeite ??
      (item!.obra.volumes == null
          ? item!.obra.id
          : '${item!.obra.id}:${j + 1}');
}

class Prateleira {
  Prateleira(this.i);
  final int i;
  final List<Caixa> caixas = [];
  double margemE = 0;
  double margemD = 0;
}

/// Onde uma coisa está na estante inteira.
class Ponto {
  Ponto.json(Map<String, dynamic> j)
    : i = j['i'] as int,
      x = (j['x'] as num).toDouble(),
      y = (j['y'] as num).toDouble(),
      a = (j['a'] as num).toDouble(),
      z = (j['z'] as num).toDouble();
  final int i;
  final double x, y, a, z;
}

class PontoLinha {
  const PontoLinha(this.y, this.x0, this.x1);
  final double y, x0, x1;
}

class Pontos {
  const Pontos(this.itens, this.linhas, this.horizonte, this.borda);
  final Map<String, Ponto> itens;
  final Map<int, PontoLinha> linhas;
  final double horizonte;
  final double borda;
}

enum Fonte { nenhuma, capa, lombada, enfeite, numero }

/// Uma face pronta para pintar.
class Pedaco {
  Pedaco(
    this.face,
    this.w,
    this.h,
    this.material, {
    this.opacidade = 1,
    this.fonte = Fonte.nenhuma,
    this.caixa,
    this.espelhado = 0,
    this.lx = 0,
    this.ly = 0,
    this.lw = 1,
    this.lh = 1,
    this.a0 = 0,
    this.a1 = 0,
    this.a2 = 0,
    this.a3 = 0,
    this.cor = (0, 0, 0),
    this.ca = 0,
    this.folhas = 0,
    this.reflexo = 0,
    this.recorte,
  });
  final Face3D face;
  final double w, h;
  final Material3D material;
  final double opacidade;
  final Fonte fonte;
  final Caixa? caixa;

  /// Fração da textura que o reflexo mostra, de baixo para cima; 0 = inteira.
  final double espelhado;
  final double lx, ly, lw, lh;
  final double a0, a1, a2, a3;
  final V3 cor;
  final double ca, folhas, reflexo;

  /// A borda do vidro que prende sombra e reflexo: dois pontos na tela.
  final (double, double, double, double)? recorte;
}

class _Feita {
  _Feita(this.f, this.w, this.h, this.largura);
  final Face3D f;
  final double w, h;
  final double largura;
}

class _Camera {
  List<double> r = const [1, 0, 0, 0, 1, 0, 0, 0, 1];
  double ex = 0, ey = 0, ez = 0;
  double f = 1, oy = 0, olho = 0, z = 1;

  void mira(double yaw, double pitch, V3 e, double oy, double z) {
    final cy = math.cos(yaw), sy = math.sin(yaw);
    final cp = math.cos(pitch), sp = math.sin(pitch);
    r = [cy, 0, sy, sp * sy, cp, -sp * cy, -cp * sy, sp, cp * cy];
    ex = e.$1;
    ey = e.$2;
    ez = e.$3;
    this.oy = oy;
    this.z = z;
    olho = -(r[0] * ex + r[3] * ey + r[6] * ez);
  }

  V3 gira(V3 v) {
    final (x, y, z) = v;
    return (
      r[0] * x + r[1] * y + r[2] * z,
      r[3] * x + r[4] * y + r[5] * z,
      r[6] * x + r[7] * y + r[8] * z,
    );
  }

  V3 naTela(V3 p) {
    final (x, y, z) = gira(p);
    final k = -(z + ez) / f;
    return ((x + ex) / k, (y + ey) / k + oy, k);
  }
}

class _Tabua {
  _Tabua(this.i, this.alfa, this.tampo, this.borda, this.sombra, this.reta);
  final int i;
  final double alfa;
  final _Feita? tampo, borda, sombra;
  final (double, double, double, double) reta;
}

class _Peca {
  _Peca(this.caixa, this.z);
  final Caixa caixa;
  final int z;
  double lomb = 0, capa = 0, fina = 0, verso = 0, marca = 1, reflexo = 1;
  double sombra = 1, opacidade = 1, lev = 0;
  _Feita? fTopo, fTopb, fBase, fVerso, fCorte, fLomb, fCapa, fFina, fMarca;
  _Feita? fRcapa, fRlomb, fRverso, fSombra, fObj, fRobj, fSobj;
}

/// A estante do design: a conta da câmera, da fileira e do mergulho.
///
/// Só faz conta; quem pinta recebe a lista de [Pedaco] já de trás para a
/// frente. `u` vai de 0 (a estante inteira) a 1 (a prateleira aberta).
class Estante {
  Estante.json(Map<String, dynamic> j) {
    for (final o in j['obras'] as List) {
      itens.add(ItemFila(Obra.json(o as Map<String, dynamic>)));
    }
    (j['vagas'] as Map<String, dynamic>).forEach((k, v) {
      final l = v as List?;
      if (l != null) vagas[k] = l.map((x) => (x as num).toDouble()).toList();
    });
    _fileiras = j['fileiras'] as Map<String, dynamic>;
    lente = Lente((j['w'] as num).toDouble(), (j['h'] as num).toDouble());
    _ordena();
  }

  late final Lente lente;
  late final Map<String, dynamic> _fileiras;
  final List<ItemFila> itens = [];
  final Map<String, List<double>> vagas = {};
  final List<ItemFila> fila = [];
  final List<Caixa> _seq = [];
  final List<Caixa> _enfeites = [];
  Iterable<Caixa> get enfeites => _enfeites;
  final List<Prateleira> _linhas = [];
  double _esc = 1;

  final MolaSolta pos = MolaSolta(185, 27);
  final MolaSolta folga = MolaSolta(300, 34, 1);
  final _Camera _cam = _Camera();
  ItemFila? foco;

  // o mergulho
  double? _u;
  late Pontos _pontos;
  late Ponto _p;
  double _e = 0, _ya = 0, _xa = 0, _borda = 0, _outras = 0;
  Prateleira? _casa;
  Caixa? _eu;

  final List<_Peca> _cena = [];
  final List<_Tabua> _tabuas = [];

  void _ordena() {
    final g = lente;
    _esc = (_fileiras['esc'] as num).toDouble();
    final porId = {for (final i in itens) i.obra.id: i};
    var sobra = 0.0;
    for (final r in _fileiras['linhas'] as List) {
      final l = Prateleira((r as Map)['i'] as int);
      var vao = 0.0;
      for (final q in r['its'] as List) {
        final m = q as Map;
        vao += (m['vao'] as num).toDouble();
        Caixa b;
        if (m['obj'] != null) {
          b = Caixa.enfeite(m['k'] as String)
            ..w = (m['w'] as num) * _esc
            ..h = (m['h'] as num) * _esc;
          b.t = b.h * .3;
          _enfeites.add(b);
        } else {
          final it = porId[m['id']];
          if (it == null) continue;
          final v = m['vol'] as int;
          b = it.caixas[v == 0 ? 0 : v - 1];
          if (!fila.contains(it)) fila.add(it);
          it.prateleira = l;
        }
        final ant = l.caixas.isEmpty ? null : l.caixas.last;
        b.vao = ant != null && ant.item != null && ant.item == b.item
            ? _vaoVolumes
            : ant != null
            ? prende(vao * _esc * .62, 12, 44)
            : vao * _esc;
        vao = 0;
        b.prateleira = l;
        b.ordem = l.caixas.length;
        l.caixas.add(b);
      }
      if (!l.caixas.any((b) => !b.enfeite)) continue;
      l.margemE = l.caixas.first.vao;
      l.margemD = (r['fim'] as num) * _esc;
      if (_seq.isNotEmpty) l.caixas.first.vao += sobra + g.w * .46;
      sobra = l.margemD;
      _linhas.add(l);
      _seq.addAll(l.caixas);
    }
    for (var k = 0; k < fila.length; k++) {
      fila[k]
        ..indice = k
        ..naFila = true;
    }
    for (final it in itens) {
      for (final b in it.caixas) {
        b.h = arredonda(g.livro * it.obra.altura);
        b.w = arredonda(b.h * 2 / 3);
        b.t = math.max(12, arredonda(b.h * it.obra.espessura(b.volume)));
      }
    }
  }

  // ---------- o mergulho

  /// Prepara a fileira para receber a câmera no livro de chave [chave].
  bool prepara(String chave, Pontos pontos) {
    final p = pontos.itens[chave];
    final id = chave.split(':').first;
    final it = fila.where((i) => i.obra.id == id).firstOrNull;
    if (p == null || it == null) return false;
    foco = it;
    pos
      ..x = pos.alvo = it.indice.toDouble()
      ..v = 0;
    final o = it.obra;
    if (o.volumes != null) {
      final v = o.lendo ? o.volumeAtual : int.parse(chave.split(':').last);
      it.volume.x = it.volume.alvo = v - 1.0;
    }
    folga.x = folga.alvo = 1;
    return mergulho(0, pontos);
  }

  /// Põe a câmera no ponto [u] do mergulho.
  bool mergulho(double u, Pontos pontos) {
    final f = foco;
    if (f == null) return false;
    final p = pontos.itens[f.daVez.chave];
    if (p == null) return false;
    _u = u;
    _pontos = pontos;
    _p = p;
    return true;
  }

  /// A câmera pousou: a prateleira fica aberta e responde ao toque.
  void pousa() => _u = null;
  bool get voando => _u != null;

  void _poeVoo() {
    final u = _u!, g = lente, a = _pontos, p = _p;
    final e = jerkMinimo(math.pow(u, .9).toDouble());
    final rec = u < .34 ? -.022 * sino(u / .34) : 0.0;
    final z = math.exp(math.log(_esc) * (1 - (e + rec)));
    final ya = a.linhas[p.i]!.y;
    final vira = p.x < g.cx - g.w * .04 ? -1 : 1;
    final oy = mistura(a.horizonte - g.horizonte, 0, e);
    final sx = (p.x - g.cx) * (1 - jerkMinimo(u * 1.04));
    final sy = mistura(ya - g.horizonte, g.chao, e);
    _e = e;
    _ya = ya;
    _xa = p.x;
    _casa = foco!.prateleira;
    _eu = foco!.daVez;
    final o = sino(math.pow(u, .86).toDouble());
    _cam.f = g.foco;
    _cam.mira(
      vira * o * 13 * _rad,
      -o * 3.2 * _rad,
      (sx * z, (sy - oy) * z, -g.foco * z),
      oy,
      z,
    );
    _borda = mistura(a.borda, 8, e);
    _outras = 1 - suave((u - .48) / .2);
  }

  void _parada() {
    _cam.f = lente.foco;
    _cam.mira(0, 0, (0, lente.chao, -lente.foco), 0, 1);
  }

  // ---------- faces

  _Feita? _mat(double w, double h, V3 o0, V3 u0, V3 v0, {bool livre = false}) {
    final c = _cam;
    var (ox, oy, oz) = c.gira(o0);
    final (ux, uy, uz) = c.gira(u0);
    final (vx, vy, vz) = c.gira(v0);
    ox += c.ex;
    oy += c.ey;
    oz += c.ez;
    final w0 = -oz / c.f, wu = -uz / c.f, wv = -vz / c.f;
    final y0 = oy + c.oy * w0, yu = uy + c.oy * wu, yv = vy + c.oy * wv;
    final kb = w0 + w * wu, kc = w0 + h * wv;
    if (math.min(math.min(w0, kb), math.min(kc, kb + h * wv)) < .06) {
      return null; // atrás da câmera
    }
    final ax = ox / w0, ay = y0 / w0;
    final bx = (ox + w * ux) / kb, by = (y0 + w * yu) / kb;
    final cx = (ox + h * vx) / kc, cy = (y0 + h * yv) / kc;
    final area = ((bx - ax) * (cy - ay) - (by - ay) * (cx - ax)) / h;
    if (!livre && area < .12) return null;
    final dx = bx - ax, dy = by - ay;
    return _Feita(
      Face3D((ox, y0, w0), (ux, yu, wu), (vx, yv, wv)),
      w,
      h,
      math.sqrt(dx * dx + dy * dy),
    );
  }

  void _desenhaEnfeite(Caixa b, double x, int z) {
    final w = b.w, h = b.h, t = b.t, y = b.py, zc = -t * .5 + b.puxa;
    final p = _Peca(b, z)
      ..opacidade = b.alfa
      ..lev = b.sobe;
    final wf = w * (1 + 2 * _folgaX), hf = h * (1 + _folgaY + _folgaB);
    p.fObj = _mat(
      wf,
      hf,
      (x - w * (.5 + _folgaX), y - h * (1 + _folgaY) - b.sobe, zc),
      const (1, 0, 0),
      const (0, 1, 0),
      livre: true,
    );
    if (!b.quebrado) {
      p.fRobj = _mat(w, _reflexo, (x - w / 2, y, zc), const (1, 0, 0), const (
        0,
        1,
        0,
      ), livre: true);
    }
    p.fSobj = _mat(
      w,
      t,
      (x - w * .46, y, zc - t / 2),
      const (.92, 0, 0),
      const (0, 0, 1),
      livre: true,
    );
    _cena.add(p);
  }

  void _desenha(Caixa b, double x, int z) {
    if (b.enfeite) return _desenhaEnfeite(b, x, z);
    final p = _Peca(b, z);
    _cena.add(p);
    final w = b.w, h = b.h, t = b.t;
    final c = math.cos(b.giro * _rad), s = math.sin(b.giro * _rad);
    // O livro já chegou por inteiro: a inclinação de entrada fica em zero.
    final zt = w / 2 * s.abs() + t / 2 * c.abs();
    V3 dir(double x, double y, double k) => (x * c + k * s, y, -x * s + k * c);
    V3 pt(double px, double y, double k) {
      final (dx, dy, dz) = dir(px, y, k);
      return (dx + x, dy + b.py - b.sobe, dz - zt + b.puxa);
    }

    final ex = dir(1, 0, 0), ez = dir(0, 0, 1);
    const ey = (0.0, 1.0, 0.0);
    V3 vezes((double, double, double) v, double k) =>
        (v.$1 * k, v.$2 * k, v.$3 * k);
    final nx = vezes(ex, -1), nz = vezes(ez, -1);
    final w2 = w / 2, t2 = t / 2;
    if (b.giro > 45) {
      p.fTopo = _mat(w, t + 5, pt(-w2, -h, -t2 - 2.5), ex, ez);
    } else {
      p.fTopb = _mat(w + 2.4, t + 2.4, pt(-w2 - 1.2, -h, -t2 - 1.2), ex, ez);
    }
    p.fVerso = _mat(w, h, pt(w2, -h, -t2), vezes(ex, -(w + 1.2) / w), ey);
    p.fCorte = _mat(t + 2.4, h, pt(w2, -h, t2 + 1.2), nz, ey);
    p.fLomb = _mat(t + 2.4, h, pt(-w2, -h, -t2 - 1.2), ez, ey);
    final mc = _mat(w, h, pt(-w2, -h, t2), ex, ey);
    if (mc != null && mc.largura * _cam.z / w < .24) {
      p.fFina = mc;
    } else {
      p.fCapa = mc;
    }
    final mw = arredonda(h * .036), mh = arredonda(h * .05);
    p.marca = prende((82 - b.giro) / 16, 0, 1);
    if (b.fita && b.giro < 82) {
      final k = _u != null ? b.fitaEscala : 1.0;
      p.fMarca = _mat(
        mw,
        mh,
        pt(w2 - mw * 2.6, -h - mh * k, t2 - 2 - b.miolo * (t - 4)),
        ex,
        ey,
        livre: true,
      );
    }
    final it = b.item!;
    final sombra = .46 * suave((b.giro - 14) / 76);
    final funda = math.max(sombra, .84 * suave((b.giro - 60) / 28));
    p.capa = sombra;
    p.fina = b.j + 1 < it.caixas.length ? funda : sombra;
    p.lomb = .5 * suave((90 - b.giro) / 90);
    p.verso = b.j > 0 ? math.max(.34, .84 * suave((b.giro - 60) / 28)) : .34;
    p.opacidade = _u != null ? b.alfa : 1;
    p.reflexo = _u != null ? b.chega : 1;
    p.sombra = _u != null ? b.chega : 1;
    V3 pr(double px, double k) {
      final (a, _, d) = pt(px, 0, k);
      return (a, b.py - 1.5, d);
    }

    p.fRverso = _mat(w, _reflexo, pr(w2, -t2), nx, ey);
    p.fRlomb = _mat(t, _reflexo, pr(-w2, -t2), ez, ey);
    p.fRcapa = _mat(w, _reflexo, pr(-w2, t2), ex, ey);
    final (sx, _, sz) = pt(-w2, 0, -t2);
    p.fSombra = _mat(w, t, (sx, b.py, sz), (c, 0, -s), (s, 0, c), livre: true);
  }

  void _tabua(int i, double xa, double xb, double y, double bp, double alfa) {
    if (alfa < .01) return;
    final g = lente, w = xb - xa;
    final (_, _, k) = _cam.naTela((prende(_cam.olho, xa, xb), y, g.zFrente));
    (double, double) ab(double x) {
      final (a, b, _) = _cam.naTela((x, y, g.zFrente));
      return (a + g.cx, b + g.horizonte);
    }

    final m = math.max(xa, math.min(xb - 40, _cam.olho - 300));
    final (x1, y1) = ab(m);
    final (x2, y2) = ab(m + 40);
    _tabuas.add(
      _Tabua(
        i,
        alfa,
        _mat(1, 1, (xa, y, -g.zFundo), (w, 0, 0), (
          0,
          0,
          g.zFundo + g.zFrente,
        ), livre: true),
        _mat(1, 1, (xa, y, g.zFrente), (w, 0, 0), (0, bp * k, 0), livre: true),
        _mat(1, 1, (xa, y + bp * k, g.zFrente), (w, 0, 0), (
          0,
          (bp * .5 + 28) * k,
          0,
        ), livre: true),
        (x1, y1, x2, y2),
      ),
    );
  }

  // ---------- a fileira: o vão entre vizinhos é medido na tela

  void _cantos(Caixa b) {
    final c = math.cos(b.giro * _rad), s = math.sin(b.giro * _rad);
    final zt = b.w / 2 * s.abs() + b.t / 2 * c.abs();
    b.puxa = 40 * b.a + 26 * b.sobre.x * (1 - b.a);
    b.e = (b.w * c.abs() + b.t * s.abs()) / 2;
    b._nq = 4;
    for (var i = 0; i < 4; i++) {
      final x = i < 2 ? -1 : 1, w = i.isEven ? -1 : 1;
      b._qx[i] = x * b.w / 2 * c + w * b.t / 2 * s;
      b._qz[i] = x * -b.w / 2 * s + w * b.t / 2 * c - zt + b.puxa;
    }
  }

  double _centro(ItemFila it) {
    final n = it.caixas.length;
    if (n == 1) return it.caixas[0].x0;
    final v = prende(it.volume.x, 0, n - 1);
    final i = math.min(n - 2, v.floor());
    return mistura(it.caixas[i].x0, it.caixas[i + 1].x0, v - i);
  }

  void _arruma(double p) {
    final n = fila.length;
    if (n == 0) return;
    for (var k = 0; k < n; k++) {
      final it = fila[k];
      it.a = folga.x * it.abre.x * suave(1 - (k - p).abs());
      for (final b in it.caixas) {
        b.a =
            it.a *
            (it.caixas.length > 1 ? suave(1 - (b.j - it.volume.x).abs()) : 1);
        b.giro = 90 - (90 - _giro) * b.a - 8 * b.sobre.x * (1 - b.a);
        _cantos(b);
        b.cd = b.ce = 0;
      }
    }
    for (final b in _enfeites) {
      b.puxa = 26 * b.sobre.x;
      b.sobe = 5 * b.sobre.x;
      b.e = b.w / 2;
      b._nq = 2;
      b._qx[0] = -b.e;
      b._qx[1] = b.e;
      b._qz[0] = b._qz[1] = b.puxa - b.t / 2;
      b.cd = b.ce = 0;
    }
    final i = prende(p.floorToDouble(), 0, math.max(0, n - 2.0)).toInt();
    final fr = p - i, foco = lente.foco;
    for (var r = 0; r < 4; r++) {
      Caixa? ant;
      for (final b in _seq) {
        b.x0 = ant == null ? 0 : ant.x0 + ant.e + ant.cd + b.vao + b.ce + b.e;
        ant = b;
      }
      double a;
      if (n == 1) {
        a = _centro(fila[0]) + p * 120;
      } else {
        final q = _centro(fila[i]), c = _centro(fila[i + 1]);
        a = fr < 0
            ? q + fr * 130
            : fr > 1
            ? c + (fr - 1) * 130
            : mistura(q, c, fr);
      }
      for (final b in _seq) {
        b.x0 -= a;
        if (r == 3) continue;
        var dir = -1e9, esq = 1e9;
        final cp = suave((87 - b.giro) / 24);
        for (var m = 0; m < b._nq; m++) {
          final q = b.x0 + b._qx[m], pj = q / (1 - b._qz[m] / foco);
          dir = math.max(dir, q > 0 ? pj : mistura(q, pj, cp));
          esq = math.min(esq, q < 0 ? pj : q);
        }
        b.cd = dir - b.x0 - b.e;
        b.ce = b.x0 - b.e - esq;
      }
    }
    for (final it in fila) {
      it.cx = _centro(it);
    }
  }

  void _voa(Caixa b) {
    final u = _u!, d = _pontos.itens[b.chave];
    if (d == null) return;
    b.li = d.i;
    final la = _pontos.linhas[d.i];
    if (la == null) return;
    final casa = b.prateleira != null && b.prateleira == _casa;
    b.daCasa = casa;
    if (!b.enfeite) {
      final it = b.item!, o = it.obra;
      final cur = o.volumes != null ? o.volumeAtual - 1 : 0;
      _le(b, it, cur);
      b.fita = casa && o.lendo && b.j == cur && u > .7;
      b.fitaEscala = suave((u - .7) / .24);
    }
    if (!casa) {
      b.alfa = _outras;
      if (b.alfa < .01) return;
      b.py = (la.y - _ya) * _esc;
      b.giro = b.enfeite ? 90 : d.a;
      if (!b.enfeite) _cantos(b);
      b.puxa = d.z * _esc + (b.enfeite ? b.t / 2 : 0);
      b.sobe = 0;
      b.chega = 1;
      _pinta3(b, (d.x - _xa) * _esc, 0);
      return;
    }
    final eu = identical(b, _eu);
    final k = b.enfeite
        ? (b.ordem - _eu!.ordem).abs()
        : b.item!.caixas
              .where((v) => v.prateleira != null)
              .map((v) => (v.ordem - _eu!.ordem).abs())
              .reduce(math.min);
    final at = math.min(.15, k * .011);
    final v = prende((u - at) / (1 - .15), 0, 1), ei = jerkMinimo(v);
    final x = mistura((d.x - _xa) * _esc, b.x, ei);
    b.alfa = 1;
    b.py = 0;
    b.sobe = mistura(math.max(0, la.y - d.y) * _esc, b.sobe, ei);
    b.chega = 1;
    if (b.enfeite) {
      b.puxa = mistura(d.z * _esc + b.t / 2, b.puxa, ei);
      _pinta3(b, x, 0);
      return;
    }
    var th = b.giro, zp = mistura(d.z * _esc, b.puxa, ei);
    if (eu) {
      final g = prende((u - .13) / .69, 0, 1);
      final m = 1 - math.pow(1 - g, 3) * (1 + 3 * g);
      const c = 1.25;
      final w = m - 1, volta = 1 + (c + 1) * w * w * w + c * w * w;
      th = d.a > 40
          ? mistura(d.a, b.giro, volta)
          : mistura(d.a, b.giro, m) +
                24 *
                    math.sin(math.pi * g) *
                    math.sin(2 * math.pi * g * .5 + .2) *
                    (1 - g);
      zp += b.w * 1.02 * jerkMinimo(u / .36) * (1 - jerkMinimo((u - .46) / .5));
      b.chega = 1 - .75 * sino(u);
    } else {
      th = mistura(d.a, b.giro, jerkMinimo((u - .02 - at) / .52));
      if (d.a > 40 && b.item!.caixas.length == 1) {
        th += (x < 0 ? -1 : 1) * 8 * sino((u - .08 - at) / .72);
      }
    }
    b.giro = th;
    _cantos(b);
    b.puxa = zp;
    if (eu) {
      final kb = (u - .36) / .46;
      b.brilho = kb > 0 && kb < 1 ? -.45 + 1.9 * kb : null;
    }
    _pinta3(b, x, eu ? 6000 : 0);
  }

  void _le(Caixa b, ItemFila it, int cur) {
    b.miolo = it.obra.terminada || b.j < cur
        ? 1
        : b.j > cur
        ? 0
        : prende(it.pagina.x, 0, 1);
  }

  void _pinta3(Caixa b, double x, int mais) {
    final g = lente;
    final (cx, cy, k) = _cam.naTela((x, b.py, 0));
    final m = (b.e + b.w) / k;
    if (k < .1 ||
        cx + m < -g.cx - 40 ||
        cx - m > g.w - g.cx + 40 ||
        cy - b.h / k * 1.15 > g.h - g.horizonte + 30 ||
        cy < -g.horizonte - 60) {
      return;
    }
    _desenha(
      b,
      x,
      6000 +
          mais -
          arredonda(math.min(math.max(0, (x - _cam.olho).abs() - b.e), 5500))
              .toInt(),
    );
  }

  void _tampos() {
    final feitas = <int>{};
    for (final l in _linhas) {
      final p = l.caixas.first, q = l.caixas.last;
      final a = p.x0 - p.e - l.margemE, b = q.x0 + q.e + l.margemD;
      if (_u == null) {
        final longe = b < -lente.w / 2 - 200 || a > lente.w / 2 + 200;
        _tabua(l.i, a, b, 0, 8, longe ? 0 : 1);
        continue;
      }
      final la = _pontos.linhas[l.i];
      if (la == null) continue;
      final casa = l == _casa, e = casa ? _e : 0.0;
      _tabua(
        l.i,
        mistura((la.x0 - _xa) * _esc, a, e),
        mistura((la.x1 - _xa) * _esc, b, e),
        (la.y - _ya) * _esc,
        _borda,
        casa ? 1 : _outras,
      );
      feitas.add(l.i);
    }
    if (_u == null) return;
    _pontos.linhas.forEach((i, la) {
      if (feitas.contains(i)) return;
      _tabua(
        i,
        (la.x0 - _xa) * _esc,
        (la.x1 - _xa) * _esc,
        (la.y - _ya) * _esc,
        _borda,
        _outras,
      );
    });
  }

  /// Anda as molas da prateleira aberta. `true` enquanto algo se mexe.
  bool passo(double ms, {double? arrasto}) {
    var mexe = false;
    void anda(MolaSolta m) {
      if ((m.x != m.alvo || m.v != 0) && m.passo(ms)) mexe = true;
    }

    if (arrasto == null) {
      anda(pos);
    }
    final v = arrasto ?? pos.v;
    folga.alvo = (pos.alvo - pos.x).abs() > 2.2 || v.abs() > 12 ? 0 : 1;
    anda(folga);
    for (final it in fila) {
      anda(it.volume);
      anda(it.pagina);
      anda(it.abre);
      for (final b in it.caixas) {
        anda(b.sobre);
      }
    }
    for (final b in _enfeites) {
      anda(b.sobre);
    }
    final k = prende(arredonda(pos.x), 0, fila.length - 1.0).toInt();
    if ((pos.alvo - pos.x).abs() < 1.3) foco = fila[k];
    return mexe;
  }

  /// Quem está sob o ponto, na prateleira aberta.
  Caixa? sob(double px, double py) {
    final x = px - lente.cx, y = py - lente.horizonte;
    Caixa? melhor;
    for (final b in _seq) {
      if ((x - b.x).abs() < b.e + 4 &&
          y > lente.chao - b.h - 4 &&
          y < lente.chao + 14) {
        if (melhor == null || b.x.abs() < melhor.x.abs()) melhor = b;
      }
    }
    return melhor;
  }

  /// Faz a conta de um quadro e devolve as faces, de trás para a frente.
  List<Pedaco> quadro() {
    _cena.clear();
    _tabuas.clear();
    _arruma(pos.x);
    for (final b in _seq) {
      b.x = b.x0;
    }
    if (_u != null) {
      _poeVoo();
    } else {
      _parada();
    }
    _tampos();
    final meia = lente.w / 2 + 60;
    for (final it in itens) {
      if (!it.naFila) continue;
      for (final b in it.caixas) {
        if (b.prateleira == null) continue;
        b.py = 0;
        b.sobe = 0;
        if (_u != null) {
          _voa(b);
          continue;
        }
        if (b.x.abs() - b.e > meia + 80) continue;
        final cur = it.obra.volumes != null ? it.obra.volumeAtual - 1 : 0;
        _le(b, it, cur);
        b.fita = it.obra.lendo && b.j == cur;
        b.brilho = null;
        b.daCasa = false;
        final d = math.max(0.0, b.x.abs() - b.e);
        _desenha(b, b.x, arredonda(5000 - math.min(d, 1100)).toInt());
      }
    }
    for (final b in _enfeites) {
      b.py = 0;
      b.alfa = 1;
      if (_u != null) {
        _voa(b);
      } else if (b.x.abs() - b.e <= meia + 40) {
        final d = math.max(0.0, b.x.abs() - b.e);
        _desenha(b, b.x, arredonda(5000 - math.min(d, 1100)).toInt());
      }
    }
    return _pinta();
  }

  static V3 _escurece(V3 c, double t) =>
      (c.$1 * (1 - t) / 255, c.$2 * (1 - t) / 255, c.$3 * (1 - t) / 255);

  List<Pedaco> _pinta() {
    final s = <Pedaco>[];
    final g = lente;
    void solta(
      _Feita? f,
      Material3D m, {
      double al = 1,
      (double, double, double, double)? rec,
    }) {
      if (f != null) {
        s.add(Pedaco(f.f, f.w, f.h, m, opacidade: al, recorte: rec));
      }
    }

    for (final t in _tabuas) {
      solta(t.tampo, Material3D.tampo, al: t.alfa);
      solta(t.sombra, Material3D.sombraTampo, al: t.alfa);
    }
    final porLinha = {for (final t in _tabuas) t.i: t};
    _Tabua? tabua(Caixa b) => porLinha[_u != null ? b.li : b.prateleira?.i];

    for (final p in _cena) {
      final t = tabua(p.caixa);
      if (t == null) continue;
      final f = p.fSombra;
      if (f != null) {
        const q = 74.0;
        final (ox, oy, ow) = f.f.o;
        final (ux, uy, uw) = f.f.u;
        final (vx, vy, vw) = f.f.v;
        s.add(
          Pedaco(
            Face3D(
              (
                ox - q * ux - q * vx,
                oy - q * uy - q * vy,
                ow - q * uw - q * vw,
              ),
              f.f.u,
              f.f.v,
            ),
            f.w + 2 * q,
            f.h + 2 * q,
            Material3D.sombraLivro,
            opacidade: p.sombra * p.opacidade,
            lx: -f.w / 2 - q,
            ly: -f.h / 2 - q,
            lw: f.w + 2 * q,
            lh: f.h + 2 * q,
            a0: f.w / 2,
            a1: f.h / 2,
            a2: 1,
            recorte: t.reta,
          ),
        );
      }
      solta(
        p.fSobj,
        Material3D.sombraEnfeite,
        al: p.opacidade * (1 - math.min(1, p.lev / 60)),
        rec: t.reta,
      );
    }

    final vidro =
        _reflexo / math.max(8, g.chao * g.zFrente / (g.foco - g.zFrente));
    for (final p in _cena) {
      final b = p.caixa, t = tabua(b);
      if (t == null) continue;
      if (p.fRobj case final f?) {
        final v = vagas[b.chave];
        if (v != null) {
          const a = 1 + 2 * _folgaX, h = 1 + _folgaY + _folgaB;
          s.add(
            Pedaco(
              f.f,
              f.w,
              f.h,
              Material3D.enfeite,
              opacidade: p.opacidade,
              fonte: Fonte.enfeite,
              lx: v[0] + v[2] * _folgaX / a,
              ly: v[1] + v[3] * (1 + _folgaY) / h,
              lw: v[2] / a,
              lh: -v[3] * f.h / b.h / h,
              reflexo: vidro,
              recorte: t.reta,
            ),
          );
        }
        continue;
      }
      if (b.enfeite) continue;
      final al = p.reflexo * p.opacidade;
      final cor = b.item!.obra.corDo(b.volume);
      if (p.fRverso case final f?) {
        s.add(
          Pedaco(
            f.f,
            f.w,
            f.h,
            Material3D.liso,
            opacidade: al,
            cor: _escurece(cor, .4),
            ca: 1,
            reflexo: vidro,
            recorte: t.reta,
          ),
        );
      }
      for (final (f, fonte) in [
        (p.fRlomb, Fonte.lombada),
        (p.fRcapa, Fonte.capa),
      ]) {
        if (f == null) continue;
        s.add(
          Pedaco(
            f.f,
            f.w,
            f.h,
            Material3D.capaLonge,
            opacidade: al,
            fonte: fonte,
            caixa: b,
            ly: 1,
            lh: -f.h / b.h,
            reflexo: vidro,
            recorte: t.reta,
          ),
        );
      }
    }
    for (final t in _tabuas) {
      solta(t.borda, Material3D.borda, al: t.alfa);
    }

    final ordem = List.generate(_cena.length, (i) => i)
      ..sort((a, b) {
        final d = _cena[a].z.compareTo(_cena[b].z);
        return d != 0 ? d : a.compareTo(b);
      });
    for (final i in ordem) {
      final p = _cena[i], b = p.caixa;
      if (b.enfeite) {
        final v = vagas[b.chave], f = p.fObj;
        if (v == null || f == null) continue;
        s.add(
          Pedaco(
            f.f,
            f.w,
            f.h,
            Material3D.enfeite,
            opacidade: p.opacidade,
            fonte: Fonte.enfeite,
            lx: v[0],
            ly: v[1],
            lw: v[2],
            lh: v[3],
          ),
        );
        continue;
      }
      _livro(s, p, b);
    }
    return s;
  }

  void _livro(List<Pedaco> s, _Peca p, Caixa b) {
    final o = b.item!.obra, vol = b.volume, al = p.opacidade;
    final cor = o.corDo(vol);
    final bd = o.manga ? 1.5 : math.max(2.0, b.h * .009);
    final lido = _u != null && b.daCasa ? _e : 0.0;
    final escuro = _escurece(cor, .32);
    if (p.fTopo case final f?) {
      s.add(
        Pedaco(
          f.f,
          f.w,
          f.h,
          Material3D.topo, //
          opacidade: al,
          folhas: 1,
          cor: escuro,
          ca: 2.5,
          a0: f.h,
          a1: bd,
          a2: b.miolo,
          a3: lido,
        ),
      );
    }
    if (p.fTopb case final f?) {
      s.add(
        Pedaco(
          f.f,
          f.w,
          f.h,
          Material3D.topo, //
          opacidade: al,
          folhas: 1,
          cor: escuro,
          ca: 1.2,
          a0: f.h,
          a1: bd,
          a2: b.miolo,
          a3: lido,
        ),
      );
    }
    if (p.fVerso case final f?) {
      s.add(
        Pedaco(
          f.f,
          f.w,
          f.h,
          Material3D.verso, //
          opacidade: al,
          a0: p.verso,
          cor: _escurece(cor, .1),
          ca: 1,
        ),
      );
    }
    if (p.fCorte case final f?) {
      s.add(
        Pedaco(
          f.f,
          f.w,
          f.h,
          Material3D.corte, //
          opacidade: al,
          folhas: 1,
          cor: escuro,
          a0: f.w,
          a1: bd,
          a2: b.miolo,
          a3: lido,
        ),
      );
    }
    if (p.fMarca case final f?) {
      s.add(
        Pedaco(
          f.f,
          f.w,
          f.h,
          Material3D.liso, //
          opacidade: al * p.marca,
          cor: _fita(o.cor),
          ca: 1,
        ),
      );
    }
    if (p.fLomb case final f?) {
      s.add(
        Pedaco(
          f.f,
          f.w,
          f.h,
          Material3D.lombada, //
          opacidade: al,
          fonte: Fonte.lombada,
          caixa: b,
          a0: p.lomb,
        ),
      );
    }
    if (p.fCapa case final f?) {
      s.add(
        Pedaco(
          f.f,
          f.w,
          f.h,
          Material3D.capa, //
          opacidade: al,
          fonte: Fonte.capa,
          caixa: b,
          a0: p.capa,
          a1: o.manga ? 1 : 0,
          a2: b.brilho ?? -99,
        ),
      );
    }
    if (p.fFina case final f?) {
      s.add(
        Pedaco(
          f.f,
          f.w,
          f.h,
          Material3D.capaLonge, //
          opacidade: al,
          fonte: Fonte.capa,
          caixa: b,
          a0: p.fina,
        ),
      );
    }
  }

  static V3 _fita(V3 c) {
    final l = (c.$1 * .3 + c.$2 * .59 + c.$3 * .11) / 255;
    final (V3 b, t) = l > .6
        ? (const (40.0, 26.0, 18.0), .42)
        : l < .15
        ? (const (150.0, 40.0, 46.0), .8)
        : (const (0.0, 0.0, 0.0), .08);
    double m(double x, double y) => mistura(x, y, t).roundToDouble() / 255;
    return (m(c.$1, b.$1), m(c.$2, b.$2), m(c.$3, b.$3));
  }
}
