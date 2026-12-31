/// O que todo enfeite tem: molas, atrasos, pedaços soltos, hábitos e o passo
/// de um quadro. Porta o `cria` do design; o relógio é o da estante.
library;

import 'dart:math' as math;
import 'dart:ui';

import '../../movimento/mola.dart';
import '../enfeite_contrato.dart';
import 'desenhos.dart';
import 'svg.dart';

const grau = math.pi / 180;

double lim(double v, double a, double b) => v < a ? a : (v > b ? b : v);
double mix(double a, double b, double t) => a + (b - a) * t;
double vaivem(double t) =>
    t < .5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;
double sai(double t) => 1 - math.pow(1 - t, 3).toDouble();
double voltaAng(double a) {
  a = a.remainder(math.pi * 2);
  return a > math.pi
      ? a - math.pi * 2
      : a < -math.pi
      ? a + math.pi * 2
      : a;
}

/// O gerador com semente do design (`sorte`), para repetir os mesmos números.
class Semente implements math.Random {
  Semente(this._s);
  int _s;
  @override
  double nextDouble() {
    _s = (_s + 0x6D2B79F5) & 0xffffffff;
    var t = ((_s ^ (_s >> 15)) * (1 | _s)) & 0xffffffff;
    t = ((t + (((t ^ (t >> 7)) * (61 | t)) & 0xffffffff)) ^ t) & 0xffffffff;
    return (t ^ (t >> 14)) / 4294967296;
  }

  @override
  bool nextBool() => nextDouble() < .5;
  @override
  int nextInt(int max) => (nextDouble() * max).floor();
}

/// Pedaço solto: corpo rígido contra o tampo, com os livros vizinhos de parede.
class Corpo {
  Corpo({
    required this.x,
    required this.y,
    required this.pts,
    this.a = 0,
    this.e = .32,
    this.mu = .45,
    this.atrito = 2.4,
    this.leve = 10,
    this.chao,
    this.esq,
    this.dir,
  });

  double x, y, a, vx = 0, vy = 0, w = 0;
  final double e, mu, atrito, leve;
  double? chao, esq, dir;
  final List<(double, double)> pts;
  bool dorme = false, solto = false, livre = false;
  double quieto = 0, vida = 0;
  late final double casaX, casaY, casaA;
  late final double _inercia =
      pts.fold(0.0, (s, p) => s + p.$1 * p.$1 + p.$2 * p.$2) / pts.length * .62;

  bool passo(double ms) {
    if (dorme) return false;
    var n = math.max(1, (ms / 4 + .5).floor());
    final h = ms / 1000 / n;
    vida += ms;
    final i = _inercia;
    while (n-- > 0) {
      vy += 1900 * h;
      x += vx * h;
      y += vy * h;
      a += w * h;
      final s = math.sin(a), k = math.cos(a);
      var pen = 0.0;
      var toca = 0;
      for (final p in pts) {
        final rx = p.$1 * k - p.$2 * s, ry = p.$1 * s + p.$2 * k;
        final f = y + ry - chao!;
        if (f > 0) {
          toca++;
          pen = math.max(pen, f);
          final vn = vy + w * rx, vt = vx - w * ry;
          if (vn > 0) {
            final eq = vn < 70 ? 0.0 : e, jn = (1 + eq) * vn / (1 + rx * rx / i);
            vy -= jn;
            w -= jn * rx / i;
            final jt = lim(-vt / (1 + ry * ry / i), -mu * jn, mu * jn);
            vx += jt;
            w -= jt * ry / i;
          }
        }
        final px = x + rx;
        if (px < esq! && vx < 0) {
          vx *= -.35;
          w *= .7;
          x += (esq! - px) * .5;
        } else if (px > dir! && vx > 0) {
          vx *= -.35;
          w *= .7;
          x -= (px - dir!) * .5;
        }
      }
      if (pen > 0) {
        y -= pen;
        final am = math.exp(-atrito * h * toca);
        w *= am;
        vx *= am;
        if (vx.abs() + w.abs() * 8 + vy.abs() < 26) {
          quieto += h * 1000;
        } else {
          quieto = 0;
        }
      }
    }
    if (quieto > 140 || vida > 5000) {
      dorme = true;
      vx = vy = w = 0;
    }
    return !dorme;
  }

  void pula(double py, [double px = 0, double pw = 0]) {
    vy -= py;
    vx += px;
    w += pw;
    dorme = false;
    quieto = 0;
    vida = 0;
  }

  void _emCasa() {
    x = casaX;
    y = casaY;
    a = casaA;
  }
}

class _Atraso {
  _Atraso(this.t, this.d, this.fn, this.fim);
  double t;
  final double d;
  final void Function(double) fn;
  final void Function()? fim;
}

/// Um hábito: de tempos em tempos, só quando visível e inteiro.
typedef Habito = (double, double, void Function());

/// Uma instância viva de enfeite.
/// Daqui a quanto um movimento lento pede o quadro seguinte. A estante dorme no
/// meio e redesenha bem menos que a tela.
const intervaloManso = 16.0;

abstract class EnfeiteVivo implements Enfeite {
  EnfeiteVivo(
    this.nome, {
    required this.rotulo,
    required this.tamanho,
    required this.peso,
    required this.limiar,
    this.calmo = false,
  }) : cena = Cena(Modelo.de(nome, desenhos[nome]!));

  @override
  final String nome;
  @override
  final String rotulo;
  @override
  final Size tamanho;
  @override
  final double peso;

  /// Força a partir da qual quebra.
  final double limiar;
  final bool calmo;
  final Cena cena;

  /// Trocáveis nos testes: a sorte das reações e a dos intervalos dos hábitos.
  math.Random sorte = math.Random();
  math.Random sorteHabitos = math.Random();

  @override
  bool mal = false;

  /// Velocidade do vento já alisada e o tempo de vida do enfeite.
  double v = 0, t = 0;
  double _vA = 0, _semAr = 0, _conserto = 0;
  bool _arde = false, _vivo = true, _andando = false, _devagar = false;

  /// Movendo-se, mas tão pouco que não precisa de todos os quadros.
  bool get devagar => _devagar;

  /// Cada espécie diz quando o que resta de movimento é lento.
  bool get manso => false;

  bool get ligado => _vivo && !calmo;

  /// Só para os testes: segura os hábitos sem tirar o enfeite de cena.
  bool pausaHabitos = false;

  List<MolaSolta> get molas;
  final corpos = <Corpo>[];
  var _atrasos = <_Atraso>[];
  List<double>? _esperas;

  // ---- o que cada espécie preenche
  List<Habito> get habitos => const [];
  void arDo(double v, double s) {}
  void pousaDo(double f) {}
  void quebra(double f) {}

  /// Começa o conserto e diz quanto demora, em ms.
  double consertaDo();
  void toqueDo() {}

  /// Passa o estado para as peças. `true` se há movimento de fundo.
  bool quadro(double ms);

  /// Chamado uma vez pela loja, depois de montar.
  void comeca() => quadro(0);

  Peca p(String nome) => cena.p(nome);

  /// Interpola de 0 a 1 em [d] ms, depois de um atraso.
  void vai(
    double d,
    void Function(double) fn, [
    double atraso = 0,
    void Function()? fim,
  ]) {
    if (calmo) {
      d = 1;
      atraso = 0;
    }
    _atrasos.add(_Atraso(-atraso, d, fn, fim));
  }

  /// Só esperar e fazer.
  void depois(double ms, void Function() fim) => vai(1, (_) {}, ms, fim);

  Corpo corpo(Corpo c) {
    c.chao ??= tamanho.height;
    c.esq ??= -4;
    c.dir ??= tamanho.width + 4;
    c
      ..casaX = c.x
      ..casaY = c.y
      ..casaA = c.a;
    corpos.add(c);
    return c;
  }

  void solto(Corpo c, double vx, double vy, double w) {
    c
      .._emCasa()
      ..vx = vx
      ..vy = vy
      ..w = w
      ..vida = 0
      ..quieto = 0
      ..dorme = false
      ..solto = true
      ..livre = true;
    if (calmo) {
      while (c.passo(16)) {}
    }
  }

  /// O pedaço volta voando em arco e encaixa.
  void junta(
    Corpo c,
    double d, [
    double atraso = 0,
    double alto = 26,
    void Function()? fim,
  ]) {
    final a0 = voltaAng(c.a), x0 = c.x, y0 = c.y;
    c.solto = false;
    vai(
      d,
      (t) {
        final f = t < 1 ? vaivem(t) : 1.0;
        c.x = mix(x0, c.casaX, f);
        c.y = mix(y0, c.casaY, f) - math.sin(math.pi * f) * alto;
        c.a = mix(a0, c.casaA, sai(t));
      },
      atraso,
      () {
        c
          .._emCasa()
          ..livre = false;
        fim?.call();
      },
    );
  }

  final _af = Af();

  /// Um `transform` novo, para montar e entregar a uma peça na hora.
  Af get af => _af.zera();

  void poe(Peca e, Corpo c, {double? boia}) {
    final b = c.livre ? (boia ?? this.boia) : 0.0;
    e.tr(
      af
        ..t(c.x, c.y - math.max(0, b) * c.leve)
        ..r(c.a / grau + b * 5),
    );
  }

  /// Quanto o vento está levantando os pedaços.
  double boia = 0;

  @override
  int get versao => cena.versao;

  @override
  void pinta(Canvas c, double escala) => cena.pinta(c, escala);

  @override
  bool passo(double bruto) {
    // vindo de parado, o primeiro quadro é curto como no navegador
    final ms = lim(bruto, 0, _andando || _devagar ? 48 : 16);
    _habitua(bruto);
    if (calmo) {
      _assenta();
      return _andando = false;
    }
    t += ms;
    var mexe = false;
    _semAr += ms;
    if (_semAr > 90) _vA = 0;
    v += (_vA - v) * math.min(1, ms / 70);
    if (v.abs() < 2 && _vA == 0) {
      v = 0;
    } else {
      mexe = true;
    }
    if (mexe || _arde) {
      _arde = mexe;
      arDo(v, lim((v.abs() * .8 - v * .2) / 1500, -.2, 1));
    }
    for (final m in molas) {
      if (m.passo(ms)) mexe = true;
    }
    for (final c in corpos) {
      if (c.solto && c.passo(ms)) mexe = true;
    }
    if (_atrasos.isNotEmpty) {
      _rodaAtrasos(ms);
      mexe = true;
    }
    final fundo = quadro(ms);
    final anda = mexe || (fundo && _vivo);
    _devagar =
        anda &&
        _vivo &&
        !mal &&
        v == 0 &&
        _atrasos.isEmpty &&
        !corpos.any((c) => c.solto && !c.dorme) &&
        manso;
    return _andando = anda && !_devagar;
  }

  void _rodaAtrasos(double ms) {
    final lista = _atrasos;
    _atrasos = [];
    for (final k in lista) {
      k.t += ms;
      if (k.t < 0) {
        _atrasos.add(k);
        continue;
      }
      final f = math.min(1.0, k.t / k.d);
      k.fn(f);
      if (f < 1) {
        _atrasos.add(k);
      } else {
        k.fim?.call();
      }
    }
  }

  /// "Reduzir movimento": leva tudo ao fim na hora.
  void _assenta() {
    for (var i = 0; i < 16 && _atrasos.isNotEmpty; i++) {
      _rodaAtrasos(16);
    }
    for (final m in molas) {
      m
        ..x = m.alvo
        ..v = 0;
    }
    for (final c in corpos) {
      while (c.solto && c.passo(16)) {}
    }
    v = _vA = 0;
    _arde = false;
    quadro(16);
  }

  List<double> get _contas => _esperas ??= [
    for (final h in habitos) mix(h.$1, h.$2, sorteHabitos.nextDouble()),
  ];

  void _habitua(double ms) {
    _conserto -= ms;
    if (!ligado || pausaHabitos || habitos.isEmpty) return;
    final c = _contas;
    for (var i = 0; i < c.length; i++) {
      c[i] -= ms;
      if (c[i] > 0) continue;
      final h = habitos[i];
      if (!mal && _conserto <= 0) h.$3();
      c[i] = mix(h.$1, h.$2, sorteHabitos.nextDouble());
    }
  }

  @override
  double? get proximoHabito {
    if (!ligado) return null;
    final proximo = pausaHabitos || mal || habitos.isEmpty
        ? null
        : math.max(0.0, _contas.reduce(math.min));
    if (!_devagar) return proximo;
    return math.min(intervaloManso, proximo ?? intervaloManso);
  }

  @override
  set vivo(bool l) {
    if (l == _vivo) return;
    _vivo = l;
    _devagar = false;
    _esperas = null;
  }

  @override
  void ar(double velocidade) {
    if (calmo) return;
    _vA = lim(velocidade, -4000, 4000);
    _semAr = 0;
    if (!_arde && _vA.abs() < 2) return;
    _arde = true;
  }

  @override
  bool pousa(double forca) {
    final f = lim(forca, 0, 1);
    _vA = 0;
    v *= .3;
    _arde = true;
    pousaDo(f);
    if (!mal && f >= limiar && _conserto <= 0) {
      mal = true;
      cena.versao++;
      quebra(f);
    } else if (mal && f > .12) {
      for (final c in corpos) {
        if (c.solto) {
          c.pula(
            90 + f * 170,
            (sorte.nextDouble() - .5) * 50 * f,
            (sorte.nextDouble() - .5) * 3 * f,
          );
        }
      }
    }
    if (calmo) _assenta();
    return mal;
  }

  @override
  double conserta() {
    if (!mal) return 0;
    mal = false;
    cena.versao++;
    var ms = consertaDo();
    if (calmo) ms = 60;
    _conserto = ms;
    if (calmo) _assenta();
    return ms;
  }

  @override
  void toque() {
    if (mal) {
      conserta();
      return;
    }
    toqueDo();
    if (calmo) _assenta();
  }

  @override
  void solta() => cena.solta();

  // ---- peças que vários enfeites usam

  /// Poeira que sobe e some.
  void poeira(double x, double y, double f) {
    const q = [(-16.0, 0.0), (-6.0, -4.0), (7.0, -3.0), (17.0, 1.0), (0.0, 1.0)];
    vai(620, (t) {
      p('po').op(t < 1 ? math.pow(1 - t, 1.6) * .5 : 0);
      for (var i = 0; i < q.length; i++) {
        p('po$i').tr(
          af
            ..t(
              x + q[i].$1 * (.5 + sai(t) * 1.3) * f,
              y + q[i].$2 * f - sai(t) * (7 + i * 2),
            )
            ..s(.35 + sai(t) * .75 * f),
        );
      }
    });
  }

  /// Mola espiral vista de lado, saindo de (x, y).
  void poeMola(
    String k,
    double x,
    double y,
    double a,
    double len,
    double r,
    int voltas,
  ) {
    p(k).tr(
      af
        ..t(x, y)
        ..r(a),
    );
    Path helice() {
      final d = Path();
      final n = voltas * 14;
      for (var i = 0; i <= n; i++) {
        final t = i / n, ang = t * voltas * math.pi * 2, raio = r * (1 - t * .35);
        final px = math.sin(ang) * raio,
            py = -len * t + math.cos(ang) * raio * .34 - r * .34;
        i == 0 ? d.moveTo(px, py) : d.lineTo(px, py);
      }
      return d;
    }

    final chave = (len * 50).round();
    p('${k}a').d(chave, helice);
    p('${k}b').d(chave, helice);
  }
}
