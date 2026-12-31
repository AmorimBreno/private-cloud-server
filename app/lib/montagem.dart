import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

import 'casca/casca.dart';
import 'comum/icones_pe.dart';
import 'dados/anexos.dart';
import 'dados/anotacoes.dart';
import 'dados/arquivos.dart';
import 'dados/conexao.dart';
import 'dados/conflitos.dart';
import 'dados/entretenimento.dart';
import 'dados/envios.dart';
import 'dados/pdf_nota.dart';
import 'dados/servidor.dart';
import 'envios/aviso.dart';
import 'envios/painel_envios.dart';
import 'envios/sem_conexao.dart';
import 'nucleo/nucleo.dart';
import 'nucleo/nucleo_falso.dart';
import 'secoes/arquivos/secao.dart';
import 'secoes/anotacoes/exemplos.dart' as nota;
import 'secoes/anotacoes/pecas.dart' show ApoioNotas;
import 'secoes/anotacoes/secao.dart';
import 'secoes/arquivos/exemplos.dart' as arq;
import 'secoes/calendario/avisos.dart';
import 'secoes/calendario/exemplos.dart' as cal;
import 'secoes/calendario/secao.dart';
import 'secoes/entretenimento/exemplos.dart' as ent;
import 'secoes/entretenimento/secao.dart';

/// Tudo em memória, com os dados de mostra. Nada vai para o disco.
Future<Nucleo> nucleoDeMostra() async {
  final n = NucleoFalso(conta: false);
  n.semeia(arq.exemplos(DateTime.now()));
  await nota.gravaExemplos(n);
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
    Future<String?> Function()? escolhePdf,
    Anexos? anexos,
    Avisos? avisos,
  }) {
    /// A imagem escolhida, já copiada para dentro do app.
    Future<String?> guarda() async {
      final c = await escolheImagem!();
      return c == null ? null : anexos!.guarda(c);
    }

    final escolhe = escolheImagem == null || anexos == null ? null : guarda;
    anotacoes = SecaoAnotacoes(
      LojaAnotacoes(nucleo),
      apoio: ApoioNotas(
        escolheImagem: escolhe,
        escolhePdf: escolhePdf == null || anexos == null
            ? null
            : () async {
                final c = await escolhePdf();
                return c == null ? null : paginasDoPdf(c, anexos);
              },
        abreLink: abreLink,
        imagem: anexos?.imagem,
      ),
    );
    envios = LojaEnvios(nucleo);
    conexao = LojaConexao(nucleo);
    conflitos = LojaConflitos(nucleo);
    arquivos = SecaoArquivos(
      LojaArquivos(nucleo, fonte: fonte),
      escolheArquivos: escolheArquivos,
      envios: envios,
      conexao: conexao,
      conflitos: conflitos,
    );
    entretenimento = SecaoEntretenimento(
      LojaEntretenimento(nucleo),
      escolheImagem: escolhe == null
          ? null
          : () async {
              final r = await escolhe();
              return r == null ? null : anexos!.arquivo(r)!.path;
            },
    );
    calendario = SecaoCalendario(
      nucleo,
      obras: entretenimento.loja,
      aoAbrirPagina: abrePagina,
      aoAbrirObra: abreObra,
      aoAbrirLink: abreLink,
      imagem: anexos?.imagem,
      avisos: avisos,
      aoPedirTela: () => controle.vaiSecao(calendario.id),
    );
    servidor = LojaServidor(nucleo);
    controle = ControleCasca(
      secoes: [arquivos, anotacoes, entretenimento, calendario],
      servidor: servidor,
      envios: AcessoPainel(
        rotulo: 'Envios',
        icone: IconesPe.envios,
        largura: PainelEnvios.largura,
        painel: (_) => PainelEnvios(loja: envios),
        selo: envios.selo,
      ),
      aviso: AcessoAviso(
        aviso: AvisoDaConexao(conexao, conflitos),
        rotulo: 'Conexão',
        largura: PainelSemConexao.largura,
        painel: (_) => PainelSemConexao(loja: conexao, servidor: servidor),
      ),
    );
    arquivos.liga(controle);
    anotacoes.liga(controle);
  }

  /// Leva para Anotações e abre a página.
  void abrePagina(String id) {
    controle.vaiSecao(anotacoes.id);
    anotacoes.abre(id);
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

  /// Só web, e-mail e telefone saem do app.
  static void abreLink(String endereco) {
    final u = Uri.tryParse(
      RegExp(r'^(https?://|mailto:|tel:)').hasMatch(endereco)
          ? endereco
          : 'https://$endereco',
    );
    if (u == null || (u.host.isEmpty && u.path.isEmpty)) return;
    unawaited(launchUrl(u, mode: LaunchMode.externalApplication));
  }

  /// Termina o que falta gravar e fecha o banco.
  Future<void> fecha() async {
    await anotacoes.loja.grava();
    await entretenimento.loja.guardado();
    await nucleo.fecha();
  }

  final Nucleo nucleo;
  late final LojaEnvios envios;
  late final LojaConexao conexao;
  late final LojaConflitos conflitos;
  late final SecaoArquivos arquivos;
  late final SecaoAnotacoes anotacoes;
  late final SecaoEntretenimento entretenimento;
  late final SecaoCalendario calendario;
  late final LojaServidor servidor;
  late final ControleCasca controle;
}
