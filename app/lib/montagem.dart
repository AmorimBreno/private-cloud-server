import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

import 'casca/casca.dart';
import 'dados/arquivos.dart';
import 'dados/entretenimento.dart';
import 'dados/servidor.dart';
import 'nucleo/nucleo.dart';
import 'nucleo/nucleo_falso.dart';
import 'secoes/arquivos/secao.dart';
import 'secoes/arquivos/exemplos.dart' as arq;
import 'secoes/calendario/exemplos.dart' as cal;
import 'secoes/calendario/secao.dart';
import 'secoes/entretenimento/exemplos.dart' as ent;
import 'secoes/entretenimento/secao.dart';

/// `--dart-define=EXEMPLOS=true`: abre com os dados de mostra do design.
const comExemplos = bool.fromEnvironment('EXEMPLOS');

/// Tudo em memória, com os dados de mostra. Nada vai para o disco.
Future<Nucleo> nucleoDeMostra() async {
  final n = NucleoFalso(conta: false);
  n.semeia(arq.exemplos(DateTime.now()));
  await ent.gravaExemplos(n);
  await cal.gravaExemplosDaAgenda(n);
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
    calendario = SecaoCalendario(
      nucleo,
      obras: entretenimento.loja,
      aoAbrirObra: abreObra,
      aoAbrirLink: abreLink,
    );
    servidor = LojaServidor(nucleo);
    controle = ControleCasca(
      secoes: [arquivos, entretenimento, calendario],
      servidor: servidor,
    );
    arquivos.liga(controle);
  }

  /// Leva para Entretenimento e abre a ficha da obra.
  void abreObra(String id) {
    controle.vaiSecao(entretenimento.id);
    void tenta(int vezes) {
      final t = entretenimento.tela;
      if (t != null) return t.abre(id);
      if (vezes == 0) return;
      WidgetsBinding.instance.addPostFrameCallback((_) => tenta(vezes - 1));
      WidgetsBinding.instance.scheduleFrame();
    }

    tenta(30);
  }

  /// Só endereços da web saem para o navegador.
  static void abreLink(String endereco) {
    final u = Uri.tryParse(
      endereco.contains('://') ? endereco : 'https://$endereco',
    );
    if (u == null || !(u.isScheme('http') || u.isScheme('https'))) return;
    unawaited(launchUrl(u, mode: LaunchMode.externalApplication));
  }

  /// Termina o que falta gravar e fecha o banco.
  Future<void> fecha() async {
    await entretenimento.loja.guardado();
    await nucleo.fecha();
  }

  final Nucleo nucleo;
  late final SecaoArquivos arquivos;
  late final SecaoEntretenimento entretenimento;
  late final SecaoCalendario calendario;
  late final LojaServidor servidor;
  late final ControleCasca controle;
}
