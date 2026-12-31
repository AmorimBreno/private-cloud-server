/// Os cartões na tela: quem está onde, o deslize quando a arrumação muda, o
/// toque em cada um e o arraste.
library;

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../movimento/mola.dart';
import '../../../movimento/pecas/base.dart';
import '../cartoes/base.dart';
import '../cartoes/cartao.dart';
import 'controle.dart';
import 'cota.dart';
import 'folha.dart';
import 'teclado.dart';
import 'passagem.dart' show RenderNumero;

/// O lugar dos cartões de uma vista. Antes de mudar a arrumação chame [mede]:
/// cada um desliza de onde estava, o novo entra e o que sai apaga.
class Fluxo {
  final raiz = GlobalKey();
  final itens = <String, RenderMarcado>{};

  /// Os números gigantes à vista, por dia.
  final numeros = <String, RenderNumero>{};
  final _molas = <String, Mola>{};
  final fantasmas = ValueNotifier<List<Fantasma>>(const []);
  Map<String, Rect>? _de;
  final _feitos = <String>{};
  Rigidez _r = Molas.lista;
  bool _seco = false;

  /// Os que estão em outro lugar por um instante.
  final _fora = <String>{};
  void esconde(String k) {
    if (_fora.add(k)) itens[k]?.markNeedsPaint();
  }

  void mostra(String k) {
    if (_fora.remove(k)) itens[k]?.markNeedsPaint();
  }

  bool escondido(String k) => _fora.contains(k);

  RenderBox? get _raiz => raiz.currentContext?.findRenderObject() as RenderBox?;

  Map<String, Rect> _agora() {
    final z = _raiz;
    if (z == null) return const {};
    return {
      for (final MapEntry(key: k, value: r) in itens.entries)
        if (r.attached && r.hasSize && r.child != null)
          k: MatrixUtils.transformRect(r.child!.getTransformTo(z), Offset.zero & r.child!.size),
    };
  }

  void mede({Rigidez rigidez = Molas.lista, bool seco = false}) {
    if (_de != null) return;
    _r = rigidez;
    _seco = seco;
    final antes = seco ? <String, Rect>{} : _agora();
    final quem = {for (final k in antes.keys) k: (itens[k]!.dado, itens[k]!.child!.size)};
    _de = antes;
    _feitos.clear();
    for (final r in itens.values) {
      r.markNeedsPaint();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _de = null;
      if (seco) return;
      for (final k in antes.keys) {
        if (itens.containsKey(k) || _fora.contains(k)) continue;
        _molas.remove(k)?.dispose();
        final (d, z) = quem[k]!;
        if (d != null) _sai(k, d, antes[k]!, z);
      }
    });
  }

  void _sai(String k, Widget Function() dado, Rect onde, Size natural) {
    if (_raiz == null) return;
    final f = Fantasma(k, dado, onde, natural);
    fantasmas.value = [...fantasmas.value, f];
    f.mola.vai([0, 94]).then((b) {
      if (!b) return;
      fantasmas.value = [for (final x in fantasmas.value) if (x != f) x];
      f.mola.dispose();
    });
  }

  Mola? _prepara(String k, RenderMarcado r) {
    final de = _de, z = _raiz;
    if (de == null || z == null || !_feitos.add(k) || _seco) return _molas[k];
    final novo = MatrixUtils.transformRect(r.getTransformTo(z), Offset.zero & r.size), d = de[k];
    var m = _molas[k];
    List<double> x;
    if (d != null) {
      x = [d.left - novo.left, d.top - novo.top, m?.x[2] ?? 100];
      if (m == null && x[0].abs() + x[1].abs() < .6) return null;
    } else {
      x = [0, 3, 0];
    }
    final v = m == null ? null : List.of(m.v);
    m ??= _molas[k] = Mola(x);
    m.x.setAll(0, x);
    m.visto.setAll(0, x);
    m.vai([0, 0, 100], v: v, rigidez: _r).then((b) {
      if (!b || _molas[k] != m) return;
      _molas.remove(k);
      itens[k]
        ?..repinta = null
        ..markNeedsPaint();
      m!.dispose();
    });
    return m;
  }

  /// Um pulinho de escala, para o olho achar.
  void acena(String k) {
    final r = itens[k];
    if (r == null) return;
    r.pulo?.dispose();
    final m = r.pulo = Mola([1], eps: .0005);
    m.addListener(r.markNeedsPaint);
    m.vai([1], v: [2.2], rigidez: const Rigidez(420, 20)).then((b) {
      if (b && r.pulo == m) {
        r.pulo = null;
        m.dispose();
      }
    });
  }

  /// O lugar de uma marca, mesmo escondida.
  Rect? lugarDaMarca(String k) {
    final r = itens[k];
    return r == null || !r.attached || !r.hasSize ? null : r.localToGlobal(Offset.zero) & r.size;
  }

  /// A marca do cartão de um evento; se houver várias, a mais perto de [de].
  String? marcaDe(String id, Rect? de) {
    String? m;
    var longe = double.infinity;
    for (final MapEntry(key: k, value: r) in itens.entries) {
      if (r.id != id || !r.attached || !r.hasSize) continue;
      final d = de == null ? 0.0 : (r.localToGlobal(Offset.zero) - de.topLeft).distance;
      if (d < longe) (m, longe) = (k, d);
    }
    return m;
  }

  /// O retângulo na janela do cartão de um evento.
  (Rect, String)? lugar(String id) {
    for (final MapEntry(key: k, value: r) in itens.entries) {
      if (r.id != id || !r.attached || !r.hasSize || _fora.contains(k)) continue;
      return (r.localToGlobal(Offset.zero) & r.size, k);
    }
    return null;
  }

  void solta() {
    for (final m in _molas.values) {
      m.dispose();
    }
    for (final f in fantasmas.value) {
      f.mola.dispose();
    }
    fantasmas.dispose();
  }
}

class Fantasma {
  Fantasma(this.k, this.dado, this.onde, this.natural);
  final String k;
  final Widget Function() dado;
  final Rect onde;

  /// O tamanho do cartão sem escala: ele pode ter saído no meio de um
  /// movimento, e montado menor o que há dentro não caberia.
  final Size natural;
  double get escala => natural.width == 0 ? 1 : onde.width / natural.width;
  final mola = Mola([100, 100], rigidez: Molas.pilula);
}

/// Os que saíram, apagando por cima da vista.
class Fantasmas extends StatelessWidget {
  const Fantasmas(this.fluxo, {super.key});
  final Fluxo fluxo;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: IgnorePointer(
      child: ValueListenableBuilder(
        valueListenable: fluxo.fantasmas,
        builder: (_, l, _) => Stack(
          clipBehavior: Clip.none,
          children: [
            for (final f in l)
              Positioned.fromRect(
                key: ObjectKey(f),
                rect: Rect.fromCenter(center: f.onde.center, width: f.natural.width, height: f.natural.height),
                child: Movido(
                  repinta: f.mola,
                  opacidade: () => (f.mola.visto[0] / 100).clamp(0, 1),
                  transforma: (s) => matrizCss(sx: f.escala * f.mola.visto[1] / 100, centro: s.center(Offset.zero)),
                  child: f.dado(),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// Marca o lugar de um cartão no [Fluxo].
class Marcado extends SingleChildRenderObjectWidget {
  const Marcado({
    super.key,
    required this.fluxo,
    required this.k,
    required this.id,
    this.dado,
    this.alfa = 1,
    this.raio = 8,
    super.child,
  });
  final Fluxo fluxo;
  final String k, id;
  final double raio;

  /// O que mostrar enquanto ele se apaga.
  final Widget Function()? dado;
  final double alfa;

  @override
  RenderMarcado createRenderObject(BuildContext context) => RenderMarcado(fluxo, k, id, dado, alfa)..raio = raio;
  @override
  void updateRenderObject(BuildContext context, RenderMarcado renderObject) => renderObject
    ..raio = raio
    ..muda(k, id, dado, alfa);
}

class RenderMarcado extends RenderMovido {
  RenderMarcado(this.fluxo, this.k, this.id, this.dado, this.alfa) : super(null, null, null, null) {
    transforma = (s) {
      final m = fluxo._molas[k], p = pulo?.visto[0];
      if (m == null && p == null) return null;
      return matrizCss(dx: m?.visto[0] ?? 0, dy: m?.visto[1] ?? 0, sx: p ?? 1, centro: s.center(Offset.zero));
    };
    opacidade = () => fluxo._fora.contains(k) ? 0 : alfa * ((fluxo._molas[k]?.visto[2] ?? 100) / 100).clamp(0, 1);
  }
  final Fluxo fluxo;
  String k, id;
  Widget Function()? dado;
  double alfa, raio = 8;
  Mola? pulo;

  void muda(String novo, String novoId, Widget Function()? d, double a) {
    dado = d;
    id = novoId;
    if (a != alfa) {
      alfa = a;
      markNeedsPaint();
    }
    if (novo == k) return;
    _sai();
    k = novo;
    if (attached) fluxo.itens[k] = this;
    markNeedsPaint();
  }

  void _sai() {
    if (fluxo.itens[k] == this) fluxo.itens.remove(k);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    fluxo.itens[k] = this;
  }

  @override
  void detach() {
    _sai();
    super.detach();
  }

  @override
  void dispose() {
    pulo?.dispose();
    pulo = null;
    super.dispose();
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      !fluxo._fora.contains(k) && super.hitTest(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) {
    repinta = fluxo._prepara(k, this);
    super.paint(context, offset);
  }
}

// ---- gestos

/// O que está debaixo do ponteiro que desceu.
class Alvo {
  const Alvo.cartao(Evento this.e, this.k) : dia = null, alca = false;
  const Alvo.alca(Evento this.e, this.k) : dia = null, alca = true;
  const Alvo.dia(String this.dia) : e = null, k = null, alca = false;
  final Evento? e;
  final String? k, dia;
  final bool alca;
}

/// A vista em volta dos cartões: quem manda, onde estão e quem desceu.
/// Uma vista que tem cartões no [Fluxo].
abstract interface class TemCenario {
  Cenario get cena;
}

class Cenario {
  Cenario(this.c);
  final ControleCalendario c;
  final fluxo = Fluxo();
  final focos = <String, FocusNode>{};
  final _desceu = <int, Alvo>{};

  /// O primeiro a dizer é o de cima.
  void desce(PointerDownEvent e, Alvo a) {
    if (PonteiroPreso.preso(e.pointer) || _desceu.containsKey(e.pointer)) return;
    _desceu[e.pointer] = a;
    GestureBinding.instance.pointerRouter.addRoute(e.pointer, _sobe);
  }

  void _sobe(PointerEvent e) {
    if (e is! PointerUpEvent && e is! PointerCancelEvent) return;
    GestureBinding.instance.pointerRouter.removeRoute(e.pointer, _sobe);
    scheduleMicrotask(() => _desceu.remove(e.pointer));
  }

  Alvo? alvo(int pointer) => _desceu[pointer];
}

/// Pegar e levar. Com o mouse, depois de [limiar] px; com o dedo, segurando.
class RecPega extends OneSequenceGestureRecognizer {
  RecPega({super.debugOwner, required this.pode});
  final bool Function(PointerDownEvent) pode;
  double limiar = 5;
  void Function(PointerDownEvent desceu)? aoPegar;
  void Function(Offset global)? aoMover;
  void Function(bool vale)? aoSoltar;

  PointerDownEvent? _desceu;
  Offset _onde = Offset.zero;
  Timer? _segura;
  bool _leva = false;

  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      _desceu == null && event.buttons == kPrimaryButton && pode(event) && super.isPointerAllowed(event);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    _desceu = event;
    _onde = event.position;
    _leva = false;
    if (event.kind == PointerDeviceKind.touch) {
      _segura = Timer(const Duration(milliseconds: 380), () => resolve(GestureDisposition.accepted));
    }
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event.pointer != _desceu?.pointer) return;
    if (event is PointerMoveEvent) {
      _onde = event.position;
      if (_leva) {
        aoMover?.call(_onde);
      } else if ((_onde - _desceu!.position).distance >= (_segura != null ? 9 : limiar)) {
        resolve(_segura != null ? GestureDisposition.rejected : GestureDisposition.accepted);
      }
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      final levava = _leva;
      _leva = false;
      if (levava) {
        aoSoltar?.call(event is PointerUpEvent);
      } else {
        resolve(GestureDisposition.rejected);
      }
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void acceptGesture(int pointer) {
    if (_desceu == null || _leva) return;
    _segura?.cancel();
    _leva = true;
    aoPegar?.call(_desceu!);
    if (_leva) aoMover?.call(_onde);
  }

  @override
  void rejectGesture(int pointer) {
    if (_leva) {
      _leva = false;
      aoSoltar?.call(false);
    }
    _segura?.cancel();
    _segura = null;
    _desceu = null;
    stopTrackingPointer(pointer);
  }

  /// Larga sem valer; o resto do gesto não conta.
  void desiste() {
    if (!_leva) return;
    _leva = false;
    aoSoltar?.call(false);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _segura?.cancel();
    _segura = null;
    _desceu = null;
    _leva = false;
  }

  @override
  void dispose() {
    _segura?.cancel();
    super.dispose();
  }

  @override
  String get debugDescription => 'pega';
}

/// O cartão que está na mão, e o pouso dele. As contas são na régua da vista.
class Mao extends ChangeNotifier {
  Mao(this.e, Rect de, this.gancho, {this.tamanho = Tamanho.linha, this.altura})
    : pos = Mola([de.left, de.top, de.width, altura ?? de.height], rigidez: Molas.dedo),
      alto = Mola([0], rigidez: Molas.toque) {
    pos.addListener(notifyListeners);
    alto.addListener(notifyListeners);
  }
  final Evento e;
  final Tamanho tamanho;
  final double? altura;

  /// Onde o ponteiro segura o cartão.
  Offset gancho;
  final Mola pos, alto;
  Mola? _pouso;
  Rect? Function()? _onde;
  Rect _ultimo = Rect.zero;
  bool some = false;

  Rect get rect {
    final p = _pouso;
    if (p == null) return Rect.fromLTWH(pos.visto[0], pos.visto[1], pos.visto[2], pos.visto[3]);
    final o = _ultimo = _onde!() ?? _ultimo;
    return Rect.fromLTWH(o.left + p.visto[0], o.top + p.visto[1], o.width + p.visto[2], o.height + p.visto[3]);
  }

  double get giro => ((_pouso ?? pos).v[0] / 700).clamp(-2.4, 2.4);

  void levanta() => alto.vai([100]);
  void leva(Rect r, {bool seco = false}) => pos.vai([r.left, r.top, r.width, r.height], semMovimento: seco);

  /// Desce em [onde], que pode andar no caminho. `false`: foi interrompido.
  Future<bool> pousa(Rect? Function() onde, {bool seco = false}) {
    final o = onde(), r = rect, v = List.of(pos.v);
    if (o == null) return Future.value(true);
    pos.para();
    _onde = onde;
    _ultimo = o;
    alto.vai([0], rigidez: Molas.pousa, semMovimento: seco);
    final p = _pouso = Mola(
      [r.left - o.left, r.top - o.top, r.width - o.width, r.height - o.height],
      rigidez: Molas.pousa,
    )..addListener(notifyListeners);
    return p.vai([0, 0, 0, 0], v: v, semMovimento: seco);
  }

  @override
  void dispose() {
    pos.dispose();
    alto.dispose();
    _pouso?.dispose();
    super.dispose();
  }
}

class _LugarDaMao extends SingleChildLayoutDelegate {
  _LugarDaMao(this.m) : super(relayout: m);
  final Mao m;
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) {
    final r = m.rect;
    return BoxConstraints.tightFor(width: r.width < 0 ? 0 : r.width, height: r.height < 0 ? 0 : r.height);
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) => m.rect.topLeft;
  @override
  bool shouldRelayout(_LugarDaMao o) => o.m != m;
}

/// O cartão que flutua, com a sombra e a inclinação do movimento.
class CartaoNaMao extends StatelessWidget {
  const CartaoNaMao(this.m, this.loja, {super.key, this.raio = 8, this.escala = .03});
  final Mao m;
  final LojaCalendario loja;
  final double raio, escala;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: CustomSingleChildLayout(
        delegate: _LugarDaMao(m),
        child: Movido(
          repinta: m,
          transforma: (s) =>
              matrizCss(sx: 1 + m.alto.visto[0] / 100 * escala, graus: m.giro, centro: s.center(Offset.zero)),
          child: CustomPaint(
            painter: Pinta((c, z) {
              final k = (m.alto.visto[0] / 100).clamp(0.0, 1.0);
              if (k == 0) return;
              pintaSombraFora(c, RRect.fromRectAndRadius(Offset.zero & z, Radius.circular(raio)), [
                sombraCss(14, 30, .24 * k),
                sombraCss(3, 8, .1 * k),
              ]);
            }, m, repaint: m),
            child: Cartao(m.e, loja, m.tamanho),
          ),
        ),
      ),
    ),
  );
}

/// Um cartão da vista: clique espia, duplo abre a página, direito o menu,
/// Enter, Shift+Enter e Apagar pelo teclado.
class CartaoVivo extends StatefulWidget {
  const CartaoVivo({
    super.key,
    required this.cena,
    required this.e,
    required this.k,
    this.tamanho = Tamanho.linha,
    this.pedaco = Pedaco.so,
    this.raio = 8,
    this.pulaTab = false,
    this.vaga = false,
    this.novo = false,
    this.alfa = 1,
    this.tecla,
    this.vivo = false,
  });
  final Cenario cena;
  final Evento e;
  final String k;
  final Tamanho tamanho;
  final Pedaco pedaco;
  final double raio;
  final bool pulaTab;

  /// Está na mão: aqui fica só a vaga.
  final bool vaga;

  /// É o rascunho de quem está sendo criado.
  final bool novo;
  final double alfa;
  final bool vivo;

  /// Teclas da vista com o foco no cartão.
  final KeyEventResult Function(KeyEvent)? tecla;

  @override
  State<CartaoVivo> createState() => _CartaoVivoState();
}

class _CartaoVivoState extends State<CartaoVivo> with MontaAosPoucos {
  late final _foco = FocusNode(debugLabel: 'cartao', skipTraversal: widget.pulaTab);
  bool _em = false, _aceso = false;
  static (String, DateTime)? _ultimo;

  ControleCalendario get c => widget.cena.c;

  @override
  void initState() {
    super.initState();
    widget.cena.focos[widget.k] = _foco;
  }

  @override
  void didUpdateWidget(CartaoVivo v) {
    super.didUpdateWidget(v);
    if (v.k == widget.k) return;
    if (widget.cena.focos[v.k] == _foco) widget.cena.focos.remove(v.k);
    widget.cena.focos[widget.k] = _foco;
  }

  @override
  void dispose() {
    if (widget.cena.focos[widget.k] == _foco) widget.cena.focos.remove(widget.k);
    _foco.dispose();
    super.dispose();
  }

  Rect get _onde {
    final r = context.findRenderObject()! as RenderBox;
    return r.localToGlobal(Offset.zero) & r.size;
  }

  void _espia() => c.espia(widget.e, de: _onde, cheio: widget.tamanho == Tamanho.cheio);

  void _toca() {
    final agora = DateTime.now(), u = _ultimo;
    _ultimo = (widget.e.id, agora);
    if (u != null && u.$1 == widget.e.id && agora.difference(u.$2).inMilliseconds < 350 && c.abre(widget.e)) return;
    _espia();
  }

  KeyEventResult _tecla(FocusNode n, KeyEvent ev) {
    if (!n.hasPrimaryFocus) return KeyEventResult.ignored;
    final r = widget.tecla?.call(ev);
    if (r == KeyEventResult.handled) return r!;
    if (ev is! KeyDownEvent) return KeyEventResult.ignored;
    final k = ev.logicalKey;
    if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.space) {
      if (HardwareKeyboard.instance.isShiftPressed && c.abre(widget.e)) return KeyEventResult.handled;
      _espia();
    } else if ((k == LogicalKeyboardKey.delete || k == LogicalKeyboardKey.backspace) && !widget.e.fixo) {
      c.apaga(widget.e);
    } else if (k == LogicalKeyboardKey.contextMenu) {
      abreMenuDoCartao(c, widget.e, _onde.center);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.e;
    // o cartão inteiro tem a altura do que há nele: quem o reparte é o dia
    if (widget.tamanho != Tamanho.cheio && !podeMontar) {
      return Marcado(
        fluxo: widget.cena.fluxo,
        k: widget.k,
        id: e.id,
        raio: widget.raio,
        alfa: widget.vaga ? .42 * widget.alfa : widget.alfa,
        dado: () => Cartao(e, c.loja, widget.tamanho, pedaco: widget.pedaco),
        child: DecoratedBox(
          decoration: BoxDecoration(color: tonsCartao(e.cor).fundo, borderRadius: BorderRadius.circular(widget.raio)),
        ),
      );
    }
    // o véu do mês vizinho muda muito e não refaz o que está dentro
    final marca = (e, widget.novo, widget.vaga, _em, _aceso, widget.tamanho, widget.pedaco, widget.raio, widget.vivo);
    if (marca != _marca || widget.tecla != null) {
      _marca = marca;
      _dentro = _monta(e);
    }
    return Marcado(
      fluxo: widget.cena.fluxo,
      k: widget.k,
      id: e.id,
      raio: widget.raio,
      alfa: widget.vaga ? .42 * widget.alfa : widget.alfa,
      dado: () => Cartao(e, c.loja, widget.tamanho, pedaco: widget.pedaco),
      child: _dentro!,
    );
  }

  Object? _marca;
  Widget? _dentro;

  Widget _monta(Evento e) {
    Widget f = Cartao(e, c.loja, widget.tamanho, pedaco: widget.pedaco, vivo: widget.vivo);
    if (widget.novo || widget.vaga) {
      f = IgnorePointer(child: f);
      if (widget.novo) {
        f = CustomPaint(
          foregroundPainter: Pinta(
            (cv, z) => cv.drawRRect(
              RRect.fromRectAndRadius((Offset.zero & z).deflate(.75), Radius.circular(widget.raio)),
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.5
                ..color = tonsCartao(e.cor).cheia,
            ),
            (e.cor, widget.raio),
          ),
          child: f,
        );
      }
    } else {
      if (_em) f = ColorFiltered(colorFilter: _brilho, child: f);
      if (_aceso) {
        f = CustomPaint(
          foregroundPainter: Pinta((cv, z) {
            final r = RRect.fromRectAndRadius(Offset.zero & z, Radius.circular(widget.raio));
            final p = Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2;
            cv
              ..drawRRect(r.inflate(1), p..color = branco)
              ..drawRRect(r.inflate(3), p..color = tintaForte);
          }, widget.raio),
          child: f,
        );
      }
      f = Listener(
        onPointerDown: (ev) => widget.cena.desce(ev, Alvo.cartao(e, widget.k)),
        child: MouseRegion(
          onEnter: (_) => setState(() => _em = true),
          onExit: (_) => setState(() => _em = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toca,
            onSecondaryTapUp: (d) => abreMenuDoCartao(c, e, d.globalPosition),
            child: f,
          ),
        ),
      );
      f = Focus(
        focusNode: _foco,
        onKeyEvent: _tecla,
        onFocusChange: (_) {
          final a = _foco.hasPrimaryFocus && PeloTeclado.vale.value;
          if (a != _aceso) setState(() => _aceso = a);
        },
        child: Semantics(
          container: true,
          button: true,
          label: '${e.titulo}, ${e.quando}',
          onTap: _espia,
          child: f,
        ),
      );
    }
    return f;
  }
}

/// `brightness(.975) saturate(1.12)`
const _brilho = ColorFilter.matrix([
  1.0671, -.0837, -.0084, 0, 0, //
  -.0249, 1.0083, -.0084, 0, 0,
  -.0249, -.0837, 1.0836, 0, 0,
  0, 0, 0, 1, 0,
]);
