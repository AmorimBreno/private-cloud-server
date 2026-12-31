import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../comum/tipo.dart';
import 'controle.dart';
import 'css.dart';
import 'desenho.dart';
import 'toque.dart';

// O caminho das pastas: a pasta de fora cospe e engole o nome da de dentro.
// Porte de `Trilha` do design; os números são os de lá.

const double _em = 16;
const double _vao = .3 * _em;
const double _seta = .85 * _em;
const double _folga = .16 * _em;
const double _casa = 36;
const double _iconeCasa = 21;
const double _direitaCasa = 33.2;
const double _altura = 36;
const _tinta = Color(0xff16181d);
const _suave = Color(0xff575d69);

// milissegundos
const double _incha = 105, _cospe = 118, _sai = 135, _puxa = 165, _respira = 45;

double _macio(double x) {
  final u = x.clamp(0.0, 1.0);
  return u * u * (3 - 2 * u);
}

class _Elo {
  _Elo(this.w, this.z, [this.x = 0]) : t = x;
  double w, z, x, t;
  double v = 0;
  void passo(double h) {
    v += (-w * w * (x - t) - 2 * z * w * v) * h;
    x += v * h;
  }

  bool parado(double e) => (x - t).abs() < e && v.abs() < e * 30;
  void repousa() {
    x = t;
    v = 0;
  }
}

class _Onda {
  _Onda(this.t0, this.sentido, this.amp, this.ms);
  final double t0, amp, ms;
  final int sentido;
}

class _Letra {
  double x = 0, y = 0, sx = 1, sy = 1, o = 1, giro = 0;
}

class _Fim {
  _Fim(this.t0, this.pai, this.de, this.ox, this.cx, this.co);
  final double t0, ox, cx, co;
  final _Item pai;
  final List<_Letra> de;
}

class _Item {
  _Item(this.nome) {
    letras = nome == null
        ? const []
        : nome!.characters.toList(growable: false);
    L = [for (final _ in letras) _Letra()];
    if (nome != null) {
      w5 = _mede(500);
      w7 = _mede(700);
    }
  }
  final String? nome;
  late final List<String> letras;
  late final List<_Letra> L;
  late final List<double> w5, w7;
  bool get casa => nome == null;

  final ox = _Elo(24, .84), oy = _Elo(34, .85), s = _Elo(36, .8, 1);
  final q = _Elo(40, .85), sk = _Elo(38, .85), r = _Elo(26, .9);
  final cs = _Elo(38, .7), cr = _Elo(34, .85), cx = _Elo(30, .85);
  double b = 1, bAlvo = 1;
  final ondas = <_Onda>[];
  (double, double, double)? tremida; // início, amplitude, duração
  double pivo = .5, idade = 1e9, tx = 0, largura = 0, boca = 0, chx = 0;
  bool espera = false;
  _Fim? fim;

  List<double> _mede(double peso) {
    final p = TextPainter(
      text: TextSpan(text: nome, style: figtree(_em * 8, peso: peso)),
      textDirection: TextDirection.ltr,
    )..layout();
    final r = [0.0];
    var i = 0;
    for (final c in letras) {
      i += c.length;
      r.add(
        i == nome!.length
            ? p.width / 8
            : p
                      .getOffsetForCaret(TextPosition(offset: i), Rect.zero)
                      .dx /
                  8,
      );
    }
    p.dispose();
    return r;
  }

  void tremer(double agora, double amp, double ms) =>
      tremida = (agora, amp * _em, ms);
  void onda(double agora, int sentido, double amp, double ms) =>
      ondas.add(_Onda(agora, sentido, amp, ms));
}

/// A simulação, sem nada de tela.
class _Motor extends ChangeNotifier {
  final itens = <_Item>[_Item(null)];
  final fantasmas = <_Item>[];
  final _fila = <(double, VoidCallback)>[];
  double agora = 0;
  double largura = 0;
  final rola = _Elo(20, .95);
  bool _encaixa = true;

  void _depois(double ms, VoidCallback f) => _fila.add((agora + ms, f));

  // o tranco passa para os vizinhos da esquerda, cada vez mais fraco
  void _empurra(int i, double v) {
    for (var d = 1; i - d >= 0; d++) {
      final n = itens[i - d], c = itens[i - d + 1];
      final f = v * math.pow(.42, d);
      _depois(16.0 * d, () {
        if (!c.casa) {
          c.cx.v -= f * _em;
          c.cr.v -= f * 26;
        }
        n.ox.v -= f * _em * .7;
      });
    }
  }

  void _cuspir(String nome) {
    final p = itens.last, i = itens.length - 1, c = _Item(nome);
    itens.add(c);
    c
      ..idade = -1
      ..espera = true
      ..pivo = 1
      ..ox.w = 17
      ..ox.z = .8;
    // enche: cresce, fica mais alta e treme cada vez mais
    p.s
      ..t = p.casa ? 1.2 : 1.14
      ..w = 46
      ..z = .8;
    p.q.t = -.035;
    p.ox.t = -.05 * _em;
    p
      ..tremer(agora, .026, _incha + 15)
      ..onda(agora + 20, 1, .07, 110);
    // cospe: volta de uma vez, com coice
    _depois(_cospe, () {
      p.s
        ..t = 1
        ..w = 38
        ..z = .82
        ..v = -3;
      p.q
        ..t = 0
        ..v = 1;
      p.ox
        ..t = 0
        ..v = -5 * _em;
      p.bAlvo = 0;
      _empurra(i, 3);
      c
        ..espera = false
        ..idade = 0;
      c.ox
        ..x = -.35 * _em
        ..v = 31 * _em;
      c.sk.v = 180;
      final w = math.max(2 * _em, c.largura == 0 ? 3 * _em : c.largura);
      c.r
        ..x = 0
        ..v = -math.min(6, .24 * _em / w * 57) * 30;
      _depois(_sai * .62, () {
        c.cs
          ..t = 1
          ..v = 10;
        c.cr.v = -90;
      });
    });
  }

  void _chupar(_Item c, _Item p, int ordem) {
    fantasmas.add(c);
    c.fim = _Fim(
      agora + ordem * 62,
      p,
      [
        for (final l in c.L)
          _Letra()
            ..x = l.x
            ..y = l.y
            ..sx = l.sx
            ..sy = l.sy
            ..o = l.o,
      ],
      c.tx + c.ox.x,
      c.chx,
      c.cs.x,
    );
    c.espera = false;
    // respira: encolhe e se inclina para puxar
    if (ordem == 0) {
      p.s.t = .965;
      p.q.t = .03;
      p.ox.t = .1 * _em;
    }
  }

  void _engoliu(_Item c) {
    final p = c.fim!.pai, i = itens.indexOf(p);
    final n = math.max(1, c.letras.length);
    for (var k = 0; k < c.letras.length; k++) {
      p.s.t = math.max(p.s.t, 1) + .08 / n;
      p.ox
        ..t = 0
        ..v -= 7 / n * _em;
    }
    // nome maior pesa mais
    final m = math.sqrt(n / 6).clamp(.75, 1.35);
    p.s
      ..t = 1
      ..w = 34
      ..z = .82
      ..v += 1.8 * m;
    p.q
      ..t = 0
      ..v -= 1.6 * m;
    p.ox
      ..t = 0
      ..v -= 11 * m * _em;
    p.oy.v += 3 * m * _em;
    p.r.v -=
        22 * m / math.max(1, (p.largura == 0 ? _em : p.largura) / (3 * _em));
    p
      ..bAlvo = itens.last == p ? 1 : 0
      ..onda(agora, -1, .1 * m, 170);
    if (i >= 0) _empurra(i, 6 * m);
  }

  void vai(List<String> nomes, {bool pula = false}) {
    // clique no meio: o que estava combinado acontece já, até não sobrar nada
    while (_fila.isNotEmpty) {
      _fila.removeAt(0).$2();
    }
    var k = 0;
    while (k < itens.length - 1 &&
        k < nomes.length &&
        itens[k + 1].nome == nomes[k]) {
      k++;
    }
    final fora = itens.sublist(k + 1), p = itens[k];
    itens.removeRange(k + 1, itens.length);
    final novos = nomes.sublist(k);
    if (pula) {
      for (final n in novos) {
        itens.add(_Item(n)..cs.t = 1);
      }
      for (final x in itens) {
        x.b = x.bAlvo = x == itens.last ? 1 : 0;
      }
      fantasmas.clear();
      _encaixa = true;
      descansa();
      return;
    }
    for (var o = 0; o < fora.length; o++) {
      _chupar(fora[o], p, o);
    }
    if (fora.isNotEmpty && novos.isNotEmpty) p.bAlvo = 1;
    final espera = fora.isEmpty ? 0.0 : 230.0 + fora.length * 62;
    for (var j = 0; j < novos.length; j++) {
      final n = novos[j];
      if (espera + j == 0) {
        _cuspir(n);
      } else {
        _depois(espera + j * 170, () => _cuspir(n));
      }
    }
    arruma();
  }

  void anda(double ms) {
    // passos fixos de 4 ms: o resultado não depende da taxa de quadros
    for (var a = 0.0; a < ms; a += 4) {
      final d = math.min(4.0, ms - a), h = d / 1000;
      agora += d;
      rola.passo(h);
      for (var q = 0; q < _fila.length; q++) {
        if (_fila[q].$1 <= agora) _fila.removeAt(q--).$2();
      }
      for (final it in [...itens, ...fantasmas]) {
        if (it.espera) continue;
        if (it.idade >= 0) it.idade += d;
        for (final e in [it.ox, it.oy, it.s, it.q, it.r]) {
          e.passo(h);
        }
        it.sk.t = (it.ox.v / _em * .4).clamp(-9.0, 9.0);
        it.sk.passo(h);
        it.b += (it.bAlvo - it.b) * (1 - math.exp(-d / 42));
        if ((it.bAlvo - it.b).abs() < .004) it.b = it.bAlvo;
        if (!it.casa) {
          it.cs.passo(h);
          it.cr.passo(h);
          it.cx.passo(h);
        }
      }
      for (final g in fantasmas.toList()) {
        if (agora >= g.fim!.t0 + _respira + _puxa) {
          fantasmas.remove(g);
          _engoliu(g);
        }
      }
    }
    arruma();
  }

  // tremida + calombo de cada letra
  (double, double, double, double) _desvio(_Item it, int j) {
    var x = 0.0, y = 0.0, k = 0.0, giro = 0.0;
    if (it.tremida case (final t0, final amp, final ms)) {
      final u = (agora - t0) / ms;
      if (u >= 1) {
        it.tremida = null;
      } else {
        final e =
            math.sin(math.min(1, u * 1.15) * math.pi * .5) *
            (u > .82 ? (1 - u) / .18 : 1);
        final t = agora * .19 + j * 1.7;
        x = math.sin(t) * amp * e;
        y = math.cos(t * 1.31 + j) * amp * .8 * e;
        giro = math.sin(t * .9 + j * 2) * 2.5 * e * amp / (.05 * _em);
      }
    }
    final n = math.max(1, it.L.length - 1);
    for (final w in it.ondas) {
      final u = (agora - w.t0) / w.ms;
      if (u < 0 || u > 1) continue;
      final p = mistura(-.25, 1.25, w.sentido > 0 ? u : 1 - u);
      final g = (it.casa ? .5 : j / n) - p;
      k += w.amp * math.exp(-g * g / .045);
    }
    return (x, y, k, giro);
  }

  (double, double, double, double) desvioCasa = (0, 0, 0, 0);

  /// Calcula o lugar de cada peça para desenhar.
  void arruma() {
    var direita = 0.0;
    for (var i = 0; i < itens.length; i++) {
      final it = itens[i];
      if (it.casa) {
        desvioCasa = _desvio(it, 0);
        it.largura = _casa;
        direita = _direitaCasa;
        it.boca = _casa * .5 + _iconeCasa * .5;
        continue;
      }
      final X = [
        for (var j = 0; j < it.w5.length; j++) mistura(it.w5[j], it.w7[j], it.b),
      ];
      final w = it.largura = X.last;
      final antes = itens[i - 1];
      final m0 = antes.boca + antes.ox.x;
      final cx = direita + _vao;
      final tx = it.tx = cx + _seta + _vao + _folga;
      direita = tx + w + _folga;
      it.boca = tx + w * (.5 + .5 * it.s.x);
      final n = it.L.length, m = m0 - tx - it.ox.x;
      for (var j = 0; j < n; j++) {
        final (x, y, k, giro) = _desvio(it, j);
        final wj = X[j + 1] - X[j];
        var px = X[j], s = 1.0, o = 1.0, st = 1.0;
        if (it.idade < 400) {
          final u =
              ((it.idade - (n - 1 - j) * math.min(7.0, 46 / n)) / _sai).clamp(
                0.0,
                1.0,
              );
          final e = 1 - math.pow(1 - u, 2.6).toDouble();
          px = mistura(m - wj / 2, X[j], e);
          s = mistura(.3, 1, _macio(u * 1.9));
          st = 1 + .55 * (1 - u) * math.min(1, u * 5);
          o = _macio(u * 4.5);
        }
        it.L[j]
          ..x = px + x
          ..y = y - k * _em * .12
          ..sx = (s + k * .7) * st
          ..sy = s + k
          ..o = o
          ..giro = giro;
      }
      if (it.idade > 520 && it.pivo == 1 && it.r.parado(.02)) it.pivo = .5;
      it.chx = cx + it.cx.x;
    }
    // caminho comprido: anda para a esquerda até a pasta atual aparecer
    final u = itens.last;
    rola.t = largura <= 0 || u.casa
        ? 0
        : math.max(
            0,
            math.min(
              u.tx + u.largura + _folga + 2 - largura,
              u.tx - _seta - 2 * _vao,
            ),
          );
    if (_encaixa) {
      rola.repousa();
      _encaixa = false;
    }
    notifyListeners();
  }

  bool get vivo =>
      !rola.parado(.05) ||
      _fila.isNotEmpty ||
      fantasmas.isNotEmpty ||
      itens.any(
        (it) =>
            it.espera ||
            it.idade < 560 ||
            it.tremida != null ||
            it.ondas.any((w) => agora < w.t0 + w.ms) ||
            it.b != it.bAlvo ||
            !it.ox.parado(.01) ||
            !it.oy.parado(.01) ||
            !it.s.parado(.0004) ||
            !it.q.parado(.0004) ||
            !it.sk.parado(.02) ||
            !it.r.parado(.01) ||
            !it.casa &&
                (!it.cs.parado(.002) ||
                    !it.cr.parado(.05) ||
                    !it.cx.parado(.01)),
      );

  void descansa() {
    for (final it in itens) {
      it.ondas.clear();
      for (final e in [
        it.ox,
        it.oy,
        it.s,
        it.q,
        it.sk,
        it.r,
        it.cs,
        it.cr,
        it.cx,
      ]) {
        e.repousa();
      }
    }
    arruma();
    rola.repousa();
    notifyListeners();
  }
}

class Trilha extends StatefulWidget {
  const Trilha({
    super.key,
    required this.caminho,
    required this.serie,
    required this.aoTocar,
  });

  final List<Passo> caminho;

  /// Mudou (outra aba): o caminho troca sem animar.
  final Object serie;

  /// Índice tocado: 0 é a casa.
  final ValueChanged<int> aoTocar;

  @override
  State<Trilha> createState() => _TrilhaState();
}

class _TrilhaState extends State<Trilha> with SingleTickerProviderStateMixin {
  final _motor = _Motor();
  late final Ticker _relogio;
  double _antes = 0;

  List<String> get _nomes => [for (final p in widget.caminho) p.nome];

  @override
  void initState() {
    super.initState();
    _relogio = createTicker(_quadro);
    _motor.vai(_nomes, pula: true);
  }

  @override
  void didUpdateWidget(Trilha v) {
    super.didUpdateWidget(v);
    final outra = v.serie != widget.serie;
    final agora = _nomes, eram = [for (final p in v.caminho) p.nome];
    if (!outra && agora.join('/') == eram.join('/')) return;
    _motor.vai(agora, pula: outra || semMovimento(context));
    if (_motor.vivo && !_relogio.isActive) {
      _antes = 0;
      _relogio.start();
    }
  }

  void _quadro(Duration d) {
    final t = d.inMicroseconds / 1000;
    final passo = math.min(48.0, t - _antes);
    _antes = t;
    if (_motor.vivo) {
      _motor.anda(passo);
    } else {
      _relogio.stop();
      _motor.descansa();
      // Os botões invisíveis acompanham a posição final.
      setState(() {});
    }
  }

  @override
  void dispose() {
    _relogio.dispose();
    _motor.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, cx) {
      if (_motor.largura != cx.maxWidth) {
        _motor.largura = cx.maxWidth;
        // Sem avisar: o pintor é refeito junto, neste mesmo quadro.
        if (!_relogio.isActive) _motor.descansa();
      }
      final itens = _motor.itens, atual = itens.length - 1;
      return RepaintBoundary(
        child: ClipRect(
          child: CustomPaint(
            painter: _PintorTrilha(_motor),
            child: Stack(
              children: [
                for (var i = 0; i < itens.length; i++)
                  Positioned(
                    left: itens[i].casa ? 0 : itens[i].tx - _motor.rola.t,
                    top: 0,
                    width: itens[i].largura,
                    height: _altura,
                    child: BotaoCasca(
                      key: ValueKey((i, itens[i].nome)),
                      rotulo: itens[i].nome ?? 'Início',
                      sobre: const Color(0x00000000),
                      afunda: 1,
                      marcado: i == atual,
                      aoTocar: () => widget.aoTocar(i),
                      filho: (_, _) => const SizedBox.expand(),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _PintorTrilha extends CustomPainter {
  _PintorTrilha(this.m) : super(repaint: m);
  final _Motor m;

  static final Map<(String, int), TextPainter> _texto = {};

  static TextPainter _glifo(String c, int passo) {
    if (_texto.length > 1200) _texto.clear();
    return _texto[(c, passo)] ??= TextPainter(
      text: TextSpan(
        text: c,
        style: figtree(
          _em,
          peso: 500.0 + passo * 10,
          cor: Color.lerp(_suave, _tinta, passo / 20)!,
          altura: 1.2,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final u = m.itens.last, rola = m.rola.x;
    final passa = !u.casa && u.tx + u.largura - rola > size.width + 1;
    final borra = rola > .5 || passa;
    if (borra) canvas.saveLayer(Offset.zero & size, Paint());
    canvas.save();
    if (rola > .3) canvas.translate(-rola, 0);
    for (final it in m.itens) {
      it.casa ? _pintaCasa(canvas, it) : _pintaPasta(canvas, it);
    }
    for (final g in m.fantasmas) {
      _pintaFantasma(canvas, g);
    }
    canvas.restore();
    if (borra) {
      final a = math.min(22.0, rola) / size.width;
      final b = 1 - (passa ? 22 / size.width : 0);
      canvas
        ..drawRect(
          Offset.zero & size,
          Paint()
            ..blendMode = BlendMode.dstIn
            ..shader = ui.Gradient.linear(
              Offset.zero,
              Offset(size.width, 0),
              const [
                Color(0x00000000),
                Color(0xff000000),
                Color(0xff000000),
                Color(0x00000000),
              ],
              [0, a, b, 1],
            ),
        )
        ..restore();
    }
  }

  void _pintaCasa(Canvas canvas, _Item it) {
    final (x, y, k, giro) = m.desvioCasa;
    canvas
      ..save()
      ..translate(it.ox.x + x + _casa / 2, it.oy.x + y + _altura / 2)
      ..rotate((it.r.x + giro) * math.pi / 180)
      ..scale(
        (it.s.x + k) * (1 + it.q.x) * _iconeCasa / 24,
        (it.s.x + k) * (1 - it.q.x) * _iconeCasa / 24,
      )
      ..translate(-12, -12);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = Color.lerp(_suave, _tinta, it.b)!;
    for (final f in IconesCasca.casa.formas) {
      canvas.drawPath(caminhoSvg(f.d), p);
    }
    canvas.restore();
  }

  void _pintaPasta(Canvas canvas, _Item it) {
    if (!it.espera) {
      canvas
        ..save()
        ..translate(it.tx + it.ox.x, it.oy.x)
        ..translate(it.largura * it.pivo, _altura * .55)
        ..rotate(it.r.x * math.pi / 180)
        ..skew(math.tan(it.sk.x * math.pi / 180), 0)
        ..scale(it.s.x * (1 + it.q.x), it.s.x * (1 - it.q.x))
        ..translate(-it.largura * it.pivo, -_altura * .55);
      _letras(canvas, it);
      canvas.restore();
    }
    final cs = math.max(0.0, it.cs.x);
    _pintaSeta(canvas, it.chx, it.cr.x, cs, (cs * 1.6).clamp(0.0, 1.0));
  }

  void _pintaFantasma(Canvas canvas, _Item g) {
    // sendo sugado: a palavra resiste um instante e entra inteira
    final d = g.fim!, t = m.agora - d.t0;
    final boca = d.pai.boca + d.pai.ox.x, alvo = boca - d.ox;
    final u = ((t - _respira) / _puxa).clamp(0.0, 1.0);
    final e = u * u * (1.9 * u - .9), k = mistura(1, .24, math.max(0, e));
    final sx = k * (1 + .16 * math.sin(math.pi * u) * u);
    final wl = mistura(0, alvo, e);
    final segura = (t / 40).clamp(0.0, 1.0) * (1 - _macio(u * 3));
    final treme = math.sin(m.agora * .2) * .014 * _em * segura;
    final o = 1 - _macio((u - .82) / .18);
    for (var j = 0; j < g.L.length; j++) {
      final f = d.de[j], wj = g.w7[j + 1] - g.w7[j];
      g.L[j]
        ..x = wl + f.x * sx - wj * (1 - sx) / 2 + treme
        ..y = f.y * (1 - u)
        ..sx = f.sx * sx
        ..sy = f.sy * k
        ..o = f.o * o
        ..giro = 0;
    }
    canvas
      ..save()
      ..translate(d.ox, g.oy.x)
      ..translate(g.largura * g.pivo, _altura * .55)
      ..skew(math.tan(-8 * _macio((t - 20) / 90) * math.pi / 180), 0)
      ..translate(-g.largura * g.pivo, -_altura * .55);
    _letras(canvas, g);
    canvas.restore();
    final uc = ((t - 22) / 120).clamp(0.0, 1.0);
    _pintaSeta(
      canvas,
      mistura(d.cx, boca - _seta / 2, uc * uc * (1.9 * uc - .9)),
      0,
      math.max(0, d.co) * mistura(1, .3, uc * uc),
      d.co.clamp(0.0, 1.0) * (1 - _macio((uc - .55) / .45)),
    );
  }

  void _letras(Canvas canvas, _Item it) {
    final passo = (it.b * 20).round();
    const h = 1.2 * _em, topo = _altura / 2 - .6 * _em;
    for (var j = 0; j < it.L.length; j++) {
      final l = it.L[j];
      if (l.o <= 0) continue;
      final w =
          mistura(it.w5[j + 1], it.w7[j + 1], it.b) -
          mistura(it.w5[j], it.w7[j], it.b);
      canvas
        ..save()
        ..translate(l.x + w / 2, topo + l.y + h * .6)
        ..rotate(l.giro * math.pi / 180)
        ..scale(l.sx, l.sy)
        ..translate(-w / 2, -h * .6);
      final g = _glifo(it.letras[j], passo);
      if (l.o < 1) {
        canvas.saveLayer(
          Rect.fromLTWH(-4, -4, w + 8, h + 8),
          Paint()..color = Color.fromRGBO(0, 0, 0, l.o),
        );
      }
      g.paint(canvas, Offset.zero);
      if (l.o < 1) canvas.restore();
      canvas.restore();
    }
  }

  void _pintaSeta(Canvas canvas, double x, double giro, double s, double o) {
    if (o <= 0 || s <= 0) return;
    canvas
      ..save()
      ..translate(x + _seta / 2, _altura / 2)
      ..rotate(giro * math.pi / 180)
      ..scale(s * _seta / 24)
      ..translate(-12, -12)
      ..drawPath(
        caminhoSvg('M9 6l6 6-6 6'),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.9
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = _suave.withValues(alpha: o),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_PintorTrilha v) => v.m != m;
}
