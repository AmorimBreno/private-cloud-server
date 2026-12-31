import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../comum/cores.dart';
import '../../../comum/tipo.dart';

/// O campo em que se digita a página, no lugar do número.
class CampoDePagina extends StatefulWidget {
  const CampoDePagina({
    super.key,
    required this.rotulo,
    required this.pagina,
    required this.largura,
    required this.altura,
    required this.letra,
    required this.fundo,
    required this.anel,
    required this.aoFechar,
    this.espaco = 0,
    this.raio = 8,
    this.peso = 600,
  });
  final String rotulo;
  final int pagina;
  final double largura, altura, letra, peso, raio, espaco;
  final Color fundo, anel;

  /// A página digitada, ou `null` para deixar como estava. [porTecla] diz se
  /// o foco do teclado deve voltar ao número.
  final void Function(int? pagina, bool porTecla) aoFechar;

  @override
  State<CampoDePagina> createState() => _CampoDePaginaState();
}

class _CampoDePaginaState extends State<CampoDePagina> {
  late final _texto = TextEditingController(text: '${widget.pagina}')
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: '${widget.pagina}'.length,
    );
  final _foco = FocusNode();
  bool _fora = false;

  @override
  void initState() {
    super.initState();
    _foco
      ..addListener(() {
        if (!_foco.hasFocus) _fecha(true, false);
      })
      ..requestFocus();
  }

  void _fecha(bool vale, bool porTecla) {
    if (_fora) return;
    _fora = true;
    final v = int.tryParse(_texto.text);
    widget.aoFechar(vale && v != widget.pagina ? v : null, porTecla);
  }

  @override
  void dispose() {
    _fora = true;
    _texto.dispose();
    _foco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.rotulo,
    textField: true,
    child: CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter): () =>
            _fecha(true, true),
        const SingleActivator(LogicalKeyboardKey.numpadEnter): () =>
            _fecha(true, true),
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            _fecha(false, true),
      },
      child: Container(
        width: widget.largura,
        height: widget.altura,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: widget.fundo,
          borderRadius: BorderRadius.circular(widget.raio),
          border: Border.all(color: widget.anel, width: 1.5),
        ),
        child: EditableText(
          controller: _texto,
          focusNode: _foco,
          style: figtree(
            widget.letra,
            peso: widget.peso,
            altura: 1,
            espaco: widget.espaco,
            numerosIguais: true,
          ),
          textAlign: TextAlign.center,
          cursorColor: Cores.tinta,
          backgroundCursorColor: Cores.apagado,
          selectionColor: const Color.fromRGBO(22, 24, 29, .16),
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(4),
          ],
          onSubmitted: (_) => _fecha(true, true),
        ),
      ),
    ),
  );
}
