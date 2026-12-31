import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../dados/lixeira.dart';
import '../../nucleo/nucleo.dart';
import 'textos.dart';

/// As medidas da lista, para levar a rolagem até quem o teclado escolheu.
abstract final class Medidas {
  static const topo = 26.0, lado = 18.0, titulo = 32.0, linha = 48.0, entreDias = 16.0, fim = 24.0;
}

/// Um dia da lista: as linhas `de` até `de + quantos`.
@immutable
class Dia {
  const Dia(this.nome, this.de, this.quantos);
  final String nome;
  final int de, quantos;
}

/// O que está escolhido numa aba.
class Selecao extends ChangeNotifier {
  Set<String> get ids => _ids;
  Set<String> _ids = {};
  int cursor = -1, ancora = -1;

  /// O anel de foco só aparece depois de usar o teclado.
  bool teclado = false;

  bool get vazia => _ids.isEmpty;
  bool tem(String id) => _ids.contains(id);

  void poe(Set<String> ids, {int? cursor, int? ancora, bool teclado = false}) {
    _ids = ids;
    this.cursor = cursor ?? this.cursor;
    this.ancora = ancora ?? this.ancora;
    this.teclado = teclado;
    notifyListeners();
  }

  void limpa() {
    if (_ids.isEmpty && !teclado) return;
    poe({}, cursor: -1, ancora: -1);
  }
}

/// O recado sobre a lista; [desfaz] são os ids que o Desfazer devolve.
@immutable
class Aviso {
  const Aviso(this.texto, [this.desfaz = const []]);
  final String texto;
  final List<String> desfaz;
}

/// O estado de uma aba: a busca, o que está escolhido e onde a rolagem parou.
class QuadroLixeira extends ChangeNotifier {
  QuadroLixeira(this.loja) {
    loja.addListener(_mudouLoja);
    _filtra();
  }

  static const tempoDoAviso = Duration(seconds: 6);

  final LojaLixeira loja;
  final selecao = Selecao();
  final aviso = ValueNotifier<Aviso?>(null);
  double rolagem = 0;
  double alturaVista = 600;

  /// A página põe aqui como levar a rolagem até um trecho.
  void Function(double de, double ate)? mostra;

  /// O que passa pela busca, na ordem da lista.
  List<ItemLixeira> get itens => _itens;
  List<ItemLixeira> _itens = const [];
  List<Dia> get dias => _dias;
  List<Dia> _dias = const [];
  int get bytes => _bytes;
  int _bytes = 0;

  String get busca => _busca;
  String _busca = '';
  set busca(String t) {
    if (t == _busca) return;
    _busca = t;
    selecao.limpa();
    _filtra();
    notifyListeners();
  }

  List<ItemLixeira>? _de;

  void _filtra() {
    _de = loja.itens;
    final t = plano(_busca.trim());
    _itens = t.isEmpty ? loja.itens : [for (final i in loja.itens) if (plano(i.nome).contains(t)) i];
    final agora = loja.agora(), r = <Dia>[];
    var bytes = 0, de = 0;
    String? nome;
    for (var k = 0; k < _itens.length; k++) {
      bytes += _itens[k].tamanho;
      final n = dia(_itens[k].apagadoEm, agora);
      if (n != nome) {
        if (nome != null) r.add(Dia(nome, de, k - de));
        nome = n;
        de = k;
      }
    }
    if (nome != null) r.add(Dia(nome, de, _itens.length - de));
    _dias = r;
    _bytes = bytes;
  }

  void _mudouLoja() {
    if (!identical(_de, loja.itens)) {
      _filtra();
      if (!selecao.vazia) {
        final ha = {for (final i in _itens) i.id};
        selecao.poe(selecao.ids.intersection(ha), cursor: -1, ancora: -1);
      }
    }
    notifyListeners();
  }

  List<ItemLixeira> get escolhidos => selecao.vazia ? const [] : [for (final i in _itens) if (selecao.tem(i.id)) i];

  // ---- escolher
  void escolhe(int k, {bool soma = false, bool ate = false, bool teclado = false}) {
    if (k < 0 || k >= _itens.length) return;
    final id = _itens[k].id;
    if (ate) {
      final a = selecao.ancora < 0 ? k : selecao.ancora;
      final de = a < k ? a : k, fim = a < k ? k : a;
      selecao.poe({for (var j = de; j <= fim; j++) _itens[j].id}, cursor: k, ancora: a, teclado: teclado);
    } else if (soma) {
      final novo = {...selecao.ids};
      if (!novo.remove(id)) novo.add(id);
      selecao.poe(novo, cursor: k, ancora: k, teclado: teclado);
    } else {
      selecao.poe({id}, cursor: k, ancora: k, teclado: teclado);
    }
  }

  void tudo() => selecao.poe({for (final i in _itens) i.id});

  void vaiPara(int k, {bool ate = false}) {
    if (_itens.isEmpty) return;
    final j = k.clamp(0, _itens.length - 1);
    var y = Medidas.topo;
    for (final d in _dias) {
      if (j < d.de + d.quantos) {
        // o título vai junto quando é a primeira linha do dia
        final alto = y + Medidas.titulo + (j - d.de) * Medidas.linha;
        mostra?.call(j == d.de ? y : alto, alto + Medidas.linha);
        break;
      }
      y += Medidas.titulo + d.quantos * Medidas.linha + Medidas.entreDias;
    }
    escolhe(j, ate: ate, teclado: true);
  }

  void anda(int d, {bool ate = false}) => vaiPara(selecao.cursor < 0 ? 0 : selecao.cursor + d, ate: ate);

  int get porTela => (alturaVista / Medidas.linha).floor().clamp(2, 1000) - 1;

  // ---- aviso
  Timer? _some;

  /// A aba fechou: uma ação que ainda volte não tem onde escrever.
  bool get fechado => _fechado;
  bool _fechado = false;

  void avisa(Aviso? a) {
    if (_fechado) return;
    _some?.cancel();
    aviso.value = a;
    if (a != null) _some = Timer(tempoDoAviso, () => aviso.value = null);
  }

  @override
  void dispose() {
    _fechado = true;
    _some?.cancel();
    loja.removeListener(_mudouLoja);
    selecao.dispose();
    aviso.dispose();
    super.dispose();
  }
}
