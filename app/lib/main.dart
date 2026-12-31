import 'dart:async';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:path_provider/path_provider.dart';

import 'casca/casca.dart';
import 'comum/comum.dart';
import 'dados/ajustes.dart';
import 'dados/anexos.dart';
import 'dados/fechamento.dart';
import 'dados/sistema.dart';
import 'entrar/porta.dart';
import 'montagem.dart';
import 'movimento/assenta.dart';
import 'nucleo/nucleo.dart';
import 'secoes/calendario/avisos.dart';

/// `--pasta=<caminho>`: Arquivos mostra uma pasta deste aparelho no lugar do
/// servidor. `--dados=<caminho>`: onde guardar banco e cache. `--mostra`: dados
/// de exemplo, só na memória.
Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  PaintingBinding.instance.imageCache.maximumSizeBytes = 40 << 20;
  Assenta.liga();
  String? opcao(String nome) => args
      .where((a) => a.startsWith('--$nome='))
      .map((a) => a.substring(nome.length + 3))
      .firstOrNull;

  final Montagem m;
  final mostra = args.contains('--mostra');
  try {
    final nucleo = mostra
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
      ajustes: mostra
          ? Ajustes()
          : await Ajustes.abre(
              opcao('dados') ?? (await getApplicationSupportDirectory()).path,
            ),
      abertura: mostra
          ? AberturaFalsa(true)
          : Platform.isWindows
          ? AberturaComWindows([
              for (final a in args)
                if (a.startsWith('--dados=')) a,
            ])
          : null,
      instalador: mostra ? InstaladorDeMostra(args) : InstaladorDoWindows(),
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
  final fim = Fechamento(
    fila: FilaDeEnvios(m.nucleo),
    continuaEnviando: () => m.ajustes.continuaEnviando,
    esconde: janela.esconde,
    mostra: janela.mostra,
    grava: m.grava,
    guarda: m.fecha,
    encerra: janela.encerra,
    prepara: m.atualizacao.aoFechar,
  );
  janela.aoReabrir(() => unawaited(fim.abre()));
  await janela.aoFechar(() => unawaited(fim.fecha()));
  m.central?.aoPedirJanela = () => unawaited(fim.abre());
  m.atualizacao.encerra = fim.encerraCom;
  if (!mostra) m.atualizacao.vigia();
  runApp(
    MeuDrive(
      controle: m.controle,
      janela: janela,
      ajustes: m.ajustes,
      // Dados de exemplo e pasta deste PC não têm conta.
      entrada: mostra || opcao('pasta') != null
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
    this.ajustes,
    this.porCima,
    this.entrada,
  });
  final ControleCasca controle;
  final Janela janela;

  /// Escolhe os efeitos. Sem eles valem os completos.
  final Ajustes? ajustes;
  final Widget Function(Widget casca)? porCima;

  /// Com ele, sem sessão a tela de entrar vem antes da casca.
  final Nucleo? entrada;

  @override
  Widget build(BuildContext context) {
    final casca = Casca(controle: controle, janela: janela);
    final app = porCima?.call(casca) ?? casca;
    final tudo = entrada == null
        ? app
        : PortaDeEntrada(nucleo: entrada!, janela: janela, child: app);
    final a = ajustes;
    return _Raiz(
      a == null
          ? tudo
          : ListenableBuilder(
              listenable: a,
              builder: (_, filho) => Efeitos(leves: a.leves, child: filho!),
              child: tudo,
            ),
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
