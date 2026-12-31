import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../casca/controle.dart';
import '../../dados/arquivos.dart';
import 'medidas.dart';
import 'textos.dart';

/// Um grupo de recentes: "Hoje", "Ontem"...
class GrupoRecente {
  GrupoRecente(this.nome);
  final String nome;
  final linhas = <(ItemArquivo, String)>[];
}

/// O que está escolhido. Cada ladrilho escuta e só se refaz se a própria
/// marca mudou.
class Selecao extends ChangeNotifier {
  final Map<String, ItemArquivo> _itens = {};
  int _cursor = -1, _ancora = -1;
  bool _teclado = false;

  bool tem(String chave) => _itens.containsKey(chave);
  int get quantos => _itens.length;
  bool get vazia => _itens.isEmpty;
  Iterable<String> get chaves => _itens.keys;

  /// Sem repetir: o mesmo arquivo pode estar na pasta e nos recentes.
  List<ItemArquivo> get itens => {for (final i in _itens.values) i.id: i}.values.toList();
  ItemArquivo? get unico => itens.length == 1 ? _itens.values.first : null;

  /// Onde o teclado está. O anel só aparece depois de usar o teclado.
  int get cursor => _cursor;
  int get ancora => _ancora;
  bool anelEm(int i) => _teclado && i == _cursor;

  void poe(Map<String, ItemArquivo> novo, {int? cursor, int? ancora, bool teclado = false}) {
    _cursor = cursor ?? _cursor;
    _ancora = ancora ?? _ancora;
    _teclado = teclado;
    _itens
      ..clear()
      ..addAll(novo);
    notifyListeners();
  }

  void limpa() {
    if (_itens.isEmpty && !_teclado) return;
    poe(const {}, cursor: -1, ancora: -1);
  }

  /// Nomes novos entram; o que sumiu sai.
  void revisa(ItemArquivo? Function(String chave) acha) {
    var mudou = false;
    for (final k in [..._itens.keys]) {
      final n = acha(k);
      if (n != null && !identical(n, _itens[k])) {
        _itens[k] = n;
        mudou = true;
      }
    }
    if (mudou) notifyListeners();
  }

  void tira(Iterable<String> ids) {
    final antes = _itens.length;
    _itens.removeWhere((_, i) => ids.contains(i.id));
    if (_itens.length != antes) notifyListeners();
  }
}

/// O estado de uma aba: a pasta aberta, o que está escolhido e onde a rolagem
/// parou. Vive enquanto a aba existir, mesmo com a página fora da árvore.
class QuadroArquivos extends ChangeNotifier {
  QuadroArquivos(this.loja, this.aba) {
    _lista = loja.lista(pasta)..addListener(_mudouLista);
    _fundura = aba.lugar.length;
    aba.addListener(_mudouLugar);
    loja.addListener(_mudouLoja);
  }

  final LojaArquivos loja;
  final Aba aba;
  final selecao = Selecao();
  late ListaArquivos _lista;
  ListaArquivos? _adiante;
  ListaArquivos get lista => _lista;

  /// Muda quando a aba chega a outra pasta: a página anima a entrada.
  int chegadas = 0;
  bool ultimaVolta = false;
  double rolagem = 0;
  Medidas medidas = Medidas(largura: 1, grade: true, total: 0, pastas: 0);
  double alturaVista = 600;

  /// A página põe aqui como levar a rolagem até um trecho do conteúdo.
  void Function(Rect)? mostra;

  /// A página põe aqui como trazer o teclado de volta para a lista.
  VoidCallback? foca;

  /// A chave do item com o nome em edição.
  String? get renomeando => _renomeando;
  String? _renomeando;

  String get pasta => aba.lugar.isEmpty ? '' : aba.lugar.last.id;
  int _fundura = 0;

  // ---- o que a tela mostra
  List<GrupoRecente> _grupos = const [];
  List<Recente>? _gruposDe;

  /// Recentes: só no Início e fora da busca.
  List<GrupoRecente> get grupos {
    if (pasta.isNotEmpty || _lista.busca.trim().isNotEmpty) return const [];
    if (identical(_gruposDe, loja.recentes)) return _grupos;
    _gruposDe = loja.recentes;
    final agora = loja.agora();
    final r = <GrupoRecente>[];
    for (final x in loja.recentes.take(12)) {
      final (nome, hora) = grupoRecente(x.quando, agora);
      if (r.isEmpty || r.last.nome != nome) r.add(GrupoRecente(nome));
      r.last.linhas.add((x.item, hora));
    }
    return _grupos = r;
  }

  int get quantos => _lista.total + grupos.fold(0, (a, g) => a + g.linhas.length);

  /// O item na posição da tela (pasta e depois recentes) e a chave dele.
  (String, ItemArquivo)? em(int i) {
    if (i < 0) return null;
    if (i < _lista.total) {
      final x = _lista.em(i);
      return x == null ? null : (x.id, x);
    }
    var k = i - _lista.total;
    for (final g in grupos) {
      if (k < g.linhas.length) return ('r:${g.linhas[k].$1.id}', g.linhas[k].$1);
      k -= g.linhas.length;
    }
    return null;
  }

  // ---- mudanças de fora
  void _mudouLista() {
    selecao.revisa((k) {
      if (k.startsWith('r:')) return null;
      final i = _lista.indiceDe(k);
      return i < 0 ? null : _lista.em(i);
    });
    notifyListeners();
  }

  void _mudouLoja() => notifyListeners();

  void _mudouLugar() {
    final nova = _adiante?.pasta == pasta ? _adiante! : loja.lista(pasta);
    if (nova != _adiante) _adiante?.dispose();
    _adiante = null;
    _lista
      ..removeListener(_mudouLista)
      ..dispose();
    _lista = nova..addListener(_mudouLista);
    ultimaVolta = aba.lugar.length < _fundura;
    _fundura = aba.lugar.length;
    chegadas++;
    rolagem = 0;
    _renomeando = null;
    selecao.limpa();
    notifyListeners();
  }

  /// Lê a pasta de destino enquanto a de agora sai de cena.
  void adianta(String pasta) {
    if (_adiante?.pasta == pasta) return;
    _adiante?.dispose();
    _adiante = loja.lista(pasta);
  }

  void busca(String t) {
    if (t == _lista.busca) return;
    selecao.limpa();
    _lista.busca = t;
    notifyListeners();
  }

  // ---- escolher
  void escolhe(int i, {bool soma = false, bool ate = false, bool teclado = false}) {
    final x = em(i);
    if (x == null) return;
    if (ate) {
      final a = selecao.ancora < 0 ? i : selecao.ancora;
      unawaited(_faixa(a, i, teclado));
      return;
    }
    if (soma) {
      final novo = {for (final k in selecao.chaves) k: selecao._itens[k]!};
      if (novo.remove(x.$1) == null) novo[x.$1] = x.$2;
      selecao.poe(novo, cursor: i, ancora: i, teclado: teclado);
      return;
    }
    selecao.poe({x.$1: x.$2}, cursor: i, ancora: i, teclado: teclado);
  }

  Future<void> _faixa(int a, int b, bool teclado) async {
    final de = math.min(a, b), ate = math.max(a, b), t = _lista.total;
    if (de < t) await _lista.faixa(de, math.min(ate, t - 1));
    selecao.poe(
      {
        for (var i = de; i <= ate; i++)
          if (em(i) case (final k, final x)) k: x,
      },
      cursor: b,
      ancora: a,
      teclado: teclado,
    );
  }

  Future<void> tudo() async {
    if (_lista.total == 0) return;
    await _faixa(0, _lista.total - 1, false);
  }

  /// O laço: os itens tocados, somados ao que já estava ([base]).
  void laca(Iterable<int> dentro, Map<String, ItemArquivo> base) {
    final novo = {
      ...base,
      for (final i in dentro)
        if (em(i) case (final k, final x)) k: x,
    };
    if (novo.length == selecao.quantos && novo.keys.every(selecao.tem)) return;
    selecao.poe(novo);
  }

  Map<String, ItemArquivo> get copiaSelecao => {...selecao._itens};

  /// Anda pelo teclado. [salto] em itens, já contado pela página.
  void anda(AxisDirection d, {bool ate = false, int vezes = 1}) {
    if (quantos == 0) return;
    var i = selecao.cursor;
    for (var k = 0; k < vezes; k++) {
      i = medidas.vizinho(i, d);
    }
    vaiPara(i, ate: ate);
  }

  void vaiPara(int i, {bool ate = false}) {
    if (quantos == 0) return;
    final j = i.clamp(0, quantos - 1);
    mostra?.call(medidas.caixa(j));
    if (em(j) == null) {
      // A página dele ainda não chegou: escolhe assim que chegar.
      unawaited(_lista.faixa(j, j).then((_) => escolhe(j, ate: ate, teclado: true)));
    } else {
      escolhe(j, ate: ate, teclado: true);
    }
  }

  int get porTela => math.max(1, (alturaVista / (medidas.grade ? Medidas.arquivoAlto + 12 : 52)).floor() - 1);

  // ---- arrastar
  /// Largar o arraste ou o laço em andamento. Nulo: não há nenhum.
  VoidCallback? larga;

  /// A pasta que receberia o que está sendo arrastado.
  int get alvo => _alvo;
  int _alvo = -1;
  set alvo(int v) {
    if (v == _alvo) return;
    _alvo = v;
    notifyListeners();
  }

  // ---- renomear
  void renomeia([String? chave]) {
    final k = chave ?? (selecao.quantos == 1 ? selecao.chaves.first : null);
    if (k == null) return;
    _renomeando = k;
    notifyListeners();
  }

  Future<void> terminaNome(ItemArquivo i, String? nome) async {
    if (_renomeando == null) return;
    _renomeando = null;
    foca?.call();
    notifyListeners();
    if (nome == null) return;
    final novo = await loja.renomeia(i, nome);
    if (novo != null && novo.nome != i.nome) await revela(novo.id);
  }

  /// Escolhe [id] e leva a rolagem até ele, esteja onde estiver na pasta.
  Future<void> revela(String id) async {
    final l = _lista;
    await l.rele();
    final i = await l.procura(id);
    if (l != _lista) return;
    if (i < 0) return;
    escolhe(i);
    mostra?.call(medidas.caixa(i));
  }

  @override
  void dispose() {
    aba.removeListener(_mudouLugar);
    loja.removeListener(_mudouLoja);
    _adiante?.dispose();
    _lista
      ..removeListener(_mudouLista)
      ..dispose();
    selecao.dispose();
    super.dispose();
  }
}
