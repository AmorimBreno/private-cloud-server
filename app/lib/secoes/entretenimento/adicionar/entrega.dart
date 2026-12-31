import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../ficha/livro.dart';
import '../pele.dart';

double _macia(double t) => t < .5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;
double _lim(double v) => v.clamp(0, 1);
double _mix(double a, double b, double t) => a + (b - a) * t;

/// A capa sai da ficha, paira enquanto a página se prepara e vai em arco até o
/// lugar dela.
class Entrega extends StatefulWidget {
  const Entrega({super.key, required this.obra, required this.capa, required this.prepara, required this.aoFim});
  final Titulo obra;
  final Rect capa;

  /// Leva a página até o lugar e diz onde é; nulo se não há lugar à mostra.
  final Future<Rect?> Function() prepara;
  final VoidCallback aoFim;

  @override
  State<Entrega> createState() => _EntregaState();
}

class _EntregaState extends State<Entrega> with TickerProviderStateMixin {
  static const _voo = 960.0;
  late final Ticker _relogio = createTicker(_quadro);
  late final _giro = GiroLivro(this);
  final _muda = ValueNotifier(0);
  Rect? _alvo;
  bool _pronto = false, _fim = false;
  double _t = 0, _tf = -1, _px = 0, _py = 0, _s = 1, _g = 0, _xi = 0, _yi = 0, _si = 1, _op = 1;

  @override
  void initState() {
    super.initState();
    _px = widget.capa.center.dx;
    _py = widget.capa.bottom;
    unawaited(_prepara());
    _relogio.start();
  }

  Future<void> _prepara() async {
    // entrar na coleção redesenha a página: só depois deste quadro
    await WidgetsBinding.instance.endOfFrame;
    try {
      _alvo = await widget.prepara();
    } finally {
      _pronto = true;
    }
  }

  void _quadro(Duration d) {
    _t = d.inMicroseconds / 1000;
    final x0 = widget.capa.center.dx, y0 = widget.capa.bottom, h = widget.capa.height;
    if (_tf < 0) {
      final e = _macia(_lim(_t / 620));
      _px = x0;
      _py = y0 - 16 * e + math.sin(_t / 420) * 5 * e;
      _s = _mix(1, .94, e);
      if (_t > 520 && _pronto || _t > 9000) {
        _tf = _t;
        _xi = _px;
        _yi = _py;
        _si = _s;
      }
    } else {
      final a = _alvo, dt = _t - _tf;
      if (a == null) {
        // não há para onde voar à vista: some no lugar
        _op = 1 - _lim(dt / 220);
        _s = _si * (1 - .06 * _lim(dt / 220));
        if (dt >= 220) _acaba();
      } else {
        final u = _lim(dt / _voo), e = _macia(u), antes = _px;
        _px = _mix(_xi, a.center.dx, e);
        _py = _mix(_yi, a.bottom, e) - math.sin(u * math.pi) * math.min(90, 40 + (a.bottom - _yi).abs() * .12);
        _s = _mix(_si, a.height / h, _macia(_lim(u * 1.06)));
        _g = ((_px - antes) * .5).clamp(-9.0, 9.0) * (1 - u);
        if (u >= 1) {
          _op = 1 - _lim((dt - _voo) / 100);
          if (!_fim) {
            _fim = true;
            widget.aoFim();
          }
          if (_op == 0) _relogio.stop();
        }
      }
    }
    _muda.value++;
  }

  void _acaba() {
    _relogio.stop();
    if (!_fim) {
      _fim = true;
      widget.aoFim();
    }
  }

  @override
  void dispose() {
    _relogio.dispose();
    _giro.dispose();
    _muda.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.obra, r = widget.capa;
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Stack(
          children: [
            Positioned.fromRect(
              rect: r,
              child: Movido(
                repinta: _muda,
                opacidade: () => _op,
                transforma: (z) => matrizCss(
                  dx: _px - r.center.dx,
                  dy: _py - r.bottom,
                  sx: _s,
                  graus: _g,
                  centro: Offset(z.width / 2, z.height),
                ),
                child: o.leitura
                    ? Livro3D(obra: o, volume: o.vols == null ? null : o.v, giro: _giro, uu: () => 1, muda: _muda, pct: o.pct)
                    : Capa(
                        o,
                        raio: 14,
                        fonte: 26,
                        sombra: const [BoxShadow(color: Color.fromRGBO(20, 24, 40, .26), offset: Offset(0, 16), blurRadius: 44)],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Título entrou em Minha lista · Desfazer", no pé do app por 7 segundos.
class AvisoEntrou extends StatefulWidget {
  const AvisoEntrou({super.key, required this.obra, required this.texto, required this.aoDesfazer, required this.aoSumir});
  final Titulo obra;
  final String texto;
  final VoidCallback aoDesfazer, aoSumir;
  @override
  State<AvisoEntrou> createState() => _AvisoEntrouState();
}

class _AvisoEntrouState extends State<AvisoEntrou> with SingleTickerProviderStateMixin {
  late final _t = TransicoesCss(this, [Transicao(duracao: 340), Transicao(duracao: 200, curva: curvaEase)]);
  late final Timer _hora = Timer(const Duration(seconds: 7), _cala);
  Timer? _some;

  @override
  void initState() {
    super.initState();
    _hora;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final s = calmo(context);
      _t
        ..vai(0, 1, seco: s)
        ..vai(1, 1, seco: s);
    });
  }

  void _cala() {
    if (!mounted || _some != null) return;
    final s = calmo(context);
    _t
      ..vai(0, 0, seco: s)
      ..vai(1, 0, seco: s);
    _some = Timer(Duration(milliseconds: s ? 0 : 300), () => mounted ? widget.aoSumir() : null);
  }

  @override
  void dispose() {
    _hora.cancel();
    _some?.cancel();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const branco = Color(0xffffffff);
    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 26),
        child: Movido(
          repinta: _t,
          opacidade: () => _t[1].clamp(0, 1),
          transforma: (_) => Matrix4.translationValues(0, 20 * (1 - _t[0]), 0),
          child: Semantics(
            container: true,
            liveRegion: true,
            explicitChildNodes: true,
            child: Container(
              height: 48,
              padding: const EdgeInsets.only(left: 20, right: 8),
              decoration: BoxDecoration(
                color: Cores.tinta,
                borderRadius: BorderRadius.circular(99),
                boxShadow: const [BoxShadow(color: Color.fromRGBO(20, 24, 40, .3), offset: Offset(0, 10), blurRadius: 30)],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  Flexible(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: widget.obra.titulo, style: figtree(14, peso: 700, cor: branco)),
                          TextSpan(text: ' ${widget.texto}'),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: figtree(14, peso: 500, cor: branco),
                    ),
                  ),
                  Clicavel(
                    rotulo: 'Desfazer',
                    escala: 1,
                    aoTocar: () {
                      _cala();
                      widget.aoDesfazer();
                    },
                    construtor: (_, c) => Container(
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: Color.fromRGBO(255, 255, 255, c.apontado ? .26 : .14),
                        borderRadius: BorderRadius.circular(99),
                        border: c.foco ? Border.all(color: branco, width: 2) : null,
                      ),
                      child: Center(widthFactor: 1, child: Text('Desfazer', style: figtree(14, peso: 700, cor: branco))),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
