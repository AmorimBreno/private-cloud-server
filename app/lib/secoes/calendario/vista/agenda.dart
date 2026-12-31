import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../movimento/mola.dart';
import '../cartoes/base.dart';
import '../cartoes/cartao.dart';
import 'atras.dart';
import 'controle.dart';
import 'fluxo.dart';
import 'pecas.dart';

/// O que cada pedaço da agenda é.
sealed class Trecho {}

class TrechoMes extends Trecho {
  TrechoMes(this.m);
  final String m;
}

class TrechoDia extends Trecho {
  TrechoDia(this.d, this.evs);
  final String d;
  final List<Evento> evs;
}

class TrechoVago extends Trecho {
  TrechoVago(this.a, this.z, this.longo);
  final String a, z;

  /// Um evento de vários dias que atravessa este vão.
  final Evento? longo;
}

/// Os trechos de [a] a [z]: os dias com algo, os de [sempre] e os vãos.
List<Trecho> trechosDaAgenda(List<Evento> eventos, String a, String z, Set<String> sempre) {
  final por = <String, List<Evento>>{for (final d in sempre) if (d.compareTo(a) >= 0 && d.compareTo(z) <= 0) d: []};
  for (final e in eventos) {
    if (e.d.compareTo(a) >= 0 && e.d.compareTo(z) <= 0) (por[e.d] ??= []).add(e);
  }
  final longos = [for (final e in eventos) if (e.df != null && e.dura < 1440 == false || (e.dia && e.df != null)) e];
  final dias = por.keys.toList()..sort();
  final r = <Trecho>[];
  void vago(String x, String y) {
    if (x.compareTo(y) > 0) return;
    r.add(TrechoVago(x, y, longos.where((e) => e.d.compareTo(x) < 0 && e.ultimoDia.compareTo(x) >= 0).firstOrNull));
  }

  // um vão não atravessa o mês: cada mês tem o título dele
  var m = a.substring(0, 7), de = '$m-01'.compareTo(a) < 0 ? a : '$m-01', i = 0;
  while (true) {
    final fim = '$m-${z2(diasNoMes(m))}', ate = fim.compareTo(z) < 0 ? fim : z;
    r.add(TrechoMes(m));
    var x = de;
    while (i < dias.length && dias[i].compareTo(ate) <= 0) {
      vago(x, mais(dias[i], -1));
      r.add(TrechoDia(dias[i], por[dias[i]]!));
      x = mais(dias[i], 1);
      i++;
    }
    vago(x, ate);
    if (ate == z) break;
    m = mesMais(m, 1);
    de = '$m-01';
  }
  return r;
}

class VistaAgenda extends StatefulWidget {
  const VistaAgenda(this.c, {super.key, required this.minuto});
  final ControleCalendario c;
  final ValueNotifier<int> minuto;
  @override
  State<VistaAgenda> createState() => VistaAgendaState();
}

const _vao = 120;

class VistaAgendaState extends State<VistaAgenda> implements VistaViva {
  ControleCalendario get c => widget.c;
  late final cena = Cenario(c);
  late final _rola = ScrollController(keepScrollOffset: false, initialScrollOffset: _inicio);
  final _foco = FocusNode(debugLabel: 'agenda');
  final _centro = UniqueKey();
  final _dias = <String, GlobalKey>{};
  final _entra = Mola([100], rigidez: Molas.altura);
  late String _meio = c.d;

  /// Hoje tem um respiro em cima, que começa escondido.
  double get _inicio => _meio == Agora.hoje ? 64 : 0;

  /// Meses antes e depois do centro já calculados, em blocos de [_vao] dias.
  int _antes = 1, _depois = 2;
  List<Trecho> _cima = const [], _baixo = const [];
  String? _sumida;
  int _versao = 0;

  @override
  void initState() {
    super.initState();
    _conta();
    c.loja.addListener(_refaz);
    c.rascunho.addListener(_refaz);
    widget.minuto.addListener(_passa);
    _rola.addListener(_rolou);
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _rolou() : null);
  }

  void _passa() => setState(() {});

  @override
  void dispose() {
    c.loja.removeListener(_refaz);
    c.rascunho.removeListener(_refaz);
    widget.minuto.removeListener(_passa);
    _rola.dispose();
    _foco.dispose();
    _entra.dispose();
    cena.fluxo.solta();
    super.dispose();
  }

  void _conta() {
    final a = mais(_meio, -_vao * _antes), z = mais(_meio, _vao * _depois);
    final evs = [...c.loja.entre(a, z), ?c.rascunho.value];
    final l = trechosDaAgenda(evs, a, z, {Agora.hoje, _meio});
    final i = l.indexWhere((t) => t is TrechoDia && t.d == _meio);
    _cima = l.sublist(0, i).reversed.toList();
    _baixo = l.sublist(i);
    _versao++;
  }

  void _refaz() {
    if (!mounted) return;
    cena.fluxo.mede(seco: calmo(context));
    setState(_conta);
  }

  void _rolou() {
    if (!_rola.hasClients) return;
    final p = _rola.position;
    // até uns quatro anos para cada lado
    if (p.pixels > p.maxScrollExtent - 1500 && _depois < 12) {
      setState(() {
        _depois++;
        _conta();
      });
    } else if (p.pixels < p.minScrollExtent + 1500 && _antes < 12) {
      setState(() {
        _antes++;
        _conta();
      });
    }
    // os lugares novos só valem depois do quadro
    if (_vaiDizer) return;
    _vaiDizer = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _vaiDizer = false;
      if (mounted) _diz();
    });
  }

  bool _vaiDizer = false;

  void _diz() {
    final caixa = cena.fluxo.raiz.currentContext?.findRenderObject() as RenderBox?;
    if (caixa == null) return;
    String? a, z;
    for (final MapEntry(key: d, value: k) in _dias.entries) {
      final r = k.currentContext?.findRenderObject();
      if (r is! RenderBox || !r.attached || !r.hasSize) continue;
      final y = r.localToGlobal(Offset.zero, ancestor: caixa).dy;
      if (y + r.size.height < 130 || y > caixa.size.height - 40) continue;
      if (a == null || d.compareTo(a) < 0) a = d;
      if (z == null || d.compareTo(z) > 0) z = d;
    }
    if (a == null) return;
    if (a != c.d) c.vai(d: a, quieto: true);
    c.mostra(a, z!);
  }

  @override
  void vai(String d) {
    final k = _dias[d]?.currentContext;
    if (k != null && k.mounted && _rola.hasClients) {
      final r = k.findRenderObject()! as RenderBox;
      final alvo = RenderAbstractViewport.of(r).getOffsetToReveal(r, 0).offset - _folgaTopo(d);
      if ((alvo - _rola.offset).abs() < 4000) {
        calmo(context)
            ? _rola.jumpTo(alvo)
            : _rola.animateTo(alvo, duration: const Duration(milliseconds: 420), curve: curvaPadrao);
        return;
      }
    }
    setState(() {
      _meio = d;
      _antes = 1;
      _depois = 2;
      _conta();
    });
    _rola.jumpTo(_inicio);
    if (!calmo(context)) {
      _entra.x[0] = _entra.visto[0] = 0;
      _entra.vai([100]);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _diz() : null);
  }

  double _folgaTopo(String d) => d == Agora.hoje ? 12 : 76;

  @override
  Rect? lugarDoDia(String d) {
    final r = _dias[d]?.currentContext?.findRenderObject();
    if (r is! RenderBox || !r.attached) return null;
    return r.localToGlobal(Offset.zero) & Size(min(r.size.width, 300), min(r.size.height, 120));
  }

  @override
  (Rect, String)? lugar(String id) => cena.fluxo.lugar(id);
  @override
  void esconde(String? k) {
    if (_sumida != null) cena.fluxo.mostra(_sumida!);
    _sumida = k;
    if (k != null) cena.fluxo.esconde(k);
  }

  @override
  void acena(String id) {
    if (cena.fluxo.lugar(id) case (_, final k)?) cena.fluxo.acena(k);
  }

  @override
  void foca() => _foco.requestFocus();

  KeyEventResult _tecla(FocusNode n, KeyEvent ev) {
    if (ev is KeyUpEvent || !_rola.hasClients) return KeyEventResult.ignored;
    final k = ev.logicalKey;
    final s = k == LogicalKeyboardKey.arrowDown ? 1 : (k == LogicalKeyboardKey.arrowUp ? -1 : 0);
    if (s != 0) {
      s > 0 ? FocusScope.of(context).nextFocus() : FocusScope.of(context).previousFocus();
      return KeyEventResult.handled;
    }
    final p = k == LogicalKeyboardKey.pageDown ? 1 : (k == LogicalKeyboardKey.pageUp ? -1 : 0);
    if (p == 0) return KeyEventResult.ignored;
    _rola.animateTo(
      (_rola.offset + p * _rola.position.viewportDimension * .8).clamp(
        _rola.position.minScrollExtent,
        _rola.position.maxScrollExtent,
      ),
      duration: const Duration(milliseconds: 260),
      curve: curvaPadrao,
    );
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _foco,
    onKeyEvent: _tecla,
    child: LayoutBuilder(
      builder: (context, z) {
        final m = _Medidas(z.maxWidth, z.maxHeight);
        SliverList lista(List<Trecho> l, {Key? chave}) => SliverList.builder(
          key: chave,
          itemCount: l.length,
          itemBuilder: (_, i) => _trecho(l[i], m),
        );
        return Stack(
          key: cena.fluxo.raiz,
          children: [
            Positioned.fill(
              child: Movido(
                repinta: _entra,
                opacidade: () => (_entra.visto[0] / 100).clamp(0, 1),
                child: CustomScrollView(
                  controller: _rola,
                  center: _centro,
                  anchor: min(.5, 76 / max(1, z.maxHeight)),
                  slivers: [
                    lista(_cima),
                    lista(_baixo, chave: _centro),
                    SliverToBoxAdapter(child: SizedBox(height: z.maxHeight * .6)),
                  ],
                ),
              ),
            ),
            Positioned.fill(child: Fantasmas(cena.fluxo)),
          ],
        );
      },
    ),
  );

  Widget _trecho(Trecho t, _Medidas m) => switch (t) {
    TrechoMes(m: final q) => Padding(
      key: ValueKey('m$q'),
      padding: const EdgeInsets.fromLTRB(28, 58, 28, 14),
      child: Row(
        children: [
          Txt(maiuscula(meses[mes('$q-01') - 1]), 26, linha: 32, peso: 800, espaco: -.02),
          Txt(' ${ano('$q-01')}', 26, linha: 32, peso: 500, espaco: -.02, cor: const Color(0xff6a6f7b)),
        ],
      ),
    ),
    final TrechoVago v => _Vago(v, m, () => c.cria(d: v.a, de: null), key: ValueKey('v${v.a}')),
    final TrechoDia d => KeyedSubtree(
      key: _dias[d.d] ??= GlobalKey(),
      child: _Dia(d, m, cena, widget.minuto.value, _versao, c.rascunho.value?.id),
    ),
  };
}

class _Medidas {
  _Medidas(double w, this.alto)
    : col = (w * .25).clamp(190.0, 372.0),
      num = (w * .122).clamp(92.0, 164.0),
      nome = (w * .019).clamp(17.0, 22.0),
      hr = w <= 860 ? 72 : 78,
      largo = w >= 1380;
  final double col, num, nome, hr, alto;
  final bool largo;
}

class _Vago extends StatelessWidget {
  const _Vago(this.v, this.m, this.aoTocar, {super.key});
  final TrechoVago v;
  final _Medidas m;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final n = entreDias(v.a, v.z) + 1;
    final t = n == 1
        ? '${diasSemana[diaSemana(v.a)]}, ${diaDo(v.a)}'
        : '${diaDo(v.a)} a ${diaDo(v.z)} de ${meses[mes(v.a) - 1]}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 2, 28, 14),
      child: Clicavel(
        rotulo: 'Novo evento, $t',
        aoTocar: aoTocar,
        raio: 14,
        escala: 1,
        construtor: (_, q) => SizedBox(
          height: 44,
          child: Row(
            children: [
              SizedBox(
                width: m.col + m.hr,
                child: CustomPaint(
                  size: const Size.fromHeight(5),
                  painter: Pinta((c, z) {
                    for (var i = 0; i < min(7, n); i++) {
                      c.drawCircle(Offset(5.5 + i * 11, z.height / 2), 2.5, Paint()..color = const Color(0xffb3b7c2));
                    }
                  }, n),
                ),
              ),
              Txt(t, 14.5, peso: 500, cor: q.apontado ? tintaForte : Cores.apagado, linhas: 1),
              if (v.longo case final e?) ...[
                const SizedBox(width: 14),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: tonsCartao(e.cor).cheia),
                ),
                const SizedBox(width: 7),
                Flexible(child: Txt(e.titulo, 14.5, peso: 500, cor: Cores.apagado, linhas: 1)),
              ],
              const SizedBox(width: 12),
              if (q.apontado || q.foco) const Icone(Icones.mais, tamanho: 18, cor: tintaForte),
            ],
          ),
        ),
      ),
    );
  }
}

class _Dia extends StatefulWidget {
  const _Dia(this.t, this.m, this.cena, this.minuto, this.versao, this.novo);
  final TrechoDia t;
  final _Medidas m;
  final Cenario cena;
  final int minuto, versao;
  final String? novo;
  @override
  State<_Dia> createState() => _DiaState();
}

class _DiaState extends State<_Dia> {
  bool _em = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.t, m = widget.m, d = t.d, c = widget.cena.c;
    final hoje = d == Agora.hoje, foi = d.compareTo(Agora.hoje) < 0;
    final inteiro = [for (final e in t.evs) if (e.dia) e], horas = [for (final e in t.evs) if (!e.dia) e];
    final estada = c.loja.estadas(d, d).where((s) => s.d.compareTo(d) < 0 && s.df.compareTo(d) > 0).firstOrNull;
    final numero = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.topLeft,
            child: Padding(
              padding: EdgeInsets.only(top: m.num * .045),
              child: Transform.translate(
                offset: Offset(-m.num * .022, 0),
                child: Txt(
                  '${diaDo(d)}',
                  m.num,
                  linha: m.num * .74,
                  peso: 800,
                  espaco: -.065,
                  cor: foi ? const Color(0xff868b98) : tintaForte,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 3,
            children: [
              Txt(
                hoje ? 'Hoje' : diasSemana[diaSemana(d)],
                m.nome,
                linha: m.nome * 1.15,
                peso: 700,
                espaco: -.015,
                cor: hoje
                    ? const Color(0xffcf3a2d)
                    : foi
                    ? const Color(0xff868b98)
                    : tintaForte,
                linhas: 1,
              ),
              if (hoje || estada != null)
                Txt(
                  [if (hoje) diasSemana[diaSemana(d)], if (estada != null) 'em ${estada.titulo}'].join(', '),
                  13.5,
                  peso: 500,
                  cor: Cores.apagado,
                  linhas: 1,
                ),
              AnimatedOpacity(
                opacity: _em ? 1 : 0,
                duration: const Duration(milliseconds: 160),
                child: Transform.translate(
                  offset: const Offset(-8, 0),
                  child: BotaoRedondo(
                    'Novo evento em ${dataLonga(d)}',
                    Icones.mais,
                    () => c.cria(d: d),
                    tamanho: 18,
                    dica: false,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
    Widget cartao(Evento e) => CartaoVivo(
      key: ValueKey(e.id),
      cena: widget.cena,
      e: e,
      k: e.id,
      tamanho: Tamanho.cheio,
      raio: 18,
      novo: e.id == widget.novo,
    );
    final grade = LayoutBuilder(
      builder: (_, z) {
        final n = max(1, ((z.maxWidth + 10) / 282).floor()), w = (z.maxWidth - (n - 1) * 10) / n;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [for (final e in inteiro) SizedBox(width: min(w, z.maxWidth), child: cartao(e))],
        );
      },
    );
    final dasHoras = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, e) in _comAgora(horas, hoje, foi).indexed) ...[
          if (i > 0) const SizedBox(height: 10),
          if (e is Evento)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: m.hr, child: _hora(e, hoje, foi)),
                Expanded(child: cartao(e)),
              ],
            )
          else if (e is int)
            Row(
              children: [
                SizedBox(
                  width: m.hr,
                  height: 26,
                  child: CustomPaint(
                    painter: Pinta((c, z) {
                      for (var y = 5.0; y < 24; y += 8) {
                        c.drawCircle(Offset(7, y), 1.8, Paint()..color = const Color(0xffb3b7c2));
                      }
                    }, 0),
                  ),
                ),
                Txt('${duracaoTexto(e)} livres', 13.5, linha: 26, peso: 500, cor: Cores.apagado),
              ],
            )
          else
            _agoraAqui(m.hr),
        ],
      ],
    );
    final lado = m.largo && inteiro.isNotEmpty && horas.isNotEmpty;
    final conteudo = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hoje) FicouParaTras(c, key: const ValueKey('atras')),
        if (inteiro.isNotEmpty && !lado) Padding(padding: EdgeInsets.only(left: m.hr), child: grade),
        if (inteiro.isNotEmpty && !lado && horas.isNotEmpty) const SizedBox(height: 10),
        if (horas.isNotEmpty) dasHoras,
      ],
    );
    return MouseRegion(
      opaque: false,
      onEnter: (_) => setState(() => _em = true),
      onExit: (_) => setState(() => _em = false),
      child: Padding(
        padding: EdgeInsets.fromLTRB(28, hoje ? 82 : 18, 28, 30),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: m.col,
              child: _Grudado(rola: Scrollable.of(context).position, topo: 94, child: numero),
            ),
            Flexible(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: 620 + m.hr, minHeight: m.num * .86),
                child: conteudo,
              ),
            ),
            if (lado) ...[
              const SizedBox(width: 44),
              ConstrainedBox(constraints: const BoxConstraints(maxWidth: 300), child: grade),
            ],
          ],
        ),
      ),
    );
  }

  /// Os eventos com hora, a linha do agora e os tempos livres de 2h a 6h30.
  List<Object> _comAgora(List<Evento> l, bool hoje, bool foi) {
    final r = <Object>[], m = widget.minuto;
    var fim = -1, posto = !hoje;
    for (final e in l) {
      if (!posto && e.ini > m && fim <= m) {
        r.add('agora');
        posto = true;
      } else if (fim >= 0 && e.ini - fim >= 120 && e.ini - fim <= 390 && (!hoje || e.ini > m) && !foi) {
        r.add(e.ini - fim);
      }
      r.add(e);
      fim = max(fim, e.ini + e.dura);
    }
    if (!posto && l.isNotEmpty && fim <= m) r.add('agora');
    return r;
  }

  Widget _hora(Evento e, bool hoje, bool foi) {
    final m = widget.minuto, passou = foi || (hoje && e.ini + e.dura < m), agora = hoje && e.ini <= m && e.ini + e.dura > m;
    final cor = passou ? const Color(0xff757a87) : tintaForte;
    return Padding(
      padding: const EdgeInsets.only(top: 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Txt(horaTexto(e.h), 17, linha: 20.4, peso: 700, espaco: -.01, cor: cor, iguais: true, linhas: 1),
          if (agora) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Txt(hora(m), 14, peso: 700, cor: const Color(0xffcf3a2d), iguais: true),
                const SizedBox(width: 9),
                Expanded(child: SizedBox(height: 10, child: CustomPaint(painter: Pinta((c, z) => _fio(c, z, true), 0)))),
                const SizedBox(width: 6),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _agoraAqui(double hr) => SizedBox(
    height: 22,
    child: Row(
      children: [
        SizedBox(
          width: hr,
          child: Txt(hora(widget.minuto), 14, peso: 700, cor: const Color(0xffcf3a2d), iguais: true),
        ),
        Expanded(child: SizedBox(height: 10, child: CustomPaint(painter: Pinta((c, z) => _fio(c, z, false), 0)))),
      ],
    ),
  );

  static void _fio(Canvas c, Size z, bool noFim) {
    final p = Paint()..color = const Color(0xffe0483a);
    c
      ..drawRRect(RRect.fromLTRBR(0, z.height / 2 - 1, z.width, z.height / 2 + 1, const Radius.circular(1)), p)
      ..drawCircle(Offset(noFim ? z.width : 0, z.height / 2), 5, p);
  }
}

/// `position: sticky`: o número acompanha a rolagem enquanto o dia dele durar.
class _Grudado extends SingleChildRenderObjectWidget {
  const _Grudado({required this.rola, required this.topo, required super.child});
  final ScrollPosition rola;
  final double topo;
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderGrudado(rola, topo);
  @override
  void updateRenderObject(BuildContext context, _RenderGrudado renderObject) => renderObject
    ..rola = rola
    ..topo = topo;
}

class _RenderGrudado extends RenderProxyBox {
  _RenderGrudado(this._rola, this.topo);
  ScrollPosition _rola;
  double topo;
  set rola(ScrollPosition p) {
    if (p == _rola) return;
    if (attached) {
      _rola.removeListener(markNeedsPaint);
      p.addListener(markNeedsPaint);
    }
    _rola = p;
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _rola.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _rola.removeListener(markNeedsPaint);
    super.detach();
  }

  double get _desce {
    var linha = parent;
    while (linha != null && linha is! RenderFlex) {
      linha = linha.parent;
    }
    final v = RenderAbstractViewport.maybeOf(this);
    if (v == null || linha is! RenderFlex) return 0;
    final y = MatrixUtils.transformPoint(getTransformTo(v), Offset.zero).dy;
    return (topo - y).clamp(0.0, max(0.0, linha.size.height - size.height));
  }

  @override
  bool get isRepaintBoundary => false;

  @override
  void paint(PaintingContext context, Offset offset) => super.paint(context, offset + Offset(0, _desce));

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) => transform.translateByDouble(0, _desce, 0, 1);

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      child!.hitTest(result, position: position - Offset(0, _desce));
}
