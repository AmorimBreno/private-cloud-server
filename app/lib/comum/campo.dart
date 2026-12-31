import 'package:flutter/widgets.dart';

import 'cores.dart';
import 'tipo.dart';

/// Campo de uma linha sem Material: texto, dica cinza, seleção com o mouse.
class CampoTexto extends StatefulWidget {
  const CampoTexto({
    super.key,
    required this.rotulo,
    this.controller,
    this.focusNode,
    this.dica,
    this.estilo,
    this.aoMudar,
    this.aoEnviar,
    this.autofocus = false,
    this.oculto = false,
    this.soLeitura = false,
  });

  final String rotulo;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? dica;
  final TextStyle? estilo;
  final ValueChanged<String>? aoMudar;
  final ValueChanged<String>? aoEnviar;
  final bool autofocus;

  /// Senha: pontos no lugar das letras.
  final bool oculto;
  final bool soLeitura;

  @override
  State<CampoTexto> createState() => _CampoTextoState();
}

class _CampoTextoState extends State<CampoTexto>
    implements TextSelectionGestureDetectorBuilderDelegate {
  @override
  final editableTextKey = GlobalKey<EditableTextState>();
  @override
  bool get forcePressEnabled => false;
  @override
  bool get selectionEnabled => true;

  late final _gestos = TextSelectionGestureDetectorBuilder(delegate: this);
  TextEditingController? _meuTexto;
  FocusNode? _meuFoco;
  TextEditingController get _texto =>
      widget.controller ?? (_meuTexto ??= TextEditingController());
  FocusNode get _foco => widget.focusNode ?? (_meuFoco ??= FocusNode());

  @override
  void dispose() {
    _meuTexto?.dispose();
    _meuFoco?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final estilo = widget.estilo ?? figtree(14, peso: 500);
    return Semantics(
      label: widget.rotulo,
      child: MouseRegion(
        cursor: SystemMouseCursors.text,
        child: _gestos.buildGestureDetector(
          behavior: HitTestBehavior.translucent,
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              if (widget.dica != null)
                ValueListenableBuilder(
                  valueListenable: _texto,
                  builder: (_, v, _) => v.text.isNotEmpty
                      ? const SizedBox.shrink()
                      : ExcludeSemantics(
                          child: Text(
                            widget.dica!,
                            softWrap: false,
                            style: estilo.copyWith(color: Cores.apagado),
                          ),
                        ),
                ),
              EditableText(
                key: editableTextKey,
                controller: _texto,
                focusNode: _foco,
                style: estilo,
                autofocus: widget.autofocus,
                obscureText: widget.oculto,
                readOnly: widget.soLeitura,
                autocorrect: !widget.oculto,
                enableSuggestions: !widget.oculto,
                cursorColor: Cores.tinta,
                cursorWidth: 1,
                backgroundCursorColor: Cores.icone2,
                selectionColor: const Color.fromRGBO(22, 24, 29, .18),
                selectionControls: emptyTextSelectionControls,
                rendererIgnoresPointer: true,
                onChanged: widget.aoMudar,
                onSubmitted: widget.aoEnviar,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
