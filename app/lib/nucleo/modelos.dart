import 'dart:math';
import 'dart:typed_data';

/// O que deu errado, para a tela decidir o que fazer. O texto já vem pronto.
enum CodigoErro {
  semConexao,
  semConta,
  senhaErrada,
  naoEncontrado,
  jaExiste,
  nomeInvalido,
  foraDaRaiz,
  soLeitura,
  soNaNuvem,
  semEspaco,
  semPermissao,
  cancelado,
  naoSuportado,
  conflito,
  recusado,
  interno,
}

class ErroNucleo implements Exception {
  const ErroNucleo(this.codigo, this.mensagem);
  final CodigoErro codigo;

  /// Frase curta em português, pode ir para a tela.
  final String mensagem;
  @override
  String toString() => mensagem;
}

// ---- documentos

/// Coleções que vão para o servidor. Qualquer outro nome fica só neste aparelho.
abstract final class Colecoes {
  static const notas = 'notas';
  static const pastasDeNotas = 'pastas';
  static const tabelas = 'tabelas';
  static const obras = 'obras';
  static const eventos = 'eventos';
  static const ajustes = 'ajustes';
}

class Documento {
  const Documento({
    required this.colecao,
    required this.id,
    required this.corpo,
    required this.versao,
    required this.mudadoEm,
    this.pendente = false,
    this.conflitoDe,
  });
  final String colecao;
  final String id;
  final Map<String, Object?> corpo;

  /// Sobe a cada gravação neste aparelho.
  final int versao;
  final DateTime mudadoEm;

  /// Ainda não chegou ao servidor.
  final bool pendente;

  /// Este documento é a outra versão deste id, guardada depois de um conflito.
  final String? conflitoDe;
}

/// Uma parte de um lote: grava quando há corpo, apaga quando é nulo.
class MudancaDocumento {
  const MudancaDocumento.grava(this.colecao, this.id, Map<String, Object?> this.corpo);
  const MudancaDocumento.apaga(this.colecao, this.id) : corpo = null;
  final String colecao;
  final String id;
  final Map<String, Object?>? corpo;
}

class AvisoDocumentos {
  const AvisoDocumentos(this.colecao, this.ids, {this.deFora = false});
  final String colecao;

  /// Vazio quer dizer "releia a coleção inteira".
  final List<String> ids;

  /// Veio do servidor, e não desta tela.
  final bool deFora;
}

// ---- arquivos

enum TipoFonte { servidor, pastaLocal }

class Fonte {
  const Fonte({required this.id, required this.tipo, required this.nome, this.soLeitura = false, this.caminho});
  final String id;
  final TipoFonte tipo;
  final String nome;
  final bool soLeitura;

  /// Só na pasta local.
  final String? caminho;
}

enum TipoItem { pasta, imagem, video, audio, pdf, texto, planilha, apresentacao, compactado, outro }

/// Onde estão os bytes do arquivo.
enum EstadoLocal {
  /// Só no servidor ou só na nuvem de outro programa: abrir exige baixar.
  soNaNuvem,

  /// Guardado no cache; pode sair quando faltar espaço.
  noCache,

  /// Marcado para ficar sempre neste aparelho.
  fixado,

  /// Está inteiro neste aparelho (pasta local).
  local,

  /// Neste aparelho, esperando ir para o servidor.
  esperandoEnvio,
}

class ItemArquivo {
  const ItemArquivo({
    required this.fonte,
    required this.id,
    required this.pai,
    required this.nome,
    required this.tipo,
    this.tamanho = 0,
    required this.mudadoEm,
    this.estado = EstadoLocal.local,
    this.itens,
    this.mime,
    this.hash,
    this.largura,
    this.altura,
    this.pendente = false,
    this.previas = const [],
    this.estilo = const {},
  });
  final String fonte;

  /// Estável dentro da fonte. A raiz é o texto vazio.
  final String id;
  final String pai;
  final String nome;
  final TipoItem tipo;
  final int tamanho;
  final DateTime mudadoEm;
  final EstadoLocal estado;

  /// Quantos itens há dentro da pasta; nulo quando ainda não se sabe.
  final int? itens;
  final String? mime;
  final String? hash;
  final int? largura;
  final int? altura;

  /// Tem mudança que ainda não chegou ao servidor.
  final bool pendente;

  /// Até três arquivos de dentro da pasta que têm miniatura.
  final List<String> previas;

  /// Cor e figurinhas da pasta, como o servidor guarda (`folder_style`).
  final Map<String, Object?> estilo;

  bool get ehPasta => tipo == TipoItem.pasta;
}

enum CampoOrdem { nome, data, tamanho, tipo }

class Ordem {
  const Ordem({this.por = CampoOrdem.nome, this.crescente = true, this.pastasPrimeiro = true});
  final CampoOrdem por;
  final bool crescente;
  final bool pastasPrimeiro;
  @override
  bool operator ==(Object other) =>
      other is Ordem && other.por == por && other.crescente == crescente && other.pastasPrimeiro == pastasPrimeiro;
  @override
  int get hashCode => Object.hash(por, crescente, pastasPrimeiro);
}

class PaginaArquivos {
  const PaginaArquivos({required this.itens, required this.inicio, required this.total});
  final List<ItemArquivo> itens;
  final int inicio;

  /// Total da pasta inteira: dá para dar o tamanho certo à rolagem já na primeira página.
  final int total;
}

class Espaco {
  const Espaco({required this.usado, required this.livre, required this.total});

  /// No servidor, o que os arquivos somam; na pasta local, o que o disco tem ocupado.
  final int usado;
  final int livre;
  final int total;
}

/// O que uma ação em vários itens conseguiu fazer.
class ResultadoItens {
  const ResultadoItens({this.itens = const [], this.falhas = const {}});
  final List<ItemArquivo> itens;
  final Map<String, ErroNucleo> falhas;
}

class AvisoPasta {
  const AvisoPasta(this.fonte, this.pasta);
  final String fonte;

  /// Id da pasta que mudou.
  final String pasta;
}

// ---- miniaturas

class Miniatura {
  const Miniatura({required this.bytes, required this.largura, required this.altura});

  /// JPEG, ou PNG quando há transparência, já no tamanho pedido e em pé.
  final Uint8List bytes;
  final int largura;
  final int altura;
}

/// Uma miniatura pedida. Chame [cancela] quando ela sair da tela.
class PedidoMiniatura {
  PedidoMiniatura(this.pronta, this._cancela);

  /// Nulo quando o arquivo não tem miniatura ou o pedido foi cancelado.
  final Future<Miniatura?> pronta;
  final void Function() _cancela;
  void cancela() => _cancela();
}

// ---- envio e recebimento

enum SentidoTransferencia { envio, recebimento }

enum EstadoTransferencia { naFila, andando, pausada, esperandoRede, pronta, falhou, cancelada }

class Transferencia {
  const Transferencia({
    required this.id,
    required this.sentido,
    required this.nome,
    required this.item,
    required this.feito,
    required this.total,
    required this.estado,
    this.porSegundo = 0,
    this.erro,
  });
  final String id;
  final SentidoTransferencia sentido;
  final String nome;

  /// Id do arquivo na fonte do servidor.
  final String item;
  final int feito;
  final int total;
  final EstadoTransferencia estado;

  /// Bytes por segundo, média dos últimos instantes.
  final int porSegundo;
  final ErroNucleo? erro;

  double get parte => total <= 0 ? (estado == EstadoTransferencia.pronta ? 1 : 0) : feito / total;
}

// ---- cache, conta e sincronia

class UsoCache {
  const UsoCache({
    required this.arquivos,
    required this.fixados,
    required this.limite,
    required this.miniaturas,
    required this.limiteMiniaturas,
  });

  /// Bytes de arquivos que podem sair, de arquivos fixados e de miniaturas.
  final int arquivos;
  final int fixados;
  final int limite;
  final int miniaturas;
  final int limiteMiniaturas;
}

class Sessao {
  const Sessao({required this.servidor, required this.usuario, required this.aparelho});
  final String servidor;
  final String usuario;
  final String aparelho;
}

enum Conexao { semConta, desconectado, conectando, conectado }

class EstadoSincronia {
  const EstadoSincronia({
    this.conexao = Conexao.semConta,
    this.pendentes = 0,
    this.conflitos = 0,
    this.recusadas = 0,
    this.trabalhando = false,
    this.ultimaVez,
    this.erro,
  });
  final Conexao conexao;
  final int pendentes;
  final int conflitos;

  /// Mudanças que o servidor não aceitou. Nada se perde: continuam no aparelho.
  final int recusadas;
  final bool trabalhando;
  final DateTime? ultimaVez;
  final ErroNucleo? erro;
}

class MudancaPendente {
  const MudancaPendente({required this.id, required this.descricao, required this.em, required this.tentativas, this.erro});
  final String id;

  /// "Enviar Contrato.pdf", "Renomear pasta".
  final String descricao;
  final DateTime em;
  final int tentativas;
  final String? erro;
}

enum EscolhaConflito { minha, doServidor, ambas }

class Conflito {
  const Conflito({
    required this.id,
    required this.colecao,
    required this.alvo,
    required this.nome,
    required this.minha,
    required this.doServidor,
    required this.em,
    this.copia,
  });
  final String id;

  /// Coleção do documento, ou `arquivos`.
  final String colecao;
  final String alvo;
  final String nome;
  final Map<String, Object?> minha;
  final Map<String, Object?> doServidor;
  final DateTime em;

  /// Id do documento ou arquivo em que a outra versão foi guardada.
  final String? copia;
}

final _sorte = Random.secure();

/// Identificador novo, ordenado pelo tempo (UUID versão 7), aceito pelo servidor.
String novoId() {
  final b = Uint8List(16);
  final ms = DateTime.now().millisecondsSinceEpoch;
  for (var i = 0; i < 6; i++) {
    b[i] = (ms ~/ pow(2, 8 * (5 - i))) & 0xff;
  }
  for (var i = 6; i < 16; i++) {
    b[i] = _sorte.nextInt(256);
  }
  b[6] = b[6] & 0x0f | 0x70;
  b[8] = b[8] & 0x3f | 0x80;
  final h = [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}
