import 'dart:async';

import 'package:flutter/foundation.dart';

import '../nucleo/nucleo.dart';

/// A lixeira do servidor: a lista e o que se faz com ela. O que está
/// escolhido é de cada aba.
class LojaLixeira extends ChangeNotifier {
  LojaLixeira(this.nucleo, {DateTime Function()? agora}) : agora = agora ?? DateTime.now;

  final Nucleo nucleo;
  final DateTime Function() agora;

  /// Do apagado há menos tempo para o mais antigo.
  List<ItemLixeira> get itens => _itens;
  List<ItemLixeira> _itens = const [];

  /// Espaço que tudo ocupa, segundo o servidor.
  int get bytes => _bytes;
  int _bytes = 0;
  int _dias = 30;

  /// Já houve ao menos uma lista.
  bool get pronta => _pronta;
  bool _pronta = false;
  bool _daRede = true;

  /// Por que a última leitura falhou; vazio quando deu certo.
  String get erro => _erro;
  String _erro = '';

  bool get ocupada => _ocupada;
  bool _ocupada = false;

  /// Sem conexão, ou no meio de outra ação, nada se restaura nem se apaga.
  bool get podeAgir => _pronta && _daRede && _erro.isEmpty && !_ocupada;

  List<StreamSubscription<Object?>>? _ouve;
  bool _lendo = false, _denovo = false, _fechada = false;
  Conexao? _conexao;

  /// Lê de novo. Na primeira vez também passa a ouvir o núcleo.
  Future<void> carrega() async {
    _ouve ??= [
      nucleo.lixeira.observa().listen((_) => unawaited(carrega())),
      nucleo.sincronia.observa().listen((e) {
        if (e.conexao == _conexao) return;
        _conexao = e.conexao;
        unawaited(carrega());
      }),
    ];
    _conexao ??= nucleo.sincronia.agora.conexao;
    if (_lendo) {
      _denovo = true;
      return;
    }
    _lendo = true;
    do {
      _denovo = false;
      try {
        final c = await nucleo.lixeira.lista();
        _itens = c.itens;
        _bytes = c.bytes;
        _dias = c.dias;
        _daRede = c.daRede;
        _pronta = true;
        _erro = '';
      } on ErroNucleo catch (e) {
        _erro = e.mensagem;
      }
      if (_fechada) return;
      notifyListeners();
    } while (_denovo);
    _lendo = false;
  }

  /// Dias que faltam para o servidor apagar sozinho.
  int faltam(ItemLixeira i) => (i.somaEm.difference(agora()).inMinutes / 1440).ceil().clamp(0, _dias);

  Future<T> _age<T>(Future<T> Function() f) async {
    _ocupada = true;
    notifyListeners();
    try {
      return await f();
    } finally {
      _ocupada = false;
      if (!_fechada) notifyListeners();
    }
  }

  void _tira(List<String> ids) {
    final fora = ids.toSet();
    _bytes -= _itens.where((i) => fora.contains(i.id)).fold(0, (s, i) => s + i.tamanho);
    _itens = [for (final i in _itens) if (!fora.contains(i.id)) i];
  }

  Future<ResultadoLixeira> restaura(List<ItemLixeira> quais) => _age(() async {
    final r = await nucleo.lixeira.restaura(quais);
    _tira(r.feitos);
    return r;
  });

  Future<ResultadoLixeira> exclui(List<ItemLixeira> quais) => _age(() async {
    final r = await nucleo.lixeira.excluiDeVez(quais);
    _tira(r.feitos);
    return r;
  });

  Future<void> esvazia() => _age(() async {
    await nucleo.lixeira.esvazia();
    _itens = const [];
    _bytes = 0;
  });

  /// Caderno fica de fora: o que havia nele pode ter voltado por outro caminho.
  static bool daParaDesfazer(ItemLixeira i) => i.tipo != TipoLixo.caderno;

  /// Manda de volta o que acabou de ser restaurado. Diz quantos não foram.
  Future<int> desfaz(List<ItemLixeira> quais) => _age(() async {
    final arquivos = [for (final i in quais) if (i.tipo == TipoLixo.arquivo) i.id];
    var falhas = 0;
    if (arquivos.isNotEmpty) {
      falhas = (await nucleo.arquivos.paraLixeira(Arquivos.servidor, arquivos)).falhas.length;
    }
    for (final i in quais) {
      final colecao = switch (i.tipo) {
        TipoLixo.nota => Colecoes.notas,
        TipoLixo.tabela => Colecoes.tabelas,
        TipoLixo.arquivo || TipoLixo.caderno => null,
      };
      if (colecao != null) await nucleo.documentos.apaga(colecao, i.id);
    }
    await carrega();
    return falhas;
  });

  @override
  void dispose() {
    _fechada = true;
    for (final o in _ouve ?? const <StreamSubscription<Object?>>[]) {
      o.cancel();
    }
    super.dispose();
  }
}
