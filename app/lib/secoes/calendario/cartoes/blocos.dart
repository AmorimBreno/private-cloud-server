import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:flutter/widgets.dart';

import 'arranjos.dart';
import 'base.dart';
import 'cheios.dart' show Folheto, itensDoCartao, melhoresDados;
import 'desenhos.dart';
import 'linhas.dart' show corPostit, faixa, papelPostit, xadrez;

/// O que cabe num bloco da grade de horas de [w] por [h].
class _Medida {
  const _Medida(this.w, this.h);
  final double w, h;
  bool get fino => w <= 95;
  bool get e1 => h >= 88 && w >= 100;
  bool get e2 => h >= 130 && w >= 110;
  bool get e3 => h >= 190 && w >= 150;
  bool get grande => h >= 112 && w >= 130;

  EdgeInsets get folga => grande
      ? const EdgeInsets.symmetric(horizontal: 14, vertical: 12)
      : h >= 54
      ? (fino ? const EdgeInsets.fromLTRB(8, 7, 5, 6) : const EdgeInsets.symmetric(horizontal: 10, vertical: 8))
      : EdgeInsets.fromLTRB(fino ? 7 : 8, h >= 34 ? 3 : 0, fino ? 5 : 8, 0);
  int get linhas => h < 54
      ? 1
      : h >= 180 && w <= 129
      ? 5
      : h >= 90
      ? 3
      : 2;
  (double, double) get letra => grande
      ? (15, 19)
      : h >= 54 && !fino
      ? (13, 16)
      : (12.5, 15);
}

/// Um evento na grade de horas: cresce em personalidade com a altura.
class PapelBloco extends StatelessWidget {
  const PapelBloco(this.e, this.loja, {super.key});
  final Evento e;
  final LojaCalendario loja;

  bool get _comCaixa => e.tipo == 'lembrete';

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final m = _Medida(c.maxWidth, c.maxHeight), t = tonsCartao(e.cor);
      final escuro = mescla(t.cheia, t.tinta, .48), claroConsulta = e.tipo == 'consulta' && m.h < 54;
      final (tinta, titulo) = switch (e.tipo) {
        'reuniao' => (Color(e.feito ? 0xffc9d0da : 0xffb4bcc9), Color(e.feito ? 0xffeef1f5 : 0xffffffff)),
        'lembrete' || 'compras' => (const Color(0xff4b4f5a), const Color(0xff24272f)),
        'treino' => (const Color(0xff33502c), tintaForte),
        'encomenda' => (const Color(0xff4a3610), tintaForte),
        'feriado' => (const Color(0xff575d69), tintaForte),
        'consulta' when claroConsulta => (branco, branco),
        _ => (t.tinta, tintaForte),
      };
      final corTitulo = e.feito && e.tipo != 'reuniao' ? const Color(0xff4d525e) : titulo;
      final (f, lh) = m.letra;
      final risca = e.feito && !const {'reuniao', 'evento', 'conta'}.contains(e.tipo);
      final nome = Riscado(
        e.titulo,
        figtree(f, peso: e.feito ? 600 : 700, altura: lh / f, espaco: -.005, cor: corTitulo),
        riscado: risca,
        linhas: m.linhas,
      );
      Widget? hora;
      if (!e.dia && !(m.fino && m.h < 34)) {
        hora = Txt(
          m.h >= 34 && m.w >= 104 ? e.quando : horaTexto(e.h),
          m.grande ? 13 : 12,
          linha: m.grande ? 17 : 15,
          peso: 500,
          linhas: 1,
        );
      }
      final tarefas = e.tipo == 'compras' ? loja.tarefas(e) : const <Tarefa>[];
      if (e.tipo == 'compras' && tarefas.isNotEmpty && !m.fino) {
        hora = Txt('${tarefas.where((x) => x.feito).length}/${tarefas.length}', 12, linha: 15, peso: 600, iguais: true);
      }
      final emLinha = m.h < 34 || e.tipo == 'compras';
      final cabeca = Row(
        crossAxisAlignment: m.h >= 34 ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        spacing: 6,
        children: [
          if (_comCaixa && !m.fino)
            Controle(
              rotulo: '${e.feito ? 'Reabrir' : 'Concluir'} ${e.titulo}',
              marcado: e.feito,
              raio: 5.5,
              escala: .86,
              aoTocar: () => loja.conclui(e, !e.feito),
              construtor: (_, _) => CaixaCartao(marcada: e.feito, tamanho: 16),
            ),
          Expanded(
            child: emLinha
                ? Row(spacing: 6, children: [Expanded(child: nome), ?hora])
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      nome,
                      if (hora != null) Padding(padding: EdgeInsets.only(top: m.h >= 54 ? 2 : 0), child: hora),
                    ],
                  ),
          ),
        ],
      );
      final extra = _extra(context, m, t, tarefas);
      Widget corpo = Padding(
        padding: m.folga.copyWith(
          right: m.h < 34 && (e.tipo == 'lembrete' || e.tipo == 'compras') ? 13 : null,
          bottom: e.tipo == 'treino' && m.e1 ? 5 : null,
        ),
        // bloco baixo demais para o texto: ele passa da borda e é cortado
        child: extra == null
            ? OverflowBox(
                alignment: m.h >= 34 ? Alignment.topCenter : Alignment.center,
                minHeight: 0,
                maxHeight: double.infinity,
                child: SizedBox(width: double.infinity, child: cabeca),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  cabeca,
                  Expanded(child: Padding(padding: EdgeInsets.only(top: _antesDoExtra), child: extra)),
                ],
              ),
      );
      if (e.tipo == 'restaurante') {
        corpo = _naToalha(m, cabeca, corpo, extra);
      } else if (e.tipo == 'consulta' && m.h >= 54) {
        corpo = Container(
          margin: const EdgeInsets.fromLTRB(4, 8, 4, 4),
          decoration: BoxDecoration(color: branco, borderRadius: BorderRadius.circular(8)),
          child: corpo,
        );
      }
      return Sobre(
        ms: 250,
        construtor: (_, s) => Tinta(
          tinta,
          child: CustomPaint(
            painter: Pinta(
              (c, z) => _fundo(c, z, m, t, escuro, s.value),
              (e.tipo, e.cor, e.feito, e.texto('postit')),
              repaint: s,
            ),
            child: ClipRRect(borderRadius: BorderRadius.circular(12), child: corpo),
          ),
        ),
      );
    },
  );

  double get _antesDoExtra => switch (e.tipo) {
    'lembrete' => 5,
    'compras' => 4,
    'encomenda' => 2,
    _ => 8,
  };

  /// A reserva é um cartão branco por cima do xadrez.
  Widget _naToalha(_Medida m, Widget cabeca, Widget corpo, Widget? extra) {
    BoxDecoration folha(double r) => BoxDecoration(color: branco, borderRadius: BorderRadius.circular(r));
    if (m.e3) {
      return Padding(
        padding: const EdgeInsets.all(6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(padding: const EdgeInsets.fromLTRB(11, 9, 11, 10), decoration: folha(7), child: cabeca),
            Expanded(child: Padding(padding: const EdgeInsets.only(top: 8), child: extra)),
          ],
        ),
      );
    }
    if (m.h < 54) {
      return Container(margin: const EdgeInsets.all(3), decoration: folha(9), child: corpo);
    }
    return Container(
      margin: const EdgeInsets.all(5),
      decoration: folha(7),
      clipBehavior: Clip.hardEdge,
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 7),
      child: extra == null
          // o que não cabe é cortado pela folha
          ? OverflowBox(
              fit: OverflowBoxFit.deferToChild,
              alignment: Alignment.topLeft,
              minHeight: 0,
              maxHeight: double.infinity,
              child: SizedBox(width: double.infinity, child: cabeca),
            )
          : Column(
        mainAxisSize: m.e1 ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          cabeca,
          Expanded(child: Padding(padding: const EdgeInsets.only(top: 8), child: extra)),
        ],
      ),
    );
  }

  Widget? _extra(BuildContext context, _Medida m, Tons t, List<Tarefa> tarefas) {
    switch (e.tipo) {
      case 'lembrete':
        final s = loja.texto(e);
        if (!m.e1 || s.isEmpty) return null;
        return Padding(
          padding: EdgeInsets.only(left: m.w <= 129 ? 0 : 22),
          child: Txt(
            s,
            13,
            linha: 18,
            cor: Color(e.feito ? 0xff5f6470 : 0xff4b4f5a),
            linhas: ((m.h - 50) / 18).floor().clamp(1, 3),
          ),
        );
      case 'compras':
        if (!m.e1 || tarefas.isEmpty) return null;
        return ColunaInteira(vao: 0, children: itensDoCartao(e, loja, tarefas, 12, bloco: true));
      case 'reuniao':
        if (!m.e1 || e.pessoas.isEmpty) return null;
        return TelasDaChamada(e, bloco: true, largura: m.w, altura: m.h);
      case 'restaurante':
        if (m.e3) return Center(child: MesaPosta(e, max: 6, alturaMax: 150));
        if (!m.e1) return null;
        final p = mesaPara(e);
        return ColunaInteira(
          children: [
            if (e.texto('local').isNotEmpty) LinhaIcone(iconeLugar, e.texto('local'), bloco: true),
            if (p.isNotEmpty) LinhaIcone(iconeGente, p, bloco: true),
          ],
        );
      case 'aniversario':
        if (!m.e2) return null;
        return Align(
          alignment: Alignment.bottomRight,
          child: Transform.scale(scale: .72, alignment: Alignment.bottomRight, child: VelaDoBolo(e)),
        );
      case 'treino':
        if (!m.e1) return null;
        final km = e.numero('km');
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (km != null && m.h >= 140) ...[Distancia(km, tamanho: 30, linha: 26, cor: tintaForte, unidade: 14), const SizedBox(height: 7)],
            Expanded(
              child: LayoutBuilder(
                builder: (_, c) => OverflowBox(
                  maxWidth: c.maxWidth + (m.grande ? 16 : 10),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: MapaDoTreino(e),
                  ),
                ),
              ),
            ),
          ],
        );
      case 'conta':
        final v = e.numero('valor');
        if (!m.e1 || v == null) return null;
        return Align(
          alignment: Alignment.bottomLeft,
          child: FittedBox(fit: BoxFit.scaleDown, child: ValorConta(v, tamanho: 24, linha: 24, centavos: 13, cor: tintaForte, moeda: t.tinta)),
        );
      case 'prazo':
        final l = loja.tarefas(e);
        if (!m.e1 || l.isEmpty) return null;
        return Align(alignment: Alignment.bottomLeft, child: Bolinhas(l, tamanho: 12, tons: t));
      case 'encomenda':
        if (!m.e1) return null;
        return Column(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CaminhoEntrega(e, tons: t),
            Txt(etapasEntrega[etapaEntrega(e) - 1], 13, linha: 17, peso: 500, linhas: 1),
          ],
        );
      case 'consulta':
        if (!m.e1) return null;
        return ColunaInteira(
          children: [
            if (e.texto('quem').isNotEmpty) LinhaIcone(iconeGente, e.texto('quem'), bloco: true),
            if (e.texto('local').isNotEmpty) LinhaIcone(iconeLugar, e.texto('local'), bloco: true),
          ],
        );
      case 'evento':
        if (!m.e1) return null;
        final l = e.texto('local'), g = e.pessoas;
        if (l.isEmpty && g.isEmpty) {
          final d = melhoresDados(e, loja);
          return d.isEmpty ? null : ColunaInteira(children: Folheto.pecas(d, bloco: true));
        }
        return ColunaInteira(
          ultimoEmbaixo: g.isNotEmpty,
          children: [
            if (l.isNotEmpty) LinhaIcone(iconeLugar, l, bloco: true),
            if (g.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(padding: const EdgeInsets.all(2), child: Caras(g, tamanho: 26, papel: t.fundo)),
              ),
          ],
        );
    }
    return null;
  }

  void _fundo(Canvas c, Size z, _Medida m, Tons t, Color escuro, double s) {
    final r = RRect.fromRectAndRadius(Offset.zero & z, const Radius.circular(12)), p = Paint();
    final post = e.tipo == 'lembrete' || e.tipo == 'compras';
    if (s > 0 && !post) {
      pintaSombraFora(c, r, [BoxShadow(color: Color.fromRGBO(30, 34, 60, .12 * s), offset: const Offset(0, 6), blurRadius: 18)]);
    }
    void liso(Color a) => c.drawRRect(r, p..color = a);
    void recorta(void Function() f) {
      c
        ..save()
        ..clipRRect(r);
      f();
      c.restore();
    }

    switch (e.tipo) {
      case 'reuniao':
        liso(Color(e.feito ? 0xff39404c : 0xff1b1f27));
      case 'feriado':
        liso(const Color.fromRGBO(22, 24, 29, .05));
      case 'consulta':
        liso(escuro);
        if (m.h >= 54) {
          final g = Rect.fromLTWH(z.width / 2 - 17, 3, 34, 10);
          c.drawRRect(
            RRect.fromRectAndRadius(g, const Radius.circular(4)),
            Paint()
              ..shader = const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xffe4e7ec), Color(0xffb3b9c4)],
              ).createShader(g),
          );
        }
      case 'restaurante':
        recorta(() {
          c.drawRect(Offset.zero & z, p..color = branco);
          xadrez(c, z, t.cheia.withValues(alpha: .34), 6);
        });
      case 'treino':
        recorta(() {
          c.drawRect(Offset.zero & z, p..color = Color(e.feito ? 0xffe3eed8 : 0xffd9eac9));
          if (m.e1) {
            c.drawRect(Offset.zero & z, Paint()..color = branco);
          } else {
            faixa(c, z, 8, .74, 5);
            faixa(c, z, 112, .71, 7);
          }
        });
      case 'conta':
        final d = Path()..moveTo(0, z.height);
        dentes(d, 0, z.width, z.height, 9, -4.5);
        final f = Path.combine(PathOperation.difference, Path()..addRRect(r), d..close());
        c
          ..drawPath(f, p..color = branco)
          ..save()
          ..clipPath(f)
          ..drawDRRect(r, r.deflate(1), Paint()..color = const Color(0xffd5d9e0))
          ..restore();
      case 'prazo':
        recorta(() {
          c
            ..drawRect(Offset.zero & z, p..color = branco)
            ..drawRect(Rect.fromLTWH(0, 0, z.width, 5), Paint()..color = const Color(0xffc9432f));
        });
      case 'encomenda':
        recorta(() {
          c
            ..drawRect(Offset.zero & z, p..color = mescla(t.cheia, branco, .66))
            ..drawRect(
              Rect.fromCenter(center: z.center(Offset.zero), width: 26, height: z.height),
              Paint()..color = const Color.fromRGBO(255, 250, 236, .45),
            );
        });
      case 'lembrete':
        papelPostit(
          c, z, corPostit(e), //
          e.feito ? 0 : (m.h < 34 ? 9 : (m.h >= 120 && m.w >= 130 ? 18 : 12)),
          12,
          4,
          feito: e.feito,
          sombras: e.feito ? const [] : [(.09 + .04 * s, 4 + 6 * s, 2 + 4 * s)],
        );
      case 'compras':
        papelPostit(c, z, corPostit(e), 0, 5, 0, feito: e.feito, sombras: e.feito ? const [] : [(.09 + .04 * s, 4 + 6 * s, 2 + 4 * s)]);
      default:
        liso(e.feito ? mescla(t.fundo, branco, .6) : t.fundo);
    }
  }
}

