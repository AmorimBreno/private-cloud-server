/// A loja da conexão: sem rede, a fila guardada e a volta em ordem, e o que
/// cada item de Arquivos mostra enquanto isso.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../nucleo/nucleo.dart';

export '../nucleo/modelos.dart';

enum Rede { ligada, sem, voltando }

/// Uma mudança guardada e se ela já saiu.
class Guardada {
  Guardada(this.mudanca);
  final MudancaPendente mudanca;
  bool feita = false;

  String get nome => mudanca.nome.isEmpty ? mudanca.descricao : mudanca.nome;
}

class LojaConexao extends ChangeNotifier {
  LojaConexao(this.nucleo, {this.agora = DateTime.now}) {
    _ouve = [
      nucleo.sincronia.observa().listen(_chegou),
      nucleo.conta.observa().listen((_) => _chegou(nucleo.sincronia.agora)),
      nucleo.arquivos.observa(Arquivos.servidor).listen((_) => _esqueceFora()),
    ];
    _chegou(nucleo.sincronia.agora, primeiro: true);
  }

  final Nucleo nucleo;
  final DateTime Function() agora;
  late final List<StreamSubscription<Object?>> _ouve;
  bool _fim = false;

  Rede _rede = Rede.ligada;
  Rede get rede => _rede;
  bool get sem => _rede == Rede.sem;

  /// Quando a conexão caiu.
  DateTime? _desde;
  DateTime? get desde => _desde;

  /// A pessoa pediu para tentar, ou a fila está saindo. As tentativas que o
  /// núcleo faz sozinho não aparecem: sem rede, algo giraria quase sem parar.
  bool _trabalhando = false, _pediu = false;
  bool get trabalhando => _pediu || _rede == Rede.voltando;

  List<Guardada> _fila = const [];
  List<Guardada> get fila => _fila;
  int get faltam => _fila.where((g) => !g.feita).length;

  /// A que está saindo agora.
  Guardada? get indo => _rede == Rede.voltando ? _fila.where((g) => !g.feita).firstOrNull : null;

  UsoCache? _uso;
  UsoCache? get uso => _uso;

  /// Avisa quando os itens de Arquivos mudam de cara.
  Listenable get marcas => _marcas;
  final _marcas = _Aviso();

  // ---- estado
  void _chegou(EstadoSincronia e, {bool primeiro = false}) {
    if (_fim) return;
    final antes = (_rede, trabalhando);
    if (_trabalhando && !e.trabalhando) _pediu = false;
    _trabalhando = e.trabalhando;
    switch (e.conexao) {
      case Conexao.semConta:
        _limpa();
        _rede = Rede.ligada;
      case Conexao.desconectado:
        // Ao abrir, o núcleo diz isso antes da primeira tentativa.
        if (primeiro) break;
        if (_rede != Rede.sem) {
          _rede = Rede.sem;
          _fora.clear();
          _desde = e.ultimaVez ?? agora();
          _parte?.cancel();
          _parte = null;
        }
      case Conexao.conectando:
        break;
      case Conexao.conectado:
        if (_rede == Rede.sem) _rede = faltam > 0 ? Rede.voltando : Rede.ligada;
    }
    if (_rede != antes.$1) _marcas.avisa();
    if (_rede != Rede.ligada) unawaited(_le());
    if ((_rede, trabalhando) != antes) notifyListeners();
  }

  void _limpa() {
    _parte?.cancel();
    _parte = null;
    _fila = const [];
    _fora.clear();
  }

  bool _lendo = false, _denovo = false;

  /// Relê a fila. Sem rede ela é trocada inteira; na volta, só se marca o que
  /// já não está nela.
  Future<void> _le() async {
    if (_lendo) {
      _denovo = true;
      return;
    }
    _lendo = true;
    do {
      _denovo = false;
      try {
        final p = await nucleo.sincronia.pendentes();
        if (_fim) return;
        if (_rede == Rede.sem) {
          _fila = [for (final m in p) Guardada(m)];
        } else if (_rede == Rede.voltando) {
          // O que o servidor recusou não sai mais: a volta não espera por ele.
          final ainda = {for (final m in p) if (m.erro == null) m.id};
          _saiu = {for (final g in _fila) if (!ainda.contains(g.mudanca.id)) g};
          _marcha();
        }
        notifyListeners();
      } on ErroNucleo {
        break;
      }
    } while (_denovo);
    _lendo = false;
  }

  Set<Guardada> _saiu = const {};
  Timer? _parte;

  /// O núcleo manda a fila em lotes. A tela mostra uma de cada vez, em ordem,
  /// sem passar de uns quatro segundos no total.
  void _marcha() {
    if (_parte != null || _rede != Rede.voltando) return;
    final prox = _fila.where((g) => !g.feita && _saiu.contains(g)).firstOrNull;
    if (prox == null) {
      if (faltam == 0) _chega();
      return;
    }
    _parte = Timer(Duration(milliseconds: math.min(620, 4000 ~/ math.max(1, _fila.length))), () {
      _parte = null;
      prox.feita = true;
      notifyListeners();
      _marcha();
    });
  }

  void _chega() {
    _rede = Rede.ligada;
    _marcas.avisa();
    notifyListeners();
  }

  Future<void> tenta() async {
    _pediu = true;
    notifyListeners();
    try {
      await nucleo.sincronia.tenta();
    } on ErroNucleo {
      // Continua sem conexão; o núcleo tenta de novo sozinho.
    }
    if (_fim || _trabalhando || !_pediu) return;
    // Pode já ter acabado, ou ainda nem ter começado.
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 600), () {
      if (_trabalhando || !_pediu) return;
      _pediu = false;
      notifyListeners();
    });
  }
  Timer? _espera;

  /// O painel abriu: os números na hora.
  Future<void> abre() async {
    if (_rede != Rede.ligada) unawaited(_le());
    try {
      _uso = await nucleo.cache.uso();
    } on ErroNucleo {
      return;
    }
    if (!_fim) notifyListeners();
  }

  // ---- em Arquivos

  /// Mudou aqui e ainda não subiu.
  bool espera(ItemArquivo i) => _rede != Rede.ligada && i.pendente;

  /// Sem conexão e o conteúdo não está neste aparelho.
  bool fora(ItemArquivo i) {
    if (!sem) return false;
    if (!i.ehPasta) return i.estado == EstadoLocal.soNaNuvem;
    final f = _fora[i.id];
    if (f == null) unawaited(_olhaPasta(i.id));
    return f ?? false;
  }

  /// A pasta não sabe de si: está fora quando nada dela está aqui.
  final _fora = <String, bool>{};
  void _esqueceFora() {
    if (_fora.isEmpty) return;
    _fora.clear();
    _marcas.avisa();
  }

  Future<void> _olhaPasta(String id) async {
    _fora[id] = false;
    final f = await _nadaAqui(id, 0);
    if (_fim || !sem || !f || !_fora.containsKey(id)) return;
    _fora[id] = true;
    _marcas.avisa();
  }

  Future<bool> _nadaAqui(String id, int fundo) async {
    if (fundo > 3) return true;
    try {
      final p = await nucleo.arquivos.lista(Arquivos.servidor, id);
      if (fundo == 0 && p.total == 0) return false;
      if (p.itens.any((i) => !i.ehPasta && i.estado != EstadoLocal.soNaNuvem)) return false;
      for (final i in p.itens) {
        if (i.ehPasta && !await _nadaAqui(i.id, fundo + 1)) return false;
      }
      return true;
    } on ErroNucleo {
      return false;
    }
  }

  @override
  void dispose() {
    _fim = true;
    _parte?.cancel();
    _espera?.cancel();
    for (final o in _ouve) {
      unawaited(o.cancel());
    }
    _marcas.dispose();
    super.dispose();
  }
}

class _Aviso extends ChangeNotifier {
  void avisa() => notifyListeners();
}
