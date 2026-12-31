import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../pele.dart';
import 'voos.dart';

const meses = [
  'janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', //
  'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro',
];
const _dias = ['segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado', 'domingo'];

String porExtenso(DateTime d) =>
    '${_dias[d.weekday - 1]}${d.weekday < 6 ? '-feira' : ''}, ${d.day} de ${meses[d.month - 1]}';

/// Um mês da tira: os dias e, em cada um, o que sai nele.
class Mes extends StatefulWidget {
  const Mes({
    super.key,
    required this.mes,
    required this.hoje,
    required this.sai,
    required this.escolhido,
    required this.aoTocar,
    required this.ocultos,
    required this.miudo,
  });

  /// O primeiro dia do mês.
  final DateTime mes, hoje;
  final Map<DateTime, List<Titulo>> sai;
  final DateTime? escolhido;
  final ValueChanged<DateTime> aoTocar;

  /// Obras cujo ícone está no ar.
  final Set<String> ocultos;
  final bool miudo;

  @override
  State<Mes> createState() => MesState();
}

class MesState extends State<Mes> {
  late final int _n = DateTime.utc(widget.mes.year, widget.mes.month + 1, 0).day;
  late final int _antes = widget.mes.weekday % 7;
  late final _focos = [for (var i = 0; i < _n; i++) FocusNode()];
  late final _numeros = [for (var i = 0; i < _n; i++) GlobalKey()];

  /// O lugar do número de um dia.
  GlobalKey numero(int dia) => _numeros[dia - 1];
  void foca(int dia) => _focos[dia - 1].requestFocus();

  @override
  void dispose() {
    for (final f in _focos) {
      f.dispose();
    }
    super.dispose();
  }

  KeyEventResult _tecla(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final d = switch (e.logicalKey) {
      LogicalKeyboardKey.arrowLeft => -1,
      LogicalKeyboardKey.arrowRight => 1,
      LogicalKeyboardKey.arrowUp => -7,
      LogicalKeyboardKey.arrowDown => 7,
      _ => 0,
    };
    final i = _focos.indexWhere((f) => f.hasFocus);
    if (d == 0 || i < 0) return KeyEventResult.ignored;
    if (i + d >= 0 && i + d < _n) _focos[i + d].requestFocus();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onKeyEvent: _tecla,
    child: LayoutBuilder(
      builder: (_, c) {
        final w = c.maxWidth / 7, h = c.maxHeight / ((_antes + _n) / 7).ceil();
        return Stack(
          clipBehavior: Clip.none,
          children: [
            for (var i = 0; i < _n; i++)
              Positioned(
                left: (_antes + i) % 7 * w,
                top: (_antes + i) ~/ 7 * h,
                width: w,
                height: h,
                child: _dia(DateTime.utc(widget.mes.year, widget.mes.month, i + 1), i),
              ),
          ],
        );
      },
    ),
  );

  Widget _dia(DateTime d, int i) {
    final l = widget.sai[d] ?? const <Titulo>[], sel = d == widget.escolhido, hoje = d == widget.hoje;
    final passou = d.isBefore(widget.hoje), t = widget.miudo ? 38.0 : 46.0;
    return Clicavel(
      rotulo: '${porExtenso(d)}${l.isEmpty ? '' : ': ${l.map((o) => o.titulo).join(', ')}'}',
      marcado: sel,
      raio: 18,
      escala: 1,
      duracaoCor: 180,
      focusNode: _focos[i],
      aoTocar: () => widget.aoTocar(d),
      construtor: (_, c) => Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Container(
            key: _numeros[i],
            width: t,
            height: t,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: sel
                  ? Cores.tinta
                  : l.isNotEmpty
                  ? const Color.fromRGBO(22, 24, 29, .11)
                  : Color.fromRGBO(22, 24, 29, c.apontado ? .07 : 0),
              border: hoje && !sel ? Border.all(color: Cores.tinta, width: 2) : null,
            ),
            child: Text(
              '${d.day}',
              style: figtree(
                widget.miudo ? 16 : 19,
                peso: hoje ? 700 : 500,
                numerosIguais: true,
                cor: sel
                    ? const Color(0xffffffff)
                    : l.isNotEmpty
                    ? const Color(0x00000000)
                    : passou
                    ? const Color(0xff7b818d)
                    : Cores.tinta,
              ),
            ),
          ),
          if (l.isNotEmpty && !sel)
            Transform.scale(
              scale: widget.miudo ? .84 : 1,
              child: SizedBox(width: 46, height: 46, child: _monte(l, c)),
            ),
        ],
      ),
    );
  }

  Widget _monte(List<Titulo> l, Clique c) {
    final varios = l.length > 1;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (final (i, o) in l.take(3).indexed)
          Positioned.fill(
            key: ValueKey(o.id),
            child: Movido(
              repinta: c.muda,
              opacidade: () => widget.ocultos.contains(o.id) ? 0 : 1,
              transforma: (z) {
                final k = c.sobre, m = z.center(Offset.zero);
                double v(double a, double b) => a + (b - a) * k;
                if (!varios) {
                  final a = const [-7.0, 6.0, -4.0, 8.0, 5.0][(o.id.length + i) % 5];
                  return matrizCss(dy: v(0, -2.2), graus: v(a, 0), sx: v(1, 1.12), centro: m);
                }
                return switch (i) {
                  0 => matrizCss(dx: v(-10, -16), dy: v(-7, -9), graus: v(-9, -15), sx: v(.92, 1), centro: m),
                  1 => matrizCss(dx: v(10, 16), dy: v(7, 8), graus: v(7, 12), sx: v(.92, 1), centro: m),
                  _ => matrizCss(dx: v(12, 16), dy: v(-11, -16), graus: v(13, 20), sx: v(.8, .9), centro: m),
                };
              },
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: const [
                    BoxShadow(color: Color.fromRGBO(20, 24, 40, .3), offset: Offset(0, 3), blurRadius: 9),
                    BoxShadow(color: Color(0xffffffff), spreadRadius: 2),
                  ],
                ),
                child: IconeDoDia(o),
              ),
            ),
          ),
        if (l.length > 3)
          Positioned(
            right: -13,
            bottom: -12,
            child: Container(
              constraints: const BoxConstraints(minWidth: 21),
              height: 21,
              padding: const EdgeInsets.symmetric(horizontal: 5),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Cores.tinta,
                borderRadius: BorderRadius.circular(99),
                boxShadow: const [BoxShadow(color: Color(0xffffffff), spreadRadius: 2)],
              ),
              child: Text('+${l.length - 3}', style: figtree(11, peso: 700, cor: const Color(0xffffffff))),
            ),
          ),
      ],
    );
  }
}
