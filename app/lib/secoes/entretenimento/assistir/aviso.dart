import 'dart:async';

import 'package:flutter/widgets.dart';

import '../pele.dart';

/// "Na Minha lista 7 · Desfazer".
class Recado {
  Recado({required this.obra, required this.texto, this.conta, this.comCapa = false, this.aoIr, this.aoDesfazer, this.dura = 6000});
  final Titulo obra;
  final String texto;
  final int? conta;
  final bool comCapa;
  final VoidCallback? aoIr;
  final VoidCallback? aoDesfazer;
  final int dura;
}

/// O aviso escuro do rodapé. Some sozinho; espera enquanto o ponteiro ou o
/// foco estiver nele.
class AvisoEnt extends StatefulWidget {
  const AvisoEnt({super.key});
  @override
  State<AvisoEnt> createState() => AvisoEntState();
}

class AvisoEntState extends State<AvisoEnt> with SingleTickerProviderStateMixin {
  late final _t = TransicoesCss(this, [Transicao(duracao: 300), Transicao(duracao: 140, curva: curvaEase)]);
  final _capa = GlobalKey();
  Recado? _r;
  bool _dentro = false, _foco = false, aberto = false;
  bool capaPronta = true;
  Timer? _relogio;

  /// Onde a capa que cai no aviso deve pousar, com ele já no lugar.
  Rect? get lugarDaCapa => retanguloGlobal(_capa.currentContext)?.translate(0, -18 * (1 - _t[0]));

  void mostra(Recado r) {
    setState(() {
      _r = r;
      aberto = true;
      capaPronta = true;
    });
    final s = calmo(context);
    _t
      ..troca(0, 1, duracao: 300, seco: s)
      ..vai(1, 1, seco: s);
    _espera();
  }

  void pousou() {
    if (mounted) setState(() => capaPronta = true);
  }

  void esconde() {
    _relogio?.cancel();
    if (!aberto) return;
    setState(() => aberto = false);
    final s = calmo(context);
    _t
      ..troca(0, 0, duracao: 140, curva: const Cubic(.32, 0, .67, 0), seco: s)
      ..vai(1, 0, seco: s);
    _relogio = Timer(Duration(milliseconds: s ? 0 : 220), () {
      if (mounted) setState(() => _r = null);
    });
  }

  void _espera() {
    _relogio?.cancel();
    _relogio = Timer(Duration(milliseconds: _r!.dura), () => _dentro || _foco ? _espera() : esconde());
  }

  @override
  void dispose() {
    _relogio?.cancel();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    if (r == null) return const SizedBox.shrink();
    const branco = Color(0xffffffff);
    return IgnorePointer(
      ignoring: !aberto,
      child: ExcludeFocus(
        excluding: !aberto,
        child: Movido(
          repinta: _t,
          opacidade: () => _t[1].clamp(0, 1),
          transforma: (_) => Matrix4.translationValues(0, 18 * (1 - _t[0]), 0),
          child: MouseRegion(
            onEnter: (_) => _dentro = true,
            onExit: (_) => _dentro = false,
            child: Focus(
              canRequestFocus: false,
              skipTraversal: true,
              onFocusChange: (v) => _foco = v,
              child: Semantics(
                container: true,
                liveRegion: true,
                explicitChildNodes: true,
                child: Container(
                  height: 58,
                  padding: const EdgeInsets.only(left: 8, right: 10),
                  decoration: BoxDecoration(
                    color: Cores.tinta,
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: const [
                      BoxShadow(color: Color.fromRGBO(20, 24, 40, .3), offset: Offset(0, 10), blurRadius: 30),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      if (r.comCapa)
                        Container(
                          key: _capa,
                          width: 28,
                          height: 42,
                          decoration: BoxDecoration(
                            color: const Color.fromRGBO(255, 255, 255, .14),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: capaPronta ? Capa(r.obra, raio: 5) : null,
                        ),
                      Flexible(
                        child: _BotaoAviso(
                          rotulo: '${r.obra.titulo}: ${r.texto}',
                          aoTocar: r.aoIr == null
                              ? null
                              : () {
                                  esconde();
                                  r.aoIr!();
                                },
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 8,
                            children: [
                              Flexible(
                                child: Text(r.texto, maxLines: 1, overflow: TextOverflow.ellipsis, style: figtree(14, peso: 600, cor: branco)),
                              ),
                              if (r.conta != null)
                                Rola('${r.conta}', estilo: figtree(14, peso: 600, cor: const Color.fromRGBO(255, 255, 255, .72), numerosIguais: true)),
                            ],
                          ),
                        ),
                      ),
                      if (r.aoDesfazer != null)
                        _BotaoAviso(
                          rotulo: 'Desfazer',
                          aoTocar: () {
                            esconde();
                            r.aoDesfazer!();
                          },
                          child: Text('Desfazer', style: figtree(14, peso: 700, cor: branco)),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BotaoAviso extends StatelessWidget {
  const _BotaoAviso({required this.rotulo, required this.aoTocar, required this.child});
  final String rotulo;
  final VoidCallback? aoTocar;
  final Widget child;
  @override
  Widget build(BuildContext context) => Clicavel(
    rotulo: rotulo,
    aoTocar: aoTocar,
    escala: 1,
    anel: false,
    construtor: (_, c) => Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: Color.fromRGBO(255, 255, 255, c.apontado && aoTocar != null ? .12 : 0),
        border: Border.all(color: Color.fromRGBO(255, 255, 255, c.foco ? 1 : 0), width: 2),
      ),
      child: Center(widthFactor: 1, child: child),
    ),
  );
}
