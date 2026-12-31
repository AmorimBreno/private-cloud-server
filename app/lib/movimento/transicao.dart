import 'dart:math' as math;

import 'package:flutter/animation.dart';

/// A curva de quase todas as transições do design: `cubic-bezier(.25,1,.5,1)`.
const curvaPadrao = Cubic(.25, 1, .5, 1);

/// Uma transição de CSS: atraso, duração, curva e a regra de reversão.
///
/// Quando o destino volta para onde a transição começou, o CSS encurta a
/// duração na proporção do caminho já andado. Sem isso, passar o ponteiro
/// rápido por cima de um item fica visivelmente mais lento que no design.
class Transicao {
  Transicao({
    required this.duracao,
    this.atraso = 0,
    this.curva = curvaPadrao,
    double valor = 0,
  }) : _de = valor,
       _para = valor,
       _partida = valor;

  /// Em milissegundos.
  double duracao;
  final double atraso;
  final Curve curva;

  double _de;
  double _para;
  double _partida; // o "reversing-adjusted start value" do CSS
  double _fator = 1;
  double _inicio = double.negativeInfinity;
  double _dura = 0;
  double _espera = 0;

  double get destino => _para;

  double em(double agora) {
    final t = agora - _inicio - _espera;
    if (t >= _dura) return _para;
    if (t <= 0) return _de;
    return _de + (_para - _de) * curva.transform(t / _dura);
  }

  bool anda(double agora) => agora - _inicio - _espera < _dura;

  void vai(double para, double agora) {
    if (para == _para) return;
    final atual = em(agora);
    if (anda(agora) && para == _partida) {
      final t = ((agora - _inicio - _espera) / _dura).clamp(0.0, 1.0);
      final p = curva.transform(t);
      _fator = math.min(1, (p * _fator + (1 - _fator)).abs());
      _partida = _para;
    } else {
      _fator = 1;
      _partida = atual;
    }
    _de = atual;
    _para = para;
    _inicio = agora;
    _dura = duracao * _fator;
    _espera = atraso;
    if (atual == para) _inicio = double.negativeInfinity;
  }
}
