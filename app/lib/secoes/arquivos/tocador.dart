import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

/// Toca um vídeo ou som. A tela só conhece esta porta; nada do motor é
/// carregado antes de [Tocador.abre].
abstract class Tocador {
  /// Trocável nos testes.
  static Tocador Function(String caminho, {required bool video}) abre = _TocadorMpv.new;

  final tocando = ValueNotifier(false);

  /// 0 a 1.
  final parte = ValueNotifier(0.0);
  final duracao = ValueNotifier(Duration.zero);

  /// A imagem do vídeo; nula para som.
  Widget? imagem(BoxFit ajuste);
  void alterna();
  void leva(double parte);

  @mustCallSuper
  void dispose() {
    tocando.dispose();
    parte.dispose();
    duracao.dispose();
  }
}

class _TocadorMpv extends Tocador {
  _TocadorMpv(String caminho, {required bool video}) {
    MediaKit.ensureInitialized();
    _tela = video ? VideoController(_p) : null;
    _ouve = [
      _p.stream.playing.listen((v) => tocando.value = v),
      _p.stream.duration.listen((v) => duracao.value = v),
      _p.stream.position.listen((v) {
        final t = duracao.value.inMilliseconds;
        parte.value = t == 0 ? 0 : (v.inMilliseconds / t).clamp(0.0, 1.0);
      }),
    ];
    unawaited(_p.open(Media(Uri.file(caminho).toString())));
  }
  late final _p = Player();
  late final VideoController? _tela;
  late final List<StreamSubscription<void>> _ouve;

  @override
  Widget? imagem(BoxFit ajuste) => _tela == null
      ? null
      : Video(controller: _tela, fit: ajuste, controls: NoVideoControls, fill: const Color(0x00000000));

  @override
  void alterna() => unawaited(_p.playOrPause());
  @override
  void leva(double parte) => unawaited(_p.seek(duracao.value * parte));

  @override
  void dispose() {
    for (final s in _ouve) {
      unawaited(s.cancel());
    }
    unawaited(_p.dispose());
    super.dispose();
  }
}

String tempo(Duration d) => '${d.inMinutes}:${'${d.inSeconds % 60}'.padLeft(2, '0')}';
