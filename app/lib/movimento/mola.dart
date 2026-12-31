import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

/// Rigidez e atrito de uma mola.
@immutable
class Rigidez {
  const Rigidez(this.k, this.c);
  final double k;
  final double c;
}

/// As molas do design (`MOV.MOLAS`). Os números não mudam sem mudar o design.
abstract final class Molas {
  static const toque = Rigidez(900, 57);
  static const soltaToque = Rigidez(520, 30);
  static const dedo = Rigidez(620, 46);
  static const pilula = Rigidez(430, 35);
  static const numero = Rigidez(420, 36);
  static const lista = Rigidez(300, 32);
  static const altura = Rigidez(300, 34);
  static const viaja = Rigidez(230, 27);
  static const pousa = Rigidez(190, 23);
  static const palco = Rigidez(130, 22);
}

const double _passoMs = 4;

/// Relógio único de passo fixo (4 ms). Dorme quando nada se mexe.
///
/// O que sobra de cada quadro vira adiantamento (`x + v * resto`), para o
/// movimento não tremer em telas de 90 ou 120 Hz.
class Relogio {
  Relogio._();
  static final Relogio instancia = Relogio._();

  final Set<Mola> _vivos = {};
  Duration? _ultimo;
  double _resto = 0;
  bool _agendado = false;

  int get vivos => _vivos.length;

  void _liga(Mola m) {
    _vivos.add(m);
    _agenda();
  }

  void _agenda() {
    if (_agendado) return;
    _agendado = true;
    SchedulerBinding.instance.scheduleFrameCallback(_quadro);
  }

  void _quadro(Duration t) {
    _agendado = false;
    final ult = _ultimo;
    final ms = ult == null
        ? 8.0
        : ((t - ult).inMicroseconds / 1000).clamp(0.0, 48.0);
    _ultimo = t;
    avanca(ms);
    if (_vivos.isEmpty) {
      _ultimo = null;
      _resto = 0;
    } else {
      _agenda();
    }
  }

  /// Anda [ms] milissegundos. Separado do quadro para os testes.
  @visibleForTesting
  void avanca(double ms) {
    _resto += ms;
    final n = (_resto / _passoMs).floor();
    _resto -= n * _passoMs;
    for (final m in _vivos.toList(growable: false)) {
      if (_vivos.contains(m)) m._anda(n, _resto / 1000);
    }
  }

  @visibleForTesting
  void zera() {
    _vivos.clear();
    _ultimo = null;
    _resto = 0;
  }
}

/// Mola com posição e velocidade em uma ou mais dimensões. Mudar o destino no
/// meio continua de onde está, com o embalo que tinha.
class Mola extends ChangeNotifier {
  Mola(
    List<double> de, {
    List<double>? v,
    this.rigidez = Molas.viaja,
    this.eps = .1,
  }) : x = List.of(de),
       v = v == null ? List.filled(de.length, 0) : List.of(v),
       alvo = List.of(de),
       visto = List.of(de);

  /// Estado da simulação.
  final List<double> x;
  final List<double> v;
  List<double> alvo;

  /// Posição a desenhar neste quadro (com o adiantamento).
  final List<double> visto;

  Rigidez rigidez;
  final double eps;
  double espera = 0;
  Completer<bool>? _fim;

  /// Atalho para molas de uma dimensão só.
  double get valor => visto[0];
  bool get anda => Relogio.instancia._vivos.contains(this);

  /// `true` quando chega, `false` quando é interrompida.
  Future<bool> vai(
    List<double> para, {
    List<double>? v,
    Rigidez? rigidez,
    double espera = 0,
    bool semMovimento = false,
  }) {
    _termina(false);
    alvo = List.of(para);
    if (v != null) this.v.setAll(0, v);
    if (rigidez != null) this.rigidez = rigidez;
    this.espera = espera;
    final c = _fim = Completer<bool>();
    if (semMovimento) {
      _chega();
    } else {
      Relogio.instancia._liga(this);
    }
    return c.future;
  }

  /// Congela onde está.
  void para() {
    Relogio.instancia._vivos.remove(this);
    _termina(false);
  }

  void _anda(int n, double resto) {
    final k = rigidez.k, c = rigidez.c;
    while (n-- > 0) {
      if (espera > 0) {
        espera -= _passoMs;
        continue;
      }
      for (var i = 0; i < x.length; i++) {
        v[i] += (-k * (x[i] - alvo[i]) - c * v[i]) * _passoMs / 1000;
        x[i] += v[i] * _passoMs / 1000;
      }
    }
    if (espera <= 0 && _parou()) {
      _chega();
      return;
    }
    final r = espera > 0 ? 0.0 : resto;
    for (var i = 0; i < x.length; i++) {
      visto[i] = x[i] + v[i] * r;
    }
    notifyListeners();
  }

  bool _parou() {
    for (var i = 0; i < x.length; i++) {
      if ((x[i] - alvo[i]).abs() >= eps || v[i].abs() >= eps * 30) return false;
    }
    return true;
  }

  void _chega() {
    Relogio.instancia._vivos.remove(this);
    x.setAll(0, alvo);
    v.fillRange(0, v.length, 0);
    visto.setAll(0, alvo);
    notifyListeners();
    _termina(true);
  }

  void _termina(bool chegou) {
    final f = _fim;
    _fim = null;
    f?.complete(chegou);
  }

  @override
  void dispose() {
    para();
    super.dispose();
  }
}

/// A mola solta de `ENT.mola`: quem chama dá o passo. Usada na estante, onde
/// dezenas de molas andam juntas dentro de um quadro só.
class MolaSolta {
  MolaSolta(this.k, this.c, [this.x = 0]) : alvo = x;
  final double k;
  final double c;
  double x;
  double v = 0;
  double alvo;

  /// Anda [ms] e devolve `true` enquanto se mexe.
  bool passo(double ms) {
    final m = ms > 48 ? 48.0 : ms;
    var n = (m / 4 + .5).floor();
    if (n < 1) n = 1;
    final h = m / 1000 / n;
    while (n-- > 0) {
      v += (-k * (x - alvo) - c * v) * h;
      x += v * h;
    }
    if (v.abs() < .01 && (x - alvo).abs() < .002) {
      x = alvo;
      v = 0;
      return false;
    }
    return true;
  }
}
