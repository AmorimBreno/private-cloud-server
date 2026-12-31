import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/widgets.dart';

import '../../../movimento/pecas/pecas.dart' show Pilula, PilulaAlvo, Rola;
import '../cartoes/base.dart';
import 'agenda.dart';
import 'aviso.dart';
import 'busca.dart';
import 'controle.dart';
import 'folha.dart';
import 'grade.dart';
import 'janela.dart';
import 'mes.dart';
import 'passagem.dart';
import 'pecas.dart';
import 'teclado.dart';

const _topo = topoDaVista;

/// A seção na tela: o cabeçalho, a vista e o que abre por cima.
class CascaDoCalendario extends StatefulWidget {
  const CascaDoCalendario(this.c, {super.key, this.ligacoes});
  final ControleCalendario c;
  final Widget Function(Widget)? ligacoes;
  @override
  State<CascaDoCalendario> createState() => CascaDoCalendarioState();
}

class CascaDoCalendarioState extends State<CascaDoCalendario> {
  ControleCalendario get c => widget.c;
  final _minuto = ValueNotifier<int>(Agora.minuto);
  late final _vistas = <Posta>[Posta(c.vista, 1)];
  late Posta _em = _vistas.first;
  final _voos = Voos();
  final _palco = GlobalKey();
  Timer? _tique;
  String _hoje = Agora.hoje;
  int _dir = 1;
  String _d = '';

  @override
  void initState() {
    super.initState();
    _d = c.d;
    PeloTeclado.liga();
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
    PeloTeclado.desliga();
    c.removeListener(_muda);
    c.viva = null;
    for (final v in _vistas) {
      v.m.dispose();
    }
    _voos.dispose();
    _minuto.dispose();
    super.dispose();
  }

  void _liga() {
    final s = _em.chave.currentState;
    if (s is VistaViva) c.viva = s as VistaViva;
  }

  RenderBox get _caixa => _palco.currentContext!.findRenderObject()! as RenderBox;

  /// Quanto maior, mais perto: do mês para o dia a gente entra; de volta, sai.
  static int _perto(Vista v) => v == Vista.agenda ? 0 : v.index + 1;

  void _muda() {
    if (!mounted) return;
    _dir = c.d.compareTo(_d) >= 0 ? 1 : -1;
    _d = c.d;
    if (_em.vista == c.vista) return setState(() {});
    final velha = _em, seco = calmo(context), meio = _vistas.any((p) => p.m.anda);
    var nova = _vistas.where((p) => p.vista == c.vista).firstOrNull;
    final ja = nova != null;
    nova ??= Posta(c.vista, 0);
    if (ja) (nova.chave.currentState! as VistaViva).vai(c.d);
    _em = nova;

    final volta = ja && velha.par == nova && nova.par == velha;
    final entra = _perto(nova.vista) > _perto(velha.vista), perto = entra ? nova : velha;
    if (!volta) {
      final j = _perto(nova.vista) > 0 && _perto(velha.vista) > 0 ? _janela(perto.vista, entra ? velha : null) : null;
      final solta = meio && velha.y < .97;
      final s = (nova.vista.index - velha.vista.index).sign;
      Modo modo(Posta p, int s) => j == null ? ModoLado(s) : p == perto ? ModoJanela(j) : ModoFoco(j.center);
      solta ? _congela(velha) : velha.modo = modo(velha, -s);
      nova.modo = !ja
          ? modo(nova, s)
          : nova.y > .05 && nova.modo is! ModoSome
          ? nova.modo
          : ModoLado(s);
      velha.par = nova;
      nova.par = velha;
    }
    velha.z = velha == perto && _perto(nova.vista) > 0 ? 2 : 1;
    nova.z = nova == perto || _perto(velha.vista) == 0 ? 3 : 1;
    for (final p in _vistas) {
      if (p == velha || p == nova || p.modo is ModoSome) continue;
      _congela(p);
      p.z = 0;
    }
    final n = nova;
    setState(() {
      if (!ja) _vistas.add(n);
    });
    n.m.vai([1], semMovimento: seco).then((b) {
      if (b && mounted && _em == n) setState(() => n.modo = null);
    });
    for (final p in [..._vistas]) {
      if (p == n || (p != velha && p.m.alvo[0] == 0)) continue;
      p.m.vai([0], semMovimento: seco).then((b) {
        if (!b || !mounted || _em == p) return;
        setState(() => _vistas.remove(p));
        p.m.dispose();
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _em != n) return;
      _liga();
      if (seco) return;
      _decola(velha, n, meio);
    });
  }

  void _congela(Posta p) {
    p.modo = ModoSome(p.y, p.opacidade, p.fundo);
  }

  /// Os dias da vista de perto, onde eles estão na de longe. Quando a de longe
  /// ainda vai nascer, o lugar é o que ela terá: o mês se sabe de cor.
  Rect? _janela(Vista perto, Posta? longe) {
    final caixa = _caixa, p = Size(caixa.size.width, caixa.size.height - _topo);
    final (a, z) = perto.per(c.d);
    Rect? u;
    if (longe != null) {
      final s = longe.chave.currentState! as VistaViva;
      for (var i = 0; i <= entreDias(a, z); i++) {
        final d = mais(a, i), r = s is VistaGradeState ? s.colunaDoDia(d) : s.lugarDoDia(d);
        if (r != null) u = u?.expandToInclude(r) ?? r;
      }
      if (u == null) return null;
      u = (caixa.globalToLocal(u.topLeft) & u.size).shift(const Offset(0, -_topo));
    } else {
      u = c.vista == Vista.mes ? VistaMesState.lugarDosDias(p, c.d, a, z) : VistaGradeState.colunaNaSemana(p, a);
    }
    u = u.intersect(Offset.zero & p);
    return u.width < 8 || u.height < 8 ? null : u;
  }

  Map<String, Pouso> _lugares(Posta p) {
    final f = p.fluxo, caixa = _caixa;
    final z = f?.raiz.currentContext?.findRenderObject() as RenderBox?;
    if (f == null || z == null) return const {};
    final topo = p.vista == Vista.agenda ? 0.0 : _topo;
    final tela = Rect.fromLTRB(0, _topo, caixa.size.width, caixa.size.height).inflate(1);
    return {
      for (final MapEntry(key: k, value: r) in f.itens.entries)
        if (r.attached && r.hasSize && !r.size.isEmpty && !r.id.startsWith('rascunho'))
          // na régua da própria vista, sem a escala da entrada
          if (r.localToGlobal(Offset(0, topo), ancestor: z) & r.size case final q)
            if (q.intersect(tela) case final i when i.width > 0 && i.height > 0 && i.width * i.height > q.width * q.height * .97)
              r.id: (k: k, r: q, raio: min(r.raio, q.height / 2), alfa: r.alfa),
    };
  }

  /// Os cartões e o número que estão nas duas vistas vão de um lugar ao outro.
  void _decola(Posta velha, Posta nova, bool meio) {
    final antes = _lugares(velha), depois = _lugares(nova);
    final vao = {for (final id in depois.keys) if (antes.containsKey(id) || _voos.tem(id)) id}.take(40).toSet();
    _voos.larga(vao);
    final escala = MediaQuery.devicePixelRatioOf(context), caixa = _caixa;
    if (vao.isNotEmpty) {
      final retrato = vao.every(_voos.tem) ? null : Retrato.de(velha, caixa, escala);
      for (final id in vao) {
        final e = c.loja.evento(id);
        if (e == null || (retrato == null && !_voos.tem(id))) continue;
        _voos.decola(
          id,
          tonsCartao(e.cor).fundo,
          de: antes[id] == null ? null : (velha.fluxo!, antes[id]!),
          retrato: retrato,
          para: (nova.fluxo!, depois[id]!),
        );
      }
      // a vista nova começa a aparecer em .3: até lá os cartões dela se montam
      void espia() {
        if (_em != nova || nova.y >= .27) nova.m.removeListener(espia);
        if (_em != nova || nova.y < .27) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _em != nova || _voos.vazio) return;
          if (Retrato.de(nova, _caixa, escala) case final r?) _voos.chega(r, _lugares(nova));
        });
      }

      nova.m.addListener(espia);
    }
    if (meio) return _voos.soltaNumero();
    final a = velha.fluxo?.numeros[c.d], b = nova.fluxo?.numeros[c.d];
    if (a == null || b == null) return;
    Rect onde(RenderNumero n, Posta p) =>
        MatrixUtils.transformRect(
          n.getTransformTo(p.fluxo!.raiz.currentContext!.findRenderObject()),
          Offset.zero & n.size,
        ).shift(Offset(0, p.vista == Vista.agenda ? 0 : _topo));
    final ra = onde(a, velha), rb = onde(b, nova), tela = Offset.zero & caixa.size;
    if (ra.overlaps(tela) && rb.overlaps(tela)) _voos.numero(a, b, ra, rb);
  }

  Widget _uma(Posta p) {
    final f = p.corpo ??= RepaintBoundary(
      key: p.foto,
      child: switch (p.vista) {
        Vista.mes => VistaMes(c, key: p.chave),
        Vista.agenda => VistaAgenda(c, key: p.chave, minuto: _minuto),
        final v => VistaGrade(c, key: p.chave, umDia: v == Vista.dia, minuto: _minuto),
      },
    );
    final viva = p == _em;
    return Positioned(
      key: ObjectKey(p),
      left: 0,
      right: 0,
      bottom: 0,
      top: p.vista == Vista.agenda ? 0 : _topo,
      child: IgnorePointer(
        ignoring: !viva,
        child: ExcludeFocus(
          excluding: !viva,
          child: ExcludeSemantics(
            excluding: !viva,
            child: Movido(
              repinta: p.m,
              recorte: p.recorte,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CustomPaint(
                    painter: Pinta((c, z) {
                      final a = p.fundo;
                      if (a > 0) c.drawRect(Offset.zero & z, Paint()..color = const Color(0xfffbfbfd).withValues(alpha: a));
                    }, p, repaint: p.m),
                  ),
                  Movido(repinta: p.m, opacidade: () => p.opacidade, transforma: p.transforma, child: f),
                ],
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
                    for (final p in [..._vistas]..sort((a, b) => a.z - b.z)) _uma(p),
                    Positioned.fill(child: CamadaDeVoos(_voos)),
                  ],
                ),
              ),
            ),
            // só a agenda passa por baixo do cabeçalho
            if (_vistas.any((p) => p.vista == Vista.agenda))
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
