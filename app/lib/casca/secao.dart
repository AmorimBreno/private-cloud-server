import 'package:flutter/widgets.dart';

import '../comum/icones_dados.dart';
import 'controle.dart';

/// O que uma seção entrega para a moldura.
///
/// A seção avisa ([notifyListeners]) quando muda algo que a moldura mostra:
/// título, comandos, coluna lateral. A página se atualiza sozinha.
abstract class Secao extends ChangeNotifier {
  /// Nome curto e fixo, sem `#`: `arquivos`, `anotacoes`...
  String get id;

  /// Como aparece na barra lateral.
  String get nome;
  DadoIcone get icone;

  /// O que aparece na aba enquanto a seção está à vista.
  String get titulo => nome;

  /// `true`: o painel sobe até as abas e não há caminho nem comandos.
  bool get alta => true;

  /// Uma página por aba (Arquivos) ou uma só para o app (as outras).
  bool get umaPorAba => false;

  /// A página. Montada uma vez e mantida viva: não é chamada a cada troca.
  Widget pagina(BuildContext context, Aba aba);

  /// Tocaram no item da barra lateral com a seção já à vista.
  void denovo() {}

  /// O que vem abaixo das quatro seções na barra lateral. Use as peças de
  /// `lateral.dart` para ganhar o recolher de graça.
  Widget? lateral(BuildContext context) => null;

  /// `true` se [lateral] tem rolagem própria e deve ocupar o que sobra.
  bool get lateralRola => false;

  /// Grupos da linha de comandos, separados por um risco. Só entra comando que
  /// funciona. Sem `aoTocar` nem `opcoes` ele aparece apagado: use quando
  /// não se aplica agora.
  List<List<Comando>> get comandos => const [];

  /// Comandos encostados à direita.
  List<Comando> get comandosDireita => const [];

  /// A lupa da linha do caminho. Nula: não aparece.
  Busca? get busca => null;

  /// Botões desta seção no menu Novo e a posição do grupo no menu.
  List<AcaoNovo> get acoesNovo => const [];
  int get lugarNoNovo => 0;

  /// Atalhos de teclado que valem com a seção à vista e fora de campos.
  Map<ShortcutActivator, VoidCallback> get atalhos => const {};
}

@immutable
class Comando {
  const Comando({
    required this.rotulo,
    required this.icone,
    this.texto,
    this.aoTocar,
    this.opcoes,
    this.perigo = false,
    this.aceso,
  });

  /// Nome para leitor de tela e dica.
  final String rotulo;

  /// Texto à vista. Nulo: igual a [rotulo]. Vazio: só o ícone.
  final String? texto;
  final DadoIcone icone;
  final VoidCallback? aoTocar;

  /// Abre um menu de escolha no lugar de chamar [aoTocar].
  final List<Opcao>? opcoes;
  final bool perigo;

  /// Para botões que ligam e desligam.
  final bool? aceso;

  bool get ligado => aoTocar != null || (opcoes?.isNotEmpty ?? false);
}

@immutable
class Opcao {
  const Opcao(this.rotulo, this.aoTocar, {this.marcada = false});
  final String rotulo;
  final VoidCallback aoTocar;
  final bool marcada;
}

@immutable
class AcaoNovo {
  const AcaoNovo(this.rotulo, this.icone, this.aoTocar);
  final String rotulo;
  final DadoIcone icone;

  /// Recebe o lugar do botão na janela, para o que nasce dele.
  final void Function(Rect de) aoTocar;
}

/// O campo de busca da seção. A moldura abre, fecha e limpa; a seção ouve.
class Busca {
  Busca(this.rotulo);
  final String rotulo;
  final texto = ValueNotifier<String>('');
}
