import 'dart:async';

import 'package:flutter/scheduler.dart';

/// Solta a memória das animações quando a tela para.
///
/// O Impeller guarda cada textura temporária (desfoque, camada com opacidade)
/// por mais quatro quadros depois do último uso. Tela parada não tem quadros,
/// e centenas de MB ficariam presos até o próximo toque. Aqui, pouco depois do
/// último quadro, saem mais alguns iguais, e de novo zero.
class Assenta {
  Assenta._();
  static Assenta? _unico;
  static const _espera = Duration(milliseconds: 400);
  static const _quadros = 6;

  Timer? _relogio;
  int _faltam = 0;

  static void liga() {
    if (_unico != null) return;
    final a = _unico = Assenta._();
    SchedulerBinding.instance.addPersistentFrameCallback(a._quadro);
  }

  void _quadro(Duration _) {
    if (_faltam > 0) {
      _faltam--;
      if (_faltam > 0) _pede();
      return;
    }
    _relogio?.cancel();
    _relogio = Timer(_espera, () {
      _faltam = _quadros;
      SchedulerBinding.instance.scheduleFrame();
    });
  }

  void _pede() => SchedulerBinding.instance.addPostFrameCallback((_) => SchedulerBinding.instance.scheduleFrame());
}
