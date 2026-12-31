// A API nova (nativeapi) ainda não foi provada na máquina do dono; a antiga é a
// ponte mantida pelo próprio pacote.
// ignore_for_file: deprecated_member_use
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:window_manager/legacy.dart';

/// O que a barra do topo pede ao sistema. Avisa quando maximiza ou restaura.
abstract class Janela implements Listenable {
  bool get maximizada;
  void minimiza();
  void alterna();
  void fecha();

  /// Entrega o arraste ao sistema, com o botão do mouse ainda apertado.
  void arrasta();
}

/// A janela de verdade, sem a moldura do sistema.
class JanelaSistema extends ChangeNotifier
    with WindowListener
    implements Janela {
  JanelaSistema._();

  static const ideal = Size(1280, 880);
  static const minima = Size(960, 600);

  /// Chamar antes de `runApp`. A janela só aparece com o primeiro quadro
  /// pronto, sem clarão branco.
  static Future<JanelaSistema> abre({String titulo = 'Meu Drive'}) async {
    WidgetsFlutterBinding.ensureInitialized();
    final j = JanelaSistema._();
    if (!(Platform.isWindows || Platform.isLinux || Platform.isMacOS)) return j;
    await windowManager.ensureInitialized();
    windowManager.addListener(j);
    final tela = WidgetsBinding.instance.platformDispatcher.displays.first;
    final cabe = (tela.size / tela.devicePixelRatio) * .94;
    final tamanho = Size(
      ideal.width.clamp(minima.width, cabe.width.clamp(minima.width, 9999)),
      ideal.height.clamp(minima.height, cabe.height.clamp(minima.height, 9999)),
    );
    await windowManager.waitUntilReadyToShow(
      WindowOptions(
        size: tamanho,
        minimumSize: minima,
        center: true,
        title: titulo,
        titleBarStyle: TitleBarStyle.hidden,
        windowButtonVisibility: false,
        backgroundColor: const Color(0xffe8e9ed),
      ),
      () async {
        await windowManager.show();
        await windowManager.focus();
      },
    );
    j._maximizada = await windowManager.isMaximized();
    return j;
  }

  VoidCallback? _aoFechar;

  /// Quem decide o que acontece ao fechar, por qualquer caminho. A janela só
  /// some com [esconde] e o app só termina com [encerra].
  Future<void> aoFechar(VoidCallback f) async {
    _aoFechar = f;
    await windowManager.setPreventClose(true);
  }

  @override
  void onWindowClose() => _aoFechar?.call();

  /// Abriram o app de novo com este ainda rodando (`windows/runner/instancia`).
  void aoReabrir(VoidCallback f) => const MethodChannel('meu_drive/instancia')
      .setMethodCallHandler((c) async => c.method == 'abre' ? f() : null);

  Future<void> esconde() => windowManager.hide();
  Future<void> encerra() => windowManager.destroy();

  /// Traz a janela para a frente, escondida ou minimizada.
  Future<void> mostra() async {
    if (await windowManager.isMinimized()) await windowManager.restore();
    await windowManager.show();
    await windowManager.focus();
  }

  bool _maximizada = false;
  @override
  bool get maximizada => _maximizada;

  @override
  void minimiza() => windowManager.minimize();
  @override
  void alterna() =>
      _maximizada ? windowManager.unmaximize() : windowManager.maximize();
  @override
  void fecha() => windowManager.close();
  @override
  void arrasta() => windowManager.startDragging();

  @override
  void onWindowMaximize() => _muda(true);
  @override
  void onWindowUnmaximize() => _muda(false);
  void _muda(bool m) {
    if (m == _maximizada) return;
    _maximizada = m;
    notifyListeners();
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
  }
}
