/// A loja do Entretenimento: livros, mangás, filmes, séries e animes, com o
/// ponto em que cada um parou. O corpo do documento usa as chaves do design;
/// quem traduz para o servidor é o núcleo.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../cena/obra.dart' as cena;
import '../nucleo/nucleo.dart';

enum TipoObra {
  livro('Livro'),
  manga('Mangá'),
  filme('Filme'),
  serie('Série'),
  anime('Anime');

  const TipoObra(this.nome);
  final String nome;

  static const ler = [livro, manga];
  static const ver = [filme, serie, anime];
}

/// `sugestao` é o que Descobrir mostra; `fora`, o que saiu da lista mas fica guardado.
enum Estado { andamento, fila, fim, sugestao, fora }

/// O que mudou numa obra.
enum Que { novo, fim, progresso, volume, status, aviso, nota, dados, saiu }

@immutable
class Temporada {
  const Temporada(this.n, this.eps, {this.ano, this.saiu});
  final int n;
  final int eps;
  final int? ano;

  /// Quantos episódios já foram lançados; nulo: todos.
  final int? saiu;

  int get lancados => saiu ?? eps;

  Map<String, Object?> get corpo => {'n': n, 'eps': eps, 'ano': ?ano, 'saiu': ?saiu};
}

@immutable
class ProximoLancamento {
  const ProximoLancamento(this.data, this.texto);
  final DateTime data;
  final String texto;
}

/// Um episódio: temporada e número.
typedef Episodio = ({int t, int e});

DateTime dia(int ano, int mes, int d) => DateTime.utc(ano, mes, d);
DateTime? leDia(Object? s) {
  final d = s is String ? DateTime.tryParse(s) : null;
  return d == null ? null : dia(d.year, d.month, d.day);
}

String escreveDia(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_dois(d.month)}-${_dois(d.day)}';
String _dois(int n) => n.toString().padLeft(2, '0');

int? _int(Object? v) => v is num ? v.round() : (v is String ? int.tryParse(v) : null);
double? _dbl(Object? v) => v is num ? v.toDouble() : (v is String ? double.tryParse(v) : null);
String? _txt(Object? v) => v is String && v.trim().isNotEmpty ? v : null;
List<String> _txts(Object? v) => v is List
    ? [for (final x in v) ?_txt(x)]
    : (_txt(v) == null ? const [] : [v! as String]);
int _cor(Object? v, int padrao) {
  if (v is! String) return padrao;
  final h = v.replaceFirst('#', '');
  return h.length == 6 ? int.tryParse(h, radix: 16) ?? padrao : padrao;
}

String _hex(int c) => '#${(c & 0xffffff).toRadixString(16).padLeft(6, '0')}';

/// Cores para quem chega sem nenhuma: sai do título, sempre a mesma.
int _corDoTitulo(String t) {
  const cores = [0x8c2f2b, 0x1d4a66, 0x1f5c3c, 0x6a2f8a, 0xb1441f, 0x4a4456, 0x1f6b62, 0x7a3350];
  var h = 7;
  for (final c in t.codeUnits) {
    h = (h * 31 + c) & 0x3fffffff;
  }
  return cores[h % cores.length];
}

/// Uma obra. Só a [LojaEntretenimento] muda os campos.
class Titulo {
  Titulo({
    required this.id,
    required this.tipo,
    required this.titulo,
    this.autor,
    this.de,
    this.original,
    this.ano,
    this.pag = 0,
    this.vols,
    this.dur,
    this.temps = const [],
    this.estado = Estado.fila,
    this.fim,
    this.nota = 0,
    this.media,
    this.genero = const [],
    int? cor,
    this.tom,
    this.cores,
    double? alt,
    this.esp,
    this.sinopse = '',
    this.onde = const [],
    this.elenco = const [],
    this.prox,
    this.porque,
    this.avisar = false,
    this.capa,
    this.fundo,
    this.v = 1,
    this.p = 0,
    this.min = 0,
    this.t = 1,
    this.e = 0,
    Map<int, int>? lembra,
    this.ordem = 0,
  }) : cor = cor ?? _corDoTitulo(titulo),
       alt = alt ?? (tipo == TipoObra.manga ? .82 : .92),
       lembra = lembra ?? {} {
    if (serial && temps.isEmpty) temps = const [Temporada(1, 0)];
  }

  factory Titulo.doCorpo(String id, Map<String, Object?> c) {
    final em = c['em'] is Map ? c['em']! as Map : const {};
    final esp = c['esp'];
    final prox = c['prox'];
    final data = prox is Map ? leDia(prox['data']) : null;
    final lombada = c['lombada'] is Map ? c['lombada']! as Map : const {};
    final titulo = _txt(c['titulo']) ?? 'Sem título';
    final o = Titulo(
      id: id,
      tipo: TipoObra.values.asNameMap()[c['tipo']] ?? TipoObra.livro,
      titulo: titulo,
      autor: _txts(c['autor']).join(', ').nuloSeVazio,
      de: _txt(c['de']),
      original: _txt(c['original']),
      ano: _int(c['ano']),
      pag: _int(c['pag']) ?? 0,
      vols: _int(c['vols']),
      dur: _int(c['dur']),
      temps: [
        if (c['temps'] is List)
          for (final (i, t) in (c['temps']! as List).whereType<Map<Object?, Object?>>().indexed)
            Temporada(_int(t['n']) ?? i + 1, _int(t['eps']) ?? 0,
                ano: _int(t['ano']), saiu: _int(t['saiu'])),
      ],
      estado: switch (c['status']) {
        'pausa' => Estado.fila,
        final s => Estado.values.asNameMap()[s] ?? Estado.fila,
      },
      fim: leDia(c['fim']),
      nota: (_int(c['nota']) ?? 0).clamp(0, 5),
      media: _dbl(c['media']),
      genero: _txts(c['genero']),
      cor: _cor(c['cor'] ?? lombada['color'], _corDoTitulo(titulo)),
      tom: c['tom'] is String ? _cor(c['tom'], 0x14151c) : null,
      cores: c['cores'] is List
          ? [for (final x in c['cores']! as List) _cor(x, 0x777777)]
          : null,
      alt: _dbl(c['alt'])?.clamp(.5, 1.0),
      esp: esp is List
          ? [for (final x in esp) _dbl(x) ?? .115]
          : (_dbl(esp) == null ? null : [_dbl(esp)!]),
      sinopse: _txt(c['sinopse']) ?? '',
      onde: _txts(c['onde']),
      elenco: [
        if (c['elenco'] is List)
          for (final x in (c['elenco']! as List).whereType<List<Object?>>())
            if (x.length > 1) ('${x[0]}', '${x[1]}'),
      ],
      prox: data == null ? null : ProximoLancamento(data, _txt((prox! as Map)['txt']) ?? 'Estreia'),
      porque: _txt(c['porque']),
      avisar: c['avisar'] == true,
      capa: _txt(c['capa']),
      fundo: _txt(c['fundo']),
      v: _int(em['v']) ?? 1,
      p: _int(em['p']) ?? 0,
      min: _int(em['min']) ?? 0,
      t: _int(em['t']) ?? 1,
      e: _int(em['e']) ?? 0,
      lembra: {
        if (c['lembra'] case final Map<Object?, Object?> m)
          for (final x in m.entries)
            if ((_int(x.key), _int(x.value)) case (final v?, final p?)) v: p,
      },
      ordem: _int(c['posicao']) ?? 1 << 30,
    );
    if (o.serial) {
      o.t = o.t.clamp(1, o.temps.length);
      o.e = o.e.clamp(0, o.temporada.eps);
    } else if (o.leitura) {
      o.v = o.v.clamp(1, o.vols ?? 1);
      o.p = o.pag > 0 ? o.p.clamp(0, o.pag) : 0;
    }
    return o;
  }

  final String id;
  TipoObra tipo;
  String titulo;
  String? autor;

  /// Estúdio, direção ou criação.
  String? de;
  String? original;
  int? ano;

  /// Páginas do livro ou de cada volume. 0: ninguém sabe.
  int pag;
  int? vols;

  /// Minutos do filme ou de cada episódio.
  int? dur;
  List<Temporada> temps;
  Estado estado;
  DateTime? fim;

  /// De 0 (sem nota) a 5.
  int nota;

  /// Nota do público, de 0 a 10.
  double? media;
  List<String> genero;
  int cor;

  /// Tom escuro que combina com a cena.
  int? tom;
  List<int>? cores;
  double alt;
  List<double>? esp;
  String sinopse;
  List<String> onde;
  List<(String, String)> elenco;
  ProximoLancamento? prox;

  /// Id da obra que explica a recomendação.
  String? porque;
  bool avisar;

  /// Caminho da imagem neste aparelho; sem ela, vale a capa desenhada.
  String? capa;
  String? fundo;

  int v, p, min, t, e;
  Map<int, int> lembra;
  int ordem;

  bool get leitura => tipo == TipoObra.livro || tipo == TipoObra.manga;
  bool get serial => tipo == TipoObra.serie || tipo == TipoObra.anime;
  bool get filme => tipo == TipoObra.filme;
  bool get naLista => estado != Estado.sugestao && estado != Estado.fora;
  Temporada get temporada => temps[t - 1];
  Episodio get em => (t: t, e: e);
  String get quem => autor ?? de ?? '';

  double get pct {
    if (estado == Estado.fim) return 1;
    final (a, b) = serial ? (e, temporada.eps) : filme ? (min, dur ?? 0) : (p, pag);
    return b > 0 ? a / b : 0;
  }

  /// O próximo episódio a ver; nulo se acabou ou ainda não saiu.
  Episodio? get seguinte {
    if (!serial) return null;
    var (a, b) = (t, e);
    if (b < temporada.eps) {
      b++;
    } else if (a < temps.length) {
      a++;
      b = 1;
    } else {
      return null;
    }
    return b <= temps[a - 1].lancados ? (t: a, e: b) : null;
  }

  String textoDoEpisodio(Episodio x) => '${temps.length > 1 ? 'T${x.t} · ' : ''}ep. ${x.e}';

  /// Onde parou, em poucas palavras.
  String get parada {
    if (estado == Estado.fim) return 'Terminado';
    if (serial) return e > 0 ? '${textoDoEpisodio(em)} de ${temporada.eps}' : 'Não comecei';
    if (filme) {
      final d = dur;
      return d == null ? tipo.nome : (min > 0 ? 'faltam ${horas(d - min)}' : horas(d));
    }
    final vol = vols == null ? '' : 'vol. $v';
    final pg = pag == 0 ? '' : (p > 0 ? 'pág. $p de $pag' : '$pag páginas');
    return [vol, pg].where((s) => s.isNotEmpty).join(' · ').nuloSeVazio ?? tipo.nome;
  }

  /// Largura da lombada em relação à altura.
  double espessura([int? volume]) {
    final l = esp;
    if (l != null && l.isNotEmpty) return l[(volume ?? v).clamp(1, l.length) - 1];
    return tipo == TipoObra.manga ? .115 : .085 + pag / 704 * .1;
  }

  int corDoVolume(int volume) {
    final l = cores;
    return l == null || l.isEmpty ? cor : l[(volume - 1).clamp(0, l.length - 1)];
  }

  Map<String, Object?> get corpo => {
    'tipo': tipo.name,
    'titulo': titulo,
    'autor': ?autor,
    'de': ?de,
    'original': ?original,
    'ano': ?ano,
    if (pag > 0) 'pag': pag,
    'vols': ?vols,
    'dur': ?dur,
    if (serial) 'temps': [for (final x in temps) x.corpo],
    'em': serial
        ? {'t': t, 'e': e}
        : filme
        ? {'min': min}
        : {if (vols != null) 'v': v, 'p': p},
    'status': estado.name,
    if (fim != null) 'fim': escreveDia(fim!),
    'nota': nota,
    'media': ?media,
    if (genero.isNotEmpty) 'genero': genero,
    'cor': _hex(cor),
    if (tom != null) 'tom': _hex(tom!),
    if (cores != null) 'cores': [for (final c in cores!) _hex(c)],
    'alt': alt,
    if (esp != null) 'esp': esp!.length == 1 ? esp!.first : esp,
    if (sinopse.isNotEmpty) 'sinopse': sinopse,
    if (onde.isNotEmpty) 'onde': onde,
    if (elenco.isNotEmpty) 'elenco': [for (final (a, b) in elenco) [a, b]],
    if (prox != null) 'prox': {'data': escreveDia(prox!.data), 'txt': prox!.texto},
    'porque': ?porque,
    if (avisar) 'avisar': true,
    'capa': ?capa,
    'fundo': ?fundo,
    if (lembra.isNotEmpty) 'lembra': {for (final x in lembra.entries) '${x.key}': x.value},
    'posicao': ordem,
  };

  /// Cópia solta, para desfazer.
  Titulo copia() => comId(id);

  Titulo comId(String id) => Titulo.doCorpo(id, corpo);

  /// Troca o que se escreve à mão pelo de [n]; situação, nota e progresso ficam.
  void recebeDados(Titulo n) {
    this
      ..titulo = n.titulo
      ..autor = n.autor
      ..de = n.de
      ..ano = n.ano
      ..genero = n.genero
      ..sinopse = n.sinopse
      ..capa = n.capa
      ..dur = n.dur;
    if (leitura) {
      pag = n.pag;
      vols = n.vols;
      v = v.clamp(1, vols ?? 1);
      if (pag > 0 && p > pag) p = pag;
    }
    if (dur != null && min > dur!) min = dur!;
    if (serial) {
      temps = [
        for (final (i, x) in n.temps.indexed)
          i < temps.length && temps[i].eps == x.eps ? temps[i] : Temporada(x.n, x.eps),
      ];
      t = t.clamp(1, temps.length);
      e = e.clamp(0, temporada.eps);
    }
  }

  Foto get foto => (
    estado: estado,
    fim: fim,
    nota: nota,
    v: v,
    p: p,
    min: min,
    t: t,
    e: e,
    avisar: avisar,
    lembra: Map.of(lembra),
  );

  /// Como a estante 3D enxerga esta obra.
  cena.Obra get paraCena => cena.Obra(
    id: id,
    titulo: titulo,
    autor: quem,
    ano: ano,
    manga: tipo == TipoObra.manga,
    volumes: vols,
    paginas: pag > 0 ? pag : 240,
    volumeAtual: v,
    pagina: p,
    situacao: switch (estado) {
      Estado.andamento => cena.Situacao.andamento,
      Estado.fim => cena.Situacao.fim,
      _ => cena.Situacao.fila,
    },
    nota: nota,
    terminadaEm: fim,
    cor: cor,
    cores: cores,
    altura: alt,
    grossura: esp?.length == 1 ? esp!.first : null,
    grossuras: (esp?.length ?? 0) > 1 ? esp : null,
    lembra: lembra.isEmpty ? null : Map.of(lembra),
  );
}

extension on String {
  String? get nuloSeVazio => isEmpty ? null : this;
}

String horas(int m) => m >= 60
    ? '${m ~/ 60}h${m % 60 > 0 ? ' ${_dois(m % 60)}min' : ''}'
    : '$m min';

String _limpo(String s) {
  const de = 'áàâãäéèêëíìîïóòôõöúùûüçñ', para = 'aaaaaeeeeiiiiooooouuuucn';
  final b = StringBuffer();
  for (final c in s.toLowerCase().split('')) {
    final i = de.indexOf(c);
    b.write(i < 0 ? c : para[i]);
  }
  return b.toString();
}

/// Toda palavra de [q] aparece no título, no autor, no tipo ou no gênero.
bool casaCom(Titulo o, String q) {
  final t = _limpo(
    [o.titulo, o.autor, o.de, o.original, o.tipo.nome, ...o.genero].nonNulls.join(' '),
  );
  return _limpo(q).split(RegExp(r'\s+')).where((p) => p.isNotEmpty).every(t.contains);
}

/// Procura obras que ainda não estão na coleção. Sem servidor, não existe.
abstract interface class Catalogo {
  Future<List<Titulo>> busca(String texto, TipoObra? tipo);
}

/// O ponto de uma obra num instante, para desfazer.
typedef Foto = ({
  Estado estado,
  DateTime? fim,
  int nota,
  int v,
  int p,
  int min,
  int t,
  int e,
  bool avisar,
  Map<int, int> lembra,
});

typedef OuveObra = void Function(String id, Que que);

class LojaEntretenimento extends ChangeNotifier {
  LojaEntretenimento(Nucleo this.nucleo, {this.catalogo, DateTime Function()? agora})
    : agora = agora ?? DateTime.now {
    _avisos = nucleo!.documentos.observa(Colecoes.obras).listen(_mudouFora);
  }

  /// Uma coleção solta, que não grava nada: a ficha de quem ainda não entrou.
  LojaEntretenimento.solta(Iterable<Titulo> obras, {required this.agora})
    : nucleo = null,
      catalogo = null {
    for (final o in obras) {
      _por[o.id] = o;
    }
    pronta = true;
  }

  final Nucleo? nucleo;
  final Catalogo? catalogo;
  final DateTime Function() agora;
  StreamSubscription<AvisoDocumentos>? _avisos;

  final _por = <String, Titulo>{};
  List<Titulo>? _emOrdem;
  final _ouvintes = <OuveObra>{};
  bool pronta = false;

  /// Uma linha quando gravar falha; vazia quando está tudo bem.
  final recado = ValueNotifier<String>('');

  DateTime get hoje {
    final d = agora();
    return dia(d.year, d.month, d.day);
  }

  int faltam(DateTime d) => d.difference(hoje).inDays;

  Future<void> carrega() async {
    final d = nucleo!.documentos;
    final novo = <String, Titulo>{};
    String? depois;
    while (true) {
      final pagina = await d.lista(Colecoes.obras, limite: 1000, depoisDe: depois);
      for (final x in pagina) {
        if (x.corpo['tipo'] != 'jogo') novo[x.id] = Titulo.doCorpo(x.id, x.corpo);
      }
      if (pagina.length < 1000) break;
      depois = pagina.last.id;
    }
    if (_morta) return;
    // o que ainda está a caminho do disco vale mais que o lido agora
    for (final id in _gravando.keys) {
      final o = _por[id];
      o == null ? novo.remove(id) : novo[id] = o;
    }
    _por
      ..clear()
      ..addAll(novo);
    _emOrdem = null;
    pronta = true;
    notifyListeners();
  }

  // ---- ler
  Titulo? get(String id) => _por[id];

  /// Todas, na ordem escolhida à mão.
  List<Titulo> get obras {
    final l = _emOrdem;
    if (l != null) return l;
    return _emOrdem = _por.values.toList()
      ..sort((a, b) => a.ordem != b.ordem ? a.ordem - b.ordem : a.id.compareTo(b.id));
  }

  List<Titulo> lista(List<TipoObra> tipos, [List<Estado>? estados]) => [
    for (final o in obras)
      if (tipos.contains(o.tipo) && (estados == null || estados.contains(o.estado))) o,
  ];

  /// Recebe cada mudança com o que mudou. Devolve quem para de ouvir.
  VoidCallback ouve(OuveObra f) {
    _ouvintes.add(f);
    return () => _ouvintes.remove(f);
  }

  void _avisa(String id, Que que, {bool guarda = true}) {
    if (guarda) _guarda(id);
    for (final f in _ouvintes.toList()) {
      f(id, que);
    }
    notifyListeners();
  }

  // ---- mudar
  void entra(Titulo o) {
    final u = _por.isEmpty ? 0 : obras.last.ordem;
    o.ordem = u >= 1 << 30 ? u : u + 1;
    _por[o.id] = o;
    _emOrdem = null;
    _avisa(o.id, Que.novo);
  }

  /// Põe de volta um [Titulo.copia] tirado antes.
  void volta(Titulo o, [Que que = Que.status]) {
    _por[o.id] = o;
    _emOrdem = null;
    _avisa(o.id, que);
  }

  /// Volta ao ponto de [f].
  void restaura(String id, Foto f) {
    final o = _por[id];
    if (o == null) return;
    o
      ..estado = f.estado
      ..fim = f.fim
      ..nota = f.nota
      ..v = f.v
      ..p = f.p
      ..min = f.min
      ..t = f.t
      ..e = f.e
      ..avisar = f.avisar
      ..lembra = Map.of(f.lembra);
    _avisa(id, Que.status);
  }

  void remove(String id) {
    if (_por.remove(id) == null) return;
    _emOrdem = null;
    _avisa(id, Que.saiu);
  }

  void edita(String id, void Function(Titulo o) muda) {
    final o = _por[id];
    if (o == null) return;
    muda(o);
    _avisa(id, Que.dados);
  }

  void termina(String id) {
    final o = _por[id]!;
    o
      ..estado = Estado.fim
      ..fim = hoje;
    if (o.serial) {
      o
        ..t = o.temps.length
        ..e = o.temps.last.eps;
    } else if (o.filme) {
      o.min = o.dur ?? 0;
    } else {
      o
        ..v = o.vols ?? o.v
        ..p = o.pag;
    }
    _avisa(id, Que.fim);
  }

  bool _acabaEm(Titulo o, int t, int e) => t == o.temps.length && e == o.temps[t - 1].eps;

  /// Mais um episódio, ou mais [n] páginas ou minutos.
  bool avanca(String id, [int? n]) {
    final o = _por[id]!;
    if (o.serial) {
      final x = o.seguinte;
      if (x == null) return false;
      episodio(id, x.t, x.e);
    } else if (o.filme) {
      minuto(id, o.min + (n ?? 10));
    } else {
      pagina(id, o.p + (n ?? 1));
    }
    return true;
  }

  void episodio(String id, int t, int e) {
    final o = _por[id]!;
    o
      ..t = t
      ..e = e
      ..fim = null
      ..estado = Estado.andamento;
    _acabaEm(o, t, e) ? termina(id) : _avisa(id, Que.progresso);
  }

  void pagina(String id, num p) {
    final o = _por[id]!, x = p.round() < 0 ? 0 : p.round();
    if (o.pag > 0 && x >= o.pag) {
      if (o.vols != null && o.v < o.vols!) {
        o
          ..v = o.v + 1
          ..p = 0
          ..estado = Estado.andamento;
        _avisa(id, Que.volume);
      } else {
        termina(id);
      }
      return;
    }
    o
      ..p = x
      ..fim = null
      ..estado = Estado.andamento;
    _avisa(id, Que.progresso);
  }

  void volume(String id, int v) {
    final o = _por[id]!;
    if (o.estado == Estado.andamento && o.p < o.pag) o.lembra[o.v] = o.p;
    o
      ..v = v
      ..p = o.lembra[v] ?? 0
      ..fim = null
      ..estado = Estado.andamento;
    _avisa(id, Que.volume);
  }

  void minuto(String id, int m) {
    final o = _por[id]!;
    if (o.dur != null && m >= o.dur!) return termina(id);
    o
      ..min = m < 0 ? 0 : m
      ..fim = null
      ..estado = Estado.andamento;
    _avisa(id, Que.progresso);
  }

  void estado(String id, Estado s) {
    if (s == Estado.fim) return termina(id);
    _por[id]!
      ..estado = s
      ..fim = null;
    _avisa(id, Que.status);
  }

  void nota(String id, int n) {
    _por[id]!.nota = n.clamp(0, 5);
    _avisa(id, Que.nota);
  }

  void avisar(String id, bool liga) {
    _por[id]!.avisar = liga;
    _avisa(id, Que.aviso);
  }

  /// As obras de [ids] trocam de lugar entre si; as outras ficam onde estão.
  void ordena(List<String> ids) {
    final v = [for (final id in ids) ?_por[id]];
    if (v.length < 2) return;
    // quem veio sem posição ganha uma antes de trocar
    if (obras.any((o) => o.ordem >= 1 << 30)) {
      for (final (i, o) in obras.indexed) {
        if (o.ordem != i) {
          o.ordem = i;
          _guarda(o.id);
        }
      }
    }
    final lugares = [for (final o in v) o.ordem]..sort();
    for (final (i, o) in v.indexed) {
      if (o.ordem == lugares[i]) continue;
      o.ordem = lugares[i];
      _guarda(o.id);
    }
    _emOrdem = null;
    notifyListeners();
  }

  /// A estante 3D mexeu numa obra: traz o ponto, a nota e a situação de volta.
  void daCena(cena.Obra n) {
    final o = _por[n.id];
    if (o == null) return;
    final era = (o.estado, o.v, o.nota);
    o
      ..v = n.volumeAtual
      ..p = o.pag > 0 ? n.pagina.clamp(0, o.pag) : n.pagina
      ..nota = n.nota
      ..estado = Estado.values.byName(n.situacao.name)
      ..fim = n.terminadaEm == null
          ? null
          : dia(n.terminadaEm!.year, n.terminadaEm!.month, n.terminadaEm!.day)
      ..lembra = {...?n.lembra};
    _avisa(
      n.id,
      era.$1 != o.estado
          ? (o.estado == Estado.fim ? Que.fim : Que.status)
          : era.$2 != o.v
          ? Que.volume
          : era.$3 != o.nota
          ? Que.nota
          : Que.progresso,
    );
  }

  // ---- disco: uma gravação por vez em cada obra; o que mudar no meio vai na seguinte
  final _gravando = <String, bool>{};
  final _nossas = <String, int>{};
  Completer<void>? _ocioso;

  void _guarda(String id) {
    if (nucleo == null) return;
    if (_gravando.containsKey(id)) {
      _gravando[id] = true;
      return;
    }
    _gravando[id] = false;
    unawaited(_grava(id));
  }

  Future<void> _grava(String id) async {
    // junta as mudanças do mesmo gesto
    await Future<void>.value();
    try {
      do {
        _gravando[id] = false;
        final o = _por[id];
        _nossas[id] = (_nossas[id] ?? 0) + 1;
        if (o == null) {
          await nucleo!.documentos.apaga(Colecoes.obras, id);
        } else {
          await nucleo!.documentos.grava(Colecoes.obras, id, o.corpo);
        }
      } while (_gravando[id]!);
      if (!_morta && recado.value.isNotEmpty) recado.value = '';
    } catch (_) {
      _eco(id);
      if (!_morta) recado.value = 'Não deu para guardar agora';
    } finally {
      _gravando.remove(id);
      if (_gravando.isEmpty) {
        _ocioso?.complete();
        _ocioso = null;
      }
    }
  }

  /// Termina quando tudo que mudou já está guardado.
  Future<void> guardado() async {
    if (_horaDaEstante != null) await _gravaEstante();
    await _gravandoEstante?.catchError((Object _) {});
    if (_gravando.isNotEmpty) await (_ocioso ??= Completer()).future;
  }

  // ---- a arrumação da estante
  Timer? _horaDaEstante;
  Map<String, Object?>? _estante;
  Future<void>? _gravandoEstante;

  /// O que a estante guardou da última vez.
  Future<Map<String, Object?>?> leEstante() async =>
      _estante ??= (await nucleo?.documentos.le(Colecoes.ajustes, 'estante'))?.corpo;

  /// O que está arrumado agora, sem a altura da rolagem: muda só quando algo
  /// muda de lugar.
  String? get arrumada => _estante == null ? null : jsonEncode({..._estante!}..remove('s'));

  /// Uma arrumação de partida, trecho por trecho. Só os dados de mostra têm.
  Future<Map<String, Object?>?> leArrumacao() async =>
      (await nucleo?.documentos.le(Colecoes.ajustes, 'arrumacao'))?.corpo;

  /// Grava com uma espera curta: arrumar muda muitas vezes seguidas.
  void guardaEstante(Map<String, Object?> m) {
    if (nucleo == null) return;
    _estante = m;
    _horaDaEstante?.cancel();
    _horaDaEstante = Timer(const Duration(milliseconds: 600), _gravaEstante);
  }

  Future<void> _gravaEstante() async {
    _horaDaEstante?.cancel();
    _horaDaEstante = null;
    final m = _estante;
    if (m == null) return;
    try {
      await (_gravandoEstante = nucleo!.documentos.grava(Colecoes.ajustes, 'estante', m));
    } catch (_) {
      if (!_morta) recado.value = 'Não deu para guardar';
    }
  }

  Future<void> _mudouFora(AvisoDocumentos a) async {
    if (a.ids.isEmpty) return carrega();
    // o eco do que esta tela acabou de gravar não vira releitura
    final ids = [
      for (final id in a.ids)
        if (a.deFora || !_eco(id)) id,
    ];
    for (final id in ids) {
      if (_gravando.containsKey(id)) continue;
      final d = await nucleo!.documentos.le(Colecoes.obras, id);
      if (_morta || _gravando.containsKey(id)) continue;
      if (d == null) {
        if (_por.remove(id) == null) continue;
      } else {
        _por[id] = Titulo.doCorpo(id, d.corpo);
      }
      _emOrdem = null;
      _avisa(id, d == null ? Que.saiu : Que.dados, guarda: false);
    }
  }

  bool _eco(String id) {
    final n = _nossas[id] ?? 0;
    if (n == 0) return false;
    n == 1 ? _nossas.remove(id) : _nossas[id] = n - 1;
    return true;
  }

  bool _morta = false;
  @override
  void dispose() {
    _morta = true;
    if (_horaDaEstante != null) unawaited(_gravaEstante());
    unawaited(_avisos?.cancel());
    _ouvintes.clear();
    recado.dispose();
    super.dispose();
  }
}

const _meses = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];
const _semana = ['dom', 'seg', 'ter', 'qua', 'qui', 'sex', 'sáb'];

/// Datas do jeito que o design escreve, a partir de hoje.
extension DatasDaLoja on LojaEntretenimento {
  String mesCurto(DateTime d) => _meses[d.month - 1];
  String diaDaSemana(DateTime d) => _semana[d.weekday % 7];
  String dataCurta(DateTime d) =>
      '${d.day} ${mesCurto(d)}${d.year != hoje.year && faltam(d) > 60 ? ' ${d.year}' : ''}';
  String quando(DateTime d) => switch (faltam(d)) {
    0 => 'hoje',
    1 => 'amanhã',
    > 0 && < 7 => diaDaSemana(d),
    _ => dataCurta(d),
  };
  String emDias(DateTime d) => switch (faltam(d)) {
    0 => 'hoje',
    1 => 'amanhã',
    < 0 => dataCurta(d),
    < 60 => 'em ${faltam(d)} dias',
    final n => 'em ${(n / 30.4).round()} meses',
  };
}

extension EstreiasDaLoja on LojaEntretenimento {
  bool vem(Titulo o) => o.prox != null && faltam(o.prox!.data) >= 0;

  /// Ainda não estreou.
  bool breve(Titulo o) => vem(o) && o.prox!.texto == 'Estreia';
}
