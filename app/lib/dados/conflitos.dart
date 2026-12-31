/// A loja das versões que mudaram em dois aparelhos e esperam uma escolha.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../nucleo/nucleo.dart';
import '../secoes/arquivos/documentos.dart' as doc;
import '../secoes/calendario/datas.dart' show Quando;
import '../secoes/calendario/evento.dart' show textoDoBloco;

export '../nucleo/modelos.dart';

const _arquivos = 'arquivos';

class LinhaVersao {
  const LinhaVersao(this.texto, {this.titulo = false, this.mudou = false});
  final String texto;
  final bool titulo, mudou;
}

/// O que se pode mostrar de uma versão: a miniatura, as linhas ou nada.
class VistaVersao {
  const VistaVersao({this.foto, this.linhas = const [], this.tamanho});
  final ItemArquivo? foto;
  final List<LinhaVersao> linhas;

  /// Só quando as duas têm tamanhos diferentes.
  final int? tamanho;
}

class LojaConflitos extends ChangeNotifier {
  LojaConflitos(this.nucleo, {this.agora = DateTime.now}) {
    _ouve = nucleo.sincronia.observa().listen(_chegou);
    _chegou(nucleo.sincronia.agora);
  }
  final Nucleo nucleo;
  final DateTime Function() agora;
  late final StreamSubscription<EstadoSincronia> _ouve;
  bool _fim = false;

  List<Conflito> _lista = const [];
  List<Conflito> get lista => _lista;

  void _chegou(EstadoSincronia e) {
    if (e.conflitos != _lista.length) unawaited(le());
  }

  Future<void> le() async {
    try {
      final l = await nucleo.sincronia.conflitos();
      if (_fim) return;
      _lista = l;
      notifyListeners();
    } on ErroNucleo {
      // Fica com o que já tinha.
    }
  }

  /// A escolha que falta para o arquivo [id], seja ele qual das duas versões.
  Conflito? de(String id) =>
      _lista.where((c) => c.colecao == _arquivos && (c.alvo == id || c.copia == id)).firstOrNull;

  Future<void> resolve(Conflito c, EscolhaConflito e) async {
    await nucleo.sincronia.resolve(c.id, e);
    if (_fim) return;
    _lista = [for (final x in _lista) if (x.id != c.id) x];
    notifyListeners();
  }

  /// O outro aparelho é um celular? Nulo quando não se sabe.
  Future<TipoAparelho?> tipoDe(String? nome) async {
    if (nome == null) return null;
    try {
      return (await nucleo.aparelhos.lista()).where((a) => a.nome == nome).firstOrNull?.tipo;
    } on ErroNucleo {
      return null;
    }
  }

  // ---- o que mostrar

  Future<(VistaVersao, VistaVersao)> vistas(Conflito c) async {
    if (c.colecao != _arquivos) return _lado(_linhasDe(c.minha), _linhasDe(c.doServidor));
    final copia = c.copia;
    if (copia == null) return _lado(await _lugar(c, c.minha), await _lugar(c, c.doServidor));
    final (tm, ts) = (_int(c.minha['tamanho']), _int(c.doServidor['tamanho']));
    final difere = tm != ts;
    // A daqui virou a cópia ao lado; a do servidor ficou com o item.
    final (m, s) = (await _item(copia), await _item(c.alvo));
    bool temFoto(ItemArquivo? i) => i != null && (i.tipo == TipoItem.imagem || i.tipo == TipoItem.video);
    if (temFoto(m) && temFoto(s)) {
      return (
        VistaVersao(foto: m, tamanho: difere ? tm : null),
        VistaVersao(foto: s, tamanho: difere ? ts : null),
      );
    }
    final (lm, ls) = await (_conteudo(m), _conteudo(s)).wait;
    final (a, b) = lm.isEmpty || ls.isEmpty ? (const VistaVersao(), const VistaVersao()) : _lado(lm, ls);
    return (
      VistaVersao(linhas: a.linhas, tamanho: difere ? tm : null),
      VistaVersao(linhas: b.linhas, tamanho: difere ? ts : null),
    );
  }

  static int? _int(Object? v) => v is num ? v.toInt() : null;

  Future<ItemArquivo?> _item(String id) async {
    try {
      return await nucleo.arquivos.item(Arquivos.servidor, id);
    } on ErroNucleo {
      return null;
    }
  }

  /// O texto do arquivo, se ele já está neste aparelho: aqui nada é baixado.
  Future<List<String>> _conteudo(ItemArquivo? i) async {
    if (i == null) return const [];
    try {
      final c = await doc.leDocumento(i, await nucleo.arquivos.abre(i.fonte, i.id));
      final l = switch (c) {
        doc.Linhas(:final linhas) => linhas,
        doc.Paragrafos(:final textos) => textos,
        doc.Tabela(:final linhas) => [for (final l in linhas) l.where((x) => x.isNotEmpty).join('   ')],
        doc.Pacote(:final itens) => [for (final (nome, _) in itens) nome],
        doc.SemVista() => const <String>[],
      };
      return [for (final x in l) if (x.trim().isNotEmpty) x.trim()];
    } on Object {
      return const [];
    }
  }

  /// Mudou o nome ou a pasta: a folha diz qual.
  Future<List<String>> _lugar(Conflito c, Map<String, Object?> v) async {
    final pasta = v['pasta'];
    return [
      v['nome'] is String ? v['nome']! as String : c.nome,
      if (pasta is String) pasta.isEmpty ? 'Início' : (await _item(pasta))?.nome ?? '',
    ];
  }

  static List<String> _linhasDe(Map<String, Object?> v) {
    String txt(Object? x) => switch (x) {
      final String s => s.trim(),
      final num n => '$n',
      final List<Object?> l => l.map(txt).where((s) => s.isNotEmpty).join(', '),
      _ => '',
    };
    final blocos = switch (v['doc']) {
      final List<Object?> l => l,
      {'content': final List<Object?> l} => l,
      _ => const <Object?>[],
    };
    final colunas = v['cols'];
    final nota = _int(v['nota']) ?? 0;
    return [
      txt(v['titulo'] ?? v['nome']),
      if (Quando.le(v['quando']) case final q?) _quando(q),
      txt(v['autor']),
      txt(v['ano']),
      if (nota > 0) 'Nota $nota',
      txt(v['sinopse']),
      if (colunas is List) for (final c in colunas) if (c is Map) txt(c['nome']),
      for (final b in blocos) ..._textos(b),
    ];
  }

  /// Um bloco com outros dentro (listas, colunas) dá uma linha por parágrafo.
  static Iterable<String> _textos(Object? b) sync* {
    final c = b is Map ? b['content'] : null;
    if (c is List && c.any((x) => x is Map && x['content'] is List)) {
      for (final x in c) {
        yield* _textos(x);
      }
    } else {
      yield textoDoBloco(b).trim();
    }
  }

  static String _quando(Quando q) {
    String dia(String d) => '${d.substring(8)}/${d.substring(5, 7)}/${d.substring(0, 4)}';
    final fim = [if (q.df case final d?) dia(d), ?q.hf].join(', ');
    return '${dia(q.d)}${q.h == null ? '' : ', ${q.h}'}${fim.isEmpty ? '' : ' até $fim'}';
  }

  /// A primeira é o título; muda de cor o que o outro lado não tem.
  static (VistaVersao, VistaVersao) _lado(List<String> a, List<String> b) {
    VistaVersao um(List<String> l, Set<String> outro) => VistaVersao(
      linhas: [
        for (final (i, x) in l.indexed)
          if (x.isNotEmpty) LinhaVersao(x, titulo: i == 0, mudou: !outro.contains(x)),
      ],
    );
    return (um(a, b.toSet()), um(b, a.toSet()));
  }

  @override
  void dispose() {
    _fim = true;
    unawaited(_ouve.cancel());
    super.dispose();
  }
}
