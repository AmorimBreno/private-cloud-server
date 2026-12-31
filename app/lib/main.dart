import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/widgets.dart';

import 'casca/casca.dart';
import 'comum/comum.dart';
import 'secoes/provisoria.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final janela = await JanelaSistema.abre();
  final controle = ControleCasca(
    secoes: [for (final s in Provisoria.todas) s],
    servidor: ValueNotifier(EstadoServidor.desligado),
  );
  runApp(MeuDrive(controle: controle, janela: janela));
}

/// A raiz: textos, atalhos do sistema, menus por cima e a casca.
class MeuDrive extends StatelessWidget {
  const MeuDrive({super.key, required this.controle, required this.janela});
  final ControleCasca controle;
  final Janela janela;

  @override
  Widget build(BuildContext context) => WidgetsApp(
    title: 'Meu Drive',
    color: const Color(0xffe8e9ed),
    debugShowCheckedModeBanner: false,
    locale: const Locale('pt', 'BR'),
    supportedLocales: const [Locale('pt', 'BR')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    textStyle: figtree(14),
    pageRouteBuilder: <T>(ajustes, monta) => PageRouteBuilder<T>(
      settings: ajustes,
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (c, _, _) => monta(c),
    ),
    home: ScrollConfiguration(
      behavior: const RolagemDoDesign(),
      child: Casca(controle: controle, janela: janela),
    ),
  );
}
