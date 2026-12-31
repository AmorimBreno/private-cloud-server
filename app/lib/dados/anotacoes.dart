/// A loja das Anotações: notas, notas rápidas, cadernos e tabelas de páginas.
/// Cada linha de tabela é uma nota. Os nomes dos campos são os do design; o
/// núcleo em Rust traduz para o servidor.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../nucleo/nucleo.dart';
import '../secoes/calendario/datas.dart';
import '../secoes/calendario/tipos.dart';

part '../secoes/anotacoes/tabela/modelo.dart';
part '../secoes/anotacoes/tabela/loja.dart';

typedef Mapa = Map<String, Object?>;
typedef Doc = List<Mapa>;

/// Lista de blocos vinda do disco, sem copiar o que já está no tipo certo.
Doc leDoc(Object? v) {
  if (v is Doc) return v;
  final l = v is Map ? v['content'] : v;
  return [
    if (l is List)
      for (final x in l)
        if (x is Map) x.cast<String, Object?>(),
  ];
}

/// O texto corrido de um nó do documento.
String textoDe(Object? n) {
  if (n is List) return n.map(textoDe).join();
  if (n is! Map) return '';
  final t = n['text'];
  return t is String ? t : textoDe(n['content']);
}

const _paragrafo = <String, Object?>{'type': 'paragraph'};

class Nota {
  Nota(this.id, this.corpo, {this.versao = 0});
  final String id;

  /// O documento gravado. Só a loja escreve; os valores de dentro não mudam no
  /// lugar, são trocados.
  Mapa corpo;
  int versao;

  bool get rapida => corpo['tipo'] == 'rapida';
  String get titulo => corpo['titulo'] as String? ?? '';
  String? get pasta => corpo['pasta'] as String?;
  String? get base => corpo['base'] as String?;
  String? get capa => corpo['capa'] as String?;
  String? get cor => corpo['cor'] as String?;
  String get criada => corpo['criada'] as String? ?? '';
  String get mod => corpo['mod'] as String? ?? '';
  Mapa get props => switch (corpo['props']) {
    final Mapa m => m,
    final Map m => m.cast(),
    _ => const {},
  };
  Doc get doc => switch (corpo['doc']) {
    final Doc d => d,
    final v => corpo['doc'] = leDoc(v),
  };

  String get nome {
    if (titulo.isNotEmpty) return titulo;
    final t = doc.map(textoDe).join();
    if (t.isEmpty) return 'Sem título';
    return t.length > 48 ? t.substring(0, 48) : t;
  }

  /// O que a folha da nota mostra mudou?
  Object get rosto => Object.hash(titulo, capa, cor, identityHashCode(corpo['doc']), mod);
}

enum FormaPasta { caderno, espiral, fichario, divisoria }

class Pasta {
  Pasta(this.id, this.corpo, {this.versao = 0});
  final String id;
  Mapa corpo;
  int versao;

  String get nome => corpo['nome'] as String? ?? '';
  FormaPasta get forma => FormaPasta.values.asNameMap()[corpo['forma']] ?? FormaPasta.caderno;
  String get cor => corpo['cor'] as String? ?? 'azul';
  String? get pai => corpo['pai'] as String?;
  String? get capa => corpo['capa'] as String?;
  bool get etiqueta => corpo['etiqueta'] != false;
  num get posicao => corpo['posicao'] as num? ?? 0;
}

/// Um aviso sem dono fixo: quem precisa só de uma parte da loja ouve um destes.
class Sino extends ChangeNotifier {
  void toca() => notifyListeners();
}

class LojaAnotacoes extends ChangeNotifier {
  LojaAnotacoes(this.nucleo, {DateTime Function()? agora}) : agora = agora ?? DateTime.now {
    _avisos = nucleo.documentos.observa().listen(_deFora);
  }

  final Nucleo nucleo;
  final DateTime Function() agora;
  late final StreamSubscription<AvisoDocumentos> _avisos;

  final _notas = <String, Nota>{};
  final _pastas = <String, Pasta>{};
  final _tabelas = <String, Tabela>{};
  final _sinos = <String, Sino>{};

  /// Título ou texto de uma nota mudou (depois de uma pausa na digitação).
  final texto = Sino();
  bool pronta = false;

  /// A última gravação falhou; a loja continua tentando.
  final erro = ValueNotifier<Object?>(null);

  List<Nota>? _ordem;
  List<Pasta>? _ordemPastas;

  /// As notas que não são linha de tabela, da mais nova para a mais antiga.
  List<Nota> get notas => _ordem ??= [
    for (final n in _notas.values)
      if (n.base == null) n,
  ]..sort((a, b) {
      final c = b.criada.compareTo(a.criada);
      return c != 0 ? c : b.id.compareTo(a.id);
    });
  List<Pasta> get pastas => _ordemPastas ??= [..._pastas.values]
    ..sort((a, b) {
      final c = a.posicao.compareTo(b.posicao);
      return c != 0 ? c : a.id.compareTo(b.id);
    });

  Nota? nota(String? id) => _notas[id];
  Pasta? pasta(String? id) => _pastas[id];
  Tabela? tabela(String? id) => _tabelas[id];
  Iterable<Tabela> get tabelas => _tabelas.values;
  Iterable<Nota> get todas => _notas.values;

  List<Pasta> divisorias(String id) => [for (final p in pastas) if (p.pai == id) p];
  List<Pasta> get topo => [for (final p in pastas) if (p.pai == null || !_pastas.containsKey(p.pai)) p];
  List<Nota> get rapidas => [for (final n in notas) if (n.rapida) n];

  /// As notas guardadas direto em [pasta]; `null` são as soltas.
  List<Nota> de(String? pasta) => [
    for (final n in notas)
      if (!n.rapida && n.pasta == pasta) n,
  ];

  /// As da pasta e das divisórias dela.
  List<Nota> tudo(String pasta) {
    final ids = {pasta, for (final d in divisorias(pasta)) d.id};
    return [for (final n in notas) if (ids.contains(n.pasta)) n];
  }

  List<Pasta> caminho(String? id) {
    final c = <Pasta>[];
    for (var p = _pastas[id]; p != null && c.length < 8; p = _pastas[p.pai]) {
      c.insert(0, p);
    }
    return c;
  }

  // ---- escrita
  String get _agora => agora().toIso8601String();

  void _mudou({bool ordem = true}) {
    if (ordem) _ordem = null;
    notifyListeners();
  }

  Nota nova({bool rapida = false, String titulo = '', String? pasta, String? cor, String? capa, Doc? doc}) {
    final n = Nota(novoId(), {
      'tipo': rapida ? 'rapida' : 'nota',
      'titulo': titulo,
      'pasta': ?pasta,
      'cor': ?cor,
      'capa': ?capa,
      'criada': _agora,
      'mod': _agora,
      'doc': doc ?? const [_paragrafo],
    });
    _notas[n.id] = n;
    _suja(Colecoes.notas, n.id);
    _mudou();
    return n;
  }

  /// [quieto] é a digitação: a grade só fica sabendo quando a pessoa para.
  void muda(String id, Mapa campos, {bool quieto = false}) {
    final n = _notas[id];
    if (n == null) return;
    for (final MapEntry(:key, :value) in campos.entries) {
      value == null ? n.corpo.remove(key) : n.corpo[key] = value;
    }
    n.corpo['mod'] = _agora;
    _suja(Colecoes.notas, id, ja: !quieto);
    if (quieto) {
      _textoMudou = true;
    } else {
      _mudou();
      if (n.base case final b?) sino(b).toca();
    }
  }

  bool _textoMudou = false;

  /// O editor aberto entrega o documento só na hora de gravar.
  /// Com a mesma nota em duas abas, vale o da aba à vista.
  final _vivos = <String, Doc Function()>{};
  void acompanha(String id, Doc Function() doc) => _vivos[id] = doc;
  void larga(String id, Doc Function() doc) {
    if (_vivos[id] != doc) return;
    if (_sujas.contains((Colecoes.notas, id))) _colhe(id);
    _vivos.remove(id);
  }

  void _colhe(String id) {
    final f = _vivos[id], n = _notas[id];
    if (f != null && n != null) n.corpo['doc'] = f();
  }

  /// Traz para as notas o que os editores abertos têm e ainda não foi gravado.
  void colhe() {
    for (final (c, id) in _sujas) {
      if (c == Colecoes.notas) _colhe(id);
    }
  }

  void move(String id, String? pasta) {
    final n = _notas[id];
    if (n == null) return;
    muda(id, {'pasta': pasta, if (n.rapida) ...promove(n)});
  }

  /// A nota rápida vira nota: a primeira linha é o título.
  static Mapa promove(Nota n) {
    final d = n.doc;
    final t = d.isNotEmpty && d.first['type'] == 'paragraph' ? textoDe(d.first) : '';
    return {
      'tipo': 'nota',
      'cor': null,
      'titulo': t.length > 80 ? t.substring(0, 80) : t,
      'doc': t.isEmpty
          ? d
          : d.length > 1
          ? d.sublist(1)
          : t.length > 60
          ? d
          : const <Mapa>[_paragrafo],
    };
  }

  /// Devolve quem desfaz.
  VoidCallback apaga(String id) {
    final n = _notas.remove(id);
    if (n == null) return () {};
    _colheDe(n);
    final t = _tabelas[n.base];
    final i = t?.linhas.indexOf(id) ?? -1;
    if (t != null) _poeLinhas(t, [...t.linhas]..remove(id));
    _suja(Colecoes.notas, id, ja: true);
    _mudou();
    if (t != null) sino(t.id).toca();
    return () {
      _notas[id] = n;
      _suja(Colecoes.notas, id, ja: true);
      if (t != null) {
        _poeLinhas(t, [...t.linhas]..insert(i.clamp(0, t.linhas.length), id));
        sino(t.id).toca();
      }
      _mudou();
    };
  }

  void _colheDe(Nota n) {
    if (_vivos.remove(n.id) case final f?) n.corpo['doc'] = f();
  }

  Pasta criaPasta({
    required String nome,
    FormaPasta forma = FormaPasta.caderno,
    String cor = 'azul',
    String? capa,
    bool etiqueta = true,
    String? pai,
  }) {
    final p = Pasta(novoId(), {
      'nome': nome,
      'forma': forma.name,
      'cor': cor,
      'capa': ?capa,
      'pai': ?pai,
      'etiqueta': etiqueta,
      'posicao': pastas.isEmpty ? 0 : pastas.last.posicao + 1,
    });
    _pastas[p.id] = p;
    _suja(Colecoes.pastasDeNotas, p.id, ja: true);
    _ordemPastas = null;
    _mudou(ordem: false);
    return p;
  }

  void mudaPasta(String id, Mapa campos) {
    final p = _pastas[id];
    if (p == null) return;
    for (final MapEntry(:key, :value) in campos.entries) {
      value == null ? p.corpo.remove(key) : p.corpo[key] = value;
    }
    _suja(Colecoes.pastasDeNotas, id, ja: true);
    // Só o fichário tem divisórias: as notas delas voltam para o caderno.
    if (p.forma != FormaPasta.fichario && p.forma != FormaPasta.divisoria) {
      for (final d in divisorias(id)) {
        _soltaNotas(d.id, id);
        _tiraPasta(d.id);
      }
    }
    _ordemPastas = null;
    _mudou();
  }

  void _soltaNotas(String de, String? para) {
    for (final n in _notas.values) {
      if (n.pasta != de) continue;
      para == null ? n.corpo.remove('pasta') : n.corpo['pasta'] = para;
      _suja(Colecoes.notas, n.id, ja: true);
    }
  }

  void _tiraPasta(String id) {
    _pastas.remove(id);
    _suja(Colecoes.pastasDeNotas, id, ja: true);
  }

  /// As notas ficam: as da divisória no fichário, as do caderno soltas.
  VoidCallback apagaPasta(String id) {
    final p = _pastas[id];
    if (p == null) return () {};
    final foram = [p, ...divisorias(id)];
    final eram = {
      for (final n in _notas.values)
        if (foram.any((x) => x.id == n.pasta)) n.id: n.pasta!,
    };
    for (final x in foram) {
      _soltaNotas(x.id, p.pai);
      _tiraPasta(x.id);
    }
    _ordemPastas = null;
    _mudou();
    return () {
      for (final x in foram) {
        _pastas[x.id] = x;
        _suja(Colecoes.pastasDeNotas, x.id, ja: true);
      }
      for (final MapEntry(key: n, value: onde) in eram.entries) {
        final q = _notas[n];
        if (q == null) continue;
        q.corpo['pasta'] = onde;
        _suja(Colecoes.notas, n, ja: true);
      }
      _ordemPastas = null;
      _mudou();
    };
  }

  /// Avisa quando a tabela [id] (colunas, linhas ou valores) muda.
  Sino sino(String id) => _sinos.putIfAbsent(id, Sino.new);

  // ---- disco
  final _sujas = <(String, String)>{};
  final _saindo = <(String, String)>{};
  Timer? _hora;
  DateTime? _desde;
  Future<void>? _gravando;

  void _suja(String colecao, String id, {bool ja = false}) {
    _sujas.add((colecao, id));
    final t = agora();
    _desde ??= t;
    // Digitando sem parar, grava mesmo assim a cada segundo e meio.
    final passou = t.difference(_desde!).inMilliseconds;
    _hora?.cancel();
    _hora = Timer(Duration(milliseconds: ja ? 0 : (1500 - passou).clamp(0, 300)), grava);
  }

  bool get porGravar => _sujas.isNotEmpty || _gravando != null;

  /// Grava já tudo o que mudou. Espere por isto antes de fechar o app.
  Future<void> grava() async {
    _hora?.cancel();
    _hora = null;
    while (_gravando != null) {
      await _gravando;
    }
    if (_sujas.isEmpty) return;
    final f = _gravando = _grava();
    await f;
    _gravando = null;
    if (_textoMudou) {
      _textoMudou = false;
      texto.toca();
    }
  }

  Future<void> _grava() async {
    colhe();
    _desde = null;
    final leva = _sujas.toList();
    _sujas.clear();
    _saindo.addAll(leva);
    try {
      await nucleo.documentos.lote([
        for (final (c, id) in leva)
          if (_corpo(c, id) case final m?) MudancaDocumento.grava(c, id, {...m}) else MudancaDocumento.apaga(c, id),
      ]);
      erro.value = null;
    } catch (e) {
      // Nada se perde: volta para a fila e tenta de novo.
      _sujas.addAll(leva);
      erro.value = e;
      _hora ??= Timer(const Duration(seconds: 2), grava);
    }
    // O aviso da própria gravação chega logo depois dela.
    scheduleMicrotask(() => scheduleMicrotask(() => _saindo.removeAll(leva)));
  }

  Mapa? _corpo(String c, String id) => switch (c) {
    Colecoes.notas => _notas[id]?.corpo,
    Colecoes.pastasDeNotas => _pastas[id]?.corpo,
    _ => _tabelas[id]?.paraJson(),
  };

  Future<void> carrega() async {
    final docs = nucleo.documentos;
    Future<void> tudo(String c) async {
      String? depois;
      while (true) {
        final l = await docs.lista(c, depoisDe: depois);
        for (final d in l) {
          _poe(d);
        }
        if (l.length < 500) return;
        depois = l.last.id;
      }
    }

    await Future.wait([tudo(Colecoes.notas), tudo(Colecoes.pastasDeNotas), tudo(Colecoes.tabelas)]);
    pronta = true;
    _ordemPastas = null;
    _mudou();
  }

  void _poe(Documento d) {
    final c = Map.of(d.corpo);
    switch (d.colecao) {
      case Colecoes.notas:
        final n = _notas[d.id];
        if (n == null) {
          _notas[d.id] = Nota(d.id, c, versao: d.versao);
        } else {
          n
            ..corpo = c
            ..versao = d.versao;
        }
      case Colecoes.pastasDeNotas:
        _pastas[d.id] = Pasta(d.id, c, versao: d.versao);
      case Colecoes.tabelas:
        _tabelas[d.id] = Tabela.le(d.id, c);
    }
  }

  static const _minhas = {Colecoes.notas, Colecoes.pastasDeNotas, Colecoes.tabelas};

  Future<void> _deFora(AvisoDocumentos a) async {
    if (!pronta || !_minhas.contains(a.colecao)) return;
    if (a.ids.isEmpty) return carrega();
    var mudou = false;
    for (final id in a.ids) {
      final k = (a.colecao, id);
      if (_saindo.contains(k) || _sujas.contains(k)) continue;
      final d = await nucleo.documentos.le(a.colecao, id);
      if (_saindo.contains(k) || _sujas.contains(k)) continue;
      mudou = true;
      final base = _notas[id]?.base ?? d?.corpo['base'] as String?;
      if (d != null) {
        _poe(d);
      } else {
        _notas.remove(a.colecao == Colecoes.notas ? id : null);
        _pastas.remove(a.colecao == Colecoes.pastasDeNotas ? id : null);
        _tabelas.remove(a.colecao == Colecoes.tabelas ? id : null);
      }
      if (a.colecao == Colecoes.tabelas) sino(id).toca();
      if (base != null) sino(base).toca();
    }
    if (!mudou) return;
    _ordemPastas = null;
    _mudou();
  }

  @override
  void dispose() {
    unawaited(grava());
    _avisos.cancel();
    texto.dispose();
    super.dispose();
  }
}
