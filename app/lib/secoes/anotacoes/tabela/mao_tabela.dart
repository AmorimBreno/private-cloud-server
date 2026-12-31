import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../dados/anotacoes.dart';
import '../../../movimento/mola.dart';
import '../../../movimento/pecas/pecas.dart';
import '../pecas.dart';
import 'bloco.dart';
import 'grade_tabela.dart';

/// Arrasto que começa com 5 px de qualquer aparelho, antes da rolagem.
class PegaLogo extends PanGestureRecognizer {
  PegaLogo({super.supportedDevices});
  @override
  bool hasSufficientGlobalDistanceToAccept(PointerDeviceKind kind, double? slop) => globalDistanceMoved.abs() > 5;
}

/// Quem segura e leva uma peça; [so] limita os aparelhos.
class Pegavel extends StatelessWidget {
  const Pegavel({super.key, required this.pega, required this.leva, required this.solta, this.so, this.segura = false, required this.child});
  final void Function(Offset) pega, leva;
  final void Function(bool vale) solta;
  final Set<PointerDeviceKind>? so;

  /// No toque, só depois de segurar: o dedo que rola continua rolando.
  final bool segura;
  final Widget child;

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    gestures: {
      PegaLogo: GestureRecognizerFactoryWithHandlers<PegaLogo>(
        () => PegaLogo(supportedDevices: so),
        (g) => g
          ..dragStartBehavior = DragStartBehavior.down
          ..onStart = ((d) => pega(d.globalPosition))
          ..onUpdate = ((d) => leva(d.globalPosition))
          ..onEnd = ((_) => solta(true))
          ..onCancel = (() => solta(false)),
      ),
      if (segura)
        LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
          () => LongPressGestureRecognizer(supportedDevices: const {PointerDeviceKind.touch, PointerDeviceKind.stylus}),
          (g) => g
            ..onLongPressStart = ((d) => pega(d.globalPosition))
            ..onLongPressMoveUpdate = ((d) => leva(d.globalPosition))
            ..onLongPressEnd = ((_) => solta(true))
            ..onLongPressCancel = (() => solta(false)),
        ),
    },
    child: child,
  );
}

/// A cópia que anda com a mão por cima de tudo.
class Copia {
  Copia(BuildContext c, this.onde, Size s, Widget peca, {this.inclina = false, required this.aoCancelar}) {
    final o = Overlay.of(c), base = o.context.findRenderObject()! as RenderBox, n = Notas.de(c);
    _entrada = OverlayEntry(
      builder: (_) => Positioned(
        left: 0,
        top: 0,
        width: s.width,
        height: s.height,
        child: IgnorePointer(
          child: ExcludeSemantics(
            child: Movido(
              repinta: _m,
              transforma: (z) {
                final p = base.globalToLocal(Offset(_m.visto[0], _m.visto[1])), g = inclina ? (_m.v[0] / 260).clamp(-5.0, 5.0) * math.pi / 180 : 0.0;
                return Matrix4.translationValues(p.dx + z.width / 2, p.dy + z.height / 2, 0)
                  ..rotateZ(g)
                  ..multiply(Matrix4.translationValues(-z.width / 2, -z.height / 2, 0));
              },
              child: n.com(peca),
            ),
          ),
        ),
      ),
    );
    o.insert(_entrada);
    FocusManager.instance.addEarlyKeyEventHandler(_tecla);
  }

  Offset onde;
  final bool inclina;
  final VoidCallback aoCancelar;
  late final _m = Mola([onde.dx, onde.dy], rigidez: Molas.dedo);
  late final OverlayEntry _entrada;

  /// Onde a cópia é vista agora.
  Offset get vista => Offset(_m.visto[0], _m.visto[1]);

  void vai(Offset p) {
    onde = p;
    _m.vai([p.dx, p.dy], semMovimento: !inclina);
  }

  KeyEventResult _tecla(KeyEvent e) {
    if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
    aoCancelar();
    return KeyEventResult.handled;
  }

  void larga() {
    FocusManager.instance.removeEarlyKeyEventHandler(_tecla);
    _entrada
      ..remove()
      ..dispose();
    _m.dispose();
  }
}

/// Uma linha na mão: as outras cedem lugar, e a rolagem anda nas beiras.
class LevaLinha {
  LevaLinha(this.d, this.id, BuildContext linha, Offset dedo, Widget copia) {
    final r = lugarDe(linha);
    i0 = para = d.vistas.indexWhere((n) => n.id == id);
    altura = r.height;
    _pega = r.topLeft - dedo;
    _x = r.left;
    _dedo = dedo;
    this.copia = Copia(linha, r.topLeft, r.size, copia, aoCancelar: () => solta(false));
    _rolador = EdgeDraggingAutoScroller(Scrollable.of(linha), velocityScalar: 30, onScrollViewScrolled: _mira);
  }
  final TabelaNoTextoState d;
  final String id;
  late final int i0;
  late int para;
  late final double altura, _x;
  late final Offset _pega;
  late Offset _dedo;
  late final Copia copia;
  late final EdgeDraggingAutoScroller _rolador;
  final _molas = <int, Mola>{};

  double _alvo(int j) => j > i0 && j <= para ? -altura : (j < i0 && j >= para ? altura : 0);
  Mola mola(int j) => _molas[j] ??= Mola([_alvo(j)], rigidez: Molas.lista);

  void vai(Offset g) {
    _dedo = g;
    copia.vai(Offset(_x, g.dy + _pega.dy));
    _mira();
    _rolador.startAutoScrollIfNecessary(Rect.fromCenter(center: g, width: 1, height: 80));
  }

  void _mira() {
    final corpo = d.corpoKey.currentContext?.findRenderObject();
    if (corpo is! RenderLinhasDaTabela) return;
    final s = corpo.somas, c = corpo.naLista(_dedo + _pega) + altura / 2;
    var q = i0;
    for (var j = 0; j < s.length - 1; j++) {
      final m = (s[j] + s[j + 1]) / 2;
      if (j < i0 && c < m) {
        q = j;
        break;
      }
      if (j > i0 && c > m) q = j;
    }
    if (q == para) return;
    para = q;
    for (final MapEntry(:key, :value) in _molas.entries) {
      if (value.alvo[0] != _alvo(key)) value.vai([_alvo(key)]);
    }
  }

  void solta(bool vale) {
    if (d.leva != this) return;
    _rolador.stopAutoScroll();
    final t = d.t, v = d.vistas;
    void fim() => d.leva = null;
    d.soltaEm(id, copia.vista, () {
      if (vale && para != i0 && t != null) {
        final alvo = v[para].id;
        d.loja.mudaTabela(t, (t) {
          final vis = [for (final n in v) n.id], sel = vis.toSet();
          final l = t.ordem == null ? [...t.linhas] : [...vis, for (final x in t.linhas) if (!sel.contains(x)) x];
          l.remove(id);
          t
            ..linhas = (l..insert(l.indexOf(alvo) + (para > i0 ? 1 : 0), id))
            ..ordem = null;
        });
      }
      fim();
    });
    larga();
  }

  void larga() {
    copia.larga();
    for (final m in _molas.values) {
      m.para();
    }
  }
}

/// Uma coluna na mão, da segunda em diante.
class LevaColuna {
  LevaColuna(this.d, this.id, this._x0) {
    final cs = d.colunas;
    i0 = para = cs.indexWhere((c) => c.id == id);
    var a = 0.0;
    for (final c in cs) {
      _cols.add((c.id, a, c.largura));
      a += c.largura;
    }
    _rolado = d.x.value;
    FocusManager.instance.addEarlyKeyEventHandler(_tecla);
  }
  final TabelaNoTextoState d;
  final String id;
  final double _x0;
  late final double _rolado;
  late final int i0;
  late int para;
  final _cols = <(String, double, double)>[];

  KeyEventResult _tecla(KeyEvent e) {
    if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
    solta(false);
    return KeyEventResult.handled;
  }

  void vai(Offset g) {
    final r = lugarDe(d.cabecaKey.currentContext!);
    if (g.dx > r.right - 24) d.rolaX(14);
    if (g.dx < r.left + 24) d.rolaX(-14);
    final dx = g.dx - _x0 + d.x.value - _rolado, c = _cols[i0].$2 + dx + _cols[i0].$3 / 2;
    d.colX(id).vai([dx], semMovimento: true);
    var q = i0;
    for (final (j, (_, a, w)) in _cols.indexed) {
      if (j < i0 && c < a + w / 2) q = math.min(q, j);
      if (j > i0 && c > a + w / 2) q = j;
    }
    q = math.max(1, q);
    if (q == para) return;
    para = q;
    for (final (j, (k, _, _)) in _cols.indexed) {
      final z = j > i0 && j <= para ? -_cols[i0].$3 : (j < i0 && j >= para ? _cols[i0].$3 : 0.0), m = d.colX(k);
      if (j != i0 && m.alvo[0] != z) m.vai([z], rigidez: Molas.lista);
    }
  }

  void solta(bool vale) {
    if (d.levaCol != this) return;
    larga();
    final t = d.t, era = {for (final (k, a, _) in _cols) k: a + d.colX(k).visto[0]};
    if (vale && para != i0 && t != null) {
      final alvo = _cols[para].$1;
      d.loja.mudaTabela(t, (t) {
        final l = [...t.colunas], c = l.firstWhere((c) => c.id == id);
        l.remove(c);
        t.colunas = l..insert(l.indexWhere((c) => c.id == alvo) + (para > i0 ? 1 : 0), c);
      });
    }
    var a = 0.0;
    for (final Coluna c in d.colunas) {
      final m = d.colX(c.id), de = (era[c.id] ?? a) - a;
      if (de.abs() > .5) {
        m.vai([de], semMovimento: true);
        m.vai([0], rigidez: Molas.pousa, semMovimento: calmo(d.context));
      } else {
        m.vai([0], semMovimento: true);
      }
      a += c.largura;
    }
    d.levaCol = null;
    d.redesenha();
  }

  void larga() => FocusManager.instance.removeEarlyKeyEventHandler(_tecla);
}
