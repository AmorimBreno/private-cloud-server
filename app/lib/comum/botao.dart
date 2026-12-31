import 'package:flutter/widgets.dart';

import 'cores.dart';
import 'dica.dart';
import 'interacao.dart';
import 'superficie.dart';
import 'tipo.dart';

/// `claro`, `escuro` e `icone` de `.ent-bt`; `simples` é o `.wc` das barras
/// (sem fundo até o ponteiro passar) e `perigo` o `.wx` de fechar.
enum TipoBotao { claro, escuro, simples, perigo }

class Botao extends StatelessWidget {
  const Botao({
    super.key,
    required this.rotulo,
    required this.aoTocar,
    this.texto,
    this.icone,
    this.tipo = TipoBotao.claro,
    this.altura = 36,
    this.largura,
    this.raio = 999,
    this.corSobre,
    this.dica,
    this.ligado,
    this.aberto,
    this.focusNode,
    this.autofocus = false,
  }) : assert(texto != null || icone != null);

  /// Nome do botão para leitor de tela (e a dica, se [dica] repetir).
  final String rotulo;
  final VoidCallback? aoTocar;
  final String? texto;

  /// Desenhado na cor do texto (`IconTheme`).
  final Widget? icone;
  final TipoBotao tipo;
  final double altura;

  /// Sem texto, a largura é a [altura].
  final double? largura;
  final double raio;

  /// Fundo do `simples` sob o ponteiro (.08 no `.wc`, .06 na lupa).
  final Color? corSobre;
  final String? dica;
  final bool? ligado;
  final bool? aberto;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final botao = Clicavel(
      rotulo: rotulo,
      aoTocar: aoTocar,
      raio: raio,
      ligado: ligado,
      aberto: aberto,
      focusNode: focusNode,
      autofocus: autofocus,
      construtor: (context, c) {
        final cor = switch (tipo) {
          TipoBotao.escuro => const Color(0xffffffff),
          TipoBotao.perigo when c.apontado => const Color(0xffffffff),
          _ => Cores.tinta,
        };
        final conteudo = Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            ?icone,
            if (texto != null)
              Text(
                texto!,
                softWrap: false,
                style: figtree(14, peso: 600, cor: cor),
              ),
          ],
        );
        return Opacity(
          opacity: aoTocar == null ? .4 : 1,
          child: CustomPaint(
            painter: _FundoBotao(
              c,
              tipo,
              raio,
              corSobre ?? const Color.fromRGBO(22, 24, 29, .08),
            ),
            child: SizedBox(
              height: altura,
              width: largura ?? (texto == null ? altura : null),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: texto == null ? 0 : 14,
                ),
                child: Center(
                  widthFactor: 1,
                  child: IconTheme.merge(
                    data: IconThemeData(color: cor),
                    child: DefaultTextStyle.merge(
                      style: TextStyle(color: cor),
                      child: conteudo,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    return dica == null ? botao : Dica(dica!, child: botao);
  }
}

class _FundoBotao extends CustomPainter {
  _FundoBotao(this.c, this.tipo, this.raio, this.corSobre)
    : super(repaint: c.muda);
  final Clique c;
  final TipoBotao tipo;
  final double raio;
  final Color corSobre;

  @override
  void paint(Canvas canvas, Size size) {
    final caixa = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(raio),
    ).scaleRadii();
    final (de, para) = switch (tipo) {
      TipoBotao.claro => (Cores.painel, Cores.contorno),
      TipoBotao.escuro => (Cores.tinta, Cores.escuroSobre),
      TipoBotao.simples => (corSobre.withValues(alpha: 0), corSobre),
      TipoBotao.perigo => (Cores.perigo.withValues(alpha: 0), Cores.perigo),
    };
    if (tipo == TipoBotao.claro) {
      pintaSombraFora(canvas, caixa, [sombraCss(2, 8, .1)]);
    }
    canvas.drawRRect(caixa, Paint()..color = Color.lerp(de, para, c.sobre)!);
    if (tipo == TipoBotao.claro) {
      canvas.drawRRect(
        caixa.deflate(.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = Cores.contorno,
      );
    }
  }

  @override
  bool shouldRepaint(_FundoBotao old) =>
      old.tipo != tipo || old.raio != raio || old.corSobre != corSobre;
}
