import 'package:flutter/widgets.dart';

import '../../../movimento/pecas/pecas.dart' show Rola;
import '../cartoes/base.dart';
import '../cartoes/cartao.dart';
import 'controle.dart';
import 'fluxo.dart';
import 'passagem.dart';
import 'grade_conta.dart';

/// 'em 40 min', 'em 2h', 'agora, até 11h', 'amanhã, 15h'
String faltaPara(Evento e, int minuto) {
  final n = entreDias(Agora.hoje, e.d);
  if (n == 0) {
    final m = e.ini - minuto;
    if (m <= 0) return e.dura > 0 ? 'agora, até ${horaTexto(hora((e.ini + e.dura) % 1440))}' : 'agora';
    if (m < 60) return 'em $m min';
    return m % 60 < 8 || m >= 240 ? 'em ${m ~/ 60}h' : 'em ${m ~/ 60}h${z2(m % 60 ~/ 5 * 5)}';
  }
  return '${longe(e.d)}, ${horaTexto(e.h)}';
}

/// O lado esquerdo do dia: o número, o próximo e o que dura o dia inteiro.
class ResumoDoDia extends StatelessWidget {
  const ResumoDoDia({
    super.key,
    required this.d,
    required this.c,
    required this.cena,
    required this.largura,
    required this.aoAndar,
  });
  final String d;
  final ControleCalendario c;
  final Cenario cena;
  final double largura;
  final KeyEventResult Function(Evento, KeyEvent) aoAndar;

  @override
  Widget build(BuildContext context) {
    final hoje = d == Agora.hoje, tam = (largura * .19).clamp(116.0, 216.0), nome = (largura * .019).clamp(16.0, 20.0);
    final evs = [for (final e in c.loja.dia(d)) if (naFaixa(e)) e];
    return ShaderMask(
      shaderCallback: (z) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: [0, 12 / z.height, 1 - 40 / z.height, 1],
        colors: const [Color(0x00ffffff), branco, branco, Color(0x00ffffff)],
      ).createShader(z),
      child: SingleChildScrollView(
      padding: const EdgeInsets.only(top: 10, bottom: 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            label: dataLonga(d),
            excludeSemantics: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: NumeroGigante(
                      cena.fluxo,
                      d,
                      estilo: figtree(tam, peso: 800, espaco: -.075, altura: .9),
                      child: Rola('${diaDo(d)}', estilo: figtree(tam, peso: 800, espaco: -.075, altura: .9)),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (hoje) Txt('Hoje', nome, linha: nome * 1.3, peso: 700, cor: const Color(0xffc2341d)),
                    Txt(
                      diasSemana[diaSemana(d)],
                      nome,
                      linha: nome * 1.3,
                      peso: hoje ? 400 : 700,
                      cor: hoje ? Cores.apagado : tintaForte,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          for (final e in evs)
            Padding(
              key: ValueKey(e.id),
              padding: const EdgeInsets.only(bottom: 10),
              child: CartaoVivo(
                cena: cena,
                e: e,
                k: 'resumo|${e.id}',
                tamanho: Tamanho.cheio,
                raio: 18,
                tecla: (ev) => aoAndar(e, ev),
              ),
            ),
        ],
      ),
    ),
    );
  }
}
