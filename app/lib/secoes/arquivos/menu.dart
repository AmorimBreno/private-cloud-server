import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../comum/icones.dart';
import '../../comum/menu.dart';
import 'quadro.dart';
import 'secao.dart';

/// O menu do botão direito, com as mesmas ações da linha de comandos. Nasce no
/// ponteiro e vira para o lado que tem lugar.
class MenuContexto extends StatefulWidget {
  const MenuContexto({super.key, required this.secao, required this.quadro, required this.child});
  final SecaoArquivos secao;
  final QuadroArquivos quadro;
  final Widget child;

  @override
  State<MenuContexto> createState() => MenuContextoState();
}

class MenuContextoState extends State<MenuContexto> {
  final _menu = GlobalKey<MenuAncoradoState>();
  Offset _onde = Offset.zero;
  bool _aDireita = false, _vazio = false;

  static const _largo = 210.0;

  /// Abre em [onde], em coordenadas desta área.
  void abre(Offset onde, {required bool vazio}) {
    _menu.currentState?.fecha();
    final c = context.findRenderObject()! as RenderBox, janela = MediaQuery.sizeOf(context);
    final g = c.localToGlobal(onde);
    setState(() {
      _vazio = vazio;
      _aDireita = g.dx + _largo > janela.width - 8;
      final alto = _itens().fold(12.0, (a, w) => a + (w is SeparadorMenu ? 11 : 40));
      _onde = onde.translate(0, math.min(0, janela.height - 8 - alto - g.dy));
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _menu.currentState?.abre();
    });
  }

  List<Widget> _itens() {
    final s = widget.secao, q = widget.quadro, um = q.selecao.unico;
    Widget i(String nome, DadoIcone? icone, VoidCallback f, {bool perigo = false}) => ItemMenu(
      nome,
      icone: icone == null ? const SizedBox(width: 20) : Icone(icone, tamanho: 20),
      aoTocar: f,
      perigo: perigo,
    );
    final cola = s.loja.prancheta == null ? null : i('Colar', Icones.colar, s.cola);
    if (_vazio || q.selecao.vazia) {
      return [
        i('Nova pasta', Icones.pasta, s.novaPasta),
        ?cola,
        i('Selecionar tudo', null, q.tudo),
      ];
    }
    final fixo = um != null && s.loja.fixado(um.id);
    return [
      if (um != null)
        um.ehPasta ? i('Abrir', Icones.pasta, () => s.abre(um)) : i('Visualizar', Icones.olho, s.visualiza),
      if (um != null && !um.ehPasta) i('Baixar', Icones.baixar, () => s.loja.baixa(um)),
      if (um != null) i(fixo ? 'Desafixar' : 'Fixar', null, () => s.loja.fixa(um, fixo: !fixo)),
      if (um != null) const SeparadorMenu(),
      i('Recortar', Icones.recortar, s.recorta),
      i('Copiar', Icones.copiar, s.copia),
      ?cola,
      if (um != null) i('Renomear', Icones.renomear, s.renomeia),
      const SeparadorMenu(),
      i('Excluir', Icones.excluir, s.exclui, perigo: true),
      if (um != null && !um.ehPasta && !s.loja.propriedades)
        i('Propriedades', Icones.propriedades, () => s.loja.mudaTela(propriedades: true)),
    ];
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      widget.child,
      Positioned(
        left: _onde.dx,
        top: _onde.dy,
        child: MenuAncorado(
          key: _menu,
          rotulo: 'Ações',
          larguraMinima: _largo,
          aDireita: _aDireita,
          distancia: 0,
          ancora: (_, _, _) => const SizedBox.shrink(),
          itens: (_) => _itens(),
        ),
      ),
    ],
  );
}
