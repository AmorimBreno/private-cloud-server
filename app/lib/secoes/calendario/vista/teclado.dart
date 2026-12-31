import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// `:focus-visible`: o anel do foco só aparece para quem anda pelo teclado. No
/// computador o Flutter conta o mouse como teclado, por isso a conta é aqui.
abstract final class PeloTeclado {
  static final vale = ValueNotifier<bool>(false);
  static int _ligados = 0;

  static final _teclas = {
    LogicalKeyboardKey.tab, LogicalKeyboardKey.home, LogicalKeyboardKey.end, //
    LogicalKeyboardKey.pageUp, LogicalKeyboardKey.pageDown, LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.arrowRight,
  };

  static bool _tecla(KeyEvent e) {
    if (e is KeyDownEvent && _teclas.contains(e.logicalKey)) vale.value = true;
    return false;
  }

  static void _toque(PointerEvent e) {
    if (e is PointerDownEvent) vale.value = false;
  }

  static void liga() {
    if (_ligados++ > 0) return;
    HardwareKeyboard.instance.addHandler(_tecla);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_toque);
  }

  static void desliga() {
    if (--_ligados > 0) return;
    HardwareKeyboard.instance.removeHandler(_tecla);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_toque);
    vale.value = false;
  }
}
