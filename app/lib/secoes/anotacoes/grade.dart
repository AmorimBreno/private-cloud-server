import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../comum/comum.dart';
import '../../dados/anotacoes.dart';
import '../../movimento/pecas/pecas.dart';
import 'cartoes.dart';
import 'icones_notas.dart';
import 'navega.dart';
import 'pecas.dart';
import 'previa.dart';

/// Um item da grade: um título, o bilhete em branco, um caderno ou uma nota.
class _Peca {
  const _Peca(this.tipo, this.id, this.dado);

  /// h título, + bilhete em branco, r rápida, c caderno, n nota, v vazio.
  final String tipo;
  final String id;
  final Object? dado;
}

/// O que a grade pede à página, além dos cartões.
abstract class DonoDaGrade implements DonoDosCartoes {
  TextEditingController get composicao;
  void trocaDivisoria(String? div);
  void novaDivisoria(Pasta p, Rect de);
}

/// O miolo de uma tela das Anotações: a parte que rola.
class Grade extends StatelessWidget {
  const Grade({super.key, required this.dono, required this.onde, required this.busca, required this.rola, this.rolaRapidas, this.chaveFlip, this.lado = 0});
  final DonoDaGrade dono;
  final Onde onde;
  final String busca;
  final ScrollController rola;
  final ScrollController? rolaRapidas;
  final Key? chaveFlip;
  final double lado;

  static List<Nota> resultados(LojaAnotacoes l, String busca) {
    final q = semAcento(busca);
    return [
      for (final n in l.notas)
        if (_procura(l, n).contains(q)) n,
    ];
  }

  static final _textos = Expando<(Object, String)>();
  static String _procura(LojaAnotacoes l, Nota n) {
    if (_textos[n] case (final r, final t)? when r == n.rosto) return t;
    final t = semAcento([
      n.nome,
      for (final p in l.caminho(n.pasta)) p.nome,
      for (final b in n.doc)
        if (b['type'] == 'base') l.tabela('${(b['attrs'] as Map?)?['id']}')?.nome ?? '' else if (b['type'] == 'pdf') '${(b['attrs'] as Map?)?['nome'] ?? ''}' else textoDe(b),
    ].join(' '));
    _textos[n] = (n.rosto, t);
    return t;
  }

  static final _alturas = Expando<(Object, double)>();
  double _alturaRapidas(List<Nota> l, double w) {
    var h = 150.0;
    for (final n in l) {
      var a = _alturas[n];
      if (a == null || a.$1 != n.rosto) {
        a = (n.rosto, FolhaPronta(n.doc, largura: 186, fs: 14.5, linha: 1.5, entre: .25, ate: 126).altura);
        _alturas[n] = a;
      }
      h = math.max(h, 51 + math.min(126, a.$2 + 3.5));
      if (h >= 177) break;
    }
    return h;
  }

  List<_Peca> _pecas() {
    final l = dono.loja, r = <_Peca>[];
    void secao(String? t, String tipo, Iterable<(String, Object)> x, {bool sempre = false}) {
      if (x.isEmpty && !sempre) return;
      if (t != null) r.add(_Peca('h', 'titulo $t', t));
      for (final (id, d) in x) {
        r.add(_Peca(tipo, id, d));
      }
    }

    Iterable<(String, Object)> ns(Iterable<Nota> x) => x.map((n) => (n.id, n));
    Iterable<(String, Object)> ps(Iterable<Pasta> x) => x.map((p) => (p.id, p));
    if (busca.isNotEmpty) {
      final a = resultados(l, busca), q = semAcento(busca), c = l.topo.where((p) => semAcento(p.nome).contains(q));
      secao('Cadernos', 'c', ps(c));
      secao('Notas', 'n', ns(a.where((n) => !n.rapida)));
      secao('Notas rápidas', 'r', ns(a.where((n) => n.rapida)));
      if (r.isEmpty) r.add(const _Peca('v', 'vazio', ('Nada encontrado', 'Tente outra palavra.')));
      return r;
    }
    switch (onde.t) {
      case Parte.casa:
        r
          ..add(const _Peca('h', 'titulo Notas rápidas', 'Notas rápidas'))
          ..add(const _Peca('+', 'nova', null));
        secao(null, 'r', ns(l.rapidas));
        secao('Cadernos', 'c', ps(l.topo));
        final n = l.de(null);
        secao('Notas', 'n', ns(n), sempre: true);
        if (n.isEmpty) r.add(const _Peca('v', 'vazio', ('Nenhuma nota solta', 'Tudo está guardado nos cadernos.')));
      case Parte.rapidas:
        r.add(const _Peca('+', 'nova', null));
        secao(null, 'r', ns(l.rapidas));
      case Parte.pasta:
        final p = l.pasta(onde.id);
        if (p == null) break;
        final fich = p.forma == FormaPasta.fichario;
        final n = onde.div != null ? l.de(onde.div) : fich ? l.tudo(p.id).where((n) => !n.rapida) : l.de(p.id);
        secao(null, 'n', ns(n));
        if (r.isEmpty) r.add(_Peca('v', 'vazio', (fich ? 'Divisória vazia' : 'Caderno vazio', '')));
    }
    return r;
  }

  @override
  Widget build(BuildContext context) {
    final pasta = busca.isEmpty && onde.t == Parte.pasta ? dono.loja.pasta(onde.id) : null;
    final fich = pasta?.forma == FormaPasta.fichario;
    final fundoNota = fich ? const Color(0xfffbfbfd) : const Color(0xffffffff);
    return LayoutBuilder(
      builder: (context, tela) => Flip<_Peca>(
        key: chaveFlip,
        itens: _pecas(),
        versao: (tela.maxWidth, onde, busca.isEmpty),
        id: (p) => p.id,
        sobe: 8,
        cadeia: 0,
        sai: true,
        item: (_, p) => switch (p.tipo) {
          'h' => Align(alignment: Alignment.topLeft, child: Semantics(header: true, child: Text(p.dado! as String, style: figtree(19, peso: 700, altura: 1.2, espaco: -.01)))),
          '+' => Compoe(dono: dono, texto: dono.composicao),
          'r' => CartaoRapida(p.dado! as Nota, dono: dono),
          'c' => CartaoCaderno(p.dado! as Pasta, dono: dono),
          'n' => CartaoNota(p.dado! as Nota, dono: dono, fundo: fundoNota),
          _ => _Vazio(p.dado! as (String, String)),
        },
        monta: (context, filhos) {
          final ps = _pecas();
          final partes = <Widget>[];
          final w = tela.maxWidth, util = w - 56 - (fich ? 52 : 0), margem = fich ? 54.0 : 28.0;
          SliverGridDelegate grade(double minimo, double gx, double gy, double Function(double w) alto) {
            final n = math.max(1, ((util + gx) / (minimo + gx)).floor());
            return SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: n, crossAxisSpacing: gx, mainAxisSpacing: gy, mainAxisExtent: alto((util - gx * (n - 1)) / n) + 1);
          }

          for (var i = 0; i < ps.length;) {
            final t = ps[i].tipo;
            if (t == 'h' || t == 'v') {
              final topo = i == 0 && t == 'h' ? 10.0 : 10.0;
              partes.add(SliverPadding(
                padding: t == 'v' ? EdgeInsets.fromLTRB(24, onde.t == Parte.casa && busca.isEmpty ? 30 : 90, 24, 30) : EdgeInsets.fromLTRB(28, topo, 28, 14),
                sliver: SliverToBoxAdapter(child: filhos[i]),
              ));
              i++;
              continue;
            }
            final junto = t == '+' ? 'r' : t;
            var z = i + 1;
            while (z < ps.length && ps[z].tipo == junto) {
              z++;
            }
            final a = i;
            final rapidas = [for (final p in ps.sublist(i, z)) if (p.dado case final Nota n) n];
            if (junto == 'r' && onde.t == Parte.casa && busca.isEmpty) {
              final h = _alturaRapidas(rapidas, 218);
              partes.add(SliverToBoxAdapter(
                child: SizedBox(
                  height: h + 24 + 22,
                  child: ListView.builder(
                    controller: rolaRapidas,
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(28, 4, 14, 42),
                    clipBehavior: Clip.none,
                    itemExtent: 232,
                    itemCount: z - a,
                    findChildIndexCallback: null,
                    itemBuilder: (_, k) => Padding(padding: const EdgeInsets.only(right: 14), child: filhos[a + k]),
                  ),
                ),
              ));
            } else {
              partes.add(SliverPadding(
                padding: EdgeInsets.fromLTRB(margem, i == 0 ? (fich ? 33 : 10) : 0, margem, junto == 'c' ? 20.5 : 32),
                sliver: SliverGrid.builder(
                  gridDelegate: switch (junto) {
                    'r' => grade(210, 16, 16, (_) => _alturaRapidas(rapidas, 210)),
                    'c' => grade(154, 18, 24, CartaoCaderno.altura),
                    _ => grade(178, 20, 26, CartaoNota.altura),
                  },
                  itemCount: z - a,
                  itemBuilder: (_, k) => filhos[a + k],
                ),
              ));
            }
            i = z;
          }
          final miolo = SliverMainAxisGroup(slivers: partes);
          return CustomScrollView(
            controller: rola,
            slivers: [
              const SliverToBoxAdapter(child: SizedBox(height: 76)),
              if (fich) SliverToBoxAdapter(child: _Divisorias(pasta: pasta!, div: onde.div, dono: dono)),
              if (fich)
                DecoratedSliver(
                  decoration: const _FundoFichario(),
                  sliver: SliverMainAxisGroup(slivers: [miolo, const SliverFillRemaining(hasScrollBody: false, child: SizedBox(height: 60))]),
                )
              else ...[
                miolo,
                const SliverToBoxAdapter(child: SizedBox(height: 60)),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// `.nt-fo`: a folha de vidro atrás das notas do fichário.
class _FundoFichario extends Decoration {
  const _FundoFichario();
  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _PintaFichario();
}

class _PintaFichario extends BoxPainter {
  @override
  void paint(Canvas c, Offset o, ImageConfiguration i) {
    final s = i.size!;
    final r = RRect.fromRectAndCorners(Rect.fromLTWH(o.dx + 28, o.dy, s.width - 56, s.height), topLeft: const Radius.circular(22), topRight: const Radius.circular(22));
    c
      ..drawRRect(r, Paint()..color = const Color(0x6bffffff))
      ..drawRRect(r.inflate(.5), Paint()..style = PaintingStyle.stroke..color = const Color(0xe6ffffff));
  }
}

class _Vazio extends StatelessWidget {
  const _Vazio(this.t);
  final (String, String) t;
  @override
  Widget build(BuildContext context) => Column(
    spacing: 6,
    children: [
      Text(t.$1, style: figtree(17, peso: 700)),
      if (t.$2.isNotEmpty) Text(t.$2, textAlign: TextAlign.center, style: figtree(15, altura: 1.45, cor: Cores.apagado)),
    ],
  );
}

/// As abas coloridas do fichário.
class _Divisorias extends StatelessWidget {
  const _Divisorias({required this.pasta, required this.div, required this.dono});
  final Pasta pasta;
  final String? div;
  final DonoDaGrade dono;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 50,
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 44),
      children: [
        for (final d in <Pasta?>[null, ...dono.loja.divisorias(pasta.id)])
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: AlvoNota(
              key: ValueKey(d?.id),
              navega: dono.navega,
              id: d?.id ?? pasta.id,
              construtor: (_, a) => _Aba(
                nome: d?.nome ?? 'Tudo',
                cor: d?.cor ?? pasta.cor,
                acesa: d?.id == div,
                recebe: a.recebe,
                aoTocar: () => dono.trocaDivisoria(d?.id),
                aoOpcoes: d == null ? null : (r) => dono.opcoesDaPasta(d, r),
              ),
            ),
          ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Dica(
            'Nova divisória',
            child: Redondo('Nova divisória', IconesNotas.mais, (c) => dono.novaDivisoria(pasta, lugarDe(c)), lado: 40, tamanho: 18, traco: 2, cor: Cores.apagado, raio: 14),
          ),
        ),
      ],
    ),
  );
}

class _Aba extends StatelessWidget {
  const _Aba({required this.nome, required this.cor, required this.acesa, required this.recebe, required this.aoTocar, this.aoOpcoes});
  final String nome, cor;
  final bool acesa, recebe;
  final VoidCallback aoTocar;
  final void Function(Rect)? aoOpcoes;

  @override
  Widget build(BuildContext context) {
    final c = corNota(cor), cheia = acesa || recebe;
    return GestureDetector(
      onSecondaryTapUp: aoOpcoes == null ? null : (d) => aoOpcoes!(pontoEm(d.globalPosition)),
      onLongPressStart: aoOpcoes == null ? null : (d) => aoOpcoes!(pontoEm(d.globalPosition)),
      child: Clicavel(
        rotulo: nome,
        raio: 14,
        escala: 1,
        escolhido: acesa,
        aoTocar: aoTocar,
        construtor: (_, q) => Align(
          alignment: Alignment.bottomCenter,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: recebe ? 48 : acesa ? 46 : 40),
            duration: calmo(context) ? Duration.zero : const Duration(milliseconds: 220),
            curve: curvaPadrao,
            builder: (_, h, f) => SizedBox(height: h, child: f),
            child: CustomPaint(
              painter: _FundoAba(c, cheia, q),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Center(widthFactor: 1, child: Text(nome, style: figtree(14, peso: acesa ? 700 : 600, cor: acesa && cor == 'grafite' ? const Color(0xffffffff) : Cores.tinta))),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FundoAba extends CustomPainter {
  _FundoAba(this.cor, this.cheia, this.q) : super(repaint: q.muda);
  final Color cor;
  final bool cheia;
  final Clique q;
  @override
  void paint(Canvas c, Size s) => c.drawRRect(
    RRect.fromRectAndCorners(Offset.zero & s, topLeft: const Radius.circular(14), topRight: const Radius.circular(14)),
    Paint()..color = cheia ? cor : mistura(cor, .34 + .18 * q.sobre, const Color(0xffffffff)),
  );
  @override
  bool shouldRepaint(_FundoAba o) => o.cor != cor || o.cheia != cheia;
}
