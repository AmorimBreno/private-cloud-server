import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/comum/comum.dart';
import 'package:meu_drive/dados/ajustes.dart';
import 'package:meu_drive/dados/atualizacao.dart';
import 'package:meu_drive/dados/sistema.dart';
import 'package:meu_drive/nucleo/nucleo_falso.dart';
import 'package:meu_drive/secoes/ajustes/exemplos.dart';
import 'package:meu_drive/secoes/ajustes/secao.dart';

import '../casca/apoio.dart';

export 'package:flutter/widgets.dart';
export 'package:flutter_test/flutter_test.dart';
export 'package:meu_drive/comum/comum.dart';
export 'package:meu_drive/dados/ajustes.dart';
export 'package:meu_drive/dados/atualizacao.dart';
export 'package:meu_drive/dados/sistema.dart';
export 'package:meu_drive/nucleo/nucleo.dart';
export 'package:meu_drive/nucleo/nucleo_falso.dart';
export 'package:meu_drive/secoes/ajustes/secao.dart';

export '../casca/apoio.dart' show Banca, carregaFonte;

/// Os Ajustes dentro da moldura, com os números das telas aprovadas.
class Palco {
  Palco(this.t);
  final WidgetTester t;
  final nucleo = NucleoFalso();
  final ajustes = Ajustes();
  final abertura = AberturaFalsa(true);
  final instalador = InstaladorFalso();
  late final atualizacao = LojaAtualizacao(nucleo, ajustes, instalador: instalador);
  late final Banca banca;
  late final SecaoAjustes secao;
  final _quadro = GlobalKey();

  Future<void> monta([Subtela tela = Subtela.geral, bool calmo = true]) async {
    t.view
      ..devicePixelRatio = 2
      ..physicalSize = const Size(2560, 1760);
    addTearDown(t.view.reset);
    semeia(nucleo);
    nucleo.atualizacoes.anda = false;
    banca = Banca(
      extras: [
        secao = SecaoAjustes(nucleo, ajustes: ajustes, atualizacao: atualizacao, abertura: abertura, servidor: ValueNotifier(servidorExemplo)),
      ],
    );
    addTearDown(atualizacao.dispose);
    await t.pumpWidget(
      RepaintBoundary(
        key: _quadro,
        child: ListenableBuilder(
          listenable: ajustes,
          builder: (_, filho) => Efeitos(leves: ajustes.leves, child: filho!),
          child: banca.app(calmo: calmo),
        ),
      ),
    );
    banca.controle.vaiSecao('ajustes');
    secao.mostra(tela);
    await t.pumpAndSettle();
  }

  Finder rotulo(Pattern r) => find.bySemanticsLabel(r);
  Future<void> toca(Pattern r) async {
    await t.tap(rotulo(r).last);
    await t.pumpAndSettle();
  }

  bool ligado(String r) => t.widget<Interruptor>(find.byWidgetPredicate((w) => w is Interruptor && w.rotulo == r)).ligado;

  /// Com `SAIDA` definida, grava a janela para comparar com a tela aprovada.
  Future<void> foto(String nome) async {
    expect(t.takeException(), isNull);
    final saida = Platform.environment['SAIDA'];
    if (saida == null) return;
    await t.runAsync(() async {
      final r = _quadro.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final d = await (await r.toImage(pixelRatio: 2)).toByteData(format: ui.ImageByteFormat.png);
      File('$saida/$nome.png').writeAsBytesSync(d!.buffer.asUint8List());
    });
  }
}
