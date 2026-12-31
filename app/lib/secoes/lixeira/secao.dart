import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../casca/casca.dart';
import '../../comum/confirma.dart';
import '../../comum/icones.dart';
import '../../comum/icones_pe.dart';
import '../../dados/lixeira.dart';
import '../../nucleo/nucleo.dart';
import '../arquivos/textos.dart' show itens, tamanho;
import 'arte.dart';
import 'icones.dart';
import 'pagina.dart';
import 'quadro.dart';
import 'textos.dart';

/// A Lixeira: um dos botões acima do cartão do servidor.
class SecaoLixeira extends Secao {
  SecaoLixeira(this.loja, {this.barra}) {
    loja.addListener(notifyListeners);
    barra?.addListener(notifyListeners);
    _busca.texto.addListener(() => _quadro?.busca = _busca.texto.value);
  }

  final LojaLixeira loja;

  /// A seção cujos atalhos continuam na barra lateral: a de Arquivos.
  final Secao? barra;
  ControleCasca? _casca;
  final _quadros = <Aba, QuadroLixeira>{};

  /// As páginas montadas, por aba: a pergunta nasce nelas.
  final telas = <Aba, BuildContext>{};

  Aba? _aba;
  bool _aVista = false;

  /// Chame uma vez, depois de criar o controle da moldura.
  void liga(ControleCasca c) {
    _casca = c;
    _aba = c.aba;
    c.addListener(_mudouCasca);
  }

  void _mudouCasca() {
    final c = _casca!;
    if (_aba != c.aba) {
      // o campo de busca fecha com a troca
      _quadros[_aba]?.busca = '';
      _aba = c.aba;
      notifyListeners();
    }
    final aVista = c.secao == this;
    // Cada chegada relê: algo pode ter sido apagado em outro lugar.
    if (aVista && !_aVista) unawaited(loja.carrega());
    _aVista = aVista;
  }

  QuadroLixeira quadroDe(Aba aba) => _quadros.putIfAbsent(aba, () {
    final q = QuadroLixeira(loja);
    q.selecao.addListener(_mudouSelecao);
    return q;
  });

  QuadroLixeira? get _quadro => _casca == null ? null : _quadros[_casca!.aba];

  // A linha de comandos só se refaz quando algo nela muda.
  bool _tinha = false;
  void _mudouSelecao() {
    final tem = !(_quadro?.selecao.vazia ?? true);
    if (tem == _tinha) return;
    _tinha = tem;
    notifyListeners();
  }

  // ---- o que a moldura mostra
  @override
  String get id => 'lixeira';
  @override
  String get nome => 'Lixeira';
  @override
  DadoIcone get icone => IconesPe.lixeira;
  @override
  bool get alta => false;
  @override
  bool get temNovo => false;
  final _busca = Busca('Buscar na lixeira');
  @override
  Busca get busca => _busca;

  @override
  Widget? lateral(BuildContext context) => barra?.lateral(context);

  @override
  Widget pagina(BuildContext context, Aba aba) => PaginaLixeira(secao: this, aba: aba);

  @override
  void fechouAba(Aba aba) => _quadros.remove(aba)?.dispose();

  @override
  List<List<Comando>> get comandos {
    final tem = loja.podeAgir && !(_quadro?.selecao.vazia ?? true);
    return [
      [
        Comando(rotulo: 'Restaurar', icone: IconesLixeira.restaurar, aoTocar: tem ? () => unawaited(restaura()) : null),
        Comando(
          rotulo: 'Excluir de vez',
          icone: IconesLixeira.excluir,
          perigo: true,
          aoTocar: tem ? () => unawaited(excluiDeVez()) : null,
        ),
      ],
      [
        Comando(
          rotulo: 'Esvaziar lixeira',
          icone: Icones.fechar2,
          aoTocar: loja.podeAgir && loja.itens.isNotEmpty ? () => unawaited(esvazia()) : null,
        ),
      ],
    ];
  }

  // ---- ações
  Future<void> restaura() async {
    final q = _quadro!, quais = q.escolhidos;
    if (quais.isEmpty || !loja.podeAgir) return;
    q.avisa(null);
    try {
      final r = await loja.restaura(quais);
      final ok = r.feitos.toSet(), voltaram = [for (final i in quais) if (ok.contains(i.id)) i];
      final falhou = r.falhas.length;
      final ficou = falhou == 1 ? '1 item não voltou' : '$falhou itens não voltaram';
      final foi = switch (voltaram) {
        [final i] => 'De volta em ${onde(i)}',
        _ => '${itens(voltaram.length)} de volta',
      };
      // Só arquivo o contrato sabe mandar de novo para a lixeira.
      final desfaz = voltaram.every((i) => i.tipo == TipoLixo.arquivo);
      q.avisa(
        Aviso(
          voltaram.isEmpty
              ? ficou
              : falhou == 0
              ? foi
              : '$foi · $ficou',
          desfaz ? [for (final i in voltaram) i.id] : const [],
        ),
      );
    } on ErroNucleo catch (e) {
      q.avisa(Aviso(e.mensagem));
    }
  }

  Future<void> desfaz() async {
    final q = _quadro!, ids = q.aviso.value?.desfaz ?? const <String>[];
    if (ids.isEmpty || !loja.podeAgir) return;
    q.avisa(null);
    try {
      final r = await loja.desfaz(ids);
      if (q.fechado) return;
      final ha = {for (final i in q.itens) i.id};
      q.selecao.poe({for (final id in ids) if (ha.contains(id)) id}, cursor: -1, ancora: -1);
      final n = r.falhas.length;
      if (n > 0) q.avisa(Aviso(n == 1 ? '1 item não voltou para a lixeira' : '$n itens não voltaram para a lixeira'));
    } on ErroNucleo catch (e) {
      q.avisa(Aviso(e.mensagem));
    }
  }

  Future<bool> _pergunta(List<ItemLixeira> quais, int bytes) async {
    final c = telas[_casca!.aba];
    if (c == null) return false;
    return confirma(
      c,
      arte: LequeLixeira(nucleo: loja.nucleo, itens: quais),
      titulo: 'Excluir ${quais.length == 1 ? quais.first.nome : itens(quais.length)} de vez?',
      detalhe: 'Libera ${tamanho(bytes)}. Não dá para desfazer.',
      acao: 'Excluir',
    );
  }

  Future<void> excluiDeVez() async {
    final q = _quadro!, quais = q.escolhidos;
    if (quais.isEmpty || !loja.podeAgir) return;
    if (!await _pergunta(quais, quais.fold(0, (s, i) => s + i.tamanho))) return;
    q.avisa(null);
    try {
      final n = (await loja.exclui(quais)).falhas.length;
      if (n > 0) q.avisa(Aviso(n == 1 ? '1 item não foi excluído' : '$n itens não foram excluídos'));
    } on ErroNucleo catch (e) {
      q.avisa(Aviso(e.mensagem));
    }
  }

  Future<void> esvazia() async {
    final q = _quadro!;
    if (loja.itens.isEmpty || !loja.podeAgir) return;
    if (!await _pergunta(loja.itens, loja.bytes)) return;
    q.avisa(null);
    try {
      await loja.esvazia();
    } on ErroNucleo catch (e) {
      q.avisa(Aviso(e.mensagem));
    }
  }

  // ---- teclado
  @override
  Map<ShortcutActivator, VoidCallback> get atalhos {
    final q = _quadro;
    if (q == null) return const {};
    SingleActivator t(LogicalKeyboardKey k, {bool ctrl = false, bool shift = false, bool alt = false}) =>
        SingleActivator(k, control: ctrl, shift: shift, alt: alt);
    return {
      for (final ate in const [false, true]) ...{
        t(LogicalKeyboardKey.arrowUp, shift: ate): () => q.anda(-1, ate: ate),
        t(LogicalKeyboardKey.arrowDown, shift: ate): () => q.anda(1, ate: ate),
        t(LogicalKeyboardKey.pageUp, shift: ate): () => q.anda(-q.porTela, ate: ate),
        t(LogicalKeyboardKey.pageDown, shift: ate): () => q.anda(q.porTela, ate: ate),
        t(LogicalKeyboardKey.home, shift: ate): () => q.vaiPara(0, ate: ate),
        t(LogicalKeyboardKey.end, shift: ate): () => q.vaiPara(q.itens.length - 1, ate: ate),
      },
      t(LogicalKeyboardKey.keyA, ctrl: true): q.tudo,
      t(LogicalKeyboardKey.escape): q.selecao.limpa,
      if (!q.selecao.vazia) t(LogicalKeyboardKey.delete): () => unawaited(excluiDeVez()),
      t(LogicalKeyboardKey.arrowLeft, alt: true): _casca!.voltar,
    };
  }

  @override
  void dispose() {
    _casca?.removeListener(_mudouCasca);
    loja.removeListener(notifyListeners);
    barra?.removeListener(notifyListeners);
    for (final q in _quadros.values) {
      q.dispose();
    }
    _quadros.clear();
    super.dispose();
  }
}
