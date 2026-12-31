import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../casca/desenho.dart' show caminhoSvg;
import '../../casca/toque.dart' show Linha;
import '../../comum/comum.dart';
import '../../comum/confirma.dart';
import '../../nucleo/nucleo.dart';
import 'pecas.dart';

/// Quem está usando a conta. O que está em uso aparece com a tela acesa.
class TelaAparelhos extends StatefulWidget {
  const TelaAparelhos(this.aparelhos, {super.key, this.agora = DateTime.now});
  final Aparelhos aparelhos;
  final DateTime Function() agora;
  @override
  State<TelaAparelhos> createState() => _TelaAparelhosState();
}

class _TelaAparelhosState extends State<TelaAparelhos> {
  List<Aparelho> _lista = const [];
  String? _erro;
  bool _vista = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final vista = TickerMode.valuesOf(context).enabled;
    if (vista && !_vista) unawaited(_le());
    _vista = vista;
  }

  Future<void> _le() => _tenta(() async {
    final l = await widget.aparelhos.lista();
    if (mounted) setState(() => _lista = l);
  });

  Future<void> _tenta(Future<void> Function() f) async {
    String? erro;
    try {
      await f();
    } on ErroNucleo catch (e) {
      erro = e.mensagem;
    }
    if (mounted && erro != _erro) setState(() => _erro = erro);
  }

  Future<void> _desconecta(Aparelho a) async {
    final sim = await confirma(
      context,
      arte: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: DesenhoAparelho(a.tipo, aceso: a.tipo == TipoAparelho.celular, altura: a.tipo == TipoAparelho.celular ? 120 : 100),
      ),
      titulo: 'Desconectar ${a.nome}?',
      detalhe: 'Para entrar de novo, vai precisar da senha.',
      acao: 'Desconectar',
    );
    if (!sim || !mounted) return;
    await _tenta(() async {
      await widget.aparelhos.desconecta(a.id);
      await _le();
    });
  }

  @override
  Widget build(BuildContext context) => PaginaAjustes(
    titulo: 'Aparelhos',
    largura: 920,
    filhos: [
      if (_erro case final e?) Recado(e),
      if (_lista.isNotEmpty)
        LayoutBuilder(
          builder: (_, c) {
            final w = (c.maxWidth - 32) / 3;
            return Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                for (final a in _lista) SizedBox(key: ValueKey(a.id), width: w, child: _cartao(a, w)),
              ],
            );
          },
        ),
    ],
  );

  Widget _cartao(Aparelho a, double largura) {
    final ha = widget.agora().difference(a.vistoEm);
    final emUso = a.este || ha.inMinutes < 15;
    return Cartao(
      raio: 26,
      folga: const EdgeInsets.fromLTRB(18, 24, 18, 20),
      alinha: CrossAxisAlignment.center,
      filhos: [
        SizedBox(
          height: 158,
          width: largura - 36,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.bottomCenter,
            child: DesenhoAparelho(a.tipo, aceso: emUso, altura: a.tipo == TipoAparelho.celular ? 156 : 149),
          ),
        ),
        const SizedBox(height: 18),
        Linha(a.nome, tamanho: 17, peso: 700, corta: TextOverflow.ellipsis),
        const SizedBox(height: 8),
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 7,
          children: [
            if (emUso)
              const SizedBox.square(
                dimension: 8,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: Color(0xff4bb08a), shape: BoxShape.circle),
                ),
              ),
            Linha(a.este ? 'Agora' : quanto(ha), tamanho: 13, cor: Cores.apagado),
          ],
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 48,
          child: Center(
            child: a.este
                ? const DecoratedBox(
                    decoration: BoxDecoration(
                      color: Color.fromRGBO(157, 127, 220, .24),
                      borderRadius: BorderRadius.all(Radius.circular(99)),
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 11, vertical: 3),
                      child: Linha('Este PC', tamanho: 12, peso: 700),
                    ),
                  )
                : BotaoAjuste(
                    'Desconectar',
                    rotulo: 'Desconectar ${a.nome}',
                    folga: 16,
                    tamanho: 13,
                    cor: vermelho,
                    aoTocar: () => unawaited(_desconecta(a)),
                  ),
          ),
        ),
      ],
    );
  }
}

/// "Agora", "Há 3 minutos", "Há 12 dias".
String quanto(Duration d) {
  String ha(int n, String um, String varios) => 'Há $n ${n == 1 ? um : varios}';
  if (d.inMinutes < 1) return 'Agora';
  if (d.inHours < 1) return ha(d.inMinutes, 'minuto', 'minutos');
  if (d.inDays < 1) return ha(d.inHours, 'hora', 'horas');
  if (d.inDays < 60) return ha(d.inDays, 'dia', 'dias');
  if (d.inDays < 730) return ha(d.inDays ~/ 30, 'mês', 'meses');
  return ha(d.inDays ~/ 365, 'ano', 'anos');
}

/// O notebook ou o celular, com a tela do app quando [aceso].
class DesenhoAparelho extends StatelessWidget {
  const DesenhoAparelho(this.tipo, {super.key, required this.aceso, required this.altura});
  final TipoAparelho tipo;
  final bool aceso;
  final double altura;

  @override
  Widget build(BuildContext context) {
    final celular = tipo == TipoAparelho.celular;
    return RepaintBoundary(
      child: CustomPaint(
        size: Size(altura * (celular ? 90 : 240) / 160, altura),
        painter: _Pintor(celular, aceso),
      ),
    );
  }
}

class _Pintor extends CustomPainter {
  const _Pintor(this.celular, this.aceso);
  final bool celular, aceso;

  static const _pastas = [
    (Color(0xff5b97ee), Color(0xff8fb7f3)),
    (Color(0xffee78a6), Color(0xfff8b9d0)),
    (Color(0xffefb91f), Color(0xffffd96a)),
    (Color(0xff9d7fdc), Color(0xffcdb9f6)),
    (Color(0xff2cada8), Color(0xff8adfd7)),
    (Color(0xffec6655), Color(0xffffa898)),
  ];
  static const _casco = Color(0xff23262e), _chao = Color.fromRGBO(30, 34, 50, .13);
  static const _forte = Color.fromRGBO(22, 24, 29, .45), _fraca = Color.fromRGBO(22, 24, 29, .13);

  @override
  void paint(Canvas canvas, Size s) {
    canvas.scale(s.height / 160);
    void caixa(double x, double y, double w, double h, double r, Color cor) => canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
      Paint()..color = cor,
    );
    void tela(Rect r, double raio) => canvas.drawRRect(
      RRect.fromRectAndRadius(r, Radius.circular(raio)),
      aceso
          ? (Paint()
              ..shader = ui.Gradient.linear(
                Offset.zero,
                const Offset(1, 1),
                const [Color(0xfff6ecd2), Color(0xffeef0f6), Color(0xffd9d3f1)],
                const [0, .45, 1],
                TileMode.clamp,
                // o degradê do SVG vale na caixa de 1 x 1 da forma
                (Matrix4.translationValues(r.left, r.top, 0)..scaleByDouble(r.width, r.height, 1, 1)).storage,
              ))
          : (Paint()..color = const Color(0xff8b93a5)),
    );
    if (celular) {
      canvas.drawOval(Rect.fromCenter(center: const Offset(45, 153), width: 68, height: 10), Paint()..color = _chao);
      caixa(9, 4, 72, 146, 14, _casco);
      tela(const Rect.fromLTWH(13, 8, 64, 138), 10.5);
      if (aceso) {
        caixa(19.8, 28.9, 25.2, 5.2, 2, _forte);
        for (final (i, (escura, clara)) in _pastas.indexed) {
          final x = i.isEven ? 21.9 : 51.9, y = 51 + i ~/ 2 * 22.5;
          caixa(x, y, 16.3, 12, 2.6, escura);
          caixa(x, y + 3, 16.3, 9.4, 2.6, clara);
        }
        caixa(20, 130, 50, 10, 5, const Color.fromRGBO(255, 255, 255, .85));
      }
      canvas.drawCircle(const Offset(45, 14), 2.3, Paint()..color = _casco);
      return;
    }
    canvas.drawOval(Rect.fromCenter(center: const Offset(120, 150), width: 208, height: 14), Paint()..color = _chao);
    caixa(30, 14, 180, 116, 11, _casco);
    tela(const Rect.fromLTWH(37, 21, 166, 102), 5);
    if (aceso) {
      caixa(44.6, 30, 32.8, 6, 2, _forte);
      caixa(44.6, 46, 24.6, 5, 2, const Color.fromRGBO(22, 24, 29, .28));
      for (final y in const [57.0, 68.0, 79.0]) {
        caixa(44.6, y, 24.6, 5, 2, _fraca);
      }
      for (final (i, (escura, clara)) in _pastas.indexed) {
        final x = const [85.7, 127.2, 168.8][i % 3], y = i < 3 ? 48.0 : 79.2;
        caixa(x, y, 24.9, 18.4, 3.9, escura);
        caixa(x, y + 4.6, 24.9, 14.4, 3.9, clara);
      }
    }
    canvas
      ..drawPath(caminhoSvg('M12 130h216v5a9 9 0 0 1-9 9H21a9 9 0 0 1-9-9z'), Paint()..color = const Color(0xffc9cdd6))
      ..drawPath(caminhoSvg('M12 130h216v3H12z'), Paint()..color = const Color(0xffeceef2))
      ..drawPath(caminhoSvg('M98 130h44a5 5 0 0 1-5 4h-34a5 5 0 0 1-5-4z'), Paint()..color = Cores.icone2);
  }

  @override
  bool shouldRepaint(_Pintor v) => v.celular != celular || v.aceso != aceso;
}
