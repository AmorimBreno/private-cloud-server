import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Reparte a montagem de muitos cartões por alguns quadros. Quem chega depois
/// de a cota do quadro acabar fica com um corpo simples e entra num dos
/// quadros seguintes, na ordem de chegada.
abstract final class Cota {
  /// Milésimos de segundo, contados da primeira peça montada no quadro.
  static const _teto = 5;
  static const _porVez = 24;
  static final _conta = Stopwatch();
  static final _espera = <MontaAosPoucos>[];
  static bool _aberta = false;

  static bool get cabe {
    if (!_aberta) {
      _aberta = true;
      _conta
        ..reset()
        ..start();
      SchedulerBinding.instance.addPostFrameCallback(_fecha);
    }
    return _conta.elapsedMilliseconds < _teto;
  }

  static void _fecha(Duration _) {
    _aberta = false;
    if (_espera.isEmpty) return;
    _espera.removeWhere((s) => !s.mounted);
    final n = _espera.length < _porVez ? _espera.length : _porVez;
    final vez = _espera.sublist(0, n);
    _espera.removeRange(0, n);
    for (final s in vez) {
      s.tentaMontar();
    }
    if (_espera.isNotEmpty) SchedulerBinding.instance.addPostFrameCallback(_fecha);
  }

  static void _entra(MontaAosPoucos s) {
    if (!_espera.contains(s)) _espera.add(s);
  }
}

/// Um estado que só monta o que tem quando a [Cota] do quadro deixa.
mixin MontaAosPoucos<T extends StatefulWidget> on State<T> {
  bool _montado = false;

  /// Perguntado no `build`: falso pede para voltar num próximo quadro.
  bool get podeMontar {
    if (_montado) return true;
    if (Cota.cabe) return _montado = true;
    Cota._entra(this);
    return false;
  }

  void desmonta() => _montado = false;
  void tentaMontar() => setState(() {});
}
