import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../casca/lateral.dart' show BlocoLateral, Recolhe, RiscoLateral;
import '../cartoes/base.dart';
import 'controle.dart';
import 'folha.dart' show PaletaDeCores;
import 'pecas.dart';
import 'resumo.dart' show faltaPara;

/// A coluna do lado: o mês pequeno, o próximo compromisso e os calendários.
class LadoDoCalendario extends StatelessWidget {
  const LadoDoCalendario(this.c, {super.key});
  final ControleCalendario c;

  @override
  Widget build(BuildContext context) => Tinta(
    tintaForte,
    child: LayoutBuilder(
      builder: (_, z) => ListenableBuilder(
        listenable: Listenable.merge([c, c.loja]),
        builder: (context, _) {
          final prox = c.loja.proximo;
          return Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const RiscoLateral(),
                  Expanded(
                    child: BlocoLateral(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          MesPequeno(c),
                          if (prox != null && z.maxHeight >= 410) _Proximo(c, prox),
                          const SizedBox(height: 6),
                          Expanded(child: _Calendarios(c)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              _HojeRecolhido(c),
            ],
          );
        },
      ),
    ),
  );
}

/// Com a barra recolhida só cabe o dia de hoje.
class _HojeRecolhido extends StatelessWidget {
  const _HojeRecolhido(this.c);
  final ControleCalendario c;
  @override
  Widget build(BuildContext context) {
    final r = Recolhe.de(context);
    return AnimatedBuilder(
      animation: r.largura,
      builder: (_, f) => r.largura.value < .5 ? const SizedBox() : Opacity(opacity: r.largura.value * 2 - 1, child: f),
      child: Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Clicavel(
          rotulo: 'Hoje, ${dataLonga(Agora.hoje)}',
          raio: 12,
          aoTocar: c.hoje,
          construtor: (_, q) => Container(
            width: 40,
            height: 50,
            decoration: BoxDecoration(
              color: q.apontado ? const Color.fromRGBO(255, 255, 255, .5) : null,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Txt(diasSemana[diaSemana(Agora.hoje)].substring(0, 3), 11, linha: 14, peso: 600, cor: const Color(0xffc2341d)),
                Txt('${diaDo(Agora.hoje)}', 19, linha: 22, peso: 800, iguais: true),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class MesPequeno extends StatefulWidget {
  const MesPequeno(this.c, {super.key});
  final ControleCalendario c;
  @override
  State<MesPequeno> createState() => _MesPequenoState();
}

class _MesPequenoState extends State<MesPequeno> {
  late String _m = c.d.substring(0, 7), _d = c.d;
  final _f = FocusNode();
  String? _foco;
  int _dir = 1;
  ControleCalendario get c => widget.c;

  @override
  void didUpdateWidget(MesPequeno oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (c.d != _d) {
      _troca(c.d.substring(0, 7));
      _d = c.d;
    }
  }

  void _troca(String m) {
    if (m == _m) return;
    _dir = m.compareTo(_m) > 0 ? 1 : -1;
    _m = m;
  }

  @override
  void dispose() {
    _f.dispose();
    super.dispose();
  }

  KeyEventResult _tecla(FocusNode n, KeyEvent ev) {
    if (ev is KeyUpEvent) return KeyEventResult.ignored;
    final k = ev.logicalKey, d = _foco ?? c.d;
    String? para;
    if (k == LogicalKeyboardKey.arrowLeft) para = mais(d, -1);
    if (k == LogicalKeyboardKey.arrowRight) para = mais(d, 1);
    if (k == LogicalKeyboardKey.arrowUp) para = mais(d, -7);
    if (k == LogicalKeyboardKey.arrowDown) para = mais(d, 7);
    if (k == LogicalKeyboardKey.home) para = mais(d, -diaSemana(d));
    if (k == LogicalKeyboardKey.end) para = mais(d, 6 - diaSemana(d));
    if (k == LogicalKeyboardKey.pageUp || k == LogicalKeyboardKey.pageDown) {
      final m = mesMais(d.substring(0, 7), k == LogicalKeyboardKey.pageUp ? -1 : 1);
      para = '$m-${z2(min(diaDo(d), diasNoMes(m)))}';
    }
    if (para != null) {
      setState(() {
        _foco = para;
        _troca(para!.substring(0, 7));
      });
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.space) {
      c.vai(d: d);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final aceso = _f.hasPrimaryFocus && FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        children: [
          Row(
            children: [
              const SizedBox(width: 4),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: BotaoTexto(
                    '${maiuscula(meses[mes('$_m-01') - 1])}${ano('$_m-01') == ano(Agora.hoje) ? '' : ' ${ano('$_m-01')}'}',
                    () => c.vai(vista: Vista.mes, d: Agora.hoje.startsWith(_m) ? Agora.hoje : '$_m-01'),
                    rotulo: 'Ver o mês',
                    altura: 28,
                    lado: 5,
                  ),
                ),
              ),
              BotaoRedondo('Mês anterior', Icones.esquerda, () => setState(() => _troca(mesMais(_m, -1))), casa: 28, tamanho: 16, dica: false),
              BotaoRedondo('Mês seguinte', Icones.direita, () => setState(() => _troca(mesMais(_m, 1))), casa: 28, tamanho: 16, dica: false),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              for (final s in const ['D', 'S', 'T', 'Q', 'Q', 'S', 'S'])
                Expanded(child: Txt(s, 11.5, linha: 18, peso: 500, cor: Cores.apagado, alinha: TextAlign.center)),
            ],
          ),
          Focus(
            focusNode: _f,
            onKeyEvent: _tecla,
            onFocusChange: (_) => setState(() => _foco = null),
            child: ClipRect(
              child: AnimatedSwitcher(
                duration: Duration(milliseconds: calmo(context) ? 0 : 280),
                switchInCurve: curvaPadrao,
                switchOutCurve: curvaPadrao.flipped,
                transitionBuilder: (f, v) {
                  final entra = f.key == ValueKey(_m);
                  return SlideTransition(
                    position: v.drive(Tween(begin: Offset((entra ? 1.1 : -1.1) * _dir, 0), end: Offset.zero)),
                    child: f,
                  );
                },
                child: SizedBox(key: ValueKey(_m), height: 168, child: _casas(aceso)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _casas(bool aceso) {
    final casas = gradeDoMes(_m), por = <String, List<Color>>{};
    for (final e in c.loja.entre(casas.first, casas.last)) {
      if (e.tipo == 'feriado') continue;
      for (var d = e.d; d.compareTo(e.ultimoDia) <= 0 && d.compareTo(casas.last) <= 0; d = mais(d, 1)) {
        final l = por[d] ??= [], cor = tonsCartao(e.cor).cheia;
        if (l.length < 3 && !l.contains(cor)) l.add(cor);
        if (d == e.d && e.dura < 1440 && !e.dia) break;
      }
    }
    final (a, z) = c.vista == Vista.semana || c.vista == Vista.dia ? c.vista.per(c.d) : ('', '');
    return Column(
      children: [
        for (var w = 0; w < casas.length; w += 7)
          SizedBox(
            height: 28,
            child: Row(
              children: [
                for (final d in casas.sublist(w, w + 7))
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        _f.requestFocus();
                        c.vai(d: d);
                      },
                      child: Semantics(
                        button: true,
                        label: dataLonga(d),
                        excludeSemantics: true,
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: Sobre(
                            construtor: (_, s) => CustomPaint(
                              painter: Pinta((cv, q) {
                                final m = Offset(q.width / 2, 14), dentro = d.compareTo(a) >= 0 && d.compareTo(z) <= 0;
                                if (dentro) {
                                  cv.drawRRect(
                                    RRect.fromRectAndCorners(
                                      Rect.fromLTWH(0, 1, q.width, 26),
                                      topLeft: Radius.circular(d == a ? 13 : 0),
                                      bottomLeft: Radius.circular(d == a ? 13 : 0),
                                      topRight: Radius.circular(d == z ? 13 : 0),
                                      bottomRight: Radius.circular(d == z ? 13 : 0),
                                    ),
                                    Paint()..color = const Color.fromRGBO(255, 255, 255, .78),
                                  );
                                } else if (s.value > 0) {
                                  cv.drawCircle(m, 13, Paint()..color = Color.fromRGBO(255, 255, 255, .6 * s.value));
                                }
                                if (d == Agora.hoje) cv.drawCircle(m, 13, Paint()..color = tintaForte);
                                if (aceso && d == (_foco ?? c.d)) {
                                  cv.drawCircle(
                                    m,
                                    13,
                                    Paint()
                                      ..style = PaintingStyle.stroke
                                      ..strokeWidth = 2
                                      ..color = d == Agora.hoje ? branco : tintaForte,
                                  );
                                }
                                final l = por[d] ?? const <Color>[];
                                for (final (i, cor) in l.indexed) {
                                  cv.drawCircle(Offset(m.dx + (i - (l.length - 1) / 2) * 5, 24.5), 1.5, Paint()..color = cor);
                                }
                              }, Object.hash(d, a, z, aceso, _foco, c.d, Agora.hoje, c.loja.versao), repaint: s),
                              child: Center(
                                child: Txt(
                                  '${diaDo(d)}',
                                  12.5,
                                  linha: 24,
                                  peso: d == Agora.hoje ? 700 : (d.startsWith(_m) ? 500 : 400),
                                  iguais: true,
                                  cor: d == Agora.hoje
                                      ? branco
                                      : d.startsWith(_m)
                                      ? tintaForte
                                      : const Color(0xff8d919c),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Proximo extends StatelessWidget {
  const _Proximo(this.c, this.e);
  final ControleCalendario c;
  final Evento e;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Clicavel(
      rotulo: 'Próximo: ${e.titulo}, ${faltaPara(e, Agora.minuto)}',
      raio: 13,
      escala: .98,
      aoTocar: () {
        c.vai(d: e.d);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          c.viva?.acena(e.id);
          c.espia(e, de: c.viva?.lugar(e.id)?.$1 ?? c.viva?.lugarDoDia(e.d));
        });
      },
      construtor: (_, q) => Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: Color.fromRGBO(255, 255, 255, q.apontado ? .72 : .4),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: tonsCartao(e.cor).fundo, borderRadius: BorderRadius.circular(9)),
              child: Icone(e.t.icone, tamanho: 17, cor: tonsCartao(e.cor).tinta),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Txt(e.titulo, 14, linha: 18, peso: 600, linhas: 1),
                  Txt(faltaPara(e, Agora.minuto), 12.5, linha: 16, cor: Cores.apagado, linhas: 1),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Calendarios extends StatefulWidget {
  const _Calendarios(this.c);
  final ControleCalendario c;
  @override
  State<_Calendarios> createState() => _CalendariosState();
}

class _CalendariosState extends State<_Calendarios> {
  final _fechados = <String>{};

  @override
  Widget build(BuildContext context) {
    final l = widget.c.loja.calendarios;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ..._grupo('Meus calendários', [for (final k in l) if (k.origem == Origem.base) k]),
          ..._grupo('Outros', [for (final k in l) if (k.origem != Origem.base) k]),
        ],
      ),
    );
  }

  Iterable<Widget> _grupo(String nome, List<Calendario> l) sync* {
    if (l.isEmpty) return;
    final aberto = !_fechados.contains(nome);
    yield Clicavel(
      rotulo: nome,
      aberto: aberto,
      raio: 9,
      escala: 1,
      aoTocar: () => setState(() => aberto ? _fechados.add(nome) : _fechados.remove(nome)),
      construtor: (_, _) => SizedBox(
        height: 28,
        child: Row(
          children: [
            const SizedBox(width: 8),
            Txt(nome, 13, peso: 600, cor: Cores.apagado, linhas: 1),
            const SizedBox(width: 5),
            AnimatedRotation(
              turns: aberto ? 0 : -.25,
              duration: const Duration(milliseconds: 200),
              child: const Icone(Icones.agendaBaixo, tamanho: 12, cor: Cores.apagado),
            ),
          ],
        ),
      ),
    );
    yield AnimatedSize(
      duration: Duration(milliseconds: calmo(context) ? 0 : 240),
      curve: curvaPadrao,
      alignment: Alignment.topCenter,
      child: aberto ? Column(children: [for (final k in l) _UmCalendario(widget.c, k, key: ValueKey(k.id))]) : const SizedBox(width: double.infinity),
    );
  }
}

class _UmCalendario extends StatefulWidget {
  const _UmCalendario(this.c, this.k, {super.key});
  final ControleCalendario c;
  final Calendario k;
  @override
  State<_UmCalendario> createState() => _UmCalendarioState();
}

class _UmCalendarioState extends State<_UmCalendario> {
  final _menu = GlobalKey<MenuAncoradoState>();
  bool _em = false;
  DateTime? _t;

  void _toca() {
    final agora = DateTime.now(), t = _t, loja = widget.c.loja, k = widget.k;
    _t = agora;
    if (HardwareKeyboard.instance.isAltPressed || (t != null && agora.difference(t).inMilliseconds < 350)) {
      _t = null;
      loja.so(k.id);
    } else {
      loja.liga(k.id, !k.ligado);
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.k, cor = tonsCartao(k.cor).cheia, loja = widget.c.loja;
    final soEste = loja.calendarios.every((x) => x.ligado == (x.id == k.id));
    return MouseRegion(
      onEnter: (_) => setState(() => _em = true),
      onExit: (_) => setState(() => _em = false),
      child: GestureDetector(
        onSecondaryTap: () => _menu.currentState?.abre(),
        child: SizedBox(
          height: 30,
          child: Stack(
            children: [
              Positioned.fill(
                child: Clicavel(
                  rotulo: k.nome,
                  marcado: k.ligado,
                  botao: false,
                  raio: 9,
                  escala: 1,
                  aoTocar: _toca,
                  construtor: (_, _) => Container(
                    padding: const EdgeInsets.only(left: 8, right: 34),
                    decoration: BoxDecoration(
                      color: _em ? const Color.fromRGBO(255, 255, 255, .5) : null,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 18,
                          height: 18,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: k.ligado ? cor : null,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: cor, width: 1.8),
                          ),
                          child: k.ligado ? const Icone(Icones.certo, tamanho: 12, cor: branco) : null,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Txt(k.nome, 14.5, peso: 500, linhas: 1, cor: k.ligado ? tintaForte : Cores.apagado),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 2,
                top: 2,
                child: MenuAncorado(
                  key: _menu,
                  rotulo: k.nome,
                  aDireita: true,
                  larguraMinima: 236,
                  ancora: (_, aberto, alterna) => Opacity(
                    opacity: _em || aberto ? 1 : 0,
                    child: BotaoRedondo('Opções de ${k.nome}', Icones.tresPontos, alterna, casa: 26, tamanho: 16, dica: false),
                  ),
                  itens: (_) => [
                    ItemMenu(
                      soEste ? 'Mostrar todos' : 'Mostrar só este',
                      icone: const Icone(Icones.agendaSo, tamanho: 18, cor: tintaForte),
                      aoTocar: () => loja.so(k.id),
                    ),
                    const SeparadorMenu(),
                    FittedBox(
                      child: PaletaDeCores(
                        atual: k.cor,
                        casa: 20,
                        aoEscolher: (x) {
                          loja.pinta(k.id, x);
                          _menu.currentState?.fecha(devolve: true);
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
