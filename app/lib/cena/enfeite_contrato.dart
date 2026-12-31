import 'dart:ui';

/// Um enfeite vivo em cima da prateleira. Uma instância por enfeite colocado.
///
/// Quem é dono do relógio é a estante: o enfeite nunca cria `Ticker` nem
/// `Timer`. Ele guarda molas, pedaços soltos e tempos por dentro, anda em
/// [passo] e desenha em [pinta]. As medidas são as do design (o `viewBox` do
/// SVG): origem no canto de cima à esquerda, pés em `tamanho.height`.
abstract interface class Enfeite {
  /// Nome da espécie: `planta`, `relogio`, `baleia`...
  String get nome;

  /// Como o enfeite se chama para quem lê a tela.
  String get rotulo;

  /// Largura e altura do desenho, em unidades do design.
  Size get tamanho;

  /// Peso na física da estante (0 a 1,4).
  double get peso;

  /// Quebrado: caiu com força. Quebrado não reflete no vidro.
  bool get mal;

  /// Muda toda vez que o desenho muda. Enquanto não muda, a estante pinta a
  /// imagem guardada em vez de chamar [pinta] de novo.
  int get versao;

  /// Anda [ms] milissegundos. `true` se ainda precisa de quadros.
  bool passo(double ms);

  /// Milissegundos até o próximo hábito (piscar, balançar), contados do último
  /// [passo]; `null` quando não há. A estante acorda o enfeite nessa hora
  /// chamando [passo] com o tempo que se passou.
  double? get proximoHabito;

  /// Desenha no espaço do design. Pode passar das bordas: 28% da largura para
  /// cada lado, 38% da altura para cima e 4% para baixo.
  ///
  /// [escala] é quantos pixels da tela cabem em uma unidade do design, para
  /// quem guarda camadas em imagem escolher a resolução. Não alocar por quadro.
  void pinta(Canvas c, double escala);

  /// O vento da rolagem, em px/s (negativo = as prateleiras sobem).
  void ar(double velocidade);

  /// Encostou no tampo com força de 0 a 1. Pode quebrar; devolve [mal].
  bool pousa(double forca);

  /// Junta os pedaços. Devolve quanto demora, em ms (0 se não estava quebrado).
  double conserta();

  /// Clique: a graça de cada um; quebrado, conserta.
  void toque();

  /// Fora da vista não tem hábito nem movimento de fundo.
  set vivo(bool v);

  /// Libera imagens guardadas.
  void solta();
}

/// Quem fabrica os enfeites. A estante recebe uma e não conhece as espécies.
abstract interface class LojaDeEnfeites {
  /// Todas as espécies, na ordem da bandeja de decoração.
  List<String> get nomes;

  /// Como a espécie se chama, sem criar instância.
  String rotulo(String nome);

  /// Tamanho do desenho, sem criar instância.
  Size tamanho(String nome);

  /// Cria uma instância; `null` se a espécie não existe. [calmo] é o
  /// "reduzir movimento" do sistema: nada balança e tudo termina na hora.
  Enfeite? cria(String nome, {bool calmo = false});
}
