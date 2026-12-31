import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../movimento/transicao.dart';

const curvaLado = Cubic(.4, 0, .2, 1);
const curvaSaida = Cubic(.32, 0, .67, 0);
const curvaQuica = Cubic(.34, 1.3, .64, 1);

double mistura(double a, double b, double t) => a + (b - a) * t;

/// `true` quando a pessoa pediu menos movimento.
bool semMovimento(BuildContext c) =>
    MediaQuery.maybeDisableAnimationsOf(c) ?? false;

/// Um valor que muda por transição de CSS e avisa a cada quadro enquanto anda.
class ValorCss extends ChangeNotifier implements ValueListenable<double> {
  ValorCss(TickerProvider v, double inicial)
    : _t = Transicao(duracao: 0, valor: inicial) {
    _relogio = v.createTicker(_quadro);
  }

  Transicao _t;
  late final Ticker _relogio;
  double _agora = 0;
  VoidCallback? _partida;

  @override
  double get value => _t.em(_agora);
  double get destino => _alvo ?? _t.destino;
  double? _alvo;

  double _origem = 0;

  /// Vai até [para] em [ms]. Voltar no meio encurta a duração na proporção do
  /// caminho andado, como o navegador, mesmo se a volta tiver outra duração.
  void vai(
    double para, {
    required double ms,
    double atraso = 0,
    Curve curva = curvaPadrao,
    bool pula = false,
  }) {
    if (para == destino) return;
    if (pula) {
      _alvo = _partida = null;
      _relogio.stop();
      _t = Transicao(duracao: 0, valor: para);
      notifyListeners();
      return;
    }
    // A conta do atraso começa no próximo quadro, não no toque.
    _alvo = para;
    _partida = () {
      final de = value, antigo = _t.destino;
      final curso = (antigo - _origem).abs();
      final volta = _t.anda(_agora) && para == _origem && curso > 0;
      _t = Transicao(
        duracao: volta ? ms * ((para - de).abs() / curso).clamp(0.0, 1.0) : ms,
        atraso: atraso,
        curva: curva,
        valor: de,
      )..vai(para, _agora);
      _origem = volta ? antigo : de;
      _alvo = null;
    };
    if (!_relogio.isActive) {
      _agora = 0;
      _relogio.start();
    }
  }

  void _quadro(Duration d) {
    _agora = d.inMicroseconds / 1000;
    final p = _partida;
    _partida = null;
    p?.call();
    // `anda` só cobre a transição já começada; a espera também conta.
    if (!_t.anda(_agora)) {
      final fim = _t.destino;
      _relogio.stop();
      _agora = 0;
      _t = Transicao(duracao: 0, valor: fim);
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _relogio.dispose();
    super.dispose();
  }
}

/// Linha do tempo de uma animação de quadros-chave: [value] são milissegundos.
/// Parada, vale infinito (tudo no estado final) e não gasta quadros.
class LinhaTempo extends ChangeNotifier implements ValueListenable<double> {
  LinhaTempo(TickerProvider v) {
    _relogio = v.createTicker(_quadro);
  }

  late final Ticker _relogio;
  double _ms = double.infinity;
  double _ate = 0;
  double _antes = 0;
  int _quadros = 0;
  VoidCallback? _fim;

  @override
  double get value => _ms;
  bool get anda => _relogio.isActive;

  /// Recomeça do zero até [ate]. Quem estava em curso termina na hora.
  void toca(double ate, {VoidCallback? fim}) {
    termina();
    _ms = 0;
    _ate = ate;
    _fim = fim;
    _quadros = 0;
    _antes = 0;
    _relogio.start();
    notifyListeners();
  }

  void termina() {
    if (_relogio.isActive) _relogio.stop();
    _ms = double.infinity;
    final f = _fim;
    _fim = null;
    f?.call();
  }

  void _quadro(Duration d) {
    final t = d.inMicroseconds / 1000;
    // O primeiro quadro monta a página que chega e pode demorar: esse tempo não
    // entra na conta, senão a animação começa pela metade.
    final passo = _quadros == 1 ? (t - _antes).clamp(0.0, 17.0) : t - _antes;
    _antes = t;
    if (_quadros++ > 0) _ms += passo;
    if (_ms >= _ate) termina();
    notifyListeners();
  }

  @override
  void dispose() {
    _relogio.dispose();
    _fim = null;
    super.dispose();
  }
}

/// Progresso 0 a 1 de um trecho que começa em [atraso] e dura [ms].
double trecho(
  double t,
  double ms, {
  double atraso = 0,
  Curve curva = Curves.linear,
}) => curva.transform(((t - atraso) / ms).clamp(0.0, 1.0));
