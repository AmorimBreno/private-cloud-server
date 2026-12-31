import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart' show ExternalLibrary;
import 'package:path_provider/path_provider.dart';

import 'nucleo.dart';
import 'ponte/api.dart' as r;
import 'ponte/api/tipos.dart' as r;
import 'ponte/frb_generated.dart';

/// A do instalador, dada ao compilar com `--dart-define=VERSAO=`; sem ela, a do
/// `pubspec.yaml` (há um teste que confere). O servidor a mostra em
/// Aparelhos e a compara para dizer se há versão nova.
const versaoDoApp = String.fromEnvironment('VERSAO', defaultValue: '0.1.0');

/// Abre o núcleo de verdade. [pasta] guarda banco, cache e miniaturas; sem ela,
/// a pasta de dados do app. [biblioteca] só interessa aos testes.
Future<Nucleo> abreNucleo({String? pasta, String? biblioteca, String versao = versaoDoApp}) async {
  if (!PonteNucleo.instance.initialized) {
    await PonteNucleo.init(externalLibrary: biblioteca == null ? null : ExternalLibrary.open(biblioteca));
  }
  final onde = pasta ?? (await getApplicationSupportDirectory()).path;
  final n = NucleoRust._(await _erros(() => r.Ponte.abre(pasta: onde, versao: versao)));
  await n._comeca();
  return n;
}

/// Erro da ponte vira [ErroNucleo], o único que as telas conhecem.
Future<T> _erros<T>(Future<T> Function() f) async {
  try {
    return await f();
  } on r.Erro catch (e) {
    throw _erro(e);
  }
}

ErroNucleo _erro(r.Erro e) => ErroNucleo(CodigoErro.values[e.codigo.index], e.mensagem);
DateTime _data(int ms) => DateTime.fromMillisecondsSinceEpoch(ms);
Map<String, Object?> _mapa(String? s) => s == null ? const {} : (jsonDecode(s) as Map).cast<String, Object?>();

class NucleoRust implements Nucleo {
  NucleoRust._(this._p);
  final r.Ponte _p;
  final _avisos = StreamController<r.AvisoPonte>.broadcast();
  StreamSubscription<r.AvisoPonte>? _escuta;

  @override
  late final documentos = _Documentos(this);
  @override
  late final arquivos = _Arquivos(this);
  @override
  late final miniaturas = _Miniaturas(this);
  @override
  late final transferencias = _Transferencias(this);
  @override
  late final cache = _Cache(this);
  @override
  late final sincronia = _Sincronia(this);
  @override
  late final conta = _Conta(this);
  @override
  late final lixeira = _Lixeira(this);
  @override
  late final aparelhos = _Aparelhos(this);
  @override
  late final atualizacoes = _Atualizacoes(this);

  Future<void> _comeca() async {
    _escuta = _p.escuta().listen(_avisos.add);
  }

  @override
  Future<void> fecha() async {
    // Fechar solta o canal do lado do Rust; só depois o cancelamento termina.
    await _erros(_p.fecha);
    unawaited(_escuta?.cancel());
    await _avisos.close();
  }
}

Documento _doc(r.Documento d) => Documento(
  colecao: d.colecao,
  id: d.id,
  corpo: _mapa(d.corpo),
  versao: d.versao,
  mudadoEm: _data(d.mudadoEm),
  pendente: d.pendente,
  conflitoDe: d.conflitoDe,
);

/// Muitos documentos são lidos em outra thread, para a tela não perder quadro.
Future<List<Documento>> _docs(List<r.Documento> l) {
  final total = l.fold(0, (s, d) => s + d.corpo.length);
  return total < 200000 ? Future.value(l.map(_doc).toList()) : Isolate.run(() => l.map(_doc).toList());
}

class _Documentos implements Documentos {
  _Documentos(this._n);
  final NucleoRust _n;

  @override
  Future<Documento?> le(String colecao, String id) async {
    final d = await _erros(() => _n._p.documento(colecao: colecao, id: id));
    return d == null ? null : _doc(d);
  }

  @override
  Future<List<Documento>> lista(String colecao, {int limite = 500, String? depoisDe}) async =>
      _docs(await _erros(() => _n._p.documentos(colecao: colecao, limite: limite, depoisDe: depoisDe)));

  @override
  Future<List<Documento>> busca(String texto, {List<String>? colecoes, int limite = 50}) async =>
      _docs(await _erros(() => _n._p.buscaDocumentos(texto: texto, colecoes: colecoes ?? const [], limite: limite)));

  @override
  Future<Documento> grava(String colecao, String id, Map<String, Object?> corpo) async =>
      _doc(await _erros(() => _n._p.gravaDocumento(colecao: colecao, id: id, corpo: jsonEncode(corpo))));

  @override
  Future<void> apaga(String colecao, String id) => _erros(() => _n._p.apagaDocumento(colecao: colecao, id: id));

  @override
  Future<void> lote(List<MudancaDocumento> mudancas) => _erros(
    () => _n._p.loteDocumentos(
      mudancas: [
        for (final m in mudancas)
          r.MudancaDocumento(colecao: m.colecao, id: m.id, corpo: m.corpo == null ? null : jsonEncode(m.corpo)),
      ],
    ),
  );

  @override
  Stream<AvisoDocumentos> observa([String? colecao]) => _n._avisos.stream
      .map((a) => a.documentos)
      .where((a) => a != null && (colecao == null || a.colecao == colecao))
      .map((a) => AvisoDocumentos(a!.colecao, a.ids, deFora: a.deFora));
}

ItemArquivo _item(r.ItemArquivo i) => ItemArquivo(
  fonte: i.fonte,
  id: i.id,
  pai: i.pai,
  nome: i.nome,
  tipo: TipoItem.values[i.tipo.index],
  tamanho: i.tamanho,
  mudadoEm: _data(i.mudadoEm),
  estado: EstadoLocal.values[i.estado.index],
  itens: i.itens,
  mime: i.mime,
  hash: i.hash,
  largura: i.largura,
  altura: i.altura,
  pendente: i.pendente,
  previas: i.previas,
  estilo: _mapa(i.estilo),
);

Fonte _fonte(r.Fonte f) =>
    Fonte(id: f.id, tipo: TipoFonte.values[f.tipo.index], nome: f.nome, soLeitura: f.soLeitura, caminho: f.caminho);

ResultadoItens _varios(r.ResultadoItens v) =>
    ResultadoItens(itens: v.itens.map(_item).toList(), falhas: {for (final f in v.falhas) f.id: _erro(f.erro)});

class _Arquivos implements Arquivos {
  _Arquivos(this._n);
  final NucleoRust _n;
  r.Ponte get _p => _n._p;

  @override
  Future<List<Fonte>> fontes() async => (await _p.fontes()).map(_fonte).toList();
  @override
  Future<Fonte> abrePasta(String caminho, {String? nome, bool soLeitura = false}) async =>
      _fonte(await _erros(() => _p.abrePasta(caminho: caminho, nome: nome, soLeitura: soLeitura)));
  @override
  Future<void> esqueceFonte(String fonte) => _erros(() => _p.esqueceFonte(fonte: fonte));

  @override
  Future<PaginaArquivos> lista(
    String fonte,
    String pasta, {
    Ordem ordem = const Ordem(),
    int inicio = 0,
    int limite = 200,
    Set<TipoItem> tipos = const {},
  }) async {
    final p = await _erros(
      () => _p.lista(
        fonte: fonte,
        pasta: pasta,
        ordem: r.Ordem(
          por: r.CampoOrdem.values[ordem.por.index],
          crescente: ordem.crescente,
          pastasPrimeiro: ordem.pastasPrimeiro,
        ),
        inicio: inicio,
        limite: limite,
        tipos: [for (final t in tipos) r.TipoItem.values[t.index]],
      ),
    );
    return PaginaArquivos(itens: p.itens.map(_item).toList(), inicio: p.inicio, total: p.total);
  }

  @override
  Future<void> renova(String fonte, String pasta) => _erros(() => _p.renova(fonte: fonte, pasta: pasta));
  @override
  Future<ItemArquivo> item(String fonte, String id) async => _item(await _erros(() => _p.item(fonte: fonte, id: id)));
  @override
  Future<List<ItemArquivo>> trilha(String fonte, String id) async =>
      (await _erros(() => _p.trilha(fonte: fonte, id: id))).map(_item).toList();
  @override
  Future<List<ItemArquivo>> busca(String fonte, String texto, {String em = '', int limite = 100}) async =>
      (await _erros(() => _p.buscaArquivos(fonte: fonte, texto: texto, em: em, limite: limite))).map(_item).toList();
  @override
  Future<Espaco> espaco(String fonte) async {
    final e = await _erros(() => _p.espaco(fonte: fonte));
    final x = e.resumo;
    return Espaco(
      usado: e.usado,
      livre: e.livre,
      total: e.total,
      resumo: x == null
          ? null
          : Resumo(
              arquivos: x.arquivos,
              bytesArquivos: x.bytesArquivos,
              notas: x.notas,
              bytesNotas: x.bytesNotas,
              obras: x.obras,
              bytesObras: x.bytesObras,
              mangas: x.mangas,
              animes: x.animes,
              filmes: x.filmes,
              series: x.series,
            ),
    );
  }

  @override
  Future<ItemArquivo> criaPasta(
    String fonte,
    String pai,
    String nome, {
    Map<String, Object?> estilo = const {},
  }) async => _item(
    await _erros(
      () => _p.criaPasta(fonte: fonte, pai: pai, nome: nome, estilo: estilo.isEmpty ? null : jsonEncode(estilo)),
    ),
  );
  @override
  Future<ItemArquivo> mudaEstilo(String fonte, String id, Map<String, Object?> estilo) async =>
      _item(await _erros(() => _p.mudaEstilo(fonte: fonte, id: id, estilo: jsonEncode(estilo))));
  @override
  Future<ItemArquivo> renomeia(String fonte, String id, String nome) async =>
      _item(await _erros(() => _p.renomeia(fonte: fonte, id: id, nome: nome)));
  @override
  Future<ResultadoItens> move(String fonte, List<String> ids, String paraPasta) async =>
      _varios(await _erros(() => _p.moveItens(fonte: fonte, ids: ids, para: paraPasta)));
  @override
  Future<ResultadoItens> copia(String fonte, List<String> ids, String paraPasta) async =>
      _varios(await _erros(() => _p.copiaItens(fonte: fonte, ids: ids, para: paraPasta)));
  @override
  Future<ResultadoItens> paraLixeira(String fonte, List<String> ids) async =>
      _varios(await _erros(() => _p.paraLixeira(fonte: fonte, ids: ids)));
  @override
  Future<String> abre(String fonte, String id, {bool baixa = false}) =>
      _erros(() => _p.abreArquivo(fonte: fonte, id: id, baixa: baixa));

  @override
  Stream<AvisoPasta> observa(String fonte) =>
      _n._avisos.stream.map((a) => a.pasta).where((a) => a?.fonte == fonte).map((a) => AvisoPasta(a!.fonte, a.pasta));
}

class _Miniaturas implements Miniaturas {
  _Miniaturas(this._n);
  final NucleoRust _n;
  int _conta = 0;

  @override
  PedidoMiniatura pede(String fonte, String id, {required int lado, int prioridade = 0}) {
    final n = _conta = (_conta + 1) & 0xffffffff;
    final c = Completer<Miniatura?>();
    _n._p
        .miniatura(n: n, fonte: fonte, id: id, lado: lado, prioridade: prioridade)
        .then(
          (m) {
            if (c.isCompleted) return;
            c.complete(m == null ? null : Miniatura(bytes: m.bytes, largura: m.largura, altura: m.altura));
          },
          // Miniatura é enfeite: falha vira "sem miniatura".
          onError: (Object _) {
            if (!c.isCompleted) c.complete(null);
          },
        );
    return PedidoMiniatura(c.future, () {
      if (c.isCompleted) return;
      _n._p.cancelaMiniatura(n: n);
      c.complete(null);
    });
  }
}

Transferencia _transf(r.Transferencia t) => Transferencia(
  id: t.id,
  sentido: SentidoTransferencia.values[t.sentido.index],
  nome: t.nome,
  item: t.item,
  feito: t.feito,
  total: t.total,
  estado: EstadoTransferencia.values[t.estado.index],
  porSegundo: t.porSegundo,
  erro: t.erro == null ? null : _erro(t.erro!),
);

class _Transferencias implements Transferencias {
  _Transferencias(this._n);
  final NucleoRust _n;
  r.Ponte get _p => _n._p;

  @override
  Future<ItemArquivo> envia(String caminho, {String pasta = '', String? nome}) async =>
      _item(await _erros(() => _p.envia(caminho: caminho, pasta: pasta, nome: nome)));
  @override
  Future<Transferencia> baixa(String item, {String? destino}) async =>
      _transf(await _erros(() => _p.baixa(item: item, destino: destino)));
  @override
  Future<List<Transferencia>> lista() async => (await _erros(_p.transferencias)).map(_transf).toList();
  @override
  Stream<Transferencia> observa() =>
      _n._avisos.stream.map((a) => a.transferencia).where((t) => t != null).map((t) => _transf(t!));
  @override
  Future<void> pausa(String id) => _erros(() => _p.pausa(id: id));
  @override
  Future<void> retoma(String id) => _erros(() => _p.retoma(id: id));
  @override
  Future<void> cancela(String id) => _erros(() => _p.cancela(id: id));
}

class _Cache implements CacheArquivos {
  _Cache(this._n);
  final NucleoRust _n;

  @override
  Future<UsoCache> uso() async {
    final u = await _erros(_n._p.usoCache);
    return UsoCache(
      // o Rust conta os fixados junto
      arquivos: u.arquivos - u.fixados,
      fixados: u.fixados,
      limite: u.limite,
      miniaturas: u.miniaturas,
      limiteMiniaturas: u.limiteMiniaturas,
    );
  }

  @override
  Future<void> defineLimite({int? arquivos, int? miniaturas}) =>
      _erros(() => _n._p.defineLimite(arquivos: arquivos, miniaturas: miniaturas));
  @override
  Future<void> fixa(String item, bool fixado) => _erros(() => _n._p.fixa(item: item, fixado: fixado));

  @override
  Future<List<ItemArquivo>> fixados() async => (await _erros(_n._p.fixados)).map(_item).toList();
  @override
  Future<void> limpa() => _erros(_n._p.limpaCache);
}

EstadoSincronia _estado(r.EstadoSincronia e) => EstadoSincronia(
  conexao: Conexao.values[e.conexao.index],
  pendentes: e.pendentes,
  conflitos: e.conflitos,
  recusadas: e.recusadas,
  trabalhando: e.trabalhando,
  ultimaVez: e.ultimaVez == null ? null : _data(e.ultimaVez!),
  erro: e.erro == null ? null : _erro(e.erro!),
);

class _Sincronia implements Sincronia {
  _Sincronia(this._n);
  final NucleoRust _n;

  @override
  EstadoSincronia get agora => _estado(_n._p.estado());
  @override
  Stream<EstadoSincronia> observa() =>
      _n._avisos.stream.map((a) => a.sincronia).where((e) => e != null).map((e) => _estado(e!));
  @override
  Future<void> tenta() => _erros(_n._p.tenta);
  @override
  Future<void> ligaRede(bool ligada) => _n._p.ligaRede(ligada: ligada);
  @override
  Future<List<MudancaPendente>> pendentes() async => [
    for (final m in await _erros(_n._p.pendentes))
      MudancaPendente(
        id: m.id,
        acao: AcaoPendente.values[m.acao.index],
        nome: m.nome,
        onde: m.onde,
        descricao: m.descricao,
        em: _data(m.em),
        tentativas: m.tentativas,
        erro: m.erro,
      ),
  ];
  @override
  Future<List<Conflito>> conflitos() async => [
    for (final c in await _erros(_n._p.conflitos))
      Conflito(
        id: c.id,
        colecao: c.colecao,
        alvo: c.alvo,
        nome: c.nome,
        minha: _mapa(c.minha),
        doServidor: _mapa(c.doServidor),
        em: _data(c.em),
        copia: c.copia,
        minhaEm: c.minhaEm == null ? null : _data(c.minhaEm!),
        doServidorEm: c.doServidorEm == null ? null : _data(c.doServidorEm!),
        aparelho: c.aparelho,
      ),
  ];
  @override
  Future<void> resolve(String conflito, EscolhaConflito escolha) =>
      _erros(() => _n._p.resolve(conflito: conflito, escolha: r.EscolhaConflito.values[escolha.index]));
}

Sessao _sessao(r.Sessao s) => Sessao(servidor: s.servidor, usuario: s.usuario, aparelho: s.aparelho);

class _Conta implements Conta {
  _Conta(this._n);
  final NucleoRust _n;

  @override
  Sessao? get sessao {
    final s = _n._p.sessao();
    return s == null ? null : _sessao(s);
  }

  @override
  Stream<Sessao?> observa() => _n._avisos.stream
      .map((a) => a.conta)
      .where((c) => c != null)
      .map((c) => c!.sessao == null ? null : _sessao(c.sessao!));

  @override
  Future<SituacaoServidor> situacao(String servidor) async {
    final s = await _erros(() => _n._p.situacao(servidor: servidor));
    return SituacaoServidor(endereco: s.endereco, nome: s.nome, versao: s.versao, temDono: s.temDono);
  }

  Future<Sessao> _entra(bool nova, String servidor, String usuario, String senha, String aparelho) async => _sessao(
    await _erros(() => _n._p.entra(nova: nova, servidor: servidor, usuario: usuario, senha: senha, aparelho: aparelho)),
  );
  @override
  Future<Sessao> entra({
    required String servidor,
    required String usuario,
    required String senha,
    required String aparelho,
  }) => _entra(false, servidor, usuario, senha, aparelho);
  @override
  Future<Sessao> cria({
    required String servidor,
    required String usuario,
    required String senha,
    required String aparelho,
  }) => _entra(true, servidor, usuario, senha, aparelho);
  @override
  Future<void> sai() => _erros(_n._p.sai);
}

ResultadoLixeira _lixo(r.ResultadoLixeira v) =>
    ResultadoLixeira(feitos: v.feitos, falhas: {for (final f in v.falhas) f.id: _erro(f.erro)});

class _Lixeira implements Lixeira {
  _Lixeira(this._n);
  final NucleoRust _n;

  List<r.AlvoLixeira> _alvos(List<ItemLixeira> itens) => [
    for (final i in itens) r.AlvoLixeira(id: i.id, tipo: r.TipoLixo.values[i.tipo.index]),
  ];

  @override
  Future<ConteudoLixeira> lista() async {
    final c = await _erros(_n._p.lixeira);
    return ConteudoLixeira(
      itens: [
        for (final i in c.itens)
          ItemLixeira(
            id: i.id,
            tipo: TipoLixo.values[i.tipo.index],
            nome: i.nome,
            item: TipoItem.values[i.item.index],
            tamanho: i.tamanho,
            apagadoEm: _data(i.apagadoEm),
            somaEm: _data(i.somaEm),
            onde: i.onde,
            hash: i.hash,
            estilo: _mapa(i.estilo),
          ),
      ],
      bytes: c.bytes,
      dias: c.dias,
      daRede: c.daRede,
    );
  }

  @override
  Future<ResultadoLixeira> restaura(List<ItemLixeira> itens) async =>
      _lixo(await _erros(() => _n._p.restauraLixo(itens: _alvos(itens))));
  @override
  Future<ResultadoLixeira> excluiDeVez(List<ItemLixeira> itens) async =>
      _lixo(await _erros(() => _n._p.excluiLixo(itens: _alvos(itens))));
  @override
  Future<void> esvazia() => _erros(_n._p.esvaziaLixeira);
  @override
  Stream<void> observa() => _n._avisos.stream.where((a) => a.lixeira).map((_) {});
}

Aparelho _aparelho(r.Aparelho a) => Aparelho(
  id: a.id,
  nome: a.nome,
  tipo: TipoAparelho.values[a.tipo.index],
  vistoEm: _data(a.vistoEm),
  este: a.este,
  versao: a.versao,
);

class _Aparelhos implements Aparelhos {
  _Aparelhos(this._n);
  final NucleoRust _n;

  @override
  Future<List<Aparelho>> lista() async => (await _erros(_n._p.aparelhos)).map(_aparelho).toList();
  @override
  Future<Aparelho> renomeia(String id, String nome) async =>
      _aparelho(await _erros(() => _n._p.renomeiaAparelho(id: id, nome: nome)));
  @override
  Future<void> desconecta(String id) => _erros(() => _n._p.desconectaAparelho(id: id));
}

class _Atualizacoes implements Atualizacoes {
  _Atualizacoes(this._n);
  final NucleoRust _n;

  @override
  Future<VersaoNova?> procura() async {
    final v = await _erros(_n._p.procuraVersao);
    return v == null
        ? null
        : VersaoNova(id: v.id, versao: v.versao, bytes: v.bytes, novidades: v.novidades, obrigatoria: v.obrigatoria);
  }

  @override
  Stream<double> baixa(VersaoNova versao) {
    StreamSubscription<r.AvisoPonte>? anda;
    var acabou = false;
    late final StreamController<double> c;
    c = StreamController<double>(
      onListen: () async {
        // O 1 só sai daqui, quando o instalador já está no lugar.
        anda = _n._avisos.stream.listen((a) {
          if (a.versao case final v? when v.id == versao.id && v.parte < 1 && !c.isClosed) c.add(v.parte);
        });
        try {
          await _erros(() => _n._p.baixaVersao(id: versao.id));
          acabou = true;
          if (!c.isClosed) c.add(1);
        } on ErroNucleo catch (e, pilha) {
          acabou = true;
          if (!c.isClosed) c.addError(e, pilha);
        }
        unawaited(anda?.cancel());
        unawaited(c.close());
      },
      onCancel: () {
        unawaited(anda?.cancel());
        if (!acabou) _n._p.paraVersao();
      },
    );
    return c.stream;
  }

  @override
  Future<String?> instalador(VersaoNova versao) => _erros(() => _n._p.instalador(id: versao.id));
}
