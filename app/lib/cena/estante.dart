import 'dart:math' as math;

import '../movimento/mola.dart';
import 'faces.dart';
import 'lente.dart';
import 'obra.dart';
import 'pontos.dart';
import 'tela3d.dart';

export 'obra.dart';
export 'pontos.dart';

const double _vaoVolumes = 4;
const double _folheia = -40;

/// As molas de uma obra que está perto da vista.
class _Molas {
  _Molas(double volume, double pagina)
    : volume = MolaSolta(170, 26, volume),
      pagina = MolaSolta(200, 28, pagina);
  final MolaSolta desvio = MolaSolta(130, 23);
  final MolaSolta abre = MolaSolta(170, 26, 1);
  final MolaSolta volume;
  final MolaSolta pagina;
}

/// Uma obra na fileira.
class ItemFila {
  ItemFila(this.obra) {
    volumeParado = obra.volumes == null ? 0 : obra.volumeAtual - 1;
    caixas = [
      for (var j = 0; j < (obra.volumes ?? 1); j++) Caixa.livro(this, j),
    ];
  }
  Obra obra;
  late List<Caixa> caixas;
  int indice = -1;
  bool naFila = false;
  double a = 0;
  double cx = 0;
  double x = 0;
  Prateleira? prateleira;
  late double volumeParado;
  _Molas? _m;

  // a régua da fileira inteira
  double m0 = 0, m1 = 0;

  // o título
  double larguraTitulo = 0;
  double opacidadeTitulo = 0;
  double xTitulo = 0, desvioTitulo = 0;

  double get paginaAlvo => obra.terminada ? 1 : obra.pagina / obra.paginas;
  double get volume => _m?.volume.x ?? volumeParado;
  double get volumeAlvo => _m?.volume.alvo ?? volumeParado;
  double get pagina => _m?.pagina.x ?? paginaAlvo;
  double get abre => _m?.abre.x ?? 1;
  double get desvio => _m?.desvio.x ?? 0;

  /// 0 terminada, 1 lendo, 2 na fila: a ordem dos nomes na régua.
  int get grupo => obra.terminada
      ? 0
      : obra.lendo
      ? 1
      : 2;

  /// O volume que mostra a capa.
  Caixa get daVez =>
      caixas[prende(arredonda(volumeAlvo), 0, caixas.length - 1.0).toInt()];

  _Molas get _molas => _m ??= _Molas(volumeParado, paginaAlvo);

  void _poeVolume(double v) {
    volumeParado = v;
    final m = _m;
    if (m != null) {
      m.volume
        ..x = v
        ..alvo = v
        ..v = 0;
    }
  }

  /// Para onde estava indo, sem mexer mais.
  void _assenta() {
    volumeParado = volumeAlvo;
    _m = null;
    for (final b in caixas) {
      b._assenta();
    }
  }
}

/// Um livro ou um enfeite em pé no tampo da prateleira aberta.
class Caixa extends Caixa3D {
  Caixa.livro(ItemFila this.item, this.j) {
    obra = item!.obra;
    volume = obra!.volumes == null ? 0 : j + 1;
    temProximo = j + 1 < (obra!.volumes ?? 1);
  }
  Caixa.enfeite(String chave) : item = null, j = 0 {
    chaveEnfeite = chave;
  }

  final ItemFila? item;
  final int j;

  // Montar a chave a cada quadro alocaria um texto por volume.
  @override
  late final String chave = super.chave;

  MolaSolta? _sobre, _pe, _desvio;
  double espera = 0;
  MolaSolta get sobre => _sobre ??= MolaSolta(260, 30);
  MolaSolta get pe => _pe ??= MolaSolta(190, 25, 1);
  double get _hv => _sobre?.x ?? 0;
  double get _emPe => _pe?.x ?? 1;

  double x = 0, x0 = 0, a = 0, e = 0;
  double puxa = 0, sobe = 0, py = 0;
  double vao = 0, cd = 0, ce = 0;
  double mx = 0; // na régua da fileira inteira
  double _chega = 1;
  int ordem = 0;
  int seq = 0;
  Prateleira? prateleira;

  /// Só para os testes, que não têm enfeite vivo.
  bool quebrado = false;
  @override
  bool get semReflexo => quebrado || super.semReflexo;

  double _q0 = 0, _q1 = 0, _q2 = 0, _q3 = 0;
  double _k0 = 0, _k1 = 0, _k2 = 0, _k3 = 0;

  void _assenta() {
    _sobre = _pe = _desvio = null;
    espera = 0;
  }
}

class Prateleira {
  Prateleira(this.i);
  final int i;
  final List<Caixa> caixas = [];
  double margemE = 0;
  double margemD = 0;
  int _rec = -1;
  double _xa = 0, _xb = 0, _alfa = 0;
}

/// Uma face pronta, para os testes conferirem com a cena gravada do design.
class Pedaco {
  Pedaco._(this.face, this.material, this.w, this.h, this._d);
  final Face3D face;
  final Material3D material;
  final double w, h;
  final List<double> _d;
  double get opacidade => _d[0];
  double get a0 => _d[5];
  double get a1 => _d[6];
  double get a2 => _d[7];
  double get a3 => _d[8];
  (double, double, double) get cor => (_d[9], _d[10], _d[11]);
  double get ca => _d[12];
}

class _Hora {
  _Hora(this.falta, this.faz);
  double falta;
  final void Function() faz;
}

/// A prateleira aberta e o mergulho até ela ("Livros B" no design): a mesma
/// estante vista de perto, com os mesmos livros na mesma ordem.
///
/// Só faz conta. Livro longe da vista não tem mola nem entra na conta, então
/// dez mil obras custam o mesmo que trinta.
class Estante {
  Estante({required this.lente, List<Obra> obras = const []}) {
    trocaObras(obras);
  }

  Estante.json(Map<String, dynamic> j)
    : lente = Lente((j['w'] as num).toDouble(), (j['h'] as num).toDouble()) {
    trocaObras([
      for (final o in j['obras'] as List) Obra.json(o as Map<String, dynamic>),
    ]);
    final f = j['fileiras'] as Map<String, dynamic>;
    LugarFila lugar(Map<dynamic, dynamic> q) {
      final vao = (q['vao'] as num? ?? 0).toDouble();
      return q['obj'] != null
          ? LugarFila.enfeite(
              q['k'] as String,
              null,
              (q['w'] as num).toDouble(),
              (q['h'] as num).toDouble(),
              vao,
            )
          : LugarFila.livro(_porId[q['id']]!.obra, q['vol'] as int, vao);
    }

    ordena(
      Fileiras(
        (f['esc'] as num).toDouble(),
        [
          for (final r in f['linhas'] as List)
            Fileira((r as Map)['i'] as int, [
              for (final q in r['its'] as List) lugar(q as Map),
            ], (r['fim'] as num).toDouble()),
        ],
        [for (final q in f['soltos'] as List? ?? []) lugar(q as Map)],
      ),
    );
  }

  Lente lente;
  final Map<String, ItemFila> _porId = {};

  /// As obras à mostra, na ordem da estante.
  final List<ItemFila> fila = [];
  final List<Caixa> _seq = [];
  final Map<String, Caixa> _objetos = {};
  Iterable<Caixa> get enfeites => _objetos.values;
  final List<Prateleira> _linhas = [];
  final List<Caixa> _soltos = [];
  double _esc = 2.5;
  double get escala => _esc;

  final MolaSolta pos = MolaSolta(185, 27);
  final MolaSolta folga = MolaSolta(300, 34, 1);
  final MolaSolta _ang = MolaSolta(170, 25, giroDeCapa);
  final MolaSolta _sobe = MolaSolta(170, 25);
  final Montador montador = Montador();
  Camera get _cam => montador.cam;
  ItemFila? foco;

  /// "Reduzir movimento" do sistema.
  bool calmo = false;

  /// Chamado quando a obra do meio muda.
  void Function()? aoTrocarFoco;

  // a janela de caixas que entram na conta
  int _i0 = 0, _i1 = 0;
  final Set<ItemFila> _ativos = {};
  final List<ItemFila> _saindo = [];
  final List<Caixa> _vis = [];
  final List<_Hora> _horas = [];

  // o mergulho
  double? _u;
  late Pontos _pontos;
  late Ponto _p;
  double _e = 0, _ya = 0, _xa = 0, _borda = 0, _outras = 0;
  Prateleira? _casa;
  Caixa? _eu;
  final Map<int, int> _recDe = {};

  // ---------- composição

  /// Troca os dados das obras sem mexer na ordem.
  void trocaObras(List<Obra> obras, [List<(Obra, Obra)>? so]) {
    final ficam = <String>{};
    for (final o in so == null ? obras : so.map((p) => p.$2)) {
      if (so == null) ficam.add(o.id);
      final it = _porId[o.id];
      if (it == null || (it.obra.volumes ?? 1) != (o.volumes ?? 1)) {
        _porId[o.id] = ItemFila(o);
      } else {
        it.obra = o;
        for (final b in it.caixas) {
          b.obra = o;
        }
      }
    }
    if (so == null && ficam.length != _porId.length) {
      _porId.removeWhere((k, _) => !ficam.contains(k));
    }
  }

  ItemFila? item(String id) => _porId[id];

  void ordena(Fileiras f) {
    _esc = f.escala;
    for (final it in fila) {
      it
        ..naFila = false
        ..indice = -1
        ..prateleira = null;
      for (final b in it.caixas) {
        b.prateleira = null;
      }
    }
    fila.clear();
    _seq.clear();
    _linhas.clear();
    _soltos.clear();
    final usados = <String>{};
    var sobra = 0.0;
    for (final r in f.linhas) {
      final l = Prateleira(r.i);
      var vao = 0.0, livros = false;
      for (final q in r.lugares) {
        vao += q.vao;
        Caixa b;
        if (q.chave != null) {
          b = _objeto(q);
          usados.add(q.chave!);
        } else {
          final it = _porId[q.obra!.id];
          if (it == null) continue;
          final k = q.volume == 0 ? 0 : q.volume - 1;
          if (k >= it.caixas.length) continue;
          b = it.caixas[k];
          livros = true;
          if (!it.naFila) {
            it
              ..naFila = true
              ..indice = fila.length;
            fila.add(it);
          }
          it.prateleira = l;
        }
        final ant = l.caixas.isEmpty ? null : l.caixas.last;
        b.vao = ant != null && ant.item != null && ant.item == b.item
            ? _vaoVolumes
            : ant != null
            ? prende(vao * _esc * .62, 12, 44)
            : vao * _esc;
        vao = 0;
        b
          ..prateleira = l
          ..ordem = l.caixas.length;
        l.caixas.add(b);
      }
      if (!livros) continue;
      l.margemE = l.caixas.first.vao;
      l.margemD = r.fim * _esc;
      if (_seq.isNotEmpty) l.caixas.first.vao += sobra + lente.w * .46;
      sobra = l.margemD;
      _linhas.add(l);
      for (final b in l.caixas) {
        b.seq = _seq.length;
        _seq.add(b);
      }
    }
    for (final q in f.soltos) {
      _soltos.add(
        _objeto(q)
          ..prateleira = null
          ..ordem = 0,
      );
      usados.add(q.chave!);
    }
    _objetos.removeWhere((k, _) => !usados.contains(k));
    for (final it in fila) {
      _mede(it);
    }
    _regua();
  }

  Caixa _objeto(LugarFila q) {
    final b = _objetos[q.chave!] ??= Caixa.enfeite(q.chave!);
    b
      ..enfeite = q.enfeite
      ..w = q.w * _esc
      ..h = q.h * _esc;
    b.t = b.h * .3;
    return b;
  }

  void _mede(ItemFila it) {
    for (final b in it.caixas) {
      b.h = arredonda(lente.livro * it.obra.altura);
      b.w = arredonda(b.h * 2 / 3);
      b.t = math.max(12, arredonda(b.h * it.obra.espessura(b.volume)));
    }
  }

  /// Muda o tamanho da tela. Precisa de um [ordena] depois.
  void mede(double w, double h) => lente = Lente(w, h);

  // ---------- a régua da fileira inteira
  double larguraRegua = 0;
  double larguraJanela = 100;
  final List<double?> inicioDoGrupo = [null, null, null];

  /// Largura do nome de cada grupo, medida por quem desenha.
  List<double> larguraDoNome = const [62, 34, 40];

  void _regua() {
    var x = 10.0, g = -1;
    Prateleira? linha;
    inicioDoGrupo.fillRange(0, 3, null);
    for (final i in fila) {
      if (i.grupo != g) {
        if (g >= 0) {
          x = math.max(x + 22, inicioDoGrupo[g]! + larguraDoNome[g] + 22);
        }
        g = i.grupo;
        inicioDoGrupo[g] ??= x;
      } else {
        x += i.prateleira != linha ? 13 : 5;
      }
      linha = i.prateleira;
      i.m0 = x;
      for (final b in i.caixas) {
        if (b.j > 0) x += 1.5;
        b.mx = x;
        x += i.obra.volumes != null ? 4 : 8;
      }
      i.m1 = x;
    }
    larguraRegua =
        math.max(x, g >= 0 ? inicioDoGrupo[g]! + larguraDoNome[g] : 0) + 10;
    var cheio = 0.0;
    for (final b in _seq) {
      if (!b.ehEnfeite) cheio += b.t + math.min(b.vao, 14);
    }
    larguraJanela = prende(
      arredonda(lente.w * .8 / (cheio == 0 ? 1 : cheio) * larguraRegua),
      40,
      190,
    );
  }

  double xNaRegua(ItemFila it) =>
      it.obra.volumes != null ? it.daVez.mx + 2 : it.m0 + 4;

  /// O meio da janela na régua, acompanhando a posição.
  double get xDaJanela {
    final n = fila.length;
    if (n == 0) return 0;
    final p = prende(pos.x, 0, n - 1.0);
    if (n == 1) return xNaRegua(fila[0]);
    final i = math.min(p.floor(), n - 2);
    return mistura(xNaRegua(fila[i]), xNaRegua(fila[i + 1]), p - i);
  }

  /// A obra mais perto de [x] na régua.
  int indiceNaRegua(double x) {
    var a = 0, b = fila.length - 1;
    while (a < b) {
      final m = (a + b) >> 1;
      if (fila[m].m1 < x) {
        a = m + 1;
      } else {
        b = m;
      }
    }
    if (a > 0 && x - fila[a - 1].m1 < fila[a].m0 - x) a--;
    return a;
  }

  // ---------- o mergulho

  /// Prepara a fileira para receber a câmera no livro de chave [chave].
  bool prepara(String chave, Pontos pontos) {
    final corte = chave.lastIndexOf(':');
    var it = _porId[chave];
    var vol = 0;
    if (it == null && corte > 0) {
      it = _porId[chave.substring(0, corte)];
      vol = int.tryParse(chave.substring(corte + 1)) ?? 0;
    }
    if (it == null || !it.naFila) return false;
    _paraTudo();
    pos
      ..x = pos.alvo = it.indice.toDouble()
      ..v = 0;
    final o = it.obra;
    if (o.volumes != null) {
      final v = o.lendo || vol == 0 ? o.volumeAtual : vol;
      it._poeVolume(v - 1.0);
    }
    _trocaFoco(it);
    return pontos.itens.containsKey(it.daVez.chave) && mergulho(0, pontos);
  }

  /// Assenta tudo antes de voltar: a câmera sai de uma fileira parada.
  void recolhe() {
    for (final h in [..._horas]) {
      h.faz();
    }
    final f = foco, v = f?.volumeAlvo;
    _paraTudo();
    if (f != null) f._poeVolume(v!);
  }

  void _paraTudo() {
    _horas.clear();
    pos
      ..x = pos.alvo
      ..v = 0;
    folga
      ..x = folga.alvo = 1
      ..v = 0;
    _ang
      ..x = _ang.alvo = giroDeCapa
      ..v = 0;
    _sobe
      ..x = _sobe.alvo = 0
      ..v = 0;
    _quente = null;
    _saindo.clear();
    for (final i in _ativos) {
      i._assenta();
      i.desvioTitulo = 0;
    }
    _ativos.clear();
    for (final b in _objetos.values) {
      b
        .._assenta()
        ..sobe = 0;
    }
  }

  /// Põe a câmera no ponto [u] do mergulho (0 = estante, 1 = prateleira).
  bool mergulho(double u, Pontos pontos) {
    final f = foco;
    if (f == null) return false;
    final p = pontos.itens[f.daVez.chave];
    if (p == null) return false;
    _u = u;
    _pontos = pontos;
    _p = p;
    return true;
  }

  /// A câmera pousou: a prateleira fica aberta e responde ao toque.
  void pousa() => _u = null;
  bool get voando => _u != null;

  /// Quanto da viagem já foi, na curva da câmera (0 a 1).
  double get avancoDoVoo => _e;

  void _poeVoo() {
    final u = _u!, g = lente, a = _pontos, p = _p;
    final e = jerkMinimo(math.pow(u, .9).toDouble());
    final rec = u < .34 ? -.022 * sino(u / .34) : 0.0;
    final z = math.exp(math.log(_esc) * (1 - (e + rec)));
    final ya = a.linhas[p.i]!.y;
    final vira = p.x < g.cx - g.w * .04 ? -1 : 1;
    final oy = mistura(a.horizonte - g.horizonte, 0, e);
    final sx = (p.x - g.cx) * (1 - jerkMinimo(u * 1.04));
    final sy = mistura(ya - g.horizonte, g.chao, e);
    _e = e;
    _ya = ya;
    _xa = p.x;
    _casa = foco!.prateleira;
    _eu = foco!.daVez;
    final o = sino(math.pow(u, .86).toDouble());
    _cam.f = g.foco;
    _cam.mira(
      vira * o * 13 * rad,
      -o * 3.2 * rad,
      sx * z,
      (sy - oy) * z,
      -g.foco * z,
      oy,
      z,
    );
    _borda = mistura(a.borda, 8, e);
    _outras = 1 - suave((u - .48) / .2);
  }

  // ---------- a fileira: o vão entre vizinhos é medido na tela

  void _cantos(Caixa b) {
    final c = math.cos(b.giro * rad), s = math.sin(b.giro * rad);
    final zt = b.w / 2 * s.abs() + b.t / 2 * c.abs();
    b.puxa =
        40 * b.a +
        26 * b._hv * (1 - b.a) +
        (identical(b.item, foco) ? 90 * _sobe.x : 0);
    b.e = (b.w * c.abs() + b.t * s.abs()) / 2;
    final wc = b.w / 2 * c, ws = b.w / 2 * s;
    final tc = b.t / 2 * c, ts = b.t / 2 * s, k = b.puxa - zt;
    b
      .._q0 = -wc - ts
      .._k0 = ws - tc + k
      .._q1 = -wc + ts
      .._k1 = ws + tc + k
      .._q2 = wc - ts
      .._k2 = -ws - tc + k
      .._q3 = wc + ts
      .._k3 = -ws + tc + k;
  }

  double _centro(ItemFila it) {
    final n = it.caixas.length;
    if (n == 1) return it.caixas[0].x0;
    final v = prende(it.volume, 0, n - 1);
    final i = math.min(n - 2, v.floor());
    return mistura(it.caixas[i].x0, it.caixas[i + 1].x0, v - i);
  }

  /// Escolhe quem entra na conta: as prateleiras que cabem na tela com [p] no
  /// meio, inteiras.
  void _janela(double p) {
    final n = fila.length;
    final a = fila[prende(p.floorToDouble(), 0, n - 1.0).toInt()];
    final z = fila[prende(p.ceilToDouble(), 0, n - 1.0).toInt()];
    final limite = lente.w * .5 + 420;
    var i = a.caixas.first.seq, soma = 0.0;
    while (i > 0 && soma < limite) {
      final b = _seq[--i];
      soma += (b.ehEnfeite ? b.w : b.t) + _seq[i + 1].vao;
    }
    _i0 = _seq[i].prateleira!.caixas.first.seq;
    i = z.caixas.last.seq;
    soma = 0;
    while (i < _seq.length - 1 && soma < limite) {
      final b = _seq[++i];
      soma += (b.ehEnfeite ? b.w : b.t) + b.vao;
    }
    _i1 = _seq[i].prateleira!.caixas.last.seq + 1;
  }

  void _arruma(double p) {
    final n = fila.length;
    if (n == 0) return;
    _janela(p);
    final sq = _seq, i0 = _i0, i1 = _i1;
    for (var s = i0; s < i1; s++) {
      final b = sq[s], it = b.item;
      b.cd = b.ce = 0;
      if (it == null) {
        b
          ..puxa = 26 * b._hv
          ..sobe = 5 * b._hv
          ..e = b.w / 2;
        b
          .._q0 = -b.e
          .._q1 = b.e
          .._k0 = b.puxa - b.t / 2
          .._k1 = b._k0;
        continue;
      }
      // A janela pode começar no meio de uma coleção comprida.
      if (b.j == 0 || s == i0) {
        it.a = folga.x * it.abre * suave(1 - (it.indice - p).abs());
      }
      b.a =
          it.a *
          (it.caixas.length > 1 ? suave(1 - (b.j - it.volume).abs()) : 1);
      b.giro = 90 - (90 - _ang.x) * b.a - 8 * b._hv * (1 - b.a);
      _cantos(b);
    }
    final i = prende(p.floorToDouble(), 0, math.max(0, n - 2.0)).toInt();
    final fr = p - i, foco = lente.foco;
    for (var r = 0; r < 4; r++) {
      var ant = sq[i0];
      ant.x0 = 0;
      for (var s = i0 + 1; s < i1; s++) {
        final b = sq[s];
        b.x0 = ant.x0 + ant.e + ant.cd + b.vao + b.ce + b.e;
        ant = b;
      }
      double a;
      if (n == 1) {
        a = _centro(fila[0]) + p * 120;
      } else {
        final q = _centro(fila[i]), c = _centro(fila[i + 1]);
        a = fr < 0
            ? q + fr * 130
            : fr > 1
            ? c + (fr - 1) * 130
            : mistura(q, c, fr);
      }
      for (var s = i0; s < i1; s++) {
        final b = sq[s];
        final x = b.x0 -= a;
        if (r == 3) continue;
        final cp = suave((87 - b.giro) / 24);
        var dir = -1e9, esq = 1e9;
        final nq = b.ehEnfeite ? 2 : 4;
        for (var m = 0; m < nq; m++) {
          final double dq, dk;
          switch (m) {
            case 0:
              dq = b._q0;
              dk = b._k0;
            case 1:
              dq = b._q1;
              dk = b._k1;
            case 2:
              dq = b._q2;
              dk = b._k2;
            default:
              dq = b._q3;
              dk = b._k3;
          }
          final q = x + dq, pj = q / (1 - dk / foco);
          final d = q > 0 ? pj : mistura(q, pj, cp), l = q < 0 ? pj : q;
          if (d > dir) dir = d;
          if (l < esq) esq = l;
        }
        b.cd = dir - x - b.e;
        b.ce = x - b.e - esq;
      }
    }
  }

  // ---------- um quadro

  double _raio(Caixa b) => math.max(0, (b.x - _cam.olho).abs() - b.e);

  /// Está na tela? Se sim, entra na lista de pintura.
  void _entra(Caixa b, double x, int mais) {
    final g = lente;
    _cam.naTela(x, b.py, 0);
    final k = _cam.pk, cx = _cam.px, cy = _cam.py, m = (b.e + b.w) / k;
    if (k < .1 ||
        cx + m < -g.cx - 40 ||
        cx - m > g.w - g.cx + 40 ||
        cy - b.h / k * 1.15 > g.h - g.horizonte + 30 ||
        cy < -g.horizonte - 60) {
      return;
    }
    b.x = x;
    _poe(b, x, 6000 + mais - arredonda(math.min(_raio(b), 5500)).toInt());
  }

  void _poe(Caixa b, double x, int z, {double up = 0}) {
    b.z = z;
    if (b.ehEnfeite) {
      b
        ..xx = 1
        ..xy = 0
        ..xz = 0
        ..yx = 0
        ..yy = 1
        ..yz = 0
        ..ox = x
        ..oy = b.py - b.sobe
        ..oz = -b.t * .5 + b.puxa
        ..chaoX = x
        ..chaoY = b.py
        ..chaoZ = -b.t * .5 + b.puxa
        ..sombra = 1 - math.min(1, b.sobe / 60)
        ..reflexo = 1;
      _vis.add(b);
      return;
    }
    final pe = prende(b._emPe, 0, 1.03);
    b.ficaDePe(x, b.py, b.puxa, b.sobe);
    if (pe != 1) {
      // Chega deitado para trás e se levanta.
      final fi = (1 - pe) * 34 * rad;
      final cf = math.cos(fi), sf = math.sin(fi);
      final c = b.xx, s = -b.xz;
      final zt = b.w / 2 * s.abs() + b.t / 2 * c.abs();
      b
        ..xy = s * sf
        ..xz = -s * cf
        ..yy = cf
        ..yz = sf
        ..zy = -c * sf
        ..zz = c * cf
        ..oy = b.py - b.sobe - zt * sf
        ..oz = zt * cf - 2 * zt + b.puxa;
    }
    b.oy -= 12 * up;
    final rp = b._emPe > .75;
    final chega = _u != null ? b._chega : 1.0;
    b
      ..sombra = prende(b._emPe, 0, 1) * (1 - .45 * up) * chega
      ..reflexo = rp ? prende(b._emPe * 4 - 3, 0, 1) * (1 - .6 * up) * chega : 0
      ..alfa = prende(b._emPe * 5 - .1, 0, 1) * (_u != null ? b.alfa : 1);
    if (b._emPe <= .9) b.fita = false;
    _vis.add(b);
  }

  void _le(Caixa b) {
    final it = b.item!, o = it.obra;
    final cur = o.volumes != null ? o.volumeAtual - 1 : 0;
    b.miolo = o.terminada || b.j < cur
        ? 1
        : b.j > cur
        ? 0
        : prende(it.pagina, 0, 1);
    b.fita = o.lendo && b.j == cur;
  }

  void _voa(Caixa b) {
    final u = _u!, d = _pontos.itens[b.chave];
    if (d == null) return;
    final la = _pontos.linhas[d.i];
    if (la == null) return;
    b.tampo = _recDe[d.i] ?? -1;
    b
      ..brilho = -99
      ..lido = 0;
    final casa = b.prateleira != null && identical(b.prateleira, _casa);
    if (!b.ehEnfeite) {
      _le(b);
      b.fita = b.fita && casa && u > .7;
      b.fitaEscala = suave((u - .7) / .24);
    }
    if (!casa) {
      b.alfa = _outras;
      if (b.alfa < .01) return;
      b.py = (la.y - _ya) * _esc;
      b.giro = b.ehEnfeite ? 90 : d.a;
      if (b.ehEnfeite) {
        b.e = b.w / 2;
      } else {
        _cantos(b);
      }
      b.puxa = d.z * _esc + (b.ehEnfeite ? b.t / 2 : 0);
      b.sobe = 0;
      b._chega = 1;
      _entra(b, (d.x - _xa) * _esc, 0);
      return;
    }
    final eu = identical(b, _eu);
    var k = (b.ordem - _eu!.ordem).abs();
    if (!b.ehEnfeite && b.item!.caixas.length > 1) {
      for (final v in b.item!.caixas) {
        if (v.prateleira != null) {
          k = math.min(k, (v.ordem - _eu!.ordem).abs());
        }
      }
    }
    final at = math.min(.15, k * .011);
    final v = prende((u - at) / (1 - .15), 0, 1), ei = jerkMinimo(v);
    final x = mistura((d.x - _xa) * _esc, b.x0, ei);
    b
      ..alfa = 1
      ..py = 0
      ..sobe = mistura(
        math.max(0, la.y - d.y) * _esc,
        b.ehEnfeite ? b.sobe : 0,
        ei,
      )
      .._chega = 1
      ..lido = _e;
    if (b.ehEnfeite) {
      b.puxa = mistura(d.z * _esc + b.t / 2, b.puxa, ei);
      _entra(b, x, 0);
      return;
    }
    var th = b.giro, zp = mistura(d.z * _esc, b.puxa, ei);
    if (eu) {
      final g = prende((u - .13) / .69, 0, 1);
      final m = 1 - math.pow(1 - g, 3) * (1 + 3 * g);
      const c = 1.25;
      final w = m - 1, volta = 1 + (c + 1) * w * w * w + c * w * w;
      th = d.a > 40
          ? mistura(d.a, b.giro, volta)
          : mistura(d.a, b.giro, m) +
                24 *
                    math.sin(math.pi * g) *
                    math.sin(2 * math.pi * g * .5 + .2) *
                    (1 - g);
      zp += b.w * 1.02 * jerkMinimo(u / .36) * (1 - jerkMinimo((u - .46) / .5));
      b._chega = 1 - .75 * sino(u);
    } else {
      th = mistura(d.a, b.giro, jerkMinimo((u - .02 - at) / .52));
      if (d.a > 40 && b.item!.caixas.length == 1) {
        th += (x < 0 ? -1 : 1) * 8 * sino((u - .08 - at) / .72);
      }
    }
    b.giro = th;
    _cantos(b);
    b.puxa = zp;
    if (eu) {
      final kb = (u - .36) / .46;
      if (kb > 0 && kb < 1) b.brilho = -.45 + 1.9 * kb;
    }
    _entra(b, x, eu ? 6000 : 0);
  }

  /// Faz a conta de um quadro e escreve as faces, de trás para a frente.
  ///
  /// [tampoEntra] é a opacidade do tampo enquanto a fileira aparece.
  Faces monta({double tampoEntra = 1}) {
    final m = montador..comeca(), g = lente;
    _vis.clear();
    if (fila.isEmpty) return m.f;
    m.vidro =
        alturaReflexo / math.max(8, g.chao * g.zFrente / (g.foco - g.zFrente));
    _arruma(pos.x);
    if (_u != null) {
      _poeVoo();
    } else {
      _cam.f = g.foco;
      _cam.mira(0, 0, 0, g.chao, -g.foco, 0, 1);
    }
    _tampos(tampoEntra);
    if (_u != null) {
      // Só quem estava à vista na estante faz a viagem.
      for (final c in _pontos.itens.keys) {
        final b = _caixaDe(c);
        if (b != null) _voa(b);
      }
    } else {
      _parada();
    }
    for (final b in _vis) {
      m.sombra(b);
    }
    for (final b in _vis) {
      m.reflexo(b);
    }
    for (final l in _linhas) {
      if (l._rec < 0) continue;
      m.borda(g, l._xa, l._xb, _yDe(l.i), _bordaAgora, l._alfa);
    }
    if (_u != null) {
      _pontos.linhas.forEach((i, la) {
        if (_feitas.contains(i)) return;
        m.borda(
          g,
          (la.x0 - _xa) * _esc,
          (la.x1 - _xa) * _esc,
          (la.y - _ya) * _esc,
          _borda,
          _outras,
        );
      });
    }
    ordenaPorZ(_vis);
    for (final b in _vis) {
      m.corpo(b);
    }
    return m.f;
  }

  Caixa? _caixaDe(String chave) {
    final e = _objetos[chave];
    if (e != null) return e;
    final it = _porId[chave];
    if (it != null) return it.naFila ? it.caixas[0] : null;
    final c = chave.lastIndexOf(':');
    if (c < 0) return null;
    final i = _porId[chave.substring(0, c)];
    final v = int.tryParse(chave.substring(c + 1));
    if (i == null || !i.naFila || v == null || v > i.caixas.length) return null;
    return i.caixas[v - 1];
  }

  double get _bordaAgora => _u == null ? 8 : _borda;
  double _yDe(int i) {
    if (_u == null) return 0;
    final la = _pontos.linhas[i];
    return la == null ? 0 : (la.y - _ya) * _esc;
  }

  final Set<int> _feitas = {};

  void _tampos(double entra) {
    final m = montador, g = lente;
    _feitas.clear();
    _recDe.clear();
    for (final l in _linhas) {
      l._rec = -1;
    }
    final p0 = _seq[_i0].prateleira, p1 = _seq[_i1 - 1].prateleira;
    var dentro = false;
    for (final l in _linhas) {
      if (identical(l, p0)) dentro = true;
      final la = _u == null ? null : _pontos.linhas[l.i];
      if (_u != null && la != null) _feitas.add(l.i);
      if (!dentro && la == null) continue;
      if (_u == null) {
        final (a, b) = _pontas(l);
        l._alfa = b < -g.w / 2 - 200 || a > g.w / 2 + 200 ? 0 : entra;
        l
          .._xa = a
          .._xb = b;
      } else if (la != null) {
        final casa = identical(l, _casa), e = casa ? _e : 0.0;
        l
          .._xa = (la.x0 - _xa) * _esc
          .._xb = (la.x1 - _xa) * _esc
          .._alfa = casa ? 1 : _outras;
        if (casa) {
          final (a, b) = _pontas(l);
          l
            .._xa = mistura(l._xa, a, e)
            .._xb = mistura(l._xb, b, e);
        }
      } else {
        l._alfa = 0;
      }
      l._rec = m.tampo(
        g,
        g.cx,
        g.horizonte,
        l._xa,
        l._xb,
        _yDe(l.i),
        _bordaAgora,
        l._alfa,
      );
      _recDe[l.i] = l._rec;
      if (_u == null && identical(l, p1)) break;
    }
    if (_u == null) return;
    _pontos.linhas.forEach((i, la) {
      if (_feitas.contains(i)) return;
      _recDe[i] = m.tampo(
        g,
        g.cx,
        g.horizonte,
        (la.x0 - _xa) * _esc,
        (la.x1 - _xa) * _esc,
        (la.y - _ya) * _esc,
        _borda,
        _outras,
      );
    });
  }

  (double, double) _pontas(Prateleira l) {
    final p = l.caixas.first, q = l.caixas.last;
    var dx = 0.0;
    for (final b in l.caixas) {
      if (b.item != null && !identical(b.item, foco)) {
        dx = b.item!.desvio;
        break;
      }
    }
    return (p.x0 - p.e - l.margemE + dx, q.x0 + q.e + l.margemD + dx);
  }

  void _parada() {
    final meia = lente.w / 2 + 60;
    for (var s = _i0; s < _i1; s++) {
      final b = _seq[s], it = b.item;
      b
        ..py = 0
        ..sobe = it == null ? b.sobe : 0
        ..tampo = b.prateleira!._rec
        ..alfa = 1
        ..brilho = -99;
      if (it == null) {
        b.x = b.x0 + (b._desvio?.x ?? 0);
        if (b.x.abs() - b.e > meia + 40) continue;
        final x = _parado ? arredonda(b.x - b.w / 2) + b.w / 2 : b.x;
        _poe(b, x, _zParado(b, 5000));
        continue;
      }
      b.x = b.x0 + it.desvio;
      if (b.x.abs() - b.e > meia + 80) continue;
      _le(b);
      b
        ..fitaEscala = 1
        ..lido = 1;
      if (b._emPe <= .005) continue;
      final eu = identical(it, foco);
      var x = b.x;
      if (_parado && (b.giro - 90).abs() < .01) {
        x = arredonda(x - b.t / 2) + b.t / 2;
      }
      final mexe = eu && (_sobe.x > .01 || _sobe.alvo > 0);
      _poe(b, x, _zParado(b, mexe ? 9000 : 5000), up: eu ? _sobe.x : 0);
    }
    for (final it in _saindo) {
      for (final b in it.caixas) {
        b
          ..a = it.abre
          ..py = 0
          ..sobe = 0
          ..alfa = 1
          ..brilho = -99
          ..fita = false
          ..lido = 1;
        if (b._emPe <= .01) continue;
        final aberto = !(it.caixas.length > 1 && (b.j - it.volume).abs() > .5);
        b.giro = 90 - (90 - _ang.x) * b.a * (aberto ? 1 : 0);
        _cantos(b);
        b.puxa -= 70 * (1 - b._emPe);
        if (b.x.abs() - b.e > meia + 80) continue;
        b.tampo = _seq[_i0].prateleira!._rec;
        _poe(b, b.x, _zParado(b, 1200));
      }
    }
  }

  int _zParado(Caixa b, int base) =>
      arredonda(base - math.min(math.max(0, b.x.abs() - b.e), 1100.0)).toInt();

  // ---------- movimento

  bool _parado = false;
  bool get parado => _parado;

  /// A vista já entrou: antes disso nada abre nem mostra título.
  bool entrou = true;

  /// Quanto o livro do meio folheia: ligado enquanto a régua é arrastada.
  bool folheando = false;

  void depois(double ms, void Function() faz) => _horas.add(_Hora(ms, faz));

  bool _anda(MolaSolta? m, double ms) {
    if (m == null) return false;
    if (calmo) {
      final f = m.x != m.alvo;
      m
        ..x = m.alvo
        ..v = 0;
      return f;
    }
    return (m.x != m.alvo || m.v != 0) && m.passo(ms);
  }

  /// Anda as molas da prateleira aberta. `true` enquanto algo se mexe.
  bool passo(double ms) {
    if (_u != null || fila.isEmpty) return false;
    var mexe = false;
    if (_horas.isNotEmpty) {
      mexe = true;
      for (final h in [..._horas]) {
        h.falta -= ms;
        if (h.falta <= 0 && _horas.remove(h)) h.faz();
      }
    }
    final arr = _arr;
    if (arr != null && arr.ligado) {
      pos
        ..x = pos.alvo = _resolve(arr.caixa, arr.x0 + arr.dx)
        ..v = 0;
      if (arr.vel.abs() > .01) mexe = true;
    } else {
      mexe = _anda(pos, ms) || mexe;
    }
    final vel = arr != null && arr.ligado ? arr.vel : pos.v;
    folga.alvo = !entrou || (pos.alvo - pos.x).abs() > 2.2 || vel.abs() > 12
        ? 0
        : 1;
    mexe = _anda(folga, ms) || mexe;
    mexe = _anda(_ang, ms) || mexe;
    mexe = _anda(_sobe, ms) || mexe;
    _janela(pos.x);
    for (var s = _i0; s < _i1; s++) {
      final it = _seq[s].item;
      if (it != null && _seq[s].j == 0) _ativos.add(it);
      if (it == null) {
        final b = _seq[s];
        mexe = _anda(b._sobre, ms) || mexe;
        mexe = _anda(b._desvio, ms) || mexe;
      }
    }
    List<ItemFila>? fora;
    for (final it in _ativos) {
      final m = it._m;
      if (m != null) {
        mexe = _anda(m.desvio, ms) || mexe;
        mexe = _anda(m.abre, ms) || mexe;
        mexe = _anda(m.volume, ms) || mexe;
        mexe = _anda(m.pagina, ms) || mexe;
      }
      for (final b in it.caixas) {
        if (b.espera > 0) {
          b.espera -= ms;
          mexe = true;
        } else {
          mexe = _anda(b._pe, ms) || mexe;
        }
        mexe = _anda(b._sobre, ms) || mexe;
      }
      final dentro =
          it.naFila &&
          it.caixas.last.seq >= _i0 - 40 &&
          it.caixas.first.seq < _i1 + 40;
      if (!dentro && !_saindo.contains(it)) (fora ??= []).add(it);
    }
    if (fora != null) {
      for (final it in fora) {
        it._assenta();
        _ativos.remove(it);
      }
    }
    if (_saindo.isNotEmpty) {
      _saindo.removeWhere((it) {
        final foi = it.caixas.every((b) => b._emPe <= .01 && b.espera <= 0);
        if (foi) {
          it._assenta();
          _ativos.remove(it);
        }
        return foi;
      });
    }
    _aponta();
    if (_quente != null && _quente!.sobre.alvo != _quente!.sobre.x) mexe = true;
    final k = prende(arredonda(pos.x), 0, fila.length - 1.0).toInt();
    if ((pos.alvo - pos.x).abs() < 1.3 && !folheando) _trocaFoco(fila[k]);
    _parado = !mexe;
    return mexe;
  }

  void _trocaFoco(ItemFila? it) {
    if (identical(it, foco)) return;
    foco = it;
    aoTrocarFoco?.call();
  }

  // ---------- títulos

  /// Vão entre um título e o próximo; a letra e as larguras vêm de fora.
  double vaoTitulo = 60;

  /// Põe no lugar os títulos à vista e devolve de qual a qual.
  (int, int) titulos(
    double ms,
    double Function(ItemFila) larguraDe, {
    required void Function() aindaMexe,
  }) {
    final n = fila.length;
    if (n == 0) return (0, 0);
    final p = pos.x;
    final a = prende(p.floorToDouble(), 0, math.max(0, n - 2.0)).toInt();
    final fr = p - a;
    double larg(int k) {
      final i = fila[k];
      return i.larguraTitulo == 0
          ? i.larguraTitulo = larguraDe(i)
          : i.larguraTitulo;
    }

    // Distância do título a até o ponto do meio.
    final passo = n == 1 ? 160.0 : (larg(a) + larg(a + 1)) / 2 + vaoTitulo;
    final meio = n == 1
        ? p * 160
        : fr < 0
        ? fr * 160
        : fr > 1
        ? passo + (fr - 1) * 160
        : fr * passo;
    final borda = lente.w / 2 + 40;
    final fator = calmo ? 1.0 : 1 - math.pow(.7, ms / (1000 / 60)).toDouble();
    void anda(int k, double x) {
      final i = fila[k];
      i.xTitulo = x + i.desvioTitulo;
      if (i.desvioTitulo != 0) {
        i.desvioTitulo *= math.exp(-ms / 90);
        if (i.desvioTitulo.abs() < .3) i.desvioTitulo = 0;
        aindaMexe();
      }
      final perto = suave(1 - (k - p).abs()) * i.abre;
      final alvo = !entrou
          ? 0.0
          : _sobe.alvo > 0 && !identical(i, foco)
          ? 0.0
          : mistura(.24 * (.25 + .75 * folga.x), 1, perto);
      i.opacidadeTitulo += (alvo - i.opacidadeTitulo) * fator;
      if ((alvo - i.opacidadeTitulo).abs() < .012) {
        i.opacidadeTitulo = alvo;
      } else {
        aindaMexe();
      }
    }

    var k0 = a, x = -meio;
    anda(a, x);
    while (k0 > 0 && x + larg(k0) / 2 > -borda) {
      x -= (larg(k0) + larg(k0 - 1)) / 2 + vaoTitulo;
      anda(--k0, x);
    }
    var k1 = a;
    x = -meio;
    while (k1 < n - 1 && x - larg(k1) / 2 < borda) {
      x += (larg(k1) + larg(k1 + 1)) / 2 + vaoTitulo;
      anda(++k1, x);
    }
    return (k0, k1 + 1);
  }

  /// O autor só aparece embaixo do título que já chegou ao meio.
  double opacidadeDoAutor(ItemFila i) =>
      prende(suave(1 - (i.indice - pos.x).abs()) * i.abre * 2.2 - 1.2, 0, 1);

  void esqueceTitulos() {
    for (final i in _porId.values) {
      i.larguraTitulo = 0;
    }
  }

  // ---------- mouse
  // Todos os pontos chegam medidos a partir do meio da tela e do horizonte.
  double _mx = 0, _my = 0;
  bool _temMouse = false;
  Caixa? _quente;
  _Arrasto? _arr;
  bool get arrastando => _arr?.ligado ?? false;

  /// O que está sob o mouse muda a seta: mão, mão fechada ou nada.
  bool sobreAlgo = false;

  Caixa? _sobreQuem(double x, double y) {
    for (var s = _i0; s < _i1; s++) {
      final b = _seq[s];
      final e = b.x - b.e - b.ce - (s > _i0 ? _vaoNaTela(b) / 2 : 0);
      final d =
          b.x + b.e + b.cd + (s < _i1 - 1 ? _vaoNaTela(_seq[s + 1]) / 2 : 0);
      if (x >= math.max(e, b.x - b.e - 20) && x < math.min(d, b.x + b.e + 20)) {
        return y > lente.chao - b.h - b._hv * 6 - 4 && y < lente.chao + 14
            ? b
            : null;
      }
    }
    return null;
  }

  double _vaoNaTela(Caixa b) => b.vao;

  bool _aberta(Caixa b) => identical(b.item, foco) && b.a > .5;

  void _aponta() {
    final b =
        _temMouse &&
            !arrastando &&
            !folheando &&
            pos.v.abs() < 2.5 &&
            (pos.alvo - pos.x).abs() < .4 &&
            _sobe.alvo == 0
        ? _sobreQuem(_mx, _my)
        : null;
    final h = b != null && !_aberta(b) ? b : null;
    if (!identical(h, _quente)) {
      _quente?.sobre.alvo = 0;
      _quente = h;
      h?.sobre.alvo = 1;
    }
    _ang.alvo = folheando
        ? _folheia
        : b != null && _aberta(b)
        ? 0
        : giroDeCapa;
    sobreAlgo = b != null;
  }

  void mouse(double x, double y) {
    _mx = x - lente.cx;
    _my = y - lente.horizonte;
    _temMouse = true;
  }

  void mouseSaiu() => _temMouse = false;

  void aperta(double x, double y) {
    if (fila.isEmpty || _u != null) return;
    mouse(x, y);
    final alvo = _sobreQuem(_mx, _my);
    var b = alvo;
    if (b == null) {
      for (var s = _i0; s < _i1; s++) {
        final c = _seq[s];
        if (b == null || (c.x - _mx).abs() < (b.x - _mx).abs()) b = c;
      }
    }
    _arr = _Arrasto(b!, alvo, b.x, x);
  }

  void arrasta(double x, double y, double agora) {
    mouse(x, y);
    final a = _arr;
    if (a == null) return;
    final d = x - a.ex;
    if (!a.ligado && d.abs() > 5) {
      a
        ..ligado = true
        ..ex += d.sign * 5;
      a.caixa._sobre?.alvo = 0;
      _arruma(pos.x);
      a.x0 = a.caixa.x0;
    }
    if (!a.ligado) return;
    a.dx = x - a.ex;
    a.h.add((agora, pos.x));
    while (a.h.length > 2 && agora - a.h.first.$1 > 90) {
      a.h.removeAt(0);
    }
    final (t, p) = a.h.first;
    a.vel = agora - t > 8 ? (pos.x - p) / (agora - t) * 1000 : 0;
  }

  /// Solta. Se foi um clique, devolve o que foi clicado.
  Clique? solta(double agora, {bool cancela = false}) {
    final a = _arr;
    if (a == null) return null;
    _arr = null;
    if (a.ligado) {
      final velho = a.h.isNotEmpty && agora - a.h.last.$1 > 90;
      final v = velho ? 0.0 : prende(a.vel, -26, 26);
      pos
        ..v = v
        ..alvo = prende(arredonda(pos.x + v * .2), 0, fila.length - 1.0);
      return null;
    }
    final b = a.alvo;
    if (cancela || b == null) return null;
    if (b.ehEnfeite) return Clique(b, CliqueEm.enfeite);
    if (_aberta(b)) return Clique(b, CliqueEm.aberto);
    final it = b.item!;
    if (identical(it, foco)) return Clique(b, CliqueEm.volume);
    if (it.obra.volumes != null && !it.obra.lendo) {
      it._molas.volume.alvo = b.j.toDouble();
    }
    vai(it.indice);
    return Clique(b, CliqueEm.outro);
  }

  /// Mostra no corte do livro do meio a página da régua, sem mudar o dado.
  void mostraPagina(double x) {
    final m = foco?._molas.pagina;
    if (m == null) return;
    m
      ..x = m.alvo = x
      ..v = 0;
  }

  /// Vira para a frente o volume [v] de quem está no meio, sem mudar o dado.
  void mostraVolume(int v) => foco?._molas.volume.alvo = v - 1.0;

  /// Acha a posição em que a caixa agarrada fica exatamente sob o cursor.
  double _resolve(Caixa c, double alvo) {
    final n = fila.length;
    double onde(double m) {
      _arruma(m);
      if (c.seq < _i0) return double.negativeInfinity;
      if (c.seq >= _i1) return double.infinity;
      return c.x0;
    }

    var raio = 3.0;
    var a = math.max(-1.6, pos.x - raio), z = math.min(n + .6, pos.x + raio);
    while (a > -1.6 && onde(a) <= alvo) {
      raio *= 3;
      a = math.max(-1.6, pos.x - raio);
    }
    raio = 3;
    while (z < n + .6 && onde(z) > alvo) {
      raio *= 3;
      z = math.min(n + .6, pos.x + raio);
    }
    while (z - a > 2e-4) {
      final m = (a + z) / 2;
      if (onde(m) > alvo) {
        a = m;
      } else {
        z = m;
      }
    }
    var p = (a + z) / 2;
    final f = n - 1;
    if (p < 0) {
      p *= .5;
    } else if (p > f) {
      p = f + (p - f) * .5;
    }
    return p;
  }

  void vai(int k) =>
      pos.alvo = prende(k.toDouble(), 0, math.max(0, fila.length - 1.0));
  int get rumo =>
      prende(arredonda(pos.alvo), 0, math.max(0, fila.length - 1.0)).toInt();

  double _ultRoda = -1e9, _acum = 0;
  _Hora? _tRoda;

  /// Roda do mouse (passo cheio troca de livro) ou dedos no touchpad.
  void roda(double d, double agora) {
    if (d == 0 || fila.isEmpty) return;
    final n = fila.length, dt = agora - _ultRoda;
    _ultRoda = agora;
    if (_tRoda != null) _horas.remove(_tRoda);
    _tRoda = null;
    if (d.abs() >= 90 && dt > 34) {
      pos.alvo = prende(arredonda(pos.alvo) + d.sign, 0, n - 1.0);
      _acum = 0;
      return;
    }
    pos.alvo = prende(pos.alvo + prende(d, -90, 90) / 150, -.12, n - .88);
    _acum = d.sign;
    _tRoda = _Hora(120, () {
      pos.alvo = prende(arredonda(pos.alvo + .24 * _acum), 0, n - 1.0);
    });
    _horas.add(_tRoda!);
  }

  // ---------- mudanças nos dados

  /// Os dados de [id] mudaram (já em [trocaObras]).
  ///
  /// [reordena] refaz a composição quando a obra troca de grupo: o livro vem
  /// à frente, a fileira corre por trás e abre o lugar novo.
  void muda(String id, Obra antes, void Function() reordena) {
    final it = _porId[id];
    if (it == null) return;
    final o = it.obra, m = it._molas;
    _ativos.add(it);
    m.pagina.alvo = it.paginaAlvo;
    if (o.volumes != null && m.volume.alvo != o.volumeAtual - 1) {
      m.volume.alvo = o.volumeAtual - 1.0;
      m.pagina.x = m.pagina.alvo;
    }
    if (it.naFila && o.situacao != antes.situacao) {
      if (identical(it, foco)) {
        final fim = o.terminada;
        _sobe.alvo = calmo ? 0 : 1;
        _temMouse = false;
        depois(calmo ? 0 : (fim ? 340 : 150), () => _refaz(reordena));
        depois(fim ? 820 : 620, () => _sobe.alvo = 0);
      } else {
        _refaz(reordena);
      }
    }
  }

  /// Troca a composição da fileira sem saltos: cada livro sai de onde estava.
  void refaz(void Function() reordena) => _refaz(reordena);

  void _refaz(void Function() reordena) {
    if (fila.isEmpty) {
      reordena();
      return;
    }
    _arruma(pos.x);
    final eram = <ItemFila, (double, double, double)>{};
    for (var s = _i0; s < _i1; s++) {
      final it = _seq[s].item;
      if (it != null) eram[it] ??= (_centro(it) + it.desvio, it.a, it.xTitulo);
    }
    final objs = {
      for (var s = _i0; s < _i1; s++)
        if (_seq[s].ehEnfeite) _seq[s]: _seq[s].x,
    };
    final velhoFoco = foco;
    reordena();
    if (fila.isEmpty) {
      _trocaFoco(null);
      return;
    }
    final f = velhoFoco != null && velhoFoco.naFila
        ? velhoFoco
        : fila.where((i) => i.obra.lendo).firstOrNull ?? fila.first;
    _trocaFoco(f);
    final k = f.indice;
    pos
      ..x = pos.alvo = k.toDouble()
      ..v = 0;
    _arruma(pos.x);
    for (var s = _i0; s < _i1; s++) {
      final b = _seq[s], it = b.item;
      if (it == null) {
        final x = objs[b];
        b.x = b.x0;
        if (x != null && !calmo) {
          (b._desvio ??= MolaSolta(130, 23))
            ..x = x - b.x0
            ..v = 0
            ..alvo = 0;
        }
        continue;
      }
      if (b.j != 0) continue;
      final era = eram[it], m = it._molas;
      _ativos.add(it);
      if (era != null) {
        m.desvio
          ..x = calmo ? 0 : era.$1 - _centro(it)
          ..v = 0
          ..alvo = 0;
        m.abre
          ..x = it.a > .01 ? prende(era.$2 / it.a * m.abre.x, 0, 1) : 1
          ..alvo = 1;
        it.desvioTitulo = 0;
      } else {
        m.desvio.x = m.desvio.alvo = 0;
        final dist = (it.indice - k).abs();
        for (final v in it.caixas) {
          v.pe
            ..x = calmo ? 1 : 0
            ..v = 0
            ..alvo = 1;
          v.espera = calmo ? 0 : math.min(420, 140 + dist * 22.0 + v.j * 14);
        }
      }
    }
    var n = 0;
    eram.forEach((it, era) {
      if (it.naFila || calmo) return;
      it._molas.abre
        ..x = era.$2
        ..alvo = 0;
      for (final b in it.caixas) {
        b.espera = 14.0 * (n % 9) + b.j * 10;
        b.pe.alvo = 0;
      }
      n++;
      _saindo.add(it);
      _ativos.add(it);
    });
  }

  /// Os livros se levantam, do meio para as pontas.
  void entra() {
    if (fila.isEmpty) return;
    foco ??= fila.where((i) => i.obra.lendo).firstOrNull ?? fila.first;
    entrou = false;
    final k = foco!.indice, c = foco!.daVez;
    _janela(pos.x);
    for (var s = _i0; s < _i1; s++) {
      final b = _seq[s], it = b.item;
      if (it == null) continue;
      _ativos.add(it);
      b.pe
        ..x = calmo ? 1 : 0
        ..v = 0
        ..alvo = 1;
      final d = it.indice == k ? (b.j - c.j).abs() : (it.indice - k).abs() + 1;
      b.espera = calmo ? 0 : 20 + math.min(12, d) * 24;
    }
    folga.x = calmo ? 1 : 0;
    depois(calmo ? 0 : 170, () => entrou = true);
  }

  /// As caixas pintadas no último quadro.
  List<Caixa> get aVista => _vis;

  /// As faces do quadro atual como objetos. Só para teste.
  List<Pedaco> quadro() {
    final f = monta(), s = <Pedaco>[];
    for (var k = 0; k < f.n; k++) {
      final i = k * Faces.passo, d = f.d;
      s.add(
        Pedaco._(
          Face3D((d[i], d[i + 1], d[i + 2]), (d[i + 3], d[i + 4], d[i + 5]), (
            d[i + 6],
            d[i + 7],
            d[i + 8],
          )),
          Material3D.values[f.material[k]],
          d[i + 9],
          d[i + 10],
          d.sublist(i + 11, i + 24),
        ),
      );
    }
    return s;
  }
}

class _Arrasto {
  _Arrasto(this.caixa, this.alvo, this.x0, this.ex);
  final Caixa caixa;
  final Caixa? alvo;
  double x0;
  double ex;
  double dx = 0;
  double vel = 0;
  bool ligado = false;
  final List<(double, double)> h = [];
}

enum CliqueEm { aberto, volume, outro, enfeite }

class Clique {
  const Clique(this.caixa, this.em);
  final Caixa caixa;
  final CliqueEm em;
}

/// Ordena de trás para a frente sem criar nada; empate fica na ordem de
/// chegada. As listas são curtas e quase prontas.
void ordenaPorZ<T extends Caixa3D>(List<T> l) {
  for (var i = 1; i < l.length; i++) {
    final b = l[i];
    var j = i - 1;
    while (j >= 0 && l[j].z > b.z) {
      l[j + 1] = l[j];
      j--;
    }
    l[j + 1] = b;
  }
}
