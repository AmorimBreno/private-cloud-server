import 'dart:async';

import 'package:flutter/widgets.dart';

import 'paginas.dart';
import 'secao.dart';
import 'servidor.dart';

/// Um passo do caminho: a pasta e o nome dela.
@immutable
class Passo {
  const Passo(this.id, this.nome);
  final String id;
  final String nome;

  @override
  bool operator ==(Object other) =>
      other is Passo && other.id == id && other.nome == nome;
  @override
  int get hashCode => Object.hash(id, nome);
}

/// Uma aba, com o próprio histórico de pastas. Avisa quando o lugar muda.
class Aba extends ChangeNotifier {
  Aba._(this.numero);
  final int numero;
  List<List<Passo>> _historico = const [[]];
  int _i = 0;

  /// Onde a aba está. Vazio é o Início.
  List<Passo> get lugar => _historico[_i];
  bool get podeVoltar => _i > 0;
  bool get podeAvancar => _i < _historico.length - 1;

  void _abre(List<Passo> lugar) {
    _historico = [..._historico.take(_i + 1), List.unmodifiable(lugar)];
    _i++;
    notifyListeners();
  }

  void _anda(int d) {
    _i += d;
    notifyListeners();
  }
}

/// A página velha está saindo: a seção anima e, no fim, a aba muda de lugar.
@immutable
class Saida {
  const Saida(this.volta, this.origem);

  /// `true` quando sobe no caminho; `false` quando entra numa pasta.
  final bool volta;

  /// Centro do que foi tocado, em coordenadas da janela.
  final Offset? origem;
}

/// O estado da moldura. As seções usam para navegar: [vai], [vaiSecao].
class ControleCasca extends ChangeNotifier {
  ControleCasca({
    required this.secoes,
    required this.servidor,
    int paginasVivas = 4,
  }) : assert(secoes.isNotEmpty) {
    _secao = secoes.first;
    abas.add(_aba = Aba._(_proxima++));
    paginas = ControlePaginas(chave(_secao), limite: paginasVivas);
  }

  /// Na ordem da barra lateral. A primeira é a dona do caminho das abas.
  final List<Secao> secoes;
  final FonteServidor servidor;
  late final ControlePaginas paginas;

  final List<Aba> abas = [];
  int _proxima = 1;
  late Aba _aba;
  late Secao _secao;
  bool _recolhida = false;
  Timer? _saindo;

  Aba get aba => _aba;
  Secao get secao => _secao;
  bool get recolhida => _recolhida;

  /// Preenchido pelos 180 ms em que a pasta velha sai de cena.
  final saida = ValueNotifier<Saida?>(null);

  /// Para onde o caminho do topo já aponta (antes de a página trocar).
  List<Passo> get destino => _destino ?? _aba.lugar;
  List<Passo>? _destino;

  /// Ligado pela moldura quando a pessoa pediu menos movimento.
  bool calmo = false;

  /// Chamado antes de a seção à vista mudar, com a página velha ainda montada.
  void Function(Secao de, Secao para)? antesDeTrocar;

  // ---- páginas vivas
  String chave(Secao s) => s.umaPorAba ? '${s.id}#${_aba.numero}' : s.id;

  /// Monta a página fora da vista. Chamado quando o ponteiro pousa no item.
  void prepara(Secao s) => paginas.prepara(chave(s));

  (Secao, Aba) dono(String chave) {
    final [id, ...resto] = chave.split('#');
    final s = secoes.firstWhere((s) => s.id == id);
    if (resto.isEmpty) return (s, _aba);
    final n = int.parse(resto.first);
    return (s, abas.firstWhere((a) => a.numero == n, orElse: () => _aba));
  }

  void _mostra(Secao s) {
    if (s != _secao) antesDeTrocar?.call(_secao, s);
    _secao = s;
    paginas.vai(chave(s));
    notifyListeners();
  }

  // ---- seções
  void vaiSecao(String id) {
    final s = secoes.firstWhere((s) => s.id == id);
    if (s == _secao) return;
    _cancelaSaida();
    _mostra(s);
  }

  /// O toque no item da barra lateral.
  void tocaItem(Secao s) {
    if (s == secoes.first) {
      vai(const []);
    } else if (s == _secao) {
      s.denovo();
    } else {
      vaiSecao(s.id);
    }
  }

  void recolhe() {
    _recolhida = !_recolhida;
    notifyListeners();
  }

  // ---- caminho da aba
  /// Leva a aba até [lugar], animando a saída da pasta atual.
  void vai(List<Passo> lugar, {Offset? origem}) {
    final volta = lugar.length < _aba.lugar.length;
    // De outra seção, ou para o mesmo lugar, não há de onde sair.
    if (_secao != secoes.first || _igual(lugar, _aba.lugar)) {
      _cancelaSaida();
      _chega(lugar);
      return;
    }
    _sai(lugar, volta, origem, () => _chega(lugar));
  }

  void voltar() => _anda(-1);
  void avancar() => _anda(1);

  void _anda(int d) {
    if (d < 0 ? !_aba.podeVoltar : !_aba.podeAvancar) return;
    final para = _aba._historico[_aba._i + d];
    _sai(para, para.length < _aba.lugar.length, null, () {
      _aba._anda(d);
      _mostra(secoes.first);
    });
  }

  void _sai(List<Passo> para, bool volta, Offset? origem, VoidCallback chega) {
    if (saida.value != null) return;
    if (calmo) {
      chega();
      return;
    }
    _destino = para;
    saida.value = Saida(volta, origem);
    notifyListeners();
    _saindo = Timer(const Duration(milliseconds: 180), () {
      _cancelaSaida();
      chega();
    });
  }

  void _chega(List<Passo> lugar) {
    if (!_igual(lugar, _aba.lugar)) _aba._abre(lugar);
    _mostra(secoes.first);
  }

  void _cancelaSaida() {
    _saindo?.cancel();
    _destino = null;
    saida.value = null;
  }

  static bool _igual(List<Passo> a, List<Passo> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id) return false;
    }
    return true;
  }

  // ---- abas
  void novaAba() {
    _cancelaSaida();
    abas.add(_aba = Aba._(_proxima++));
    _mostra(secoes.first);
  }

  void escolheAba(Aba a) {
    _cancelaSaida();
    _aba = a;
    _mostra(secoes.first);
  }

  void fechaAba(Aba a) {
    if (abas.length < 2) return;
    final i = abas.indexOf(a);
    if (i < 0) return;
    abas.removeAt(i);
    if (a == _aba) {
      _cancelaSaida();
      _aba = abas[i > 0 ? i - 1 : 0];
    }
    // Fechar aba não tira a pessoa da seção em que ela está.
    paginas.vai(chave(_secao));
    for (final s in secoes) {
      if (s.umaPorAba) paginas.tira('${s.id}#${a.numero}');
    }
    a.dispose();
    notifyListeners();
  }

  @override
  void dispose() {
    _saindo?.cancel();
    saida.dispose();
    paginas.dispose();
    for (final a in abas) {
      a.dispose();
    }
    super.dispose();
  }
}
