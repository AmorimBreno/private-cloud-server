import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../dados/anotacoes.dart';
import '../../movimento/pecas/pecas.dart';
import 'caderno.dart';
import 'pecas.dart';

/// Entrar num caderno: ele vem ao centro, a capa e as folhas viram, as notas
/// saem de dentro para os lugares delas e ele pousa ao lado do título. Fechar
/// é o caminho de volta.
class CenaCaderno extends ChangeNotifier {
  CenaCaderno({required this.abre, required TickerProvider vsync})
    : relogio = AnimationController(vsync: vsync, duration: Duration(milliseconds: abre ? 880 : 820)) {
    relogio.addListener(notifyListeners);
  }
  final bool abre;
  final AnimationController relogio;
  double get dura => abre ? 880 : 820;
  double get ms => relogio.value * dura;

  Pasta? pasta;
  Nota? frente;
  Size tela = Size.zero;

  /// Na estante e ao lado do título: canto e largura.
  (Offset, double) naEstante = (Offset.zero, 1), noTitulo = (Offset.zero, 1);

  /// As folhas que voam: deslocamento até o caderno, tamanho, giro e ordem.
  final voos = <String, (Offset, double, double, int)>{};

  double get _h => math.min(tela.height * .6, 450);
  double get _w => _h * .76;
  Offset get _palco => Offset(tela.width / 2, (tela.height - _h) / 2 + 14);

  /// A folha de lugar [r] dentro do caderno aberto, a [i]ª a voar.
  void poeVoo(String id, Rect r, int i) {
    final s = math.min(_h * .9 / r.height, _w * .92 / r.width);
    voos[id] = (Offset(_palco.dx + _w * .51, _palco.dy + _h * .5) - r.center, s, const [-2.5, 2.0, -1.0, 3.0, -3.0, 1.5][i % 6], i);
  }

  static double _t(double ms, double de, double dura, [Curve c = curvaPadrao]) => c.transform(((ms - de) / dura).clamp(0.0, 1.0));

  /// O caderno grande.
  (Offset, double) _lugar(double t) {
    (Offset, double) entre((Offset, double) a, (Offset, double) b, double k) => (Offset.lerp(a.$1, b.$1, k)!, a.$2 + (b.$2 - a.$2) * k);
    final p = (_palco, _w);
    final de = abre ? naEstante : noTitulo, ate = abre ? noTitulo : naEstante;
    final meio = abre ? .5 : .6;
    if (t < .36) return entre(de, p, (abre ? const Cubic(.35, 0, .1, 1) : const Cubic(.4, 0, .1, 1)).transform(t / .36));
    if (t < meio) return p;
    return entre(p, ate, (abre ? const Cubic(.6, 0, .12, 1) : const Cubic(.55, 0, .15, 1)).transform(((t - meio) / (1 - meio)).clamp(0, 1)));
  }

  Widget livro(LojaAnotacoes l) => LivroAbrindo(
    Caderno.de(pasta!, l, w: _w, frente: frente, perspectiva: 1700),
    t: relogio,
    tempos: abre ? const (.1, .4, .5, .8) : const (.06, .34, .48, .74),
    lugar: _lugar,
    tela: tela,
  );


  /// Matriz da folha [id] agora; nula se ela já está no lugar.
  Matrix4? folha(String id, Size s) {
    final v = voos[id];
    if (v == null) return null;
    final (q, e, g, i) = v;
    final k = abre
        ? ((ms - dura * .47 - math.min(i, 7) * 34) / 480).clamp(0.0, 1.0)
        : ((ms - dura * .05 - math.min(i, 8) * 26) / 440).clamp(0.0, 1.0);
    // 0 é dentro do caderno, 1 é no lugar; no meio do caminho a folha faz um arco.
    double f(double longe, double meio, double perto) {
      if (abre) {
        if (k <= .01) return longe;
        if (k < .4) return longe + (meio - longe) * const Cubic(.45, 0, .7, .7).transform((k - .01) / .39);
        return meio + (perto - meio) * const Cubic(.2, .5, .2, 1).transform((k - .4) / .6);
      }
      if (k < .5) return perto + (meio - perto) * const Cubic(.5, 0, .7, .6).transform(k / .5);
      return meio + (longe - meio) * const Cubic(.3, .4, .3, 1).transform(math.min(1, (k - .5) / .44));
    }

    if (abre && k == 1) return null;
    return matrizCss(
      dx: f(q.dx, q.dx * .42, 0),
      dy: f(q.dy, q.dy * .52 - 26, 0),
      sx: f(e, 1 + (e - 1) * .4, 1),
      graus: f(g, g * 1.8, 0),
      centro: s.center(Offset.zero),
    );
  }

  double opacidadeFolha(String id) {
    final v = voos[id];
    if (v == null) return abre ? _t(ms, dura * .8, 300) : 1 - _t(ms, 0, 180);
    if (abre) return ms < dura * .47 + math.min(v.$4, 7) * 34 ? 0 : 1;
    return ms > dura * .05 + math.min(v.$4, 8) * 26 + 436 ? 0 : 1;
  }

  /// O nome embaixo da folha.
  double legenda(String id) {
    final v = voos[id];
    if (!abre) return 1 - _t(ms, 0, 140);
    return v == null ? 1 : _t(ms, dura * .47 + math.min(v.$4, 7) * 34 + 330, 220);
  }

  /// As abas e a folha do fichário, na [i]ª posição.
  double aba(int i) => abre ? _t(ms, dura * .46 + i * 38, 380) : 1 - _t(ms, 0, 220);
  double get cabeca => abre ? _t(ms, dura * .66, 340) : 1 - _t(ms, 0, 220);
  double get painel => abre ? _t(ms, dura * .4, 380) : 1 - _t(ms, 120, 300);

  /// A tela que sai (ao abrir) ou que chega (ao fechar): encolhe e desfoca.
  double get fundo => abre ? 1 - const Cubic(.4, 0, .6, 1).transform((ms / (dura * .36)).clamp(0, 1)) : _t(ms, dura * .52, dura * .44);
  double get escalaFundo => (abre ? .965 : .97) + (abre ? .035 : .03) * fundo;
  double get desfoque => 5 * (1 - fundo);

  /// Corre até o fim em instantes.
  void apressa() => relogio.animateTo(1, duration: Duration(milliseconds: ((1 - relogio.value) * dura / 6).round()));

  @override
  void dispose() {
    relogio.dispose();
    super.dispose();
  }
}

/// A cena de quem está dentro de uma camada, para os cartões se moverem nela.
class DentroDaCena extends InheritedWidget {
  const DentroDaCena({super.key, required this.cena, required this.voa, required super.child});
  final CenaCaderno? cena;

  /// É a camada das notas (e não a da estante).
  final bool voa;
  static CenaCaderno? de(BuildContext c) {
    final d = c.dependOnInheritedWidgetOfExactType<DentroDaCena>();
    return d != null && d.voa ? d.cena : null;
  }

  @override
  bool updateShouldNotify(DentroDaCena o) => o.cena != cena || o.voa != voa;
}

/// A tela da estante durante a cena: some encolhendo e desfocando.
class FundoDaCena extends StatelessWidget {
  const FundoDaCena({super.key, required this.cena, required this.child});
  final CenaCaderno? cena;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final c = cena;
    return AnimatedBuilder(
      animation: c ?? kAlwaysCompleteAnimation,
      child: RepaintBoundary(child: child),
      builder: (_, f) {
        final k = c?.fundo ?? 1.0;
        return Opacity(
          opacity: k.clamp(0, 1),
          child: Transform.scale(
            scale: c?.escalaFundo ?? 1,
            child: ImageFiltered(
              enabled: c != null && k < 1 && k > 0,
              imageFilter: ui.ImageFilter.blur(sigmaX: c?.desfoque ?? 0, sigmaY: c?.desfoque ?? 0, tileMode: ui.TileMode.decal),
              child: f,
            ),
          ),
        );
      },
    );
  }
}

// ---- da folha à página

double faixa(double t, double a, double b) {
  t = ((t - a) / (b - a)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

double entre(double a, double b, double t) => a + (b - a) * t;

/// De onde uma página nasce: o lugar, a cópia dela e o ponto em comum.
class Origem {
  const Origem({required this.r, required this.raio, required this.copia, this.ponto, this.letra, this.capa = false, this.fundo});
  final Rect r;
  final double raio;
  final Widget copia;

  /// Onde o título está na origem, e o tamanho da letra dele.
  final Offset? ponto;
  final double? letra;
  final bool capa;
  final Color? fundo;
}

/// A mesma folha cresce até virar página, e volta. Um número de 0 a 1 levado
/// por mola desenha tudo, então dá para virar no meio.
class CenaPagina {
  CenaPagina(this.origem, {double de = 0, double v = 0}) : x = Mola([de], v: [v], eps: .002, rigidez: Molas.viaja);
  Origem origem;
  final Mola x;

  /// O ponto em comum: na origem, na página e a escala de um para o outro.
  (Offset, Offset, double)? par;

  Future<bool> vai(double para, {bool seco = false}) => x.vai([para], rigidez: para == 1 ? Molas.viaja : Molas.pilula, semMovimento: seco);
  double get u => x.visto[0].clamp(0.0, 1.0);
  void dispose() => x.dispose();
}

class PaginaNaCena extends StatelessWidget {
  const PaginaNaCena({super.key, required this.cena, required this.tela, required this.pagina, required this.fundo});
  final CenaPagina? cena;
  final Size tela;
  final Widget pagina, fundo;

  @override
  Widget build(BuildContext context) {
    final c = cena;
    RRect corte(double u) {
      final r = c!.origem.r;
      return RRect.fromLTRBR(entre(r.left, 0, u), entre(r.top, 0, u), entre(r.right, tela.width, u), entre(r.bottom, tela.height, u), Radius.circular(entre(c.origem.raio, 0, u)));
    }

    (double, Offset) lugar(double u, {required bool copia}) {
      final (a, b, q) = c!.par ?? (c.origem.r.topCenter, Offset(tela.width / 2, 68), math.max(.24, math.min(1.0, c.origem.r.width / 804)));
      final s = q * math.pow(1 / q, u), p = Offset.lerp(a, b, u)!;
      if (copia) return (s / q, p - (a - c.origem.r.topLeft) * (s / q));
      return (s.toDouble(), p - b * s.toDouble());
    }

    return Stack(
      children: [
        if (c != null)
          Positioned.fill(
            child: IgnorePointer(child: Movido(repinta: c.x, opacidade: () => c.u, child: const ColoredBox(color: Color(0x1a1c203a)))),
          ),
        Positioned.fill(
          child: Movido(
            repinta: c?.x,
            recorte: c == null ? null : (_) => corte(c.u),
            child: Stack(
              children: [
                Positioned.fill(child: fundo),
                Positioned.fill(
                  child: Movido(
                    repinta: c?.x,
                    opacidade: c == null ? null : () => faixa(c.u, .04, .26),
                    transforma: c == null
                        ? null
                        : (_) {
                            final (s, o) = lugar(c.u, copia: false);
                            return Matrix4.translationValues(o.dx, o.dy, 0)..scaleByDouble(s, s, 1, 1);
                          },
                    child: pagina,
                  ),
                ),
                if (c != null)
                  Positioned(
                    left: 0,
                    top: 0,
                    width: c.origem.r.width,
                    height: c.origem.r.height,
                    child: IgnorePointer(
                      child: ExcludeSemantics(
                        child: Movido(
                          repinta: c.x,
                          opacidade: () => 1 - faixa(c.u, .12, .45),
                          transforma: (_) {
                            final (k, o) = lugar(c.u, copia: true);
                            return Matrix4.translationValues(o.dx, o.dy, 0)..scaleByDouble(k, k, 1, 1);
                          },
                          child: ColoredBox(color: c.origem.fundo ?? const Color(0x00ffffff), child: RepaintBoundary(child: c.origem.copia)),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// O lugar de [c] visto de dentro de [raiz].
Rect lugarEm(BuildContext c, BuildContext raiz) => lugarDe(c).shift(-lugarDe(raiz).topLeft);
