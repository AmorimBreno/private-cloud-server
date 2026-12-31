import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../casca/controle.dart' show Aba;
import '../../casca/secao.dart';
import '../../comum/icones.dart';
import '../../dados/calendario.dart';
import '../../dados/entretenimento.dart' show LojaEntretenimento;
import '../../nucleo/nucleo.dart';
import 'cartoes/base.dart' show Ligacoes;
import 'avisos.dart';
import 'vista/casca.dart';
import 'vista/controle.dart';
import 'vista/lado.dart';

/// O Calendário na moldura do app.
///
/// [aoAbrirPagina], [aoAbrirObra] e [aoAbrirLink] ligam às outras seções; o
/// que vier nulo não tem botão.
class SecaoCalendario extends Secao {
  /// [avisos] mostra os lembretes na hora; tocar num deles chama [aoPedirTela],
  /// que traz esta seção, e abre o evento. [imagem] resolve as fotos guardadas.
  SecaoCalendario(
    Nucleo nucleo, {
    LojaEntretenimento? obras,
    this.aoAbrirPagina,
    this.aoAbrirObra,
    this.aoAbrirLink,
    this.imagem,
    Avisos? avisos,
    this.aoPedirTela,
  })
    : loja = LojaCalendario(nucleo, obras: obras) {
    c = ControleCalendario(loja)..aoAbrirPagina = aoAbrirPagina;
    c.addListener(notifyListeners);
    loja.carrega();
    if (avisos == null) return;
    avisos.aoTocar = abreEvento;
    vigia = VigiaDeLembretes(loja, avisos);
  }

  VigiaDeLembretes? vigia;
  final VoidCallback? aoPedirTela;
  final ImageProvider? Function(String ref)? imagem;

  /// Traz a seção para a frente, vai ao dia e abre o evento.
  void abreEvento(String id) {
    aoPedirTela?.call();
    // a seção pode estar sendo montada agora
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (loja.evento(id) case final e?) c.busca(e);
      })
      ..scheduleFrame();
  }

  final LojaCalendario loja;
  late final ControleCalendario c;
  final void Function(String id)? aoAbrirPagina, aoAbrirObra, aoAbrirLink;

  @override
  String get id => 'calendario';
  @override
  String get nome => 'Calendário';
  @override
  DadoIcone get icone => Icones.calendario;
  @override
  bool get lateralRola => true;

  @override
  Widget pagina(BuildContext context, Aba aba) => CascaDoCalendario(
    c,
    ligacoes: (f) => Ligacoes(
      aoAbrirPagina: aoAbrirPagina,
      aoAbrirObra: aoAbrirObra,
      aoAbrirLink: aoAbrirLink,
      imagem: imagem,
      child: f,
    ),
  );

  @override
  Widget lateral(BuildContext context) => LadoDoCalendario(c);

  /// Tocar de novo no item da barra volta para hoje.
  @override
  void denovo() => c.hoje();

  @override
  List<AcaoNovo> get acoesNovo => [AcaoNovo('Evento', Icones.tipoEvento, (_) => c.nova())];
  @override
  int get lugarNoNovo => 2;

  @override
  Map<ShortcutActivator, VoidCallback> get atalhos => {
    const SingleActivator(LogicalKeyboardKey.keyM): () => c.vai(vista: Vista.mes),
    const SingleActivator(LogicalKeyboardKey.keyS): () => c.vai(vista: Vista.semana),
    const SingleActivator(LogicalKeyboardKey.keyD): () => c.vai(vista: Vista.dia),
    const SingleActivator(LogicalKeyboardKey.keyA): () => c.vai(vista: Vista.agenda),
    const SingleActivator(LogicalKeyboardKey.keyT): c.hoje,
    const SingleActivator(LogicalKeyboardKey.keyN): c.nova,
    const SingleActivator(LogicalKeyboardKey.keyC): c.nova,
    const CharacterActivator('/'): () => c.buscando.value = true,
    const SingleActivator(LogicalKeyboardKey.arrowLeft): c.anterior,
    const SingleActivator(LogicalKeyboardKey.arrowRight): c.seguinte,
    const SingleActivator(LogicalKeyboardKey.arrowDown): () => c.viva?.foca(),
    const SingleActivator(LogicalKeyboardKey.enter): () => c.viva?.foca(),
  };

  @override
  void dispose() {
    vigia?.dispose();
    c
      ..removeListener(notifyListeners)
      ..dispose();
    loja.dispose();
    super.dispose();
  }
}
