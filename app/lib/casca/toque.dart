import 'package:flutter/widgets.dart';

import '../comum/cores.dart';
import '../comum/tipo.dart';
import 'css.dart';

const _sobre8 = Color.fromRGBO(22, 24, 29, .08);

/// A `box-shadow` do CSS: só por fora da caixa e com sigma = desfoque / 2.
void pintaSombraFora(
  Canvas c,
  Rect area,
  Path forma,
  Color cor,
  double desfoque, [
  Offset desvio = Offset.zero,
]) {
  if (cor.a == 0) return;
  c.save();
  // O CSS não pinta a sombra por baixo da caixa; com fundo translúcido, faz
  // diferença.
  c.clipPath(
    Path.combine(
      PathOperation.difference,
      Path()..addRect(area.inflate(desfoque * 2 + desvio.distance)),
      forma,
    ),
  );
  c.drawPath(
    forma.shift(desvio),
    Paint()
      ..color = cor
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, desfoque / 2),
  );
  c.restore();
}

/// A caixa clara translúcida do design: fundo, fio branco e sombra por fora.
class PintorCaixa extends CustomPainter {
  const PintorCaixa({
    required this.raio,
    this.fundo,
    this.fio = const Color(0xffffffff),
    this.sombra = const Color.fromRGBO(30, 34, 50, .1),
    this.desfoque = 8,
    this.desce = 2,
  });
  final double raio;
  final Color? fundo;
  final Color fio, sombra;
  final double desfoque, desce;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final rr = RRect.fromRectAndRadius(r, Radius.circular(raio));
    pintaSombraFora(
      canvas,
      r,
      Path()..addRRect(rr),
      sombra,
      desfoque,
      Offset(0, desce),
    );
    if (fundo case final f?) canvas.drawRRect(rr, Paint()..color = f);
    if (fio.a > 0) {
      canvas.drawDRRect(rr, rr.deflate(1), Paint()..color = fio);
    }
  }

  @override
  bool shouldRepaint(PintorCaixa v) =>
      v.raio != raio ||
      v.fundo != fundo ||
      v.fio != fio ||
      v.sombra != sombra ||
      v.desfoque != desfoque ||
      v.desce != desce;
}

/// Botão da moldura: acende sob o ponteiro, afunda ao toque, mostra o foco do
/// teclado e tem nome. [filho] pode ler o ponteiro em `sobre`.
class BotaoCasca extends StatefulWidget {
  const BotaoCasca({
    super.key,
    required this.rotulo,
    required this.filho,
    this.aoTocar,
    this.aoPousar,
    this.raio = 12,
    this.repouso = const Color(0x00000000),
    this.sobre = _sobre8,
    this.msSobre = 150,
    this.afunda = .96,
    this.dica = false,
    this.marcado,
    this.aberto,
    this.caixa,
    this.papelMenu = false,
  });

  final String rotulo;
  final Widget Function(BuildContext, bool sobre) filho;
  final VoidCallback? aoTocar;

  /// O ponteiro pousou: hora de adiantar trabalho.
  final VoidCallback? aoPousar;
  final double raio;
  final Color repouso;
  final Color sobre;
  final double msSobre;
  final double afunda;

  /// Mostra o nome numa etiqueta quando o ponteiro para em cima.
  final bool dica;
  final bool? marcado;
  final bool? aberto;

  /// Troca o fundo liso por uma caixa com fio e sombra.
  final PintorCaixa Function(Color fundo)? caixa;
  final bool papelMenu;

  @override
  State<BotaoCasca> createState() => _BotaoCascaState();
}

class _BotaoCascaState extends State<BotaoCasca> with TickerProviderStateMixin {
  late final _luz = ValorCss(this, 0);
  late final _escala = ValorCss(this, 1);
  bool _sobre = false;
  bool _foco = false;

  @override
  void dispose() {
    _luz.dispose();
    _escala.dispose();
    super.dispose();
  }

  void _pousa(bool s) {
    if (s) widget.aoPousar?.call();
    setState(() => _sobre = s);
    _luz.vai(
      s ? 1 : 0,
      ms: widget.msSobre,
      curva: Curves.ease,
      pula: semMovimento(context),
    );
  }

  void _aperta(bool a) => _escala.vai(
    a ? widget.afunda : 1,
    ms: 120,
    pula: semMovimento(context),
  );

  @override
  Widget build(BuildContext context) {
    final ligado = widget.aoTocar != null;
    Widget corpo = AnimatedBuilder(
      animation: Listenable.merge([_luz, _escala]),
      builder: (_, filho) {
        final cor = Color.lerp(widget.repouso, widget.sobre, _luz.value)!;
        return Transform.scale(
          scale: _escala.value,
          child: CustomPaint(
            painter:
                widget.caixa?.call(cor) ?? _PintorLiso(cor, widget.raio),
            foregroundPainter: _foco ? _PintorFoco(widget.raio) : null,
            child: filho,
          ),
        );
      },
      child: widget.filho(context, _sobre && ligado),
    );
    if (widget.dica) corpo = Dica(texto: widget.rotulo, child: corpo);
    return Semantics(
      container: true,
      button: true,
      enabled: ligado,
      selected: widget.marcado,
      expanded: widget.aberto,
      role: widget.papelMenu ? .menuItem : null,
      label: widget.rotulo,
      excludeSemantics: true,
      onTap: widget.aoTocar,
      child: FocusableActionDetector(
        enabled: ligado,
        mouseCursor: SystemMouseCursors.basic,
        onShowHoverHighlight: _pousa,
        onShowFocusHighlight: (f) => setState(() => _foco = f),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => widget.aoTocar?.call(),
          ),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: (_) => widget.aoTocar?.call(),
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: ligado ? (_) => _aperta(true) : null,
          onTapUp: ligado ? (_) => _aperta(false) : null,
          onTapCancel: ligado ? () => _aperta(false) : null,
          onTap: widget.aoTocar,
          child: corpo,
        ),
      ),
    );
  }
}

class _PintorLiso extends CustomPainter {
  const _PintorLiso(this.cor, this.raio);
  final Color cor;
  final double raio;
  @override
  void paint(Canvas canvas, Size size) {
    if (cor.a == 0) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(raio)),
      Paint()..color = cor,
    );
  }

  @override
  bool shouldRepaint(_PintorLiso v) => v.cor != cor || v.raio != raio;
}

/// O contorno de foco: 2 px para dentro, na cor da tinta.
class _PintorFoco extends CustomPainter {
  const _PintorFoco(this.raio);
  final double raio;
  @override
  void paint(Canvas canvas, Size size) => canvas.drawRRect(
    RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(raio.clamp(0, size.shortestSide / 2)),
    ).deflate(1),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Cores.tinta,
  );
  @override
  bool shouldRepaint(_PintorFoco v) => v.raio != raio;
}

/// O `title` do navegador: o nome do botão, depois de um tempo parado em cima.
class Dica extends StatelessWidget {
  const Dica({super.key, required this.texto, required this.child});
  final String texto;
  final Widget child;

  @override
  Widget build(BuildContext context) => RawTooltip(
    semanticsTooltip: null,
    hoverDelay: const Duration(milliseconds: 700),
    enableFeedback: false,
    ignorePointer: true,
    triggerMode: TooltipTriggerMode.longPress,
    tooltipBuilder: (_, a) => FadeTransition(
      opacity: a,
      child: CustomPaint(
        painter: const PintorCaixa(
          raio: 8,
          fundo: Color(0xf5ffffff),
          fio: Color(0x00000000),
          sombra: Color.fromRGBO(30, 34, 50, .22),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          child: Text(texto, style: figtree(12, peso: 500)),
        ),
      ),
    ),
    child: child,
  );
}

/// Texto de uma linha com a altura inteira que o navegador dá a ela: ele
/// arredonda a subida e a descida da fonte em separado.
class Linha extends StatelessWidget {
  const Linha(
    this.texto, {
    super.key,
    required this.tamanho,
    this.peso = 400,
    this.cor = Cores.tinta,
    this.espaco = 0,
    this.iguais = false,
    this.corta = TextOverflow.clip,
  });
  final String texto;
  final double tamanho, peso, espaco;
  final Color cor;
  final bool iguais;
  final TextOverflow corta;

  static double altura(double t) =>
      ((.95 * t).roundToDouble() + (.25 * t).roundToDouble()) / t;

  @override
  Widget build(BuildContext context) => Text(
    texto,
    maxLines: 1,
    softWrap: false,
    overflow: corta,
    style: figtree(
      tamanho,
      peso: peso,
      cor: cor,
      altura: altura(tamanho),
      espaco: espaco,
      numerosIguais: iguais,
    ),
  );
}
