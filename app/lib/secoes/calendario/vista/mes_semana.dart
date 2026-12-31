import 'package:flutter/widgets.dart';

import '../../../movimento/mola.dart';

import '../cartoes/base.dart';
import 'cota.dart';
import 'fluxo.dart';
import 'mes_conta.dart';

const passoDaPista = 27.0, altoDaLinha = 24.0;

/// A régua do rolo de semanas: o mês à mostra em número quebrado, e o que sai
/// dele. Avisa quem pinta; quem arruma escuta [altura]; quem monta, [discreto].
class ReguaDoMes extends ChangeNotifier {
  double px = 0, w = 0, alto = 0, h = 0, topo = 34, t = 0, n = 5;
  int cabe = 0;
  final altura = ValueNotifier<double>(0);
  final cabem = ValueNotifier<int>(0);

  /// O mês que está mais à mostra: o resto fica apagado.
  final mes = ValueNotifier<int>(0);

  /// A primeira e a última semana que vale montar: as à mostra e duas de folga.
  final perto = ValueNotifier<(int, int)>((0, 0));

  double y(int w) => (w - t) * h;

  void poe(double x) {
    px = x;
    if (alto <= 0) return;
    final i = x.floor(), f = x - i;
    final (at, an) = medidaDoMes(i);
    final (bt, bn) = medidaDoMes(i + 1);
    n = an + (bn - an) * f;
    t = at + (bt - at) * f;
    h = alto / n;
    topo = (h * .25).clamp(29.0, 36.0);
    cabe = max(1, ((h - topo - 9 + passoDaPista - altoDaLinha) / passoDaPista).floor());
    altura.value = h;
    cabem.value = cabe;
    mes.value = x.round();
    perto.value = (t.floor() - 2, (t + n).ceil() + 1);
    notifyListeners();
  }

  @override
  void dispose() {
    altura.dispose();
    cabem.dispose();
    mes.dispose();
    perto.dispose();
    super.dispose();
  }
}

/// Uma semana do rolo. O cartão só é refeito quando algo dele mudou.
class SemanaDoMes extends StatefulWidget {
  const SemanaDoMes({
    super.key,
    required this.w,
    required this.cena,
    required this.regua,
    required this.itens,
    required this.fios,
    required this.versao,
    this.escolha,
    this.gesto = false,
    this.alvo,
    this.corAlvo,
    this.levado,
    this.novo,
    this.foco,
    this.aberto,
    required this.aoTocarDia,
    required this.aoAbrirDia,
    required this.aoDuploDia,
    required this.pisca,
  });
  final int w;
  final Cenario cena;
  final ReguaDoMes regua;
  final List<NaSemana> itens;
  final List<Fio> fios;
  final Object versao;

  /// Dias escolhidos no vazio.
  final (String, String)? escolha;

  /// Algum gesto em curso, aqui ou noutra semana: o mouse não acende os dias.
  final bool gesto;

  /// O dia em cima do qual está o cartão levado.
  final String? alvo;
  final Color? corAlvo;
  final String? levado, novo;

  /// O dia com o anel do teclado.
  final String? foco;

  /// O dia aberto por cima, que some daqui.
  final String? aberto;
  final ValueChanged<String> aoTocarDia, aoAbrirDia, aoDuploDia;
  final (String, int) pisca;

  @override
  State<SemanaDoMes> createState() => _SemanaDoMesState();
}

class _SemanaDoMesState extends State<SemanaDoMes> with MontaAosPoucos {
  final _guardados = <Object, (Object, Widget)>{};
  int _em = -1;

  /// A mesma peça de antes enquanto [marca] for a mesma: nada nela se refaz.
  Widget _peca(Object id, Object marca, Widget Function() f) {
    final g = _guardados[id];
    if (g != null && g.$1 == marca) return g.$2;
    final w = LayoutId(key: ValueKey(id), id: id, child: f());
    _guardados[id] = (marca, w);
    return w;
  }

  Widget _cartao(NaSemana i, bool longe) {
    final levado = i.e.id == widget.levado, novo = i.e.id == widget.novo;
    return _peca(i.k, (i.e, i.p, levado, novo, longe, widget.versao), () => CartaoVivo(
      cena: widget.cena,
      e: i.e,
      k: i.k,
      pedaco: i.p,
      pulaTab: true,
      vaga: levado,
      novo: novo,
      alfa: longe ? .6 : 1,
    ));
  }

  @override
  void initState() {
    super.initState();
    widget.regua.cabem.addListener(_regua);
    widget.regua.mes.addListener(_regua);
    widget.regua.perto.addListener(_chega);
  }

  @override
  void dispose() {
    widget.regua.cabem.removeListener(_regua);
    widget.regua.mes.removeListener(_regua);
    widget.regua.perto.removeListener(_chega);
    super.dispose();
  }

  /// Quais dias são do mês à mostra: só muda nas semanas da emenda.
  int _doMes(int m) {
    final a = domingoDe(widget.w);
    var r = 0;
    for (var i = 0; i < 7; i++) {
      if (mesNumero(mais(a, i)) == m) r |= 1 << i;
    }
    return r;
  }

  /// Longe da janela do rolo a semana é só um lugar vazio.
  bool _veio = false;
  bool get _perto {
    final (a, z) = widget.regua.perto.value;
    return _veio = _veio || (widget.w >= a && widget.w <= z);
  }

  void _chega() {
    if (!_veio) {
      if (_perto) setState(() {});
      return;
    }
    // quem já passou se desfaz no caminho, e não todas juntas no fim
    final (a, z) = widget.regua.perto.value;
    if (widget.w >= a - 3 && widget.w <= z + 3) return;
    setState(() {
      _veio = false;
      desmonta();
      _guardados.clear();
    });
  }

  (int, int) _visto = (-1, -1);
  void _regua() {
    if ((widget.regua.cabem.value, _doMes(widget.regua.mes.value)) != _visto) setState(() {});
  }

  @override
  Widget build(BuildContext context) => !_perto || !podeMontar ? const SizedBox() : Builder(
    builder: (context) {
      _visto = (widget.regua.cabem.value, _doMes(widget.regua.mes.value));
      final r = widget.regua, a = domingoDe(widget.w), cabe = r.cabe, itens = widget.itens;
      final dias = [for (var i = 0; i < 7; i++) mais(a, i)];
      final longe = [for (final d in dias) mesNumero(d) != r.mes.value];
      final vistos = [
        for (final i in itens)
          if (i.t < cabe && (i.varios || dias[i.a] != widget.aberto)) i,
      ];
      _guardados.removeWhere((k, _) => k is String && !vistos.any((i) => i.k == k));
      final s = widget.escolha;
      final sel = s != null && s.$1.compareTo(dias[6]) <= 0 && s.$2.compareTo(a) >= 0
          ? (max(0, entreDias(a, s.$1)), min(6, entreDias(a, s.$2)), s.$1.compareTo(a) < 0, s.$2.compareTo(dias[6]) > 0)
          : null;
      return CustomMultiChildLayout(
        delegate: _Arruma(r, vistos, widget.fios, sel),
        children: [
          LayoutId(
            id: 'risco',
            child: const IgnorePointer(child: ColoredBox(color: Color.fromRGBO(22, 24, 29, .075))),
          ),
          for (var c = 0; c < 7; c++) _dia(c, dias[c]),
          if (sel != null)
            LayoutId(
              id: 'sel',
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: tonsDaCor('azul').fundo.withValues(alpha: .6),
                    borderRadius: BorderRadius.horizontal(
                      left: Radius.circular(sel.$3 ? 0 : 15),
                      right: Radius.circular(sel.$4 ? 0 : 15),
                    ),
                  ),
                ),
              ),
            ),
          for (var c = 0; c < 7; c++)
            if (dias[c] != widget.aberto) ...[
              if (itens.where((i) => i.t >= cabe && i.a <= c && i.z >= c).toList() case final l when l.isNotEmpty) ...[
                _peca(('pilha', c), (longe[c], widget.versao, cabe), () => _Pilha(l, longe[c])),
                _peca(('mais', c), l.length, () => _mais(dias[c], l.length)),
              ],
              _peca(('n', c), (longe[c], Agora.hoje, widget.pisca.$1 == dias[c] ? widget.pisca.$2 : 0), () => _numero(dias[c], longe[c])),
            ],
          for (final (j, f) in widget.fios.indexed) LayoutId(id: ('fio', j), child: IgnorePointer(child: _FioDaViagem(f))),
          for (final i in vistos)
            _cartao(i, longe.sublist(i.a, i.z + 1).every((x) => x)),
        ],
      );
    },
  );

  Widget _dia(int c, String d) {
    final alvo = widget.alvo == d, foco = widget.foco == d;
    final n = widget.itens.where((i) => i.a <= c && i.z >= c).length;
    final gesto = widget.gesto, aceso = d != widget.aberto && (alvo || foco || (_em == c && !gesto));
    final depressa = _em == c || alvo;
    return _peca(('dia', c), (n, aceso, alvo, foco, depressa, alvo ? widget.corAlvo : null, Agora.hoje), () => Semantics(
      container: true,
      button: true,
      label: '${diasSemana[c]}, ${dataLonga(d)}${n > 0 ? ', $n ${n > 1 ? 'eventos' : 'evento'}' : ''}',
      onTap: () => widget.aoTocarDia(d),
      child: Listener(
        onPointerDown: (e) => widget.cena.desce(e, Alvo.dia(d)),
        child: MouseRegion(
          onEnter: (_) => setState(() => _em = c),
          onExit: (_) => setState(() => _em = _em == c ? -1 : _em),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: () => widget.aoTocarDia(d),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(1, 4, 1, 3),
              child: Anda(
                alvo: aceso ? 1 : 0,
                ms: depressa ? 80 : 220,
                curva: Curves.ease,
                construtor: (_, v) => CustomPaint(
                  painter: Pinta((cv, z) {
                    if (v.value == 0) return;
                    final cor = alvo ? widget.corAlvo!.withValues(alpha: .65) : const Color.fromRGBO(255, 255, 255, .78);
                    final rr = RRect.fromRectAndRadius(Offset.zero & z, const Radius.circular(15));
                    cv.drawRRect(rr, Paint()..color = cor.withValues(alpha: cor.a * v.value));
                    if (foco) {
                      cv.drawRRect(
                        rr.deflate(1),
                        Paint()
                          ..style = PaintingStyle.stroke
                          ..strokeWidth = 2
                          ..color = tintaForte,
                      );
                    }
                  }, (alvo, foco, widget.corAlvo), repaint: v),
                ),
              ),
            ),
          ),
        ),
      ),
    ));
  }

  Widget _numero(String d, bool longe) => Listener(
    onPointerDown: (e) => PonteiroPreso.prende(e.pointer),
    child: ExcludeSemantics(
      child: _ToqueDoNumero(
        aoTocar: () => widget.aoAbrirDia(d),
        aoDuplo: () => widget.aoDuploDia(d),
        child: NumeroDoDia(d, longe: longe, pisca: widget.pisca.$1 == d ? widget.pisca.$2 : 0),
      ),
    ),
  );

  Widget _mais(String d, int n) => Controle(
    rotulo: 'Mais $n ${n > 1 ? 'eventos' : 'evento'}',
    aoTocar: () => widget.aoAbrirDia(d),
    escala: 1,
    construtor: (_, q) => AnimatedBuilder(
      animation: q.muda,
      builder: (_, _) => Container(
        height: 22,
        constraints: const BoxConstraints(minWidth: 26),
        padding: const EdgeInsets.symmetric(horizontal: 7),
        decoration: BoxDecoration(
          color: Color.lerp(const Color.fromRGBO(22, 24, 29, .06), tintaForte, q.sobre),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Txt(
          '+$n',
          12.5,
          linha: 22,
          peso: 600,
          cor: Color.lerp(const Color(0xff41464f), branco, q.sobre),
          iguais: true,
        ),
      ),
    ),
  );
}

/// Um toque abre; dois, em seguida, vão para a vista do dia. O primeiro não
/// espera pelo segundo.
class _ToqueDoNumero extends StatelessWidget {
  const _ToqueDoNumero({required this.aoTocar, required this.aoDuplo, required this.child});
  final VoidCallback aoTocar, aoDuplo;
  final Widget child;
  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () => DuploToque.toca(aoTocar, aoDuplo),
    child: child,
  );
}

/// O segundo clique pode cair no dia que o primeiro abriu.
abstract final class DuploToque {
  static DateTime? _t;
  static void toca(VoidCallback um, VoidCallback dois) {
    final agora = DateTime.now(), t = _t;
    if (t != null && agora.difference(t).inMilliseconds < 420) {
      _t = null;
      dois();
    } else {
      _t = agora;
      um();
    }
  }
}

class NumeroDoDia extends StatefulWidget {
  const NumeroDoDia(this.d, {super.key, this.longe = false, this.pisca = 0});
  final String d;
  final bool longe;
  final int pisca;
  @override
  State<NumeroDoDia> createState() => _NumeroDoDiaState();
}

class _NumeroDoDiaState extends State<NumeroDoDia> {
  Mola? _m;

  @override
  void didUpdateWidget(NumeroDoDia v) {
    super.didUpdateWidget(v);
    if (widget.pisca == v.pisca || widget.pisca == 0 || calmo(context)) return;
    _m?.dispose();
    _m = Mola([1], eps: .0005)..vai([1], v: [3.4], rigidez: const Rigidez(420, 20));
  }

  @override
  void dispose() {
    _m?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.d, m = _m;
    Widget f;
    if (d == Agora.hoje) {
      f = Padding(
        padding: const EdgeInsets.only(left: 1),
        child: Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: const BoxDecoration(shape: BoxShape.circle, color: tintaForte),
          child: _txt('${diaDo(d)}', 15, 700, branco),
        ),
      );
    } else {
      Widget um(bool longe) => Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          _txt('${diaDo(d)}', 15, longe ? 400 : 600, longe ? const Color(0xff717681) : tintaForte),
          if (d.endsWith('-01'))
            _txt(meses[mes(d) - 1].substring(0, 3), 13, longe ? 500 : 600, longe ? const Color(0xff717681) : tintaForte),
        ],
      );
      f = SizedBox(
        height: 28,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7),
          child: Anda(
            alvo: widget.longe ? 1 : 0,
            ms: 280,
            curva: Curves.ease,
            construtor: (_, v) => Stack(
              alignment: Alignment.centerLeft,
              children: [
                FadeTransition(opacity: ReverseAnimation(v), child: um(false)),
                FadeTransition(opacity: v, child: um(true)),
              ],
            ),
          ),
        ),
      );
    }
    return Movido(
      repinta: m,
      transforma: m == null ? null : (s) => matrizCss(sx: m.visto[0], centro: Offset(0, s.height / 2)),
      child: f,
    );
  }

  Widget _txt(String t, double tam, double peso, Color cor) =>
      Txt(t, tam, linha: tam, peso: peso, cor: cor, iguais: true, linhas: 1);
}

/// A beira dos cartões que não couberam.
class _Pilha extends StatelessWidget {
  const _Pilha(this.l, this.longe);
  final List<NaSemana> l;
  final bool longe;
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(
      painter: Pinta((c, z) {
        void uma(double x, double y, double w, double h, double r, String cor) => c.drawPath(
          caixaPath(Rect.fromLTWH(x, y, w, h), bl: r, br: r),
          Paint()..color = tonsDaCor(cor).meio.withValues(alpha: longe ? .6 : 1),
        );
        if (l.length > 1) uma(8, 7, z.width - 16, 3, 5, l[1].e.cor);
        uma(0, 0, z.width, 7, 7, l[0].e.cor);
      }, (l[0].e.cor, l.length > 1 ? l[1].e.cor : '', longe)),
    ),
  );
}

class _FioDaViagem extends StatelessWidget {
  const _FioDaViagem(this.f);
  final Fio f;
  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: Pinta((c, z) {
      final cor = tonsDaCor(f.cor).cheia;
      for (var x = 4.0; x < z.width; x += 8) {
        final a = min(f.vem ? x / 44 : 1.0, f.vai ? (z.width - x) / 44 : 1.0).clamp(0.0, 1.0);
        c.drawCircle(Offset(x, 1.5), 1.4, Paint()..color = cor.withValues(alpha: .55 * a));
      }
    }, f),
  );
}

/// Põe tudo no lugar pela [ReguaDoMes]. Com a altura da linha mudando no
/// caminho entre dois meses, só as posições mudam.
class _Arruma extends MultiChildLayoutDelegate {
  _Arruma(this.r, this.itens, this.fios, this.sel) : super(relayout: r.altura);
  final ReguaDoMes r;
  final List<NaSemana> itens;
  final List<Fio> fios;
  final (int, int, bool, bool)? sel;

  @override
  void performLayout(Size size) {
    final u = size.width / 7, h = r.h, topo = r.topo;
    void em(Object id, Rect q) {
      if (!hasChild(id)) return;
      layoutChild(id, BoxConstraints.tight(Size(max(0, q.width), max(0, q.height))));
      positionChild(id, q.topLeft);
    }

    em('risco', Rect.fromLTWH(4, 0, size.width - 8, 1));
    for (var c = 0; c < 7; c++) {
      em(('dia', c), Rect.fromLTWH(c * u, 0, u, h));
      em(('pilha', c), Rect.fromLTWH(c * u + 12, topo + r.cabe * passoDaPista - 6, u - 24, 7));
      if (hasChild(('n', c))) {
        layoutChild(('n', c), BoxConstraints(maxWidth: u));
        positionChild(('n', c), Offset(c * u + 4, topo / 2 - 12));
      }
      if (hasChild(('mais', c))) {
        final z = layoutChild(('mais', c), const BoxConstraints());
        positionChild(('mais', c), Offset((c + 1) * u - 5 - z.width, topo / 2 - 9));
      }
    }
    if (sel case (final a, final b, final vem, final vai)) {
      em('sel', Rect.fromLTRB(a * u + (vem ? 0 : 1), 4, (b + 1) * u - (vai ? 0 : 1), h - 3));
    }
    for (final (j, f) in fios.indexed) {
      em(
        ('fio', j),
        Rect.fromLTRB(
          f.a * u - (f.a > 0 ? 4 : 0),
          topo + f.t * passoDaPista + 10.5,
          (f.z + 1) * u + (f.z < 6 ? 4 : 0),
          topo + f.t * passoDaPista + 13.5,
        ),
      );
    }
    for (final i in itens) {
      final e = i.p.continuaEsq ? 0.0 : 4.0, d = i.p.continuaDir ? 0.0 : 4.0;
      em(i.k, Rect.fromLTRB(i.a * u + e, topo + i.t * passoDaPista, (i.z + 1) * u - d, topo + i.t * passoDaPista + altoDaLinha));
    }
  }

  @override
  bool shouldRelayout(_Arruma o) => o.r != r || o.itens != itens || o.fios != fios || o.sel != sel;
}
