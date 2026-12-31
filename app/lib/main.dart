import 'dart:async';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'casca/casca.dart';
import 'comum/comum.dart';
import 'dados/anexos.dart';
import 'entrar/porta.dart';
import 'montagem.dart';
import 'nucleo/nucleo.dart';
import 'secoes/calendario/avisos.dart';

/// `--pasta=<caminho>`: Arquivos mostra uma pasta deste aparelho no lugar do
/// servidor. `--dados=<caminho>`: onde guardar banco e cache. `--mostra`: dados
/// de exemplo, só na memória.
Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  PaintingBinding.instance.imageCache.maximumSizeBytes = 40 << 20;
  String? opcao(String nome) => args
      .where((a) => a.startsWith('--$nome='))
      .map((a) => a.substring(nome.length + 3))
      .firstOrNull;

  final Montagem m;
  try {
    final nucleo = args.contains('--mostra')
        ? await nucleoDeMostra()
        : await abreNucleo(pasta: opcao('dados'));
    var fonte = Arquivos.servidor;
    if (opcao('pasta') case final p?) {
      fonte = (await nucleo.arquivos.abrePasta(p)).id;
    }
    m = Montagem(
      nucleo,
      fonte: fonte,
      avisos: Platform.isWindows ? AvisosDoWindows() : null,
      anexos: await Anexos.abre(opcao('dados')),
      escolheArquivos: () async => [
        ...?(await FilePicker.platform.pickFiles(
          allowMultiple: true,
        ))?.paths.nonNulls,
      ],
      escolhePdf: () async => (await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      ))?.paths.firstOrNull,
      escolheImagem: () async => (await FilePicker.platform.pickFiles(
        type: FileType.image,
      ))?.paths.firstOrNull,
    );
  } on Object catch (e) {
    stderr.writeln('$e');
    await JanelaSistema.abre();
    return runApp(SemDados(e is ErroNucleo ? e.mensagem : '$e'));
  }
  final janela = await JanelaSistema.abre();
  await janela.aoFechar(m.fecha);
  runApp(
    MeuDrive(
      controle: m.controle,
      janela: janela,
      // Dados de exemplo e pasta deste PC não têm conta.
      entrada: args.contains('--mostra') || opcao('pasta') != null
          ? null
          : m.nucleo,
      porCima: (casca) => DropTarget(
        enable: true,
        onDragEntered: (d) => _soArquivos(m, () => m.arquivos.sobrevoa(d.globalPosition)),
        onDragUpdated: (d) => _soArquivos(m, () => m.arquivos.sobrevoa(d.globalPosition)),
        onDragExited: (_) => m.arquivos.sobrevoa(null),
        onDragDone: (d) => _soArquivos(
          m,
          () => unawaited(
            m.arquivos.soltaArquivos([
              for (final f in d.files) f.path,
            ], em: d.globalPosition),
          ),
        ),
        child: casca,
      ),
    ),
  );
}

void _soArquivos(Montagem m, VoidCallback f) {
  if (m.controle.secao == m.arquivos) f();
}

/// A raiz: textos, atalhos do sistema, menus por cima e a casca.
class MeuDrive extends StatelessWidget {
  const MeuDrive({
    super.key,
    required this.controle,
    required this.janela,
    this.porCima,
    this.entrada,
  });
  final ControleCasca controle;
  final Janela janela;
  final Widget Function(Widget casca)? porCima;

  /// Com ele, sem sessão a tela de entrar vem antes da casca.
  final Nucleo? entrada;

  @override
  Widget build(BuildContext context) {
    final casca = Casca(controle: controle, janela: janela);
    final app = porCima?.call(casca) ?? casca;
    return _Raiz(
      entrada == null
          ? app
          : PortaDeEntrada(nucleo: entrada!, janela: janela, child: app),
    );
  }
}

/// O banco não abriu: melhor dizer do que fingir que está tudo vazio.
class SemDados extends StatelessWidget {
  const SemDados(this.erro, {super.key});
  final String erro;

  @override
  Widget build(BuildContext context) => _Raiz(
    ColoredBox(
      color: const Color(0xffe8e9ed),
      child: Center(
        child: Text(
          'Não foi possível abrir os seus dados.\n$erro',
          textAlign: TextAlign.center,
        ),
      ),
    ),
  );
}

class _Raiz extends StatelessWidget {
  const _Raiz(this.child);
  final Widget child;

  @override
  Widget build(BuildContext context) => WidgetsApp(
    title: 'Meu Drive',
    color: const Color(0xffe8e9ed),
    debugShowCheckedModeBanner: false,
    locale: const Locale('pt', 'BR'),
    supportedLocales: const [Locale('pt', 'BR')],
    localizationsDelegates: const [
      GlobalWidgetsLocalizations.delegate,
      // ignore: deprecated_member_use
      GlobalCupertinoLocalizations.delegate,
    ],
    textStyle: figtree(14),
    pageRouteBuilder: <T>(ajustes, monta) => PageRouteBuilder<T>(
      settings: ajustes,
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (c, _, _) => monta(c),
    ),
    home: ScrollConfiguration(
      behavior: const RolagemDoDesign(),
      child: child,
    ),
  );
}
