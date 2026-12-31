import 'dart:async';

import 'package:flutter/widgets.dart';

import 'aviso_servidor.dart';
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

/// Uma aba: a seção em que está e o próprio histórico de pastas. O que se faz
/// numa não mexe nas outras. Avisa quando o lugar ou a seção muda.
class Aba extends ChangeNotifier {
  Aba._(this.numero, this._secao);
  final int numero;
  Secao _secao;
  Secao get secao => _secao;

  /// A seção da lista em que ela estava antes de uma das extras.
  Secao? _anterior;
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

  void _vaiSecao(Secao s) {
    if (s == _secao) return;
    _secao = s;
    notifyListeners();
  }
}

/// O que uma seção guarda para cada aba. Nasce no primeiro uso e é solto
/// quando a aba fecha.
class PorAba<T> {
  PorAba(this._cria, this._solta);
  final T Function(Aba aba) _cria;
  final void Function(T) _solta;
  final _m = <Aba, T>{};

  T de(Aba a) => _m.putIfAbsent(a, () => _cria(a));
  void fecha(Aba a) {
    if (_m.remove(a) case final x?) _solta(x);
  }

  void solta() {
    _m.values.forEach(_solta);
    _m.clear();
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
    this.extras = const [],
    this.envios,
    this.aviso,
    int paginasVivas = 4,
    String? inicial,
  }) : assert(secoes.isNotEmpty) {
    abas.add(
      _aba = Aba._(
        _proxima++,
        secoes.firstWhere((s) => s.id == inicial, orElse: () => secoes.first),
      ),
    );
    paginas = ControlePaginas(chave(secao), limite: paginasVivas, frente: _naFrente);
    for (final s in todas) {
      s.moldura = this;
    }
  }

  /// Na ordem da barra lateral. A primeira é a dona do caminho das abas.
  final List<Secao> secoes;

  /// Fora da lista: Lixeira e Ajustes, nos botões acima do cartão do servidor.
  final List<Secao> extras;

  /// O botão que abre um painel, antes dos das [extras].
  final AcessoPainel? envios;

  /// Sem conexão, fila saindo ou versões para escolher: muda o cartão do
  /// servidor e o painel que ele abre.
  final AcessoAviso? aviso;
  Iterable<Secao> get todas => secoes.followedBy(extras);
  final FonteServidor servidor;
  late final ControlePaginas paginas;

  final List<Aba> abas = [];
  int _proxima = 1;
  late Aba _aba;
  bool _recolhida = false;
  Timer? _saindo;

  Aba get aba => _aba;
  Secao get secao => _aba._secao;

  /// A última mudança foi de aba: o que chega só aparece, sem correr nem subir.
  bool get porAba => _porAba;
  bool _porAba = false;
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

  /// Chamado quando outra aba vem para a frente.
  void Function(Secao de, Secao para)? aoTrocarAba;

  // ---- páginas vivas
  String chave(Secao s, [Aba? a]) => '${s.id}#${(a ?? _aba).numero}';

  /// A página que uma aba mostra é a última a sair da memória.
  bool _naFrente(String chave) => abas.any((a) => this.chave(a._secao, a) == chave);

  /// Monta a página fora da vista. Chamado quando o ponteiro pousa no item.
  void prepara(Secao s) => paginas.prepara(chave(s));

  (Secao, Aba) dono(String chave) {
    final [id, numero] = chave.split('#');
    final n = int.parse(numero);
    return (todas.firstWhere((s) => s.id == id), abas.firstWhere((a) => a.numero == n));
  }

  void _mostra(Secao s) {
    _porAba = false;
    if (s != secao) antesDeTrocar?.call(secao, s);
    if (extras.contains(s) && !extras.contains(secao)) _aba._anterior = secao;
    _aba._vaiSecao(s);
    paginas.vai(chave(s));
    notifyListeners();
  }

  void _mostraAba(Aba a, Secao de) {
    _aba = a;
    _porAba = true;
    aoTrocarAba?.call(de, secao);
    paginas.vai(chave(secao));
    notifyListeners();
  }

  // ---- seções
  void vaiSecao(String id) {
    final s = todas.firstWhere((s) => s.id == id);
    if (s == secao) return;
    _cancelaSaida();
    _mostra(s);
  }

  /// O toque no item da barra lateral.
  void tocaItem(Secao s) {
    if (s == secoes.first) {
      vai(const []);
    } else if (s == secao) {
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
    if (secao != secoes.first || _igual(lugar, _aba.lugar)) {
      _cancelaSaida();
      _chega(lugar);
      return;
    }
    _sai(lugar, volta, origem, () => _chega(lugar));
  }

  bool get podeVoltar => extras.contains(secao) || _aba.podeVoltar;
  bool get podeAvancar => !extras.contains(secao) && _aba.podeAvancar;

  /// Numa das extras, volta para onde a aba estava.
  void voltar() {
    if (!extras.contains(secao)) return _anda(-1);
    _cancelaSaida();
    _mostra(_aba._anterior ?? secoes.first);
  }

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
    final a = Aba._(_proxima++, secoes.first);
    abas.add(a);
    _mostraAba(a, secao);
  }

  void escolheAba(Aba a) {
    if (a == _aba) return;
    _cancelaSaida();
    _mostraAba(a, secao);
  }

  void fechaAba(Aba a) {
    if (abas.length < 2) return;
    final i = abas.indexOf(a);
    if (i < 0) return;
    abas.removeAt(i);
    if (a == _aba) {
      _cancelaSaida();
      _mostraAba(abas[i > 0 ? i - 1 : 0], a._secao);
    } else {
      notifyListeners();
    }
    for (final s in todas) {
      paginas.tira(chave(s, a));
    }
    // As páginas dela saem da árvore no próximo quadro; o resto, depois.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        for (final s in todas) {
          s.fechouAba(a);
        }
        a.dispose();
      })
      ..ensureVisualUpdate();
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
