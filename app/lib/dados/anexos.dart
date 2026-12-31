import 'dart:io';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

/// Imagens postas dentro das notas e capas trocadas à mão. Cada uma é copiada
/// para a pasta de dados do app: o original pode sair do lugar.
///
/// A referência guardada é `anexo:<nome>`, sem caminho deste aparelho.
class Anexos {
  Anexos._(this.pasta);
  final Directory pasta;

  static Future<Anexos> abre([String? dados]) async {
    final raiz = dados ?? (await getApplicationSupportDirectory()).path;
    return Anexos._(
      await Directory('$raiz/anexos').create(recursive: true),
    );
  }

  static final _sorte = Random.secure();
  String _nome(String extensao) =>
      '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
      '${_sorte.nextInt(1 << 32).toRadixString(36)}$extensao';

  /// Copia um arquivo escolhido pela pessoa e devolve a referência.
  Future<String> guarda(String caminho) async {
    final ponto = caminho.lastIndexOf('.');
    final barra = caminho.lastIndexOf(RegExp(r'[/\\]'));
    final ext = ponto > barra ? caminho.substring(ponto).toLowerCase() : '';
    final n = _nome(RegExp(r'^\.[a-z0-9]{1,8}$').hasMatch(ext) ? ext : '');
    await File(caminho).copy('${pasta.path}/$n');
    return 'anexo:$n';
  }

  Future<String> guardaBytes(List<int> bytes, String extensao) async {
    final n = _nome(extensao);
    await File('${pasta.path}/$n').writeAsBytes(bytes, flush: true);
    return 'anexo:$n';
  }

  /// O arquivo de uma referência. Nulo se ela não é daqui.
  File? arquivo(String ref) {
    final n = RegExp(r'^anexo:([a-z0-9]+(\.[a-z0-9]{1,8})?)$').firstMatch(ref);
    return n == null ? null : File('${pasta.path}/${n[1]}');
  }

  ImageProvider? imagem(String ref) {
    final a = arquivo(ref);
    return a == null ? null : FileImage(a);
  }
}
