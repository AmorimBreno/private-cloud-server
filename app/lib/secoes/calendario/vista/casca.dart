import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/widgets.dart';

import '../../../movimento/mola.dart';
import '../../../movimento/pecas/pecas.dart' show Pilula, PilulaAlvo, Rola;
import '../cartoes/base.dart';
import '../cartoes/cartao.dart';
import 'agenda.dart';
import 'aviso.dart';
import 'busca.dart';
import 'controle.dart';
import 'folha.dart';
import 'grade.dart';
import 'janela.dart';
import 'mes.dart';
import 'pecas.dart';

const _topo = 76.0;

/// A seção na tela: o cabeçalho, a vista e o que abre por cima.
class CascaDoCalendario extends StatefulWidget {
  const CascaDoCalendario(this.c, {super.key, this.ligacoes});
  final ControleCalendario c;
  final Widget Function(Widget)? ligacoes;
  @override
  State<CascaDoCalendario> createState() => CascaDoCalendarioState();
}

/// Uma vista montada, à mostra ou saindo.
class _Posta {
  _Posta(this.vista, double de) : m = Mola([de], rigidez: const Rigidez(215, 28), eps: .001);
  final Vista vista;
  final Mola m;
  final chave = GlobalKey();

  /// Entra de perto (escala menor que 1) ou de longe; ou de lado.
  double escala = 1, dx = 0;
  Offset foco = Offset.zero;
}

class CascaDoCalendarioState extends State<CascaDoCalendario> {
  ControleCalendario get c => widget.c;
  final _minuto = ValueNotifier<int>(Agora.minuto);
  late final _vistas = <_Posta>[_Posta(c.vista, 1)];
  final _voo = Mola([1], rigidez: const Rigidez(250, 29), eps: .001);
  List<(Evento, Rect, Rect)> _voam = const [];
  final _palco = GlobalKey();
  Timer? _tique;
  String _hoje = Agora.hoje;
  int _dir = 1;
  String _d = '';

  @override
  void initState() {
    super.initState();
    _d = c.d;
    c.addListener(_muda);
    WidgetsBinding.instance.addPostFrameCallback((_) => _liga());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tique?.cancel();
    if (!TickerMode.valuesOf(context).enabled) return;
    void bate() {
      final m = Agora.minuto;
      if (m != _minuto.value) _minuto.value = m;
      if (_hoje != Agora.hoje) setState(() => _hoje = Agora.hoje);
      _tique = Timer(Duration(seconds: 60 - DateTime.now().second), bate);
    }

    _tique = Timer(Duration(seconds: 60 - DateTime.now().second), bate);
  }

  @override
  void dispose() {
    _tique?.cancel();
    c.removeListener(_muda);
    c.viva = null;
    for (final v in _vistas) {
      v.m.dispose();
    }
    _voo.dispose();
    _minuto.dispose();
    super.dispose();
  }

  void _liga() {
    final s = _vistas.last.chave.currentState;
    if (s is VistaViva) c.viva = s as VistaViva;
  }

  void _muda() {
    if (!mounted) return;
    _dir = c.d.compareTo(_d) >= 0 ? 1 : -1;
    _d = c.d;
    if (_vistas.last.vista == c.vista) return setState(() {});
    final velha = _vistas.last, seco = calmo(context);
    final nova = _Posta(c.vista, 0);
    final caixa = _palco.currentContext!.findRenderObject()! as RenderBox;
    final de = c.viva?.lugarDoDia(c.d);
    final meio = de == null ? caixa.size.center(Offset.zero) : caixa.globalToLocal(de.center);
    if (velha.vista == Vista.agenda || nova.vista == Vista.agenda) {
      final s = nova.vista == Vista.agenda ? 1 : -1;
      nova.dx = 22.0 * s;
      velha.dx = -22.0 * s;
    } else {
      final perto = nova.vista.index > velha.vista.index;
      nova.escala = perto ? .93 : 1.06;
      velha.escala = perto ? 1.06 : .93;
      nova.foco = velha.foco = meio;
    }
    final antes = _lugares(velha);
    setState(() => _vistas.add(nova));
    velha.m.vai([0], semMovimento: seco).then((b) {
      if (!b || !mounted) return;
      setState(() => _vistas.remove(velha));
      velha.m.dispose();
    });
    nova.m.vai([1], semMovimento: seco);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _liga();
      if (!seco && _vistas.last == nova) _voa(antes, _lugares(nova));
    });
  }

  Map<String, Rect> _lugares(_Posta p) {
    final f = switch (p.chave.currentState) {
      final VistaMesState s => s.cena.fluxo,
      final VistaGradeState s => s.cena.fluxo,
      final VistaAgendaState s => s.cena.fluxo,
      _ => null,
    };
    final caixa = _palco.currentContext?.findRenderObject() as RenderBox?;
    final z = f?.raiz.currentContext?.findRenderObject() as RenderBox?;
    if (f == null || caixa == null || z == null) return const {};
    final tela = Offset.zero & caixa.size;
    return {
      for (final r in f.itens.values)
        if (r.attached && r.hasSize && !r.id.startsWith('rascunho'))
          // na régua da própria vista, sem a escala da entrada
          if (r.localToGlobal(Offset(0, p.vista == Vista.agenda ? 0 : _topo), ancestor: z) & r.size case final q
              when q.overlaps(tela))
            r.id: q,
    };
  }

  /// Os cartões que estão nas duas vistas vão de um lugar ao outro.
  void _voa(Map<String, Rect> de, Map<String, Rect> para) {
    final l = [
      for (final MapEntry(key: id, value: r) in de.entries)
        if (para[id] case final q?) if (c.loja.evento(id) case final e?) (e, r, q),
    ].take(40).toList();
    if (l.isEmpty) return;
    setState(() => _voam = l);
    _voo.x[0] = _voo.visto[0] = 0;
    _voo.vai([1]).then((b) {
      if (b && mounted) setState(() => _voam = const []);
    });
  }

  Widget _uma(_Posta p) {
    final f = switch (p.vista) {
      Vista.mes => VistaMes(c, key: p.chave),
      Vista.agenda => VistaAgenda(c, key: p.chave, minuto: _minuto),
      final v => VistaGrade(c, key: p.chave, umDia: v == Vista.dia, minuto: _minuto),
    };
    final viva = p == _vistas.last;
    return Positioned.fill(
      key: ObjectKey(p),
      child: IgnorePointer(
        ignoring: !viva,
        child: ExcludeFocus(
          excluding: !viva,
          child: ExcludeSemantics(
            excluding: !viva,
            child: Movido(
              repinta: p.m,
              opacidade: () => p.m.visto[0] >= 1 ? 1 : ((p.m.visto[0] - .3) / .6).clamp(0, 1),
              transforma: (_) {
                final k = 1 - p.m.visto[0];
                if (k == 0 || calmo(context)) return null;
                return matrizCss(dx: p.dx * k, sx: 1 + (p.escala - 1) * k, centro: p.foco);
              },
              child: Padding(
                padding: EdgeInsets.only(top: p.vista == Vista.agenda ? 0 : _topo),
                child: RepaintBoundary(child: f),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = Tinta(
      tintaForte,
      child: LayoutBuilder(
        builder: (context, z) => Stack(
          children: [
            Positioned.fill(
              child: ClipRect(
                key: _palco,
                child: Stack(
                  children: [
                    for (final p in _vistas) _uma(p),
                    if (_voam.isNotEmpty)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: ExcludeSemantics(
                            child: Movido(
                              repinta: _voo,
                              opacidade: () => ((1 - _voo.visto[0]) / .25).clamp(0, 1),
                              child: Stack(
                                children: [
                                  for (final (e, de, para) in _voam)
                                    CustomSingleChildLayout(
                                      delegate: _NoVoo(_voo, de, para),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(9),
                                        child: ColoredBox(
                                          color: tonsCartao(e.cor).fundo,
                                          child: Cartao(e, c.loja, Tamanho.linha),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            // só a agenda passa por baixo do cabeçalho
            if (c.vista == Vista.agenda)
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: _topo,
                child: ClipRect(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                    child: const ColoredBox(color: Color.fromRGBO(249, 249, 251, .6)),
                  ),
                ),
              ),
            Positioned(left: 0, right: 0, top: 0, height: _topo, child: _Cabecalho(c, z.maxWidth, _dir)),
            Positioned.fill(child: CamadaDeBusca(c)),
            Positioned.fill(child: CamadaDaJanela(c)),
            Positioned(left: 0, right: 0, bottom: 26, child: Center(child: AvisoDoCalendario(c))),
            Positioned.fill(child: TapRegion(groupId: c, child: CamadaDeFolhas(c))),
          ],
        ),
      ),
    );
    return widget.ligacoes?.call(f) ?? f;
  }
}

class _NoVoo extends SingleChildLayoutDelegate {
  _NoVoo(this.m, this.de, this.para) : super(relayout: m);
  final Mola m;
  final Rect de, para;
  Rect get _r => Rect.lerp(de, para, m.visto[0])!;
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) =>
      BoxConstraints.tight(Size(max(1, _r.width), max(1, _r.height)));
  @override
  Offset getPositionForChild(Size size, Size childSize) => _r.topLeft;
  @override
  bool shouldRelayout(_NoVoo o) => o.de != de || o.para != para;
}

class _Cabecalho extends StatelessWidget {
  const _Cabecalho(this.c, this.w, this.dir);
  final ControleCalendario c;
  final double w;
  final int dir;

  (String, String) get _titulo {
    final d = c.d;
    if (c.vista != Vista.semana) return (maiuscula(meses[mes(d) - 1]), '${ano(d)}');
    final (a, z) = Vista.semana.per(d);
    String m(String x) => w < 900 ? meses[mes(x) - 1].substring(0, 3) : meses[mes(x) - 1];
    if (mes(a) == mes(z)) return ('${diaDo(a)} a ${diaDo(z)} de ${m(z)}', '${ano(z)}');
    return ('${diaDo(a)} ${m(a).substring(0, 3)} a ${diaDo(z)} ${m(z).substring(0, 3)}', '${ano(z)}');
  }

  @override
  Widget build(BuildContext context) {
    final (t, a) = _titulo;
    final curto = w <= 900;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              label: '$t $a',
              excludeSemantics: true,
              child: _TrocaDeLinha(
                chave: c.vista == Vista.semana,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    children: [
                      Rola(t, direcao: dir, estilo: figtree(26, peso: 800, altura: 32 / 26, espaco: -.02)),
                      const SizedBox(width: 9),
                      Rola(
                        a,
                        direcao: dir,
                        estilo: figtree(26, peso: 500, altura: 32 / 26, espaco: -.02, cor: const Color(0xff6a6f7b)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          ValueListenableBuilder(
            valueListenable: c.buscando,
            builder: (_, busca, filho) => busca ? const SizedBox() : filho!,
            child: Row(
              spacing: curto ? 6 : 10,
              children: [
                _BotaoHoje(c),
                Row(
                  children: [
                    BotaoRedondo('Anterior', Icones.esquerda, c.anterior),
                    BotaoRedondo('Seguinte', Icones.direita, c.seguinte),
                  ],
                ),
                _Seletor(c, curto),
              ],
            ),
          ),
          SizedBox(width: curto ? 44 : 46),
        ],
      ),
    );
  }
}

/// Muda de linha inteira quando a forma do título muda.
class _TrocaDeLinha extends StatelessWidget {
  const _TrocaDeLinha({required this.chave, required this.child});
  final Object chave;
  final Widget child;
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: Duration(milliseconds: calmo(context) ? 0 : 300),
    reverseDuration: Duration(milliseconds: calmo(context) ? 0 : 130),
    layoutBuilder: (atual, antes) => Stack(alignment: Alignment.centerLeft, children: [...antes, ?atual]),
    transitionBuilder: (f, v) => FadeTransition(
      opacity: v,
      child: SlideTransition(position: v.drive(Tween(begin: const Offset(0, .4), end: Offset.zero)), child: f),
    ),
    child: KeyedSubtree(key: ValueKey(chave), child: child),
  );
}

class _BotaoHoje extends StatelessWidget {
  const _BotaoHoje(this.c);
  final ControleCalendario c;
  @override
  Widget build(BuildContext context) {
    final fora = !c.temHoje, antes = c.vendo.$1.compareTo(Agora.hoje) > 0;
    return IgnorePointer(
      ignoring: !fora,
      child: ExcludeFocus(
        excluding: !fora,
        child: ExcludeSemantics(
          excluding: !fora,
          child: Anda(
            alvo: fora ? 1 : 0,
            ms: 240,
            construtor: (_, v) => FadeTransition(
              opacity: v,
              child: SlideTransition(
                position: v.drive(Tween(begin: const Offset(.16, 0), end: Offset.zero)),
                child: BotaoTexto(
                  'Hoje',
                  c.hoje,
                  altura: 36,
                  lado: 14,
                  fundo: .055,
                  icone: antes ? Icones.agendaEsq : Icones.agendaDir,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Seletor extends StatelessWidget {
  const _Seletor(this.c, this.curto);
  final ControleCalendario c;
  final bool curto;
  @override
  Widget build(BuildContext context) => Container(
    height: 38,
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(color: const Color.fromRGBO(22, 24, 29, .055), borderRadius: BorderRadius.circular(99)),
    child: Pilula(
      ativo: c.vista,
      raio: 99,
      cor: branco,
      sombra: [sombraCss(1, 3, .1)],
      child: Row(
        children: [
          for (final v in Vista.values)
            PilulaAlvo(
              id: v,
              child: Clicavel(
                rotulo: v.nome,
                escolhido: v == c.vista,
                aoTocar: () => c.vai(vista: v),
                construtor: (_, q) => Container(
                  height: 32,
                  alignment: Alignment.center,
                  padding: EdgeInsets.symmetric(horizontal: curto ? 11 : 15),
                  child: Txt(
                    v.nome,
                    14,
                    linha: 20,
                    peso: 600,
                    cor: v == c.vista || q.apontado ? tintaForte : Cores.apagado,
                    linhas: 1,
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
