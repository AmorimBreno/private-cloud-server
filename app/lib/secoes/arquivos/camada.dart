import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../comum/superficie.dart';

/// Abre algo por cima da janela inteira, com o foco preso ali. O foco vai
/// para [volta] quando [monta] chama a função que recebe.
void abreCamada(
  BuildContext context, {
  required String rotulo,
  required FocusNode volta,
  required Widget Function(BuildContext context, VoidCallback remove) monta,
}) {
  late final OverlayEntry e;
  var fora = false;
  void remove() {
    if (fora) return;
    fora = true;
    if (volta.context != null) volta.requestFocus();
    e.remove();
  }

  e = OverlayEntry(
    builder: (context) => Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: rotulo,
      child: _Escopo(child: monta(context, remove)),
    ),
  );
  Overlay.of(context).insert(e);
}

class _Escopo extends StatefulWidget {
  const _Escopo({required this.child});
  final Widget child;
  @override
  State<_Escopo> createState() => _EscopoState();
}

class _EscopoState extends State<_Escopo> {
  final _no = FocusScopeNode(debugLabel: 'camada');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _no.requestFocus();
    });
  }

  @override
  void dispose() {
    _no.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FocusScope(node: _no, child: widget.child);
}

/// Teclas da camada. Dentro de um campo de texto, só as que ele não usa.
KeyEventResult teclaDaCamada(KeyEvent e, Map<ShortcutActivator, VoidCallback> atalhos) {
  final campo = FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>() != null;
  for (final MapEntry(key: a, value: f) in atalhos.entries) {
    if (campo && !(a is SingleActivator && a.trigger == LogicalKeyboardKey.escape)) continue;
    if (a.accepts(e, HardwareKeyboard.instance)) {
      f();
      return KeyEventResult.handled;
    }
  }
  return KeyEventResult.ignored;
}

/// O véu por trás do diálogo e do visualizador. Tocar nele fecha.
class Veu extends StatelessWidget {
  const Veu({
    super.key,
    required this.repinta,
    required this.opacidade,
    required this.aoTocar,
    this.cor = const Color.fromRGBO(226, 228, 236, .5),
    this.desfoque = 8,
    this.saturacao = 1,
  });
  final Listenable repinta;
  final double Function() opacidade;
  final VoidCallback aoTocar;
  final Color cor;
  final double desfoque, saturacao;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    excludeFromSemantics: true,
    onTap: aoTocar,
    child: Vidro(
      raio: 0,
      cor: cor,
      borda: null,
      sombras: const [],
      desfoque: desfoque,
      saturacao: saturacao,
      repinta: repinta,
      opacidade: opacidade,
      child: const SizedBox.expand(),
    ),
  );
}
