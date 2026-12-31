import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../comum/comum.dart';
import '../../../movimento/mola.dart';
import '../../../movimento/pecas/pecas.dart';
import '../icones_notas.dart';
import '../pecas.dart';
import 'barras.dart';
import 'blocos.dart';
import 'controlador.dart';
import 'fila.dart';
import 'linha.dart';
import 'rico.dart';

/// Liga o documento ao teclado, ao mouse, ao toque e ao teclado do sistema.
/// As linhas em si vêm de [filas], que entram na rolagem de quem usa.
class EditorNotas extends StatefulWidget {
  const EditorNotas({super.key, required this.editor, required this.rola, required this.construtor, this.estilo = const EstiloNota.pagina(), this.foco, this.aoSair, this.dica = 'Escreva, ou digite / para inserir um bloco', this.alca = true, this.rotulo = 'Conteúdo da nota'});
  final Editor editor;
  final ScrollController rola;
  final EstiloNota estilo;
  final FocusNode? foco;

  /// Esc sem nada escolhido.
  final VoidCallback? aoSair;
  final String dica, rotulo;

  /// Mostra o + e os pontinhos ao lado do bloco.
  final bool alca;

  /// Recebe as faixas do documento para pôr na rolagem.
  final Widget Function(BuildContext context, EditorNotasState editor) construtor;

  @override
  State<EditorNotas> createState() => EditorNotasState();
}

class EditorNotasState extends State<EditorNotas> with SingleTickerProviderStateMixin implements TextInputClient {
  Editor get ed => widget.editor;
  late final foco = widget.foco ?? FocusNode(debugLabel: 'editor');
  final pisca = ValueNotifier(true);
  Timer? _bate;

  /// As linhas à vista, pela identidade do bloco.
  final filas = <int, FilaState>{};
  TextInputConnection? _lig;
  TextEditingValue _la = TextEditingValue.empty;
  TextRange compoe = TextRange.empty;
  static const _guia = '\u200b';
  double? _coluna;
  late final barras = BarrasDoEditor(this);

  // Quem mudou de lugar vai de onde estava até o lugar novo.
  final passo = Mola([1], eps: .002, rigidez: Molas.lista);
  final desvios = <int, double>{};

  @override
  void initState() {
    super.initState();
    foco.addListener(_mudouFoco);
    ed.addListener(_mudou);
  }

  @override
  void didUpdateWidget(EditorNotas old) {
    super.didUpdateWidget(old);
    if (old.editor != ed) {
      old.editor.removeListener(_mudou);
      ed.addListener(_mudou);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _acendeCursor();
  }

  @override
  void dispose() {
    _bate?.cancel();
    _lig?.close();
    ed.removeListener(_mudou);
    foco.removeListener(_mudouFoco);
    if (widget.foco == null) foco.dispose();
    barras.dispose();
    pisca.dispose();
    passo.dispose();
    super.dispose();
  }

  // ---- foco e teclado do sistema
  bool get focado => foco.hasPrimaryFocus;

  void _mudouFoco() {
    if (focado) {
      if (ed.ponta == null) ed.seleciona(Pos(ed.blocos.length - 1, ed.blocos.last.r.n));
      _liga();
    } else {
      _lig?.close();
      _lig = null;
      compoe = TextRange.empty;
    }
    _acendeCursor();
    barras.confere();
    for (final f in filas.values) {
      f.confere(sempre: true);
    }
  }

  void _liga() {
    if (_lig?.attached ?? false) return _manda();
    _lig = TextInput.attach(
      this,
      TextInputConfiguration(
        viewId: View.of(context).viewId,
        inputType: TextInputType.multiline,
        inputAction: TextInputAction.newline,
        textCapitalization: TextCapitalization.sentences,
      ),
    );
    _la = _valor;
    _lig!
      ..setEditingState(_la)
      ..show();
    _ondeEstou();
  }

  TextEditingValue get _valor {
    final b = ed.atual, t = b == null || !b.temTexto ? '' : b.r.t;
    final p = ed.ponta?.o ?? 0, a = ed.base != null && ed.base!.b == ed.ponta!.b ? ed.base!.o : p;
    return TextEditingValue(
      text: '$_guia$t',
      selection: TextSelection(baseOffset: math.min(a, t.length) + 1, extentOffset: math.min(p, t.length) + 1),
      composing: compoe.isValid ? TextRange(start: compoe.start + 1, end: math.min(compoe.end, t.length) + 1) : TextRange.empty,
    );
  }

  void _manda() {
    if (!(_lig?.attached ?? false)) return;
    final v = _valor;
    if (v == _la) return;
    _la = v;
    _lig!.setEditingState(v);
  }

  /// Diz ao teclado do sistema onde está o cursor: a janelinha de acentos e de
  /// candidatos abre ali.
  void _ondeEstou() {
    if (!(_lig?.attached ?? false) || !mounted) return;
    final l = linhaDoCursor;
    if (l == null || !l.attached || !l.hasSize) return;
    _lig!
      ..setEditableSizeAndTransform(l.size, l.getTransformTo(null))
      ..setCaretRect(l.cursorEm(ed.ponta!.o));
    if (compoe.isValid) _lig!.setComposingRect(l.caixaDe(compoe.start, compoe.end) ?? l.cursorEm(ed.ponta!.o));
  }

  RenderLinha? get linhaDoCursor => ed.ponta == null ? null : filas[ed.blocos[ed.ponta!.b].id]?.linha;

  @override
  void updateEditingValue(TextEditingValue v) {
    if (v == _la) return;
    final antes = _la;
    _la = v;
    final tem = v.text.startsWith(_guia);
    if (!tem && antes.text.startsWith(_guia) && v.text == antes.text.substring(1)) {
      compoe = TextRange.empty;
      ed.retrocede();
      return _manda();
    }
    final t = v.text.replaceAll(_guia, ''), g = tem ? 1 : 0;
    final sel = v.selection.isValid ? v.selection : TextSelection.collapsed(offset: v.text.length);
    compoe = v.composing.isValid && !v.composing.isCollapsed ? TextRange(start: math.max(0, v.composing.start - g), end: math.max(0, v.composing.end - g)) : TextRange.empty;
    int o(int x) => (x - g).clamp(0, t.length);
    ed.doTeclado(t, o(sel.extentOffset), inicio: o(sel.baseOffset), compondo: compoe.isValid);
    _manda();
  }

  @override
  TextEditingValue? get currentTextEditingValue => _la;
  @override
  AutofillScope? get currentAutofillScope => null;
  @override
  void performAction(TextInputAction action) {
    if (action == TextInputAction.newline && defaultTargetPlatform != TargetPlatform.linux && defaultTargetPlatform != TargetPlatform.windows) return;
    if (action != TextInputAction.newline) ed.enter();
  }

  @override
  void performPrivateCommand(String action, Map<String, dynamic> data) {}
  @override
  void updateFloatingCursor(RawFloatingCursorPoint point) {}
  @override
  void showAutocorrectionPromptRect(int start, int end) {}
  @override
  void insertTextPlaceholder(Size size) {}
  @override
  void removeTextPlaceholder() {}
  @override
  void showToolbar() {}
  @override
  void didChangeInputControl(TextInputControl? oldControl, TextInputControl? newControl) {}
  @override
  void performSelector(String selectorName) {}
  @override
  void insertContent(KeyboardInsertedContent content) {}
  @override
  bool onFocusReceived() => false;
  @override
  void connectionClosed() {
    _lig = null;
    if (focado) foco.unfocus();
  }

  // ---- o cursor
  void _acendeCursor() {
    _bate?.cancel();
    pisca.value = true;
    if (!focado || !mounted || !TickerMode.valuesOf(context).enabled) return;
    _bate = Timer.periodic(const Duration(milliseconds: 530), (_) => pisca.value = !pisca.value);
  }

  int _versao = 0;
  void _mudou() {
    if (!mounted) return;
    final editou = _versao != ed.versao;
    _versao = ed.versao;
    if (editou || !focado) _coluna = editou ? null : _coluna;
    if (compoe.isValid && (ed.atual == null || compoe.end > ed.atual!.r.n)) compoe = TextRange.empty;
    _acendeCursor();
    barras.confere(editou: editou);
    if (!focado) return;
    _manda();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      mostraCursor();
      _ondeEstou();
    });
  }

  /// Rola o necessário para o cursor aparecer.
  void mostraCursor() {
    final p = ed.ponta;
    if (p == null || !widget.rola.hasClients) return;
    final f = filas[ed.blocos[p.b].id], pos = widget.rola.position;
    if (f == null) {
      final vis = [for (final x in filas.values) if (x.mounted) x.indice];
      if (vis.isEmpty) return;
      final perto = vis.reduce(math.min), longe = vis.reduce(math.max);
      final alto = pos.viewportDimension / math.max(1, longe - perto + 1);
      final d = p.b < perto ? (p.b - perto - 1) * alto : (p.b - longe + 1) * alto;
      final novo = (pos.pixels + d).clamp(pos.minScrollExtent, pos.maxScrollExtent);
      if (novo == pos.pixels) return;
      pos.jumpTo(novo);
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? mostraCursor() : null);
      return;
    }
    final l = f.linha;
    if (l == null || !l.attached) return;
    final area = lugarDe(widget.rola.position.context.notificationContext!), c = l.cursorEm(p.o).shift(l.localToGlobal(Offset.zero));
    final topo = area.top + (widget.estilo.rapida ? 14 : 84), pe = area.bottom - (widget.estilo.rapida ? 14 : 60);
    final d = c.top < topo ? c.top - topo : c.bottom > pe ? c.bottom - pe : 0.0;
    if (d != 0) pos.jumpTo((pos.pixels + d).clamp(pos.minScrollExtent, pos.maxScrollExtent));
  }

  // ---- pontos na tela
  /// A linha mais perto de [p]. Vale para arrastar por cima de tudo.
  FilaState? filaEm(Offset p) {
    FilaState? melhor;
    var d = double.infinity;
    for (final f in filas.values) {
      if (!f.mounted) continue;
      final r = lugarDe(f.context), k = p.dy < r.top ? r.top - p.dy : p.dy > r.bottom ? p.dy - r.bottom : 0.0;
      if (k < d) {
        d = k;
        melhor = f;
      }
    }
    return melhor;
  }

  Pos? posEm(Offset p) {
    final f = filaEm(p);
    if (f == null) return null;
    final l = f.linha;
    return Pos(f.indice, l == null ? 0 : l.posEm(l.globalToLocal(p)));
  }

  /// O retângulo do ponto [p] na janela.
  Rect? cursorNaJanela(Pos p) {
    final l = filas[ed.blocos[p.b].id]?.linha;
    return l == null || !l.attached ? null : l.cursorEm(p.o).shift(l.localToGlobal(Offset.zero));
  }

  // ---- blocos que andam
  /// Faz [f] e leva cada bloco à vista de onde estava até o lugar novo.
  void passeia(VoidCallback f, {(int, double)? solto}) {
    if (calmo(context) || !TickerMode.valuesOf(context).enabled) return f();
    final antes = {for (final MapEntry(:key, :value) in filas.entries) if (value.mounted) key: lugarDe(value.context).top + (desvios[key] ?? 0) * (1 - passo.valor)};
    if (solto != null) antes[solto.$1] = solto.$2;
    f();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      desvios.clear();
      for (final MapEntry(:key, :value) in filas.entries) {
        if (!value.mounted) continue;
        final a = antes[key];
        desvios[key] = a == null ? double.nan : (a - lugarDe(value.context).top).clamp(-900.0, 900.0);
      }
      passo.x[0] = 0;
      passo.visto[0] = 0;
      unawaited(passo.vai([1]).then((ok) {
        if (ok) desvios.clear();
      }));
    });
  }

  // ---- teclas
  static final _mac = defaultTargetPlatform == TargetPlatform.macOS;

  KeyEventResult _tecla(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent || !focado) return KeyEventResult.ignored;
    final t = HardwareKeyboard.instance, k = e.logicalKey, sh = t.isShiftPressed, alt = t.isAltPressed;
    final ctrl = _mac ? t.isMetaPressed : t.isControlPressed;
    // Enquanto o teclado do sistema compõe, as teclas são dele.
    if (compoe.isValid && !ctrl) return KeyEventResult.ignored;
    if (barras.tecla(k)) return KeyEventResult.handled;
    if (ctrl && alt) {
      final n = [LogicalKeyboardKey.digit1, LogicalKeyboardKey.digit2, LogicalKeyboardKey.digit3].indexOf(k);
      if (k == LogicalKeyboardKey.digit0) return _feito(() => ed.poeTipo(Tb.p, alterna: false));
      return n < 0 ? KeyEventResult.ignored : _feito(() => ed.poeTipo(Tb.h, nivel: n + 1));
    }
    if (ctrl && !alt) {
      final f = switch (k) {
        LogicalKeyboardKey.keyB when sh => ed.alternaCitacao,
        LogicalKeyboardKey.keyB => () => ed.alterna(Rico.negrito),
        LogicalKeyboardKey.keyI => () => ed.alterna(Rico.italico),
        LogicalKeyboardKey.keyU => () => ed.alterna(Rico.sublinha),
        LogicalKeyboardKey.keyE => () => ed.alterna(Rico.codigo),
        LogicalKeyboardKey.keyS when sh => () => ed.alterna(Rico.riscado),
        LogicalKeyboardKey.keyH when sh => () => ed.alterna(Rico.marca),
        LogicalKeyboardKey.digit7 when sh => () => ed.poeTipo(Tb.ol),
        LogicalKeyboardKey.digit8 when sh => () => ed.poeTipo(Tb.ul),
        LogicalKeyboardKey.digit9 when sh => () => ed.poeTipo(Tb.tarefa),
        LogicalKeyboardKey.keyZ when sh => ed.refaz,
        LogicalKeyboardKey.keyZ => ed.desfaz,
        LogicalKeyboardKey.keyY => ed.refaz,
        LogicalKeyboardKey.keyA => ed.tudo,
        LogicalKeyboardKey.keyC => copia,
        LogicalKeyboardKey.keyX => recorta,
        LogicalKeyboardKey.keyV => () => unawaited(cola()),
        LogicalKeyboardKey.enter => () => ed.atual?.t == Tb.tarefa ? ed.alternaFeito(ed.ponta!.b) : null,
        LogicalKeyboardKey.backspace => () => ed.retrocede(palavra: true),
        LogicalKeyboardKey.delete => () => ed.avancaApagando(palavra: true),
        LogicalKeyboardKey.arrowLeft => () => _anda(ed.aoLado(ed.ponta!, false, palavra: true)),
        LogicalKeyboardKey.arrowRight => () => _anda(ed.aoLado(ed.ponta!, true, palavra: true)),
        LogicalKeyboardKey.home => () => _anda(const Pos(0)),
        LogicalKeyboardKey.end => () => _anda(Pos(ed.blocos.length - 1, ed.blocos.last.r.n)),
        _ => null,
      };
      return f == null ? KeyEventResult.ignored : _feito(f);
    }
    if (alt || ed.ponta == null) return KeyEventResult.ignored;
    switch (k) {
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter:
        if (ed.noAtomo && !sh && (filas[ed.atual!.id]?.abreAtomo() ?? false)) break;
        sh ? ed.quebraLinha() : ed.enter();
      case LogicalKeyboardKey.backspace:
        ed.retrocede();
      case LogicalKeyboardKey.delete:
        ed.avancaApagando();
      case LogicalKeyboardKey.tab:
        if (!ed.recua(sh ? -1 : 1)) return KeyEventResult.ignored;
      case LogicalKeyboardKey.arrowLeft:
        _anda(!ed.vazia && !sh ? ed.ini : ed.aoLado(ed.ponta!, false));
      case LogicalKeyboardKey.arrowRight:
        _anda(!ed.vazia && !sh ? ed.fim : ed.aoLado(ed.ponta!, true));
      case LogicalKeyboardKey.arrowUp:
        _vertical(false);
      case LogicalKeyboardKey.arrowDown:
        _vertical(true);
      case LogicalKeyboardKey.home:
        _anda(Pos(ed.ponta!.b, linhaDoCursor?.linhaDe(ed.ponta!.o).$1 ?? 0));
      case LogicalKeyboardKey.end:
        _anda(Pos(ed.ponta!.b, linhaDoCursor?.linhaDe(ed.ponta!.o).$2 ?? ed.atual!.r.n));
      case LogicalKeyboardKey.pageUp:
        _pagina(-1);
      case LogicalKeyboardKey.pageDown:
        _pagina(1);
      case LogicalKeyboardKey.contextMenu:
        if (cursorNaJanela(ed.ponta!) case final r?) opcoes(r);
      case LogicalKeyboardKey.escape:
        if (!ed.vazia) {
          ed.seleciona(ed.fim);
        } else if (widget.aoSair != null) {
          widget.aoSair!();
        } else {
          return KeyEventResult.ignored;
        }
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  KeyEventResult _feito(VoidCallback f) {
    f();
    return KeyEventResult.handled;
  }

  void _anda(Pos p) {
    _coluna = null;
    ed.seleciona(HardwareKeyboard.instance.isShiftPressed ? ed.base! : p, p);
  }

  void _vertical(bool desce) {
    final p = ed.ponta!, l = linhaDoCursor;
    final x = _coluna ??= cursorNaJanela(p)?.left ?? lugarDe(context).left;
    Pos? q;
    if (l != null) {
      final o = l.naVertical(p.o, l.globalToLocal(Offset(x, 0)).dx, desce);
      if (o != null && o != p.o) q = Pos(p.b, o);
    }
    if (q == null) {
      final i = p.b + (desce ? 1 : -1);
      if (i < 0 || i >= ed.blocos.length) {
        q = Pos(p.b, desce ? ed.blocos[p.b].r.n : 0);
      } else {
        final v = filas[ed.blocos[i].id]?.linha;
        q = Pos(i, v?.naBorda(v.globalToLocal(Offset(x, 0)).dx, desce) ?? 0);
      }
    }
    ed.seleciona(HardwareKeyboard.instance.isShiftPressed ? ed.base! : q, q);
    _coluna = x;
  }

  void _pagina(int d) {
    final pos = widget.rola.position, c = cursorNaJanela(ed.ponta!), h = pos.viewportDimension - 120;
    final antes = pos.pixels;
    pos.jumpTo((pos.pixels + d * h).clamp(pos.minScrollExtent, pos.maxScrollExtent));
    final parou = pos.pixels == antes;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final q = parou || c == null ? (d < 0 ? const Pos(0) : Pos(ed.blocos.length - 1, ed.blocos.last.r.n)) : posEm(c.center);
      if (q != null) _anda(q);
    });
  }

  // ---- prancheta
  void copia() {
    final t = ed.copia();
    if (t.isNotEmpty) unawaited(Clipboard.setData(ClipboardData(text: t)));
  }

  void recorta() {
    copia();
    ed.vazia ? (ed.noAtomo ? ed.retrocede() : null) : ed.apagaSelecao();
  }

  Future<void> cola() async {
    final t = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (t != null && mounted) ed.cola(t);
  }

  /// Recortar, copiar e colar, com o botão direito ou o toque demorado.
  void opcoes(Rect de) {
    final cheia = !ed.vazia || ed.noAtomo;
    void foca(VoidCallback f) {
      foco.requestFocus();
      f();
    }

    abreMenu(context, de, [
      if (cheia) ...[
        Item('Recortar', () => foca(recorta), icone: Icones.recortar),
        Item('Copiar', () => foca(copia), icone: IconesNotas.copia),
      ],
      Item('Colar', () => foca(() => unawaited(cola())), icone: Icones.colar),
      Item('Selecionar tudo', () => foca(ed.tudo), icone: IconesNotas.texto),
    ]);
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: foco,
    onKeyEvent: _tecla,
    child: Semantics(
      container: true,
      explicitChildNodes: true,
      label: widget.rotulo,
      child: OverlayPortal(controller: barras.camada, overlayChildBuilder: barras.constroi, child: widget.construtor(context, this)),
    ),
  );
}
