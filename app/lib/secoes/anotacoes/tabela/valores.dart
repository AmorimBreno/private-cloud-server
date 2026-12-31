import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../comum/comum.dart';
import '../../../dados/anotacoes.dart';
import '../../../movimento/pecas/pecas.dart';
import '../../calendario/tipos.dart' show tipoEvento;
import '../icones_notas.dart';
import '../pecas.dart';

const corValor = Color(0xff4b4f5a);

/// As pílulas de um valor de opção ou de tipo de evento.
List<(String nome, Color cor)> pilulasDe(Object? v, Coluna c) => c.tipo == TipoColuna.evento
    ? [if (!vazio(v)) (tipoEvento('$v').nome, corNota(tipoEvento('$v').cor))]
    : [for (final o in opcoesDe(v, c)) (o.nome, corNota(o.cor))];

class Pilulinha extends StatelessWidget {
  const Pilulinha(this.nome, this.cor, {super.key, this.ponto = false, this.altura = 26, this.aoTirar});
  final String nome;
  final Color cor;
  final bool ponto;
  final double altura;
  final VoidCallback? aoTirar;

  @override
  Widget build(BuildContext context) => Container(
    height: altura,
    padding: EdgeInsets.only(left: 10, right: aoTirar == null ? 10 : 5),
    decoration: BoxDecoration(color: mistura(cor, .16, const Color(0xffffffff)), borderRadius: BorderRadius.circular(9)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        if (ponto) Container(width: 7, height: 7, decoration: BoxDecoration(color: cor, shape: BoxShape.circle)),
        Flexible(child: Text(nome, softWrap: false, overflow: TextOverflow.ellipsis, style: figtree(altura < 26 ? 13 : 13.5, peso: 500, altura: 1.2, cor: mistura(cor, .5, Cores.tinta)))),
        if (aoTirar != null) Redondo('Tirar $nome', Icones.fechar, (_) => aoTirar!(), lado: 18, tamanho: 12, traco: 2.6, raio: 6, cor: mistura(cor, .5, Cores.tinta)),
      ],
    ),
  );
}

/// A caixinha das tabelas; o visto se desenha quando liga.
class CaixaValor extends StatefulWidget {
  const CaixaValor(this.on, {super.key, this.lado = 20});
  final bool on;
  final double lado;
  @override
  State<CaixaValor> createState() => _CaixaValorState();
}

class _CaixaValorState extends State<CaixaValor> with SingleTickerProviderStateMixin {
  AnimationController? _a;

  @override
  void didUpdateWidget(CaixaValor old) {
    super.didUpdateWidget(old);
    if (old.on == widget.on || calmo(context)) return;
    (_a ??= AnimationController(vsync: this, duration: const Duration(milliseconds: 220))).forward(from: 0);
  }

  @override
  void dispose() {
    _a?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _Caixa(widget.on, _a), size: Size.square(widget.lado));
}

class _Caixa extends CustomPainter {
  _Caixa(this.on, this.a) : super(repaint: a);
  final bool on;
  final AnimationController? a;
  @override
  void paint(Canvas c, Size s) {
    final k = s.width / 20, p = a?.isAnimating ?? false ? a!.value : 1.0, cheio = on ? 1.0 : 1 - math.min(1, p * 1.7);
    final e = on && p < 1 ? (p < .55 ? .8 + .26 * p / .55 : 1.06 - .06 * (p - .55) / .45) : 1.0;
    c
      ..translate(s.width / 2, s.height / 2)
      ..scale(k * e);
    final r = RRect.fromRectAndRadius(const Rect.fromLTWH(-10, -10, 20, 20), const Radius.circular(7));
    if (cheio < 1) c.drawRRect(r.deflate(.8), Paint()..style = PaintingStyle.stroke..strokeWidth = 1.6..color = const Color(0xff9a9fac));
    if (cheio > 0) c.drawRRect(r, Paint()..color = Cores.tinta.withValues(alpha: cheio.toDouble()));
    if (!on) return;
    final v = ((p - .1) / .7).clamp(0.0, 1.0), k1 = math.min(1.0, v / .34), k2 = ((v - .34) / .66).clamp(0.0, 1.0);
    const o = Offset(-3.6, .3), m = Offset(-.8, 3.1), f = Offset(4.2, -3);
    final d = Path()..moveTo(o.dx, o.dy)..lineTo(o.dx + (m.dx - o.dx) * k1, o.dy + (m.dy - o.dy) * k1);
    if (k2 > 0) d.lineTo(m.dx + (f.dx - m.dx) * k2, m.dy + (f.dy - m.dy) * k2);
    c.drawPath(d, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = const Color(0xffffffff));
  }

  @override
  bool shouldRepaint(_Caixa o) => true;
}

class Estrelas extends StatelessWidget {
  const Estrelas(this.n, {super.key, this.aoTocar, this.tamanho = 17});
  final int n;
  final ValueChanged<int>? aoTocar;
  final double tamanho;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 1,
    children: [
      for (var i = 1; i <= 5; i++)
        if (aoTocar == null)
          Icone(IconesNotas.estrela, tamanho: tamanho, cor: i <= n ? const Color(0xffe3a71f) : const Color(0xffdcdfe6))
        else
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(onTap: () => aoTocar!(i), child: Icone(IconesNotas.estrela, tamanho: tamanho, cor: i <= n ? const Color(0xffe3a71f) : const Color(0xffdcdfe6))),
          ),
    ],
  );
}

/// Um valor como a tabela, o cartão e a página da linha mostram.
class Valor extends StatelessWidget {
  const Valor(this.n, this.c, {super.key, this.pequeno = false, this.foto = const Size(54, 40), this.aoAvaliar, this.vazioDiz});
  final Nota n;
  final Coluna c;

  /// Nos cartões.
  final bool pequeno;
  final Size foto;
  final ValueChanged<int>? aoAvaliar;

  /// O que dizer quando não há valor.
  final String? vazioDiz;

  @override
  Widget build(BuildContext context) {
    final v = valorDe(n, c), fs = pequeno ? 14.0 : 15.0;
    final st = figtree(fs, altura: 1.45, cor: corValor);
    if (c.tipo == TipoColuna.caixa) return CaixaValor(v == true, lado: pequeno ? 17 : 20);
    if (c.tipo == TipoColuna.nota) return Estrelas((v as num?)?.toInt() ?? 0, aoTocar: aoAvaliar, tamanho: pequeno ? 14 : 17);
    if (vazio(v)) {
      if (c.tipo == TipoColuna.nome) return Text('Sem nome', style: figtree(fs, altura: 1.45, cor: const Color(0xff757a87)));
      return vazioDiz == null ? const SizedBox.shrink() : Text(vazioDiz!, style: figtree(fs, altura: 1.45, cor: const Color(0xff757a87)));
    }
    switch (c.tipo) {
      case TipoColuna.selecao || TipoColuna.multi || TipoColuna.status || TipoColuna.evento:
        return Wrap(spacing: 5, runSpacing: 5, children: [for (final (nome, cor) in pilulasDe(v, c)) Pilulinha(nome, cor, ponto: c.tipo == TipoColuna.status, altura: pequeno ? 24 : 26)]);
      case TipoColuna.foto:
        return ClipRRect(borderRadius: BorderRadius.circular(foto.width > 60 ? 12 : 9), child: SizedBox.fromSize(size: foto, child: FotoNota('$v')));
      case TipoColuna.link || TipoColuna.email || TipoColuna.fone:
        return _Link(n, c, st);
      case TipoColuna.nome:
        return Text('$v', style: figtree(fs, altura: 1.45, peso: 500));
      case TipoColuna.numero:
        return Text(valorTexto(v, c), textAlign: TextAlign.right, style: st.copyWith(fontFeatures: const [FontFeature.tabularFigures()]));
      case _:
        return Text(valorTexto(v, c), style: st);
    }
  }
}

class _Link extends StatefulWidget {
  const _Link(this.n, this.c, this.st);
  final Nota n;
  final Coluna c;
  final TextStyle st;
  @override
  State<_Link> createState() => _LinkState();
}

class _LinkState extends State<_Link> {
  bool _sobre = false;
  @override
  Widget build(BuildContext context) {
    final v = '${valorDe(widget.n, widget.c)}', abre = Notas.de(context).apoio.abreLink;
    final para = switch (widget.c.tipo) {
      TipoColuna.link => linkBom(v),
      TipoColuna.email => 'mailto:$v',
      _ => 'tel:${v.replaceAll(RegExp(r'[^\d+]'), '')}',
    };
    final t = Text(
      widget.c.tipo == TipoColuna.link ? linkCurto(v) : v,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: widget.st.copyWith(
        color: _sobre ? const Color(0xff2f62b8) : null,
        decoration: abre == null || para == null ? null : TextDecoration.underline,
        decorationColor: _sobre ? const Color(0xff2f62b8) : tinta(.22),
      ),
    );
    if (abre == null || para == null) return t;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _sobre = true),
      onExit: (_) => setState(() => _sobre = false),
      child: Semantics(link: true, child: GestureDetector(onTap: () => abre(para), child: t)),
    );
  }
}

/// Mede texto pela tabela de larguras das letras: milhares de linhas sem
/// compor nenhuma.
class MedeLetras {
  MedeLetras._(this.peso);
  static final _por = <double, MedeLetras>{};
  static MedeLetras de(double peso) => _por[peso] ??= MedeLetras._(peso);
  final double peso;
  final _w = <int, double>{};

  double _letra(int c) => _w[c] ??= () {
    final t = TextPainter(text: TextSpan(text: String.fromCharCode(c), style: figtree(15, peso: peso)), textDirection: TextDirection.ltr)..layout();
    final w = t.width;
    t.dispose();
    return w;
  }();

  double largura(String t) {
    var w = 0.0;
    for (var i = 0; i < t.length; i++) {
      w += _letra(t.codeUnitAt(i));
    }
    return w;
  }

  /// Quantas linhas [t] ocupa em [livre].
  int linhas(String t, double livre) {
    livre *= .985;
    if (t.length * 7 < livre && t.length * 15 < livre) return t.contains('\n') ? '\n'.allMatches(t).length + 1 : 1;
    var n = 1, x = 0.0, palavra = 0.0;
    for (var i = 0; i < t.length; i++) {
      final c = t.codeUnitAt(i);
      if (c == 10) {
        if (x + palavra > livre && x > 0) n++;
        n++;
        x = palavra = 0;
        continue;
      }
      final w = _letra(c);
      if (c == 32 || c == 45) {
        if (x + palavra + (c == 45 ? w : 0) > livre && x > 0) {
          n++;
          x = 0;
        }
        x += palavra + w;
        palavra = 0;
      } else {
        // A palavra maior que a célula quebra no meio.
        if (palavra + w > livre) {
          if (x > 0) {
            n++;
            x = 0;
          }
          n++;
          palavra = 0;
        }
        palavra += w;
      }
    }
    if (x > 0 && x + palavra > livre) n++;
    return n;
  }
}

/// A altura que a célula de [n] em [c] pede.
double alturaDaCelula(Nota n, Coluna c) {
  final v = c.tipo == TipoColuna.nome ? n.titulo : n.props[c.id];
  if (v == null || v == '') return 54;
  final livre = c.largura - 24;
  switch (c.tipo) {
    case TipoColuna.nome || TipoColuna.texto || TipoColuna.numero || TipoColuna.data:
      final t = c.tipo == TipoColuna.nome || c.tipo == TipoColuna.texto ? '$v' : valorTexto(v, c);
      final k = MedeLetras.de(c.tipo == TipoColuna.nome ? 500 : 400).linhas(t, livre);
      return k > 1 ? math.max(54, (k * 21.75).ceilToDouble() + 19) : 54;
    case TipoColuna.multi:
      var x = 0.0, l = 1;
      for (final o in opcoesDe(v, c)) {
        final w = math.min(livre, MedeLetras.de(500).largura(o.nome) * .9 + 21);
        if (x > 0 && x + w > livre) {
          l++;
          x = 0;
        }
        x += w + 5;
      }
      return math.max(54, l * 31 - 5 + 19);
    case _:
      return 54;
  }
}

/// A barra fina de rolar para o lado; aparece só quando sobra tabela.
class RolaDeLado extends StatefulWidget {
  const RolaDeLado({super.key, required this.x, required this.maximo, required this.child});
  final ValueNotifier<double> x;
  final double Function() maximo;
  final Widget child;
  @override
  State<RolaDeLado> createState() => _RolaDeLadoState();
}

class _RolaDeLadoState extends State<RolaDeLado> {
  void _anda(double d) => widget.x.value = (widget.x.value + d).clamp(0, math.max(0, widget.maximo()));

  @override
  Widget build(BuildContext context) => Listener(
    onPointerSignal: (e) {
      if (e is! PointerScrollEvent || widget.maximo() <= 0) return;
      final d = HardwareKeyboard.instance.isShiftPressed && e.scrollDelta.dx == 0 ? e.scrollDelta.dy : e.scrollDelta.dx;
      if (d.abs() <= e.scrollDelta.dy.abs() && !HardwareKeyboard.instance.isShiftPressed) return;
      GestureBinding.instance.pointerSignalResolver.register(e, (_) => _anda(d));
    },
    child: RawGestureDetector(
      gestures: {
        HorizontalDragGestureRecognizer: GestureRecognizerFactoryWithHandlers<HorizontalDragGestureRecognizer>(
          () => HorizontalDragGestureRecognizer(supportedDevices: const {PointerDeviceKind.touch, PointerDeviceKind.trackpad, PointerDeviceKind.stylus}),
          (g) => g.onUpdate = (d) => _anda(-d.delta.dx),
        ),
      },
      child: widget.child,
    ),
  );
}
