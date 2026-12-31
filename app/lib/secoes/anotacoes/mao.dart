import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../dados/anotacoes.dart';
import '../../movimento/pecas/pecas.dart';
import 'cartoes.dart';
import 'navega.dart';
import 'pecas.dart';

/// Uma nota na mão: segue o ponteiro com peso, é puxada pelo caderno aberto e,
/// ao soltar, encosta na página e a capa fecha por cima.
class MaoComNota {
  MaoComNota({required this.vsync, required this.navega, required this.naMao, required this.rola, required this.area, required this.camada});
  final TickerProvider vsync;
  final NavegaNotas navega;
  final ValueNotifier<String?> naMao;
  final ScrollController Function() rola;

  /// O lugar da tela das notas na janela.
  final Rect Function() area;
  final OverlayState Function() camada;

  /// Acabou de arrastar: o toque que vem junto não abre nada.
  bool houve = false;

  /// Uma folha está entrando num caderno.
  bool pousando = false;
  _Viagem? _v;

  void pega(PointerDownEvent e, Nota n, BuildContext folha) {
    if (_v != null || pousando) return;
    houve = false;
    final v = _Viagem(this, n, folha, e.position);
    GestureBinding.instance.pointerRouter.addRoute(e.pointer, v._evento);
    HardwareKeyboard.instance.addHandler(v._tecla);
    v._pointer = e.pointer;
  }

  /// Leva a nota até um caderno sem arrastar (pelo menu).
  Future<void> leva(Nota n, BuildContext folha, AlvoNotaState alvo) async {
    final v = _Viagem(this, n, folha, Offset.zero).._nasce(lugarDe(folha));
    alvo.poe(recebe: true);
    await v._pousa(alvo, ms: 320, curva: const Cubic(.4, 0, .2, 1));
  }

  void dispose() => _v?._some();
}

class _Viagem {
  _Viagem(this.m, this.n, this.folha, this.de) : ponto = de;
  final MaoComNota m;
  final Nota n;
  final BuildContext folha;
  final Offset de;
  Offset ponto;
  int _pointer = -1;

  OverlayEntry? _entrada;
  Ticker? _t;
  Duration _antes = Duration.zero;
  final _pinta = Sino();
  late Size s;
  double x = 0, y = 0, e = 1, g = 0, vx = 0;
  AlvoNotaState? alvo;
  bool _fim = false;

  LojaAnotacoes get loja => m.navega.loja;

  void _nasce(Rect r) {
    s = r.size;
    x = r.center.dx;
    y = r.center.dy;
    m._v = this;
    m.houve = true;
    m.naMao.value = n.id;
    _entrada = OverlayEntry(
      builder: (_) => IgnorePointer(
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              width: s.width,
              height: s.height,
              child: Movido(
                repinta: _pinta,
                transforma: (_) => matrizCss(dx: x - s.width / 2, dy: y - s.height / 2, sx: e, graus: g, centro: s.center(Offset.zero)),
                child: DecoratedBox(
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), boxShadow: const [BoxShadow(color: Color(0x52141832), offset: Offset(0, 26), blurRadius: 50)]),
                  child: _copia(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    m.camada().insert(_entrada!);
  }

  Widget _copia() => n.rapida ? BilheteRapido(n, loja: loja) : Notas.de(folha).com(FolhaNota(n, loja: loja));

  void _evento(PointerEvent ev) {
    if (ev is PointerMoveEvent) {
      ponto = ev.position;
      if (_entrada != null) return;
      if ((ponto - de).distance < 7 || !folha.mounted) return;
      _nasce(lugarDe(folha));
      _t = m.vsync.createTicker(_passo)..start();
    } else if (ev is PointerUpEvent || ev is PointerCancelEvent) {
      _solta(ev is PointerCancelEvent);
    }
  }

  bool _tecla(KeyEvent ev) {
    if (ev is! KeyDownEvent || ev.logicalKey != LogicalKeyboardKey.escape || _entrada == null || _fim) return false;
    _solta(true);
    return true;
  }

  void _passo(Duration t) {
    final dt = math.min(40.0, _antes == Duration.zero ? 16.0 : (t - _antes).inMicroseconds / 1000);
    _antes = t;
    if (dt <= 0) return;
    final a = m.area(), rola = m.rola();
    if (a.contains(ponto) && rola.hasClients) {
      final cima = ponto.dy - a.top, baixo = a.bottom - ponto.dy;
      final z = cima < 96 ? -(96 - cima) / 5 : baixo < 76 ? (76 - baixo) / 4 : 0.0;
      if (z != 0) {
        final p = rola.position, para = (p.pixels + z.clamp(-18, 18) * dt / 16).clamp(p.minScrollExtent, p.maxScrollExtent);
        if (para != p.pixels) rola.jumpTo(para);
      }
    }
    final q = m.navega.alvoEm(ponto);
    if (q != alvo) {
      alvo?.poe(recebe: false);
      alvo = q?..poe(recebe: true);
    }
    final cd = q?.cadernoAqui.currentContext;
    var ax = ponto.dx, ay = ponto.dy + s.height * .1, ae = math.min(1.0, 132 / s.width);
    if (cd != null) {
      final c = lugarDe(cd), cx = c.left + c.width * .53;
      ax += (cx - ax) * .78;
      ay = ponto.dy + (c.center.dy - ponto.dy) * .78;
      ae = c.width * .84 / s.width;
    } else if (q != null) {
      ae = math.min(1, 84 / s.width);
    }
    final k = 1 - math.exp(-dt / (cd != null ? 70 : 38)), x0 = x;
    x += (ax - x) * k;
    y += (ay - y) * k;
    e += (ae - e) * (1 - math.exp(-dt / 80));
    vx += ((x - x0) / dt - vx) * .18;
    g += ((vx * 9).clamp(-13.0, 13.0) - g) * .2;
    _pinta.toca();
  }

  Future<void> _solta(bool cancela) async {
    if (_fim) return;
    _fim = true;
    GestureBinding.instance.pointerRouter.removeRoute(_pointer, _evento);
    HardwareKeyboard.instance.removeHandler(_tecla);
    if (_entrada == null) return;
    _t?.dispose();
    _t = null;
    scheduleMicrotask(() => Timer.run(() => m.houve = false));
    final a = alvo;
    if (cancela || a == null || a.widget.id == n.pasta && !n.rapida) {
      a?.poe(recebe: false);
      if (folha.mounted) {
        final r = lugarDe(folha);
        await _leva(r.center, 1, 380, const Cubic(.25, 1.1, .4, 1));
      }
      return _some();
    }
    await _pousa(a);
  }

  /// Desliza a cópia até [para], com o tamanho [ate].
  Future<void> _leva(Offset para, double ate, int ms, Curve curva) async {
    if (folha.mounted && calmo(folha)) return;
    final c = AnimationController(vsync: m.vsync, duration: Duration(milliseconds: ms));
    final x0 = x, y0 = y, e0 = e, g0 = g;
    c.addListener(() {
      final k = curva.transform(c.value);
      x = x0 + (para.dx - x0) * k;
      y = y0 + (para.dy - y0) * k;
      e = e0 + (ate - e0) * k;
      g = g0 * (1 - k);
      _pinta.toca();
    });
    await c.forward().orCancel.catchError((_) {});
    c.dispose();
  }

  Future<void> _pousa(AlvoNotaState a, {int ms = 210, Curve curva = const Cubic(.25, .8, .3, 1)}) async {
    final cd = a.cadernoAqui.currentContext, seco = calmo(a.context);
    if (cd == null || seco) {
      final r = lugarDe(a.context);
      await _leva(Offset(r.left + math.min(r.width / 2, 60), r.center.dy), .1, 300, const Cubic(.5, 0, .6, 1));
      _some();
      a.poe(recebe: false);
      return loja.move(n.id, a.widget.id);
    }
    m.pousando = true;
    final c = lugarDe(cd), w = c.width;
    await _leva(Offset(c.left + w * .53, c.center.dy), w * .9 / s.width, ms, curva);
    a.poe(
      recebe: false,
      folha: Padding(
        padding: EdgeInsets.only(left: w * .04, right: w * .03),
        child: FittedBox(child: SizedBox.fromSize(size: s, child: _copia())),
      ),
    );
    _some(soltaCartao: false);
    final vivo = cd is StatefulElement && cd.state is CadernoVivoState ? cd.state as CadernoVivoState : cd.findAncestorStateOfType<CadernoVivoState>();
    await vivo?.fecha();
    a.poe(semFolha: true);
    m.pousando = false;
    m.naMao.value = null;
    loja.move(n.id, a.widget.id);
  }

  void _some({bool soltaCartao = true}) {
    _t?.dispose();
    _t = null;
    _entrada?.remove();
    _entrada = null;
    if (m._v == this) m._v = null;
    if (soltaCartao) m.naMao.value = null;
  }
}
