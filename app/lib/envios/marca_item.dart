import 'package:flutter/widgets.dart';

import '../casca/css.dart';
import '../comum/cores.dart';
import '../comum/icones.dart';
import '../dados/conexao.dart';
import 'icones.dart';

/// Apaga o item cujo conteúdo não está neste aparelho.
class Apagado extends StatelessWidget {
  const Apagado({super.key, required this.fora, required this.child});
  final bool fora;
  final Widget child;
  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: fora ? .42 : 1,
    duration: Duration(milliseconds: semMovimento(context) ? 0 : 400),
    curve: Curves.ease,
    child: child,
  );
}

/// O relógio do que ainda não subiu ou a nuvem do que só está no servidor.
class MarcaItem extends StatelessWidget {
  const MarcaItem({super.key, required this.conexao, required this.item});
  final LojaConexao? conexao;
  final ItemArquivo item;

  static bool tem(LojaConexao? c, ItemArquivo i) => c != null && (c.espera(i) || !i.ehPasta && c.fora(i));

  /// Para o leitor de tela, no fim do nome.
  static String texto(LojaConexao? c, ItemArquivo i) => c == null
      ? ''
      : c.espera(i)
      ? ', esperando conexão'
      : c.fora(i)
      ? ', só no servidor'
      : '';

  @override
  Widget build(BuildContext context) => !tem(conexao, item)
      ? const SizedBox.shrink()
      : conexao!.espera(item)
      ? Icone(IconesEnvios.relogio, tamanho: 17, cor: Cores.apagado)
      : Icone(IconesEnvios.nuvem, tamanho: 18, cor: Cores.apagado);
}
