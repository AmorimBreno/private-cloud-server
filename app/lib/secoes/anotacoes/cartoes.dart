import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../comum/comum.dart';
import '../../dados/anotacoes.dart';
import '../../movimento/pecas/pecas.dart';
import '../calendario/tipos.dart' show coresPostit;
import 'abertura.dart';
import 'caderno.dart';
import 'icones_notas.dart';
import 'navega.dart';
import 'pecas.dart';
import 'previa.dart';

const _pula = Cubic(.25, 1.2, .4, 1);
String quantas(int n) => n == 0 ? 'Vazio' : n == 1 ? '1 nota' : '$n notas';
Color corPostit(String? k) => coresPostit[k] ?? const Color(0xffffffff);

/// O que os cartões pedem à página.
abstract class DonoDosCartoes {
  LojaAnotacoes get loja;
  NavegaNotas get navega;
  void abreCartao(Nota n, BuildContext folha);
  void opcoesDaNota(Nota n, Rect de, BuildContext folha);
  void opcoesDaPasta(Pasta p, Rect de);
  void abrePasta(Pasta p);
  void pegaNota(PointerDownEvent e, Nota n, BuildContext folha);

  /// Nota que está na mão agora (o cartão dela fica apagado).
  ValueNotifier<String?> get naMao;

  /// Onde cada folha está na tela, para as animações que saem dela.
  Map<String, BuildContext> get folhas;
  void criaRapida(String texto, Rect de);
}



/// Nome, linha de baixo e o "mais opções" que aparece com o mouse.
class _Moldura extends StatefulWidget {
  const _Moldura({required this.nome, required this.rotuloAbrir, required this.rotuloOpcoes, required this.sub, required this.aoAbrir, required this.aoOpcoes, required this.corpo, this.direita = 8, this.topo = 8, this.id, this.dono, this.aoPegar, this.cena});
  final CenaCaderno? cena;
  final String nome, rotuloAbrir, rotuloOpcoes;
  final Widget sub;
  final VoidCallback aoAbrir;
  final void Function(Rect de) aoOpcoes;
  final Widget Function(BuildContext, TransicoesCss sobre) corpo;
  final double? direita;
  final double topo;
  final String? id;
  final DonoDosCartoes? dono;
  final void Function(PointerDownEvent e)? aoPegar;
  @override
  State<_Moldura> createState() => _MolduraState();
}

class _MolduraState extends State<_Moldura> with SingleTickerProviderStateMixin {
  late final _t = TransicoesCss(this, [Transicao(duracao: 300, curva: _pula), Transicao(duracao: 150)]);
  bool _sobre = false, _foco = false;

  void _vai() {
    final seco = calmo(context);
    _t
      ..vai(0, _sobre ? 1 : 0, seco: seco)
      ..vai(1, _sobre || _foco ? 1 : 0, seco: seco);
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    Widget f = MouseRegion(
      onEnter: (_) {
        _sobre = true;
        _vai();
      },
      onExit: (_) {
        _sobre = false;
        _vai();
      },
      child: Listener(
        onPointerDown: (e) => e.kind == PointerDeviceKind.mouse && e.buttons == kPrimaryButton ? w.aoPegar?.call(e) : null,
        child: GestureDetector(
          onSecondaryTapUp: (d) => w.aoOpcoes(pontoEm(d.globalPosition)),
          onLongPressStart: (d) => w.aoOpcoes(pontoEm(d.globalPosition)),
          excludeFromSemantics: true,
          child: Stack(
            children: [
              Positioned.fill(
                child: Clicavel(
                  rotulo: w.rotuloAbrir,
                  raio: 14,
                  escala: 1,
                  aoTocar: w.aoAbrir,
                  construtor: (c, _) => Column(
                    children: [
                      w.corpo(c, _t),
                      const SizedBox(height: 11),
                      Movido(
                        repinta: w.cena,
                        opacidade: w.cena == null ? null : () => w.cena!.legenda(w.id!),
                        child: Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              child: Text(w.nome, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: figtree(14.5, peso: 700, altura: 1.3)),
                            ),
                            DefaultTextStyle(style: figtree(12.5, cor: Cores.apagado, altura: 1.44), child: w.sub),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                right: w.direita,
                top: w.topo,
                child: Movido(
                  repinta: _t,
                  opacidade: () => MediaQuery.of(context).navigationMode == NavigationMode.directional ? 1 : _t[1],
                  child: Focus(
                    skipTraversal: true,
                    canRequestFocus: false,
                    onFocusChange: (v) {
                      _foco = v;
                      _vai();
                    },
                    child: Redondo(w.rotuloOpcoes, IconesNotas.mais3, (c) => w.aoOpcoes(lugarDe(c)), lado: 32, tamanho: 18, fundo: const Color(0xf0ffffff), sobre: const Color(0xffffffff), sombras: const [BoxShadow(color: Color(0x2e141828), offset: Offset(0, 2), blurRadius: 8)]),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (w.dono != null) f = _NaMao(w.dono!, w.id!, f);
    return f;
  }
}

class _NaMao extends StatelessWidget {
  const _NaMao(this.dono, this.id, this.child);
  final DonoDosCartoes dono;
  final String id;
  final Widget child;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: dono.naMao,
    child: child,
    builder: (_, v, f) => Opacity(opacity: v == id ? .28 : 1, child: f),
  );
}

/// A folha que sai do caderno ou volta para ele durante a cena.
class _NaCena extends StatelessWidget {
  const _NaCena(this.cena, this.id, this.child);
  final CenaCaderno? cena;
  final String id;
  final Widget child;
  @override
  Widget build(BuildContext context) => Movido(
    repinta: cena,
    opacidade: cena == null ? null : () => cena!.opacidadeFolha(id),
    transforma: cena == null ? null : (s) => cena!.folha(id, s),
    child: child,
  );
}

/// A folha branca de uma nota (`.nt-fl`): capa, página de PDF ou prévia.
class FolhaNota extends StatelessWidget {
  const FolhaNota(this.n, {super.key, required this.loja, this.fundo = const Color(0xffffffff)});
  final Nota n;
  final LojaAnotacoes loja;
  final Color fundo;

  /// As páginas do PDF que abre a nota.
  List get _paginas => switch (n.doc.firstOrNull) {
    {'type': 'pdf', 'attrs': {'paginas': final List l}} => l,
    _ => const [],
  };

  Widget _pdf(List p) => Stack(
    children: [
      Positioned.fill(child: FotoNota('${p.first}', alinha: Alignment.topLeft)),
      if (p.length > 1)
        Positioned(
          right: 9,
          bottom: 9,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(color: const Color(0xa810121a), borderRadius: BorderRadius.circular(99)),
            child: Text('${p.length} páginas', style: figtree(11.5, peso: 600, cor: const Color(0xffffffff))),
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(14),
    child: ColoredBox(
      color: fundo,
      child: n.capa != null
          ? FotoNota(n.capa!)
          : _paginas.isNotEmpty
          ? _pdf(_paginas)
          : LayoutBuilder(
              builder: (_, l) => Stack(
                children: [
                  Padding(
                    padding: EdgeInsets.all(l.maxWidth * .095),
                    child: Previa(n, loja: loja, letra: (w) => w / .81 * .05, maximo: l.maxHeight - l.maxWidth * .095),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: l.maxHeight * .24,
                    child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [fundo.withValues(alpha: 0), fundo]))),
                  ),
                ],
              ),
            ),
    ),
  );
}

class CartaoNota extends StatelessWidget {
  CartaoNota(this.n, {required this.dono, this.fundo = const Color(0xffffffff)}) : super(key: ValueKey(n.id));
  final Nota n;
  final DonoDosCartoes dono;
  final Color fundo;

  static double altura(double w) => w * 1.12 + 48;

  @override
  Widget build(BuildContext context) {
    late BuildContext folha;
    final f = Builder(
      builder: (c) {
        folha = dono.folhas[n.id] = c;
        return FolhaNota(n, loja: dono.loja, fundo: fundo);
      },
    );
    final cena = DentroDaCena.de(context);
    return _Moldura(
      cena: cena,
      nome: n.nome,
      rotuloAbrir: n.nome,
      rotuloOpcoes: 'Opções da nota',
      sub: Text(modTexto(n.mod)),
      id: n.id,
      dono: dono,
      aoAbrir: () => dono.abreCartao(n, folha),
      aoOpcoes: (r) => dono.opcoesDaNota(n, r, folha),
      aoPegar: (e) => dono.pegaNota(e, n, folha),
      corpo: (_, t) => AspectRatio(
        aspectRatio: 1 / 1.12,
        child: _NaCena(cena, n.id, Movido(
          repinta: t,
          transforma: (_) => t[0] == 0 ? null : Matrix4.translationValues(0, -4 * t[0], 0),
          child: CustomPaint(painter: SombraFolha(t, 14, const (.055, 2, 7, .09), const (.05, 14, 28, .16)), child: f),
        )),
      ),
    );
  }
}

/// Sombra que passa de parada para levantada.
class SombraFolha extends CustomPainter {
  SombraFolha(this.t, this.raio, this.a, this.b) : super(repaint: t);
  final TransicoesCss t;
  final double raio;

  /// Contorno, deslocamento, desfoque e força.
  final (double, double, double, double) a, b;
  @override
  void paint(Canvas c, Size s) {
    final k = t[0].clamp(0.0, 1.0);
    double m(double x, double y) => x + (y - x) * k;
    final r = RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(raio));
    pintaSombraFora(c, r, [
      BoxShadow(color: Color.fromRGBO(22, 24, 40, m(a.$1, b.$1)), spreadRadius: 1),
      BoxShadow(color: Color.fromRGBO(30, 34, 60, m(a.$4, b.$4)), offset: Offset(0, m(a.$2, b.$2)), blurRadius: m(a.$3, b.$3)),
    ]);
  }

  @override
  bool shouldRepaint(SombraFolha o) => false;
}

class CartaoCaderno extends StatelessWidget {
  CartaoCaderno(this.p, {required this.dono}) : super(key: ValueKey(p.id));
  final Pasta p;
  final DonoDosCartoes dono;

  static double altura(double w) => ((w < 166 ? w : 166) - 12) / .76 + 48;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, l) {
      final o = l.maxWidth < 166 ? l.maxWidth : 166.0, w = o - 12;
      final n = dono.loja.tudo(p.id).length, dv = dono.loja.divisorias(p.id).length;
      return AlvoNota(
        navega: dono.navega,
        id: p.id,
        caderno: true,
        construtor: (_, a) => _Moldura(
          nome: p.nome,
          rotuloAbrir: 'Abrir ${p.nome}',
          rotuloOpcoes: 'Opções do caderno',
          sub: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Rola(quantas(n), estilo: figtree(12.5, cor: Cores.apagado, altura: 1.44)),
              if (dv > 0) Text(', $dv ${dv == 1 ? 'divisória' : 'divisórias'}'),
            ],
          ),
          direita: l.maxWidth / 2 - 74,
          topo: 10,
          aoAbrir: () => dono.abrePasta(p),
          aoOpcoes: (r) => dono.opcoesDaPasta(p, r),
          corpo: (_, t) => SizedBox(
            width: o,
            height: w / .76,
            child: Padding(
              padding: const EdgeInsets.only(left: 4, right: 8),
              child: CadernoVivo(p, alvo: a, dono: dono, w: w, sobre: t),
            ),
          ),
        ),
      );
    },
  );
}

/// O caderno da grade: a capa levanta com o mouse, escancara quando uma nota
/// chega perto e fecha por cima dela.
class CadernoVivo extends StatefulWidget {
  const CadernoVivo(this.p, {super.key, required this.alvo, required this.dono, required this.w, required this.sobre});
  final Pasta p;
  final AlvoNotaState alvo;
  final DonoDosCartoes dono;
  final double w;
  final TransicoesCss sobre;
  @override
  State<CadernoVivo> createState() => CadernoVivoState();
}

class CadernoVivoState extends State<CadernoVivo> with TickerProviderStateMixin {
  late final _capa = AnimationController.unbounded(vsync: this, value: 0);
  late final _corpo = TransicoesCss(this, [Transicao(duracao: 400, curva: _pula), Transicao(duracao: 400, curva: _pula, valor: 1)]);
  late final _fecha = AnimationController(vsync: this, duration: const Duration(milliseconds: 560));
  bool _dentro = false;

  @override
  void initState() {
    super.initState();
    widget.sobre.addListener(_mexe);
  }

  @override
  void didUpdateWidget(CadernoVivo old) {
    super.didUpdateWidget(old);
    if (old.sobre != widget.sobre) {
      old.sobre.removeListener(_mexe);
      widget.sobre.addListener(_mexe);
    }
    _mexe();
  }

  double _alvo = 0;
  void _mexe() {
    if (!mounted || _dentro) return;
    final recebe = widget.alvo.recebe, naMao = widget.dono.naMao.value != null;
    final sobre = widget.sobre[1] > .5 && !naMao, seco = calmo(context);
    final a = recebe ? -62.0 : sobre ? -24.0 : 0.0;
    if (a != _alvo) {
      _alvo = a;
      seco ? _capa.value = a : _capa.animateTo(a, duration: Duration(milliseconds: naMao ? 360 : 500), curve: const Cubic(.25, 1, .4, 1));
    }
    _corpo
      ..vai(0, recebe ? -6 : sobre ? -4 : 0, seco: seco)
      ..vai(1, recebe ? 1.05 : 1, seco: seco);
  }

  static final _angulo = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: -62.0, end: -74.0).chain(CurveTween(curve: const Cubic(.3, 0, .5, 1))), weight: 20),
    TweenSequenceItem(tween: Tween(begin: -74.0, end: 0.0).chain(CurveTween(curve: const Cubic(.6, 0, .75, .5))), weight: 46),
    TweenSequenceItem(tween: Tween(begin: 0.0, end: -9.0).chain(CurveTween(curve: Curves.easeOut)), weight: 14),
    TweenSequenceItem(tween: Tween(begin: -9.0, end: 0.0).chain(CurveTween(curve: Curves.easeIn)), weight: 20),
  ]);

  /// (desce, larga, alta) do peso que assenta.
  static final _peso = [
    for (final q in const [
      [(-6.0, 0.0), (-9.0, .3), (3.0, .7), (-1.0, .86), (0.0, 1.0)],
      [(1.05, 0.0), (1.055, .3), (1.022, .7), (.997, .86), (1.0, 1.0)],
      [(1.05, 0.0), (1.055, .3), (.974, .7), (1.005, .86), (1.0, 1.0)],
    ])
      TweenSequence<double>([
        for (var i = 1; i < q.length; i++)
          TweenSequenceItem(tween: Tween(begin: q[i - 1].$1, end: q[i].$1).chain(CurveTween(curve: Curves.easeInOut)), weight: (q[i].$2 - q[i - 1].$2) * 100),
      ]),
  ];

  /// A capa fecha por cima da folha que acabou de entrar.
  Future<void> fecha() async {
    _dentro = true;
    _capa.stop();
    _corpo
      ..vai(0, 0, seco: true)
      ..vai(1, 1, seco: true);
    void anda() => _capa.value = _angulo.transform(_fecha.value);
    _fecha.addListener(anda);
    await _fecha.forward(from: 0).orCancel.catchError((_) {});
    _fecha.removeListener(anda);
    if (!mounted) return;
    _fecha.value = 0;
    _alvo = _capa.value = 0;
    _dentro = false;
  }

  @override
  void dispose() {
    widget.sobre.removeListener(_mexe);
    _capa.dispose();
    _corpo.dispose();
    _fecha.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Movido(
    key: widget.alvo.cadernoAqui,
    repinta: Listenable.merge([_corpo, _fecha]),
    transforma: (s) {
      final q = _fecha.value;
      if (q > 0) return matrizCss(dy: _peso[0].transform(q), sx: _peso[1].transform(q), sy: _peso[2].transform(q), centro: s.center(Offset.zero));
      return _corpo[0] == 0 && _corpo[1] == 1 ? null : matrizCss(dy: _corpo[0], sx: _corpo[1], centro: s.center(Offset.zero));
    },
    child: Caderno.de(widget.p, widget.dono.loja, w: widget.w, angulo: _capa, centro: Offset(widget.w / 2 + 2, widget.w / .76 / 2), dentro: widget.alvo.folha),
  );
}

/// O bilhete da nota rápida.
class CartaoRapida extends StatefulWidget {
  CartaoRapida(this.n, {required this.dono}) : super(key: ValueKey(n.id));
  final Nota n;
  final DonoDosCartoes dono;

  static const sombraA = (.05, 2.0, 7.0, .08), sombraB = (.05, 12.0, 24.0, .14);

  @override
  State<CartaoRapida> createState() => _CartaoRapidaState();
}

class _CartaoRapidaState extends State<CartaoRapida> with SingleTickerProviderStateMixin {
  late final _t = TransicoesCss(this, [Transicao(duracao: 300, curva: _pula)]);
  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.n, d = widget.dono;
    void sobre(double v) => _t.vai(0, v, seco: calmo(context));
    d.folhas[n.id] = context;
    return _NaMao(
      d,
      n.id,
      MouseRegion(
        onEnter: (_) => sobre(1),
        onExit: (_) => sobre(0),
        child: Listener(
          onPointerDown: (e) => e.kind == PointerDeviceKind.mouse && e.buttons == kPrimaryButton ? d.pegaNota(e, n, context) : null,
          child: GestureDetector(
            excludeFromSemantics: true,
            onSecondaryTapUp: (e) => d.opcoesDaNota(n, pontoEm(e.globalPosition), context),
            onLongPressStart: (e) => d.opcoesDaNota(n, pontoEm(e.globalPosition), context),
            child: Clicavel(
              rotulo: 'Nota rápida: ${n.nome}',
              raio: 18,
              escala: 1,
              aoTocar: () => d.abreCartao(n, context),
              construtor: (_, _) => Movido(
                repinta: _t,
                transforma: (_) => _t[0] == 0 ? null : Matrix4.translationValues(0, -3 * _t[0], 0),
                child: CustomPaint(painter: SombraFolha(_t, 18, CartaoRapida.sombraA, CartaoRapida.sombraB), child: BilheteRapido(n, loja: d.loja)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// O papel colorido com o texto, sem sombra nem gesto.
class BilheteRapido extends StatelessWidget {
  const BilheteRapido(this.n, {super.key, required this.loja});
  final Nota n;
  final LojaAnotacoes loja;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: corPostit(n.cor), borderRadius: BorderRadius.circular(18)),
    child: Stack(
      children: [
        Positioned(left: 16, right: 16, top: 15, child: PreviaRapida(n, loja: loja)),
        Positioned(left: 16, bottom: 11, child: Text(modTexto(n.mod), style: figtree(12, cor: tinta(.68)))),
      ],
    ),
  );
}

class PreviaRapida extends StatelessWidget {
  const PreviaRapida(this.n, {super.key, required this.loja});
  final Nota n;
  final LojaAnotacoes loja;
  @override
  Widget build(BuildContext context) => Previa(n, loja: loja, letra: (_) => 14.5, linha: 1.5, entre: .25, cor: const Color(0xff33363f), maximo: 126, apaga: 18);
}

/// O bilhete em branco: escrever e Enter já guarda.
class Compoe extends StatefulWidget {
  const Compoe({super.key, required this.dono, required this.texto});
  final DonoDosCartoes dono;

  /// Vive na página: rolar ou trocar de tela não perde o que se escreveu.
  final TextEditingController texto;
  @override
  State<Compoe> createState() => _CompoeState();
}

class _CompoeState extends State<Compoe> {
  late final _f = FocusNode(onKeyEvent: _tecla)..addListener(() => setState(() {}));

  KeyEventResult _tecla(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.escape) {
      _f.unfocus();
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.enter && !HardwareKeyboard.instance.isShiftPressed && !widget.texto.value.composing.isValid) {
      _ok();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _ok() {
    final t = widget.texto.text.trim();
    if (t.isEmpty) return;
    widget.texto.clear();
    widget.dono.criaRapida(t, lugarDe(context));
  }

  @override
  void dispose() {
    _f.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.texto,
    builder: (_, _) {
      final tem = widget.texto.text.trim().isNotEmpty, foco = _f.hasFocus;
      return CustomPaint(
        painter: FundoToque(null, cor: foco ? const Color(0xffffffff) : const Color(0x80ffffff), sobre: const Color(0xffffffff), raio: 18, anel: foco ? (2, Cores.tinta) : (1.5, tinta(.13))),
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 15, 16, 0),
                child: Semantics(
                  label: 'Nova nota rápida',
                  child: CampoLivre(controle: widget.texto, foco: _f, dica: 'Anote algo rápido…', estilo: figtree(14.5, peso: 500, altura: 1.4)),
                ),
              ),
            ),
            Container(
              height: 44,
              padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
              alignment: Alignment.centerRight,
              child: Opacity(
                opacity: tem ? 1 : .32,
                child: Redondo('Salvar nota rápida', Icones.certo, tem ? (_) => _ok() : null, tamanho: 18, traco: 2.2, cor: tem ? const Color(0xffffffff) : Cores.tinta, fundo: tem ? Cores.tinta : null, sobre: tem ? Cores.tinta : null),
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// Texto de várias linhas sem moldura nenhuma, com seleção pelo mouse.
class CampoLivre extends StatefulWidget {
  const CampoLivre({super.key, required this.controle, required this.foco, required this.estilo, this.dica, this.corDica = Cores.apagado, this.linhas, this.aoMudar, this.alinha = TextAlign.start, this.numero = false, this.maiusculas = TextCapitalization.sentences});
  final TextEditingController controle;
  final FocusNode foco;
  final TextStyle estilo;
  final String? dica;
  final Color corDica;

  /// Nulo: quantas precisar.
  final int? linhas;
  final ValueChanged<String>? aoMudar;
  final TextAlign alinha;
  final bool numero;
  final TextCapitalization maiusculas;
  @override
  State<CampoLivre> createState() => _CampoLivreState();
}

class _CampoLivreState extends State<CampoLivre> implements TextSelectionGestureDetectorBuilderDelegate {
  @override
  final editableTextKey = GlobalKey<EditableTextState>();
  @override
  bool get forcePressEnabled => false;
  @override
  bool get selectionEnabled => true;
  late final _gestos = TextSelectionGestureDetectorBuilder(delegate: this);

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.text,
    child: _gestos.buildGestureDetector(
      behavior: HitTestBehavior.translucent,
      child: Stack(
        children: [
          if (widget.dica != null)
            ValueListenableBuilder(
              valueListenable: widget.controle,
              builder: (_, v, _) => v.text.isNotEmpty ? const SizedBox.shrink() : ExcludeSemantics(child: Text(widget.dica!, textAlign: widget.alinha, maxLines: widget.linhas, style: widget.estilo.copyWith(color: widget.corDica))),
            ),
          EditableText(
            key: editableTextKey,
            controller: widget.controle,
            focusNode: widget.foco,
            style: widget.estilo,
            textAlign: widget.alinha,
            maxLines: widget.linhas,
            keyboardType: widget.numero ? const TextInputType.numberWithOptions(decimal: true) : widget.linhas == 1 ? TextInputType.text : TextInputType.multiline,
            textCapitalization: widget.maiusculas,
            cursorColor: Cores.tinta,
            cursorWidth: 1.5,
            backgroundCursorColor: Cores.icone2,
            selectionColor: const Color(0x404f86de),
            selectionControls: emptyTextSelectionControls,
            rendererIgnoresPointer: true,
            onChanged: widget.aoMudar,
          ),
        ],
      ),
    ),
  );
}
