import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../comum/cores.dart';
import '../comum/icones.dart';
import '../movimento/transicao.dart';
import 'css.dart';
import 'desenho.dart';
import 'lateral.dart';
import 'menu.dart';
import 'servidor.dart';
import 'toque.dart';

const _verde = Color(0xff4bb08a);
const _ambar = Color(0xffe0a43a);
const _vermelho = Color(0xffe0646a);
const _apagada = Color.fromRGBO(22, 24, 29, .18);

Color _corSinal(EstadoServidor e) => e.sinal >= 90
    ? _verde
    : e.sinal >= 40
    ? _ambar
    : e.sinal > 0
    ? _vermelho
    : _apagada;

Color _corDisco(double o) => o >= 90
    ? _vermelho
    : o >= 70
    ? _ambar
    : _verde;

/// As três fatias do disco: ícone, cor escura e cor clara.
const _fatias = [
  (Icones.pasta, Color(0xff2f63c6), Color(0xff8fb7f3)),
  (Icones.nota, Color(0xff6446b8), Color(0xffbba6ec)),
  (Icones.serie, Color(0xffc2356d), Color(0xfff5a3c1)),
];

Widget _icone(int fatia, double t) {
  final (i, e, c) = _fatias[fatia];
  return Icone(i, tamanho: t, cor: e, cor2: c);
}

/// Uma casinha do disco: a fatia, ou um ponto quando está livre.
Widget _casinha(int? fatia, double t) => SizedBox.square(
  dimension: t,
  child: Center(
    child: fatia != null
        ? _icone(fatia, t)
        : const SizedBox.square(
            dimension: 5,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Color.fromRGBO(22, 24, 29, .13),
              ),
            ),
          ),
  ),
);

/// O desenho das duas gavetas do servidor.
class _Gavetas extends CustomPainter {
  const _Gavetas(this.e, {required this.forte});
  final EstadoServidor e;

  /// O traço do cartão aberto; os outros dois usam o fino com fio branco.
  final bool forte;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 56);
    RRect caixa(double x, double y, double w, double h, double r) =>
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, w, h),
          Radius.circular(r),
        );
    final fio = Paint()..style = PaintingStyle.stroke;
    for (final y in const [5.0, 30.0]) {
      canvas.drawRRect(
        caixa(4, y, 48, 21, 8),
        Paint()..color = const Color.fromRGBO(255, 255, 255, .72),
      );
      if (!forte) {
        canvas.drawRRect(
          caixa(4, y, 48, 21, 8),
          fio
            ..strokeWidth = 1.5
            ..color = const Color(0xffffffff),
        );
      }
      canvas.drawRRect(
        caixa(4.75, y + .75, 46.5, 19.5, 7.3),
        fio
          ..strokeWidth = forte ? 1.5 : 1
          ..color = Color.fromRGBO(22, 24, 29, forte ? .24 : .16),
      );
      canvas.drawCircle(
        Offset(16, y + 10.5),
        forte ? 3.4 : 2.6,
        Paint()
          ..color = y == 5
              ? e.conectado
                    ? _corSinal(e)
                    : _apagada
              : _corDisco(e.ocupado),
      );
      canvas.drawRRect(
        forte
            ? caixa(26, y + 8, 18, 5, 2.5)
            : caixa(26, y + 8.5, 19, 4, 2),
        Paint()..color = Color.fromRGBO(22, 24, 29, forte ? .14 : .12),
      );
    }
  }

  @override
  bool shouldRepaint(_Gavetas v) => v.e != e || v.forte != forte;
}

class _Sinal extends CustomPainter {
  const _Sinal(this.e, {required this.traco, required this.ponto});
  final EstadoServidor e;
  final double traco, ponto;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final cor = _corSinal(e);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = traco;
    const arcos = [
      'M8.800 16a4.700 4.700 0 0 1 6.400 0',
      'M5.600 12.600a9.400 9.400 0 0 1 12.800 0',
      'M2.500 9.200a14 14 0 0 1 19 0',
    ];
    for (var i = 0; i < 3; i++) {
      canvas.drawPath(
        caminhoSvg(arcos[i]),
        p..color = e.barras > i ? cor : _apagada,
      );
    }
    canvas.drawCircle(const Offset(12, 19.6), ponto, Paint()..color = cor);
    if (!e.conectado) {
      canvas.drawPath(
        caminhoSvg('M4 4l16 16'),
        p
          ..color = _vermelho
          ..strokeWidth = traco - .25,
      );
    }
  }

  @override
  bool shouldRepaint(_Sinal v) => v.e != e;
}

class _Selo extends StatelessWidget {
  const _Selo(this.e, {required this.grande});
  final EstadoServidor e;
  final bool grande;
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: grande ? 24 : 20,
    child: CustomPaint(
      painter: PintorCaixa(
        raio: 12,
        fundo: Color.fromRGBO(255, 255, 255, grande ? .82 : .94),
        sombra: Color.fromRGBO(30, 34, 50, grande ? .14 : .16),
        desfoque: 4,
        desce: 1,
      ),
      child: Center(
        child: CustomPaint(
          size: Size.square(grande ? 15 : 12),
          painter: _Sinal(
            e,
            traco: grande ? 2.6 : 2.9,
            ponto: grande ? 1.6 : 1.7,
          ),
        ),
      ),
    ),
  );
}

/// O cartão do servidor no pé da barra lateral.
class CartaoServidor extends StatelessWidget {
  const CartaoServidor({
    super.key,
    required this.fonte,
    required this.miudo,
    required this.canto,
    required this.aberto,
    required this.aoTocar,
  });
  final FonteServidor fonte;

  /// Opacidade do desenho pequeno, à vista com a barra recolhida.
  final ValorCss miudo;

  /// 0 a 1: de 18 a 14 de canto.
  final ValorCss canto;
  final bool aberto;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final r = Recolhe.de(context);
    return ValueListenableBuilder(
      valueListenable: fonte,
      builder: (context, e, _) => AnimatedBuilder(
        animation: Listenable.merge([r.largura, canto]),
        child: _miolo(e),
        builder: (_, filho) => SizedBox(
          height: mistura(60, 48, r.largura.value),
          child: BotaoCasca(
            rotulo:
                '${e.nome}: ${e.conectado ? 'conectado' : 'não conectado'}'
                '${e.usadoGb == null ? '' : ', ${e.usadoTexto} de ${e.totalTexto} GB usados'}',
            raio: mistura(18, 14, canto.value),
            repouso: const Color.fromRGBO(255, 255, 255, .62),
            sobre: const Color.fromRGBO(255, 255, 255, .82),
            afunda: .98,
            aberto: aberto,
            aoTocar: aoTocar,
            caixa: (c) => PintorCaixa(
              raio: mistura(18, 14, canto.value),
              fundo: c,
              fio: const Color.fromRGBO(255, 255, 255, .9),
            ),
            filho: (_, _) => filho!,
          ),
        ),
      ),
    );
  }

  Widget _miolo(EstadoServidor e) => ClipRect(
    child: Stack(
      children: [
        Positioned.fill(
          child: FadeListenable(
            opacidade: miudo,
            child: Center(
              child: CustomPaint(
                size: const Size.square(34),
                painter: _Gavetas(e, forte: false),
              ),
            ),
          ),
        ),
        Positioned(
          left: 13,
          top: 0,
          bottom: 0,
          width: 182,
          child: BlocoLateral(
            child: Center(
              child: SizedBox(
                height: 36,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: 0,
                      top: 1,
                      child: CustomPaint(
                        size: const Size.square(36),
                        painter: _Gavetas(e, forte: true),
                      ),
                    ),
                    // 18 de fundo mais 1 de fio, saindo 8 para a direita
                    Positioned(
                      left: 25,
                      top: -5,
                      child: _Selo(e, grande: false),
                    ),
                    Positioned(left: 53, top: 0, width: 129, child: _casas(e)),
                    Positioned(left: 53, top: 16.5, child: _numeros(e)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _casas(EstadoServidor e) {
    final c = e.casas(9);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (var i = 0; i < 9; i++) _casinha(i < c.length ? c[i] : null, 14),
      ],
    );
  }

  Widget _numeros(EstadoServidor e) => Row(
    crossAxisAlignment: CrossAxisAlignment.baseline,
    textBaseline: TextBaseline.alphabetic,
    spacing: 3,
    children: [
      Linha(e.usadoTexto, tamanho: 16, peso: 800, espaco: -.02, iguais: true),
      Linha(
        '/ ${e.totalTexto} GB',
        tamanho: 12,
        peso: 500,
        cor: const Color(0xff676d79),
        iguais: true,
      ),
    ],
  );
}

/// O painel que abre do cartão. Ele mesmo anima a entrada e a saída.
class PainelServidor extends StatefulWidget {
  const PainelServidor({
    super.key,
    required this.fonte,
    required this.saindo,
    required this.aoFechar,
    required this.aoSumir,
  });
  final FonteServidor fonte;
  final bool saindo;
  final VoidCallback aoFechar;

  /// Terminou de sair.
  final VoidCallback aoSumir;

  @override
  State<PainelServidor> createState() => _PainelServidorState();
}

class _PainelServidorState extends State<PainelServidor>
    with TickerProviderStateMixin {
  late final _tempo = LinhaTempo(this);
  final _foco = FocusScopeNode(debugLabel: 'servidor');
  FocusNode? _antes;
  bool _entrou = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_entrou) return;
    _entrou = true;
    _antes = FocusManager.instance.primaryFocus;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _foco.requestFocus();
    });
    if (!semMovimento(context)) _tempo.toca(340);
  }

  @override
  void didUpdateWidget(PainelServidor v) {
    super.didUpdateWidget(v);
    if (!widget.saindo || v.saindo) return;
    if (semMovimento(context)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.aoSumir());
    } else {
      _tempo.toca(200, fim: widget.aoSumir);
    }
  }

  @override
  void dispose() {
    if (_foco.hasFocus) _antes?.requestFocus();
    _foco.dispose();
    _tempo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FocusScope(
    node: _foco,
    onKeyEvent: (_, e) {
      if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.escape) {
        widget.aoFechar();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    },
    child: ValueListenableBuilder(
      valueListenable: widget.fonte,
      builder: (context, e, _) => Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: e.nome,
        child: LayoutBuilder(
          builder: (_, _) => AnimatedBuilder(
            animation: _tempo,
            child: _corpo(e),
            builder: (_, filho) {
              final t = _tempo.value;
              final double v, s;
              if (widget.saindo) {
                v = 1 - trecho(t, 190, curva: curvaSaida);
                s = .92 + .08 * v;
              } else {
                v = trecho(t, 340, curva: curvaQuica);
                s = .88 + .12 * v;
              }
              return CustomSingleChildLayout(
                delegate: const _Pe(),
                child: _EscalaDoPe(
                  escala: s,
                  child: Vidro(
                    raio: 28,
                    fundo: const Color.fromRGBO(255, 255, 255, .78),
                    opacidade: v,
                    child: filho!,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    ),
  );

  Widget _corpo(EstadoServidor e) => SizedBox(
    width: 492,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 21, vertical: 19),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 170, child: _disco(e)),
          const SizedBox(width: 24),
          Expanded(child: _secoes(e)),
        ],
      ),
    ),
  );

  Widget _disco(EstadoServidor e) {
    final c = e.casas(45);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          spacing: 12,
          children: [
            SizedBox(
              width: 58,
              height: 62,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: -1,
                    bottom: -4,
                    width: 60,
                    height: 26,
                    child: _Brilho(
                      cor: _corDisco(e.ocupado),
                      pulsa: e.ocupado >= 90,
                    ),
                  ),
                  Positioned(
                    left: 2,
                    top: 10,
                    width: 48,
                    height: 48,
                    child: CustomPaint(painter: _GavetasComSombra(e)),
                  ),
                  Positioned(
                    right: -4,
                    top: 0,
                    child: _Selo(e, grande: true),
                  ),
                ],
              ),
            ),
            Linha(
              e.conectado ? 'Conectado' : 'Não conectado',
              tamanho: 13,
              peso: 800,
            ),
          ],
        ),
        const SizedBox(height: 12),
        const Linha(
          'ARMAZENAMENTO',
          tamanho: 11,
          peso: 800,
          espaco: .1,
          cor: Cores.apagado,
        ),
        const SizedBox(height: 3),
        SizedBox(
          height: 44,
          child: OverflowBox(
            maxHeight: 48,
            minHeight: 48,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              spacing: 5,
              children: [
                Linha(e.usadoTexto, tamanho: 40, peso: 800, espaco: -.02),
                const Linha('GB', tamanho: 14, peso: 700),
              ],
            ),
          ),
        ),
        Linha(
          '/ ${e.totalTexto} GB',
          tamanho: 12,
          peso: 600,
          cor: Cores.apagado,
        ),
        const SizedBox(height: 14),
        // enche de baixo para cima
        for (var l = 4; l >= 0; l--)
          Padding(
            padding: EdgeInsets.only(bottom: l == 0 ? 0 : 5),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var k = l * 9; k < l * 9 + 9; k++)
                  _casinha(k < c.length ? c[k] : null, 16),
              ],
            ),
          ),
      ],
    );
  }

  Widget _secoes(EstadoServidor e) {
    Widget linha(int fatia, String nome, double gb, String sub) => Row(
      spacing: 12,
      children: [
        _icone(fatia, 36),
        Expanded(child: Linha(nome, tamanho: 12, peso: 800, espaco: .08)),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: 1,
          children: [
            Linha(EstadoServidor.gb(gb), tamanho: 15, peso: 700),
            Linha(sub, tamanho: 11, cor: Cores.apagado),
          ],
        ),
      ],
    );
    String conta(int n, String um, String varios) =>
        '${EstadoServidor.milhar(n)} ${n == 1 ? um : varios}';
    const risco = BoxDecoration(
      border: Border(bottom: BorderSide(color: Color.fromRGBO(22, 24, 29, .08))),
    );
    final tipos = [
      (Icones.manga, e.mangas, 'Mangás'),
      (Icones.anime, e.animes, 'Animes'),
      (Icones.filme, e.filmes, 'Filmes'),
      (Icones.serie, e.series, 'Séries'),
    ];
    return Column(
      children: [
        Container(
          height: 59,
          decoration: risco,
          child: linha(
            0,
            'ARQUIVOS',
            e.arquivosGb,
            conta(e.arquivos, 'arquivo', 'arquivos'),
          ),
        ),
        Container(
          height: 59,
          decoration: risco,
          child: linha(
            1,
            'ANOTAÇÕES',
            e.anotacoesGb,
            conta(e.anotacoes, 'nota', 'notas'),
          ),
        ),
        SizedBox(
          height: 58,
          child: linha(
            2,
            'ENTRETENIMENTO',
            e.entretenimentoGb,
            conta(
              e.titulos ?? e.mangas + e.animes + e.filmes + e.series,
              'título',
              'títulos',
            ),
          ),
        ),
        Row(
          spacing: 6,
          children: [
            for (final (icone, n, nome) in tipos)
              Expanded(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(1, 9, 1, 8),
                  decoration: BoxDecoration(
                    color: const Color.fromRGBO(255, 255, 255, .55),
                    border: Border.all(
                      color: const Color.fromRGBO(255, 255, 255, .95),
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    spacing: 3,
                    children: [
                      Icone(icone, tamanho: 18),
                      Linha(
                        EstadoServidor.milhar(n),
                        tamanho: 15,
                        peso: 800,
                      ),
                      Linha(nome, tamanho: 11, cor: Cores.apagado),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Encosta no canto de baixo à esquerda do espaço que recebe.
class _Pe extends SingleChildLayoutDelegate {
  const _Pe();
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => c.loosen();
  @override
  Offset getPositionForChild(Size size, Size filho) =>
      Offset(0, size.height - filho.height);
  @override
  bool shouldRelayout(_Pe v) => false;
}

/// Cresce a partir de 30 px acima do canto de baixo, na altura do cartão.
class _EscalaDoPe extends StatelessWidget {
  const _EscalaDoPe({required this.escala, required this.child});
  final double escala;
  final Widget child;
  @override
  Widget build(BuildContext context) => Transform(
    alignment: Alignment.bottomLeft,
    origin: const Offset(0, -30),
    transform: Matrix4.diagonal3Values(escala, escala, 1),
    child: child,
  );
}

class _GavetasComSombra extends CustomPainter {
  const _GavetasComSombra(this.e);
  final EstadoServidor e;
  @override
  void paint(Canvas canvas, Size size) {
    // drop-shadow(0 3px 5px): sigma 5, na forma das duas gavetas
    final s = Paint()
      ..color = const Color.fromRGBO(30, 34, 50, .12)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    final k = size.width / 56;
    for (final y in const [5.0, 30.0]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(3.25 * k, (y - .75) * k + 3, 49.5 * k, 22.5 * k),
          Radius.circular(8.75 * k),
        ),
        s,
      );
    }
    _Gavetas(e, forte: false).paint(canvas, size);
  }

  @override
  bool shouldRepaint(_GavetasComSombra v) => v.e != e;
}

/// A luz embaixo do servidor. Pulsa só com o disco no fim.
class _Brilho extends StatefulWidget {
  const _Brilho({required this.cor, required this.pulsa});
  final Color cor;
  final bool pulsa;
  @override
  State<_Brilho> createState() => _BrilhoState();
}

class _BrilhoState extends State<_Brilho> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  void _liga() {
    if (widget.pulsa && !semMovimento(context)) {
      if (!_c.isAnimating) _c.repeat();
    } else {
      _c
        ..stop()
        ..value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _liga();
  }

  @override
  void didUpdateWidget(_Brilho v) {
    super.didUpdateWidget(v);
    _liga();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _PintorBrilho(widget.cor, _c),
  );
}

class _PintorBrilho extends CustomPainter {
  _PintorBrilho(this.cor, this.t) : super(repaint: t);
  final Color cor;
  final Animation<double> t;
  @override
  void paint(Canvas canvas, Size s) {
    // cada metade da volta tem a sua própria curva
    final u = t.value < .5 ? t.value * 2 : 2 - t.value * 2;
    final p = t.value < .5
        ? Curves.easeInOut.transform(u)
        : 1 - Curves.easeInOut.transform(1 - u);
    final k = 1 + .12 * p;
    canvas
      ..translate(s.width / 2, s.height / 2)
      ..scale(s.width / 2 * k, s.height / 2 * k);
    // O blur(5px) por cima do degradê, já somado: a luz espalha e enfraquece.
    final a = .4 * (1 - .45 * p);
    canvas.drawRect(
      const Rect.fromLTRB(-2, -2, 2, 2),
      Paint()
        ..shader = RadialGradient(
          colors: [
            for (final q in _queda) cor.withValues(alpha: a * q),
          ],
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: 1.45)),
    );
  }

  static final _queda = [
    for (var i = 0; i <= 8; i++) .72 * math.exp(-math.pow(i / 8 * 1.45, 2) * 2.6),
  ];

  @override
  bool shouldRepaint(_PintorBrilho v) => v.cor != cor;
}
