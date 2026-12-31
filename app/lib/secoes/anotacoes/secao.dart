import 'dart:async';

import 'dart:ui' show AppExitResponse;

import 'package:flutter/widgets.dart';

import '../../casca/casca.dart';
import '../../comum/icones.dart';
import '../../dados/anotacoes.dart';
import 'lateral.dart';
import 'navega.dart';
import 'pagina.dart';
import 'pecas.dart';

/// A seção Anotações: a estante, as notas rápidas, os cadernos e a árvore na
/// barra do app.
class SecaoAnotacoes extends Secao with WidgetsBindingObserver {
  SecaoAnotacoes(this.loja, {this.apoio = const ApoioNotas()}) {
    loja.addListener(_mudou);
    loja.texto.addListener(_mudou);
    WidgetsBinding.instance.addObserver(this);
  }

  final LojaAnotacoes loja;
  final ApoioNotas apoio;

  /// Onde cada aba está: a nota aberta, o caderno e os ramos da árvore.
  late final _navega = PorAba<NavegaNotas>((_) => NavegaNotas(loja)..addListener(_mudou), (n) => n.dispose());

  /// O da aba à vista.
  NavegaNotas get navega => _navega.de(moldura.aba);

  /// Chame uma vez, depois de criar o controle da moldura.
  void liga(ControleCasca c) => unawaited(loja.carrega());

  String _ultimo = '';
  void _mudou() {
    final t = moldura.abas.map(titulo).join('\n');
    if (_ultimo == t) return;
    _ultimo = t;
    notifyListeners();
  }

  /// O app foi para trás ou vai fechar: grava já.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) unawaited(loja.grava());
  }

  @override
  Future<AppExitResponse> didRequestAppExit() async {
    await loja.grava();
    return AppExitResponse.exit;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    loja.removeListener(_mudou);
    loja.texto.removeListener(_mudou);
    _navega.solta();
    super.dispose();
  }

  @override
  String get id => 'anotacoes';
  @override
  String get nome => 'Anotações';
  @override
  DadoIcone get icone => Icones.nota;
  @override
  String titulo(Aba a) => loja.nota(_navega.de(a).aberta)?.nome ?? nome;

  @override
  Widget pagina(BuildContext context, Aba aba) => PaginaNotas(navega: _navega.de(aba), apoio: apoio);

  @override
  void fechouAba(Aba aba) => _navega.fecha(aba);

  @override
  void denovo() => navega.tela?.vai(const Onde.casa());

  @override
  bool get lateralRola => true;
  @override
  Widget lateral(BuildContext context) => ArvoreNotas(navega: navega, aoIr: vai, aoAbrir: abre);

  void vai(Onde q) => _aqui((t) => t.vai(q));

  /// Abre a nota [id], vindo de qualquer seção (busca, evento do calendário).
  void abre(String id) => _aqui((t) => t.abre(id));

  /// Vindo de outra seção, primeiro mostra as anotações.
  void _aqui(void Function(TelaDasNotas t) f) {
    if (moldura.secao != this) moldura.vaiSecao(id);
    final t = navega.tela;
    if (t != null && moldura.secao == this && loja.pronta) return f(t);
    WidgetsBinding.instance.addPostFrameCallback((_) => navega.tela == null ? null : f(navega.tela!));
  }

  @override
  int get lugarNoNovo => 1;
  @override
  List<AcaoNovo> get acoesNovo => [
    AcaoNovo('Nota', Icones.nota, (_) => _aqui((t) => t.nova())),
    AcaoNovo('Nota rápida', Icones.notaRapida, (_) => _aqui((t) => t.nova(rapida: true))),
    AcaoNovo('Caderno', Icones.caderno, (_) => _aqui((t) => t.criaCaderno())),
  ];
}
