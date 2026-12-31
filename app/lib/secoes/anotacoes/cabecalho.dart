import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../comum/comum.dart';
import '../../dados/anotacoes.dart';
import '../../movimento/pecas/pecas.dart';
import 'caderno.dart';
import 'cartoes.dart' show quantas;
import 'grade.dart';
import 'icones_notas.dart';
import 'navega.dart';
import 'pecas.dart';

/// O vidro de uma barra que fica por cima do que rola: cheio em cima e se
/// desfazendo embaixo.
class VidroDoTopo extends StatelessWidget {
  const VidroDoTopo({super.key, required this.altura, required this.sobra});
  final double altura, sobra;
  @override
  Widget build(BuildContext context) {
    final total = altura + sobra, cheio = total * .74;
    return IgnorePointer(
      child: BackdropGroup(
        child: Stack(
          children: [
            for (final (a, z, s) in [(0.0, cheio, 18.0), (cheio, cheio + (total - cheio) * .35, 9.0), (cheio + (total - cheio) * .35, cheio + (total - cheio) * .7, 4.0)])
              Positioned(
                left: 0,
                right: 0,
                top: a,
                height: z - a,
                child: ClipRect(child: BackdropFilter(filter: ui.ImageFilter.blur(sigmaX: s, sigmaY: s, tileMode: ui.TileMode.mirror), child: const SizedBox.expand())),
              ),
          ],
        ),
      ),
    );
  }
}

/// Voltar, título, busca e mais opções.
class CabecalhoNotas extends StatelessWidget {
  const CabecalhoNotas({super.key, required this.loja, required this.onde, required this.busca, required this.campo, required this.foco, required this.aoVoltar, required this.aoOpcoes, this.miniKey, this.miniSome = false, this.aparece, this.desliza = false, required this.rolado});
  final LojaAnotacoes loja;
  final Onde onde;
  final String busca;
  final TextEditingController campo;
  final FocusNode foco;
  final VoidCallback aoVoltar;
  final void Function(Pasta p, Rect de) aoOpcoes;
  final Key? miniKey;
  final bool miniSome;
  final (Listenable, double Function())? aparece;
  final bool desliza;
  final ValueNotifier<bool> rolado;

  @override
  Widget build(BuildContext context) {
    final x = onde.t == Parte.pasta ? loja.pasta(onde.id) : null;
    final a = aparece;
    Widget vem(Widget w, {bool anda = false}) => a == null
        ? w
        : Movido(repinta: a.$1, opacidade: a.$2, transforma: anda && desliza ? (_) => Matrix4.translationValues(-16 * (1 - a.$2()), 0, 0) : null, child: w);
    final titulo = busca.isNotEmpty
        ? 'Busca'
        : switch (onde.t) {
            Parte.casa => 'Anotações',
            Parte.rapidas => 'Notas rápidas',
            Parte.pasta => x?.nome ?? '',
          };
    final sub = busca.isNotEmpty
        ? switch (Grade.resultados(loja, busca).length) {
            1 => '1 resultado',
            final n => '$n resultados',
          }
        : quantas(switch (onde.t) {
            Parte.casa => loja.notas.length,
            Parte.rapidas => loja.rapidas.length,
            Parte.pasta => loja.tudo(onde.id!).length,
          });
    return SizedBox(
      height: 90,
      child: Stack(
        children: [
          ValueListenableBuilder(valueListenable: rolado, builder: (_, v, _) => v ? const VidroDoTopo(altura: 76, sobra: 14) : const SizedBox.shrink()),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 76,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Row(
                children: [
                  if (onde.t != Parte.casa || busca.isNotEmpty)
                    Padding(padding: const EdgeInsets.only(right: 10), child: Transform.translate(offset: const Offset(-8, 0), child: SizedBox(width: 28, child: OverflowBox(maxWidth: 36, child: vem(Redondo('Voltar', Icones.esquerda, (_) => aoVoltar(), traco: 2)))))),
                  if (x != null && busca.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Opacity(opacity: miniSome ? 0 : 1, child: Caderno.de(x, loja, key: miniKey, w: 30, etiqueta: false, comFrente: false, pequeno: true)),
                    ),
                  Expanded(
                    child: vem(
                      anda: true,
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        spacing: 10,
                        children: [
                          Flexible(child: Semantics(header: true, child: Text(titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: figtree(26, peso: 800, espaco: -.02, altura: 1.2)))),
                          Text(sub, style: figtree(14, cor: Cores.apagado)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  vem(_Campo(campo: campo, foco: foco)),
                  if (x != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 10),
                      child: vem(Redondo('Mais opções', IconesNotas.mais3, (c) => aoOpcoes(loja.pasta(onde.pasta) ?? x, lugarDe(c)))),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Campo extends StatelessWidget {
  const _Campo({required this.campo, required this.foco});
  final TextEditingController campo;
  final FocusNode foco;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: foco,
    builder: (_, _) => GestureDetector(
      onTap: foco.requestFocus,
      child: CustomPaint(
        painter: FundoToque(null, cor: foco.hasFocus ? const Color(0xffffffff) : tinta(.055), sobre: tinta(.055), sombras: foco.hasFocus ? const [BoxShadow(color: Cores.tinta, spreadRadius: 2)] : null),
        child: SizedBox(
          width: 270,
          height: 38,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              spacing: 8,
              children: [
                const Icone(Icones.busca, tamanho: 18, traco: 2, cor: Cores.apagado),
                Expanded(
                  child: CallbackShortcuts(
                    bindings: {
                      const SingleActivator(LogicalKeyboardKey.escape): () {
                        campo.clear();
                        foco.unfocus();
                      },
                    },
                    child: CampoTexto(rotulo: 'Buscar nas anotações', dica: 'Buscar nas anotações', controller: campo, focusNode: foco, estilo: figtree(14, peso: 500)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
