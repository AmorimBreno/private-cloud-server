import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../comum/comum.dart';
import '../../../dados/anotacoes.dart' show Mapa;
import '../../../movimento/mola.dart';
import '../../../movimento/pecas/pecas.dart';
import '../../calendario/tipos.dart' show coresPostit;
import '../cartoes.dart';
import '../icones_notas.dart';
import '../pecas.dart';
import 'itens.dart';
import 'pecas_lousa.dart';
import 'pintura.dart';

enum Ferramenta {
  sel('Selecionar'),
  mao('Mover a tela'),
  bor('Borracha'),
  ret('Retângulo'),
  oval('Círculo'),
  post('Post-it'),
  txt('Texto');

  const Ferramenta(this.rotulo);
  final String rotulo;
  DadoIcone get icone => switch (this) {
    sel => IconesNotas.seta,
    mao => IconesNotas.mao,
    bor => IconesNotas.borracha,
    ret => IconesNotas.retangulo,
    oval => IconesNotas.oval,
    post => IconesNotas.postit,
    txt => IconesNotas.letra,
  };
}

/// O quadro branco em tela cheia. Cresce de [de], o quadro da nota.
class QuadroBranco extends StatefulWidget {
  const QuadroBranco({super.key, required this.itens, this.de, required this.aoMudar, required this.aoFechar});
  final List<ItemLousa> itens;
  final Rect? de;
  final ValueChanged<List<ItemLousa>> aoMudar;
  final VoidCallback aoFechar;
  @override
  State<QuadroBranco> createState() => QuadroBrancoState();
}

class QuadroBrancoState extends State<QuadroBranco> {
  late List<ItemLousa> itens = widget.itens;
  late Ferramenta f = itens.isEmpty ? Ferramenta.post : Ferramenta.sel;
  int cor = 0, sel = -1, _versao = 0;
  final cam = Camera();
  final _tinta = TintaDaLousa();
  final _foco = FocusNode(debugLabel: 'quadro');
  final _pct = ValueNotifier(100);
  final _feitos = <List<ItemLousa>>[], _desfeitos = <List<ItemLousa>>[];

  /// 0 no lugar da nota, 1 em tela cheia.
  final _abre = Mola([0], rigidez: Molas.viaja, eps: .0008);
  late final _zoom = Mola([0], rigidez: Molas.numero, eps: .0005)..addListener(_passoZoom);
  bool _sai = false, _posto = false;
  Rect _de = Rect.zero;
  (double, double, double) _cheia = (1, 0, 0);
  Size _tam = Size.zero;

  @override
  void initState() {
    super.initState();
    _abre.addListener(_passoAbre);
    cam.addListener(_diz);
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _comeca() : null);
  }

  @override
  void dispose() {
    _abre.dispose();
    _zoom.dispose();
    cam.dispose();
    _pct.dispose();
    _foco.dispose();
    _texto?.dispose();
    _focoTexto.dispose();
    _tinta.solta();
    super.dispose();
  }

  // ---- abrir e voltar
  void _comeca() {
    _tam = context.size!;
    final b = limitesLousa(itens), z = [1.25, (_tam.width - 200) / b.width, (_tam.height - 260) / b.height].reduce(math.min).clamp(.4, 1.25);
    _cheia = (z, _tam.width / 2 - b.center.dx * z, (_tam.height - 40) / 2 - b.center.dy * z);
    _foco.requestFocus();
    if (widget.de case final d?) _de = d.shift(-lugarDe(context).topLeft).intersect(Offset.zero & _tam);
    setState(() => _posto = true);
    if (calmo(context) || widget.de == null || _de.isEmpty) {
      cam.poe(_cheia.$1, _cheia.$2, _cheia.$3);
      _abre.vai([1], semMovimento: true);
    } else {
      _passoAbre();
      unawaited(_abre.vai([1]));
    }
  }

  void _passoAbre() {
    if (!_posto || _de.isEmpty) return;
    final p = _abre.valor, v = vistaLousa(itens), k = math.min(_de.width / v.width, _de.height / v.height);
    double m(double a, double b) => a + (b - a) * p;
    cam.poe(m(k, _cheia.$1), m(_de.center.dx - v.center.dx * k, _cheia.$2), m(_de.center.dy - v.center.dy * k, _cheia.$3));
  }

  void fecha() {
    if (_sai) return;
    _larga();
    _paraZoom();
    if (sel >= 0) setState(() => sel = -1);
    _sai = true;
    if (calmo(context) || _de.isEmpty) return widget.aoFechar();
    if (_abre.valor == 1) _cheia = (cam.z, cam.tx, cam.ty);
    unawaited(_abre.vai([0]).then((ok) => ok && mounted ? widget.aoFechar() : null));
  }

  // ---- mudar
  void _marca() {
    _feitos.add(itens);
    if (_feitos.length > 60) _feitos.removeAt(0);
    _desfeitos.clear();
  }

  void _poe(List<ItemLousa> l, {bool grava = true}) {
    setState(() {
      itens = l;
      _versao++;
    });
    if (grava) widget.aoMudar(l);
  }

  void _volta(List<List<ItemLousa>> a, List<List<ItemLousa>> b) {
    _larga();
    if (a.isEmpty) return;
    b.add(itens);
    sel = -1;
    _poe(a.removeLast());
  }

  void desfaz() => _volta(_feitos, _desfeitos);
  void refaz() => _volta(_desfeitos, _feitos);

  void troca(Ferramenta n) {
    _larga();
    setState(() {
      f = n;
      sel = -1;
    });
  }

  ItemLousa? get _item => sel >= 0 && sel < itens.length ? itens[sel] : null;
  bool get _dePostit => f == Ferramenta.post || _item?.t == 'post';

  void _cor(int i) {
    setState(() => cor = i);
    final x = _item;
    if (x == null) return;
    _marca();
    _poe([...itens]..[sel] = x.com({'c': x.t == 'post' ? postitsLousa[i] : tintasLousa[i]}));
  }

  void _apaga() {
    if (_item == null) return;
    _marca();
    final l = [...itens]..removeAt(sel);
    sel = -1;
    _poe(l);
  }

  // ---- zoom
  void _diz() {
    final v = _zoom.anda ? math.exp(_zoom.alvo[0]) : (_abre.valor == 1 && !_sai ? cam.z : _cheia.$1);
    _pct.value = (v * 100).round();
  }

  void _passoZoom() => cam.zoom(math.exp(_zoom.valor), _tam.center(Offset.zero));
  void _paraZoom() {
    if (_zoom.anda) _zoom.para();
    _diz();
  }

  void _zoomSuave(double q) {
    if (_sai) return;
    _terminaAbrir();
    final z = ((_zoom.anda ? math.exp(_zoom.alvo[0]) : cam.z) * q).clamp(.2, 4.0);
    if (!_zoom.anda) _zoom.x[0] = _zoom.visto[0] = math.log(cam.z);
    _zoom.vai([math.log(z)], semMovimento: calmo(context));
    _diz();
  }

  void _terminaAbrir() {
    if (_abre.valor != 1) _abre.vai([1], semMovimento: true);
  }

  // ---- texto
  TextEditingController? _texto;
  final _focoTexto = FocusNode(debugLabel: 'texto do quadro');
  int _editando = -1;

  void _escreve(int i) {
    _texto?.dispose();
    _texto = TextEditingController(text: itens[i].txt)..selection = TextSelection(baseOffset: 0, extentOffset: itens[i].txt.length);
    setState(() {
      _editando = i;
      sel = -1;
      _versao++;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted && _editando == i ? _focoTexto.requestFocus() : null);
  }

  void _digitou(String v) => _poe([...itens]..[_editando] = itens[_editando].com({'txt': v}));

  /// Fecha o texto aberto; o que ficou vazio some.
  void _larga() {
    final i = _editando;
    if (i < 0) return;
    final v = _texto!.text.trim(), l = [...itens], x = l[i];
    _editando = -1;
    if (v.isEmpty && x.t != 'post') {
      l.removeAt(i);
      if (_feitos.isNotEmpty && _feitos.last.length == l.length && Iterable<int>.generate(l.length).every((k) => identical(l[k], _feitos.last[k]))) _feitos.removeLast();
    } else if (v != x.txt) {
      l[i] = x.com({'txt': v});
    }
    _foco.requestFocus();
    _poe(l);
  }

  // ---- mão
  final _dedos = <int, Offset>{};
  int? _dono;
  String _faz = '';
  Offset _ini = Offset.zero;
  ItemLousa? _era;
  bool _mexeu = false;
  Duration _ultimo = Duration.zero;
  Offset _ondeTocou = Offset.zero;

  int _em(Offset p) {
    for (var i = itens.length - 1; i >= 0; i--) {
      if (itens[i].pega(p, 4 / cam.z)) return i;
    }
    return -1;
  }

  double _r1(double v) => (v * 10).roundToDouble() / 10;

  void _desce(PointerDownEvent e) {
    if (_sai) return;
    _terminaAbrir();
    _paraZoom();
    _dedos[e.pointer] = e.localPosition;
    if (_dedos.length > 1) {
      // Dois dedos movem e aproximam; o que o primeiro começou se desfaz.
      if (_faz == 'forma' || _faz == 'move' && _mexeu || _faz == 'bor' && !_mexeu) {
        sel = -1;
        _poe(_feitos.removeLast());
      }
      _faz = 'pinca';
      return;
    }
    if (e.buttons & kSecondaryButton != 0) return;
    final p = cam.mundo(e.localPosition), duplo = e.timeStamp - _ultimo < const Duration(milliseconds: 350) && (e.localPosition - _ondeTocou).distance < 8;
    _ultimo = e.timeStamp;
    _ondeTocou = e.localPosition;
    if (_editando >= 0) {
      _larga();
      if (f == Ferramenta.post || f == Ferramenta.txt) {
        troca(Ferramenta.sel);
        return;
      }
      if (f != Ferramenta.sel) return;
    }
    _foco.requestFocus();
    _dono = e.pointer;
    _ini = p;
    _mexeu = false;
    if (f == Ferramenta.mao || e.buttons & kMiddleMouseButton != 0) {
      setState(() => _faz = 'mao');
      return;
    }
    final i = _em(p);
    switch (f) {
      case Ferramenta.bor:
        _marca();
        _faz = 'bor';
        _borra(p);
      case Ferramenta.ret || Ferramenta.oval:
        _marca();
        _faz = 'forma';
        _poe([...itens, ItemLousa({'t': 'forma', 'k': f.name, 'x': _r1(p.dx), 'y': _r1(p.dy), 'w': 1, 'h': 1, 'c': tintasLousa[cor]})], grava: false);
      case Ferramenta.post:
        _marca();
        _poe([...itens, ItemLousa({'t': 'post', 'x': _r1(p.dx - 80), 'y': _r1(p.dy - 70), 'w': 170, 'h': 150, 'c': postitsLousa[cor], 'txt': '', 'r': _r1(math.Random().nextDouble() * 4 - 2)})]);
        _escreve(itens.length - 1);
      case Ferramenta.txt:
        _marca();
        _poe([...itens, ItemLousa({'t': 'txt', 'x': _r1(p.dx), 'y': _r1(p.dy - 16), 'txt': '', 'c': tintasLousa[cor], 's': 24})], grava: false);
        _escreve(itens.length - 1);
      case _:
        if (duplo && i >= 0 && const {'post', 'txt'}.contains(itens[i].t)) {
          _marca();
          _escreve(i);
          return;
        }
        setState(() {
          sel = i;
          _faz = i < 0 ? 'mao' : 'move';
        });
        _era = i < 0 ? null : itens[i];
    }
  }

  void _borra(Offset p) {
    final i = _em(p);
    if (i < 0) return;
    _mexeu = true;
    _poe([...itens]..removeAt(i));
  }

  void _move(PointerMoveEvent e) {
    if (!_dedos.containsKey(e.pointer)) return;
    if (_faz == 'pinca' && _dedos.length == 2) {
      final a = _dedos.values.toList();
      _dedos[e.pointer] = e.localPosition;
      final b = _dedos.values.toList(), m = (b[0] + b[1]) / 2, d = (a[0] - a[1]).distance;
      cam.anda(m - (a[0] + a[1]) / 2);
      if (d > 0) cam.zoom(cam.z * (b[0] - b[1]).distance / d, m);
      return;
    }
    _dedos[e.pointer] = e.localPosition;
    if (e.pointer != _dono) return;
    final p = cam.mundo(e.localPosition);
    switch (_faz) {
      case 'mao':
        cam.anda(e.localDelta);
      case 'bor':
        _borra(p);
      case 'forma':
        final r = Rect.fromPoints(_ini, p);
        _poe([...itens]..last = itens.last.com({'x': _r1(r.left), 'y': _r1(r.top), 'w': math.max(1, _r1(r.width)), 'h': math.max(1, _r1(r.height))}), grava: false);
      case 'move':
        final d = p - _ini, o = _era!;
        if (!_mexeu) {
          if (d.distance * cam.z < 3) return;
          _marca();
          _mexeu = true;
        }
        final Mapa m = o.t == 'traco' ? {'p': [for (final q in o.pontos) [_r1(q.dx + d.dx), _r1(q.dy + d.dy)]]} : {'x': _r1(o.n('x') + d.dx), 'y': _r1(o.n('y') + d.dy)};
        _poe([...itens]..[sel] = o.com(m), grava: false);
    }
  }

  void _sobe(PointerEvent e) {
    _dedos.remove(e.pointer);
    if (_faz == 'pinca') {
      if (_dedos.isEmpty) _faz = '';
      return;
    }
    if (e.pointer != _dono) return;
    final q = _faz;
    _dono = null;
    setState(() => _faz = '');
    if (q == 'forma') {
      final o = itens.last;
      if (o.n('w') < 8 && o.n('h') < 8) itens = [...itens]..last = o.com({'w': 160, 'h': 110});
      troca(Ferramenta.sel);
      sel = itens.length - 1;
      _poe(itens);
    } else if (q == 'bor' && !_mexeu) {
      _feitos.removeLast();
    } else if (q == 'move' && _mexeu) {
      _poe(itens);
    }
  }

  void _roda(PointerSignalEvent e) {
    if (_sai) return;
    if (e is PointerScaleEvent) {
      _terminaAbrir();
      return cam.zoom(cam.z * e.scale, e.localPosition);
    }
    if (e is! PointerScrollEvent) return;
    GestureBinding.instance.pointerSignalResolver.register(e, (_) {
      _terminaAbrir();
      _paraZoom();
      final h = HardwareKeyboard.instance;
      if (h.isControlPressed || h.isMetaPressed) return cam.zoom(cam.z * math.exp(-e.scrollDelta.dy * .01), e.localPosition);
      cam.anda(-(h.isShiftPressed && e.scrollDelta.dx == 0 ? Offset(e.scrollDelta.dy, 0) : e.scrollDelta));
    });
  }

  double _escalaAntes = 1;

  KeyEventResult _tecla(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final h = HardwareKeyboard.instance, ctrl = h.isControlPressed || h.isMetaPressed;
    if (_editando >= 0) {
      if (e.logicalKey == LogicalKeyboardKey.escape) {
        _larga();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    switch (e.logicalKey) {
      case LogicalKeyboardKey.escape:
        sel >= 0 ? setState(() => sel = -1) : fecha();
      case LogicalKeyboardKey.delete || LogicalKeyboardKey.backspace:
        _apaga();
      case LogicalKeyboardKey.keyZ when ctrl:
        h.isShiftPressed ? refaz() : desfaz();
      case _:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // ---- tela
  @override
  Widget build(BuildContext context) {
    _tinta.veste(itens, escondido: _editando);
    return Semantics(
      container: true,
      label: 'Quadro branco',
      explicitChildNodes: true,
      child: Focus(
        focusNode: _foco,
        onKeyEvent: _tecla,
        child: LayoutBuilder(
          builder: (_, l) {
            _tam = l.biggest;
            return Movido(
              repinta: _abre,
              opacidade: () => _posto ? 1 : 0,
              recorte: (s) {
                final q = _abre.valor.clamp(0.0, 1.0);
                if (q == 1 || _de.isEmpty) return null;
                return RRect.fromRectAndRadius(Rect.lerp(_de, Offset.zero & s, q)!, Radius.circular(32 * (1 - q)));
              },
              child: Stack(
                children: [
                  Positioned.fill(child: CustomPaint(painter: FundoDaLousa(_abre))),
                  Positioned.fill(
                    child: MouseRegion(
                      cursor: switch (f) {
                        Ferramenta.mao => _faz == 'mao' ? SystemMouseCursors.grabbing : SystemMouseCursors.grab,
                        Ferramenta.ret || Ferramenta.oval || Ferramenta.post => SystemMouseCursors.precise,
                        Ferramenta.txt => SystemMouseCursors.text,
                        _ => _faz == 'mao' ? SystemMouseCursors.grabbing : MouseCursor.defer,
                      },
                      child: Listener(
                        behavior: HitTestBehavior.opaque,
                        onPointerDown: _desce,
                        onPointerMove: _move,
                        onPointerUp: _sobe,
                        onPointerCancel: _sobe,
                        onPointerSignal: _roda,
                        onPointerPanZoomStart: (_) {
                          _terminaAbrir();
                          _paraZoom();
                          _escalaAntes = 1;
                        },
                        onPointerPanZoomUpdate: (e) {
                          cam.anda(e.localPanDelta);
                          if (e.scale != _escalaAntes) cam.zoom(cam.z * e.scale / _escalaAntes, e.localPosition);
                          _escalaAntes = e.scale;
                        },
                        child: RepaintBoundary(child: CustomPaint(painter: PintorLousa(cam, _tinta, _item?.caixa, _versao), child: const SizedBox.expand())),
                      ),
                    ),
                  ),
                  if (_editando >= 0) _campo(),
                  Positioned(left: 18, top: 14, child: _surge(BotaoNota('Voltar para a nota', (_) => fecha(), icone: Icones.esquerda, fundo: const Color(0xf0ffffff), sobre: const Color(0xffffffff), sombras: const [BoxShadow(color: Color(0x12161828), spreadRadius: 1), BoxShadow(color: Color(0x1a141832), offset: Offset(0, 4), blurRadius: 14)]))),
                  Positioned(left: 0, right: 0, bottom: 94, child: Center(child: _surge(_cores()))),
                  Positioned(left: 0, right: 0, bottom: 22, child: Center(child: _surge(_barra()))),
                  l.maxWidth < 760 ? Positioned(right: 16, top: 16, child: _surge(_zooms())) : Positioned(right: 20, bottom: 28, child: _surge(_zooms())),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  /// As barras chegam na segunda metade da abertura.
  Widget _surge(Widget w) => Movido(repinta: _abre, opacidade: () => ((_abre.valor.clamp(0.0, 1.0) - .5) * 2).clamp(0.0, 1.0), child: w);

  Widget _campo() {
    final x = itens[_editando], post = x.t == 'post', s = x.n('s', 24);
    final b = x.caixa, w = post ? b.width : math.max(260.0, b.width + 60), h = post ? b.height : math.max(s * 4, b.height + s * 2);
    return Positioned(
      left: 0,
      top: 0,
      width: w,
      height: h,
      child: Movido(
        repinta: cam,
        transforma: (_) => Matrix4.translationValues(b.left * cam.z + cam.tx, b.top * cam.z + cam.ty, 0)
          ..scaleByDouble(cam.z, cam.z, 1, 1)
          ..multiply(Matrix4.translationValues(w / 2, h / 2, 0))
          ..rotateZ(post ? x.n('r') * math.pi / 180 : 0)
          ..multiply(Matrix4.translationValues(-w / 2, -h / 2, 0)),
        child: Pousa(
          key: ValueKey(_editando),
          sim: post && x.txt.isEmpty,
          cor: post ? coresPostit[x.m['c']] ?? coresPostit['amarelo']! : null,
          child: Padding(
            padding: EdgeInsets.all(post ? 18 : 0),
            child: CampoLivre(
              controle: _texto!,
              foco: _focoTexto,
              estilo: post ? figtree(20, peso: 600, altura: 1.25, cor: const Color(0xff23262e)) : figtree(s, peso: 500, altura: 1.25, cor: corHex(x.m['c'])),
              aoMudar: _digitou,
            ),
          ),
        ),
      ),
    );
  }

  Widget _barra() => DecoratedBox(
    decoration: const ShapeDecoration(color: Color(0xff1b1c20), shape: StadiumBorder(), shadows: [BoxShadow(color: Color(0x47141832), offset: Offset(0, 14), blurRadius: 34)]),
    child: Pilula(
    ativo: f,
    child: Container(
      padding: const EdgeInsets.all(7),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 3,
        children: [
          for (final x in Ferramenta.values)
            PilulaAlvo(
              id: x,
              child: Clicavel(
                rotulo: x.rotulo,
                ligado: f == x,
                aoTocar: () => troca(x),
                construtor: (_, c) => CustomPaint(
                  painter: FundoToque(c, cor: const Color(0x00ffffff), sobre: f == x ? const Color(0x00ffffff) : const Color(0x1affffff)),
                  child: SizedBox.square(
                    dimension: 46,
                    child: Center(child: Icone(x.icone, tamanho: 22, cor: f == x ? const Color(0xff1b1c20) : (c.apontado ? const Color(0xffffffff) : const Color(0xffc6c8cf)))),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  ),
  );

  Widget _cores() {
    final post = _dePostit, some = _item == null && const {Ferramenta.sel, Ferramenta.mao, Ferramenta.bor}.contains(f);
    final x = _item, marcada = x == null ? cor : (post ? postitsLousa.indexOf('${x.m['c']}') : tintasLousa.indexOf('${x.m['c']}'));
    return Surge(
      sim: !some,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        decoration: const ShapeDecoration(color: Color(0xffffffff), shape: StadiumBorder(), shadows: [BoxShadow(color: Color(0x0f161828), spreadRadius: 1), BoxShadow(color: Color(0x24141832), offset: Offset(0, 8), blurRadius: 22)]),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            for (var i = 0; i < 6; i++)
              Clicavel(
                rotulo: post ? const ['Amarelo', 'Rosa', 'Azul', 'Verde', 'Lilás', 'Branco'][i] : nomesTinta[i],
                ligado: i == marcada,
                aoTocar: () => _cor(i),
                construtor: (_, _) => CustomPaint(painter: BolaDeCor(post ? coresPostit[postitsLousa[i]]! : corHex(tintasLousa[i]), i == marcada), child: const SizedBox.square(dimension: 24)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _zooms() {
    Widget b(String r, DadoIcone i, VoidCallback? f, [double? traco]) => Movido(repinta: null, opacidade: () => f == null ? .3 : 1, child: Redondo(r, i, f == null ? null : (_) => f(), traco: traco));
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: const ShapeDecoration(color: Color(0xffffffff), shape: StadiumBorder(), shadows: [BoxShadow(color: Color(0x0f161828), spreadRadius: 1), BoxShadow(color: Color(0x1f141832), offset: Offset(0, 6), blurRadius: 18)]),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 2,
        children: [
          b('Desfazer', IconesNotas.desfazer, _feitos.isEmpty ? null : desfaz),
          b('Refazer', IconesNotas.refazer, _desfeitos.isEmpty ? null : refaz),
          Container(width: 1, height: 20, margin: const EdgeInsets.symmetric(horizontal: 4), color: tinta(.14)),
          b('Diminuir', Icones.menos, () => _zoomSuave(1 / 1.25), 2.4),
          SizedBox(
            width: 44,
            child: Center(child: ValueListenableBuilder(valueListenable: _pct, builder: (_, v, _) => Rola('$v%', estilo: figtree(13, peso: 600, cor: const Color(0xff4a4f5b)).copyWith(fontFeatures: const [FontFeature.tabularFigures()])))),
          ),
          b('Aumentar', Icones.mais, () => _zoomSuave(1.25), 2.4),
        ],
      ),
    );
  }
}
