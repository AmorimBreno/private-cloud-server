import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'cores.dart';

/// Partida macia e chegada longa: dá tempo de ver a imagem viajando.
double _curva(double t) => 1 - math.pow(1 - math.pow(t, 1.7), 2.5).toDouble();

class _M {
  double x = 0, v = 0, alvo = 0, k = 1500, c = 71;
  void anda(double ms) {
    if (ms <= 0) return;
    final n = math.max(1, (ms / 2).round()), h = ms / 1000 / n;
    for (var i = 0; i < n; i++) {
      v += (-k * (x - alvo) - c * v) * h;
      x += v * h;
    }
  }

  void poe(double y) {
    x = y;
    v = 0;
  }
}

/// A viagem do cartão até a ficha e de volta. Cada canto da imagem tem a sua
/// mola: o que está na frente do movimento chega antes, e a imagem se inclina
/// um pouco no caminho. A página se abre em volta dela pela mesma janela.
class Viagem extends ChangeNotifier {
  Viagem(TickerProvider vsync) {
    _relogio = vsync.createTicker(_quadro);
  }
  static const dura = 440.0;

  late final Ticker _relogio;
  Duration? _antes;

  double u = 0, _u0 = 0, _u1 = 1, _tau = 1, _dur = dura;
  bool voa = false;

  /// Cartão largo: quem viaja é a cena, e não a capa.
  bool larga = false;

  /// Vem de fora do painel (a barra lateral): a página aparece, sem janela.
  bool sopro = false;

  Rect? de;
  Rect para = Rect.zero;
  Size tela = Size.zero;
  double _r0 = 0;

  /// Quanto da origem os recortes escondiam (esquerda, topo, direita, base), em partes.
  EdgeInsets? corte;

  /// Relê a origem a cada quadro, na volta: o cartão pode estar andando.
  Rect? Function()? persegue;
  VoidCallback? _fim;

  final _cantos = List.generate(8, (_) => _M());
  final _jan = List.generate(4, (_) => _M());
  final _tit = _M()
    ..k = 2920
    ..c = 99.5;

  double get titulo => limita(_tit.x, 0, 1);
  double get raioOrigem => _r0;

  void parte({
    required Rect? origem,
    required Rect destino,
    required Size area,
    required double raio,
    required bool larga,
    required bool sopro,
    EdgeInsets? corte,
    required bool seco,
    required VoidCallback aoFim,
  }) {
    this
      ..larga = larga
      ..sopro = sopro
      ..de = origem
      ..para = destino
      ..tela = area
      ..corte = corte;
    _r0 = raio;
    u = _u0 = 0;
    _u1 = 1;
    _tau = 0;
    _dur = origem == null ? 320 : dura;
    _fim = aoFim;
    _comeca(seco);
    if (origem != null) {
      _afina(origem, destino);
      _miras();
      _tit.poe(0);
      for (final m in [..._cantos, ..._jan]) {
        m.poe(m.alvo);
      }
    }
    notifyListeners();
  }

  /// Volta para [origem]; sem ela, a página se apaga encolhendo.
  void volta({
    required Rect? origem,
    required Rect destino,
    required Size area,
    required double raio,
    required bool larga,
    required bool sopro,
    EdgeInsets? corte,
    double desloca = 0,
    Rect? Function()? persegue,
    required bool seco,
    required VoidCallback aoFim,
  }) {
    final voava = voa && de != null;
    _u0 = u;
    _u1 = 0;
    _tau = 0;
    _fim = aoFim;
    tela = area;
    if (origem == null || (voava && larga != this.larga)) {
      de = null;
      _dur = 240;
    } else {
      _dur = dura * math.max(.45, math.sqrt(_u0));
      if (!voava) {
        this
          ..larga = larga
          ..sopro = sopro;
        para = destino;
        final q = _quadro4(destino);
        for (var i = 0; i < 8; i++) {
          _cantos[i].poe(q[i] + (i.isEven ? desloca * destino.width : 0));
        }
        final j = [0.0, area.width, area.height, 0.0];
        for (var i = 0; i < 4; i++) {
          _jan[i].poe(j[i]);
        }
        _tit.poe(1);
      }
      de = origem;
      _r0 = raio;
      this.corte = corte;
      this.persegue = persegue;
      _afina(para, origem);
    }
    _comeca(seco);
    notifyListeners();
  }

  /// Reabre no meio da volta.
  void reabre(VoidCallback aoFim) {
    persegue = null;
    _u0 = u;
    _u1 = 1;
    _tau = 0;
    _dur = dura * math.max(.45, math.sqrt(1 - _u0));
    _fim = aoFim;
    if (de != null) _afina(de!, para);
    _comeca(false);
  }

  void _comeca(bool seco) {
    voa = true;
    if (seco) {
      _dur = 1;
    }
    _antes = null;
    if (!_relogio.isActive) _relogio.start();
  }

  void _quadro(Duration t) {
    final ms = _antes == null ? 0.0 : (t - _antes!).inMicroseconds / 1000;
    _antes = t;
    _tau = math.min(1, _tau + ms / _dur);
    u = misto(_u0, _u1, _curva(_tau));
    if (_dur == 1 && _tau >= 1) return _pousa();
    if (de != null) {
      if (_u1 == 0) {
        final n = persegue?.call();
        if (n != null && n.width > 1) de = n;
      }
      _miras();
      _tit.anda(ms);
      var q = 0.0;
      for (var i = 0; i < 12; i++) {
        final m = i < 8 ? _cantos[i] : _jan[i - 8];
        m.anda(ms);
        if (i < 8 || !larga || i == 10) q = math.max(q, (m.x - m.alvo).abs() + m.v.abs() * .008);
      }
      if (_tau >= 1 && q < .4) return _pousa();
    } else if (_tau >= 1) {
      return _pousa();
    }
    notifyListeners();
  }

  void termina() {
    if (!voa) return;
    u = _u0 = _u1 = 1;
    _pousa();
  }

  void _pousa() {
    _relogio.stop();
    voa = false;
    u = _u1;
    persegue = null;
    if (_u1 == 1) de = null;
    final f = _fim;
    _fim = null;
    notifyListeners();
    f?.call();
  }

  static List<double> _quadro4(Rect r) => [r.left, r.top, r.right, r.top, r.right, r.bottom, r.left, r.bottom];

  void _miras() {
    final a = _quadro4(de!), b = _quadro4(para);
    for (var i = 0; i < 8; i++) {
      _cantos[i].alvo = misto(a[i], b[i], u);
    }
    _tit.alvo = u;
    final o = de!, c = corte;
    final v = c == null
        ? o
        : Rect.fromLTRB(
            o.left + c.left * o.width,
            o.top + c.top * o.height,
            o.right - c.right * o.width,
            o.bottom - c.bottom * o.height,
          );
    final d = math.min(o.width, o.height) * .03 + 1;
    final k = sopro ? 1.0 : (larga ? u : limita(u * 1.55, 0, 1));
    _jan[0].alvo = misto(v.top + d, 0, k);
    _jan[1].alvo = misto(v.right - d, tela.width, k);
    _jan[2].alvo = misto(v.bottom - d, tela.height, larga ? k * k : k);
    _jan[3].alvo = misto(v.left + d, 0, k);
  }

  // quem está na frente do movimento chega antes, e o esticão nunca passa de ~15% da peça
  void _afina(Rect a, Rect b) {
    final d = b.center - a.center, dist = math.max(1.0, d.distance), vel = 2.1 * dist / (_dur / 1000);
    final dl =
        (larga ? .16 : 1) * math.min(.034, .15 * math.min(a.width + b.width, a.height + b.height) / 2 / vel);
    final pr = [for (final (x, y) in const [(-1, -1), (1, -1), (1, 1), (-1, 1)]) (x * d.dx + y * d.dy) / dist];
    final mn = pr.reduce(math.min), mx = pr.reduce(math.max), sp = mx - mn == 0 ? 1 : mx - mn;
    for (var i = 0; i < 4; i++) {
      final w = 1.84 / (.034 + dl * (1 - (pr[i] - mn) / sp));
      for (final m in [_cantos[i * 2], _cantos[i * 2 + 1]]) {
        m
          ..k = w * w
          ..c = 1.84 * w;
      }
    }
  }

  // ---- o que cada parte desenha

  /// Leva a peça, que mora em [para], para onde os cantos estão.
  Matrix4? peca(Size s) {
    if (de == null) return null;
    final q = [for (var i = 0; i < 8; i++) _cantos[i].x - (i.isEven ? para.left : para.top)];
    return cantos(s.width, s.height, q);
  }

  /// Cantos arredondados da peça, na medida dela.
  double raio(Size s, double fim) => de == null ? fim : misto(_r0 * s.width / math.max(1, de!.width), fim, limita(u, 0, 1));

  /// O recorte da origem some logo no começo.
  RRect recortePeca(Size s, double raioFim) {
    final r = Radius.circular(raio(s, raioFim)), c = corte;
    if (de == null || c == null) return RRect.fromRectAndRadius(Offset.zero & s, r);
    final k = limita(u * 2.4, 0, 1);
    double f(double c, double d) => k >= 1 ? 0 : math.max(0, misto(c * d, -90, k));
    return RRect.fromLTRBR(
      f(c.left, s.width),
      f(c.top, s.height),
      s.width - f(c.right, s.width),
      s.height - f(c.bottom, s.height),
      r,
    );
  }

  /// A janela por onde a página aparece.
  RRect? janela(Size s) {
    if (de == null || sopro) return null;
    var (t, r, b, l) = (_jan[0].x, _jan[1].x, _jan[2].x, _jan[3].x);
    if (larga) {
      final e = 1 - limita(u, 0, 1);
      t = math.max(_cantos[1].x, _cantos[3].x) + 3 * e;
      r = math.min(_cantos[2].x, _cantos[4].x) - 3 * e;
      l = math.max(_cantos[0].x, _cantos[6].x) + 3 * e;
    }
    return RRect.fromLTRBR(l, t, math.max(l, r), math.max(t, b), Radius.circular(misto(_r0, 24, math.min(1, u * 3))));
  }

  double get opacidadeDoChao {
    if (de == null || !sopro) return 1;
    final s = limita((u - .26) / .5, 0, 1);
    return s * s * (3 - 2 * s);
  }

  /// O que era do cartão se apaga sobre a imagem limpa.
  double get resto => de == null ? 0 : limita(1 - (u - .04) / .42, 0, 1);

  /// Quando os textos podem entrar.
  bool get coberta => _u1 == 1 && (de == null ? _dur != dura || !voa : u > (larga || sopro ? .7 : .78));

  /// Sem origem: aparece crescendo, some encolhendo.
  double get opacidadeSolta => de != null || !voa ? 1 : (_u1 == 1 ? u : 1 - _tau) * (_u1 == 1 ? 1 : _u0);
  double get escalaSolta => de != null || !voa ? 1 : (_u1 == 1 ? misto(.955, 1, u) : misto(1, .94, _tau));

  @override
  void dispose() {
    _relogio.dispose();
    super.dispose();
  }
}

/// A matriz que leva o retângulo w x h aos quatro cantos [p] (se, sd, id, ie).
Matrix4 cantos(double w, double h, List<double> p) {
  final [x0, y0, x1, y1, x2, y2, x3, y3] = p;
  final a1 = x1 - x2, a2 = x3 - x2, b1 = y1 - y2, b2 = y3 - y2;
  final sx = x0 - x1 + x2 - x3, sy = y0 - y1 + y2 - y3;
  var d = a1 * b2 - a2 * b1;
  if (d == 0) d = 1e-6;
  final g = (sx * b2 - a2 * sy) / d, k = (a1 * sy - sx * b1) / d;
  return Matrix4(
    (x1 - x0 + g * x1) / w, (y1 - y0 + g * y1) / w, 0, g / w, //
    (x3 - x0 + k * x3) / h, (y3 - y0 + k * y3) / h, 0, k / h, //
    0, 0, 1, 0, //
    x0, y0, 0, 1,
  );
}
