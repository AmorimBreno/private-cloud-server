/// A loja dos Envios: o que está subindo, em ordem, com avisos separados para
/// cada parte da tela se refazer sozinha.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../nucleo/nucleo.dart';

export '../nucleo/modelos.dart';

/// Um arquivo subindo. Avisa quando o andamento dele muda.
class Envio extends ChangeNotifier {
  Envio._(this._t);
  Transferencia _t;

  /// Nulo até o núcleo responder.
  ItemArquivo? item;

  String get id => _t.id;
  String get nome => _t.nome;
  int get total => _t.total;
  EstadoTransferencia get estado => _t.estado;
  bool get pronto => _t.estado == EstadoTransferencia.pronta;
  bool get falhou => _t.estado == EstadoTransferencia.falhou;
  bool get _andando => _t.estado == EstadoTransferencia.andando;
  bool get _parado => falhou || _t.estado == EstadoTransferencia.pausada;

  /// 0 a 1.
  double get parte => pronto
      ? 1
      : _t.total <= 0
      ? 0
      : (_t.feito / _t.total).clamp(0.0, 1.0);

  void _avisa() => notifyListeners();
}

/// Os números que mudam enquanto sobe.
typedef Ritmo = ({int falta, int porSegundo});

/// Conta os arquivos por rodada: ela começa no primeiro envio depois de tudo
/// pronto e junta o que for chegando.
///
/// Esta classe só avisa quando algo entra, sai ou muda de estado. O andamento
/// vai pelos [Envio] e por [ritmo], e só com um painel aberto.
class LojaEnvios extends ChangeNotifier {
  LojaEnvios(this.nucleo) {
    _ouve = [
      nucleo.transferencias.observa().listen(_chegou),
      // Quem entra na fila não avisa: a mudança da pasta avisa por ele.
      nucleo.arquivos.observa(Arquivos.servidor).listen((_) => unawaited(rele())),
    ];
    unawaited(rele());
  }

  /// O painel aberto se atualiza até quatro vezes por segundo.
  static const intervalo = Duration(milliseconds: 250);

  final Nucleo nucleo;
  late final List<StreamSubscription<Object?>> _ouve;
  final _todos = <String, Envio>{};

  /// Ligado enquanto algo sobe ou espera a vez.
  final selo = ValueNotifier<bool>(false);
  final ritmo = ValueNotifier<Ritmo>((falta: 0, porSegundo: 0));

  /// Avisa quando muda a conta de alguma pasta de destino.
  Listenable get pastas => _pastas;
  final _pastas = _Aviso();
  Map<String, (int, int)> _conta = const {};

  bool _fim = false;

  // ---- o que a tela lê
  Iterable<Envio> get todos => _todos.values;
  int get total => _todos.length;
  int get feitos => _todos.values.where((e) => e.pronto).length;
  List<Envio> get _resta => [..._todos.values.where((e) => !e.pronto)];
  bool get tudoPronto => _todos.values.every((e) => e.pronto);

  /// Nada anda nem espera: o botão continua, em vez de pausar.
  bool get parado => _querParado ?? (!tudoPronto && _resta.every((e) => e._parado));
  bool? _querParado;
  bool get soFalhas => _resta.every((e) => e.falhou);
  bool get semRede => _resta.any((e) => e.estado == EstadoTransferencia.esperandoRede);

  /// Os três de cima e a fila, na ordem em que sobem.
  (List<Envio>, List<Envio>) get divide {
    final r = _resta;
    final cima = [
      ...r.where((e) => e._andando),
      ...r.where((e) => !e._andando && !e.falhou),
    ].take(3).toList();
    return (cima, [for (final e in r) if (!cima.contains(e)) e]);
  }

  /// Quantos já chegaram na pasta e quantos vão para ela. Nulo sem envio.
  (int, int)? daPasta(String id) => _conta[id];

  /// Uma pasta recebeu o último: hora de reler a conta dela.
  void Function(String pasta)? aoEncher;

  /// A pasta já mostrou que terminou: volta ao normal.
  void viuPasta(String id) {
    final c = _conta[id];
    if (c == null || c.$1 < c.$2) return;
    _vistas.add(id);
    _contaPastas();
  }

  final _vistas = <String>{};

  // ---- o que chega do núcleo
  void _chegou(Transferencia t) {
    if (t.sentido != SentidoTransferencia.envio) return;
    final e = _todos[t.id];
    if (t.estado == EstadoTransferencia.cancelada) return _tira([t.id]);
    if (e == null) {
      if (_poe(t)) _mudou();
      return;
    }
    final antes = e._t;
    e._t = t;
    if (antes.estado != t.estado) {
      e._avisa();
      return _mudou();
    }
    if (_abertos > 0) {
      _sujos.add(e);
      _agenda();
    }
  }

  bool _poe(Transferencia t) {
    if (t.sentido != SentidoTransferencia.envio || t.estado == EstadoTransferencia.pronta) return false;
    if (tudoPronto) _limpa();
    _todos[t.id] = Envio._(t);
    return true;
  }

  void _limpa() {
    for (final e in _todos.values) {
      e.dispose();
    }
    _todos.clear();
    _sujos.clear();
    _vistas.clear();
  }

  void _tira(Iterable<String> ids) {
    var mudou = false;
    for (final id in ids) {
      final e = _todos.remove(id);
      if (e == null) continue;
      _sujos.remove(e);
      scheduleMicrotask(e.dispose);
      mudou = true;
    }
    if (mudou) _mudou();
  }

  bool _lendo = false, _denovo = false;

  /// Lê a lista do núcleo. Pedidos no meio de uma leitura viram um só.
  Future<void> rele() async {
    if (_lendo) {
      _denovo = true;
      return;
    }
    _lendo = true;
    do {
      _denovo = false;
      try {
        final l = await nucleo.transferencias.lista();
        if (_fim) return;
        _junta(l);
      } on ErroNucleo {
        break;
      }
      await _buscaItens();
      if (_fim) return;
    } while (_denovo);
    _lendo = false;
  }

  void _junta(List<Transferencia> l) {
    final vindas = {for (final t in l) t.id: t};
    var mudou = false;
    // O núcleo entrega os mais novos primeiro.
    for (final t in l.reversed) {
      final e = _todos[t.id];
      if (e == null) {
        mudou = _poe(t) || mudou;
      } else if (e.estado != t.estado) {
        e
          .._t = t
          .._avisa();
        mudou = true;
      }
    }
    // Lista cheia é lista cortada: faltar nela não diz nada.
    final sumidos = l.length >= 500
        ? const <String>[]
        : [for (final e in _todos.values) if (!e.pronto && !vindas.containsKey(e.id)) e.id];
    if (sumidos.isNotEmpty) return _tira(sumidos);
    if (mudou) _mudou();
  }

  Future<void> _buscaItens() async {
    final sem = [for (final e in _todos.values) if (e.item == null) e];
    for (var k = 0; k < sem.length; k += 40) {
      await Future.wait([
        for (final e in sem.skip(k).take(40))
          nucleo.arquivos
              .item(Arquivos.servidor, e._t.item)
              .then<void>((i) => e.item = i, onError: (_) {}),
      ]);
      if (_fim) return;
    }
    if (sem.isEmpty) return;
    for (final e in sem) {
      if (_todos[e.id] == e) e._avisa();
    }
    _contaPastas();
  }

  // ---- avisos
  void _mudou() {
    selo.value = _todos.values.any((e) => !e.pronto && !e._parado);
    _contaPastas();
    if (_abertos > 0) _mede();
    notifyListeners();
    if (_todos.values.any((e) => e.item == null) && !_lendo) unawaited(rele());
  }

  void _contaPastas() {
    final n = <String, (int, int)>{};
    for (final e in _todos.values) {
      final p = e.item?.pai;
      if (p == null) continue;
      final (f, t) = n[p] ?? (0, 0);
      n[p] = (f + (e.pronto ? 1 : 0), t + 1);
    }
    n.removeWhere((p, c) => c.$1 == c.$2 && _vistas.contains(p));
    if (mapEquals(n, _conta)) return;
    final antes = _conta;
    _conta = n;
    _pastas.avisa();
    for (final MapEntry(key: p, value: c) in n.entries) {
      if (c.$1 == c.$2 && antes[p] != c) aoEncher?.call(p);
    }
  }

  int _abertos = 0;
  final _sujos = <Envio>{};
  Timer? _espera;
  double _media = 0;

  /// Um painel apareceu: o andamento passa a ser contado.
  void abre() {
    if (_abertos++ == 0) {
      _media = 0;
      _mede();
    }
  }

  void fecha() {
    if (--_abertos > 0) return;
    _espera?.cancel();
    _espera = null;
    _sujos.clear();
  }

  void _agenda() => _espera ??= Timer(intervalo, () {
    _espera = null;
    _mede();
    final s = [..._sujos];
    _sujos.clear();
    for (final e in s) {
      e._avisa();
    }
  });

  void _mede() {
    var falta = 0, soma = 0;
    for (final e in _todos.values) {
      if (!e.pronto) falta += e.total - e._t.feito;
      if (e._andando) soma += e._t.porSegundo;
    }
    // Entre um arquivo e outro a soma cai por um instante; a média segura.
    _media = _media == 0 ? soma.toDouble() : _media * .75 + soma * .25;
    ritmo.value = (falta: falta < 0 ? 0 : falta, porSegundo: _media.round());
  }

  // ---- ações
  Future<void> _tenta(Future<void> Function() f) async {
    try {
      await f();
    } on ErroNucleo {
      await rele();
    }
  }

  Future<void> cancela(Envio e) async {
    _tira([e.id]);
    await _tenta(() => nucleo.transferencias.cancela(e.id));
  }

  /// Pausa tudo, ou continua o que está parado.
  Future<void> alterna() async {
    if (_querParado != null) return;
    final pausa = !parado, t = nucleo.transferencias;
    _querParado = pausa;
    notifyListeners();
    // A fila primeiro, para nada novo começar enquanto se pausa.
    final (cima, fila) = divide;
    for (final e in pausa ? [...fila.reversed, ...cima.reversed] : [...cima, ...fila]) {
      if (e.pronto || e._parado == pausa || !_todos.containsKey(e.id)) continue;
      await _tenta(() => pausa ? t.pausa(e.id) : t.retoma(e.id));
      if (_fim) return;
    }
    _querParado = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _fim = true;
    for (final o in _ouve) {
      unawaited(o.cancel());
    }
    _espera?.cancel();
    selo.dispose();
    ritmo.dispose();
    _pastas.dispose();
    super.dispose();
  }
}

class _Aviso extends ChangeNotifier {
  void avisa() => notifyListeners();
}
