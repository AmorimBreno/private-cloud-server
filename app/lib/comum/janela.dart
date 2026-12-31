import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../movimento/pecas/base.dart';
import '../movimento/transicao.dart';
import 'cores.dart';
import 'efeitos.dart';
import 'superficie.dart';

/// Janela por cima (diálogo), como `.ad-j`/`.ca-j`: o fundo vira uma imagem
/// desfocada uma vez só, o painel cresce e Esc ou clique no véu pedem para
/// fechar. O foco fica preso nela e volta para onde estava.
///
/// Envolve a página inteira: [fundo] é a página, [child] o conteúdo do painel.
class JanelaPorCima extends StatefulWidget {
  const JanelaPorCima({
    super.key,
    required this.aberta,
    required this.aoFechar,
    required this.rotulo,
    required this.fundo,
    required this.child,
    this.largura = 1080,
    this.altura = 760,
    this.margem = 24,
    this.raio = 28,
    this.cor = const Color.fromRGBO(252, 252, 254, .9),
    this.escala = .94,
    this.desce = 0,
    this.entrada = 300,
  });

  final bool aberta;
  final VoidCallback aoFechar;
  final String rotulo;
  final Widget fundo;
  final Widget child;
  final double largura;
  final double altura;
  final double margem;
  final double raio;
  final Color cor;

  /// Escala de partida (.94; calendário .9).
  final double escala;

  /// Deslocamento vertical de partida (calendário -14).
  final double desce;

  /// Duração da subida do painel em ms (calendário 420).
  final double entrada;

  @override
  State<JanelaPorCima> createState() => _JanelaState();
}

class _JanelaState extends State<JanelaPorCima> with TickerProviderStateMixin {
  // 0: véu, 1: opacidade do painel, 2: caminho do painel.
  late final TransicoesCss _t = TransicoesCss(this, [
    Transicao(duracao: 240, curva: curvaEase),
    Transicao(duracao: 200, curva: curvaEase),
    Transicao(duracao: widget.entrada),
  ], aoParar: _parou);
  final _pagina = GlobalKey();
  final _escopo = FocusScopeNode(debugLabel: 'janela');
  final _fundo = _FundoCongelado();
  bool _naTela = false;
  FocusNode? _antes;

  @override
  void initState() {
    super.initState();
    if (widget.aberta) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _muda(true);
      });
    }
  }

  @override
  void didUpdateWidget(JanelaPorCima oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.aberta != widget.aberta) _muda(widget.aberta);
  }

  void _muda(bool abre) {
    final seco = calmo(context) || !TickerMode.valuesOf(context).enabled;
    if (abre) {
      _naTela = true;
      _antes = FocusManager.instance.primaryFocus;
      _t
        ..troca(0, 1, duracao: 240, curva: curvaEase, seco: seco)
        ..troca(1, 1, duracao: 200, curva: curvaEase, seco: seco)
        ..troca(2, 1, duracao: widget.entrada, seco: seco);
    } else {
      _t
        ..troca(0, 0, duracao: 240, curva: curvaEase, seco: seco)
        ..troca(1, 0, duracao: 180, curva: curvaEase, seco: seco)
        ..troca(2, 0, duracao: 200, curva: curvaSaida, seco: seco);
    }
    // a foto é tirada depois do quadro, com a página já pintada; na saída, de
    // novo, para o véu sumir sobre o que está lá agora
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_naTela) return;
      _congela();
      if (abre) {
        _escopo.requestFocus();
      } else if (_antes?.context != null) {
        _antes!.requestFocus();
      }
      if (seco) _parou();
    });
  }

  void _congela() {
    final r = _pagina.currentContext?.findRenderObject();
    if (r is! RenderRepaintBoundary || !r.hasSize || r.size.isEmpty) return;
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1;
    // com efeitos leves o véu fica só no tom
    if (!Efeitos.saoLeves(context)) _fundo.tira(r, dpr * .5);
  }

  void _parou() {
    if (mounted && !widget.aberta && _naTela) {
      setState(() => _naTela = false);
      _fundo.limpa();
    }
  }

  @override
  void dispose() {
    _t.dispose();
    _escopo.dispose();
    _fundo.limpa();
    _fundo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      // a página parada: nada anima atrás da foto e o que estava aberto sobre
      // ela (menu, busca, dica) se fecha
      TickerMode(
        enabled: !widget.aberta,
        child: ExcludeFocus(
          excluding: widget.aberta,
          child: ExcludeSemantics(
            excluding: widget.aberta,
            child: RepaintBoundary(key: _pagina, child: widget.fundo),
          ),
        ),
      ),
      if (_naTela)
        IgnorePointer(
          ignoring: !widget.aberta,
          child: FocusScope(
            node: _escopo,
            // ouvido no escopo: vale também com o foco nele, antes de um Tab
            onKeyEvent: (_, e) {
              if (e is! KeyDownEvent ||
                  e.logicalKey != LogicalKeyboardKey.escape) {
                return KeyEventResult.ignored;
              }
              widget.aoFechar();
              return KeyEventResult.handled;
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                Semantics(
                  button: true,
                  label: 'Fechar',
                  onTap: widget.aoFechar,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTap: widget.aoFechar,
                    child: CustomPaint(
                      painter: _Veu(_t, _fundo, () {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted && _naTela) _congela();
                        });
                      }),
                    ),
                  ),
                ),
                _painel(),
              ],
            ),
          ),
        ),
    ],
  );

  Widget _painel() => LayoutBuilder(
    builder: (context, c) => Center(
      child: SizedBox(
        width: (c.maxWidth - 2 * widget.margem).clamp(0, widget.largura),
        height: (c.maxHeight - 2 * widget.margem).clamp(0, widget.altura),
        child: Semantics(
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: widget.rotulo,
          child: Vidro(
            raio: widget.raio,
            cor: widget.cor,
            desfoque: 0,
            sombras: [sombraCss(24, 64, .22)],
            borda: Cores.contorno,
            repinta: _t,
            opacidade: () => _t[1],
            transforma: (s) {
              final p = _t[2];
              return p == 1
                  ? null
                  : matrizCss(
                      dy: widget.desce * (1 - p),
                      sx: widget.escala + (1 - widget.escala) * p,
                      centro: s.center(Offset.zero),
                    );
            },
            child: ClipRRect(
              borderRadius: BorderRadius.circular(widget.raio),
              child: widget.child,
            ),
          ),
        ),
      ),
    ),
  );
}

/// A página desfocada (8) e com o tom do véu, numa imagem só.
class _FundoCongelado extends ChangeNotifier {
  ui.Image? imagem;
  Size tamanho = Size.zero;

  void tira(RenderRepaintBoundary pagina, double razao) {
    final ui.Image foto;
    try {
      foto = pagina.toImageSync(pixelRatio: razao);
    } catch (_) {
      return; // sem camada ainda: o véu fica só no tom
    }
    final gravador = ui.PictureRecorder();
    final canvas = Canvas(gravador);
    canvas
      ..drawImage(
        foto,
        Offset.zero,
        Paint()
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: 8 * razao,
            sigmaY: 8 * razao,
            tileMode: TileMode.mirror,
          ),
      )
      ..drawPaint(Paint()..color = _Veu.tom);
    final desenho = gravador.endRecording();
    imagem?.dispose();
    imagem = desenho.toImageSync(foto.width, foto.height);
    tamanho = pagina.size;
    desenho.dispose();
    foto.dispose();
    notifyListeners();
  }

  void limpa() {
    imagem?.dispose();
    imagem = null;
    tamanho = Size.zero;
  }
}

class _Veu extends CustomPainter {
  _Veu(this.t, this.fundo, this.velha)
    : super(repaint: Listenable.merge([t, fundo]));
  final TransicoesCss t;
  final _FundoCongelado fundo;

  /// A janela mudou de tamanho: a foto não serve mais.
  final VoidCallback velha;

  static const tom = Color.fromRGBO(226, 228, 236, .5);

  @override
  void paint(Canvas canvas, Size size) {
    final a = t[0];
    final im = fundo.imagem;
    if (im == null) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = tom.withValues(alpha: tom.a * a),
      );
      return;
    }
    if (fundo.tamanho != size) velha();
    canvas.drawImageRect(
      im,
      Offset.zero & Size(im.width.toDouble(), im.height.toDouble()),
      Offset.zero & size,
      Paint()
        ..color = Color.fromRGBO(0, 0, 0, a)
        ..filterQuality = FilterQuality.low,
    );
  }

  @override
  bool shouldRepaint(_Veu old) => old.fundo != fundo;
}
