import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../dados/arquivos.dart';
import 'documentos.dart';
import 'tocador.dart';

/// Um arquivo aberto no visualizador: pega o caminho, lê o que for preciso e
/// solta tudo quando a pessoa passa para outro.
class Aberto extends ChangeNotifier {
  Aberto(this.loja, this.item) {
    if (ehImagem) {
      _mede();
    } else {
      unawaited(_abre());
    }
  }

  final LojaArquivos loja;
  final ItemArquivo item;

  bool get ehImagem => item.tipo == TipoItem.imagem;
  bool get ehVideo => item.tipo == TipoItem.video;
  bool get ehAudio => item.tipo == TipoItem.audio;

  /// Foto: mostra o arquivo inteiro no lugar da cópia reduzida.
  bool get original => _original;
  bool _original = false;
  int? tamanhoReduzida;

  bool buscando = false;
  String erro = '';
  String? caminho;
  Conteudo? conteudo;
  PdfDocument? pdf;
  Tocador? tocador;
  PedidoMiniatura? _pedido;
  bool _fim = false;

  /// O maior lado da cópia reduzida.
  static const reduzida = 1280;

  void _mede() {
    final p = _pedido = loja.nucleo.miniaturas.pede(item.fonte, item.id, lado: reduzida, prioridade: 2);
    unawaited(
      p.pronta.then((m) {
        if (_fim || m == null) return;
        tamanhoReduzida = m.bytes.length;
        notifyListeners();
      }, onError: (_) {}),
    );
  }

  void escolhe({required bool original}) {
    if (_original == original) return;
    _original = original;
    notifyListeners();
    if (original && caminho == null) unawaited(_abre());
  }

  Future<void> _abre() async {
    if (buscando) return;
    buscando = true;
    try {
      final c = await loja.nucleo.arquivos.abre(item.fonte, item.id, baixa: true);
      if (_fim) return;
      if (item.tipo == TipoItem.pdf) {
        await pdfrxFlutterInitialize();
        final d = await PdfDocument.openFile(c);
        if (_fim) return unawaited(d.dispose());
        pdf = d;
      } else if (ehVideo || ehAudio) {
        tocador = Tocador.abre(c, video: ehVideo);
      } else if (!ehImagem) {
        conteudo = await leDocumento(item, c);
      }
      caminho = c;
    } on ErroNucleo catch (e) {
      erro = e.mensagem;
      _original = false;
    } on Object {
      conteudo = const SemVista();
    }
    if (_fim) return;
    buscando = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _fim = true;
    _pedido?.cancela();
    tocador?.dispose();
    unawaited(pdf?.dispose());
    super.dispose();
  }
}
