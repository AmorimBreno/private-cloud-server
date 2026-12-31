import 'dart:async';
import 'dart:convert';
import 'dart:math' show max;

import 'nucleo.dart';

/// Núcleo em memória para testar telas: mesma interface, sem disco nem rede.
///
/// Não usa `Timer`. Transferências andam quando o teste chama [anda] e a rede
/// cai com `sincronia.ligaRede(false)`.
class NucleoFalso implements Nucleo {
  NucleoFalso({bool conta = true, this.demora = Duration.zero}) {
    if (conta) {
      this.conta._muda(const Sessao(servidor: 'http://teste', usuario: 'teste', aparelho: 'Teste'));
    }
    _nos[Arquivos.servidor] = {};
  }

  /// Espera antes de cada resposta, para ver a tela carregando.
  Duration demora;

  /// Se definido, a próxima chamada falha com ele.
  ErroNucleo? proximoErro;

  /// Miniatura por id. Sem entrada, o arquivo não tem miniatura.
  final Map<String, Miniatura> miniaturasPorId = {};

  /// Pedidos de miniatura cancelados antes de ficarem prontos.
  final List<String> miniaturasCanceladas = [];

  /// Quando verdadeiro, miniaturas só saem com [soltaMiniaturas].
  bool seguraMiniaturas = false;
  final List<void Function()> _miniaturasPresas = [];
  void soltaMiniaturas() {
    for (final f in [..._miniaturasPresas]) {
      f();
    }
    _miniaturasPresas.clear();
  }

  final Map<String, Map<String, ItemArquivo>> _nos = {};
  final Map<String, Transferencia> _transferencias = {};
  bool rede = true;

  @override
  late final DocumentosFalsos documentos = DocumentosFalsos(this);
  @override
  late final ArquivosFalsos arquivos = ArquivosFalsos(this);
  @override
  late final MiniaturasFalsas miniaturas = MiniaturasFalsas(this);
  @override
  late final TransferenciasFalsas transferencias = TransferenciasFalsas(this);
  @override
  late final CacheFalso cache = CacheFalso(this);
  @override
  late final SincroniaFalsa sincronia = SincroniaFalsa(this);
  @override
  late final ContaFalsa conta = ContaFalsa(this);

  @override
  late final LixeiraFalsa lixeira = LixeiraFalsa(this);
  @override
  late final AparelhosFalsos aparelhos = AparelhosFalsos(this);
  @override
  late final AtualizacoesFalsas atualizacoes = AtualizacoesFalsas(this);

  @override
  Future<void> fecha() async {
    lixeira._avisos.close();
    documentos._avisos.close();
    arquivos._avisos.close();
    transferencias._avisos.close();
    sincronia._avisos.close();
    conta._avisos.close();
  }

  Future<T> _responde<T>(T Function() f) async {
    if (demora > Duration.zero) await Future<void>.delayed(demora);
    final e = proximoErro;
    if (e != null) {
      proximoErro = null;
      throw e;
    }
    return f();
  }

  /// Põe arquivos e pastas prontos em uma fonte.
  void semeia(Iterable<ItemArquivo> itens) {
    for (final i in itens) {
      (_nos[i.fonte] ??= {})[i.id] = i;
    }
  }

  /// Põe transferências prontas, da primeira a subir para a última.
  void semeiaTransferencias(Iterable<Transferencia> lista) {
    for (final t in lista) {
      _transferencias[t.id] = t;
    }
  }

  /// Leva a transferência até [parte] (0 a 1); em 1 ela termina.
  void anda(String id, double parte, {int porSegundo = 0}) {
    final t = _transferencias[id]!;
    transferencias._poe(
      _copiaT(
        t,
        feito: (t.total * parte).round(),
        porSegundo: parte >= 1 ? 0 : porSegundo,
        estado: parte >= 1 ? EstadoTransferencia.pronta : EstadoTransferencia.andando,
      ),
    );
    if (parte >= 1) {
      final n = _nos[Arquivos.servidor]![t.item];
      if (n != null) _nos[Arquivos.servidor]![t.item] = _copiaI(n, estado: EstadoLocal.noCache, pendente: false);
      if (n != null) arquivos._avisos.add(AvisoPasta(Arquivos.servidor, n.pai));
      sincronia._avisa();
    }
  }
}

ItemArquivo _copiaI(
  ItemArquivo i, {
  String? id,
  String? pai,
  String? nome,
  EstadoLocal? estado,
  bool? pendente,
  int? itens,
  Map<String, Object?>? estilo,
}) => ItemArquivo(
  fonte: i.fonte,
  id: id ?? i.id,
  pai: pai ?? i.pai,
  nome: nome ?? i.nome,
  tipo: i.tipo,
  tamanho: i.tamanho,
  mudadoEm: i.mudadoEm,
  estado: estado ?? i.estado,
  itens: itens ?? i.itens,
  mime: i.mime,
  hash: i.hash,
  largura: i.largura,
  altura: i.altura,
  pendente: pendente ?? i.pendente,
  previas: i.previas,
  estilo: estilo ?? i.estilo,
);

Transferencia _copiaT(Transferencia t, {int? feito, int porSegundo = 0, required EstadoTransferencia estado}) => Transferencia(
  id: t.id,
  sentido: t.sentido,
  nome: t.nome,
  item: t.item,
  feito: feito ?? t.feito,
  total: t.total,
  estado: estado,
  porSegundo: porSegundo,
);

const _comAcento = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
const _semAcento = 'aaaaaeeeeiiiiooooouuuucn';
String _plano(String s) {
  final b = StringBuffer();
  for (final c in s.toLowerCase().split('')) {
    final i = _comAcento.indexOf(c);
    b.write(i < 0 ? c : _semAcento[i]);
  }
  return b.toString();
}

/// "Foto 2" antes de "Foto 10", "Água" junto do A.
int comparaNomes(String a, String b) {
  final parte = RegExp(r'\d+|\D+');
  final x = parte.allMatches(_plano(a)).map((m) => m[0]!).toList();
  final y = parte.allMatches(_plano(b)).map((m) => m[0]!).toList();
  for (var i = 0; i < x.length && i < y.length; i++) {
    final m = BigInt.tryParse(x[i]), n = BigInt.tryParse(y[i]);
    final c = m != null && n != null ? m.compareTo(n) : x[i].compareTo(y[i]);
    if (c != 0) return c;
  }
  return x.length != y.length ? x.length - y.length : a.compareTo(b);
}

class DocumentosFalsos implements Documentos {
  DocumentosFalsos(this._n);
  final NucleoFalso _n;
  final _avisos = StreamController<AvisoDocumentos>.broadcast();
  final Map<String, Map<String, Documento>> _docs = {};
  int _relogio = 0;

  Documento _poe(String colecao, String id, Map<String, Object?> corpo) {
    final m = _docs[colecao] ??= {};
    final copia = (jsonDecode(jsonEncode(corpo)) as Map).cast<String, Object?>();
    return m[id] = Documento(
      colecao: colecao,
      id: id,
      corpo: copia,
      versao: (m[id]?.versao ?? 0) + 1,
      mudadoEm: DateTime.fromMillisecondsSinceEpoch(1798675200000 + _relogio++),
      pendente: !_n.rede,
    );
  }

  @override
  Future<Documento?> le(String colecao, String id) => _n._responde(() => _docs[colecao]?[id]);

  @override
  Future<List<Documento>> lista(String colecao, {int limite = 500, String? depoisDe}) => _n._responde(() {
    final l = [...?_docs[colecao]?.values]..sort((a, b) => b.mudadoEm.compareTo(a.mudadoEm));
    final i = depoisDe == null ? 0 : l.indexWhere((d) => d.id == depoisDe) + 1;
    return l.skip(i).take(limite).toList();
  });

  @override
  Future<List<Documento>> busca(String texto, {List<String>? colecoes, int limite = 50}) => _n._responde(() {
    final q = _plano(texto.trim()).split(RegExp(r'\s+'));
    return [
      for (final c in _docs.entries)
        if (colecoes == null || colecoes.contains(c.key))
          for (final d in c.value.values)
            if (q.every((p) => RegExp('(^|[^a-z0-9])${RegExp.escape(p)}').hasMatch(_plano(jsonEncode(d.corpo))))) d,
    ].take(limite).toList();
  });

  @override
  Future<Documento> grava(String colecao, String id, Map<String, Object?> corpo) => _n._responde(() {
    final d = _poe(colecao, id, corpo);
    _avisos.add(AvisoDocumentos(colecao, [id]));
    _n.sincronia._avisa();
    return d;
  });

  @override
  Future<void> apaga(String colecao, String id) => _n._responde(() {
    if (_docs[colecao]?.remove(id) != null) _avisos.add(AvisoDocumentos(colecao, [id]));
    _n.lixeira._volta(id);
  });

  @override
  Future<void> lote(List<MudancaDocumento> mudancas) => _n._responde(() {
    final por = <String, List<String>>{};
    for (final m in mudancas) {
      m.corpo == null ? _docs[m.colecao]?.remove(m.id) : _poe(m.colecao, m.id, m.corpo!);
      (por[m.colecao] ??= []).add(m.id);
    }
    por.forEach((c, ids) => _avisos.add(AvisoDocumentos(c, ids)));
  });

  @override
  Stream<AvisoDocumentos> observa([String? colecao]) =>
      _avisos.stream.where((a) => colecao == null || a.colecao == colecao);
}

class ArquivosFalsos implements Arquivos {
  ArquivosFalsos(this._n);
  final NucleoFalso _n;
  final _avisos = StreamController<AvisoPasta>.broadcast();
  final List<Fonte> _fontes = [const Fonte(id: Arquivos.servidor, tipo: TipoFonte.servidor, nome: 'Meu drive')];

  Map<String, ItemArquivo> _f(String fonte) =>
      _n._nos[fonte] ?? (throw const ErroNucleo(CodigoErro.naoEncontrado, 'Esta pasta não está mais aqui.'));
  ItemArquivo _i(String fonte, String id) =>
      _f(fonte)[id] ?? (throw const ErroNucleo(CodigoErro.naoEncontrado, 'Este item não está mais aqui.'));
  void _escreve(String fonte) {
    if (_fontes.any((f) => f.id == fonte && f.soLeitura)) {
      throw const ErroNucleo(CodigoErro.soLeitura, 'Esta pasta está aberta só para leitura.');
    }
  }

  ItemArquivo _vivo(ItemArquivo i) =>
      i.ehPasta ? _copiaI(i, itens: _f(i.fonte).values.where((x) => x.pai == i.id).length) : i;
  void _avisa(String fonte, String pasta) => _avisos.add(AvisoPasta(fonte, pasta));

  /// O que se semeia com a tela aberta só aparece com o aviso da pasta.
  void avisa(String pasta) => _avisa(Arquivos.servidor, pasta);
  void _livre(String fonte, String pai, String nome, [String? menos]) {
    if (nome.trim().isEmpty || nome.contains('/')) {
      throw const ErroNucleo(CodigoErro.nomeInvalido, 'Este nome não pode ser usado.');
    }
    if (_f(fonte).values.any((x) => x.pai == pai && x.id != menos && _plano(x.nome) == _plano(nome))) {
      throw ErroNucleo(CodigoErro.jaExiste, 'Já existe um item chamado "$nome" aqui.');
    }
  }

  @override
  Future<List<Fonte>> fontes() => _n._responde(() => List.of(_fontes));

  @override
  Future<Fonte> abrePasta(String caminho, {String? nome, bool soLeitura = false}) => _n._responde(() {
    final f = Fonte(
      id: 'local:$caminho',
      tipo: TipoFonte.pastaLocal,
      nome: nome ?? caminho.split(RegExp(r'[/\\]')).last,
      soLeitura: soLeitura,
      caminho: caminho,
    );
    _fontes
      ..removeWhere((x) => x.id == f.id)
      ..add(f);
    _n._nos[f.id] ??= {};
    return f;
  });

  @override
  Future<void> esqueceFonte(String fonte) => _n._responde(() => _fontes.removeWhere((f) => f.id == fonte));

  int Function(ItemArquivo, ItemArquivo) _ordem(Ordem o) => (a, b) {
    if (o.pastasPrimeiro && a.ehPasta != b.ehPasta) return a.ehPasta ? -1 : 1;
    final c = switch (o.por) {
      CampoOrdem.nome => 0,
      CampoOrdem.data => a.mudadoEm.compareTo(b.mudadoEm),
      CampoOrdem.tamanho => a.tamanho.compareTo(b.tamanho),
      CampoOrdem.tipo => a.tipo.index.compareTo(b.tipo.index),
    };
    return (c != 0 ? c : comparaNomes(a.nome, b.nome)) * (o.crescente ? 1 : -1);
  };

  @override
  Future<PaginaArquivos> lista(
    String fonte,
    String pasta, {
    Ordem ordem = const Ordem(),
    int inicio = 0,
    int limite = 200,
    Set<TipoItem> tipos = const {},
  }) => _n._responde(() {
    final l = _f(fonte).values.where((i) => i.pai == pasta && (tipos.isEmpty || tipos.contains(i.tipo))).toList()
      ..sort(_ordem(ordem));
    return PaginaArquivos(itens: l.skip(inicio).take(limite).map(_vivo).toList(), inicio: inicio, total: l.length);
  });

  @override
  Future<void> renova(String fonte, String pasta) => _n._responde(() => _avisa(fonte, pasta));

  @override
  Future<ItemArquivo> item(String fonte, String id) => _n._responde(() => _vivo(_i(fonte, id)));

  @override
  Future<List<ItemArquivo>> trilha(String fonte, String id) => _n._responde(() {
    final r = <ItemArquivo>[];
    for (var x = id; x.isNotEmpty; x = r.first.pai) {
      r.insert(0, _vivo(_i(fonte, x)));
    }
    return r;
  });

  @override
  Future<List<ItemArquivo>> busca(String fonte, String texto, {String em = '', int limite = 100}) => _n._responde(() {
    final q = _plano(texto.trim());
    bool dentro(ItemArquivo i) {
      for (var p = i.pai; ; p = _i(fonte, p).pai) {
        if (p == em) return true;
        if (p.isEmpty) return false;
      }
    }

    return (_f(fonte).values.where((i) => _plano(i.nome).contains(q) && dentro(i)).toList()
          ..sort((a, b) => comparaNomes(a.nome, b.nome)))
        .take(limite)
        .toList();
  });

  @override
  Future<Espaco> espaco(String fonte) => _n._responde(() {
    final usado = _f(fonte).values.fold(0, (s, i) => s + i.tamanho);
    const total = 500 * 1000 * 1000 * 1000;
    int obras(String tipo) => _n.documentos._docs[Colecoes.obras]?.values.where((d) => d.corpo['tipo'] == tipo).length ?? 0;
    return Espaco(
      usado: usado,
      livre: total - usado,
      total: total,
      resumo: fonte != Arquivos.servidor
          ? null
          : Resumo(
              arquivos: _f(fonte).values.where((i) => !i.ehPasta).length,
              bytesArquivos: usado,
              notas: _n.documentos._docs[Colecoes.notas]?.length ?? 0,
              obras: _n.documentos._docs[Colecoes.obras]?.length ?? 0,
              mangas: obras('manga'),
              animes: obras('anime'),
              filmes: obras('filme'),
              series: obras('serie'),
            ),
    );
  });

  @override
  Future<ItemArquivo> criaPasta(String fonte, String pai, String nome, {Map<String, Object?> estilo = const {}}) =>
      _n._responde(() {
        _escreve(fonte);
        _livre(fonte, pai, nome);
        final i = ItemArquivo(
          fonte: fonte,
          id: novoId(),
          pai: pai,
          nome: nome.trim(),
          tipo: TipoItem.pasta,
          mudadoEm: DateTime.now(),
          itens: 0,
          pendente: !_n.rede,
          estilo: estilo,
        );
        _f(fonte)[i.id] = i;
        _n.sincronia._anota(AcaoPendente.cria, i);
        _avisa(fonte, pai);
        return i;
      });

  @override
  Future<ItemArquivo> mudaEstilo(String fonte, String id, Map<String, Object?> estilo) => _n._responde(() {
    final i = _f(fonte)[id] = _copiaI(_i(fonte, id), estilo: estilo);
    _avisa(fonte, i.pai);
    return i;
  });

  @override
  Future<ItemArquivo> renomeia(String fonte, String id, String nome) => _n._responde(() {
    _escreve(fonte);
    final i = _i(fonte, id);
    _livre(fonte, i.pai, nome, id);
    final novo = _f(fonte)[id] = _copiaI(i, nome: nome.trim(), pendente: !_n.rede);
    _n.sincronia._anota(AcaoPendente.renomeia, novo);
    _avisa(fonte, i.pai);
    return novo;
  });

  ResultadoItens _varios(List<String> ids, ItemArquivo Function(String) f) {
    final itens = <ItemArquivo>[], falhas = <String, ErroNucleo>{};
    for (final id in ids) {
      try {
        itens.add(f(id));
      } on ErroNucleo catch (e) {
        falhas[id] = e;
      }
    }
    return ResultadoItens(itens: itens, falhas: falhas);
  }

  @override
  Future<ResultadoItens> move(String fonte, List<String> ids, String paraPasta) => _n._responde(() {
    _escreve(fonte);
    final r = _varios(ids, (id) {
      final i = _i(fonte, id);
      for (var p = paraPasta; p.isNotEmpty; p = _i(fonte, p).pai) {
        if (p == id) throw const ErroNucleo(CodigoErro.recusado, 'Uma pasta não pode ir para dentro dela mesma.');
      }
      _livre(fonte, paraPasta, i.nome, id);
      _avisa(fonte, i.pai);
      final novo = _f(fonte)[id] = _copiaI(i, pai: paraPasta, pendente: !_n.rede);
      _n.sincronia._anota(AcaoPendente.move, novo);
      return novo;
    });
    _avisa(fonte, paraPasta);
    return r;
  });

  @override
  Future<ResultadoItens> copia(String fonte, List<String> ids, String paraPasta) => _n._responde(() {
    _escreve(fonte);
    ItemArquivo uma(ItemArquivo i, String pai) {
      var nome = i.nome;
      final ponto = i.ehPasta ? -1 : nome.lastIndexOf('.');
      for (var k = 2; _f(fonte).values.any((x) => x.pai == pai && _plano(x.nome) == _plano(nome)); k++) {
        nome = ponto > 0 ? '${i.nome.substring(0, ponto)} ($k)${i.nome.substring(ponto)}' : '${i.nome} ($k)';
      }
      final n = _copiaI(i, id: novoId(), pai: pai, nome: nome);
      final filhos = _f(fonte).values.where((x) => x.pai == i.id).toList();
      _f(fonte)[n.id] = n;
      for (final f in filhos) {
        uma(f, n.id);
      }
      return n;
    }

    final r = _varios(ids, (id) => uma(_i(fonte, id), paraPasta));
    _avisa(fonte, paraPasta);
    return r;
  });

  @override
  Future<ResultadoItens> paraLixeira(String fonte, List<String> ids) => _n._responde(() {
    _escreve(fonte);
    return _varios(ids, (id) {
      final i = _i(fonte, id);
      void tira(String x) {
        for (final f in _f(fonte).values.where((f) => f.pai == x).toList()) {
          tira(f.id);
        }
        _f(fonte).remove(x);
      }

      tira(id);
      _n.sincronia._anota(AcaoPendente.apaga, i);
      _avisa(fonte, i.pai);
      _n.lixeira._volta(id);
      return i;
    });
  });

  @override
  Future<String> abre(String fonte, String id, {bool baixa = false}) => _n._responde(() {
    final i = _i(fonte, id);
    if (i.estado == EstadoLocal.soNaNuvem) {
      if (!baixa) throw const ErroNucleo(CodigoErro.soNaNuvem, 'Este arquivo ainda não está neste aparelho.');
      if (!_n.rede) throw const ErroNucleo(CodigoErro.semConexao, 'Sem conexão com o servidor.');
      _f(fonte)[id] = _copiaI(i, estado: EstadoLocal.noCache);
      _avisa(fonte, i.pai);
    }
    return '/falso/$id/${i.nome}';
  });

  @override
  Stream<AvisoPasta> observa(String fonte) => _avisos.stream.where((a) => a.fonte == fonte);
}

class MiniaturasFalsas implements Miniaturas {
  MiniaturasFalsas(this._n);
  final NucleoFalso _n;

  @override
  PedidoMiniatura pede(String fonte, String id, {required int lado, int prioridade = 0}) {
    final c = Completer<Miniatura?>();
    void entrega() {
      if (!c.isCompleted) c.complete(_n.miniaturasPorId[id]);
    }

    _n.seguraMiniaturas ? _n._miniaturasPresas.add(entrega) : scheduleMicrotask(entrega);
    return PedidoMiniatura(c.future, () {
      if (c.isCompleted) return;
      _n.miniaturasCanceladas.add(id);
      c.complete(null);
    });
  }
}

class TransferenciasFalsas implements Transferencias {
  TransferenciasFalsas(this._n);
  final NucleoFalso _n;
  final _avisos = StreamController<Transferencia>.broadcast();

  void _poe(Transferencia t) {
    _n._transferencias[t.id] = t;
    _avisos.add(t);
  }

  Transferencia _t(String id) =>
      _n._transferencias[id] ?? (throw const ErroNucleo(CodigoErro.naoEncontrado, 'Este envio não existe mais.'));

  @override
  Future<ItemArquivo> envia(String caminho, {String pasta = '', String? nome}) => _n._responde(() {
    final n = nome ?? caminho.split(RegExp(r'[/\\]')).last;
    final i = ItemArquivo(
      fonte: Arquivos.servidor,
      id: novoId(),
      pai: pasta,
      nome: n,
      tipo: TipoItem.outro,
      tamanho: 1000000,
      mudadoEm: DateTime.now(),
      estado: EstadoLocal.esperandoEnvio,
      pendente: true,
    );
    _n._nos[Arquivos.servidor]![i.id] = i;
    _n.arquivos._avisa(Arquivos.servidor, pasta);
    _poe(
      Transferencia(
        id: 'envio-${i.id}',
        sentido: SentidoTransferencia.envio,
        nome: n,
        item: i.id,
        feito: 0,
        total: i.tamanho,
        estado: _n.rede ? EstadoTransferencia.naFila : EstadoTransferencia.esperandoRede,
      ),
    );
    _n.sincronia._avisa();
    return i;
  });

  @override
  Future<Transferencia> baixa(String item, {String? destino}) => _n._responde(() {
    final i = _n.arquivos._i(Arquivos.servidor, item);
    final t = Transferencia(
      id: 'recebimento-$item',
      sentido: SentidoTransferencia.recebimento,
      nome: i.nome,
      item: item,
      feito: 0,
      total: i.tamanho,
      estado: _n.rede ? EstadoTransferencia.naFila : EstadoTransferencia.esperandoRede,
    );
    _poe(t);
    return t;
  });

  @override
  Future<List<Transferencia>> lista() => _n._responde(() {
    // Como o núcleo: prontas por último, as mais novas primeiro.
    final l = _n._transferencias.values.toList().reversed;
    bool pronta(Transferencia t) => t.estado == EstadoTransferencia.pronta;
    return [...l.where((t) => !pronta(t)), ...l.where(pronta)];
  });
  @override
  Stream<Transferencia> observa() => _avisos.stream;
  @override
  Future<void> pausa(String id) => _n._responde(() => _poe(_copiaT(_t(id), estado: EstadoTransferencia.pausada)));
  @override
  Future<void> retoma(String id) => _n._responde(
    () => _poe(_copiaT(_t(id), estado: _n.rede ? EstadoTransferencia.naFila : EstadoTransferencia.esperandoRede)),
  );
  @override
  Future<void> cancela(String id) => _n._responde(() {
    final t = _t(id);
    _poe(_copiaT(t, estado: EstadoTransferencia.cancelada));
    _n._transferencias.remove(id);
    if (t.sentido == SentidoTransferencia.envio) {
      final i = _n._nos[Arquivos.servidor]!.remove(t.item);
      if (i != null) _n.arquivos._avisa(Arquivos.servidor, i.pai);
    }
  });
}

class CacheFalso implements CacheArquivos {
  CacheFalso(this._n);
  final NucleoFalso _n;
  int _limite = 5 * 1024 * 1024 * 1024, _limiteMini = 500 * 1024 * 1024;

  /// Pastas fixadas e bytes que não estão entre os arquivos, para a mostra.
  final List<ItemArquivo> semeados = [];
  int vistos = 0, miniaturas = 0;
  final _soltos = <String, ItemArquivo>{};

  Iterable<ItemArquivo> _com(EstadoLocal e) => _n._nos[Arquivos.servidor]!.values.where((i) => i.estado == e);

  @override
  Future<UsoCache> uso() => _n._responde(
    () => UsoCache(
      arquivos: _com(EstadoLocal.noCache).fold(vistos, (s, i) => s + i.tamanho),
      fixados: semeados.followedBy(_com(EstadoLocal.fixado)).fold(0, (s, i) => s + i.tamanho),
      limite: _limite,
      miniaturas: miniaturas,
      limiteMiniaturas: _limiteMini,
    ),
  );
  @override
  Future<void> defineLimite({int? arquivos, int? miniaturas}) => _n._responde(() {
    _limite = arquivos ?? _limite;
    _limiteMini = miniaturas ?? _limiteMini;
  });
  @override
  Future<List<ItemArquivo>> fixados() => _n._responde(() => [...semeados, ..._com(EstadoLocal.fixado)]);
  @override
  Future<void> fixa(String item, bool fixado) => _n._responde(() {
    final p = _soltos[item] ?? semeados.where((i) => i.id == item).firstOrNull;
    if (p != null) {
      semeados.removeWhere((i) => i.id == item);
      if (fixado) semeados.add(p);
      if (_soltos.containsKey(item) == fixado) vistos = max(0, vistos + (fixado ? -p.tamanho : p.tamanho));
      fixado ? _soltos.remove(item) : _soltos[item] = p;
      return;
    }
    final i = _n.arquivos._i(Arquivos.servidor, item);
    _n._nos[Arquivos.servidor]![item] = _copiaI(i, estado: fixado ? EstadoLocal.fixado : EstadoLocal.noCache);
    _n.arquivos._avisa(Arquivos.servidor, i.pai);
  });
  @override
  Future<void> limpa() => _n._responde(() {
    vistos = 0;
    for (final i in _com(EstadoLocal.noCache).toList()) {
      _n._nos[Arquivos.servidor]![i.id] = _copiaI(i, estado: EstadoLocal.soNaNuvem);
    }
  });
}

class SincroniaFalsa implements Sincronia {
  SincroniaFalsa(this._n);
  final NucleoFalso _n;
  final _avisos = StreamController<EstadoSincronia>.broadcast();

  /// Conflitos que a tela deve mostrar.
  final List<Conflito> semeados = [];
  final List<(String, EscolhaConflito)> resolvidos = [];

  /// Mudanças guardadas além das que os itens e documentos já contam.
  final List<MudancaPendente> guardadas = [];

  /// Quando verdadeiro, a volta da rede não esvazia a fila: cada [sai] manda
  /// uma.
  bool passoAPasso = false;

  /// A hora da última conversa, para a queda.
  DateTime? quando;
  int tentativas = 0;
  DateTime? _ultimaVez;
  final _acoes = <String, AcaoPendente>{};

  void _anota(AcaoPendente a, ItemArquivo i) {
    if (_n.rede || i.fonte != Arquivos.servidor) return;
    if (a == AcaoPendente.apaga) {
      guardadas.add(
        MudancaPendente(
          id: 'apaga-${i.id}',
          descricao: 'Apagar ${i.nome}',
          em: DateTime.now(),
          tentativas: 0,
          acao: a,
          nome: i.nome,
          onde: 'Lixeira',
        ),
      );
    } else if (_acoes[i.id] != AcaoPendente.cria) {
      _acoes[i.id] = a;
    }
    _avisa();
  }

  /// Manda a primeira da fila.
  void sai() {
    if (guardadas.isNotEmpty) {
      guardadas.removeAt(0);
    } else if (_itens.firstOrNull case final i?) {
      _n._nos[Arquivos.servidor]![i.id] = _copiaI(
        i,
        pendente: false,
        estado: i.estado == EstadoLocal.esperandoEnvio ? EstadoLocal.noCache : null,
      );
      _acoes.remove(i.id);
      _n.arquivos._avisa(Arquivos.servidor, i.pai);
    }
    _avisa();
  }

  Iterable<Documento> get _docs =>
      _n.documentos._docs.values.expand((m) => m.values).where((d) => d.pendente && d.colecao != Colecoes.ajustes);
  Iterable<ItemArquivo> get _itens => _n._nos[Arquivos.servidor]!.values.where((i) => i.pendente);

  void _avisa() => _avisos.add(agora);

  @override
  EstadoSincronia get agora => EstadoSincronia(
    conexao: _n.conta.sessao == null
        ? Conexao.semConta
        : _n.rede
        ? Conexao.conectado
        : Conexao.desconectado,
    pendentes: guardadas.length + _docs.length + _itens.length,
    trabalhando: passoAPasso && _n.rede && guardadas.length + _docs.length + _itens.length > 0,
    ultimaVez: _ultimaVez,
    conflitos: semeados.length,
  );
  @override
  Stream<EstadoSincronia> observa() => _avisos.stream;

  @override
  Future<void> tenta() => _n._responde(() {
    tentativas++;
    if (!_n.rede) return;
    if (passoAPasso) return _avisa();
    guardadas.clear();
    _acoes.clear();
    for (final m in _n.documentos._docs.values) {
      m.updateAll(
        (_, d) => Documento(colecao: d.colecao, id: d.id, corpo: d.corpo, versao: d.versao, mudadoEm: d.mudadoEm),
      );
    }
    final nos = _n._nos[Arquivos.servidor]!;
    final pastas = {for (final i in _itens) if (i.estado != EstadoLocal.esperandoEnvio) i.pai};
    nos.updateAll((_, i) => i.estado == EstadoLocal.esperandoEnvio ? i : _copiaI(i, pendente: false));
    for (final p in pastas) {
      _n.arquivos._avisa(Arquivos.servidor, p);
    }
    _avisa();
  });

  @override
  Future<void> ligaRede(bool ligada) async {
    if (!ligada && _n.rede) _ultimaVez = quando ?? DateTime.now();
    _n.rede = ligada;
    _avisa();
    if (ligada) await tenta();
  }

  @override
  Future<List<MudancaPendente>> pendentes() => _n._responde(
    () => [
      ...guardadas,
      for (final d in _docs)
        MudancaPendente(
          id: d.id,
          descricao: 'Gravar ${d.colecao}',
          em: d.mudadoEm,
          tentativas: 0,
          nome: '${d.corpo['titulo'] ?? d.corpo['nome'] ?? ''}',
        ),
      for (final i in _itens)
        MudancaPendente(
          id: i.id,
          descricao: 'Enviar ${i.nome}',
          em: i.mudadoEm,
          tentativas: 0,
          acao: _acoes[i.id] ?? AcaoPendente.envia,
          nome: i.nome,
          onde: _n._nos[Arquivos.servidor]![i.pai]?.nome ?? 'Início',
        ),
    ],
  );
  @override
  Future<List<Conflito>> conflitos() => _n._responde(() => List.of(semeados));
  @override
  Future<void> resolve(String conflito, EscolhaConflito escolha) => _n._responde(() {
    semeados.removeWhere((c) => c.id == conflito);
    resolvidos.add((conflito, escolha));
    _avisa();
  });
}

class ContaFalsa implements Conta {
  ContaFalsa(this._n);
  final NucleoFalso _n;
  final _avisos = StreamController<Sessao?>.broadcast();
  Sessao? _sessao;

  void _muda(Sessao? s) {
    _sessao = s;
    _avisos.add(s);
  }

  /// O que [situacao] responde e a senha que [entra] aceita (nula: qualquer uma).
  SituacaoServidor servidor = const SituacaoServidor(
    endereco: 'https://casa.exemplo.ts.net',
    nome: 'Notebook de casa',
    versao: '0.7.0',
    temDono: true,
  );
  String? senhaCerta;

  @override
  Future<SituacaoServidor> situacao(String endereco) => _n._responde(() {
    if (!_n.rede) throw const ErroNucleo(CodigoErro.semConexao, 'Sem conexão com o servidor.');
    return servidor;
  });

  @override
  Sessao? get sessao => _sessao;
  @override
  Stream<Sessao?> observa() => _avisos.stream;
  @override
  Future<Sessao> entra({
    required String servidor,
    required String usuario,
    required String senha,
    required String aparelho,
  }) => _n._responde(() {
    if (!_n.rede) throw const ErroNucleo(CodigoErro.semConexao, 'Sem conexão com o servidor.');
    if (senha.isEmpty || senhaCerta != null && senha != senhaCerta) throw const ErroNucleo(CodigoErro.senhaErrada, 'Usuário ou senha não conferem.');
    final s = Sessao(servidor: servidor, usuario: usuario, aparelho: aparelho);
    _muda(s);
    _n.sincronia._avisa();
    return s;
  });
  @override
  Future<Sessao> cria({
    required String servidor,
    required String usuario,
    required String senha,
    required String aparelho,
  }) => entra(servidor: servidor, usuario: usuario, senha: senha, aparelho: aparelho);
  @override
  Future<void> sai() => _n._responde(() {
    _muda(null);
    _n.sincronia._avisa();
  });
}

void _comRede(NucleoFalso n) {
  if (!n.rede) throw const ErroNucleo(CodigoErro.semConexao, 'Sem conexão com o servidor.');
}

class LixeiraFalsa implements Lixeira {
  LixeiraFalsa(this._n);
  final NucleoFalso _n;
  final _avisos = StreamController<void>.broadcast();
  final List<ItemLixeira> semeados = [];

  /// Ids que [restaura] e [excluiDeVez] recusam.
  final Set<String> recusa = {};

  /// O que voltou: mandado de novo para a lixeira, reaparece nela.
  final _voltaram = <String, ItemLixeira>{};
  void _volta(String id) {
    if (_voltaram.remove(id) case final velho?) {
      semeados.add(velho);
      _avisos.add(null);
    }
  }

  @override
  Future<ConteudoLixeira> lista() => _n._responde(
    () => ConteudoLixeira(
      itens: [...semeados]..sort((a, b) => b.apagadoEm.compareTo(a.apagadoEm)),
      bytes: semeados.fold(0, (s, i) => s + i.tamanho),
      daRede: _n.rede,
    ),
  );
  Future<ResultadoLixeira> _tira(List<ItemLixeira> itens) => _n._responde(() {
    _comRede(_n);
    final bons = [for (final i in itens) if (!recusa.contains(i.id)) i.id];
    semeados.removeWhere((i) => bons.contains(i.id));
    _avisos.add(null);
    return ResultadoLixeira(
      feitos: bons,
      falhas: {
        for (final i in itens)
          if (recusa.contains(i.id)) i.id: const ErroNucleo(CodigoErro.recusado, 'O servidor recusou o pedido.'),
      },
    );
  });
  @override
  Future<ResultadoLixeira> restaura(List<ItemLixeira> itens) async {
    final r = await _tira(itens), ok = r.feitos.toSet();
    final voltam = [for (final i in itens) if (i.tipo == TipoLixo.arquivo && ok.contains(i.id)) i];
    _voltaram.addAll({for (final i in itens) if (ok.contains(i.id)) i.id: i});
    _n.semeia([
      for (final i in voltam)
        ItemArquivo(fonte: Arquivos.servidor, id: i.id, pai: '', nome: i.nome, tipo: i.item, tamanho: i.tamanho, mudadoEm: i.apagadoEm, hash: i.hash, estilo: i.estilo),
    ]);
    if (voltam.isNotEmpty) _n.arquivos._avisa(Arquivos.servidor, '');
    return r;
  }
  @override
  Future<ResultadoLixeira> excluiDeVez(List<ItemLixeira> itens) => _tira(itens);
  @override
  Future<void> esvazia() => _n._responde(() {
    _comRede(_n);
    semeados.clear();
    _avisos.add(null);
  });
  @override
  Stream<void> observa() => _avisos.stream;
}

class AparelhosFalsos implements Aparelhos {
  AparelhosFalsos(this._n);
  final NucleoFalso _n;
  final List<Aparelho> semeados = [];

  @override
  Future<List<Aparelho>> lista() => _n._responde(() {
    _comRede(_n);
    return [...semeados];
  });
  @override
  Future<Aparelho> renomeia(String id, String nome) => _n._responde(() {
    _comRede(_n);
    final i = semeados.indexWhere((a) => a.id == id), a = semeados[i];
    return semeados[i] = Aparelho(id: id, nome: nome, tipo: a.tipo, vistoEm: a.vistoEm, este: a.este, versao: a.versao);
  });
  @override
  Future<void> desconecta(String id) => _n._responde(() {
    _comRede(_n);
    semeados.removeWhere((a) => a.id == id);
  });
}

class AtualizacoesFalsas implements Atualizacoes {
  AtualizacoesFalsas(this._n);
  final NucleoFalso _n;
  VersaoNova? nova;

  /// O teste empurra o andamento por aqui; em 1 o instalador existe.
  StreamController<double>? andamento;

  /// Na mostra ninguém empurra: ela anda sozinha.
  bool anda = false;
  bool _baixada = false;

  @override
  Future<VersaoNova?> procura() => _n._responde(() {
    _comRede(_n);
    return nova;
  });
  @override
  Stream<double> baixa(VersaoNova versao) {
    final c = andamento = StreamController<double>();
    final s = anda
        ? Stream.periodic(const Duration(milliseconds: 180), (i) => (i + 1) / 20).take(20)
        : c.stream;
    return s.map((x) {
      _baixada = x >= 1;
      return x;
    });
  }

  @override
  Future<String?> instalador(VersaoNova versao) async => _baixada ? 'instalador-falso.exe' : null;
}
