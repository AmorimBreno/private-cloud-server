import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'nucleo.dart';

/// Miniatura do núcleo como imagem do Flutter. Se ninguém mais olha para ela
/// antes de ficar pronta, o pedido é cancelado: rolar rápido não acumula fila.
@immutable
class ImagemMiniatura extends ImageProvider<ImagemMiniatura> {
  const ImagemMiniatura(this.nucleo, this.fonte, this.id, {required this.lado, this.versao = '', this.prioridade = 0});

  ImagemMiniatura.de(this.nucleo, ItemArquivo item, {required this.lado, this.prioridade = 0})
    : fonte = item.fonte,
      id = item.id,
      versao = item.hash ?? '${item.mudadoEm.millisecondsSinceEpoch}.${item.tamanho}';

  final Nucleo nucleo;
  final String fonte;
  final String id;
  final int lado;

  /// Muda quando o arquivo muda, para a imagem velha não ficar na memória.
  final String versao;
  final int prioridade;

  @override
  Future<ImagemMiniatura> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(ImagemMiniatura key, ImageDecoderCallback decode) {
    final pedido = nucleo.miniaturas.pede(fonte, id, lado: lado, prioridade: prioridade);
    return _Fluxo(pedido, decode, () => PaintingBinding.instance.imageCache.evict(key));
  }

  @override
  bool operator ==(Object other) =>
      other is ImagemMiniatura &&
      other.fonte == fonte &&
      other.id == id &&
      other.lado == lado &&
      other.versao == versao &&
      identical(other.nucleo, nucleo);

  @override
  int get hashCode => Object.hash(fonte, id, lado, versao);
}

class _Fluxo extends MultiFrameImageStreamCompleter {
  _Fluxo(this._pedido, ImageDecoderCallback decode, this._esquece)
    : super(codec: _carrega(_pedido, decode, _esquece), scale: 1);

  final PedidoMiniatura _pedido;
  final VoidCallback _esquece;
  int _ouvintes = 0;
  bool _pronta = false;

  static Future<ui.Codec> _carrega(PedidoMiniatura pedido, ImageDecoderCallback decode, VoidCallback esquece) async {
    final m = await pedido.pronta;
    if (m == null) {
      // Cancelada ou sem miniatura: não fica guardada, para um novo pedido poder tentar.
      scheduleMicrotask(esquece);
      throw const SemMiniatura();
    }
    return decode(await ui.ImmutableBuffer.fromUint8List(m.bytes));
  }

  @override
  void setImage(ImageInfo image) {
    _pronta = true;
    super.setImage(image);
  }

  @override
  void reportError({
    DiagnosticsNode? context,
    required Object exception,
    StackTrace? stack,
    InformationCollector? informationCollector,
    bool silent = false,
  }) {
    _pronta = true;
    if (_ouvintes == 0) return;
    super.reportError(
      context: context,
      exception: exception,
      stack: stack,
      informationCollector: informationCollector,
      silent: silent,
    );
  }

  @override
  void addListener(ImageStreamListener listener) {
    _ouvintes++;
    super.addListener(listener);
  }

  // Enquanto carrega, o próprio cache do Flutter é um dos ouvintes: sobrar um
  // quer dizer que nenhuma tela espera por ela.
  @override
  void removeListener(ImageStreamListener listener) {
    super.removeListener(listener);
    _ouvintes--;
    if (_ouvintes == 1 && !_pronta) {
      _pronta = true;
      _pedido.cancela();
      _esquece();
    }
  }
}

/// O arquivo não tem miniatura: use `errorBuilder` para mostrar o ícone do tipo.
class SemMiniatura implements Exception {
  const SemMiniatura();
}
