import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../casca/casca.dart';
import '../../comum/icones.dart';
import '../../dados/arquivos.dart';
import '../../dados/conexao.dart';
import '../../dados/conflitos.dart';
import '../../dados/envios.dart';
import '../../nucleo/nucleo.dart';
import 'pagina.dart';
import 'peles.dart';
import 'quadro.dart';

/// A seção Arquivos: o que a moldura mostra por ela e as ações, num lugar só.
/// Botões, menus, teclado e arraste chamam os mesmos métodos.
class SecaoArquivos extends Secao {
  SecaoArquivos(this.loja, {this.escolheArquivos, this.envios, this.conexao, this.conflitos}) {
    loja.addListener(notifyListeners);
    envios?.aoEncher = loja.releQuemMostra;
    _busca.texto.addListener(() => _quadro?.busca(_busca.texto.value));
  }

  final LojaArquivos loja;

  /// Para as pastas que estão recebendo envios.
  final LojaEnvios? envios;

  /// Para o que está só no servidor e o que ainda não subiu.
  final LojaConexao? conexao;

  /// Abrir um arquivo com duas versões pede a escolha antes.
  final LojaConflitos? conflitos;

  /// Abre o seletor de arquivos do sistema. Sem ele, "Arquivo" não aparece no
  /// menu Novo.
  final Future<List<String>> Function()? escolheArquivos;

  Nucleo get nucleo => loja.nucleo;
  late final peles = Peles(nucleo);
  ControleCasca get casca => moldura;
  Aba? _abaDaBusca;
  final _quadros = <Aba, QuadroArquivos>{};

  /// As páginas montadas, por aba: o visualizador e o diálogo nascem nelas.
  final telas = <Aba, TelaArquivos>{};

  /// Chame uma vez, depois de criar o controle da moldura.
  void liga(ControleCasca c) {
    _abaDaBusca = c.aba;
    c.addListener(_mudouCasca);
    unawaited(loja.carrega());
  }

  void _mudouCasca() {
    if (_abaDaBusca != casca.aba) {
      // o campo de busca fecha com a troca: a aba que ficou para trás não
      // continua filtrada
      _quadros[_abaDaBusca]?.busca('');
      _abaDaBusca = casca.aba;
    }
    if (casca.saida.value != null && casca.secao == this) {
      final d = casca.destino;
      _quadro?.adianta(d.isEmpty ? '' : d.last.id);
    }
    notifyListeners();
  }

  QuadroArquivos quadroDe(Aba aba) => _quadros.putIfAbsent(aba, () {
    final q = QuadroArquivos(loja, aba);
    q.selecao.addListener(_mudouSelecao);
    return q;
  });

  QuadroArquivos? get _quadro => _abaDaBusca == null ? null : quadroDe(casca.aba);
  TelaArquivos? get _tela => telas[casca.aba];

  // A linha de comandos só se refaz quando algo nela muda.
  Object? _assinatura;
  void _mudouSelecao() {
    final s = _quadro?.selecao;
    final nova = s == null ? null : (s.vazia, s.quantos == 1, s.unico?.ehPasta);
    if (nova == _assinatura) return;
    _assinatura = nova;
    notifyListeners();
  }

  // ---- o que a moldura mostra
  @override
  String get id => 'arquivos';
  @override
  String get nome => 'Arquivos';
  @override
  DadoIcone get icone => Icones.pasta;
  @override
  String titulo(Aba a) => a.lugar.isEmpty ? 'Início' : a.lugar.last.nome;

  @override
  bool get alta => false;
  final _busca = Busca('Buscar nesta pasta');
  @override
  Busca get busca => _busca;

  @override
  Widget pagina(BuildContext context, Aba aba) => PaginaDaAba(secao: this, aba: aba);

  @override
  void fechouAba(Aba aba) => _quadros.remove(aba)?.dispose();

  @override
  Widget? lateral(BuildContext context) {
    AtalhoLateral linha(ItemArquivo i) => AtalhoLateral(
      icone: switch (i.tipo) {
        TipoItem.pasta => Icones.pasta,
        TipoItem.imagem || TipoItem.video => Icones.casca56,
        _ => Icones.arquivo,
      },
      nome: i.nome,
      aoTocar: () => _daBarra(i),
    );
    final f = loja.fixados, r = loja.recentes.take(4);
    if (f.isEmpty && r.isEmpty) return null;
    return BlocoLateral(
      child: Column(
        spacing: 2,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (f.isNotEmpty) const TituloLateral('Fixados'),
          for (final i in f) linha(i),
          if (r.isNotEmpty) const TituloLateral('Recentes'),
          for (final x in r) linha(x.item),
        ],
      ),
    );
  }

  /// O atalho também aparece com outra seção à vista (Lixeira): primeiro
  /// mostra os arquivos.
  void _daBarra(ItemArquivo i) {
    if (casca.secao == this) {
      unawaited(abre(i));
      return;
    }
    casca.vaiSecao(id);
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => unawaited(abre(i)))
      ..scheduleFrame();
  }

  @override
  List<List<Comando>> get comandos {
    final s = _quadro?.selecao;
    final tem = s != null && !s.vazia, um = s?.unico;
    return [
      [
        Comando(rotulo: 'Recortar', icone: Icones.recortar, aoTocar: tem ? recorta : null),
        Comando(rotulo: 'Copiar', icone: Icones.copiar, aoTocar: tem ? copia : null),
        Comando(rotulo: 'Colar', icone: Icones.colar, aoTocar: loja.prancheta != null ? cola : null),
        Comando(rotulo: 'Renomear', icone: Icones.renomear, aoTocar: um != null ? renomeia : null),
        Comando(rotulo: 'Excluir', icone: Icones.excluir, perigo: true, aoTocar: tem ? exclui : null),
        Comando(
          rotulo: 'Visualizar (Espaço)',
          texto: 'Visualizar',
          icone: Icones.olho,
          aoTocar: um != null && !um.ehPasta ? visualiza : null,
        ),
      ],
      [
        Comando(
          rotulo: 'Classificar',
          texto: switch (loja.crescente) {
            null => 'Classificar',
            true => 'A–Z',
            false => 'Z–A',
          },
          icone: Icones.classificar,
          opcoes: [
            for (final (n, v) in const [('Nome (A–Z)', true), ('Nome (Z–A)', false)])
              Opcao(n, () => loja.mudaTela(crescente: v), marcada: loja.crescente == v),
          ],
        ),
        Comando(
          rotulo: 'Filtrar',
          texto: loja.filtro == FiltroArquivos.tudo ? 'Filtrar' : loja.filtro.rotulo,
          icone: Icones.filtrar,
          opcoes: [
            for (final f in FiltroArquivos.values)
              Opcao(f.rotulo, () => _filtra(f), marcada: loja.filtro == f),
          ],
        ),
        Comando(
          rotulo: 'Alternar grade e lista',
          texto: '',
          icone: loja.grade ? Icones.grade : Icones.casca50,
          aoTocar: () => loja.mudaTela(grade: !loja.grade),
        ),
      ],
    ];
  }

  void _filtra(FiltroArquivos f) {
    _quadro?.selecao.limpa();
    loja.mudaTela(filtro: f);
  }

  @override
  List<Comando> get comandosDireita => [
    Comando(
      rotulo: 'Propriedades',
      icone: Icones.propriedades,
      aceso: loja.propriedades,
      aoTocar: () => loja.mudaTela(propriedades: !loja.propriedades),
    ),
  ];

  @override
  List<AcaoNovo> get acoesNovo => [
    AcaoNovo('Pasta', Icones.pasta, _noLugar(novaPasta)),
    if (escolheArquivos != null) AcaoNovo('Arquivo', Icones.arquivo, _noLugar(() => unawaited(_escolhe()))),
  ];

  /// Vindo de outra seção, primeiro mostra os arquivos.
  void Function(Rect) _noLugar(VoidCallback f) => (_) {
    if (casca.secao == this) return f();
    casca.vaiSecao(id);
    WidgetsBinding.instance.addPostFrameCallback((_) => f());
  };

  Future<void> _escolhe() async => enviaArquivos(await escolheArquivos!());

  // ---- ações sobre o que está escolhido
  List<String> get _ids => [for (final i in _quadro!.selecao.itens) i.id];

  void recorta() => loja.copia(_ids, corta: true);
  void copia() => loja.copia(_ids, corta: false);

  Future<void> cola() async {
    final q = _quadro!;
    _escolheTodos(q, await loja.cola(q.pasta));
  }

  void renomeia() => _quadro!.renomeia();

  Future<void> exclui() async {
    final q = _quadro!;
    if (q.selecao.vazia) return;
    final foram = await loja.exclui(_ids);
    q.selecao.tira([for (final i in foram) i.id]);
  }

  void visualiza() {
    if (_quadro!.selecao.unico case final i? when !i.ehPasta) unawaited(abre(i));
  }

  /// O que acabou de chegar fica escolhido, com o primeiro à vista.
  void _escolheTodos(QuadroArquivos q, List<ItemArquivo> novos) {
    if (novos.isEmpty) return;
    unawaited(
      q.revela(novos.first.id).then((_) {
        if (novos.length > 1) q.selecao.poe({for (final i in novos) i.id: i});
      }),
    );
  }

  /// Entra na pasta ou abre o arquivo no visualizador. [de]: onde o item está
  /// na janela, para a animação nascer dali.
  Future<void> abre(ItemArquivo i, {Rect? de}) async {
    if (!i.ehPasta) {
      _tela?.visualiza(i, de);
      return;
    }
    final q = _quadro!;
    if (casca.saida.value != null) return;
    List<Passo> para = [...casca.aba.lugar, Passo(i.id, i.nome)];
    if (i.pai != q.pasta) {
      try {
        para = [for (final p in await nucleo.arquivos.trilha(loja.fonte, i.id)) Passo(p.id, p.nome)];
      } on ErroNucleo catch (e) {
        loja.recado.value = e.mensagem;
        return;
      }
    }
    casca.vai(para, origem: de?.center);
  }

  Future<void> moveParaPasta(List<ItemArquivo> itens, ItemArquivo pasta) async {
    final q = _quadro!;
    final foram = await loja.move([for (final i in itens) i.id], pasta.id);
    q.selecao.tira([for (final i in foram) i.id]);
  }

  void novaPasta() => _tela?.novaPasta();

  /// Envia arquivos do computador para a pasta à vista (ou para [pasta]).
  Future<void> enviaArquivos(List<String> caminhos, {ItemArquivo? pasta}) async {
    if (caminhos.isEmpty) return;
    final q = _quadro!;
    final novos = await loja.envia(caminhos, pasta?.id ?? q.pasta);
    if (pasta == null) _escolheTodos(q, novos);
  }

  /// Arquivos do sistema passando por cima da janela, em coordenadas dela.
  /// Nulo: saíram.
  void sobrevoa(Offset? em) => _tela?.sobrevoa(em);

  /// Arquivos do sistema soltos na janela: vão para a pasta sob o ponteiro ou
  /// para a que está aberta.
  Future<void> soltaArquivos(List<String> caminhos, {Offset? em}) {
    final alvo = em == null ? null : _tela?.pastaEm(em);
    _tela?.sobrevoa(null);
    return enviaArquivos(caminhos, pasta: alvo);
  }

  // ---- teclado
  @override
  Map<ShortcutActivator, VoidCallback> get atalhos {
    final q = _quadro;
    if (q == null) return const {};
    void entra() {
      final i = q.selecao.unico;
      if (i != null) unawaited(abre(i, de: _tela?.caixaDe(q.selecao.cursor)));
    }

    SingleActivator t(LogicalKeyboardKey k, {bool ctrl = false, bool shift = false, bool alt = false}) =>
        SingleActivator(k, control: ctrl, shift: shift, alt: alt);
    final setas = {
      LogicalKeyboardKey.arrowLeft: AxisDirection.left,
      LogicalKeyboardKey.arrowRight: AxisDirection.right,
      LogicalKeyboardKey.arrowUp: AxisDirection.up,
      LogicalKeyboardKey.arrowDown: AxisDirection.down,
    };
    final s = q.selecao;
    return {
      for (final MapEntry(:key, :value) in setas.entries) ...{
        t(key): () => q.anda(value),
        t(key, shift: true): () => q.anda(value, ate: true),
      },
      for (final sh in const [false, true]) ...{
        t(LogicalKeyboardKey.home, shift: sh): () => q.vaiPara(0, ate: sh),
        t(LogicalKeyboardKey.end, shift: sh): () => q.vaiPara(q.quantos - 1, ate: sh),
        t(LogicalKeyboardKey.pageUp, shift: sh): () => q.anda(AxisDirection.up, ate: sh, vezes: q.porTela),
        t(LogicalKeyboardKey.pageDown, shift: sh): () => q.anda(AxisDirection.down, ate: sh, vezes: q.porTela),
      },
      if (s.unico != null) ...{
        t(LogicalKeyboardKey.enter): entra,
        t(LogicalKeyboardKey.numpadEnter): entra,
        t(LogicalKeyboardKey.space): entra,
        t(LogicalKeyboardKey.f2): renomeia,
      },
      if (!s.vazia) ...{
        t(LogicalKeyboardKey.delete): () => unawaited(exclui()),
        t(LogicalKeyboardKey.keyC, ctrl: true): copia,
        t(LogicalKeyboardKey.keyX, ctrl: true): recorta,
        t(LogicalKeyboardKey.contextMenu): () => _tela?.menuNoCursor(),
        t(LogicalKeyboardKey.f10, shift: true): () => _tela?.menuNoCursor(),
      },
      if (loja.prancheta != null) t(LogicalKeyboardKey.keyV, ctrl: true): () => unawaited(cola()),
      t(LogicalKeyboardKey.keyA, ctrl: true): () => unawaited(q.tudo()),
      t(LogicalKeyboardKey.escape): () => q.larga != null ? q.larga!() : s.limpa(),
      t(LogicalKeyboardKey.backspace): _sobe,
      t(LogicalKeyboardKey.arrowLeft, alt: true): casca.voltar,
      t(LogicalKeyboardKey.arrowRight, alt: true): casca.avancar,
    };
  }

  void _sobe() {
    final l = casca.aba.lugar;
    if (l.isNotEmpty) casca.vai(l.sublist(0, l.length - 1));
  }

  @override
  void dispose() {
    if (_abaDaBusca != null) casca.removeListener(_mudouCasca);
    loja.removeListener(notifyListeners);
    for (final q in _quadros.values) {
      q.dispose();
    }
    peles.dispose();
    super.dispose();
  }
}
