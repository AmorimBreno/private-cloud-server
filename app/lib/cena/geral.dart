import 'dart:math' as math;
import 'dart:ui' show Rect;

import 'package:flutter/animation.dart' show Cubic;
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../movimento/mola.dart';
import 'arrumacao.dart';
import 'enfeite_contrato.dart';
import 'estante.dart' show ordenaPorZ;
import 'faces.dart';
import 'lente.dart';
import 'obra.dart';
import 'pontos.dart';
import 'tela3d.dart';

export 'arrumacao.dart' show Arrumacao, Pino, Secao, secaoDe;

const double gravidade = 2700;

/// Espessura da borda da frente de uma prateleira.
const double bordaGeral = 12;
const double _topo = 76, _depoisDeLendo = 76, _entrePrateleiras = 42;

/// Altura do título de um trecho e o respiro a mais quando o trecho muda.
const double alturaDoNome = 52;
const double _corte = 58;
const double _mx = 28, _mg = 18;
const double _entreVolumes = 1.6, _entreObras = 5;

const Cubic _encolhe = Cubic(.5, 0, .8, .4);

enum FiltroEstante { tudo, livros, mangas }

/// Como a arrumação nova chega: viajando, colada na largura, ou no arrasto.
enum Compasso { salta, segue, arrasta }

class _Livre {
  _Livre(double x, double y, double e, this.dx, this.dy)
    : x = MolaSolta(620, 46, x),
      y = MolaSolta(620, 46, y),
      e = MolaSolta(300, 30, e);
  final MolaSolta x, y, e;
  double g = 0, dx, dy;

  /// Caindo da bandeja num arco, sem mão: quanto já voou, em ms.
  double? voo;
  double x0 = 0, y0 = 0, e0 = 0;
}

/// As molas e a física de quem está à vista. Vem de uma reserva: rolar não
/// cria nem joga fora.
class _Vida {
  final MolaSolta x = MolaSolta(210, 28), fy = MolaSolta(150, 23);
  final MolaSolta vi = MolaSolta(150, 23), hv = MolaSolta(380, 34);
  final MolaSolta fo = MolaSolta(150, 21), ex = MolaSolta(300, 32);
  MolaSolta ap = MolaSolta(260, 30, 1);
  double al = 0, v = 0, th = 0, vt = 0, dir = 0, pico = 0, espera = 0;
  bool segura = false, viaja = false, mexe = false, manso = false;
  double? queda;

  void zera(Corpo c) {
    x
      ..x = x.alvo = c.xA
      ..v = 0;
    fy.x = fy.alvo = fy.v = 0;
    vi
      ..x = vi.alvo = c.deCapa ? 1 : 0
      ..v = 0;
    hv.x = hv.alvo = hv.v = 0;
    fo.x = fo.alvo = fo.v = 0;
    ex.x = ex.alvo = ex.v = 0;
    if (ap.k != 260) ap = MolaSolta(260, 30, 1);
    ap
      ..x = ap.alvo = 1
      ..v = 0;
    al = v = th = vt = dir = pico = espera = 0;
    segura = viaja = mexe = manso = false;
    queda = null;
  }
}

/// Um livro, um volume ou um enfeite da estante inteira.
class Corpo extends Caixa3D {
  Corpo(this.chave, this.id);
  @override
  final String chave;

  /// A obra (ou a chave do enfeite).
  final String id;
  EnfeiteNaEstante? posto;

  /// Medidas na tela da estante inteira.
  double altura = 0, largura = 0, grossura = 0;
  double peso = 1;
  double _nv = 0, _kk = 0, _ka = 0, _pf = 0;

  /// Onde mora: prateleira, linha de base, meio exato e meio no pixel.
  int i = -1;
  double lin = 0, cx = 0, xA = 0;
  bool deCapa = false;
  bool _novo = true, _nasce = false, _sai = false, oculto = false;
  _Vida? _v;
  _Livre? _livre;
  _PrVista? _pr;
  int _visto = 0;
  int _sem = 0;
  bool _ar = false;

  /// Enfeite tirado: quanto já encolheu, de 0 a 1.
  double? _sumiu;
  double tx = 0, ty = 0, tz = 0;

  bool get saindo => _sai;
  bool get naMao => _livre != null;
  bool get aVista => _v != null;

  void _pesa() {
    _pf = 1 / (.6 + .4 * peso);
    _nv = 19 * _pf;
    _kk = 130 / (.45 + .55 * peso);
    _ka = 2 * math.sqrt(_kk);
  }

  double _sorte() {
    if (_sem == 0) _sem = chave.length * 7919 + chave.codeUnitAt(0) * 104729;
    _sem = _sem * 48271 % 2147483647;
    return _sem / 2147483647;
  }
}

/// Um enfeite posto na estante e o lugar dele.
class EnfeiteNaEstante {
  EnfeiteNaEstante(this.chave, this.enfeite, this.secao, this.vaga, this.pino);
  final String chave;
  final Enfeite enfeite;

  /// A vaga da arrumação do design em que ele nasceu.
  Secao? secao;
  String? vaga;
  Pino? pino;
  late final Corpo corpo;
}

typedef _Lugar = ({Corpo c, double cx, bool capa});

class PrateleiraGeral {
  PrateleiraGeral(this.i, this.secao, this.k, this.y, this.x0, this.x1);
  final int i;
  final Secao secao;
  final int k;

  /// Linha de base, contada do alto da estante.
  final double y;
  final double x0, x1;
  bool lendo = false;
  bool get abre => k == 0 && secao != Secao.vazia;
  List<Grupo<_Lugar>> _gs = const [];
  final List<Corpo> corpos = [];
  bool temLivro = false;
}

class _PrVista {
  _PrVista(this.i);
  int i;
  int ger = -1;
  double y = 0, fyA = 0, alfa = 1;
  double? nasce;
  double idade = 0, yw = 0;
  bool fora = false;
  int rec = -1;
  final MolaSolta mira = MolaSolta(420, 36), foco = MolaSolta(420, 36);
  bool sombraFeita = false;
}

/// O que a mão está levando.
class _Leva {
  _Leva(this.u, this.c, this.cs, this.pinoAntes, this.x, this.y, this.bandeja);
  final String u;
  final Corpo c;
  final List<Corpo> cs;
  final Pino? pinoAntes;
  final bool bandeja;
  double x, y, vx = 0, w = 0, meio = 0;
  bool capa = false;
  Pino? pino;
  int i = -1;
  bool noLixo = false;
}

/// O que a pessoa arrumou à mão, para a estante voltar igual.
class MemoriaEstante {
  MemoriaEstante(this.seq, this.s, this.pinos, this.enfeites);
  factory MemoriaEstante.json(Map<String, dynamic> j) => MemoriaEstante(
    j['seq'] as int,
    (j['s'] as num).toDouble(),
    {
      for (final e in (j['pinos'] as Map<String, dynamic>).entries)
        e.key: Pino.json(e.value as Map<String, dynamic>),
    },
    [
      for (final e in j['enfeites'] as List)
        (
          chave: e['c'] as String,
          nome: e['n'] as String,
          secao: e['s'] == null ? null : Secao.values.byName(e['s'] as String),
          vaga: e['v'] as String?,
          pino: e['p'] == null
              ? null
              : Pino.json(e['p'] as Map<String, dynamic>),
        ),
    ],
  );
  final int seq;
  final double s;
  final Map<String, Pino> pinos;
  final List<
    ({String chave, String nome, Secao? secao, String? vaga, Pino? pino})
  >
  enfeites;

  Map<String, dynamic> json() => {
    'seq': seq,
    's': s,
    'pinos': {for (final e in pinos.entries) e.key: e.value.json()},
    'enfeites': [
      for (final e in enfeites)
        {
          'c': e.chave,
          'n': e.nome,
          if (e.secao != null) 's': e.secao!.name,
          if (e.vaga != null) 'v': e.vaga,
          if (e.pino != null) 'p': e.pino!.json(),
        },
    ],
  };
}

/// Um passo da arrumação escrita, já lido.
class _Passo {
  _Passo(String m)
    : quebra = m == '/',
      soLargo = m.startsWith('>'),
      vaga = m.contains('@') ? m.replaceFirst('>', '') : null,
      ids = m == '/' || m.contains('@')
          ? const []
          : [
              for (final s in m.split(' '))
                (
                  s.replaceAll(RegExp('[*>]'), ''),
                  s.endsWith('*'),
                  s.endsWith('>'),
                ),
            ];
  final bool quebra, soLargo;
  final String? vaga;
  final List<(String, bool, bool)> ids;
}

/// A estante inteira, como em "Livros A" do design: onde cada coisa mora, a
/// rolagem, o peso dos livros e o que a mão faz com eles.
///
/// Só existe conta para as prateleiras à vista. As medidas daqui são da tela;
/// na hora de escrever as faces tudo vai para a escala da prateleira aberta,
/// a mesma do mergulho.
class EstanteGeral {
  EstanteGeral({
    required double w,
    required double h,
    List<Obra> obras = const [],
    this.arrumacao = const {},
    this.loja,
    this.calmo = false,
    this.filtro = FiltroEstante.tudo,
    MemoriaEstante? memoria,
  }) : larg = w,
       alto = h {
    for (final e in arrumacao.entries) {
      _passos[e.key] = [for (final m in e.value) _Passo(m)];
    }
    _guarda(obras);
    if (memoria != null) {
      _seq = memoria.seq;
      _pinos.addAll(memoria.pinos);
      for (final e in memoria.enfeites) {
        poeEnfeite(e.nome, secao: e.secao, vaga: e.vaga, pino: e.pino);
      }
    } else {
      for (final e in _passos.entries) {
        for (final p in e.value) {
          final v = p.vaga,
              n = v == null ? null : _especie(v.substring(1), loja);
          if (n != null) poeEnfeite(n, secao: e.key, vaga: v);
        }
      }
    }
    compoe(Compasso.segue);
    _pronto = true;
    if (memoria != null) {
      s = alvoS = prende(memoria.s, 0, math.max(0, fim - alto * .5));
      _entrou = true;
    } else {
      _entrou = calmo;
    }
  }

  final Arrumacao arrumacao;
  final LojaDeEnfeites? loja;
  bool calmo;
  FiltroEstante filtro;
  double larg, alto;
  late Lente lente;

  /// Altura do livro mais alto, na tela.
  double u = 200;
  double _d = 1980, horizonte = 106, _zf = 54, _k = 1.03, _em = 22;
  double escala = 2.5;
  bool dormindo = false;

  /// Alguém mexeu numa obra pela estante.
  void Function(Obra antes, Obra depois)? aoMudar;

  /// Quanto a borda da frente é maior que o fundo da prateleira.
  double get crescimento => _k;

  /// O lugar de [c] na tela, sem o balanço.
  Rect caixaDe(Corpo c) {
    final w = _largNaTela(c), b = c._v;
    final x = b == null ? c.xA : b.x.x + b.ex.x, y = c.lin - s;
    return Rect.fromLTRB(x - w / 2, y - c.altura, x + w / 2, y);
  }

  /// Quanto a borda da frente fica abaixo da linha [y] de uma prateleira.
  double descida(double y) => (y - horizonte) * (_k - 1);

  /// Precisa de quadros.
  void Function()? aoAcordar;
  DateTime Function() hoje = DateTime.now;
  void _acorda() => aoAcordar?.call();

  final Map<Secao, List<_Passo>> _passos = {};
  final Map<String, Corpo> _corpos = {};
  final Map<String, Obra> _porId = {};
  final Map<Situacao, List<Obra>> _porSituacao = {
    for (final s in Situacao.values) s: <Obra>[],
  };
  final List<EnfeiteNaEstante> enfeites = [];
  final Map<String, Pino> _pinos = {};
  final Map<String, Obra> _antes = {};
  List<Obra> _obras = const [];
  List<PrateleiraGeral> _p = const [];
  int _vazia = 0, _usadas = 0, _geracao = 0, _marca = 0, _seq = 0;
  final Map<Secao, (int, Map<String, int>)> _linhasDe = {};
  Map<int, int> _indice = {};
  bool _pronto = false, _entrou = false;
  _Leva? _leva;
  String? _chegando;

  final List<Corpo> _vivos = [], _saindo = [];
  final List<_Vida> _reserva = [];
  final Map<int, _PrVista> _prs = {};
  final List<_PrVista> _idas = [];
  final Map<int, MolaSolta> _frs = {};
  final Set<int> _chegam = {};
  final List<_Hora> _horas = [];

  /// Muda quando alguma coisa troca de lugar: a prateleira aberta confere por
  /// aqui se a fila dela ainda vale.
  int get geracao => _geracao;
  List<PrateleiraGeral> get prateleiras => _p;
  Iterable<Corpo> get vivos => _vivos;
  Obra? obra(String id) => _porId[id];
  int get total => _obras.where(_passa).length;
  int quantas(Secao s) => _porSituacao[Situacao.values[s.index]]!.length;
  bool get arrastando => _leva != null;
  bool get levandoEnfeite => _leva?.c.posto != null;
  bool get noLixo => _leva?.noLixo ?? false;

  bool _passa(Obra o) =>
      filtro == FiltroEstante.tudo ||
      o.manga == (filtro == FiltroEstante.mangas);

  void _guarda(List<Obra> obras) {
    _obras = obras;
    _porId.clear();
    for (final l in _porSituacao.values) {
      l.clear();
    }
    for (final o in obras) {
      _porId[o.id] = o;
      if (_passa(o)) _porSituacao[o.situacao]!.add(o);
    }
  }

  void depois(double ms, void Function() faz) {
    _horas.add(_Hora(ms, faz));
    _acorda();
  }

  // ---------- quem é quem

  void _mede(Corpo c) {
    final o = c.obra;
    if (o == null) {
      final n = c.enfeite!, k = u / 206;
      c
        ..altura = n.tamanho.height * k
        ..largura = c.grossura = n.tamanho.width * k
        ..peso = prende(n.peso, .3, 2.2);
      final e = escala;
      c
        ..w = c.largura * e
        ..h = c.altura * e
        ..t = c.altura * .3 * e;
    } else {
      final e = o.espessura(c.volume);
      c
        ..altura = arredonda(u * o.altura)
        ..largura = arredonda(arredonda(u * o.altura) * 2 / 3)
        ..grossura = arredonda(arredonda(u * o.altura) * e)
        ..peso = o.manga ? .72 : prende(.55 + o.paginas / 600, .6, 1.7);
      // Na escala da prateleira aberta, para o mergulho não trocar medida.
      c.h = arredonda(lente.livro * o.altura);
      c.w = arredonda(c.h * 2 / 3);
      c.t = arredonda(c.h * e);
    }
    c._pesa();
  }

  Corpo _corpo(Obra o, int volume) {
    final k = volume == 0 ? o.id : '${o.id}:$volume';
    var c = _corpos[k];
    if (c == null || (c._sai && c._v == null)) {
      if (c != null) _some(c);
      c = _corpos[k] = Corpo(k, o.id)
        ..obra = o
        ..volume = volume;
      _mede(c);
    } else if (!identical(c.obra, o)) {
      c.obra = o;
    }
    return c;
  }

  /// As espécies que uma estante destas põe nas prateleiras ao abrir.
  static List<String> especiesEm(
    Arrumacao arrumacao,
    MemoriaEstante? memoria,
    LojaDeEnfeites loja,
  ) => {
    if (memoria != null)
      for (final e in memoria.enfeites) e.nome
    else
      for (final l in arrumacao.values)
        for (final m in l)
          if (_Passo(m).vaga case final v?) ?_especie(v.substring(1), loja),
  }.toList();

  static String? _especie(String n, LojaDeEnfeites? loja) {
    for (final e in loja?.nomes ?? const <String>[]) {
      if (e.startsWith(n)) return e;
    }
    return null;
  }

  EnfeiteNaEstante? poeEnfeite(
    String nome, {
    Secao? secao,
    String? vaga,
    Pino? pino,
  }) {
    final n = loja?.cria(nome, calmo: calmo);
    if (n == null) return null;
    final e = EnfeiteNaEstante('@$nome${++_seq}', n, secao, vaga, pino);
    e.corpo = Corpo(e.chave, e.chave)
      ..enfeite = n
      ..chaveEnfeite = e.chave
      ..posto = e;
    if (_pronto) _mede(e.corpo);
    _corpos[e.chave] = e.corpo;
    enfeites.add(e);
    return e;
  }

  MemoriaEstante memoria() => MemoriaEstante(
    _seq,
    alvoS,
    {..._pinos},
    [
      for (final e in enfeites)
        (
          chave: e.chave,
          nome: e.enfeite.nome,
          secao: e.secao,
          vaga: e.vaga,
          pino: e.pino,
        ),
    ],
  );

  // ---------- quem fica onde

  static final double _cg = math.cos(giroDeCapa * rad),
      _sg = math.sin(-giroDeCapa * rad);

  /// Largura na tela de um livro que mostra a capa.
  double _largDeCapa(Corpo c) => c.largura * _cg + c.grossura * _sg;
  double _largNaTela(Corpo c) => c.obra == null
      ? c.largura
      : c.deCapa
      ? _largDeCapa(c)
      : c.grossura;

  double get largTampo => larg - _mx * 2;
  double get _passoB => _em + bordaGeral + u;
  double get _passoR => _entrePrateleiras + _passoB;

  /// Uma coleção mais larga que a prateleira mostra os volumes em volta do que
  /// se está lendo; a prateleira aberta tem todos.
  (int, int) _volumesQueCabem(Obra o, bool capa) {
    final n = o.volumes;
    if (n == null) return (0, 0);
    final c = _corpo(o, o.volumeAtual.clamp(1, n));
    final frente = capa ? _largDeCapa(c) + 8 : 0;
    final av = largTampo - 2 * _mg;
    final m = ((av - frente) / (c.grossura + _entreVolumes)).floor();
    if (m >= n) return (1, n);
    final q = math.max(1, m), de = (c.volume - q ~/ 2).clamp(1, n - q + 1);
    return (de, de + q - 1);
  }

  Grupo<_Lugar> _gFila(List<(Obra, bool)> lista) {
    var x = 0.0;
    Obra? ult;
    var ultFrente = false;
    final its = <_Lugar>[];
    for (final (o, capa) in lista) {
      final (de, ate) = _volumesQueCabem(o, capa);
      for (var v = de; v <= ate; v++) {
        final c = _corpo(o, v), frente = capa && (v == 0 || v == o.volumeAtual);
        final w = frente ? _largDeCapa(c) : c.grossura;
        if (ult != null) {
          x += identical(ult, o)
              ? (frente || ultFrente ? 4 : _entreVolumes)
              : _entreObras;
        }
        its.add((c: c, cx: x + w / 2, capa: frente));
        x += w;
        ult = o;
        ultFrente = frente;
      }
    }
    return Grupo(x, its, [for (final (o, _) in lista) o.id]);
  }

  Grupo<_Lugar> _gEnfeite(EnfeiteNaEstante e) {
    final c = e.corpo;
    if (!identical(_corpos[c.chave], c)) {
      _corpos[c.chave] = c
        .._sai = false
        .._novo = true;
      c._v?.ap.alvo = 1;
    }
    return Grupo(
      c.largura,
      [(c: c, cx: c.largura / 2, capa: false)],
      [e.chave],
      enfeite: true,
    );
  }

  (List<Grupo<_Lugar>>, int) _secao(Secao sec, List<Obra> os) {
    final naMao = _leva?.u;
    final livres = <String, Obra>{
      for (final o in os)
        if (o.id != naMao && !_pinos.containsKey(o.id)) o.id: o,
    };
    final en = [
      for (final e in enfeites)
        if (e.pino == null && e.secao == sec && e.chave != naMao) e,
    ];
    final largo = largTampo / u > 6.1, todos = _passos[sec] ?? const <_Passo>[];
    final gs = <Grupo<_Lugar>>[], sobra = <Obra>[], naLista = <String>{};
    for (final m in todos) {
      if (m.soLargo && !largo) continue;
      for (final (id, _, _) in m.ids) {
        naLista.add(id);
      }
    }
    for (final o in livres.values) {
      if (!naLista.contains(o.id)) sobra.add(o);
    }
    if (sec == Secao.fim) {
      // Acabou de terminar: chega na frente.
      final ordem = [
        for (var i = 0; i < sobra.length; i++)
          (sobra[i].terminadaEm?.millisecondsSinceEpoch ?? 0, i),
      ]..sort((a, b) => a.$1 != b.$1 ? b.$1.compareTo(a.$1) : a.$2 - b.$2);
      for (final (_, i) in ordem) {
        gs.add(_gFila([(sobra[i], true)]));
      }
    }
    var quebra = 0;
    final postos = <EnfeiteNaEstante>{};
    for (final m in todos) {
      if (m.soLargo && !largo) continue;
      if (m.quebra) {
        quebra++;
        continue;
      }
      Grupo<_Lugar>? g;
      if (m.vaga != null) {
        for (final e in en) {
          if (e.vaga == m.vaga && postos.add(e)) {
            g = _gEnfeite(e);
            break;
          }
        }
      } else {
        final l = [
          for (final (id, capa, capaSeLargo) in m.ids)
            if (livres[id] case final o?)
              (o, sec == Secao.andamento || capa || (largo && capaSeLargo)),
        ];
        if (l.isNotEmpty) g = _gFila(l);
      }
      if (g != null) gs.add(g..quebra = quebra);
    }
    if (sec != Secao.fim) {
      for (final o in sobra) {
        gs.add(_gFila([(o, true)])..quebra = quebra);
      }
    }
    for (final e in en) {
      if (postos.contains(e)) continue;
      final soLargo = todos.any((m) => m.soLargo && m.vaga == e.vaga);
      if (largo || !soLargo) gs.add(_gEnfeite(e)..quebra = quebra);
    }
    if (filtro != FiltroEstante.tudo) {
      // Com filtro, enfeite não passa do número de livros.
      var cabem = math.max(1, gs.where((g) => !g.enfeite).length);
      return (
        [
          for (final g in gs)
            if (!g.enfeite || cabem-- > 0) g,
        ],
        0,
      );
    }
    return (gs, quebra);
  }

  Grupo<_Lugar>? _grupoDoPino(String id, Pino p) {
    Grupo<_Lugar>? g;
    if (id.startsWith('@')) {
      for (final e in enfeites) {
        if (e.chave == id) g = _gEnfeite(e);
      }
    } else if (_porId[id] case final o? when _passa(o)) {
      g = _gFila([(o, o.lendo || p.capa)]);
    }
    return g
      ?..fr = p.fr
      ..k = p.k;
  }

  List<Grupo<_Lugar>> _doPino(Secao sec) {
    final l = _leva;
    final r = <Grupo<_Lugar>>[];
    var tem = false;
    void poe(String id, Pino p) {
      if (p.secao != sec || (l != null && p.cheia && id == l.u)) return;
      final g = _grupoDoPino(id, p);
      if (g == null) return;
      if (id == l?.u) tem = true;
      r.add(g);
    }

    // Obra que mudou de situação já perdeu o pino do trecho antigo.
    for (final e in _pinos.entries) {
      final o = _porId[e.key];
      if (o == null) continue;
      if (sec != Secao.vazia && secaoDe(o.situacao) != sec) continue;
      if (l != null && l.u == e.key && l.pino == null) continue;
      poe(e.key, e.value);
    }
    for (final e in enfeites) {
      if (e.pino != null) poe(e.chave, e.pino!);
    }
    final p = l?.pino;
    if (!tem && p != null) poe(l!.u, p);
    return r;
  }

  void _medidas() {
    double r = math.min(alto * .212, larg < 900 ? larg * .19 : 1e4);
    if (alto > 600 && alto < 900) {
      r = math.min(r, (alto - _topo - 120 - 3 * (bordaGeral + 21)) / 3);
    }
    // Três prateleiras inteiras à vista; em painel baixo e largo, livros
    // maiores para encher a largura.
    final un = arredonda(
      prende(math.max(r, math.min(largTampo / 7.4, alto * .25)), 118, 250),
    );
    lente = Lente(larg, alto);
    _d = lente.foco;
    final mudou = un != u || escala != lente.livro / un || !_pronto;
    u = un;
    escala = lente.livro / u;
    horizonte = arredonda(alto * .13);
    _zf = lente.zFrente / escala;
    _k = _d / (_d - _zf);
    _em = ((alto - horizonte) * (_k - 1)).ceilToDouble();
    if (mudou) _corpos.values.forEach(_mede);
  }

  int _nome(List<PrateleiraGeral> p, int vazia, int i) => i < p.length
      ? p[i].secao.index * 1000000 + p[i].k
      : Secao.vazia.index * 1000000 + i - vazia;

  int? _ondeEsta(int nome) {
    const v = 3 * 1000000;
    return nome >= v ? _vazia + nome - v : _indice[nome];
  }

  /// Refaz a arrumação.
  void compoe(Compasso modo) {
    if (modo != Compasso.segue || !_pronto) {
      if (!_pronto) _medidas();
    } else {
      _medidas();
    }
    _geracao++;
    final velho = _p, vaziaV = _vazia, l = _leva;
    final nova = <PrateleiraGeral>[];
    var y = 0.0;
    PrateleiraGeral poe(Secao sec, int k, List<Grupo<_Lugar>> gs) {
      final ant = nova.isEmpty ? null : nova.last;
      final abre = k == 0 && sec != Secao.vazia;
      y += ant == null
          ? _topo + u
          : (ant.lendo ? _depoisDeLendo : _entrePrateleiras) +
                _passoB +
                (abre ? _corte : 0);
      if (abre) y += alturaDoNome;
      final p = PrateleiraGeral(
        nova.length,
        sec,
        k,
        y,
        _mx + _mg,
        _mx + largTampo - _mg,
      ).._gs = gs;
      p.lendo =
          sec == Secao.andamento &&
          gs.any((g) => !g.enfeite && g.donos.any((d) => _porId[d]!.lendo));
      nova.add(p);
      return p;
    }

    final av = largTampo - _mg * 2;
    for (var si = 0; si < 3; si++) {
      final sec = Secao.values[si];
      final (gs, quebras) = _secao(sec, _porSituacao[Situacao.values[si]]!);
      final pg = _doPino(sec);
      if (gs.isEmpty && pg.isEmpty) {
        _linhasDe.remove(sec);
        continue;
      }
      bool cabe(List<int?> r, int n) {
        final soma = List.filled(n, 0.0);
        for (var i = 0; i < gs.length; i++) {
          final k = r[i];
          if (k != null && k < n) soma[k] += math.min(gs[i].w, av) + vaoGrupos;
        }
        for (final g in pg) {
          soma[math.min(g.k, n - 1)] += g.w + vaoGrupos;
        }
        return soma.every((s) => s - vaoGrupos <= av + 1);
      }

      final antes = _linhasDe[sec];
      var n = 1, ok = false;
      List<int?>? r;
      if (antes != null) {
        r = [
          for (final g in gs)
            g.donos
                .map((d) => antes.$2[d])
                .firstWhere((x) => x != null, orElse: () => null),
        ];
        if (_chegando != null) {
          final j = gs.indexWhere((g) => g.donos.contains(_chegando));
          if (j >= 0 && r[j] == null) {
            for (var a = 0; a < antes.$1; a++) {
              r[j] = sec == Secao.fim ? a : antes.$1 - 1 - a;
              if (cabe(r, antes.$1)) break;
              r[j] = null;
            }
          }
        }
        if (r.every((x) => x != null) && (l != null || cabe(r, antes.$1))) {
          ok = true;
          n = antes.$1;
        }
      }
      if (!ok || (l == null && n > 1)) {
        final ws = [for (final g in gs) math.min(g.w, av)];
        final m0 = menosLinhas(ws, av, vaoGrupos);
        for (var m = m0; ; m++) {
          List<int?> t = reparte(ws, m, vaoGrupos);
          if (quebras > 0 && m == quebras + 1) {
            final q = [for (final g in gs) g.quebra];
            if (cabe(q, m)) t = q;
          }
          final coube = cabe(t, m);
          if (coube || m > m0 + 8) {
            if (!ok || m < n) {
              r = t;
              n = m;
            }
            break;
          }
        }
      }
      final de = <String, int>{};
      final linhas = List.generate(n, (_) => <Grupo<_Lugar>>[]);
      for (var i = 0; i < gs.length; i++) {
        final k = r![i]!;
        for (final d in gs[i].donos) {
          de[d] = k;
        }
        linhas[k].add(gs[i]);
      }
      _linhasDe[sec] = (n, de);
      for (final g in pg) {
        linhas[math.min(g.k, n - 1)].add(g);
      }
      for (var k = 0; k < n; k++) {
        poe(sec, k, linhas[k]);
      }
    }
    // Prateleiras vazias: sempre mais uma.
    final cheias = nova.length;
    final soltos = _doPino(Secao.vazia);
    final ult = soltos.fold(0, (m, g) => math.max(m, g.k + 1));
    for (var k = 0; k < math.max(ult, 1); k++) {
      poe(Secao.vazia, k, [
        for (final g in soltos)
          if (g.k == k) g,
      ]);
    }
    _usadas = cheias + ult;
    _p = nova;
    _vazia = cheias;
    _indice = {for (var i = 0; i < cheias; i++) _nome(nova, cheias, i): i};
    _casa(velho, vaziaV, modo);
    _marca++;
    for (final p in nova) {
      _poeNaLinha(p, modo, velho);
    }
    List<Corpo>? some;
    for (final c in _corpos.values) {
      if (c._visto == _marca || c._livre != null || c._sai) continue;
      c._sai = true;
      if (c._v == null) {
        (some ??= []).add(c);
      } else {
        c._v!.hv.alvo = 0;
        _saindo.add(c);
        _despede(c, _novoI, _foi);
      }
    }
    some?.forEach(_some);
    final h = _hover;
    if (h != null && (h._sai || h._v == null)) _hover = null;
    _acorda();
  }

  void _poeNaLinha(
    PrateleiraGeral p,
    Compasso modo,
    List<PrateleiraGeral> velho,
  ) {
    p._gs = distribui(p._gs, p.x0, p.x1, margem: _mx, largura: largTampo, u: u);
    p.corpos.clear();
    p.temLivro = false;
    for (final g in p._gs) {
      final x = g.x - g.w / 2;
      for (final t in g.itens) {
        t.c._visto = _marca;
        p.corpos.add(t.c);
        if (t.c.obra != null) p.temLivro = true;
        _alvo(t.c, p, x + t.cx, t.capa, modo, velho);
      }
    }
  }

  // ---- a prateleira tem nome (trecho e ordem) e mola, a mesma dos livros:
  // ela e o que está em cima descem coladas.

  Map<int, int> _novoI = {};
  Map<int, _PrVista> _foi = {};

  double _yDe(int i) =>
      i < _p.length ? _p[i].y : _p.last.y + (i - _p.length + 1) * _passoR;

  double _desvio(int i) =>
      _frs.isEmpty ? 0 : _frs[_nome(_p, _vazia, i)]?.x ?? 0;

  void _casa(List<PrateleiraGeral> velho, int vz, Compasso modo) {
    _novoI = {};
    _foi = {};
    if (velho.isEmpty) return;
    var total = velho.length;
    for (final i in _prs.keys) {
      if (i + 1 > total) total = i + 1;
    }
    _chegam.clear();
    double de(int i) => i < velho.length
        ? velho[i].y
        : velho.last.y + (i - velho.length + 1) * _passoR;
    final nI = math.max(_p.length, total);
    final seco = modo == Compasso.segue || calmo || dormindo || !_pronto;
    if (seco) _frs.clear();
    final antes = seco ? null : <int>{};
    for (var i = 0; i < total; i++) {
      final nome = _nome(velho, vz, i), j = _ondeEsta(nome);
      antes?.add(nome);
      if (j == null || j >= nI) continue;
      _novoI[i] = j;
      if (seco) continue;
      final m = _frs[nome];
      final y0 = de(i) + (m?.x ?? 0), y1 = _yDe(j), d = y0 - y1;
      if (d.abs() < .5 || (!_naTela(y0) && !_naTela(y1))) {
        if (m != null && d.abs() < .5) continue;
        _frs.remove(nome);
        continue;
      }
      (_frs[nome] ??= MolaSolta(150, 23))
        ..x = d
        ..alvo = 0;
    }
    if (!seco) {
      for (var i = 0; i < _vazia; i++) {
        final nome = _nome(_p, _vazia, i);
        if (!antes!.contains(nome)) _chegam.add(nome);
      }
    }
    final velhas = _prs.values.toList();
    _prs.clear();
    for (final r in velhas) {
      final j = _novoI[r.i];
      if (j != null) {
        r.i = j;
        _prs[j] = r;
        continue;
      }
      _foi[r.i] = r..fora = true;
      if (seco) continue;
      r
        ..yw = de(r.i) + r.fyA
        ..idade = 0;
      _idas.add(r);
    }
    for (final c in _saindo) {
      if (c._pr == null) _despede(c, _novoI, _foi);
    }
    _mira = -1;
  }

  /// Quem está saindo continua na prateleira em que estava: acompanha se ela
  /// andou, ou fica com ela se ela também sai.
  void _despede(Corpo c, Map<int, int> novoI, Map<int, _PrVista> foi) {
    final v = c._v!;
    v.ap = MolaSolta(520, 42, v.ap.x)
      ..v = v.ap.v
      ..alvo = 0;
    final j = novoI[c.i];
    if (j != null) {
      final y = _yDe(j), d = c.lin + v.fy.x - y;
      c
        ..lin = y
        ..i = j;
      if (!calmo && d.abs() < alto * 2) v.fy.x = d;
    } else {
      c._pr = foi[c.i] ?? _PrVista(-1);
      c.lin += v.fy.x;
      v.fy.x = v.fy.alvo = v.fy.v = 0;
      c.i = -1;
    }
  }

  void _alvo(
    Corpo c,
    PrateleiraGeral p,
    double cx,
    bool capa,
    Compasso modo,
    List<PrateleiraGeral> velho,
  ) {
    final x = c.obra != null && !capa
        ? arredonda(cx - c.grossura / 2) + c.grossura / 2
        : arredonda(cx);
    final dantes = c.xA;
    var v = c._v;
    if (c._sai) {
      c
        .._sai = false
        .._pr = null;
      _saindo.remove(c);
      if (v != null) {
        v.ap = MolaSolta(260, 30, v.ap.x)
          ..v = v.ap.v
          ..alvo = 1;
      }
    }
    c
      ..cx = cx
      ..xA = x
      ..deCapa = capa;
    v?.vi.alvo = capa ? 1 : 0;
    if (c._novo) {
      c
        .._novo = false
        ..i = p.i
        ..lin = p.y;
      if (v != null) v.x.x = v.x.alvo = x;
      if (_pronto && c._livre == null) c._nasce = true;
      return;
    }
    v?.x.alvo = x;
    if (c._livre != null) {
      c
        ..i = p.i
        ..lin = p.y;
      return;
    }
    if (modo == Compasso.segue && c.i == p.i) {
      if (v != null) v.x.x += x - dantes;
      c.lin = p.y;
      return;
    }
    if (c.lin != p.y) {
      // Muda de prateleira: o próprio item viaja.
      final antiga = c.i >= 0 && c.i < velho.length ? velho[c.i] : null;
      final mesma =
          antiga != null && antiga.secao == p.secao && antiga.k == p.k;
      final d = c.lin + (v?.fy.x ?? 0) - p.y, y0 = c.lin;
      c
        ..lin = p.y
        ..i = p.i;
      if (modo == Compasso.segue && mesma) {
        v?.fy.x = 0;
        return;
      }
      if (v == null) {
        // Fora da vista antes e depois: já está lá.
        if (calmo || (!_naTela(y0) && !_naTela(p.y))) return;
        v = _poeVida(c)..x.x = dantes;
        v.x.alvo = x;
      }
      if (mesma && d.abs() > 1) {
        v.fy.x = d;
      } else {
        v.fy.x = d;
        v.segura = v.viaja = true;
      }
    } else {
      c.i = p.i;
      if (v != null &&
          (x - v.x.x).abs() > 5 &&
          v.al < 1 &&
          !calmo &&
          modo != Compasso.arrasta) {
        v.v = math.max(v.v, 130 + 50 * c._sorte());
      }
    }
  }

  // ---------- à vista

  _Vida _poeVida(Corpo c) {
    final v = _reserva.isEmpty ? _Vida() : _reserva.removeLast();
    v.zera(c);
    c._v = v;
    _vivos.add(c);
    return v;
  }

  void _monta(Corpo c) {
    final v = _poeVida(c);
    if (c._nasce) {
      c._nasce = false;
      if (!calmo) {
        v.ap.x = 0;
        v.espera = prende((c.xA - _mx - _mg) / larg, 0, 1) * 90;
        v.al = 16;
      }
    }
    if (!_entrou) {
      v
        ..ap.x = 0
        ..espera = 1e9;
      return;
    }
    if (v.espera <= 0 && !calmo) v.al = c._nv * suave((this.v - 90) / 1700);
  }

  void _tiraVida(Corpo c) {
    final v = c._v;
    if (v == null) return;
    _reserva.add(v);
    c._v = null;
    c._pr = null;
  }

  void _some(Corpo c) {
    _tiraVida(c);
    if (identical(_corpos[c.chave], c)) _corpos.remove(c.chave);
  }

  // ---------- rolagem

  double s = 0, v = 0, alvoS = 0;
  double _om = 17, _af = 0, _vf = 0, _sobe = 0, _freio = 0, _larga = 0;
  final MolaSolta _aperto = MolaSolta(240, 29);
  bool _puxando = false;

  bool _naTela(double y) => y - s > -60 && y - s < alto + u + 70;

  /// Linha de base da última prateleira usada.
  double get fim => _yDe(math.max(0, _usadas - 1));
  void vai(double y, [double suavidade = 17]) {
    alvoS = math.max(0, y);
    _om = suavidade;
    _acorda();
  }

  void rola(double d) => vai(alvoS + d);
  void inicio() => vai(0, 10);
  void ate() => vai(fim - alto * .6, 10);
  void vaiPara(int i, {bool forca = false}) {
    final y = _yDe(i), t = y - s;
    if (forca || t < u + 40 || t > alto - 60) {
      vai(y - math.max(u + 90, alto * .58), 9);
    }
  }

  /// Passou de metade da última prateleira: convida a voltar.
  bool get longeDosLivros => s > fim - u * .4;

  /// Tamanho e lugar do dedo da barra, numa trilha de altura [h], e quanto a
  /// estante anda por pixel dele.
  ({double a, double y, double f}) barra(double h) {
    final tot = math.max(fim + _passoR * 1.6, s + alto * 1.25);
    final a = math.max(34.0, h * alto / tot);
    return (
      a: arredonda(a),
      y: (h - a) * s / math.max(1, tot - alto),
      f: (tot - alto) / (h - a),
    );
  }

  void _corpoAnda(Corpo c, _Vida b, double h, double sq) {
    if (c._livre != null) {
      b.mexe = true;
      return;
    }
    if (b.espera > 0) {
      b.espera -= h * 1000;
      b.mexe = true;
      return;
    }
    if (b.al == 0 &&
        b.v <= 0 &&
        !b.segura &&
        b.th == 0 &&
        b.vt == 0 &&
        sq == 0 &&
        (_freio * .3 + _larga * .1) * c._pf <= gravidade) {
      b.v = 0;
      b.mexe = false;
      return;
    }
    double a;
    if (b.segura) {
      a = -120 * (b.al - 24) - 21 * b.v;
      if (b.fy.x.abs() < 15 && (b.x.x - b.x.alvo).abs() < 16) b.segura = false;
    } else {
      final ex = b.al - c._nv * 1.15;
      a =
          -gravidade * (1 - sq) +
          sq * (c._kk * (c._nv * _sobe - b.al) - c._ka * b.v) +
          (_freio * .3 + _larga * .1) * c._pf;
      if (ex > 0) a -= ex * 260 + math.max(0, b.v) * 26;
      if (a < -gravidade) a = -gravidade;
    }
    if (b.al <= 1e-4 && b.v <= 0 && !b.segura && a <= 0) {
      b.al = b.v = 0;
    } else {
      b.v += a * h;
      b.al += b.v * h;
      if (b.al > b.pico) {
        if (b.pico < 1.2 && b.al >= 1.2) {
          final r = c._sorte();
          b.dir = r < .42 ? 0 : (r < .71 ? -1 : 1) * (.55 + c._sorte() * .75);
        }
        b.pico = b.al;
      }
      if (b.al <= 0) {
        final imp = -b.v;
        b.al = 0;
        if (imp > 0) {
          b.v = imp > 75
              ? imp * (.25 + .09 * (1 - prende(c.peso, 0, 1.4) / 1.4))
              : 0;
          if (b.pico > 2.5) _pousou(c, b, imp);
          b.pico = 0;
        }
      }
    }
    // No ar inclina um nada; no chão balança apoiado no canto de baixo.
    if (c.obra != null && !c.deCapa) {
      b.th = b.vt = 0;
    } else if (b.al > .15) {
      final to = b.dir * 1.25 * rad * prende(b.al / 11, 0, 1);
      b.vt += (-85 * (b.th - to) - 16 * b.vt) * h;
      b.th += b.vt * h;
    } else if (b.th != 0 || b.vt != 0) {
      final an = b.th;
      b.vt += -(b.th != 0 ? b.th : b.vt).sign * 9 * h;
      b.th += b.vt * h;
      if (an * b.th < 0 || b.th == 0) b.vt *= .48;
      if (b.vt.abs() < .05 && b.th.abs() < .0012) b.th = b.vt = 0;
    }
    b.th = prende(b.th, -.032, .032);
    b.mexe = b.al > 0 || b.v != 0 || b.th != 0 || b.vt != 0 || b.segura;
  }

  void _pousou(Corpo c, _Vida b, double imp) {
    final n = c.enfeite;
    if (n == null) return;
    final f =
        b.queda ??
        (b.manso
            ? .15
            : prende((imp - 205) / 270 + (c._sorte() - .5) * .32, 0, 1));
    b
      ..manso = false
      ..queda = null;
    n.pousa(f);
  }

  bool _anda(MolaSolta m, double ms, double e) {
    if (m.x == m.alvo && m.v == 0) return false;
    if (calmo) {
      m
        ..x = m.alvo
        ..v = 0;
      return false;
    }
    m.passo(ms);
    if ((m.x - m.alvo).abs() < e && m.v.abs() < e * 30) {
      m
        ..x = m.alvo
        ..v = 0;
      return false;
    }
    return true;
  }

  final List<int> _visiveis = [];

  int _primeira(double lo) {
    if (lo > _p.last.y) {
      return _p.length + ((lo - _p.last.y) / _passoR).ceil() - 1;
    }
    var a = 0, b = _p.length - 1;
    while (a < b) {
      final m = (a + b) >> 1;
      if (_p[m].y < lo) {
        a = m + 1;
      } else {
        b = m;
      }
    }
    return a;
  }

  /// Anda [ms] milissegundos. `false` quando nada mais se mexe.
  bool passo(double ms) {
    if (!(ms > 0) || dormindo) return !dormindo;
    var mexe = _puxando;
    for (var i = 0; i < _horas.length; i++) {
      final h = _horas[i];
      if ((h.ms -= ms) > 0) continue;
      _horas.removeAt(i--);
      h.faz();
    }
    if (_horas.isNotEmpty) mexe = true;
    if (brilhos.isNotEmpty) {
      _brilha(ms);
      mexe = true;
    }
    if (_leva != null) {
      _arrasto(ms);
      mexe = true;
    }
    if (_voando.isNotEmpty) {
      _voa(ms);
      mexe = true;
    }
    for (var j = 0; j < _sumindo.length; j++) {
      final (c, e) = _sumindo[j];
      final t = c._sumiu! + ms / 190;
      c._sumiu = math.min(1, t);
      mexe = true;
      if (t < 1) continue;
      _sumindo.removeAt(j--);
      _vivos.remove(c);
      _tiraVida(c);
      aoTirar?.call(e);
    }
    if (calmo) {
      s = alvoS;
      v = 0;
    } else {
      for (var t = ms; t > 0; t -= 4) {
        final h = math.min(4.0, t) / 1000;
        final a = _om * _om * (alvoS - s) - 2 * _om * v;
        v += a * h;
        s += v * h;
        _af += (a - _af) * math.min(1, h / .022);
        _vf += (v - _vf) * math.min(1, h / .05);
        if ((alvoS - s).abs() < .3 && v.abs() < 6) {
          s = alvoS;
          v = 0;
        }
        _sobe = suave((_vf - 80) / 1900);
        _freio = v > 0 && _af < 0 ? math.min(-_af, 14000) : 0;
        _larga = v < 0 && _af < 0 ? math.min(-_af, 30000) : 0;
        final sq = suave(_sobe * 12);
        for (var i = 0; i < _vivos.length; i++) {
          final c = _vivos[i];
          _corpoAnda(c, c._v!, h, sq);
        }
      }
    }
    if (s != alvoS) mexe = true;
    if (v == 0) {
      _af *= .5;
      if (_vf.abs() < 1) {
        _vf = _sobe = _freio = _larga = 0;
      } else {
        _vf *= .8;
        mexe = true;
      }
    }
    _aperto.alvo = prende(
      (v < 0 ? -v / 2600 + math.max(0, _af) / 30000 : 0) +
          (v > 0 ? math.max(0, _af) / 90000 : 0),
      0,
      1,
    );
    if (_anda(_aperto, ms, .004)) mexe = true;
    if (_prateleirasAVista(ms)) mexe = true;
    if (_corposAndam(ms)) mexe = true;
    if (!mexe) {
      if ((s - s.roundToDouble()).abs() > .001) {
        s = alvoS = s.roundToDouble();
        return true;
      }
      _rever();
    }
    return mexe;
  }

  /// Os números da rolagem e de um corpo, para conferir com o design.
  @visibleForTesting
  List<double> sonda() => [
    s, v, _af, _vf, _sobe, _freio, _larga, _aperto.x, alvoS, //
  ];
  @visibleForTesting
  Corpo? corpo(String chave) => _corpos[chave];
  @visibleForTesting
  List<double>? sondaCorpo(String chave) {
    final b = _corpos[chave]?._v;
    if (b == null) return null;
    return [
      b.al, b.v, b.th, b.vt, b.dir, b.x.x, b.fy.x, b.ap.x, b.hv.x, b.ex.x, //
    ];
  }

  bool _prateleirasAVista(double ms) {
    var mexe = false;
    final lo = s - 90, hi = s + alto + u + alturaDoNome + _corte;
    final i0 = _primeira(lo);
    var i1 = i0;
    _visiveis.clear();
    while (_yDe(i1) < hi) {
      _visiveis.add(i1++);
    }
    if (_frs.isNotEmpty) {
      mexe = true;
      _frs.removeWhere((nome, m) {
        final i = _ondeEsta(nome);
        if (!_anda(m, ms, .06) || i == null) return true;
        final y = _yDe(i) + m.x;
        if (y > lo && y < hi && (i < i0 || i >= i1)) _visiveis.add(i);
        return false;
      });
    }
    for (var j = 0; j < _idas.length; j++) {
      final r = _idas[j];
      r.idade += ms;
      r
        ..alfa = 1 - r.idade / 140
        ..y = r.yw - s;
      mexe = true;
      if (r.alfa <= 0) _idas.removeAt(j--);
    }
    if (_prs.isNotEmpty) {
      _prs.removeWhere((i, r) {
        if (_visiveis.contains(i)) return false;
        r.fora = true;
        return true;
      });
    }
    for (final i in _visiveis) {
      var r = _prs[i];
      if (r == null) {
        r = _prs[i] = _PrVista(i);
        if (_chegam.isNotEmpty && _chegam.remove(_nome(_p, _vazia, i))) {
          r.nasce = 0;
        }
      }
      if (r.nasce != null) {
        r.nasce = r.nasce! + ms;
        if (r.nasce! >= 160 || calmo) {
          r.nasce = null;
        } else {
          mexe = true;
        }
      }
      r.alfa = r.nasce == null ? 1 : prende(r.nasce! / 160, 0, 1);
      r.fyA = _desvio(i);
      r.y = _yDe(i) - s + r.fyA;
      if (r.ger != _geracao) {
        r.ger = _geracao;
        if (i < _p.length) {
          for (final c in _p[i].corpos) {
            if (c._v == null) _monta(c);
          }
        }
      }
      r.mira.alvo = i == _mira ? 1 : 0;
      r.foco.alvo = _leva != null && _leva!.i == i ? 1 : 0;
      if (_anda(r.mira, ms, .01)) mexe = true;
      if (_anda(r.foco, ms, .01)) mexe = true;
    }
    return mexe;
  }

  bool _corposAndam(double ms) {
    var mexe = false;
    for (var j = 0; j < _vivos.length; j++) {
      final c = _vivos[j], b = c._v!;
      final quer =
          c._livre != null || b.viaja || c._pr != null || _prs.containsKey(c.i);
      if (!quer || (c._sai && b.ap.x < .03)) {
        _vivos[j] = _vivos.last;
        _vivos.removeLast();
        j--;
        if (c._sai) {
          _saindo.remove(c);
          _some(c);
        } else {
          _tiraVida(c);
        }
        continue;
      }
      var m = b.mexe || b.espera > 0 || (b.al > 0 && !calmo);
      b.mexe = false;
      if (!(b.espera > 0)) {
        m = _anda(b.x, ms, .06) || m;
        m = _anda(b.fy, ms, .06) || m;
        m = _anda(b.vi, ms, .004) || m;
        m = _anda(b.ap, ms, .01) || m;
      }
      m = _anda(b.hv, ms, .004) || m;
      m = _anda(b.fo, ms, .002) || m;
      m = _anda(b.ex, ms, .05) || m;
      if (b.viaja && !b.segura && b.fy.x == 0) b.viaja = false;
      if (calmo) {
        b.al = 0;
        b.segura = b.viaja = false;
      }
      final n = c.enfeite;
      if (n != null) {
        final l = c._livre;
        final ar = l != null
            ? prende(l.y.v, -900, 900)
            : b.al > .8
            ? -math.max(v, b.al * 40)
            : v < 0
            ? -v * .35
            : 0.0;
        if (ar.abs() > 2) {
          c._ar = true;
          n.ar(ar);
        } else if (c._ar) {
          c._ar = false;
          n.ar(0);
        }
      }
      if (m) mexe = true;
    }
    return mexe;
  }

  // ---------- as faces

  final Montador montador = Montador();
  final List<Corpo> _cena = [];

  double _mx3(double px) => (px - larg / 2) * escala;

  void _pinta(Corpo c) {
    final b = c._v!, l = c._livre;
    final ap = b.espera > 0 || c.oculto ? 0.0 : prende(b.ap.x, 0, 1);
    final th = b.th + (l?.g ?? 0), hv = b.hv.x;
    var vi = 0.0, a = 0.0, zt = 0.0, w = c.largura;
    if (c.obra != null) {
      vi = prende(b.vi.x, 0, 1);
      if (vi >= .999) {
        vi = 1;
      } else if (vi <= .001) {
        vi = 0;
      }
      a = 90 - 8 * hv + (giroDeCapa * (1 - hv) - 90 + 8 * hv) * vi;
      a += (-56 - a) * b.fo.x * vi;
      final sn = math.sin(a * rad).abs(), k = math.cos(a * rad).abs();
      zt = c.w / 2 * sn + c.t / 2 * k;
      w = c.largura * k + c.grossura * sn;
    }
    final lomb = c.obra != null && !c.deCapa;
    final lev = hv * (lomb ? 5 : 3);
    final puxa =
        (c.obra != null ? vi * 6 : -.15 * c.altura) +
        hv *
            (c.obra == null
                ? 14
                : lomb
                ? 42
                : 34) +
        (l != null ? 60 : 0);
    double px, py;
    if (l != null) {
      px = l.x.x;
      py = l.y.x;
    } else {
      px = b.x.x + b.ex.x;
      py = c.lin - s + b.fy.x - b.al;
    }
    py -= math.sin(th).abs() * w / 2 + lev;
    final some = c._sumiu == null ? 0.0 : _encolhe.transform(c._sumiu!);
    final esc = (1 + (l?.e.x ?? 0)) * (1 - .8 * some);
    final sq = l != null || b.al > .5
        ? 0.0
        : _aperto.x * .013 * math.min(1.3, c.peso);
    c
      ..tx = px
      ..ty = py
      ..tz = puxa
      ..giro = a
      ..alfa = (ap >= 1 ? 1 : suave(ap * 1.6)) * (1 - some);
    final e = escala, o = c;
    final cs = math.cos(a * rad), sn = math.sin(a * rad);
    final ox = _mx3(px), oy = (py - horizonte) * e, oz = puxa * e;
    if (th == 0 && ap >= 1 && esc == 1 && sq < 2e-4) {
      o
        ..xx = cs
        ..xy = 0
        ..xz = -sn
        ..yx = 0
        ..yy = 1
        ..yz = 0
        ..zx = sn
        ..zy = 0
        ..zz = cs
        ..ox = ox
        ..oy = oy
        ..oz = oz - zt;
    } else {
      final f = (.9 + .1 * ap) * esc, fy = f * (1 - sq);
      final fi = (1 - ap) * 58 * rad;
      final cf = math.cos(fi), sf = math.sin(fi);
      final ct = math.cos(th), st = math.sin(th);
      // Cada eixo: encolhe, deita e inclina.
      double y1, x1 = f * cs, z1 = -sn;
      y1 = -z1 * sf;
      o
        ..xx = x1 * ct - y1 * st
        ..xy = x1 * st + y1 * ct
        ..xz = z1 * cf;
      y1 = fy * cf;
      o
        ..yx = -y1 * st
        ..yy = y1 * ct
        ..yz = fy * sf;
      x1 = f * sn;
      z1 = cs;
      y1 = -z1 * sf;
      o
        ..zx = x1 * ct - y1 * st
        ..zy = x1 * st + y1 * ct
        ..zz = z1 * cf;
      y1 = zt * sf;
      o
        ..ox = ox - y1 * st
        ..oy = oy + y1 * ct
        ..oz = oz - zt * cf;
    }
    o.z = l != null
        ? 5000
        : (b.viaja ? 2000 : 0) +
              2000 -
              math.max(0, (px - larg / 2).abs() - w / 2).round();
    final alt = l != null ? 200.0 : b.fy.x.abs() + b.al + lev;
    final n = prende(alt / 34, 0, 1);
    o
      ..chaoX = l != null ? _mx3(c.xA) : ox
      ..chaoY = (c.lin - s - horizonte) * e
      ..chaoZ = oz - zt
      ..afunda = math.min(alt, 60) * e
      ..escalaSombra = 1 + n * .16
      ..sombra = n == 0 ? 1 : (1 - n) * math.sqrt(1 - n)
      ..reflexo = alt > 150 ? 0 : 1 - n * n
      ..tampo = (c._pr ?? _prs[c.i])?.rec ?? -1;
    final ob = c.obra;
    if (ob != null) {
      if (ob.lendo && (c.volume == 0 || c.volume == ob.volumeAtual)) {
        o
          ..miolo = (_paginaNaMao[ob.id] ?? ob.pagina) / ob.paginas
          ..lido = 1;
      } else {
        o
          ..miolo = 0
          ..lido = 0;
      }
    }
  }

  /// A página que o seletor mostra enquanto a mão ainda não soltou.
  final Map<String, int> _paginaNaMao = {};

  /// O livro [id] se abre um pouco e mostra a [pagina] no corte enquanto o
  /// seletor é arrastado; `null` solta, e ele se fecha dali a pouco.
  void folheia(String id, int? pagina) {
    final o = _porId[id], b = o == null ? null : _corpos[_daVez(o)]?._v;
    if (pagina != null) {
      _paginaNaMao[id] = pagina;
      if (!calmo) b?.fo.alvo = 1;
    } else {
      _paginaNaMao.remove(id);
      depois(900, () {
        if (!_paginaNaMao.containsKey(id)) b?.fo.alvo = 0;
      });
    }
    _acorda();
  }

  /// O livro ou volume que mostra a leitura de [id].
  Corpo? daVez(String id) {
    final o = _porId[id];
    return o == null ? null : _corpos[_daVez(o)];
  }

  /// A linha de base da prateleira de [c], na tela.
  double linhaDe(Corpo c) => c.lin - s + _desvio(c.i);

  /// O ponto mais alto, acima da prateleira de [c], de quem está até [meia]
  /// larguras de [x]: onde cabe o rótulo.
  double topoEm(Corpo c, double x, double meia) {
    var t = 0.0;
    if (c.i < 0 || c.i >= _p.length) return t;
    for (final d in _p[c.i].corpos) {
      if ((d.cx - x).abs() < meia + _largNaTela(d) / 2) {
        t = math.max(t, d.altura + (identical(d, c) ? 13 : 0));
      }
    }
    return t;
  }

  /// Escreve as faces do quadro, de trás para a frente, com a origem no meio
  /// da tela, na linha do horizonte.
  Faces monta() {
    final m = montador..comeca(), g = lente, cam = m.cam;
    m.vidro =
        alturaReflexo / math.max(8, g.chao * g.zFrente / (g.foco - g.zFrente));
    cam
      ..f = g.foco
      ..mira(0, 0, 0, 0, -g.foco * escala, 0, escala);
    final xa = _mx3(_mx), xb = _mx3(_mx + largTampo);
    void tampo(_PrVista r) {
      final y = (r.y - horizonte) * escala;
      r.rec = m.tampo(g, larg / 2, horizonte, xa, xb, y, bordaGeral, r.alfa);
      m.luz(Material3D.luzTampo, g, xa, xb, y, 0, 0, r.mira.x * r.alfa);
    }

    void borda(_PrVista r) {
      final y = (r.y - horizonte) * escala;
      final foco = r.foco.x;
      if (foco > .004) {
        final m2 = larg / 2 * escala;
        m.luz(Material3D.clarao, g, -m2, m2, y, 34, 16, foco);
      }
      m.borda(g, xa, xb, y, bordaGeral, r.alfa);
      if (foco > .004) {
        m.luz(Material3D.luzBorda, g, xa, xb, y, 0, bordaGeral, foco);
      }
    }

    _prs.values.forEach(tampo);
    _idas.forEach(tampo);
    _cena.clear();
    _vivos.forEach(_pinta);
    // Já vem quase em ordem do quadro passado.
    ordenaPorZ(_vivos);
    for (final c in _vivos) {
      if (c.alfa > .002) _cena.add(c);
    }
    for (final c in _cena) {
      m.sombra(c);
    }
    for (final c in _cena) {
      m.reflexo(c);
    }
    void bordas() {
      _prs.values.forEach(borda);
      _idas.forEach(borda);
    }

    // Com algo na mão, os livros passam para a frente das bordas.
    if (_leva != null) bordas();
    for (final c in _cena) {
      m.corpo(c);
    }
    if (_leva == null) bordas();
    return m.f;
  }

  /// Quem é pintado neste quadro.
  List<Corpo> get cena => _cena;

  /// Uma prateleira à vista, para quem escreve os nomes.
  void cadaPrateleira(
    void Function(int i, PrateleiraGeral? p, double y, double alfa) faz,
  ) {
    for (final r in _prs.values) {
      faz(r.i, r.i < _p.length ? _p[r.i] : null, r.y, r.alfa);
    }
  }

  // ---------- entrada

  bool get entrou => _entrou;

  /// Antes de [entra]: o que vai aparecer fica no lugar, para ser desenhado
  /// uma vez fora da tela.
  void posa() {
    if (_vivos.isEmpty) _prateleirasAVista(.001);
    if (_entrou) return;
    for (final c in _vivos) {
      c._v!
        ..espera = 0
        ..ap.x = 1;
    }
  }

  /// A primeira aparição: os livros pousam da esquerda para a direita, uma
  /// prateleira depois da outra.
  void entra([double atraso = 0]) {
    if (_entrou) return;
    _entrou = true;
    if (_vivos.isEmpty) _prateleirasAVista(.001);
    for (final c in _vivos) {
      final b = c._v!;
      if (_p[c.i].y - u > alto || calmo) {
        b.espera = 0;
        b.ap.x = b.ap.alvo = 1;
        continue;
      }
      b
        ..espera =
            atraso +
            60 +
            math.max(0, c.i) * 110 +
            prende(c.xA / larg, 0, 1) * 170
        ..al = 34 + 10 * c._sorte()
        ..manso = true
        ..ap.x = 0
        ..ap.alvo = 1;
    }
    _acorda();
  }

  // ---------- o mouse

  Corpo? _hover;
  Corpo? get sobre => _hover;
  int _mira = -1;
  double _px = -1, _py = -1;
  bool _ponteiro = false, _livreDeControle = true;

  /// Quem está em (x, y), pela posição de repouso, para não tremer.
  Corpo? acerta(double x, double y) {
    Corpo? m;
    for (final c in _vivos) {
      final b = c._v!;
      if (c._sai || c._livre != null || b.viaja) continue;
      final w = _largNaTela(c), eu = identical(c, _hover);
      final dx = x - c.xA, dy = y - (c.lin - s), f = eu ? 2.0 : .5;
      if (dx > -w / 2 - f &&
          dx < w / 2 + f &&
          dy < 1 &&
          dy > -c.altura - (eu ? 14 : 2) &&
          (m == null || c.z > m.z)) {
        m = c;
      }
    }
    return m;
  }

  void poeSobre(Corpo? c) {
    if (identical(c, _hover)) return;
    _hover = c;
    for (final d in _vivos) {
      d._v!
        ..hv.alvo = identical(d, c) ? 1 : 0
        ..ex.alvo = 0;
    }
    if (c != null && _leva == null && c.obra != null) _abrePassagem(c);
    _acorda();
  }

  /// As vizinhas abrem passagem e o espaço entre elas continua igual.
  void _abrePassagem(Corpo c) {
    if (c.i < 0 || c.i >= _p.length) return;
    final l = _p[c.i].corpos, i = l.indexOf(c);
    if (i < 0) return;
    for (final sg in const [-1, 1]) {
      var e = c.deCapa ? 2.0 : c.largura * .05;
      var bx = c.cx + sg * _largNaTela(c) / 2, primeira = true;
      for (var j = i + sg; j >= 0 && j < l.length; j += sg) {
        final d = l[j], b = d._v;
        if (b == null || d._sai || d._livre != null) continue;
        final w = _largNaTela(d), vao = (d.cx - sg * w / 2 - bx) * sg;
        if (primeira && d.obra == null && c.deCapa && vao < -10) e = 24;
        primeira = false;
        e = math.max(0, e - math.max(0, vao - 6) * .22);
        b.ex.alvo = sg * e;
        bx = d.cx + sg * w / 2;
      }
    }
  }

  void _rever() {
    if (_leva != null || _puxando) return;
    if (!_ponteiro) {
      if (_hover != null && !identical(_hover, _teclado)) poeSobre(null);
      return;
    }
    poeSobre(_livreDeControle ? acerta(_px, _py) : null);
  }

  /// Qual prateleira com livros está na altura [y]; −1 se nenhuma.
  int estanteEm(double y) {
    var m = -1;
    for (final r in _prs.values) {
      final b = _yDe(r.i) - s, e = (r.y - horizonte) * (_k - 1);
      if (y > b - u - 14 &&
          y < b + e + bordaGeral + 6 &&
          r.i < _p.length &&
          _p[r.i].temLivro) {
        m = r.i;
      }
    }
    return m;
  }

  /// A prateleira acesa sob o mouse.
  int get mira => _mira;

  Corpo? _maisPerto(int i, double x) {
    Corpo? m;
    for (final c in _p[i].corpos) {
      if (c.obra != null &&
          (m == null || (c.cx - x).abs() < (m.cx - x).abs())) {
        m = c;
      }
    }
    return m;
  }

  // ---- o gesto

  _Gesto? _g;

  /// O que o ponteiro está fazendo com a estante.
  bool get puxando => _puxando;

  /// Encostou em (x, y), em [agora] ms.
  void aperta(double x, double y, double agora, {bool toque = false}) {
    if (_g != null) return;
    final c = acerta(x, y);
    final g = _g = _Gesto(
      c != null && v.abs() < 250 ? _Tipo.item : _Tipo.parede,
      c,
      x,
      y,
      s,
      toque,
    )..ult.add((agora, y));
    if (v != 0) {
      alvoS = s;
      _om = 34;
    }
    if (toque && g.tipo == _Tipo.item) {
      depois(260, () {
        if (!identical(_g, g) || g.tipo != _Tipo.item) return;
        g.tipo = _Tipo.leva;
        _comeca(g.c!, g.x, g.y);
      });
    }
  }

  /// Mexeu para (x, y). [sobreControle]: há um botão por cima da estante ali.
  void move(
    double x,
    double y,
    double agora, {
    bool toque = false,
    bool sobreControle = false,
  }) {
    _px = x;
    _py = y;
    _ponteiro = true;
    _livreDeControle = !sobreControle && !toque;
    final g = _g;
    if (g == null) {
      if (v.abs() >= 120) return;
      final h = _livreDeControle ? acerta(x, y) : null;
      poeSobre(h);
      _poeMira(
        _livreDeControle && !(h != null && h.obra == null) ? estanteEm(y) : -1,
      );
      return;
    }
    final dx = x - g.x, dy = y - g.y, d = math.sqrt(dx * dx + dy * dy);
    if (g.tipo == _Tipo.item && d > 5) {
      if (g.toque) {
        g.tipo = _Tipo.rola;
      } else {
        g.tipo = _Tipo.leva;
        _comeca(g.c!, g.x, g.y);
      }
    } else if (g.tipo == _Tipo.parede && d > 3) {
      g.tipo = _Tipo.rola;
    }
    final l = _leva;
    if (g.tipo == _Tipo.leva && l != null) {
      l
        ..x = x
        ..y = y;
      _acorda();
    }
    if (g.tipo == _Tipo.rola) {
      _puxando = true;
      poeSobre(null);
      final ns = g.s0 - dy;
      alvoS = ns < 0 ? ns * .3 : ns;
      _om = 42;
      g.ult.add((agora, y));
      if (g.ult.length > 6) g.ult.removeAt(0);
      _acorda();
    }
  }

  /// Soltou. Devolve o livro em que mergulhar, se foi um clique.
  Corpo? solta(double agora, {bool cancela = false}) {
    final g = _g;
    if (g == null) return null;
    _g = null;
    switch (g.tipo) {
      case _Tipo.leva:
        _solta(cancela);
      case _Tipo.item:
        if (!cancela) return clica(g.c!);
      case _Tipo.parede:
        if (cancela || v.abs() >= 250) return null;
        final i = estanteEm(g.y);
        if (i >= 0) return _maisPerto(i, g.x);
      case _Tipo.rola:
        _puxando = false;
        final a = g.ult.first, b = g.ult.last, dt = agora - a.$1;
        final vel = dt > 0 && agora - b.$1 < 60
            ? -(b.$2 - a.$2) / dt * 1000
            : 0.0;
        vai(s + prende(vel, -6000, 6000) * .32, vel.abs() > 200 ? 6.5 : 14);
    }
    return null;
  }

  void saiu() {
    _ponteiro = false;
    if (_g == null) poeSobre(null);
    _poeMira(-1);
  }

  void _poeMira(int i) {
    if (i == _mira) return;
    _mira = i;
    _acorda();
  }

  /// Um clique: enfeite faz a graça dele; livro é para mergulhar.
  Corpo? clica(Corpo c) {
    final n = c.enfeite;
    if (n == null) return c;
    if (n.mal) {
      n.conserta();
    } else {
      n.toque();
    }
    final b = c._v;
    if (b != null && b.al == 0 && !calmo) {
      b
        ..v = 90
        ..manso = true;
    }
    _acorda();
    return null;
  }

  void roda(double d) {
    poeSobre(null);
    rola(prende(d, -900, 900));
  }

  // ---- teclado

  Corpo? _teclado;

  /// Quem está com o foco do teclado.
  Corpo? get comFoco => _teclado;

  /// Passa o foco para o vizinho (−1 ou 1), na ordem da leitura.
  Corpo? foca(int sentido) {
    final c = _teclado;
    var i = c == null || c.i < 0 ? _primeira(s + u * .6) : c.i;
    var j = c == null || i >= _p.length ? -1 : _p[i].corpos.indexOf(c);
    if (j < 0) j = sentido > 0 ? -1 : 0;
    j += sentido;
    while (i >= 0 && i < _p.length && (j < 0 || j >= _p[i].corpos.length)) {
      i += sentido;
      if (i < 0 || i >= _p.length) return c;
      j = sentido > 0 ? 0 : _p[i].corpos.length - 1;
    }
    if (i < 0 || i >= _p.length) return c;
    poeFoco(_p[i].corpos[j]);
    return _teclado;
  }

  void poeFoco(Corpo? c) {
    _teclado = c;
    if (c == null) {
      poeSobre(null);
      return;
    }
    final t = c.lin - s;
    if (t < u + 20 || t > alto - 40) vaiPara(c.i, forca: true);
    if (c._v == null && _prs.containsKey(c.i)) _monta(c);
    poeSobre(c);
  }

  /// Tira o enfeite [c] da estante.
  void tira(Corpo c) {
    final e = c.posto;
    if (e == null) return;
    if (identical(_teclado, c)) _teclado = null;
    _tiraEnfeite(e);
    compoe(Compasso.salta);
  }

  void _tiraEnfeite(EnfeiteNaEstante e) {
    enfeites.remove(e);
    // Quem some encolhe no lugar; quem pinta larga o desenho quando acaba.
    final c = e.corpo;
    _corpos.remove(c.chave);
    final v = c._v;
    if (v == null) return aoTirar?.call(e);
    if (calmo) {
      _vivos.remove(c);
      _tiraVida(c);
      return aoTirar?.call(e);
    }
    _sumindo.add((c, e));
    c._sumiu = 0;
    _acorda();
  }

  /// O desenho do enfeite não é mais usado e pode ser solto.
  void Function(EnfeiteNaEstante e)? aoTirar;
  final List<(Corpo, EnfeiteNaEstante)> _sumindo = [];

  // ---------- arrastar

  /// Quem está por cima diz se (x, y) é a lixeira.
  bool Function(double x, double y)? sobreLixeira;

  void _comeca(Corpo c, double x, double y, {bool bandeja = false}) {
    final e = c.posto, id = e?.chave ?? c.id;
    final cs = c.volume > 0
        ? [
            for (final d in _vivos)
              if (d.id == c.id && !d._sai) d,
          ]
        : [c];
    final pino = e != null ? e.pino : _pinos[id];
    poeSobre(null);
    final l = _leva = _Leva(id, c, cs, pino, x, y, bandeja);
    if (e != null) {
      e.pino = null;
    } else {
      _pinos.remove(id);
    }
    for (final d in cs) {
      final b = d._v ?? _poeVida(d);
      final px = b.x.x, py = d.lin - s + b.fy.x - b.al;
      d._livre = bandeja
          ? _Livre(
              x,
              y + d.altura * .5,
              58 / math.max(d.altura, d.largura) - 1,
              0,
              d.altura * .5,
            )
          : _Livre(px, py, 0, px - x, py - y);
      d._livre!.e.alvo = .05;
      b
        ..al = b.v = b.th = b.vt = 0
        ..viaja = b.segura = false
        ..fy.x = 0;
    }
    if (c.volume > 0) {
      var a = 1e9, z = 0.0;
      for (final d in cs) {
        a = math.min(a, d.cx);
        z = math.max(z, d.cx);
      }
      l
        ..w = z - a + c.grossura
        ..meio = (a + z) / 2 - c._v!.x.x;
    } else {
      l.w = c.deCapa || e != null ? c.largura : c.grossura;
    }
    l.capa = c.obra != null && c.deCapa;
    compoe(Compasso.arrasta);
    _mirarArrasto();
  }

  /// Pega da bandeja um enfeite novo, em (x, y).
  bool pegaDaBandeja(String nome, double x, double y) {
    if (_leva != null) return false;
    final e = poeEnfeite(nome);
    if (e == null) return false;
    e.corpo
      .._novo = false
      ..i = 0
      ..lin = -999
      ..cx = x
      ..xA = x;
    _g = _Gesto(_Tipo.leva, e.corpo, x, y, s, false);
    _comeca(e.corpo, x, y, bandeja: true);
    return true;
  }

  void _mirarArrasto() {
    final a = _leva!, l = a.c._livre!;
    final lixo = a.c.posto != null && (sobreLixeira?.call(a.x, a.y) ?? false);
    a.noLixo = lixo;
    l.e.alvo = lixo ? -.55 : .05;
    final meioX = a.x + l.dx + a.meio, pe = a.y + l.dy;
    var i = -1, dm = 1e9;
    if (!lixo) {
      for (final r in _prs.values) {
        final d = (_yDe(r.i) - s - pe + 16).abs();
        if (d < dm && d < (_passoR + alturaDoNome + _corte) * .56) {
          dm = d;
          i = r.i;
        }
      }
    }
    Pino? pino;
    if (i >= 0) {
      final p = i < _p.length ? _p[i] : null;
      final vaz = p == null || p.secao == Secao.vazia;
      var usado = 0.0;
      if (p != null) {
        for (final g in p._gs) {
          if (!g.donos.contains(a.u) || g.donos.length > 1) {
            usado += g.w + vaoGrupos;
          }
        }
      }
      final coube = usado + a.w <= (p != null ? p.x1 - p.x0 : largTampo - 44);
      if (coube || !vaz) {
        pino = Pino(
          vaz ? Secao.vazia : p.secao,
          vaz ? i - _vazia : p.k,
          (meioX - _mx) / largTampo,
          capa: a.capa,
          cheia: !coube,
        );
      }
    }
    final b = a.pino;
    final muda =
        (pino == null) != (b == null) ||
        (pino != null &&
            (pino.secao != b!.secao ||
                pino.k != b.k ||
                pino.cheia != b.cheia ||
                (pino.fr - b.fr).abs() * larg > 3));
    a.i = pino != null ? i : -1;
    if (!muda) return;
    a.pino = pino;
    if (a.c.posto == null) {
      if (pino != null) {
        _pinos[a.u] = pino;
      } else {
        _pinos.remove(a.u);
      }
    }
    if (!_soEssaLinha(b, pino)) compoe(Compasso.arrasta);
  }

  /// O arrasto quase sempre muda só a prateleira de onde saiu e a em que
  /// entrou: refaz só elas.
  bool _soEssaLinha(Pino? de, Pino? para) {
    PrateleiraGeral? linha(Pino? p) {
      if (p == null || p.cheia) return null;
      final i = p.secao == Secao.vazia
          ? _vazia + p.k
          : _indice[p.secao.index * 1000000 + p.k];
      return i == null || i >= _p.length ? null : _p[i];
    }

    final u = _leva!.u, a = linha(de), b = linha(para);
    if (para != null && !para.cheia && b == null) return false;
    bool eu(Grupo<_Lugar> g) => g.donos.length == 1 && g.donos.first == u;
    if (a != null && !identical(a, b)) {
      // Sem ele o trecho ou a prateleira solta deixa de existir.
      if (a.secao == Secao.vazia || !a._gs.any((g) => !eu(g))) return false;
    }
    if (b != null && b.secao == Secao.vazia && !identical(a, b)) return false;
    final g = b == null ? null : _grupoDoPino(u, para!);
    _geracao++;
    _marca++;
    if (a != null && !identical(a, b)) {
      a._gs = [
        for (final g in a._gs)
          if (!eu(g)) g,
      ];
      _poeNaLinha(a, Compasso.arrasta, _p);
    }
    if (b != null) {
      b._gs = [
        for (final g in b._gs)
          if (!eu(g)) g,
        ?g,
      ];
      _poeNaLinha(b, Compasso.arrasta, _p);
    }
    _acorda();
    return true;
  }

  void _arrasto(double ms) {
    final a = _leva!;
    const bx = 64.0;
    final vel = a.y < bx
        ? a.y - bx
        : a.y > alto - bx
        ? a.y - (alto - bx)
        : 0.0;
    if (vel != 0 && !a.noLixo) {
      alvoS = math.max(0, alvoS + prende(vel, -bx, bx) * ms * .012);
      _om = 12;
    }
    var vx = 0.0;
    for (final d in a.cs) {
      final l = d._livre!;
      l.x.alvo = a.x + l.dx;
      l.y.alvo = a.y + l.dy;
      if (calmo) {
        l.x.x = l.x.alvo;
        l.y.x = l.y.alvo;
        l.e.x = l.e.alvo;
      } else {
        l.x.passo(ms);
        l.y.passo(ms);
        l.e.passo(ms);
      }
      vx = l.x.v;
    }
    a.vx += (vx - a.vx) * math.min(1, ms / 90);
    final g = a.c.volume > 0 ? 0.0 : prende(a.vx / 9000, -.09, .09);
    for (final d in a.cs) {
      d._livre!.g = g;
    }
    _mirarArrasto();
  }

  void cancelaArrasto() {
    if (_leva == null) return;
    _g = null;
    _solta(true);
  }

  void _solta(bool cancela) {
    final a = _leva;
    if (a == null) return;
    final e = a.c.posto, lixo = !cancela && a.noLixo;
    _leva = null;
    if (e != null &&
        (lixo || (cancela && a.bandeja) || (a.pino == null && a.bandeja))) {
      _tiraEnfeite(e);
      compoe(Compasso.salta);
      return;
    }
    final pino = (a.pino != null && !cancela ? a.pino : a.pinoAntes)
      ?..cheia = false;
    if (e != null) {
      e.pino = pino;
      if (pino != null) e.secao = e.vaga = null;
    } else if (pino != null) {
      _pinos[a.u] = pino;
    } else {
      _pinos.remove(a.u);
    }
    final o = e != null ? null : _porId[a.u];
    if (o != null &&
        a.pino != null &&
        !cancela &&
        a.pino!.secao != Secao.vazia &&
        a.pino!.secao != secaoDe(o.situacao)) {
      final para = Situacao.values[a.pino!.secao.index];
      if (para == Situacao.fim) _antes[o.id] = o;
      final b = _antes[o.id];
      // Tirar dos terminados volta para onde a leitura estava.
      _troca(
        o,
        para == Situacao.andamento && o.terminada
            ? o.copia(
                volumeAtual: b?.volumeAtual ?? 1,
                pagina: b?.pagina ?? 0,
                situacao: para,
              )
            : o.naSituacao(para, hoje()),
      );
    }
    compoe(Compasso.arrasta);
    for (final d in a.cs) {
      final l = d._livre!, b = d._v!;
      d._livre = null;
      final px = l.x.x, py = l.y.x, chao = d.lin - s;
      b.x
        ..x = px
        ..v = 0;
      final alt = chao - py;
      if (alt >= 0 && alt < u * 1.3) {
        b
          ..al = alt
          ..v = -math.max(0, l.y.v) * .4
          ..fy.x = 0;
      } else {
        b
          ..fy.x = py - chao
          ..al = 0
          ..segura = b.viaja = true;
      }
      b
        ..pico = math.max(b.al, 3)
        ..th = prende(l.g, -.03, .03);
      if (d.enfeite != null) {
        b.queda = alt > 0 ? prende(alt / 190, .1, 1) : .2;
      }
    }
    compoe(Compasso.salta);
  }

  void _troca(Obra antes, Obra depois) {
    final l = [for (final o in _obras) o.id == antes.id ? depois : o];
    _guarda(l);
    aoMudar?.call(antes, depois);
  }

  // ---- da bandeja

  final List<Corpo> _voando = [];

  void _voa(double ms) {
    for (var j = 0; j < _voando.length; j++) {
      final c = _voando[j], l = c._livre;
      if (l == null || c._sai) {
        _voando.removeAt(j--);
        continue;
      }
      l.voo = l.voo! + ms;
      final u = math.min(1.0, l.voo! / 380);
      final e = u < .5
          ? 4 * u * u * u
          : 1 - math.pow(-2 * u + 2, 3).toDouble() / 2;
      l.x.x = l.x0 + (c.xA - l.x0) * e;
      final y = l.y0 + (c.lin - s - 40 - l.y0) * e - math.sin(u * math.pi) * 34;
      l.y
        ..v = (y - l.y.x) / ms * 1000
        ..x = y;
      l.e.x = l.e0 * (1 - e);
      if (u < 1) continue;
      _voando.removeAt(j--);
      c._livre = null;
      c._v!
        ..x.x = c.xA
        ..x.v = 0
        ..fy.x = 0
        ..al = 40
        ..v = -240
        ..pico = 40
        ..queda = .25;
    }
  }

  /// Põe um enfeite no maior vão livre à vista; se não houver, na próxima
  /// prateleira que tiver. Ele sai de (x, y), do tamanho [h] da miniatura.
  Corpo? caiNoLivre(String nome, double x, double y, double h) {
    final e = poeEnfeite(nome);
    if (e == null) return null;
    final c = e.corpo;
    (double, double, int)? olha(int i) {
      final p = i < _p.length ? _p[i] : null;
      final x0 = p?.x0 ?? _mx + 22, x1 = p?.x1 ?? _mx + largTampo - 22;
      final gs = p?._gs ?? const <Grupo<_Lugar>>[];
      final soma = gs.fold(0.0, (s, g) => s + g.w + vaoGrupos);
      if (soma + c.largura > x1 - x0) return null;
      var a = x0;
      (double, double, int)? b;
      for (var j = 0; j <= gs.length; j++) {
        final gx = j < gs.length ? gs[j].x : x1;
        final gw = j < gs.length ? gs[j].w : 0.0;
        final f = gx - gw / 2, v = f - a;
        if (b == null || v > b.$1) {
          b = (v, gs.isEmpty ? larg * .5 : (a + f) / 2, i);
        }
        a = gx + gw / 2;
      }
      return b;
    }

    (double, double, int)? m;
    var menor = 1 << 30;
    for (final i in _prs.keys) {
      menor = math.min(menor, i);
      final yy = _yDe(i) - s;
      if (yy <= u * .8 || yy >= alto - 26) continue;
      final b = olha(i);
      if (b != null && (m == null || b.$1 > m.$1 + 30)) m = b;
    }
    for (var k = menor == 1 << 30 ? 0 : menor; m == null; k++) {
      m = olha(k);
    }
    final (_, meio, i) = m;
    final vaz = i >= _p.length || _p[i].secao == Secao.vazia;
    e.pino = Pino(
      vaz ? Secao.vazia : _p[i].secao,
      vaz ? i - _vazia : _p[i].k,
      (meio - _mx) / largTampo,
    );
    compoe(Compasso.salta);
    c._nasce = false;
    final b = c._v ?? _poeVida(c);
    vaiPara(i);
    if (!calmo) {
      c._livre = _Livre(x, y, math.min(1, h / c.altura) - 1, 0, 0)
        ..voo = 0
        ..x0 = x
        ..y0 = y
        ..e0 = math.min(1, h / c.altura) - 1;
      b.pico = 40;
      _voando.add(c);
    }
    _acorda();
    return c;
  }

  // ---------- as obras mudaram

  /// Troca a lista de obras. Quem mudou anda para o lugar novo.
  /// A lista nova. [so]: já se sabe que só estas mudaram, e nenhuma chegou ou
  /// foi embora.
  void trocaObras(List<Obra> novas, [List<(Obra, Obra)>? so]) {
    if (identical(novas, _obras)) return;
    final antes = so != null
        ? {for (final (a, _) in so) a.id: a}
        : Map.of(_porId);
    if (so != null && so.every((p) => p.$1.situacao == p.$2.situacao)) {
      _obras = novas;
      for (final (a, o) in so) {
        _porId[o.id] = o;
        final l = _porSituacao[o.situacao]!, i = l.indexOf(a);
        if (i >= 0) l[i] = o;
      }
    } else {
      _guarda(novas);
    }
    var compor = so == null && novas.length != antes.length;
    String? chegou, terminou;
    for (final o in so == null ? novas : so.map((p) => p.$2)) {
      final a = antes[o.id];
      if (a == null) {
        compor = true;
        chegou = chegou == null ? o.id : '';
        continue;
      }
      if (identical(a, o)) continue;
      for (var v = o.volumes == null ? 0 : 1; v <= (o.volumes ?? 0); v++) {
        final c = _corpos[v == 0 ? o.id : '${o.id}:$v'];
        if (c == null) continue;
        c.obra = o;
        if (a.altura != o.altura ||
            a.paginas != o.paginas ||
            a.grossura != o.grossura) {
          _mede(c);
          compor = true;
        }
      }
      if (a.situacao != o.situacao || a.volumes != o.volumes) {
        compor = true;
        final p = _pinos[o.id];
        if (o.terminada) {
          terminou = o.id;
          _antes[o.id] = a;
          _pinos.remove(o.id);
        } else if (p != null &&
            p.secao != Secao.vazia &&
            p.secao != secaoDe(o.situacao)) {
          _pinos.remove(o.id);
        }
      } else if (a.volumeAtual != o.volumeAtual) {
        compor = true;
      } else if (a.pagina != o.pagina && o.lendo) {
        final c = _corpos[_daVez(o)], b = c?._v;
        if (b != null && b.al == 0 && !calmo) b.v = 85;
      }
    }
    if (!compor) return _acorda();
    if (terminou != null && !calmo && !dormindo && _entrou) {
      // Comemora no lugar antes de ir para os terminados.
      final c = _corpos.values
          .where((c) => c.id == terminou && c.deCapa && c._v != null)
          .firstOrNull;
      if (c != null) {
        c._v!
          ..v = 440
          ..pico = 0
          ..dir = .9;
        brilhos.add((c, 0));
        final id = terminou;
        _pendente = () {
          _pendente = null;
          compoe(Compasso.salta);
          final t = _corpos[id] ?? _corpos['$id:1'];
          if (t != null && !dormindo) vaiPara(t.i);
        };
        depois(430, () => _pendente?.call());
        return;
      }
    }
    _chegando = chegou == '' ? null : chegou;
    compoe(Compasso.salta);
    _chegando = null;
  }

  void Function()? _pendente;

  /// Faz já o que esperava a comemoração acabar.
  void apressa() => _pendente?.call();

  /// Livros com o reflexo de comemoração passando, e há quanto tempo.
  final List<(Corpo, double)> brilhos = [];

  static const _curvaDoBrilho = Cubic(.3, 0, .3, 1);

  void _brilha(double ms) {
    for (var j = 0; j < brilhos.length; j++) {
      final (c, t0) = brilhos[j];
      final t = t0 + ms, k = (t - 60) / 620;
      if (k >= 1 || !c.deCapa) {
        c.brilho = -99;
        brilhos.removeAt(j--);
        continue;
      }
      if (k > 0) c.brilho = -.37 + 2.12 * _curvaDoBrilho.transform(k);
      brilhos[j] = (c, t);
    }
  }

  String _daVez(Obra o) =>
      o.volumes == null ? o.id : '${o.id}:${o.volumeAtual}';

  void trocaFiltro(FiltroEstante f) {
    if (f == filtro) return;
    filtro = f;
    _guarda(_obras);
    _linhasDe.clear();
    poeSobre(null);
    compoe(Compasso.salta);
    final teto = math.max(0.0, fim - alto * .5);
    if (alvoS > teto) vai(teto, 10);
  }

  void tamanho(double w, double h) {
    if (w == larg && h == alto) return;
    larg = w;
    alto = h;
    compoe(Compasso.segue);
    alvoS = math.max(0, alvoS);
  }

  // ---------- o mergulho

  /// Quem mora em cada prateleira, em que ordem e com que vão.
  Fileiras fileiras() {
    final linhas = <Fileira>[], soltos = <LugarFila>[];
    for (final p in _p) {
      if (!p.temLivro) {
        for (final c in p.corpos) {
          soltos.add(
            LugarFila.enfeite(c.chave, c.enfeite, c.largura, c.altura, 0),
          );
        }
        continue;
      }
      double? ant;
      final its = <LugarFila>[];
      for (final c in p.corpos) {
        final m = _largNaTela(c) / 2, e = c.cx - m;
        final vao = ant == null ? e - _mx : e - ant;
        ant = c.cx + m;
        its.add(
          c.obra != null
              ? LugarFila.livro(c.obra!, c.volume, vao)
              : LugarFila.enfeite(c.chave, c.enfeite, c.largura, c.altura, vao),
        );
      }
      linhas.add(Fileira(p.i, its, _mx + largTampo - ant!));
    }
    return Fileiras(escala, linhas, soltos);
  }

  /// Onde cada coisa está na tela agora: de onde a câmera sai.
  Pontos pontos() {
    final itens = <String, Ponto>{}, linhas = <int, PontoLinha>{};
    for (final c in _vivos) {
      if (c._sai || c._livre != null || c.i < 0) continue;
      _pinta(c);
      itens[c.chave] = Ponto(
        c.i,
        c.tx,
        c.ty,
        c.obra == null ? 0 : c.giro,
        c.tz,
      );
    }
    for (final r in _prs.values) {
      linhas[r.i] = PontoLinha(r.y, _mx, _mx + largTampo);
    }
    return Pontos(itens, linhas, horizonte, bordaGeral);
  }

  /// Assenta tudo e deixa [id] à vista, para a câmera voltar para ela.
  String? traz(String id, int volume) {
    apressa();
    final c =
        _corpos[volume == 0 ? id : '$id:$volume'] ??
        _corpos[id] ??
        _corpos['$id:${_porId[id]?.volumeAtual}'] ??
        _corpos['$id:1'];
    _frs.clear();
    _idas.clear();
    for (final r in _prs.values) {
      r.nasce = null;
    }
    for (final d in _saindo.toList()) {
      _vivos.remove(d);
      _some(d);
    }
    _saindo.clear();
    for (final d in _vivos) {
      if (d._livre == null) d._v!.zera(d);
    }
    if (c != null) {
      final y = c.lin - s;
      if (y < u + 60 || y > alto - 30) {
        s = math.max(0, (c.lin - math.max(u + 90, alto * .58)).roundToDouble());
      }
    }
    alvoS = s;
    v = _vf = _af = _sobe = _freio = _larga = 0;
    _prateleirasAVista(4);
    _corposAndam(4);
    for (final d in _vivos) {
      if (d._livre == null) d._v!.zera(d);
    }
    return c?.chave;
  }

  void pulinho(String chave) {
    final b = _corpos[chave]?._v;
    if (b == null || calmo) return;
    b.v = 95;
    _acorda();
  }

  /// A câmera foi para a prateleira aberta (ou voltou).
  void dorme(bool sim) {
    dormindo = sim;
    if (sim) {
      alvoS = s;
      v = 0;
      _g = null;
      _puxando = false;
      _hover = null;
      _mira = -1;
      for (final c in _vivos) {
        c._v!.hv.alvo = 0;
        c._v!.ex.alvo = 0;
      }
    } else {
      _acorda();
    }
  }
}

class _Hora {
  _Hora(this.ms, this.faz);
  double ms;
  final void Function() faz;
}

enum _Tipo { item, parede, rola, leva }

class _Gesto {
  _Gesto(this.tipo, this.c, this.x, this.y, this.s0, this.toque);
  _Tipo tipo;
  final Corpo? c;
  final double x, y, s0;
  final bool toque;
  final List<(double, double)> ult = [];
}
