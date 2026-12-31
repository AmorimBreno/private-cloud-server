import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../casca/css.dart' show semMovimento;
import '../casca/desenho.dart' show caminhoSvg;
import '../casca/toque.dart' show PintorCaixa;
import '../comum/cores.dart';
import '../comum/icones.dart';
import '../comum/interacao.dart';
import '../comum/superficie.dart' show Vidro;
import '../comum/tipo.dart';
import '../dados/baixa_um.dart';
import '../dados/conexao.dart';
import '../nucleo/nucleo.dart';
import '../secoes/arquivos/camada.dart';
import '../secoes/arquivos/previa.dart';
import '../secoes/arquivos/textos.dart' show tamanho;
import 'icones.dart';
import 'pecas.dart';

const _branco = Color(0xffffffff);

/// Abre um arquivo que não está neste aparelho: a miniatura desfocada e a
/// opção de baixar. [aoChegar] abre o arquivo no lugar desta tela.
void abreSoNoServidor(
  BuildContext context, {
  required LojaConexao conexao,
  required ItemArquivo item,
  required FocusNode volta,
  required ValueChanged<ItemArquivo> aoChegar,
}) => abreCamada(
  context,
  rotulo: item.nome,
  volta: volta,
  monta: (_, remove) => SoNoServidor(
    conexao: conexao,
    item: item,
    aoFechar: remove,
    aoChegar: (i) {
      remove();
      aoChegar(i);
    },
  ),
);

class SoNoServidor extends StatefulWidget {
  const SoNoServidor({
    super.key,
    required this.conexao,
    required this.item,
    required this.aoFechar,
    required this.aoChegar,
  });
  final LojaConexao conexao;
  final ItemArquivo item;
  final VoidCallback aoFechar;
  final ValueChanged<ItemArquivo> aoChegar;

  @override
  State<SoNoServidor> createState() => _SoNoServidorState();
}

class _SoNoServidorState extends State<SoNoServidor> {
  Nucleo get _n => widget.conexao.nucleo;
  late final _baixa = BaixaUm(_n, widget.item, aoChegar: () => unawaited(_chegou()));
  String _pasta = '';

  @override
  void initState() {
    super.initState();
    unawaited(_acha());
  }

  Future<void> _acha() async {
    final i = widget.item;
    var p = 'Início';
    if (i.pai.isNotEmpty) {
      try {
        p = (await _n.arquivos.item(i.fonte, i.pai)).nome;
      } on ErroNucleo {
        return;
      }
    }
    if (mounted) setState(() => _pasta = p);
  }

  Future<void> _chegou() async {
    var i = widget.item;
    try {
      i = await _n.arquivos.item(i.fonte, i.id);
    } on ErroNucleo {
      // Abre com o que já se sabia dele.
    }
    if (mounted) widget.aoChegar(i);
  }

  @override
  void dispose() {
    _baixa.dispose();
    super.dispose();
  }

  Widget _foto(double densidade) => Image(
    // A mesma da grade: sem conexão, é a que já está aqui.
    image: ImagemMiniatura.de(_n, widget.item, lado: ladoPrevia(tamanhoPrevia(widget.item), densidade)),
    fit: BoxFit.cover,
    width: double.infinity,
    height: double.infinity,
    gaplessPlayback: true,
    excludeFromSemantics: true,
    errorBuilder: (_, _, _) => const ColoredBox(color: Color(0xff3a3644)),
  );

  @override
  Widget build(BuildContext context) {
    final i = widget.item, foto = Previa.temMiniatura(i);
    final d = MediaQuery.devicePixelRatioOf(context);
    return Focus(
      autofocus: true,
      onKeyEvent: (_, e) => teclaDaCamada(e, {
        const SingleActivator(LogicalKeyboardKey.escape): widget.aoFechar,
        const SingleActivator(LogicalKeyboardKey.space): widget.aoFechar,
      }),
      child: Nasce(
        cresce: false,
        child: ColoredBox(
          color: const Color(0xff17141c),
          child: LayoutBuilder(
            builder: (_, c) => Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.hardEdge,
              children: [
                if (foto)
                  Positioned(
                    left: -40,
                    right: -40,
                    top: -40,
                    bottom: -40,
                    child: RepaintBoundary(
                      child: ImageFiltered(
                        imageFilter: ui.ImageFilter.compose(
                          outer: ui.ImageFilter.blur(sigmaX: 50, sigmaY: 50, tileMode: TileMode.decal),
                          inner: const ColorFilter.matrix([
                            .55, 0, 0, 0, 0, //
                            0, .55, 0, 0, 0, //
                            0, 0, .55, 0, 0, //
                            0, 0, 0, 1, 0, //
                          ]),
                        ),
                        child: _foto(d),
                      ),
                    ),
                  ),
                Positioned(
                  left: c.maxWidth * .12,
                  right: c.maxWidth * .12,
                  top: 92,
                  bottom: 120,
                  child: foto ? _moldura(d) : Center(child: _capa()),
                ),
                Positioned(left: 28, right: 80, top: 22, child: _titulo()),
                Positioned(right: 16, top: 20, child: _fecha()),
                Positioned(left: 0, right: 0, bottom: 36, child: Center(child: _pilula())),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _moldura(double d) => CustomPaint(
    painter: const PintorCaixa(
      raio: 20,
      fio: Color(0x00000000),
      sombra: Color.fromRGBO(0, 0, 0, .4),
      desfoque: 70,
      desce: 24,
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: RepaintBoundary(
        child: Transform.scale(
          scale: 1.02,
          child: ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 3, sigmaY: 3, tileMode: TileMode.clamp),
            child: _foto(d),
          ),
        ),
      ),
    ),
  );

  /// Sem miniatura, o desenho do tipo.
  Widget _capa() {
    final t = tamanhoPrevia(widget.item) * 2.4;
    return CustomPaint(size: t, painter: PintorCapa(widget.item.tipo, 20, const (24, 35, .4)));
  }

  Widget _titulo() {
    const sombra = [Shadow(offset: Offset(0, 1), blurRadius: 8, color: Color.fromRGBO(0, 0, 0, .4))];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        Text(
          widget.item.nome,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: figtree(17, peso: 700, cor: _branco, altura: 20 / 17).copyWith(shadows: sombra),
        ),
        Text(
          _pasta,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: figtree(13, cor: const Color.fromRGBO(255, 255, 255, .8), altura: 15 / 13).copyWith(shadows: sombra),
        ),
      ],
    );
  }

  Widget _fecha() => Clicavel(
    rotulo: 'Fechar',
    aoTocar: widget.aoFechar,
    construtor: (_, _) => DecoratedBox(
      decoration: const BoxDecoration(shape: BoxShape.circle, color: Color.fromRGBO(255, 255, 255, .16)),
      child: SizedBox.square(
        dimension: 44,
        child: Center(child: Icone(IconesEnvios.fecha, tamanho: 21, traco: 2, cor: _branco)),
      ),
    ),
  );

  Widget _pilula() => ListenableBuilder(
    listenable: Listenable.merge([_baixa, widget.conexao]),
    builder: (context, _) => Vidro(
      raio: 28,
      cor: const Color.fromRGBO(20, 18, 26, .66),
      borda: const Color.fromRGBO(255, 255, 255, .14),
      sombras: const [],
      desfoque: 20,
      saturacao: 1,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 6, 6, 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 14,
          children: [
            CustomPaint(size: const Size.square(20), painter: _Wifi(widget.conexao.sem)),
            Semantics(
              liveRegion: true,
              child: Text(
                _baixa.erro.isEmpty ? 'Só no servidor' : _baixa.erro,
                style: figtree(14, peso: 600, cor: _branco),
              ),
            ),
            _botao(),
          ],
        ),
      ),
    ),
  );

  Widget _botao() {
    final quer = _baixa.quer, t = tamanho(widget.item.tamanho);
    final cor = quer ? _branco : Cores.tinta;
    return Clicavel(
      rotulo: _baixa.andando
          ? 'Baixando, ${_baixa.porCento}%. Cancelar'
          : quer
          ? 'Na fila. Tirar da fila'
          : 'Baixar $t',
      aoTocar: () => unawaited(_baixa.alterna()),
      construtor: (_, _) => AnimatedContainer(
        duration: Duration(milliseconds: semMovimento(context) ? 0 : 250),
        curve: Curves.ease,
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: quer ? const Color(0xff2f8a66) : _branco,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            Nasce(
              key: ValueKey(quer),
              child: Icone(quer ? IconesEnvios.relogio : IconesEnvios.desce, tamanho: 18, traco: 2.1, cor: cor),
            ),
            Text(
              _baixa.andando
                  ? 'Baixando'
                  : quer
                  ? 'Na fila'
                  : 'Baixar',
              style: figtree(14, peso: 600, cor: cor),
            ),
            Opacity(
              opacity: .8,
              child: Text(
                _baixa.andando ? '${_baixa.porCento}%' : t,
                style: figtree(14, peso: 500, cor: cor, numerosIguais: _baixa.andando),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// O sinal claro da pílula; cortado sem conexão.
class _Wifi extends CustomPainter {
  const _Wifi(this.corte);
  final bool corte;
  static final _arcos = [
    for (final d in const [
      'M2.5 9.2a14 14 0 0 1 19 0',
      'M5.6 12.6a9.4 9.4 0 0 1 12.8 0',
      'M8.8 16a4.7 4.7 0 0 1 6.4 0',
    ])
      caminhoSvg(d),
  ];

  @override
  void paint(Canvas canvas, Size s) {
    canvas.scale(s.width / 24);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.6
      ..color = const Color.fromRGBO(255, 255, 255, .75);
    for (final a in _arcos) {
      canvas.drawPath(a, p);
    }
    canvas.drawCircle(const Offset(12, 19.6), 1.6, Paint()..color = p.color);
    if (corte) canvas.drawLine(const Offset(4, 4), const Offset(20, 20), p..color = const Color(0xffe0646a));
  }

  @override
  bool shouldRepaint(_Wifi v) => v.corte != corte;
}
