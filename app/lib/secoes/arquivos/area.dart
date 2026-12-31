import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../comum/tipo.dart';
import '../../dados/arquivos.dart';
import 'quadro.dart';
import 'secao.dart';
import 'textos.dart';

/// Toque, laço e arraste da lista, resolvidos num lugar só: os ladrilhos não
/// têm gesto próprio, então milhares deles não custam nada a mais.
class AreaArquivos extends StatefulWidget {
  const AreaArquivos({
    super.key,
    required this.secao,
    required this.quadro,
    required this.rolagem,
    required this.foco,
    required this.menu,
    required this.child,
  });
  final SecaoArquivos secao;
  final QuadroArquivos quadro;
  final ScrollController rolagem;
  final FocusNode foco;

  /// Pede o menu num ponto da área; -1 é o vazio.
  final void Function(Offset onde, int indice) menu;
  final Widget child;

  @override
  State<AreaArquivos> createState() => AreaArquivosState();
}

class AreaArquivosState extends State<AreaArquivos> with SingleTickerProviderStateMixin {
  static const _folga = 5.0, _beira = 44.0;

  final _pinta = _Arraste();
  late final Ticker _rolo = createTicker(_rola);
  Offset? _de; // no conteúdo
  Offset _em = Offset.zero; // na área
  List<ItemArquivo> _levando = const [];
  Map<String, ItemArquivo> _base = const {};
  bool _anda = false;
  (String, Timer)? _primeiro;
  Offset? _longo;

  QuadroArquivos get _q => widget.quadro;
  double get _y => widget.rolagem.hasClients ? widget.rolagem.offset : 0;
  Offset _conteudo(Offset local) => local.translate(0, _y);
  static bool get _ctrl => HardwareKeyboard.instance.isControlPressed;
  static bool get _shift => HardwareKeyboard.instance.isShiftPressed;

  /// A caixa do item na janela.
  Rect? caixaDe(int i) {
    final c = context.findRenderObject();
    if (i < 0 || i >= _q.quantos || c is! RenderBox) return null;
    return _q.medidas.caixa(i).translate(0, -_y).shift(c.localToGlobal(Offset.zero));
  }

  /// A pasta que está num ponto da janela.
  int pastaEm(Offset global) {
    final c = context.findRenderObject()! as RenderBox;
    final i = _q.medidas.em(_conteudo(c.globalToLocal(global)));
    return _q.em(i)?.$2.ehPasta ?? false ? i : -1;
  }

  // ---- toque
  void _toque(TapUpDetails d) {
    widget.foco.requestFocus();
    final i = _q.medidas.em(_conteudo(d.localPosition)), x = _q.em(i);
    if (x == null) {
      if (!_ctrl && !_shift) _q.selecao.limpa();
      return;
    }
    if (_ctrl || _shift) return _q.escolhe(i, soma: _ctrl, ate: _shift);
    final s = _q.selecao, ja = s.quantos == 1 && s.tem(x.$1);
    // Pasta: tocar na que já está escolhida entra. Arquivo: dois toques.
    final segundo = _primeiro?.$1 == x.$1;
    _esquece();
    if (x.$2.ehPasta ? ja : segundo) {
      unawaited(widget.secao.abre(x.$2, de: caixaDe(i)));
      return;
    }
    _q.escolhe(i);
    if (!x.$2.ehPasta) _primeiro = (x.$1, Timer(kDoubleTapTimeout, () => _primeiro = null));
  }

  void _esquece() {
    _primeiro?.$2.cancel();
    _primeiro = null;
  }

  void _pedeMenu(Offset local) {
    widget.foco.requestFocus();
    final i = _q.medidas.em(_conteudo(local)), x = _q.em(i);
    if (x == null) {
      _q.selecao.limpa();
    } else if (!_q.selecao.tem(x.$1)) {
      _q.escolhe(i);
    }
    widget.menu(local, x == null ? -1 : i);
  }

  // ---- laço e arraste
  void _comeca(Offset local) {
    _de = _conteudo(local);
    _em = local;
    _anda = false;
  }

  void _move(Offset local) {
    final de = _de;
    if (de == null) return;
    _em = local;
    if (!_anda) {
      if ((_conteudo(local) - de).distance < _folga) return;
      _anda = true;
      widget.foco.requestFocus();
      _q.larga = _larga;
      final i = _q.medidas.em(de), x = _q.em(i);
      if (x != null) {
        if (!_q.selecao.tem(x.$1)) _q.escolhe(i);
        _levando = _q.selecao.itens;
        _pinta.texto = _levando.length == 1 ? _levando.first.nome : itens(_levando.length);
      } else {
        _base = _ctrl || _shift ? _q.copiaSelecao : const {};
        if (_base.isEmpty) _q.selecao.limpa();
      }
    }
    _atualiza();
    final h = _q.alturaVista;
    if (local.dy < _beira || local.dy > h - _beira) {
      if (!_rolo.isActive) unawaited(_rolo.start());
    } else {
      _rolo.stop();
    }
  }

  void _atualiza() {
    final aqui = _conteudo(_em);
    if (_levando.isEmpty) {
      final r = Rect.fromPoints(_de!, aqui);
      _q.laca(_q.medidas.cruzam(r), _base);
      _pinta.laco(r.translate(0, -_y));
      return;
    }
    final i = _q.medidas.em(aqui), x = _q.em(i);
    final serve = x != null && x.$2.ehPasta && !_levando.any((l) => l.id == x.$2.id);
    _q.alvo = serve ? i : -1;
    _pinta.leva(_em);
  }

  Duration _antes = Duration.zero;
  void _rola(Duration d) {
    final dt = ((d - _antes).inMicroseconds / 1e6).clamp(0.0, .05);
    _antes = d;
    final p = widget.rolagem.position, h = _q.alturaVista;
    final fora = _em.dy < _beira ? _em.dy - _beira : math.max(0.0, _em.dy - h + _beira);
    final y = (p.pixels + fora * 14 * dt).clamp(p.minScrollExtent, p.maxScrollExtent);
    if (y == p.pixels) return;
    p.jumpTo(y);
    _atualiza();
  }

  void _solta() {
    final i = _q.alvo, levando = _levando, anda = _anda;
    final pasta = _q.em(i)?.$2;
    _larga();
    if (!anda) return;
    if (levando.isNotEmpty && pasta != null) unawaited(widget.secao.moveParaPasta(levando, pasta));
  }

  void _larga() {
    _rolo.stop();
    _antes = Duration.zero;
    _de = null;
    _anda = false;
    _levando = const [];
    _base = const {};
    _q
      ..larga = null
      ..alvo = -1;
    _pinta.some();
  }

  @override
  void dispose() {
    _esquece();
    _rolo.dispose();
    if (_q.larga == _larga) _q.larga = null;
    _pinta.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    behavior: HitTestBehavior.opaque,
    excludeFromSemantics: true,
    gestures: {
      TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
        TapGestureRecognizer.new,
        (g) => g
          ..onTapUp = _toque
          ..onSecondaryTapUp = (d) => _pedeMenu(d.localPosition),
      ),
      PanGestureRecognizer: GestureRecognizerFactoryWithHandlers<PanGestureRecognizer>(
        () => PanGestureRecognizer(
          supportedDevices: {PointerDeviceKind.mouse},
          allowedButtonsFilter: (b) => b == kPrimaryButton,
        ),
        (g) => g
          ..dragStartBehavior = DragStartBehavior.down
          ..onStart = ((d) => _comeca(d.localPosition))
          ..onUpdate = ((d) => _move(d.localPosition))
          ..onEnd = ((d) {
            // Tremeu menos que a folga: foi um clique.
            if (_de != null && !_anda) {
              _larga();
              _toque(TapUpDetails(kind: PointerDeviceKind.mouse, localPosition: _em, globalPosition: d.globalPosition));
            } else {
              _solta();
            }
          })
          ..onCancel = _larga,
      ),
      // No toque, segurar escolhe; andar segurando arrasta; soltar parado abre o menu.
      LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
        () => LongPressGestureRecognizer(
          supportedDevices: {PointerDeviceKind.touch, PointerDeviceKind.stylus},
        ),
        (g) => g
          ..onLongPressStart = (d) {
            _longo = d.localPosition;
            final i = _q.medidas.em(_conteudo(d.localPosition)), x = _q.em(i);
            if (x != null && !_q.selecao.tem(x.$1)) _q.escolhe(i);
            _comeca(d.localPosition);
          }
          ..onLongPressMoveUpdate = ((d) => _move(d.localPosition))
          ..onLongPressEnd = (d) {
            final parado = !_anda;
            _solta();
            if (parado && _longo != null) _pedeMenu(_longo!);
            _longo = null;
          }
          ..onLongPressCancel = _larga,
      ),
    },
    child: CustomPaint(foregroundPainter: _pinta, child: widget.child),
  );
}

/// O laço e a etiqueta do que está sendo levado. Só repinta: nada se refaz.
class _Arraste extends ChangeNotifier implements CustomPainter {
  Rect? _laco;
  Offset? _em;
  TextPainter? _letra;

  set texto(String t) {
    _letra?.dispose();
    _letra = TextPainter(
      text: TextSpan(text: t, style: figtree(13, peso: 700)),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: 200);
  }

  void laco(Rect r) {
    _laco = r;
    notifyListeners();
  }

  void leva(Offset p) {
    _em = p;
    notifyListeners();
  }

  void some() {
    if (_laco == null && _em == null) return;
    _laco = _em = null;
    notifyListeners();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    if (_laco case final r?) {
      final q = RRect.fromRectAndRadius(r, const Radius.circular(6));
      canvas
        ..drawRRect(q, Paint()..color = const Color.fromRGBO(157, 127, 220, .12))
        ..drawRRect(
          q,
          Paint()
            ..style = PaintingStyle.stroke
            ..color = const Color.fromRGBO(157, 127, 220, .7),
        );
    }
    if ((_em, _letra) case (final p?, final l?)) {
      final c = RRect.fromRectAndRadius(
        Rect.fromLTWH(p.dx + 14, p.dy + 10, l.width + 24, l.height + 14),
        const Radius.circular(12),
      );
      canvas
        ..drawRRect(
          c.shift(const Offset(0, 4)),
          Paint()
            ..color = const Color.fromRGBO(30, 34, 50, .18)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
        )
        ..drawRRect(c, Paint()..color = const Color.fromRGBO(255, 255, 255, .92));
      l.paint(canvas, Offset(c.left + 12, c.top + 7));
    }
  }

  @override
  bool shouldRepaint(CustomPainter v) => v != this;
  @override
  bool? hitTest(Offset position) => null;
  @override
  SemanticsBuilderCallback? get semanticsBuilder => null;
  @override
  bool shouldRebuildSemantics(CustomPainter v) => false;

  @override
  void dispose() {
    _letra?.dispose();
    super.dispose();
  }
}
