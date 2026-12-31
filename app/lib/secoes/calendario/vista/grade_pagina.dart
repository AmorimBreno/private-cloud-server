import 'package:flutter/widgets.dart';

import '../cartoes/base.dart';
import '../cartoes/cartao.dart';
import 'fluxo.dart';
import 'grade_conta.dart';
import 'mes_conta.dart' show NaSemana;

const margemDasHoras = 52.0, umaFaixa = 28.0;

/// O que uma página da grade mostra: 7 dias ou 1.
class DadosDaPagina {
  DadosDaPagina(this.dias, this.blocos, this.faixa);
  final List<String> dias;
  final List<List<Bloco>> blocos;
  final List<NaSemana> faixa;
  int get pistasUsadas => faixa.fold(0, (m, i) => max(m, i.t + 1));
}

/// O gesto que está em curso, para a página mostrar a vaga e o horário.
class EmGesto {
  const EmGesto({this.levado, this.escolha});
  final String? levado;

  /// Dia, início e fim do que está sendo criado, em minutos.
  final (String, int, int)? escolha;
}

String intervalo(int a, int b) => '${horaTexto(hora(a))} às ${horaTexto(hora(b % 1440))}';

class PaginaDaGrade extends StatefulWidget {
  const PaginaDaGrade({
    super.key,
    required this.p,
    required this.ph,
    required this.larguras,
    required this.cena,
    required this.versao,
    required this.minuto,
    required this.gesto,
    required this.novo,
    required this.aoCriar,
    required this.aoAlargar,
    required this.aoAndar,
  });
  final DadosDaPagina p;
  final double ph;

  /// Início e largura de cada dia.
  final List<(double, double)> larguras;
  final Cenario cena;
  final int versao, minuto;
  final EmGesto gesto;
  final String? novo;
  final void Function(String d, int minuto) aoCriar;
  final void Function(String d) aoAlargar;
  final KeyEventResult Function(Evento, KeyEvent) aoAndar;
  @override
  State<PaginaDaGrade> createState() => _PaginaDaGradeState();
}

class _PaginaDaGradeState extends State<PaginaDaGrade> {
  (String, int)? _chao;

  double _y(num m) => m * widget.ph / 60;

  @override
  Widget build(BuildContext context) {
    final p = widget.p, hoje = p.dias.indexOf(Agora.hoje), agora = _y(widget.minuto);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (hoje >= 0 && p.dias.length > 1)
          Positioned(
            left: widget.larguras[hoje].$1 - 4,
            width: widget.larguras[hoje].$2,
            top: 0,
            bottom: 0,
            child: const IgnorePointer(child: ColoredBox(color: Color.fromRGBO(255, 255, 255, .58))),
          ),
        for (final (i, d) in p.dias.indexed) ..._dia(i, d),
        if (hoje >= 0) ...[
          if (p.dias.length > 1)
            Positioned(
              left: widget.larguras.first.$1,
              right: 17,
              top: agora - .5,
              height: 1,
              child: const IgnorePointer(child: ColoredBox(color: Color.fromRGBO(224, 72, 58, .2))),
            ),
          Positioned(
            left: widget.larguras[hoje].$1,
            width: widget.larguras[hoje].$2 - 5,
            top: agora - 5,
            height: 10,
            child: IgnorePointer(
              child: CustomPaint(
                painter: Pinta((c, z) {
                  final t = Paint()..color = const Color(0xffe0483a);
                  c
                    ..drawRRect(RRect.fromLTRBR(0, 4, z.width, 6, const Radius.circular(1)), t)
                    ..drawCircle(const Offset(0, 5), 7, Paint()..color = const Color.fromRGBO(255, 255, 255, .85))
                    ..drawCircle(const Offset(0, 5), 5, t);
                }, 0),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Iterable<Widget> _dia(int i, String d) sync* {
    final (x, w) = widget.larguras[i];
    final l = widget.p.blocos[i];
    final emGesto = widget.gesto.levado != null || widget.gesto.escolha != null;
    final chao = _chao;
    yield Positioned(
      left: x,
      width: w,
      top: 0,
      height: _y(1440),
      child: Listener(
        onPointerDown: (e) => widget.cena.desce(e, Alvo.dia(d)),
        child: MouseRegion(
          onHover: (e) {
            final m = (e.localPosition.dy / widget.ph * 2).floor().clamp(0, 46) * 30;
            if (_chao != (d, m)) setState(() => _chao = (d, m));
          },
          onExit: (_) => setState(() => _chao = null),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTapUp: (e) => widget.aoCriar(d, (e.localPosition.dy / widget.ph * 2).floor().clamp(0, 46) * 30),
          ),
        ),
      ),
    );
    if (chao != null && chao.$1 == d && !emGesto) {
      yield Positioned(
        left: x,
        width: w - 5,
        top: _y(chao.$2),
        height: widget.ph - 2,
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color.fromRGBO(22, 24, 29, .035),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Center(child: Icone(Icones.mais, tamanho: 18, cor: Color.fromRGBO(22, 24, 29, .34))),
          ),
        ),
      );
    }
    final cabem = max(1, ((w - 5 - 26) / 76).floor());
    for (final b in l) {
      final junta = b.de > cabem;
      if (junta && b.coluna >= cabem - 1 && cabem > 1 || junta && cabem == 1 && b.coluna >= 1) continue;
      final colunas = junta ? max(1, cabem - 1) : b.de, livre = w - (junta ? 28 : 0), u = livre / colunas;
      yield Positioned(
        key: ValueKey(b.k),
        left: x + b.coluna * u,
        width: u,
        top: _y(b.ini),
        height: max(26.0, _y(b.fim - b.ini)),
        child: Padding(padding: const EdgeInsets.fromLTRB(0, 0, 5, 2), child: _bloco(b)),
      );
    }
    for (final s in sobras(l, cabem == 1 ? 2 : cabem)) {
      if (!l.any((b) => b.de > cabem)) break;
      yield Positioned(
        left: x + w - 28,
        width: 26,
        top: _y(s.ini),
        height: max(30.0, _y(s.fim - s.ini) - 2),
        child: _Sobra(s, () => widget.aoAlargar(d)),
      );
    }
    if (widget.gesto.escolha case (final q, final a, final b) when q == d) {
      final t = tonsDaCor('azul');
      yield Positioned(
        left: x,
        width: w - 5,
        top: _y(a),
        height: max(20.0, _y(b - a) - 2),
        child: IgnorePointer(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
            decoration: BoxDecoration(
              color: t.fundo,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: t.cheia, width: 2),
            ),
            child: Txt(intervalo(a, b), 13, peso: 650, cor: t.tinta, linhas: 1, iguais: true),
          ),
        ),
      );
    }
  }

  Widget _bloco(Bloco b) {
    final e = b.e, levado = widget.gesto.levado == e.id, novo = widget.novo == e.id;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: CartaoVivo(
            cena: widget.cena,
            e: e,
            k: b.k,
            tamanho: Tamanho.bloco,
            raio: 14,
            vaga: levado,
            novo: novo,
            tecla: (ev) => widget.aoAndar(e, ev),
          ),
        ),
        if (!e.fixo && !novo && !levado && !b.depois && (e.dura > 0 || e.perna != null))
          Positioned(left: 0, right: 0, bottom: -3, height: 12, child: _Alca(widget.cena, b)),
      ],
    );
  }
}

class _Alca extends StatelessWidget {
  const _Alca(this.cena, this.b);
  final Cenario cena;
  final Bloco b;
  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: (e) => cena.desce(e, Alvo.alca(b.e, b.k)),
    child: MouseRegion(
      cursor: SystemMouseCursors.resizeUpDown,
      child: Sobre(
        construtor: (_, s) => FadeTransition(
          opacity: s,
          child: Center(
            child: Container(
              width: 24,
              height: 4,
              decoration: BoxDecoration(
                color: tintaForte.withValues(alpha: .7),
                borderRadius: BorderRadius.circular(9),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Sobra extends StatelessWidget {
  const _Sobra(this.s, this.aoTocar);
  final Sobra s;
  final VoidCallback aoTocar;
  @override
  Widget build(BuildContext context) => Clicavel(
    rotulo: 'Mais ${s.l.length} ${s.l.length > 1 ? 'eventos' : 'evento'}',
    aoTocar: aoTocar,
    raio: 10,
    escala: 1,
    construtor: (_, q) => CustomPaint(
      painter: Pinta((c, z) {
        c.drawRRect(
          RRect.fromRectAndRadius(Offset.zero & z, const Radius.circular(10)),
          Paint()..color = Color.fromRGBO(22, 24, 29, .05 + .05 * q.sobre),
        );
        final alto = z.height - 31, vao = max(1, s.fim - s.ini);
        for (final (i, b) in s.l.take(3).indexed) {
          final y = 26 + (b.ini - s.ini) / vao * alto;
          c.drawRRect(
            RRect.fromLTRBR(4 + i * 6.5, y, 9 + i * 6.5, y + max(4, (b.fim - b.ini) / vao * alto), const Radius.circular(3)),
            Paint()..color = tonsCartao(b.e.cor).cheia.withValues(alpha: .75),
          );
        }
      }, s, repaint: q.muda),
      child: Align(
        alignment: Alignment.topCenter,
        child: Txt('+${s.l.length}', 12, linha: 24, peso: 700, iguais: true),
      ),
    ),
  );
}

/// As horas na margem e as linhas; a hora de agora no lugar da que ela cobre.
class HorasDaGrade extends StatelessWidget {
  const HorasDaGrade(this.ph, this.agora, {super.key});
  final double ph;

  /// Nulo: hoje não está à mostra.
  final int? agora;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: IgnorePointer(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            left: margemDasHoras,
            right: 12,
            child: CustomPaint(
              painter: Pinta((c, z) {
                final p = Paint()..color = const Color.fromRGBO(22, 24, 29, .065);
                for (var h = 0; h < 24; h++) {
                  c.drawRect(Rect.fromLTWH(0, h * ph, z.width, 1), p);
                }
              }, ph),
            ),
          ),
          for (var h = 1; h < 24; h++)
            if (agora == null || (h * 60 - agora!).abs() * ph / 60 > 14)
              Positioned(
                left: 0,
                width: margemDasHoras - 10,
                top: h * ph - 9,
                child: Txt('${h}h', 12, linha: 18, peso: 500, cor: const Color(0xff646a76), alinha: TextAlign.right, iguais: true),
              ),
          if (agora case final m?)
            Positioned(
              left: 0,
              width: margemDasHoras - 10,
              top: m * ph / 60 - 9,
              child: Txt(hora(m), 12, linha: 18, peso: 700, cor: const Color(0xffc2341d), alinha: TextAlign.right, iguais: true),
            ),
        ],
      ),
    ),
  );
}

/// Os dias e a faixa do dia inteiro, em cima da grade.
class TopoDaSemana extends StatelessWidget {
  const TopoDaSemana({
    super.key,
    required this.p,
    required this.larguras,
    required this.cena,
    required this.pistas,
    required this.gesto,
    required this.novo,
    required this.versao,
    required this.aoDia,
    required this.aoMais,
    required this.aoCriar,
    required this.aoAndar,
  });
  final DadosDaPagina p;
  final List<(double, double)> larguras;
  final Cenario cena;

  /// Quantas filas cabem na faixa.
  final int pistas;
  final int versao;
  final EmGesto gesto;
  final String? novo;
  final ValueChanged<String> aoDia, aoCriar;
  final VoidCallback aoMais;
  final KeyEventResult Function(Evento, KeyEvent) aoAndar;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      for (final (i, d) in p.dias.indexed) ...[
        if (d == Agora.hoje)
          Positioned(
            left: larguras[i].$1 - 4,
            width: larguras[i].$2,
            top: 2,
            bottom: 0,
            child: const IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Color.fromRGBO(255, 255, 255, .58),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
                ),
              ),
            ),
          ),
        Positioned(
          left: larguras[i].$1,
          width: larguras[i].$2,
          top: 58,
          bottom: 0,
          child: Listener(
            onPointerDown: (e) => cena.desce(e, Alvo.dia(d)),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: () => aoCriar(d),
            ),
          ),
        ),
        Positioned(left: larguras[i].$1, width: larguras[i].$2, top: 2, height: 56, child: _dia(d)),
      ],
      for (final i in p.faixa)
        if (i.t < pistas)
          Positioned(
            key: ValueKey('faixa|${i.k}'),
            left: larguras[i.a].$1,
            width: larguras[i.z].$1 + larguras[i.z].$2 - larguras[i.a].$1 - (i.p.continuaDir ? 0 : 5),
            top: 64 + i.t * umaFaixa,
            height: 24,
            child: CartaoVivo(
              cena: cena,
              e: i.e,
              k: 'faixa|${i.k}',
              pedaco: i.p,
              vaga: gesto.levado == i.e.id,
              novo: novo == i.e.id,
              tecla: (ev) => aoAndar(i.e, ev),
            ),
          ),
      for (var c = 0; c < p.dias.length; c++)
        if (p.faixa.where((i) => i.t >= pistas && i.a <= c && i.z >= c).length case final n when n > 0)
          Positioned(
            left: larguras[c].$1,
            top: 64 + pistas * umaFaixa - 2,
            child: Clicavel(
              rotulo: 'Mais $n ${n > 1 ? 'eventos' : 'evento'} do dia inteiro',
              aoTocar: aoMais,
              raio: 8,
              construtor: (_, q) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Txt('+$n', 12, linha: 20, peso: 650, cor: Cores.apagado),
              ),
            ),
          ),
    ],
  );

  Widget _dia(String d) {
    final hoje = d == Agora.hoje, foi = d.compareTo(Agora.hoje) < 0;
    return Clicavel(
      rotulo: '${diasSemana[diaSemana(d)]}, ${dataLonga(d)}',
      raio: 16,
      escala: 1,
      aoTocar: () => aoDia(d),
      construtor: (_, q) => CustomPaint(
        painter: Pinta((c, z) {
          if (q.sobre == 0) return;
          c.drawRRect(
            RRect.fromLTRBR(0, 0, z.width - 5, z.height, const Radius.circular(16)),
            Paint()..color = Color.fromRGBO(22, 24, 29, .05 * q.sobre),
          );
        }, d, repaint: q.muda),
        child: Row(
          children: [
            const SizedBox(width: 8),
            Txt(
              '${diaDo(d)}',
              27,
              linha: 27,
              peso: hoje ? 800 : 700,
              espaco: -.035,
              iguais: true,
              cor: foi ? const Color(0xff6a707c) : tintaForte,
            ),
            const SizedBox(width: 7),
            Flexible(
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Txt(
                  diasSemana[diaSemana(d)].substring(0, 3),
                  13,
                  peso: 600,
                  cor: hoje ? const Color(0xffc2341d) : Cores.apagado,
                  linhas: 1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
