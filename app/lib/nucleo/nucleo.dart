/// A única porta para disco e rede. Telas e lojas falam com [Nucleo]; quem
/// responde é o Rust (`abreNucleo`) ou, nos testes, o `NucleoFalso`.
library;

import 'modelos.dart';

export 'imagem_miniatura.dart';
export 'modelos.dart';
export 'nucleo_rust.dart' show abreNucleo, versaoDoApp;

abstract interface class Nucleo {
  Documentos get documentos;
  Arquivos get arquivos;
  Miniaturas get miniaturas;
  Transferencias get transferencias;
  CacheArquivos get cache;
  Sincronia get sincronia;
  Conta get conta;
  Lixeira get lixeira;
  Aparelhos get aparelhos;
  Atualizacoes get atualizacoes;

  Future<void> fecha();
}

/// Notas, obras, eventos e ajustes. Tudo é gravado aqui primeiro; o envio ao
/// servidor acontece depois, sozinho.
abstract interface class Documentos {
  Future<Documento?> le(String colecao, String id);

  /// Do mais recente para o mais antigo. Passe [depoisDe] com o último id para a página seguinte.
  Future<List<Documento>> lista(String colecao, {int limite = 500, String? depoisDe});

  /// Procura pelo começo das palavras, sem ligar para acento nem maiúscula.
  Future<List<Documento>> busca(String texto, {List<String>? colecoes, int limite = 50});

  Future<Documento> grava(String colecao, String id, Map<String, Object?> corpo);

  /// Notas, cadernos e tabelas que o servidor já tem vão para a [Lixeira], e
  /// restaurar lá os traz de volta aqui com o mesmo id, avisando em [observa].
  /// As outras coleções, e o que ainda não subiu, somem de vez.
  Future<void> apaga(String colecao, String id);

  /// Tudo ou nada.
  Future<void> lote(List<MudancaDocumento> mudancas);

  Stream<AvisoDocumentos> observa([String? colecao]);
}

abstract interface class Arquivos {
  static const servidor = 'servidor';

  Future<List<Fonte>> fontes();
  Future<Fonte> abrePasta(String caminho, {String? nome, bool soLeitura = false});

  /// Esquece a pasta local. Não apaga nada do disco.
  Future<void> esqueceFonte(String fonte);

  Future<PaginaArquivos> lista(
    String fonte,
    String pasta, {
    Ordem ordem = const Ordem(),
    int inicio = 0,
    int limite = 200,
    Set<TipoItem> tipos = const {},
  });

  /// Relê a pasta do disco ou do servidor, sem usar o que está guardado.
  Future<void> renova(String fonte, String pasta);

  Future<ItemArquivo> item(String fonte, String id);

  /// Da raiz (fora da lista) até o item, na ordem de abrir.
  Future<List<ItemArquivo>> trilha(String fonte, String id);

  Future<List<ItemArquivo>> busca(String fonte, String texto, {String em = '', int limite = 100});
  Future<Espaco> espaco(String fonte);

  Future<ItemArquivo> criaPasta(String fonte, String pai, String nome, {Map<String, Object?> estilo = const {}});
  Future<ItemArquivo> mudaEstilo(String fonte, String id, Map<String, Object?> estilo);
  Future<ItemArquivo> renomeia(String fonte, String id, String nome);
  Future<ResultadoItens> move(String fonte, List<String> ids, String paraPasta);
  Future<ResultadoItens> copia(String fonte, List<String> ids, String paraPasta);

  /// Lixeira do sistema na pasta local, lixeira do servidor no servidor.
  Future<ResultadoItens> paraLixeira(String fonte, List<String> ids);

  /// Caminho no disco para abrir o arquivo. Sem [baixa], um arquivo que só está
  /// na nuvem falha com [CodigoErro.soNaNuvem] em vez de ser baixado calado.
  Future<String> abre(String fonte, String id, {bool baixa = false});

  Stream<AvisoPasta> observa(String fonte);
}

abstract interface class Miniaturas {
  /// [lado] é o maior lado em pixels de verdade. Maior [prioridade] sai antes.
  PedidoMiniatura pede(String fonte, String id, {required int lado, int prioridade = 0});
}

abstract interface class Transferencias {
  /// Funciona sem conexão: o arquivo aparece na pasta na hora e sobe depois.
  Future<ItemArquivo> envia(String caminho, {String pasta = '', String? nome});
  Future<Transferencia> baixa(String item, {String? destino});

  Future<List<Transferencia>> lista();
  Stream<Transferencia> observa();

  Future<void> pausa(String id);
  Future<void> retoma(String id);
  Future<void> cancela(String id);
}

abstract interface class CacheArquivos {
  Future<UsoCache> uso();
  Future<void> defineLimite({int? arquivos, int? miniaturas});

  /// Deixa o arquivo sempre neste aparelho, baixando se preciso. Numa pasta,
  /// vale para tudo dentro dela, inclusive o que chegar depois; soltar a pasta
  /// não solta o que foi fixado à parte. Soltar só um item de uma pasta fixada
  /// dá [CodigoErro.recusado].
  Future<void> fixa(String item, bool fixado);

  /// Os itens sempre neste aparelho. Nas pastas, `tamanho` é o de tudo dentro.
  Future<List<ItemArquivo>> fixados();

  /// Solta o que não está fixado nem esperando envio.
  Future<void> limpa();
}

abstract interface class Sincronia {
  EstadoSincronia get agora;
  Stream<EstadoSincronia> observa();

  /// Tenta já, sem esperar o próximo horário.
  Future<void> tenta();

  /// Desligada, o app trabalha como se não houvesse rede.
  Future<void> ligaRede(bool ligada);

  Future<List<MudancaPendente>> pendentes();
  Future<List<Conflito>> conflitos();
  Future<void> resolve(String conflito, EscolhaConflito escolha);
}

abstract interface class Conta {
  Sessao? get sessao;
  Stream<Sessao?> observa();

  /// Quem atende neste endereço. Não precisa de conta. Falha com
  /// [CodigoErro.semConexao] se ninguém responde, [CodigoErro.naoSuportado] se
  /// quem responde não é um servidor destes e [CodigoErro.recusado] se o
  /// endereço não serve. Num servidor antigo, a versão vem vazia.
  Future<SituacaoServidor> situacao(String servidor);
  Future<Sessao> entra({required String servidor, required String usuario, required String senha, required String aparelho});

  /// Cria o dono em um servidor ainda vazio.
  Future<Sessao> cria({required String servidor, required String usuario, required String senha, required String aparelho});

  /// O que está neste aparelho continua nele.
  Future<void> sai();
}

/// A lixeira do servidor. Arquivos, notas, cadernos e tabelas numa lista só.
/// Precisa de conexão: sem ela, [lista] devolve a última que chegou.
abstract interface class Lixeira {
  /// Do apagado há menos tempo para o mais antigo. O servidor conta no máximo
  /// 500 de cada tipo; [esvazia] apaga também o que passar disso.
  Future<ConteudoLixeira> lista();

  /// Volta para onde estava. O que não deu certo vem em `falhas`, por id.
  /// Ao terminar, o que voltou já está neste aparelho e pode ser apagado de novo.
  Future<ResultadoLixeira> restaura(List<ItemLixeira> itens);

  /// Não dá para desfazer.
  Future<ResultadoLixeira> excluiDeVez(List<ItemLixeira> itens);
  Future<void> esvazia();

  /// Algo entrou ou saiu dela.
  Stream<void> observa();
}

/// Os aparelhos que entraram nesta conta.
abstract interface class Aparelhos {
  /// Este primeiro; depois, do usado há menos tempo para o mais antigo.
  Future<List<Aparelho>> lista();
  Future<Aparelho> renomeia(String id, String nome);

  /// Ele sai da conta e precisa da senha para voltar.
  Future<void> desconecta(String id);
}

/// Versões novas do app, guardadas no servidor.
abstract interface class Atualizacoes {
  /// Nulo quando este app já é o mais novo.
  Future<VersaoNova?> procura();

  /// Baixa e confere a assinatura do arquivo. O último valor é 1, e só então
  /// [instalador] existe. Cancelar a escuta interrompe; baixar de novo continua.
  Stream<double> baixa(VersaoNova versao);

  /// Caminho do instalador já baixado e conferido desta versão, ou nulo.
  Future<String?> instalador(VersaoNova versao);
}
