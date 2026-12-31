/// A loja da seção Arquivos: listas em páginas, ações e o que fica guardado
/// só neste aparelho (jeito de ver, recentes e fixados).
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../nucleo/nucleo.dart';

export '../nucleo/modelos.dart';

/// O que o menu Filtrar oferece.
enum FiltroArquivos {
  tudo('Tudo', {}),
  pastas('Pastas', {TipoItem.pasta}),
  imagens('Imagens', {TipoItem.imagem}),
  documentos('Documentos', {
    TipoItem.pdf,
    TipoItem.texto,
    TipoItem.planilha,
    TipoItem.apresentacao,
  }),
  midia('Vídeos e áudio', {TipoItem.video, TipoItem.audio});

  const FiltroArquivos(this.rotulo, this.tipos);
  final String rotulo;
  final Set<TipoItem> tipos;
}

/// Uma linha de "Atividade" no painel de propriedades.
@immutable
class AtividadeArquivo {
  const AtividadeArquivo(this.texto, this.quando);
  final String texto;
  final DateTime quando;
}

@immutable
class Recente {
  const Recente(this.item, this.quando);
  final ItemArquivo item;
  final DateTime quando;
}

/// O que foi copiado ou recortado.
@immutable
class Prancheta {
  const Prancheta(this.fonte, this.ids, {required this.corta});
  final String fonte;
  final List<String> ids;
  final bool corta;
}

class LojaArquivos extends ChangeNotifier {
  LojaArquivos(this.nucleo, {this.fonte = Arquivos.servidor, this.agora = DateTime.now}) {
    _avisos = nucleo.arquivos.observa(fonte).listen(_mudou);
  }

  static const _colecao = 'arquivos_aqui';
  static const _maxRecentes = 30;

  final Nucleo nucleo;
  final String fonte;
  final DateTime Function() agora;
  late final StreamSubscription<AvisoPasta> _avisos;
  final _listas = <ListaArquivos>{};

  /// Recado de uma linha no rodapé: o que deu errado, ou o que acabou de sair.
  final recado = ValueNotifier<String>('');

  /// Da ação para o painel de propriedades. Quem souber a atividade preenche;
  /// sem isso, o bloco não aparece.
  Future<List<AtividadeArquivo>> Function(ItemArquivo)? atividade;

  // ---- jeito de ver, igual em todas as abas
  bool grade = true;
  bool propriedades = false;
  bool? crescente; // nulo: ninguém escolheu ainda
  FiltroArquivos filtro = FiltroArquivos.tudo;

  Ordem get ordem => Ordem(crescente: crescente ?? true);

  List<Recente> _recentes = const [];
  List<Recente> get recentes => _recentes;
  List<ItemArquivo> _fixados = const [];
  List<ItemArquivo> get fixados => _fixados;
  bool fixado(String id) => _fixados.any((i) => i.id == id);

  Prancheta? _prancheta;
  Prancheta? get prancheta => _prancheta;

  /// Lê o que estava guardado neste aparelho.
  Future<void> carrega() async {
    final d = nucleo.documentos;
    final tela = (await d.le(_colecao, 'tela'))?.corpo ?? const {};
    grade = tela['grade'] as bool? ?? true;
    propriedades = tela['propriedades'] as bool? ?? false;
    crescente = tela['crescente'] as bool?;
    await _leRecentes();
    final f = (await d.le(_colecao, 'fixados'))?.corpo['ids'];
    _fixados = await _acha([...?f as List?].cast<String>());
    notifyListeners();
  }

  Future<void> _leRecentes() async {
    final r = (await nucleo.documentos.le(_colecao, 'recentes'))?.corpo['itens'];
    final pares = [
      for (final x in [...?r as List?].cast<Map<Object?, Object?>>())
        (x['id']! as String, DateTime.parse(x['quando']! as String).toLocal()),
    ];
    final itens = {for (final i in await _acha([for (final p in pares) p.$1])) i.id: i};
    _recentes = [
      for (final (id, q) in pares)
        if (itens[id] case final i?) Recente(i, q),
    ];
  }

  Future<List<ItemArquivo>> _acha(List<String> ids) async {
    final r = await Future.wait([
      for (final id in ids)
        nucleo.arquivos.item(fonte, id).then<ItemArquivo?>((i) => i, onError: (_) => null),
    ]);
    return r.nonNulls.toList();
  }

  void mudaTela({bool? grade, bool? propriedades, bool? crescente, FiltroArquivos? filtro}) {
    this.grade = grade ?? this.grade;
    this.propriedades = propriedades ?? this.propriedades;
    this.crescente = crescente ?? this.crescente;
    this.filtro = filtro ?? this.filtro;
    unawaited(
      nucleo.documentos.grava(_colecao, 'tela', {
        'grade': this.grade,
        'propriedades': this.propriedades,
        'crescente': ?this.crescente,
      }),
    );
    for (final l in _listas) {
      unawaited(l._refaz());
    }
    notifyListeners();
  }

  /// Marca o arquivo como usado agora. Vai para o topo dos recentes.
  Future<void> usou(ItemArquivo i, [DateTime? quando]) async {
    if (i.ehPasta) return;
    _recentes = [
      Recente(i, quando ?? agora()),
      for (final r in _recentes)
        if (r.item.id != i.id) r,
    ].take(_maxRecentes).toList();
    notifyListeners();
    await _gravaRecentes();
  }

  Future<void> _gravaRecentes() => nucleo.documentos.grava(_colecao, 'recentes', {
    'itens': [
      for (final r in _recentes) {'id': r.item.id, 'quando': r.quando.toUtc().toIso8601String()},
    ],
  });

  Future<void> fixa(ItemArquivo i, {required bool fixo}) async {
    _fixados = [
      for (final f in _fixados)
        if (f.id != i.id) f,
      if (fixo) i,
    ];
    notifyListeners();
    await nucleo.documentos.grava(_colecao, 'fixados', {
      'ids': [for (final f in _fixados) f.id],
    });
  }

  // ---- listas
  ListaArquivos lista(String pasta, {String busca = ''}) => _guarda(ListaArquivos._(this, pasta, busca));

  /// Fotos e vídeos de uma pasta, na mesma ordem: a fita da tela cheia.
  ListaArquivos midias(String pasta) =>
      _guarda(ListaArquivos._(this, pasta, '', tipos: const {TipoItem.imagem, TipoItem.video}));

  ListaArquivos _guarda(ListaArquivos l) {
    _listas.add(l);
    unawaited(l._refaz());
    return l;
  }

  void _mudou(AvisoPasta a) {
    for (final l in _listas) {
      if (l.pasta == a.pasta || l.busca.isNotEmpty) unawaited(l._refaz());
    }
    _atualizaGuardados = true;
    scheduleMicrotask(_revisa);
  }

  /// Relê as listas em que a pasta aparece: a conta de itens dela mudou.
  void releQuemMostra(String pasta) {
    for (final l in _listas) {
      if (l.indiceDe(pasta) >= 0) unawaited(l._refaz());
    }
  }

  bool _atualizaGuardados = false;

  /// Nomes e itens apagados mudam também em recentes e fixados.
  Future<void> _revisa() async {
    if (!_atualizaGuardados) return;
    _atualizaGuardados = false;
    if (_recentes.isEmpty && _fixados.isEmpty) return;
    final r = {for (final i in await _acha([for (final r in _recentes) r.item.id])) i.id: i};
    final f = await _acha([for (final f in _fixados) f.id]);
    _recentes = [
      for (final x in _recentes)
        if (r[x.item.id] case final i?) Recente(i, x.quando),
    ];
    _fixados = f;
    notifyListeners();
  }

  // ---- ações
  Future<T?> _tenta<T>(Future<T> Function() f) async {
    recado.value = '';
    try {
      return await f();
    } on ErroNucleo catch (e) {
      recado.value = e.mensagem;
      return null;
    }
  }

  Future<List<ItemArquivo>> _varios(Future<ResultadoItens> Function() f) async {
    final r = await _tenta(f);
    if (r == null) return const [];
    if (r.falhas.isNotEmpty) {
      final n = r.falhas.length;
      recado.value = n == 1 ? r.falhas.values.first.mensagem : '$n itens ficaram de fora. ${r.falhas.values.first.mensagem}';
    }
    return r.itens;
  }

  /// Cria a pasta; se o nome já existe, tenta "nome 2", "nome 3"...
  Future<ItemArquivo?> criaPasta(String pai, String nome, {Map<String, Object?> estilo = const {}}) =>
      _tenta(() async {
        final base = nome.trim().isEmpty ? 'Nova pasta' : nome.trim();
        for (var k = 1; ; k++) {
          try {
            return await nucleo.arquivos.criaPasta(fonte, pai, k == 1 ? base : '$base $k', estilo: estilo);
          } on ErroNucleo catch (e) {
            if (e.codigo != CodigoErro.jaExiste || k > 200) rethrow;
          }
        }
      });

  Future<ItemArquivo?> renomeia(ItemArquivo i, String nome) async {
    final n = nome.trim();
    if (n.isEmpty || n == i.nome) return i;
    return _tenta(() => nucleo.arquivos.renomeia(fonte, i.id, n));
  }

  Future<List<ItemArquivo>> move(List<String> ids, String para) =>
      _varios(() => nucleo.arquivos.move(fonte, ids, para));

  Future<List<ItemArquivo>> exclui(List<String> ids) => _varios(() => nucleo.arquivos.paraLixeira(fonte, ids));

  void copia(List<String> ids, {required bool corta}) {
    if (ids.isEmpty) return;
    _prancheta = Prancheta(fonte, List.unmodifiable(ids), corta: corta);
    notifyListeners();
  }

  Future<List<ItemArquivo>> cola(String para) async {
    final p = _prancheta;
    if (p == null) return const [];
    if (p.corta) {
      _prancheta = null;
      notifyListeners();
      return move(p.ids, para);
    }
    return _varios(() => nucleo.arquivos.copia(p.fonte, p.ids, para));
  }

  /// Envia arquivos do computador. Funciona sem conexão: sobem depois.
  Future<List<ItemArquivo>> envia(List<String> caminhos, String pasta) async {
    final feitos = <ItemArquivo>[];
    for (final c in caminhos) {
      final i = await _tenta(() => nucleo.transferencias.envia(c, pasta: pasta));
      if (i == null) break;
      feitos.add(i);
    }
    return feitos;
  }

  Future<void> baixa(ItemArquivo i) => _tenta(() => nucleo.transferencias.baixa(i.id));

  @override
  void dispose() {
    unawaited(_avisos.cancel());
    recado.dispose();
    super.dispose();
  }
}

/// Uma pasta (ou busca) lida em páginas. O total vem na primeira resposta, e
/// só as páginas que alguém olhou são pedidas.
class ListaArquivos extends ChangeNotifier {
  ListaArquivos._(this._loja, this.pasta, this._busca, {this.tipos});

  static const porPagina = 200;

  final LojaArquivos _loja;
  final String pasta;

  /// Nulo: os tipos do filtro da loja.
  final Set<TipoItem>? tipos;
  String _busca;
  String get busca => _busca;

  Map<int, List<ItemArquivo>> _paginas = {};
  int? _total;
  int _pastas = 0;
  int _vez = 0;
  bool _lendo = false, _vivo = true;
  (int, int) _olhando = (0, 0);
  ErroNucleo? erro;

  /// Falso até a primeira resposta.
  bool get pronta => _total != null;
  int get total => _total ?? 0;

  /// As pastas vêm primeiro: os índices antes deste são pastas.
  int get pastas => _pastas;
  Set<TipoItem> get _tipos => tipos ?? _loja.filtro.tipos;

  /// Nulo enquanto a página dele não chegou.
  ItemArquivo? em(int i) {
    final p = _paginas[i ~/ porPagina];
    final k = i % porPagina;
    return p == null || k >= p.length ? null : p[k];
  }

  /// Só procura no que já foi lido.
  int indiceDe(String id) {
    for (final MapEntry(:key, :value) in _paginas.entries) {
      final k = value.indexWhere((x) => x.id == id);
      if (k >= 0) return key * porPagina + k;
    }
    return -1;
  }

  set busca(String v) {
    if (v == _busca) return;
    _busca = v;
    unawaited(_refaz());
  }

  /// Quem desenha avisa o trecho à vista. Só o último trecho pedido importa:
  /// rolar rápido não acumula fila.
  void olha(int de, int ate) {
    _olhando = (de, ate);
    if (!_lendo) unawaited(_le());
  }

  List<int> get _faltam => [
    for (var p = _olhando.$1 ~/ porPagina; p <= _olhando.$2 ~/ porPagina; p++)
      if (!_paginas.containsKey(p) && p * porPagina < total) p,
  ];

  Future<void> _le() async {
    _lendo = true;
    final vez = _vez;
    while (_vivo && vez == _vez && _busca.isEmpty) {
      final f = _faltam;
      if (f.isEmpty) break;
      try {
        final r = await _pede(f.first);
        if (!_vivo || vez != _vez) return;
        _paginas[f.first] = r.itens;
        notifyListeners();
      } on ErroNucleo {
        break;
      }
    }
    if (vez == _vez) _lendo = false;
  }

  Future<PaginaArquivos> _pede(int p) => _loja.nucleo.arquivos.lista(
    _loja.fonte,
    pasta,
    ordem: _loja.ordem,
    inicio: p * porPagina,
    limite: porPagina,
    tipos: _tipos,
  );

  /// Relê e espera a leitura mais nova terminar.
  Future<void> rele() async {
    unawaited(_refaz());
    Future<void>? f;
    do {
      await (f = _lendoTudo);
    } while (f != _lendoTudo);
  }

  Future<void>? _lendoTudo;
  Future<void> _refaz() => _lendoTudo = _releTudo();

  /// Guarda o que está à vista até a resposta chegar.
  Future<void> _releTudo() async {
    if (!_vivo) return;
    final vez = ++_vez;
    _lendo = true;
    final a = _loja.nucleo.arquivos;
    try {
      if (_busca.trim().isNotEmpty) {
        final r = [
          for (final i in await a.busca(_loja.fonte, _busca.trim(), em: pasta, limite: 1000))
            if (_tipos.isEmpty || _tipos.contains(i.tipo)) i,
        ];
        if (!_vivo || vez != _vez) return;
        final s = [...r.where((i) => i.ehPasta), ...r.where((i) => !i.ehPasta)];
        final desce = _loja.crescente == false;
        final p = s.takeWhile((i) => i.ehPasta).length;
        final ordenado = desce ? [...s.take(p).toList().reversed, ...s.skip(p).toList().reversed] : s;
        _pastas = p;
        _total = s.length;
        _paginas = {
          for (var k = 0; k * porPagina < s.length; k++)
            k: ordenado.sublist(k * porPagina, math.min(s.length, (k + 1) * porPagina)),
        };
      } else {
        final primeira = _olhando.$1 ~/ porPagina;
        final r = await _pede(primeira);
        var n = 0;
        if (_tipos.isEmpty || _tipos.contains(TipoItem.pasta)) {
          // Se a primeira página já mostra um arquivo, a conta sai dela.
          n = r.inicio == 0 && (r.itens.length == r.total || r.itens.any((i) => !i.ehPasta))
              ? r.itens.takeWhile((i) => i.ehPasta).length
              : (await a.lista(_loja.fonte, pasta, limite: 1, tipos: const {TipoItem.pasta})).total;
        }
        if (!_vivo || vez != _vez) return;
        _total = r.total;
        _pastas = n;
        _paginas = {primeira: r.itens};
      }
      erro = null;
    } on ErroNucleo catch (e) {
      if (!_vivo || vez != _vez) return;
      erro = e;
      _total ??= 0;
      _loja.recado.value = e.mensagem;
    }
    _lendo = false;
    notifyListeners();
    if (_faltam.isNotEmpty) unawaited(_le());
  }

  /// Os itens de [de] até [ate], lendo o que faltar (seleção com Shift, Ctrl+A).
  Future<List<ItemArquivo>> faixa(int de, int ate) async {
    final vez = _vez;
    for (var p = de ~/ porPagina; p <= ate ~/ porPagina; p++) {
      if (_paginas.containsKey(p) || p * porPagina >= total) continue;
      try {
        final r = await _pede(p);
        if (!_vivo || vez != _vez) return const [];
        _paginas[p] = r.itens;
      } on ErroNucleo {
        return const [];
      }
    }
    return [for (var i = de; i <= ate; i++) ?em(i)];
  }

  /// Em que posição está [id], lendo páginas até achar.
  Future<int> procura(String id) async {
    for (var p = 0; p * porPagina < math.max(total, 1); p++) {
      final k = (await faixa(p * porPagina, (p + 1) * porPagina - 1)).indexWhere((i) => i.id == id);
      if (k >= 0) return p * porPagina + k;
      if (!_vivo) break;
    }
    return -1;
  }

  @override
  void dispose() {
    _vivo = false;
    _loja._listas.remove(this);
    super.dispose();
  }
}
