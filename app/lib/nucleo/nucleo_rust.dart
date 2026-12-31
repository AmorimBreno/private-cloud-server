import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart' show ExternalLibrary;
import 'package:path_provider/path_provider.dart';

import 'nucleo.dart';
import 'ponte/api.dart' as r;
import 'ponte/api/tipos.dart' as r;
import 'ponte/frb_generated.dart';

/// Abre o núcleo de verdade. [pasta] guarda banco, cache e miniaturas; sem ela,
/// a pasta de dados do app. [biblioteca] só interessa aos testes.
Future<Nucleo> abreNucleo({String? pasta, String? biblioteca}) async {
  if (!PonteNucleo.instance.initialized) {
    await PonteNucleo.init(externalLibrary: biblioteca == null ? null : ExternalLibrary.open(biblioteca));
  }
  final onde = pasta ?? (await getApplicationSupportDirectory()).path;
  final n = NucleoRust._(await _erros(() => r.Ponte.abre(pasta: onde)));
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

Fonte _fonte(r.Fonte f) => Fonte(
  id: f.id,
  tipo: TipoFonte.values[f.tipo.index],
  nome: f.nome,
  soLeitura: f.soLeitura,
  caminho: f.caminho,
);

ResultadoItens _varios(r.ResultadoItens v) => ResultadoItens(
  itens: v.itens.map(_item).toList(),
  falhas: {for (final f in v.falhas) f.id: _erro(f.erro)},
);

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
    return Espaco(usado: e.usado, livre: e.livre, total: e.total);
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
  Stream<AvisoPasta> observa(String fonte) => _n._avisos.stream
      .map((a) => a.pasta)
      .where((a) => a?.fonte == fonte)
      .map((a) => AvisoPasta(a!.fonte, a.pasta));
}

class _Miniaturas implements Miniaturas {
  _Miniaturas(this._n);
  final NucleoRust _n;
  int _conta = 0;

  @override
  PedidoMiniatura pede(String fonte, String id, {required int lado, int prioridade = 0}) {
    final n = _conta = (_conta + 1) & 0xffffffff;
    final c = Completer<Miniatura?>();
    _n._p.miniatura(n: n, fonte: fonte, id: id, lado: lado, prioridade: prioridade).then(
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

const _ainda = ErroNucleo(CodigoErro.naoSuportado, 'A conexão com o servidor ainda não está pronta.');

class _Transferencias implements Transferencias {
  _Transferencias(this._n);
  // ignore: unused_field
  final NucleoRust _n;
  @override
  Future<ItemArquivo> envia(String caminho, {String pasta = '', String? nome}) async => throw _ainda;
  @override
  Future<Transferencia> baixa(String item, {String? destino}) async => throw _ainda;
  @override
  Future<List<Transferencia>> lista() async => const [];
  @override
  Stream<Transferencia> observa() => const Stream.empty();
  @override
  Future<void> pausa(String id) async => throw _ainda;
  @override
  Future<void> retoma(String id) async => throw _ainda;
  @override
  Future<void> cancela(String id) async => throw _ainda;
}

class _Cache implements CacheArquivos {
  _Cache(this._n);
  // ignore: unused_field
  final NucleoRust _n;
  @override
  Future<UsoCache> uso() async =>
      const UsoCache(arquivos: 0, fixados: 0, limite: 0, miniaturas: 0, limiteMiniaturas: 0);
  @override
  Future<void> defineLimite({int? arquivos, int? miniaturas}) async => throw _ainda;
  @override
  Future<void> fixa(String item, bool fixado) async => throw _ainda;
  @override
  Future<void> limpa() async => throw _ainda;
}

class _Sincronia implements Sincronia {
  _Sincronia(this._n);
  // ignore: unused_field
  final NucleoRust _n;
  @override
  EstadoSincronia get agora => const EstadoSincronia();
  @override
  Stream<EstadoSincronia> observa() => const Stream.empty();
  @override
  Future<void> tenta() async {}
  @override
  Future<void> ligaRede(bool ligada) async {}
  @override
  Future<List<MudancaPendente>> pendentes() async => const [];
  @override
  Future<List<Conflito>> conflitos() async => const [];
  @override
  Future<void> resolve(String conflito, EscolhaConflito escolha) async => throw _ainda;
}

class _Conta implements Conta {
  _Conta(this._n);
  // ignore: unused_field
  final NucleoRust _n;
  @override
  Sessao? get sessao => null;
  @override
  Stream<Sessao?> observa() => const Stream.empty();
  @override
  Future<Sessao> entra({
    required String servidor,
    required String usuario,
    required String senha,
    required String aparelho,
  }) async => throw _ainda;
  @override
  Future<Sessao> cria({
    required String servidor,
    required String usuario,
    required String senha,
    required String aparelho,
  }) async => throw _ainda;
  @override
  Future<void> sai() async {}
}
