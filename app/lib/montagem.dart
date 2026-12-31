import 'casca/casca.dart';
import 'dados/arquivos.dart';
import 'dados/entretenimento.dart';
import 'dados/servidor.dart';
import 'nucleo/nucleo.dart';
import 'nucleo/nucleo_falso.dart';
import 'secoes/arquivos/secao.dart';
import 'secoes/arquivos/exemplos.dart' as arq;
import 'secoes/entretenimento/exemplos.dart' as ent;
import 'secoes/entretenimento/secao.dart';

/// `--dart-define=EXEMPLOS=true`: abre com os dados de mostra do design.
const comExemplos = bool.fromEnvironment('EXEMPLOS');

/// Tudo em memória, com os dados de mostra. Nada vai para o disco.
Future<Nucleo> nucleoDeMostra() async {
  final n = NucleoFalso(conta: false);
  n.semeia(arq.exemplos(DateTime.now()));
  await ent.gravaExemplos(n);
  return n;
}

/// Liga o núcleo às lojas, as lojas às seções e as seções à casca.
class Montagem {
  Montagem(
    this.nucleo, {
    String fonte = Arquivos.servidor,
    Future<List<String>> Function()? escolheArquivos,
    Future<String?> Function()? escolheImagem,
  }) {
    arquivos = SecaoArquivos(
      LojaArquivos(nucleo, fonte: fonte),
      escolheArquivos: escolheArquivos,
    );
    entretenimento = SecaoEntretenimento(
      LojaEntretenimento(nucleo),
      escolheImagem: escolheImagem,
    );
    servidor = LojaServidor(nucleo);
    controle = ControleCasca(
      secoes: [arquivos, entretenimento],
      servidor: servidor,
    );
    arquivos.liga(controle);
  }

  /// Termina o que falta gravar e fecha o banco.
  Future<void> fecha() async {
    await entretenimento.loja.guardado();
    await nucleo.fecha();
  }

  final Nucleo nucleo;
  late final SecaoArquivos arquivos;
  late final SecaoEntretenimento entretenimento;
  late final LojaServidor servidor;
  late final ControleCasca controle;
}
