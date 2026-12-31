/// A loja do calendário. Um evento é uma página das Anotações (linha de uma
/// tabela com coluna de data), um lançamento do Entretenimento ou um feriado.
/// Nada é cópia: mudar aqui muda a página, nas mesmas coleções das Anotações.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../nucleo/nucleo.dart';
import '../secoes/calendario/datas.dart';
import '../secoes/calendario/evento.dart';
import '../secoes/calendario/tipos.dart';
import 'entretenimento.dart' show Estado, LojaEntretenimento, Titulo, escreveDia;

export '../secoes/calendario/evento.dart';

part '../secoes/calendario/loja_leitura.dart';

const _paleta = ['azul', 'verde', 'lilas', 'coral', 'turquesa', 'rosa'];
const _ajuste = 'calendario';

/// O que muda quando se mexe só numa vez de algo que se repete, e a oferta de
/// mudar (ou apagar) todas.
class MudarTodos {
  const MudarTodos(this.texto, this.faz);
  final String texto;
  final VoidCallback faz;
}

/// Marca "não veio" nos campos de [LojaCalendario.muda], onde nulo apaga.
const naoMuda = Object();

class LojaCalendario extends LeituraCalendario {
  LojaCalendario(Nucleo nucleo, {LojaEntretenimento? obras}) : super(nucleo, obras) {
    _avisos = nucleo.documentos.observa().listen(_mudouFora);
    obras?.addListener(_mudaram);
  }

  late final StreamSubscription<AvisoDocumentos> _avisos;

  // ---- escrita

  static int _seq = 0;
  static final _sorte = math.Random();
  /// Só para teste: ids previsíveis.
  @visibleForTesting
  static String Function()? idFixo;
  static String _novoId() =>
      idFixo?.call() ??
      'n${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${(_seq++ % 36).toRadixString(36)}${_sorte.nextInt(1 << 20).toRadixString(36)}';

  void _escreveQuando(Pagina n, Quando q) {
    if (_solto(n)) {
      n.corpo['quando'] = q.escreve();
    } else {
      n.corpo['props'] = {...n.props, _baseDe(n).data!.id: q.escreve()};
    }
  }

  void _tocou(Pagina n) {
    n.guardadas = null;
    n.corpo['mod'] = Agora.hoje;
    _guarda(_solto(n) ? Colecoes.eventos : Colecoes.notas, n.id);
  }

  @override
  void _guardaTabela(Tabela b) {
    if (identical(b, _virtual)) {
      _tabelas[b.id] = b;
      _virtual = null;
    }
    _cores = null;
    _guarda(Colecoes.tabelas, b.id);
  }

  void _poeLinha(Tabela b, String id, [int? onde]) {
    final l = b.linhas;
    b.corpo['linhas'] = l..insert(onde == null || onde < 0 || onde > l.length ? l.length : onde, id);
    _guardaTabela(b);
  }

  void _tiraLinha(Tabela b, String id) {
    b.corpo['linhas'] = b.linhas..remove(id);
    _guardaTabela(b);
  }

  Evento cria({
    String tipo = 'evento',
    String titulo = '',
    required String d,
    String? h,
    String? df,
    String? hf,
    Mapa ev = const {},
    String? base,
    List<Object?>? doc,
    String? cor,
    String? rep,
  }) {
    final b = _base(base) ?? agenda, t = tipoEvento(tipo);
    if (h != null && hf == null && df == null && (t.dura ?? 0) != 0 && tipo != 'viagem') {
      final m = minutos(h) + t.dura!;
      if (m < 1440) hf = hora(m);
    }
    final id = _novoId();
    final n = Pagina(id, {
      'tipo': 'nota',
      'titulo': titulo,
      'base': b.id,
      'criada': Agora.hoje,
      'props': <String, Object?>{
        b.data!.id: Quando(d, h: h, df: df, hf: hf).escreve(),
        if (b.tipo != null) b.tipo!.id: tipo,
      },
      'ev': <String, Object?>{...ev},
      'cor': ?cor,
      'doc': _copia({'d': doc ?? const [{'type': 'paragraph'}]})['d'],
      if (rep != null && rep.isNotEmpty) 'rep': <String, Object?>{'q': rep},
    });
    if (!b.visivel) b.corpo['noCalendario'] = true;
    _paginas[id] = n;
    _poeLinha(b, id);
    _tocou(n);
    _mudaram();
    return (tipo == 'aniversario' ? evento('$id:${d.substring(0, 4)}') : null) ?? evento(id) ?? evento('$id:ida')!;
  }

  /// Só o que vier muda; [ev] é juntado. Nulo apaga (`h: null` é o dia inteiro).
  Evento? muda(
    Evento e, {
    String? titulo,
    String? tipo,
    Object? d = naoMuda,
    Object? h = naoMuda,
    Object? df = naoMuda,
    Object? hf = naoMuda,
    Mapa? ev,
    Object? cor = naoMuda,
    bool? feito,
    String? base,
  }) {
    ultima = null;
    final n = _paginas[e.nid];
    if (n == null) return null;
    T? pega<T>(Object? novo, T? velho) => identical(novo, naoMuda) ? velho : novo as T?;
    var mexeQuando = ![d, h, df, hf].every((x) => identical(x, naoMuda));
    if (e.ocor != null && n.rep != null) {
      final q = e.ocor!, r = n.rep!;
      if (feito != null) {
        r['feitos'] = [..._lista(r['feitos']).where((x) => x != q), if (feito) q];
        feito = null;
      }
      if (mexeQuando) {
        final v = _quando(n)!;
        final x = Quando(
          pega(d, e.d)!,
          h: pega(h, e.h),
          df: pega(df, e.df),
          hf: pega(h, e.h) == null ? null : pega(hf, e.hf),
        );
        final vao = v.df != null ? entreDias(v.d, v.df!) : 0;
        final igual = x.d == q && x.h == v.h && x.hf == v.hf && x.df == (vao != 0 ? mais(q, vao) : null);
        final m = {..._mapaDe(r['muda'])};
        igual ? m.remove(q) : m[q] = x.mapa;
        r['muda'] = m;
        if (!igual) ultima = MudarTodos('Mudar todos', () => _mudaTodos(n, q, x));
        mexeQuando = false;
      }
      n.corpo['rep'] = r;
    }
    if (base != null && base != n.base && _base(base) != null && !_solto(n)) _trocaBase(n, _base(base)!);
    if (titulo != null) n.corpo['titulo'] = titulo;
    if (tipo != null) _poeTipo(n, tipo);
    if (!identical(cor, naoMuda)) cor == null ? n.corpo.remove('cor') : n.corpo['cor'] = cor;
    if (feito != null) n.corpo['feito'] = feito;
    if (ev != null) n.corpo['ev'] = {...n.ev, ...ev};
    if (mexeQuando) {
      final v = _quando(n) ?? Quando(Agora.hoje), nh = pega(h, v.h);
      _escreveQuando(n, Quando(pega(d, v.d)!, h: nh, df: pega(df, v.df), hf: nh == null ? null : pega(hf, v.hf)));
    }
    _tocou(n);
    _mudaram();
    return evento(e.id) ?? evento(n.id) ?? evento('${n.id}:ida');
  }

  void _mudaTodos(Pagina n, String q, Quando x) {
    final r = n.rep, v = _quando(n);
    if (r == null || v == null) return;
    r['muda'] = {..._mapaDe(r['muda'])}..remove(q);
    final dd = entreDias(q, x.d);
    _escreveQuando(
      n,
      Quando(mais(v.d, dd), h: x.h, hf: x.hf, df: x.df != null ? mais(v.d, dd + entreDias(x.d, x.df!)) : null),
    );
    if (dd != 0) {
      for (final k in ['feitos', 'fora']) {
        if (r[k] != null) r[k] = [for (final g in _lista(r[k])) mais('$g', dd)];
      }
    }
    n.corpo['rep'] = r;
    _tocou(n);
    _mudaram();
  }

  void _trocaBase(Pagina n, Tabela para) {
    final de = _baseDe(n), v = n.props[de.data?.id], t = _tipo(n);
    _tiraLinha(de, n.id);
    n.corpo['base'] = para.id;
    n.corpo['props'] = <String, Object?>{para.data!.id: v, if (para.tipo != null) para.tipo!.id: t};
    _poeLinha(para, n.id);
  }

  void _poeTipo(Pagina n, String tipo) {
    if (_solto(n)) {
      n.corpo['evento'] = tipo;
      return;
    }
    final b = _baseDe(n);
    if (b.tipo == null) {
      b.corpo['cols'] = [
        ...?(b.corpo['cols'] as List?),
        {'id': 'c${_novoId()}', 'nome': 'Tipo de evento', 'tipo': 'evento', 'w': 150},
      ];
      b.mudouColunas();
      _guardaTabela(b);
    }
    n.corpo['props'] = {...n.props, b.tipo!.id: tipo};
  }

  /// Leva para outro dia e hora. [h] nulo vira o dia inteiro; sem [h], a hora
  /// fica. A duração vai junto; na viagem, só a perna arrastada muda.
  Evento? move(Evento e, String d, [Object? h = naoMuda]) {
    if (e.fixo) return e;
    final v = e.ocor != null ? Quando(e.d, h: e.h, df: e.df, hf: e.hf) : _quando(e.pagina!)!;
    final nh = identical(h, naoMuda) ? (e.perna == 'volta' ? v.hf : v.h) : h as String?;
    final dm = nh != null && e.h != null ? minutos(nh) - e.ini : 0;
    String soma(String k) => e.texto(k).isEmpty ? '' : hora(minutos(e.texto(k)) + dm);
    if (e.perna == 'volta') {
      return muda(e, df: d.compareTo(v.d) < 0 ? v.d : d, hf: nh, ev: {'voltaChega': soma('voltaChega')});
    }
    if (e.perna != null) {
      return muda(e, d: d, h: nh, df: v.df != null && v.df!.compareTo(d) < 0 ? d : v.df, ev: {'chega': soma('chega')});
    }
    if (e.tipo == 'aniversario') return muda(e, d: d);
    Object? df = v.df != null ? mais(v.df!, entreDias(v.d, d)) : naoMuda, hf = naoMuda;
    if (nh != null) {
      final padrao = tipoEvento(e.tipo).dura ?? 0;
      final m = minutos(nh) + (e.dura != 0 ? e.dura : (e.h != null ? 0 : (padrao == 0 ? 60 : padrao)));
      if (m > minutos(nh)) {
        hf = hora(m % 1440);
        if (m >= 1440 && v.df == null) df = mais(d, 1);
      }
    } else {
      hf = null;
      if (v.df != null && v.h != null) df = null;
    }
    return muda(e, d: d, h: nh, df: df, hf: hf);
  }

  /// [fim] em minutos.
  Evento? estica(Evento e, int fim) => switch (e.perna) {
    'ida' => muda(e, ev: {'chega': hora(fim)}),
    'volta' => muda(e, ev: {'voltaChega': hora(fim)}),
    _ => muda(e, hf: hora(math.max(e.ini + 15, fim))),
  };

  /// Devolve o desfazer. Numa vez de algo que se repete, apaga só aquela.
  VoidCallback apaga(Evento e, {bool todas = false}) {
    ultima = null;
    final n = _paginas[e.nid];
    if (n == null) return () {};
    if (!todas && e.ocor != null && n.rep != null) {
      void poe(bool fora) {
        final r = n.rep;
        if (r == null) return;
        r['fora'] = [..._lista(r['fora']).where((x) => x != e.ocor), if (fora) e.ocor];
        n.corpo['rep'] = r;
        _tocou(n);
        _mudaram();
      }

      poe(true);
      ultima = MudarTodos('Apagar todos', () {
        poe(false);
        apaga(e, todas: true);
      });
      return () => poe(false);
    }
    final solto = _solto(n), b = _baseDe(n), i = b.linhas.indexOf(n.id);
    _paginas.remove(n.id);
    if (!solto) _tiraLinha(b, n.id);
    _guarda(solto ? Colecoes.eventos : Colecoes.notas, n.id);
    _mudaram();
    return () {
      _paginas[n.id] = n;
      if (!solto) _poeLinha(b, n.id, i);
      _tocou(n);
      _mudaram();
    };
  }

  // ---- tarefas: as listas de marcar do texto da página

  static List<Mapa> _itens(Pagina? n) {
    final r = <Mapa>[];
    void anda(Object? x) {
      if (x is! Map) return;
      if (x['type'] == 'taskItem') r.add(x.cast<String, Object?>());
      _lista(x['content']).forEach(anda);
    }

    n?.blocos.forEach(anda);
    return r;
  }

  List<Tarefa> tarefas(Evento e) {
    final r = e.ocor == null ? null : e.pagina?.rep;
    final m = r == null ? null : _lista(_mapaDe(r['marcas'])[e.ocor]);
    return [
      for (final (i, x) in _itens(e.pagina).indexed)
        (
          txt: textoDoBloco({'content': _lista(x['content']).take(1).toList()}),
          feito: m != null ? m.contains(i) : _mapaDe(x['attrs'])['checked'] == true,
        ),
    ];
  }

  /// Marca no cartão e na página. O que se repete começa vazio a cada vez; a
  /// lista de compras completa se conclui sozinha, e reabre.
  void marca(Evento e, int i) {
    final n = _paginas[e.nid];
    if (n == null) return;
    final t = _itens(n);
    if (i >= t.length) return;
    if (e.ocor != null && n.rep != null) {
      final r = n.rep!, m = _lista(_mapaDe(r['marcas'])[e.ocor]);
      r['marcas'] = {
        ..._mapaDe(r['marcas']),
        e.ocor!: m.contains(i) ? [...m.where((k) => k != i)] : [...m, i],
      };
      n.corpo['rep'] = r;
    } else {
      final a = _mapaDe(t[i]['attrs']);
      t[i]['attrs'] = {...a, 'checked': a['checked'] != true};
    }
    _tocou(n);
    _mudaram();
    if (e.tipo != 'compras') return;
    final x = evento(e.id) ?? e, w = tarefas(x);
    final ok = w.isNotEmpty && w.every((y) => y.feito);
    if (ok != x.feito) muda(x, feito: ok);
  }

  /// Concluir um filme é tê-lo visto: ele passa para os vistos no
  /// Entretenimento, e volta se for desfeito.
  Evento? conclui(Evento e, [bool? on]) {
    final f = on ?? !e.feito, o = e.tipo == 'filme' ? obra(e) : null, n = _paginas[e.nid];
    if (o != null && n != null) {
      if (f && o.estado != Estado.fim) {
        n.corpo['era'] = o.estado.name;
        obras!.termina(o.id);
      } else if (!f && n.corpo['era'] is String) {
        obras!.estado(o.id, Estado.values.byName(n.corpo.remove('era')! as String));
      }
    }
    return muda(e, feito: f);
  }

  /// Vazio para de repetir. A regra passa a contar do dia em que o evento está.
  Evento? repete(Evento e, String q) {
    final n = _paginas[e.nid];
    if (n == null || (n.repete ?? '') == q) return e;
    if (e.ocor != null) {
      _escreveQuando(n, Quando(e.d, h: e.h, df: e.df, hf: e.hf));
      n.corpo['feito'] = e.feito;
    }
    if (q.isNotEmpty) {
      n.corpo['rep'] = <String, Object?>{'q': q, 'feitos': <Object?>[if (n.feito) e.d]};
    } else {
      n.corpo.remove('rep');
    }
    _tocou(n);
    _mudaram();
    return evento('${n.id}${q.isNotEmpty ? ':${e.d}' : ''}');
  }

  // ---- disco: junta as mudanças do mesmo gesto num lote; uma gravação por vez

  final _porGuardar = <(String, String)>{};
  final _nossas = <(String, String), int>{};
  Future<void>? _gravando;

  @override
  void _guarda(String colecao, String id) {
    _porGuardar.add((colecao, id));
    _gravando ??= _grava();
  }

  Mapa? _corpo((String, String) k) => switch (k.$1) {
    Colecoes.tabelas => _tabelas[k.$2]?.corpo,
    Colecoes.ajustes => _ajustes,
    _ => _paginas[k.$2]?.corpo,
  };

  Future<void> _grava() async {
    await Future<void>.value();
    try {
      while (_porGuardar.isNotEmpty) {
        final l = [..._porGuardar];
        _porGuardar.clear();
        for (final k in l) {
          _nossas[k] = (_nossas[k] ?? 0) + 1;
        }
        try {
          await nucleo.documentos.lote([
            for (final k in l)
              if (_corpo(k) case final c?) MudancaDocumento.grava(k.$1, k.$2, c) else MudancaDocumento.apaga(k.$1, k.$2),
          ]);
          if (!_morta && recado.value.isNotEmpty) recado.value = '';
        } catch (_) {
          l.forEach(_eco);
          if (!_morta) recado.value = 'Não deu para guardar agora';
        }
      }
    } finally {
      _gravando = null;
    }
  }

  /// Termina quando tudo que mudou já está guardado.
  Future<void> guardado() => _gravando ?? Future.value();

  bool _eco((String, String) k) {
    final n = _nossas[k] ?? 0;
    if (n == 0) return false;
    n == 1 ? _nossas.remove(k) : _nossas[k] = n - 1;
    return true;
  }

  Future<void> _mudouFora(AvisoDocumentos a) async {
    if (!const {Colecoes.notas, Colecoes.tabelas, Colecoes.eventos, Colecoes.ajustes}.contains(a.colecao)) return;
    if (a.ids.isEmpty) return carrega();
    var mudou = false;
    for (final id in a.ids) {
      final k = (a.colecao, id);
      if ((!a.deFora && _eco(k)) || _porGuardar.contains(k)) continue;
      if (a.colecao == Colecoes.ajustes && id != _ajuste) continue;
      final d = await nucleo.documentos.le(a.colecao, id);
      if (_morta || _porGuardar.contains(k)) continue;
      mudou = true;
      switch (a.colecao) {
        case Colecoes.tabelas:
          d == null ? _tabelas.remove(id) : _tabelas[id] = Tabela(id, _copia(d.corpo));
          for (final p in _paginas.values) {
            p.guardadas = null;
          }
        case Colecoes.ajustes:
          _ajustes
            ..clear()
            ..addAll(d?.corpo ?? const {});
        default:
          if (d == null || (a.colecao == Colecoes.notas && d.corpo['base'] is! String)) {
            _paginas.remove(id);
          } else {
            _paginas[id] = Pagina(id, _copia(d.corpo));
            if (a.colecao == Colecoes.eventos) _soltos.add(id);
          }
      }
    }
    if (mudou) _mudaram();
  }

  @override
  void dispose() {
    _morta = true;
    unawaited(_avisos.cancel());
    obras?.removeListener(_mudaram);
    recado.dispose();
    super.dispose();
  }
}
