import 'package:flutter/widgets.dart';

import '../../casca/desenho.dart' show caminhoSvg;
import '../../casca/secao.dart';
import '../../casca/toque.dart' show Linha, PintorCaixa;
import '../../comum/comum.dart';
import '../../comum/icones_pe.dart';
import '../../dados/ajustes.dart';
import '../../dados/sistema.dart';
import '../../movimento/pecas/base.dart';
import '../../movimento/transicao.dart';
import 'pecas.dart';

class TelaGeral extends StatefulWidget {
  const TelaGeral({super.key, required this.ajustes, required this.abertura, required this.secoes});
  final Ajustes ajustes;
  final AberturaComSistema? abertura;
  final List<Secao> secoes;

  @override
  State<TelaGeral> createState() => _TelaGeralState();
}

class _TelaGeralState extends State<TelaGeral> {
  bool _abre = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Lido de novo quando a página volta à vista: a pessoa pode ter desligado
    // pelo Gerenciador de Tarefas.
    if (TickerMode.valuesOf(context).enabled) _abre = widget.abertura?.ligada ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.ajustes;
    return ListenableBuilder(
      listenable: a,
      builder: (_, _) => PaginaAjustes(
        titulo: 'Geral',
        filhos: [
          Cartao(
            filhos: [
              LinhaAjuste(
                icone: IconesPe.geral,
                rotulo: 'Tela inicial',
                fim: _Segmentos(
                  secoes: widget.secoes,
                  ativo: widget.secoes.any((s) => s.id == a.telaInicial) ? a.telaInicial : widget.secoes.first.id,
                  aoMudar: (id) => a.telaInicial = id,
                ),
              ),
              if (widget.abertura case final s?)
                LinhaLiga(
                  icone: IconesPe.nestePc,
                  rotulo: 'Abrir com o Windows',
                  ligado: _abre,
                  aoMudar: (v) => setState(() => _abre = s.liga(v)),
                ),
              LinhaLiga(
                icone: IconesPe.envios,
                rotulo: 'Continuar enviando com a janela fechada',
                ligado: a.continuaEnviando,
                aoMudar: (v) => a.continuaEnviando = v,
                ultima: true,
              ),
            ],
          ),
          const Subtitulo('Efeitos'),
          Cartao(
            filhos: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Row(
                  spacing: 20,
                  children: [
                    for (final (nome, leves) in const [('Completos', false), ('Leves', true)])
                      Expanded(
                        child: _Efeito(nome: nome, leves: leves, ativo: a.leves == leves, aoTocar: () => a.leves = leves),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Segmentos extends StatelessWidget {
  const _Segmentos({required this.secoes, required this.ativo, required this.aoMudar});
  final List<Secao> secoes;
  final String ativo;
  final ValueChanged<String> aoMudar;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: apagadoFundo, borderRadius: BorderRadius.circular(99)),
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 2,
        children: [
          for (final s in secoes)
            Clicavel(
              rotulo: s.nome,
              escolhido: s.id == ativo,
              aoTocar: () => aoMudar(s.id),
              construtor: (_, _) => CustomPaint(
                painter: s.id == ativo
                    ? const PintorCaixa(
                        raio: 18,
                        fundo: Color(0xffffffff),
                        sombra: Color.fromRGBO(30, 34, 50, .14),
                      )
                    : null,
                child: SizedBox(
                  width: 44,
                  height: 36,
                  child: Center(child: Icone(s.icone, tamanho: 22)),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class _Efeito extends StatefulWidget {
  const _Efeito({required this.nome, required this.leves, required this.ativo, required this.aoTocar});
  final String nome;
  final bool leves, ativo;
  final VoidCallback aoTocar;
  @override
  State<_Efeito> createState() => _EfeitoState();
}

class _EfeitoState extends State<_Efeito> with SingleTickerProviderStateMixin {
  late final _t = TransicoesCss(this, [
    Transicao(duracao: 250, curva: curvaEase, valor: widget.ativo ? 1 : 0),
  ]);

  @override
  void didUpdateWidget(_Efeito v) {
    super.didUpdateWidget(v);
    _t.vai(0, widget.ativo ? 1 : 0, seco: calmo(context));
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Clicavel(
    rotulo: 'Efeitos ${widget.nome.toLowerCase()}',
    escolhido: widget.ativo,
    raio: 18,
    aoTocar: widget.aoTocar,
    construtor: (_, _) => Column(
      spacing: 10,
      children: [
        CustomPaint(
          foregroundPainter: _AnelEfeito(_t),
          child: RepaintBoundary(
            child: SizedBox(
              height: 128,
              width: double.infinity,
              child: CustomPaint(painter: _Miniatura(widget.leves)),
            ),
          ),
        ),
        Linha(widget.nome, tamanho: 15, peso: 600),
      ],
    ),
  );
}

/// `box-shadow: 0 0 0 3px` no escolhido e `0 0 0 1px` no outro.
class _AnelEfeito extends CustomPainter {
  _AnelEfeito(this.t) : super(repaint: t);
  final TransicoesCss t;

  @override
  void paint(Canvas canvas, Size s) {
    final v = t[0], g = 1 + 2 * v;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(18)).inflate(g / 2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = g
        ..color = Color.lerp(const Color.fromRGBO(22, 24, 29, .1), Cores.tinta, v)!,
    );
  }

  @override
  bool shouldRepaint(_AnelEfeito v) => v.t != t;
}

/// O app em miniatura, num desenho de 210 x 128 que cobre a caixa.
class _Miniatura extends CustomPainter {
  const _Miniatura(this.leves);
  final bool leves;

  static const _manchas = [
    (24.0, 20.0, 40.0, Color.fromRGBO(239, 185, 31, .35)),
    (190.0, 16.0, 52.0, Color.fromRGBO(157, 127, 220, .4)),
    (14.0, 116.0, 46.0, Color.fromRGBO(236, 102, 85, .38)),
    (196.0, 122.0, 50.0, Color.fromRGBO(44, 173, 168, .35)),
  ];
  static const _pastas = [
    (36.0, Color(0xff5b97ee), Color(0xffaaccff)),
    (86.0, Color(0xffee78a6), Color(0xffffb2ce)),
    (136.0, Color(0xffefb91f), Color(0xffffd96a)),
  ];

  @override
  void paint(Canvas canvas, Size s) {
    final k = s.width / 210 > s.height / 128 ? s.width / 210 : s.height / 128;
    canvas
      ..clipRRect(RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(18)))
      ..drawColor(Cores.fundo, BlendMode.src)
      ..translate((s.width - 210 * k) / 2, (s.height - 128 * k) / 2)
      ..scale(k);
    if (!leves) {
      for (final (x, y, r, cor) in _manchas) {
        canvas.drawCircle(
          Offset(x, y),
          r,
          Paint()
            ..color = cor
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
        );
      }
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(16, 26, 200, 110), const Radius.circular(14)),
      Paint()..color = leves ? const Color(0xfffbfbfc) : const Color.fromRGBO(255, 255, 255, .62),
    );
    final costas = caminhoSvg('M0 52a4 4 0 0 1 4-4h11l5 5h15a4 4 0 0 1 4 4v24h-39z');
    for (final (x, escura, clara) in _pastas) {
      canvas
        ..drawPath(costas.shift(Offset(x, 0)), Paint()..color = escura)
        ..drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(x - 2, 60, 43, 29), const Radius.circular(5)),
          Paint()..color = leves ? clara : clara.withValues(alpha: .75),
        );
    }
  }

  @override
  bool shouldRepaint(_Miniatura v) => v.leves != leves;
}
