import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../cena/estante.dart' show ItemFila;
import '../../../cena/lente.dart';
import '../../../cena/motor.dart';
import '../../../cena/obra.dart';
import '../../../comum/botao.dart';
import '../../../comum/cores.dart';
import '../../../comum/estrelas.dart';
import '../../../comum/icones.dart';
import '../../../comum/interacao.dart';
import '../../../comum/tipo.dart';
import '../../../movimento/mola.dart';
import '../../../movimento/pecas/base.dart';
import '../../../movimento/pecas/rola.dart';
import '../../../movimento/transicao.dart';
import 'campo_pagina.dart';
import 'controle_pagina.dart' show andaMola;
import 'folhas.dart';
import 'olho.dart';
import 'regua_da_fileira.dart';
import 'textos.dart';

/// Tudo o que fica por cima da prateleira aberta: nome, títulos, leitura e a
/// régua da fileira.
class PorCimaAberta extends StatefulWidget {
  const PorCimaAberta({
    super.key,
    required this.motor,
    required this.foco,
    required this.hoje,
    this.busca,
  });
  final MotorEstante motor;
  final FocusNode foco;
  final DateTime Function() hoje;
  final Widget? busca;

  @override
  State<PorCimaAberta> createState() => _PorCimaAbertaState();
}

class _PorCimaAbertaState extends State<PorCimaAberta>
    with SingleTickerProviderStateMixin {
  // Entram em cadeia, cada um com o próprio atraso; saem juntos.
  late final TransicoesCss _t = TransicoesCss(this, [
    for (var i = 0; i < 8; i++) Transicao(duracao: 300, curva: Curves.easeOut),
  ], aoParar: () => setState(() {}));
  bool _livre = false;
  MotorEstante get m => widget.motor;

  @override
  void initState() {
    super.initState();
    m.abertaLivre.addListener(_mudou);
  }

  @override
  void dispose() {
    m.abertaLivre.removeListener(_mudou);
    _t.dispose();
    super.dispose();
  }

  void _mudou() {
    final v = m.abertaLivre.value, seco = calmo(context);
    if (v == _livre) return;
    setState(() => _livre = v);
    if (!v && !widget.foco.hasPrimaryFocus) widget.foco.requestFocus();
    const atrasos = [0.0, 50.0, 110.0, 170.0];
    for (var i = 0; i < 4; i++) {
      final a = v ? atrasos[i] : 0.0;
      _t
        ..troca(
          i,
          v ? 1 : 0,
          duracao: v ? 300 : 160,
          atraso: a,
          curva: Curves.easeOut,
          seco: seco,
        )
        ..troca(
          4 + i,
          v ? 1 : 0,
          duracao: v ? 420 : 200,
          atraso: a,
          curva: v ? const Cubic(.2, .8, .2, 1) : curvaEase,
          seco: seco,
        );
    }
  }

  Widget _parte(int i, double desce, Widget filho) => Movido(
    repinta: _t,
    opacidade: () => _t[i],
    transforma: (_) => desce == 0
        ? null
        : Matrix4.translationValues(0, desce * (1 - _t[4 + i]), 0),
    child: filho,
  );

  @override
  Widget build(BuildContext context) {
    if (!_livre && !_t.anda) return const SizedBox.shrink();
    return IgnorePointer(
      ignoring: !_livre,
      child: ExcludeFocus(
        excluding: !_livre,
        child: ExcludeSemantics(
          excluding: !_livre,
          child: Olho(
            em: m.avisos,
            ve: () => (m.avisos.value, m.aberta.lente),
            construtor: (_, v) {
              final g = v.$2, f = m.aberta.foco;
              return Stack(
                fit: StackFit.expand,
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: g.alturaDosTitulos,
                    height: (g.letra * 1.14 + 26).ceilToDouble(),
                    child: IgnorePointer(
                      child: _parte(1, -12, _Titulos(motor: m)),
                    ),
                  ),
                  Positioned(
                    left: 28,
                    right: 24,
                    top: 20,
                    height: 36,
                    child: _parte(0, 0, _cabeca()),
                  ),
                  if (f != null)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: g.alturaDosControles,
                      height: 66,
                      child: _parte(
                        2,
                        16,
                        _Leitura(
                          motor: m,
                          foco: widget.foco,
                          hoje: widget.hoje,
                        ),
                      ),
                    ),
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: g.margemDaRegua,
                    height: 48,
                    child: _parte(3, 20, ReguaDaFileira(motor: m)),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _cabeca() => Row(
    spacing: 9,
    children: [
      Transform.translate(
        offset: const Offset(-10, 0),
        child: Botao(
          rotulo: 'Voltar para a estante',
          dica: 'Estante',
          tipo: TipoBotao.simples,
          corSobre: Cores.sobre,
          icone: const Icone(Icones.esquerda, tamanho: 20, traco: 2),
          aoTocar: m.volta,
        ),
      ),
      Transform.translate(
        offset: const Offset(-12, 0),
        child: Row(
          spacing: 9,
          children: [
            Semantics(
              header: true,
              child: Text(
                nomeDaEstante(m.geral.filtro),
                style: figtree(20, peso: 700, espaco: -.01),
              ),
            ),
            Rola(
              '${m.aberta.fila.length}',
              estilo: figtree(
                15,
                peso: 500,
                cor: Cores.apagado,
                numerosIguais: true,
              ),
            ),
          ],
        ),
      ),
      const Spacer(),
      ?widget.busca,
    ],
  );
}

/// Os títulos correm com a fileira e somem nas beiradas.
class _Titulos extends StatefulWidget {
  const _Titulos({required this.motor});
  final MotorEstante motor;

  @override
  State<_Titulos> createState() => _TitulosState();
}

class _TitulosState extends State<_Titulos> {
  final Map<ItemFila, (TextPainter, TextPainter)> _feitos = {};
  double _letra = 0;
  double _ms = 0;

  @override
  void initState() {
    super.initState();
    widget.motor.juntos.add(_anda);
  }

  @override
  void dispose() {
    widget.motor.juntos.remove(_anda);
    _esquece();
    super.dispose();
  }

  void _esquece() {
    for (final (a, b) in _feitos.values) {
      a.dispose();
      b.dispose();
    }
    _feitos.clear();
  }

  (int, int) _faixa = (0, 0);

  bool _anda(double ms) {
    final m = widget.motor;
    if (m.modo != ModoEstante.fileira) return false;
    _ms = ms;
    return _mede();
  }

  bool _mede() {
    final b = widget.motor.aberta;
    if (_letra != b.lente.letra) {
      _esquece();
      _letra = b.lente.letra;
      b
        ..esqueceTitulos()
        ..vaoTitulo = _letra * 1.15;
    }
    var mexe = false;
    _faixa = b.titulos(
      _ms,
      (i) => _texto(i).$1.width,
      aindaMexe: () => mexe = true,
    );
    _ms = 0;
    return mexe;
  }

  (TextPainter, TextPainter) _texto(ItemFila i) => _feitos[i] ??= () {
    if (_feitos.length > 160) _esquece();
    TextPainter t(String s, TextStyle e) => TextPainter(
      text: TextSpan(text: s, style: e),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final o = i.obra;
    return (
      t(o.titulo, figtree(_letra, peso: 700, espaco: -.03, altura: 1.14)),
      t(
        [o.autor, ?o.ano].join(', '),
        figtree(15, peso: 500, cor: Cores.apagado, altura: 20 / 15),
      ),
    );
  }();

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _PintorDosTitulos(this), size: Size.infinite);
}

class _PintorDosTitulos extends CustomPainter {
  _PintorDosTitulos(this.e) : super(repaint: e.widget.motor.quadros);
  final _TitulosState e;

  @override
  void paint(Canvas canvas, Size size) {
    final m = e.widget.motor, b = m.aberta;
    if (m.modo != ModoEstante.fileira || b.fila.isEmpty) return;
    if (e._faixa.$2 == 0 || e._faixa.$2 > b.fila.length) e._mede();
    final (a, z) = e._faixa;
    final meio = b.lente.cx;
    for (var k = a; k < z && k < b.fila.length; k++) {
      final i = b.fila[k], x = meio + i.xTitulo;
      // A beirada apaga o texto inteiro: a faixa do design vai de 1% a 15%.
      final (t, s) = e._texto(i);
      final op = i.opacidadeTitulo;
      if (op < .004 || x + t.width / 2 < 0 || x - t.width / 2 > size.width) {
        continue;
      }
      _escreve(canvas, size, t, Offset(x - t.width / 2, 0), op);
      _escreve(
        canvas,
        size,
        s,
        Offset(x - s.width / 2, t.height + 2),
        op * b.opacidadeDoAutor(i),
      );
    }
  }

  void _escreve(Canvas c, Size size, TextPainter t, Offset o, double op) {
    if (op < .004) return;
    final r = o & t.size, w = size.width;
    final dentro = r.left > w * .15 && r.right < w * .85;
    if (op >= 1 && dentro) return t.paint(c, o);
    // Numa camada só do tamanho do texto: a opacidade e a beirada.
    c.saveLayer(
      r.inflate(2),
      Paint()..color = Color.fromRGBO(0, 0, 0, op.clamp(0, 1)),
    );
    t.paint(c, o);
    if (!dentro) {
      c.drawRect(
        r.inflate(2),
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = const LinearGradient(
            colors: [
              Color(0x00000000),
              Color(0xff000000),
              Color(0xff000000),
              Color(0x00000000),
            ],
            stops: [.01, .15, .85, .99],
          ).createShader(Offset.zero & size),
      );
    }
    c.restore();
  }

  @override
  bool shouldRepaint(_PintorDosTitulos velho) => true;
}

// ---------- a leitura do livro do meio

class _Leitura extends StatefulWidget {
  const _Leitura({required this.motor, required this.foco, required this.hoje});
  final MotorEstante motor;
  final FocusNode foco;
  final DateTime Function() hoje;

  @override
  State<_Leitura> createState() => _LeituraState();
}

class _LeituraState extends State<_Leitura> {
  MotorEstante get m => widget.motor;
  Obra get _o => m.aberta.foco!.obra;

  /// A última obra de cada situação: o painel que sai continua com o que
  /// mostrava enquanto some.
  final Map<Situacao, Obra> _ultima = {};

  void _muda(Obra nova) {
    m
      ..muda(nova)
      ..acorda();
  }

  @override
  Widget build(BuildContext context) {
    final o = _o;
    _ultima[o.situacao] = o;
    return Stack(
      fit: StackFit.expand,
      children: [
        for (final s in Situacao.values)
          if (_ultima[s] case final u?)
            _Painel(
              key: ValueKey(s),
              ligado: s == o.situacao,
              child: switch (s) {
                Situacao.andamento => _Lendo(
                  obra: u,
                  motor: m,
                  foco: widget.foco,
                  hoje: widget.hoje,
                  aoMudar: _muda,
                ),
                Situacao.fila => _noAlto(_comeca(u)),
                Situacao.fim => _noAlto(_feito(u)),
              },
            ),
      ],
    );
  }

  static final _apagado = figtree(15, peso: 500, cor: Cores.apagado);

  static Widget _noAlto(Widget linha) => Align(
    alignment: Alignment.topCenter,
    child: Padding(
      padding: const EdgeInsets.only(top: 3),
      child: SizedBox(height: 40, child: linha),
    ),
  );

  Widget _comeca(Obra o) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    spacing: 12,
    children: [
      Botao(
        rotulo: 'Começar ${o.titulo}',
        texto: 'Começar',
        tipo: TipoBotao.escuro,
        altura: 40,
        largura: 106,
        aoTocar: () {
          final v = (m.aberta.foco!.volumeAlvo).round() + 1;
          _muda(
            o.volumes != null && v != o.volumeAtual
                ? o.noVolume(v)
                : o.naSituacao(Situacao.andamento, widget.hoje()),
          );
        },
      ),
      Text(
        o.volumes != null ? '${o.volumes} volumes' : '${o.paginas} páginas',
        style: _apagado,
      ),
    ],
  );

  Widget _feito(Obra o) {
    final cor = Color(
      0xff000000 |
          (luzDaCor(o.cor) > .62
              ? misturaCor(o.cor, 0x462c14, .5)
              : misturaCor(o.cor, 0, .06)),
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: 12,
      children: [
        Estrelas(
          key: ValueKey(o.id),
          nota: o.nota,
          estilo: EstiloEstrelas.estante,
          tamanho: 28,
          altura: 36,
          vazia: const Color.fromRGBO(22, 24, 29, .2),
          cheia: cor,
          aoMudar: (n) => _muda(o.copia(nota: n)),
        ),
        Text(situacaoDe(o, 0, widget.hoje()), style: _apagado),
        Botao(
          rotulo: 'Voltar a ler',
          dica: 'Voltar a ler',
          tipo: TipoBotao.simples,
          corSobre: Cores.sobre,
          icone: const Icone(Icones.voltar, tamanho: 18),
          aoTocar: () {
            final p = o.lembra?[o.volumeAtual] ?? 0;
            _muda(
              o.copia(
                pagina: p < o.paginas ? p : 0,
                situacao: Situacao.andamento,
              ),
            );
          },
        ),
      ],
    );
  }
}

/// Um dos três painéis: quem chega sobe 8 px, quem sai desce.
class _Painel extends StatelessWidget {
  const _Painel({super.key, required this.ligado, required this.child});
  final bool ligado;
  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: !ligado,
    child: ExcludeFocus(
      excluding: !ligado,
      child: ExcludeSemantics(
        excluding: !ligado,
        child: _Sobe(ligado: ligado, child: child),
      ),
    ),
  );
}

class _Sobe extends StatefulWidget {
  const _Sobe({required this.ligado, required this.child});
  final bool ligado;
  final Widget child;

  @override
  State<_Sobe> createState() => _SobeState();
}

class _SobeState extends State<_Sobe> with SingleTickerProviderStateMixin {
  late final TransicoesCss _t = TransicoesCss(this, [
    Transicao(duracao: 160, curva: curvaEase, valor: widget.ligado ? 1 : 0),
    Transicao(
      duracao: 300,
      curva: const Cubic(.2, .9, .3, 1),
      valor: widget.ligado ? 1 : 0,
    ),
  ]);

  @override
  void didUpdateWidget(_Sobe velho) {
    super.didUpdateWidget(velho);
    if (velho.ligado == widget.ligado) return;
    final v = widget.ligado, seco = calmo(context);
    _t
      ..troca(
        0,
        v ? 1 : 0,
        duracao: 160,
        atraso: v ? 60 : 0,
        curva: curvaEase,
        seco: seco,
      )
      ..troca(
        1,
        v ? 1 : 0,
        duracao: 300,
        atraso: v ? 60 : 0,
        curva: const Cubic(.2, .9, .3, 1),
        seco: seco,
      );
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Movido(
    repinta: _t,
    opacidade: () => _t[0],
    transforma: (_) => Matrix4.translationValues(0, 8 * (1 - _t[1]), 0),
    child: widget.child,
  );
}

/// Página, régua e "Terminei".
class _Lendo extends StatefulWidget {
  const _Lendo({
    required this.obra,
    required this.motor,
    required this.foco,
    required this.hoje,
    required this.aoMudar,
  });
  final Obra obra;
  final MotorEstante motor;
  final FocusNode foco;
  final DateTime Function() hoje;
  final ValueChanged<Obra> aoMudar;

  @override
  State<_Lendo> createState() => _LendoState();
}

class _LendoState extends State<_Lendo> {
  MotorEstante get m => widget.motor;
  Obra get o => widget.obra;
  late final MolaSolta _rp = MolaSolta(260, 32, o.pagina / o.paginas);
  final MolaSolta _ra = MolaSolta(260, 30), _gira = MolaSolta(210, 24);
  final FocusNode _fita = FocusNode(debugLabel: 'fita');

  /// O foco veio de um clique: sem contorno até a primeira tecla.
  bool _peloDedo = false;
  final FocusNode _numero = FocusNode(debugLabel: 'número da página');
  bool _digita = false, _sobre = false;
  int? _val;
  double _folga = 0;

  @override
  void initState() {
    super.initState();
    m.juntos.add(_anda);
  }

  @override
  void didUpdateWidget(_Lendo velho) {
    super.didUpdateWidget(velho);
    if (velho.obra.id == o.id) return;
    // Outro livro: a página certa aparece na hora, a fita desliza até ela.
    _digita = false;
    _larga(false);
    _rp.alvo = o.pagina / o.paginas;
    m.acorda();
  }

  @override
  void dispose() {
    m.juntos.remove(_anda);
    if (_val != null) m.aberta.folheando = false;
    _fita.dispose();
    _numero.dispose();
    super.dispose();
  }

  bool _anda(double ms) {
    final c = m.geral.calmo, v = _val;
    var mexe = false;
    if (v != null) {
      final d = v / o.paginas - _rp.x;
      _rp
        ..alvo = _rp.x += d * (c ? 1 : 1 - math.exp(-ms / 24))
        ..v = 0;
      m.aberta.mostraPagina(_rp.x);
      if (d.abs() > .0005) mexe = true;
      _gira.alvo = prende(-d * 260, -11, 11);
    } else {
      _rp.alvo = o.pagina / o.paginas;
      mexe = andaMola(_rp, ms, .0002, calmo: c);
      _gira.alvo = prende(-_rp.v * 5, -9, 9);
    }
    mexe = andaMola(_ra, ms, .002, calmo: c) || mexe;
    return andaMola(_gira, ms, .02, calmo: c) || mexe;
  }

  double get _r => prende(m.aberta.lente.w * .3, 200, 380).roundToDouble();

  void _vai(int p) {
    if (p == o.pagina) return;
    if (p >= o.paginas) return _termina();
    widget.aoMudar(o.naPagina(p, widget.hoje()));
  }

  /// Guarda onde estava, para "Voltar a ler" retomar dali.
  void _termina() {
    final n = o.naPagina(o.paginas, widget.hoje());
    widget.aoMudar(
      o.pagina < o.paginas
          ? n.copia(lembra: {...?o.lembra, o.volumeAtual: o.pagina})
          : n,
    );
  }

  int _noX(double x) =>
      (prende((x - 5 - _folga) / (_r - 10), 0, 1) * o.paginas).round();

  void _pega(PointerDownEvent e) {
    if (e.buttons & kPrimaryButton == 0) return;
    _peloDedo = true;
    _fita.requestFocus();
    final x = e.localPosition.dx, d = x - 5 - (_r - 10) * _rp.x;
    _folga = d.abs() < 17 ? d : 0;
    setState(() => _val = _folga != 0 ? o.pagina : _noX(x));
    _ra.alvo = 1;
    m.aberta.folheando = true;
    m.acorda();
  }

  void _larga(bool vale) {
    final v = _val;
    if (v == null) return;
    _val = null;
    _ra.alvo = 0;
    m.aberta
      ..folheando = false
      ..mostraPagina((vale ? v : o.pagina) / o.paginas);
    if (mounted) setState(() {});
    if (vale) _vai(v);
    m.acorda();
  }

  KeyEventResult _tecla(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    if (_peloDedo) setState(() => _peloDedo = false);
    final d = switch (e.logicalKey) {
      LogicalKeyboardKey.arrowRight || LogicalKeyboardKey.arrowUp => 1,
      LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.arrowDown => -1,
      LogicalKeyboardKey.pageUp => 10,
      LogicalKeyboardKey.pageDown => -10,
      LogicalKeyboardKey.home => -o.pagina,
      _ => null,
    };
    if (d == null) return KeyEventResult.ignored;
    _vai(math.max(0, o.pagina + d));
    return KeyEventResult.handled;
  }

  void _volume(int v) => widget.aoMudar(o.noVolume(v));

  @override
  Widget build(BuildContext context) {
    final p = _val ?? o.pagina, n = o.volumes;
    final cinza = figtree(
      15,
      peso: 500,
      cor: Cores.apagado,
      altura: 36 / 15,
      numerosIguais: true,
    );
    final cabeFim = m.aberta.lente.w > 560;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(left: 16),
            child: OverflowBox(
              alignment: Alignment.topRight,
              maxHeight: 80,
              maxWidth: double.infinity,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  SizedBox(
                    height: 36,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      spacing: 5,
                      children: [
                        Text('pág.', style: cinza),
                        _digita ? _campo() : _grande(p),
                        Text('de ${o.paginas}', style: cinza),
                      ],
                    ),
                  ),
                  if (n != null) _volumes(n),
                ],
              ),
            ),
          ),
        ),
        _Segura(
          rotulo: 'Uma página a menos',
          icone: Icones.menos,
          aoPassar: o.pagina <= 0
              ? null
              : (_) {
                  if (o.pagina <= 0) return false;
                  _vai(o.pagina - 1);
                  return true;
                },
          motor: m,
        ),
        _regua(p),
        _Segura(
          rotulo: 'Uma página a mais',
          icone: Icones.mais,
          // Segurando, para na última página em vez de terminar sozinho.
          aoPassar: (n) {
            if (n > 0 && o.pagina + 1 >= o.paginas) return false;
            _vai(o.pagina + 1);
            return true;
          },
          motor: m,
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Align(
              alignment: Alignment.topLeft,
              child: Botao(
                rotulo: n != null && o.volumeAtual < n
                    ? 'Terminei o vol. ${o.volumeAtual}'
                    : 'Terminei',
                texto: !cabeFim
                    ? null
                    : n != null && o.volumeAtual < n
                    ? 'Terminei o vol. ${o.volumeAtual}'
                    : 'Terminei',
                icone: const Icone(Icones.certo, tamanho: 18, traco: 2),
                aoTocar: _termina,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _grande(int p) {
    final e = figtree(
      36,
      peso: 700,
      espaco: -.03,
      altura: 1,
      numerosIguais: true,
    );
    return Clicavel(
      rotulo: 'Digitar a página',
      focusNode: _numero,
      raio: 10,
      escala: 1,
      aoTocar: () => setState(() => _digita = true),
      construtor: (_, c) => ListenableBuilder(
        listenable: c.muda,
        builder: (_, filho) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            color: Color.fromRGBO(22, 24, 29, .06 * c.sobre),
          ),
          child: filho,
        ),
        child: _val != null ? Text('$p', style: e) : Rola('$p', estilo: e),
      ),
    );
  }

  Widget _campo() => CampoDePagina(
    rotulo: 'Página em que estou',
    pagina: o.pagina,
    largura: 92,
    altura: 40,
    letra: 36,
    peso: 700,
    espaco: -.03,
    raio: 10,
    fundo: const Color.fromRGBO(255, 255, 255, .85),
    anel: const Color.fromRGBO(22, 24, 29, .75),
    aoFechar: (p, porTecla) {
      if (!mounted) return;
      setState(() => _digita = false);
      if (porTecla) _numero.requestFocus();
      if (p != null) _vai(math.min(p, o.paginas));
    },
  );

  Widget _volumes(int n) => SizedBox(
    height: 32,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Botao(
          rotulo: 'Volume anterior',
          tipo: TipoBotao.simples,
          altura: 32,
          corSobre: Cores.sobre,
          icone: const Icone(Icones.esquerda, tamanho: 16, traco: 2),
          aoTocar: o.volumeAtual <= 1 ? null : () => _volume(o.volumeAtual - 1),
        ),
        Rola(
          'vol. ${o.volumeAtual} de $n',
          estilo: figtree(
            14,
            peso: 600,
            cor: Cores.apagado,
            numerosIguais: true,
          ),
        ),
        Botao(
          rotulo: 'Próximo volume',
          tipo: TipoBotao.simples,
          altura: 32,
          corSobre: Cores.sobre,
          icone: const Icone(Icones.direita, tamanho: 16, traco: 2),
          aoTocar: o.volumeAtual >= n ? null : () => _volume(o.volumeAtual + 1),
        ),
      ],
    ),
  );

  Widget _regua(int p) {
    final r = _r, falta = o.paginas - p;
    return MouseRegion(
      cursor: _val != null
          ? SystemMouseCursors.grabbing
          : SystemMouseCursors.grab,
      onEnter: (_) => setState(() => _sobre = true),
      onExit: (_) => setState(() => _sobre = false),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _pega,
        onPointerMove: (e) {
          if (_val == null) return;
          setState(() => _val = _noX(e.localPosition.dx));
          m.acorda();
        },
        onPointerUp: (_) => _larga(true),
        onPointerCancel: (_) => _larga(false),
        child: SizedBox(
          width: r,
          height: 66,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                top: -3,
                width: r,
                height: 42,
                child: CustomPaint(
                  painter: PintorDeFolhas(
                    medida: MedidaDasFolhas.aberta,
                    cor: o.cor,
                    lido: () => _rp.x,
                    aberto: () => _ra.x,
                    gira: () => 0,
                    comFita: false,
                    repinta: m.quadros,
                  ),
                ),
              ),
              Positioned(
                left: 0,
                top: 48,
                child: Movido(
                  repinta: m.quadros,
                  transforma: (t) {
                    final x = MedidaDasFolhas.aberta.fita(r, _rp.x);
                    return Matrix4.translationValues(
                      prende(
                        (x + r - 5) / 2 - t.width / 2,
                        0,
                        r - t.width,
                      ).roundToDouble(),
                      0,
                      0,
                    );
                  },
                  child: Text(
                    falta == 1 ? 'falta 1 página' : 'faltam $falta páginas',
                    style: figtree(
                      13,
                      peso: 500,
                      cor: Cores.apagado,
                      altura: 18 / 13,
                      numerosIguais: true,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: -17,
                top: -7,
                child: Movido(
                  repinta: m.quadros,
                  transforma: (_) =>
                      Matrix4.translationValues(
                          MedidaDasFolhas.aberta.fita(r, _rp.x) + 17,
                          6,
                          0,
                        )
                        ..rotateZ(_gira.x * math.pi / 180)
                        ..translateByDouble(-17, -6, 0, 1),
                  child: _botaoDaFita(p),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _botaoDaFita(int p) => Focus(
    focusNode: _fita,
    onKeyEvent: _tecla,
    child: Semantics(
      slider: true,
      label: 'Página em que estou',
      value: 'página $p de ${o.paginas}',
      increasedValue: 'página ${p + 1}',
      decreasedValue: 'página ${math.max(0, p - 1)}',
      onIncrease: () => _vai(o.pagina + 1),
      onDecrease: () => _vai(math.max(0, o.pagina - 1)),
      child: ListenableBuilder(
        listenable: _fita,
        builder: (context, filho) => DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border:
                _fita.hasPrimaryFocus &&
                    !_peloDedo &&
                    FocusManager.instance.highlightMode ==
                        FocusHighlightMode.traditional
                ? Border.all(color: Cores.tinta, width: 2)
                : null,
          ),
          child: filho,
        ),
        child: SizedBox(
          width: 34,
          height: 62,
          child: Align(
            alignment: Alignment.topCenter,
            child: TweenAnimationBuilder(
              tween: Tween<double>(end: _sobre || _val != null ? 1 : 0),
              duration: Duration(milliseconds: calmo(context) ? 0 : 180),
              curve: const Cubic(.2, .9, .3, 1),
              builder: (_, v, _) => CustomPaint(
                size: Size(12 * (1 + .16 * v), 52 * (1 + .05 * v)),
                painter: _PintorDaFita(o.cor),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _PintorDaFita extends CustomPainter {
  const _PintorDaFita(this.cor);
  final int cor;
  @override
  void paint(Canvas canvas, Size size) =>
      pintaFita(canvas, Offset.zero & size, cor, 6);
  @override
  bool shouldRepaint(_PintorDaFita v) => v.cor != cor;
}

/// − e +: um toque passa uma página; segurar acelera.
class _Segura extends StatefulWidget {
  const _Segura({
    required this.rotulo,
    required this.icone,
    required this.aoPassar,
    required this.motor,
  });
  final String rotulo;
  final DadoIcone icone;

  /// Passa a página da vez [n] (0 é o primeiro toque); `false` para.
  final bool Function(int n)? aoPassar;
  final MotorEstante motor;

  @override
  State<_Segura> createState() => _SeguraState();
}

class _SeguraState extends State<_Segura> {
  int _n = 0, _vez = 0;
  bool _segurou = false;

  void _passa(int vez) {
    if (!mounted || vez != _vez) return;
    final f = widget.aoPassar;
    if (f == null || !f(_n)) return;
    _n++;
    _segurou = true;
    widget.motor.aberta.depois(
      _n == 1 ? 380 : math.max(24, 100 - _n * 6),
      () => _passa(vez),
    );
    widget.motor.acorda();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (e) {
      if (e.buttons & kPrimaryButton == 0) return;
      _n = 0;
      _segurou = false;
      _passa(++_vez);
    },
    onPointerUp: (_) => _vez++,
    onPointerCancel: (_) => _vez++,
    child: Botao(
      rotulo: widget.rotulo,
      icone: Icone(widget.icone, tamanho: 18, traco: 2),
      // O ponteiro já passou a página ao encostar; aqui é o teclado.
      aoTocar: widget.aoPassar == null
          ? null
          : () {
              if (_segurou) {
                _segurou = false;
              } else {
                widget.aoPassar!(0);
              }
            },
    ),
  );
}
