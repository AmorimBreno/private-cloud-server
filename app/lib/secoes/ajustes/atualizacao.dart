import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../casca/toque.dart' show Linha;
import '../../comum/comum.dart';
import '../../comum/icones_pe.dart';
import '../../dados/atualizacao.dart';
import '../../movimento/pecas/base.dart';
import '../../movimento/transicao.dart';
import '../../nucleo/nucleo.dart' show versaoDoApp;
import 'pecas.dart';

const _verde = Color(0xff4bb08a);

class TelaAtualizacao extends StatefulWidget {
  const TelaAtualizacao(this.loja, {super.key});
  final LojaAtualizacao loja;
  @override
  State<TelaAtualizacao> createState() => _TelaAtualizacaoState();
}

class _TelaAtualizacaoState extends State<TelaAtualizacao> {
  @override
  void initState() {
    super.initState();
    // Depois do quadro: a procura avisa quem estiver ouvindo.
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(widget.loja.procura(calada: true)));
  }

  static String _mega(num b) {
    final mb = b / (1 << 20);
    return mb >= 1 || b == 0 ? '${mb.round()}' : '1';
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.loja;
    return ListenableBuilder(
      listenable: Listenable.merge([l, l.ajustes]),
      builder: (_, _) {
        final v = l.versao, fase = l.fase, instalada = l.ajustes.instalada;
        final minha = instalada?.$1 ?? versaoDoApp;
        final novidades = v?.novidades ?? instalada?.$2 ?? const [];
        final (titulo, sub, botao, VoidCallback? toca) = switch (fase) {
          FaseAtualizacao.nova => (
            'Versão ${v!.versao}',
            l.erro ?? (v.bytes > 0 ? '${_mega(v.bytes)} MB' : null),
            'Baixar',
            l.baixa,
          ),
          FaseAtualizacao.baixando => (
            'Baixando',
            v!.bytes > 0 ? '${_mega(v.bytes * l.parte)} de ${_mega(v.bytes)} MB' : null,
            'Cancelar',
            l.cancela,
          ),
          FaseAtualizacao.pronta => (
            'Pronta para instalar',
            'O app fecha e volta sozinho',
            'Reiniciar',
            () => unawaited(l.reinicia()),
          ),
          FaseAtualizacao.emDia => ('Tudo em dia', 'Versão $minha', 'Procurar de novo', () => unawaited(l.procura())),
          FaseAtualizacao.procurando => ('Procurando', 'Versão $minha', null, null),
          FaseAtualizacao.falhou => ('Versão $minha', l.erro, 'Procurar de novo', () => unawaited(l.procura())),
        };
        final escuro = fase == FaseAtualizacao.nova || fase == FaseAtualizacao.pronta;
        final cheio = fase == FaseAtualizacao.pronta || fase == FaseAtualizacao.emDia;
        return PaginaAjustes(
          titulo: 'Atualização',
          filhos: [
            Cartao(
              filhos: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 22),
                  child: Row(
                    spacing: 30,
                    children: [
                      _Anel(
                        parte: cheio
                            ? 1
                            : fase == FaseAtualizacao.baixando
                            ? l.parte
                            : 0,
                        cor: cheio ? _verde : Cores.tinta,
                        numero: fase == FaseAtualizacao.baixando ? '${(l.parte * 100).floor()}%' : v?.versao ?? minha,
                        sub: fase == FaseAtualizacao.baixando
                            ? v!.versao
                            : v == null
                            ? 'instalada'
                            : 'nova',
                      ),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Semantics(
                              header: true,
                              liveRegion: true,
                              child: Linha(titulo, tamanho: 22, peso: 800, espaco: -.02),
                            ),
                            if (sub != null) ...[
                              const SizedBox(height: 4),
                              Text(sub, style: figtree(14, cor: Cores.apagado, altura: 1.2, numerosIguais: fase == FaseAtualizacao.baixando)),
                            ],
                            if (botao != null) ...[
                              const SizedBox(height: 18),
                              BotaoAjuste(
                                botao,
                                aoTocar: toca,
                                altura: 48,
                                folga: 26,
                                tamanho: 15,
                                fundo: escuro ? Cores.tinta : apagadoFundo,
                                cor: escuro ? const Color(0xffffffff) : Cores.tinta,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (novidades.isNotEmpty) ...[
              const Subtitulo('Novidades'),
              Cartao(
                filhos: [
                  for (final (i, n) in novidades.indexed)
                    LinhaAjuste(icone: _icone(n), rotulo: n, ultima: i == novidades.length - 1),
                ],
              ),
            ],
            Cartao(
              filhos: [
                LinhaLiga(
                  icone: IconesPe.atualizacao,
                  rotulo: 'Atualizar sozinho',
                  ligado: l.ajustes.atualizaSozinho,
                  aoMudar: l.poeSozinho,
                  ultima: true,
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  static final _assuntos = [
    (RegExp('envi|upload'), IconesPe.envios),
    (RegExp('calend|feriado|evento|lembrete'), Icones.evento),
    (RegExp('not[ai]|caderno|tabela|lousa'), Icones.nota),
    (RegExp('livro|mang|filme|série|anime|estante|entretenimento'), Icones.serie),
    (RegExp('lixeira'), IconesPe.lixeira),
    (RegExp('servidor'), IconesPe.servidor),
    (RegExp('aviso'), IconesPe.avisos),
    (RegExp('pasta|arquivo|foto|pdf'), Icones.pasta),
  ];

  /// O ícone da parte do app de que a frase fala.
  static DadoIcone _icone(String frase) {
    final f = frase.toLowerCase();
    return _assuntos.where((a) => a.$1.hasMatch(f)).firstOrNull?.$2 ?? IconesPe.atualizacao;
  }
}

class _Anel extends StatefulWidget {
  const _Anel({required this.parte, required this.cor, required this.numero, required this.sub});
  final double parte;
  final Color cor;
  final String numero, sub;
  @override
  State<_Anel> createState() => _AnelState();
}

class _AnelState extends State<_Anel> with SingleTickerProviderStateMixin {
  // 0: quanto do anel, 1: do escuro ao verde
  late final _t = TransicoesCss(this, [
    Transicao(duracao: 300, curva: Curves.linear, valor: widget.parte),
    Transicao(duracao: 300, curva: curvaEase, valor: widget.cor == _verde ? 1 : 0),
  ]);

  @override
  void didUpdateWidget(_Anel v) {
    super.didUpdateWidget(v);
    final seco = calmo(context);
    _t
      ..vai(0, widget.parte, seco: seco)
      ..vai(1, widget.cor == _verde ? 1 : 0, seco: seco);
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      painter: _PintorAnel(_t),
      child: SizedBox.square(
        dimension: 148,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 112,
              height: 38,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(widget.numero, style: figtree(38, peso: 800, espaco: -.03, altura: 1)),
              ),
            ),
            const SizedBox(height: 4),
            Linha(widget.sub, tamanho: 12, peso: 600, cor: Cores.apagado),
          ],
        ),
      ),
    ),
  );
}

class _PintorAnel extends CustomPainter {
  _PintorAnel(this.t) : super(repaint: t);
  final TransicoesCss t;

  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final traco = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..color = const Color.fromRGBO(22, 24, 29, .08);
    canvas
      ..drawCircle(c, 67, Paint()..color = const Color.fromRGBO(255, 255, 255, .7))
      ..drawCircle(c, 67, traco);
    final p = t[0];
    if (p <= 0) return;
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: 67),
      -math.pi / 2,
      2 * math.pi * p,
      false,
      traco
        ..strokeCap = StrokeCap.round
        ..color = Color.lerp(Cores.tinta, _verde, t[1])!,
    );
  }

  @override
  bool shouldRepaint(_PintorAnel v) => v.t != t;
}
