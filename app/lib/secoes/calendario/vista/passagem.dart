/// A troca de vista: a janela que nasce do dia, os cartões que existem nas
/// duas vistas e o número gigante, que vão de um lugar ao outro.
library;

import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../../movimento/mola.dart';
import '../cartoes/base.dart';
import 'controle.dart';
import 'fluxo.dart';

/// Como uma vista entra e sai. De 0 a 1 é a presença dela.
sealed class Modo {
  const Modo();
}

/// A vista de perto: nasce do lugar dos dias dela na vista de longe.
class ModoJanela extends Modo {
  const ModoJanela(this.j);
  final Rect j;
}

/// A vista de longe, que se aproxima do mesmo ponto enquanto apaga.
class ModoFoco extends Modo {
  const ModoFoco(this.o);
  final Offset o;
}

/// Sem par: funde com um passo curto para o lado.
class ModoLado extends Modo {
  const ModoLado(this.s);
  final int s;
}

/// Já não importa para onde: apaga onde está.
class ModoSome extends Modo {
  const ModoSome(this.x0, this.o0, this.f0);
  final double x0, o0, f0;
}

double _lim(double v) => v.clamp(0.0, 1.0);

/// Uma vista montada, à mostra ou saindo.
class Posta {
  Posta(this.vista, double de) : m = Mola([de], rigidez: const Rigidez(215, 28), eps: .002);
  final Vista vista;
  final Mola m;
  final chave = GlobalKey(), foto = GlobalKey();
  Modo? modo;
  Posta? par;
  int z = 1;

  /// A mesma peça em todo quadro: a vista só se refaz quando ela quer.
  Widget? corpo;

  double get y => _lim(m.visto[0]);
  bool get inteira => modo == null || y > .999;

  double get opacidade => inteira
      ? 1
      : switch (modo!) {
          ModoSome(:final x0, :final o0) => x0 > 0 ? _lim(o0 * y / x0) : 0,
          // nunca zero: assim ela já se desenha e o retrato dela fica pronto
          _ => _lim((y - .3) / .6).clamp(.0021, 1),
        };

  double get fundo => inteira
      ? 0
      : switch (modo!) {
          ModoSome(:final x0, :final f0) => x0 > 0 ? _lim(f0 * y / x0) : 0,
          ModoJanela() => _lim(y * 5) * _lim((1 - y) * 3.5),
          _ => 0,
        };

  Matrix4? transforma(Size _) {
    if (inteira) return null;
    return switch (modo!) {
      ModoJanela(:final j) => matrizCss(sx: .93 + .07 * y, centro: j.center),
      ModoFoco(:final o) => matrizCss(sx: 1.06 - .06 * y, centro: o),
      ModoLado(:final s) => matrizCss(dx: (1 - y) * s * 22),
      ModoSome() => null,
    };
  }

  RRect? recorte(Size p) {
    final o = modo;
    if (inteira || o is! ModoJanela) return null;
    final j = o.j, i = 1 - y;
    return RRect.fromLTRBR(
      j.left * i,
      j.top * i,
      p.width - (p.width - j.right) * i,
      p.height - (p.height - j.bottom) * i,
      Radius.circular(18 * _lim(i * 3)),
    );
  }

  Fluxo? get fluxo => switch (chave.currentState) {
    final TemCenario s => s.cena.fluxo,
    _ => null,
  };
}

/// O retrato de uma vista inteira, de onde saem os desenhos dos cartões.
class Retrato {
  Retrato(this.posta, this.imagem, this.origem, this.escala);
  final Posta posta;
  final ui.Image imagem;
  final Offset origem;
  final double escala;

  static Retrato? de(Posta p, RenderBox palco, double escala) {
    final r = p.foto.currentContext?.findRenderObject();
    if (r is! RenderRepaintBoundary || !r.attached || !r.hasSize || r.size.isEmpty) return null;
    var sujo = false;
    assert(() {
      sujo = r.debugNeedsPaint;
      return true;
    }());
    // uma vista ainda sem camada não tem o que retratar
    // ignore: invalid_use_of_protected_member
    if (sujo || r.layer == null) return null;
    final topo = p.vista == Vista.agenda ? 0.0 : topoDaVista;
    return Retrato(p, r.toImageSync(pixelRatio: escala), Offset(0, topo), escala);
  }
}

const topoDaVista = 76.0;

class _Camada {
  _Camada(this.de, this.onde);
  final Retrato de;
  final Rect onde;
  double o = 0, o0 = 0;
  bool nova = true;
}

class _Voo {
  _Voo(this.id, Rect a, this.r)
    : m = Mola([a.left, a.top, a.width, a.height, 0], rigidez: const Rigidez(250, 29), eps: .05);
  final String id;
  final Mola m;
  final camadas = <_Camada>[];
  final esconde = <(Fluxo, String)>{};
  double r, r0 = 0, rb = 0, alfa = 1;
  bool cresce = true;
  Color tom = const Color(0x00000000);

  double get k => _lim(m.visto[4] / 100);
  Rect get rect {
    final x = m.visto;
    return Rect.fromLTWH(x[0], x[1], x[2] < 1 ? 1 : x[2], x[3] < 1 ? 1 : x[3]);
  }
}

/// Um cartão de uma vista, no palco.
typedef Pouso = ({String k, Rect r, double raio, double alfa});

/// Os cartões e o número no meio do caminho.
class Voos extends ChangeNotifier {
  final _voos = <String, _Voo>{};
  final _retratos = <Retrato>{};
  _NumeroNoAr? _num;
  bool _morto = false;

  bool get vazio => _voos.isEmpty && _num == null;
  bool tem(String id) => _voos.containsKey(id);

  void _avisa() {
    if (!_morto) notifyListeners();
  }

  void _pousa(_Voo f) {
    _voos.remove(f.id);
    f.m
      ..removeListener(_avisa)
      ..dispose();
    for (final (x, k) in f.esconde) {
      x.mostra(k);
    }
    _limpa();
    _avisa();
  }

  void _limpa() {
    _retratos.removeWhere((r) {
      if (_voos.values.any((f) => f.camadas.any((c) => c.de == r))) return false;
      r.imagem.dispose();
      return true;
    });
  }

  /// Os que não vão para a vista nova pousam já.
  void larga(Set<String> menos) {
    for (final f in [..._voos.values]) {
      if (!menos.contains(f.id)) _pousa(f);
    }
  }

  void decola(String id, Color tom, {required (Fluxo, Pouso)? de, required Retrato? retrato, required (Fluxo, Pouso) para}) {
    var f = _voos[id];
    final (fluxo, b) = para;
    if (f == null) {
      final (x, a) = de!;
      f = _voos[id] = _Voo(id, a.r, a.raio);
      f.camadas.add(_Camada(retrato!, a.r)..o = 1);
      f.m.addListener(_avisa);
      f.esconde.add((x, a.k));
      _retratos.add(retrato);
      x.esconde(a.k);
    } else {
      final x = f.m.visto.sublist(0, 4);
      f.m.x.setAll(0, [...x, 0]);
      f.m.visto.setAll(0, [...x, 0]);
      f.r = f.r0 + (f.rb - f.r0) * f.k;
    }
    for (final c in f.camadas) {
      c
        ..o0 = c.o
        // quem volta antes de acabar volta com o desenho que já tinha
        ..nova = c.de.posta.fluxo == fluxo;
    }
    f
      ..tom = tom
      ..r0 = f.r
      ..rb = b.raio
      ..alfa = b.alfa
      ..cresce = b.r.width >= f.rect.width - 2 && b.r.height >= f.rect.height - 2;
    final v = [...f.m.v.sublist(0, 4), 0.0], g = f;
    f.m.vai([b.r.left, b.r.top, b.r.width, b.r.height, 100], v: v).then((ok) {
      if (ok && !_morto && _voos[id] == g) _pousa(g);
    });
  }

  /// O desenho da vista nova, quando ela já está pronta mas ainda não aparece.
  void chega(Retrato r, Map<String, Pouso> onde) {
    final fluxo = r.posta.fluxo;
    if (fluxo == null) return r.imagem.dispose();
    _retratos.add(r);
    for (final MapEntry(key: id, value: f) in _voos.entries) {
      final p = onde[id];
      if (p == null) continue;
      if (!f.camadas.any((c) => c.nova)) f.camadas.add(_Camada(r, p.r));
      f.esconde.add((fluxo, p.k));
      fluxo.esconde(p.k);
    }
    _limpa();
    _avisa();
  }

  void numero(RenderNumero a, RenderNumero b, Rect ra, Rect rb) {
    soltaNumero();
    final n = _num = _NumeroNoAr(a, b, ra, rb);
    a.some = b.some = true;
    n.m
      ..addListener(_avisa)
      ..vai([rb.left, rb.top, 100]).then((ok) {
        if (ok && _num == n) soltaNumero();
      });
  }

  void soltaNumero() {
    final n = _num;
    if (n == null) return;
    _num = null;
    n.a.some = n.b.some = false;
    n.m.dispose();
    n.t.dispose();
    _avisa();
  }

  @override
  void dispose() {
    _morto = true;
    for (final f in _voos.values) {
      f.m.dispose();
    }
    _voos.clear();
    _limpa();
    _num?.m.dispose();
    _num?.t.dispose();
    _num = null;
    super.dispose();
  }

  void _pinta(Canvas cv) {
    for (final f in _voos.values) {
      final k = f.k, q = f.rect, r = f.r0 + (f.rb - f.r0) * k;
      // perto do fim o recorte abre um triz; mais que isso copiaria os vizinhos
      final g = k > .8 ? (k - .8) * 5 * 2 : 0.0, fim = f.cresce ? .78 : .95;
      cv
        ..save()
        ..clipRRect(RRect.fromRectAndRadius(q.inflate(g), Radius.circular(r + g * .5)));
      final a = f.tom.a * f.alfa * (1 - _lim((k - fim) / .05));
      if (a > 0) cv.drawRRect(RRect.fromRectAndRadius(q, Radius.circular(r)), Paint()..color = f.tom.withValues(alpha: a));
      for (final c in f.camadas) {
        final o = _lim((k - .3) / .45);
        c.o = c.nova ? (o > c.o0 ? o : c.o0) : c.o0 * (1 - _lim((k - .12) / .4));
        if (c.o <= 0) continue;
        final z = c.de.escala, s = c.onde.inflate(g).shift(-c.de.origem);
        cv.drawImageRect(
          c.de.imagem,
          Rect.fromLTRB(s.left * z, s.top * z, s.right * z, s.bottom * z),
          Rect.fromLTWH(q.left - g, q.top - g, s.width, s.height),
          Paint()
            ..color = Color.fromRGBO(0, 0, 0, c.o)
            ..filterQuality = FilterQuality.low,
        );
      }
      cv.restore();
    }
    final n = _num;
    if (n == null) return;
    cv
      ..save()
      ..translate(n.m.visto[0], n.m.visto[1])
      ..scale(n.m.visto[2] / 100 * n.escala);
    n.t.paint(cv, Offset.zero);
    cv.restore();
  }
}

/// O número da vista nova, que sai do tamanho e do lugar que tinha na velha.
class _NumeroNoAr {
  _NumeroNoAr(this.a, this.b, Rect ra, Rect rb)
    : t = TextPainter(text: TextSpan(text: b.texto, style: b.estilo), textDirection: TextDirection.ltr)..layout(),
      escala = rb.width / b.size.width,
      m = Mola([
        ra.left,
        ra.top,
        100 * (a.estilo.fontSize! * ra.width / a.size.width) / (b.estilo.fontSize! * rb.width / b.size.width),
      ], rigidez: const Rigidez(250, 29), eps: .05);
  final RenderNumero a, b;
  final TextPainter t;
  final double escala;
  final Mola m;
}

/// Desenha os voos por cima do palco.
class CamadaDeVoos extends StatelessWidget {
  const CamadaDeVoos(this.voos, {super.key});
  final Voos voos;
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(size: Size.infinite, painter: Pinta((c, _) => voos._pinta(c), voos, repaint: voos)),
    ),
  );
}

/// O número gigante do dia, que a passagem sabe achar e esconder.
class NumeroGigante extends SingleChildRenderObjectWidget {
  const NumeroGigante(this.fluxo, this.d, {super.key, required this.estilo, required super.child});
  final Fluxo fluxo;
  final String d;
  final TextStyle estilo;
  @override
  RenderNumero createRenderObject(BuildContext context) => RenderNumero(fluxo, d, estilo);
  @override
  void updateRenderObject(BuildContext context, RenderNumero renderObject) => renderObject
    ..estilo = estilo
    ..d = d;
}

class RenderNumero extends RenderProxyBox {
  RenderNumero(this.fluxo, this._d, this.estilo);
  final Fluxo fluxo;
  TextStyle estilo;
  String _d;
  set d(String v) {
    if (v == _d) return;
    if (fluxo.numeros[_d] == this) fluxo.numeros.remove(_d);
    _d = v;
    if (attached) fluxo.numeros[v] = this;
  }

  String get texto => '${diaDo(_d)}';

  bool _some = false;
  set some(bool v) {
    if (v == _some) return;
    _some = v;
    if (attached) markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    fluxo.numeros[_d] = this;
  }

  @override
  void detach() {
    if (fluxo.numeros[_d] == this) fluxo.numeros.remove(_d);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_some) super.paint(context, offset);
  }
}
