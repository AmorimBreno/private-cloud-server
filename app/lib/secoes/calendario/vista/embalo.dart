/// O fim do embalo do trackpad que chega como roda: passos cada vez menores,
/// que não contam até vir um empurrão novo.
class Embalo {
  int _n = 0;
  double _pico = 0, _ultimo = 0;
  Duration _quando = Duration.zero;
  bool _cauda = false;

  /// Falso para o passo que é só a cauda do anterior.
  bool vale(double d, Duration t) {
    final m = d.abs();
    if (_cauda) {
      final segue = t - _quando < const Duration(milliseconds: 150) && m <= _ultimo * 1.3 + 5;
      _ultimo = m;
      _quando = t;
      if (segue) return false;
      recomeca();
    }
    _n++;
    if (m > _pico) _pico = m;
    _ultimo = m;
    _quando = t;
    return true;
  }

  /// O empurrão acabou e daqui em diante só vem a cauda.
  bool get acabou => _cauda = _n > 5 && _ultimo < _pico * .3;

  /// Virou a página: o resto do mesmo empurrão não conta.
  void corta() => _cauda = true;

  void recomeca() {
    _cauda = false;
    _n = 0;
    _pico = 0;
  }
}
