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
    navega.addListener(_mudou);
    loja.addListener(_mudou);
    loja.texto.addListener(_mudou);
    WidgetsBinding.instance.addObserver(this);
  }

  final LojaAnotacoes loja;
  final ApoioNotas apoio;
  late final navega = NavegaNotas(loja);
  late final ControleCasca casca;
  final _pagina = GlobalKey<PaginaNotasState>();

  /// Chame uma vez, depois de criar o controle da moldura.
  void liga(ControleCasca c) {
    casca = c;
    unawaited(loja.carrega());
  }

  String _ultimo = '';
  void _mudou() {
    if (_ultimo == titulo) return;
    _ultimo = titulo;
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
    navega.removeListener(_mudou);
    loja.removeListener(_mudou);
    loja.texto.removeListener(_mudou);
    navega.dispose();
    super.dispose();
  }

  @override
  String get id => 'anotacoes';
  @override
  String get nome => 'Anotações';
  @override
  DadoIcone get icone => Icones.nota;
  @override
  String get titulo => loja.nota(navega.aberta)?.nome ?? nome;

  @override
  Widget pagina(BuildContext context, Aba aba) => PaginaNotas(key: _pagina, navega: navega, apoio: apoio);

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
    if (casca.secao != this) casca.vaiSecao(id);
    final t = navega.tela;
    if (t != null && casca.secao == this && loja.pronta) return f(t);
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
