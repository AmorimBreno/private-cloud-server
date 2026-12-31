import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../comum/comum.dart';
import '../../dados/anotacoes.dart';
import '../../movimento/pecas/pecas.dart';
import '../../movimento/transicao.dart';
import '../calendario/tipos.dart' show coresNota, nomesCor;

const azulNota = Color(0xff4f86de);
const cinzaNota = Color(0xff6a6f7b);

Color tinta(double a) => Color.fromRGBO(22, 24, 29, a);

/// `color-mix(in srgb, c p%, base)`.
Color mistura(Color c, double p, Color base) => Color.lerp(base, c, p)!;
Color corNota(String? k) => coresNota[k] ?? coresNota['azul']!;

typedef PdfDaNota = ({String nome, List<String> paginas, List<double> proporcoes});

/// O que as Anotações pedem ao resto do app. O que faltar some da tela.
class ApoioNotas {
  const ApoioNotas({this.escolheImagem, this.escolhePdf, this.abreLink, this.imagem, this.fotos});

  /// Abre o seletor de imagem do sistema e devolve a referência a guardar.
  final Future<String?> Function()? escolheImagem;

  /// Escolhe um PDF e devolve o nome e cada página como imagem guardada, com a
  /// altura dividida pela largura.
  final Future<PdfDaNota?> Function()? escolhePdf;

  /// Abre um endereço (`https:`, `mailto:`, `tel:`) fora do app.
  final void Function(String endereco)? abreLink;

  /// Traduz uma referência guardada em imagem. Nulo: tenta sozinho.
  final ImageProvider? Function(String ref)? imagem;

  /// Fotos do drive que podem virar capa.
  final Future<List<String>> Function()? fotos;
}

/// A loja e o apoio, para todo mundo dentro da página.
class Notas extends InheritedWidget {
  const Notas({super.key, required this.loja, this.apoio = const ApoioNotas(), required this.avisa, this.cobre, required super.child});
  final LojaAnotacoes loja;
  final ApoioNotas apoio;

  /// Põe uma tela por cima da seção inteira (quadro, PDF). Ela recebe como
  /// se fechar.
  final void Function(Widget Function(BuildContext c, VoidCallback fecha) tela)? cobre;

  /// Mostra um recado curto embaixo; com `desfaz`, dá para voltar atrás.
  final void Function(String texto, [VoidCallback? desfaz]) avisa;

  static Notas de(BuildContext c) => c.getInheritedWidgetOfExactType<Notas>()!;
  Notas com(Widget child) => Notas(loja: loja, apoio: apoio, avisa: avisa, cobre: cobre, child: child);

  @override
  bool updateShouldNotify(Notas old) => false;
}

/// Uma foto guardada por referência, cortada para encher o lugar.
class FotoNota extends StatelessWidget {
  const FotoNota(this.ref, {super.key, this.inteira = false, this.alinha = Alignment.center});
  final String ref;

  /// Mostra na proporção da foto, na largura que tiver.
  final bool inteira;
  final Alignment alinha;

  static double? matiz(String ref) => ref.startsWith('exemplo:') ? double.tryParse(ref.substring(8)) : null;

  static ImageProvider? provedor(BuildContext c, String ref) {
    final p = Notas.de(c).apoio.imagem?.call(ref);
    if (p != null) return p;
    if (ref.startsWith('arquivo:')) return FileImage(File(ref.substring(8)));
    return ref.startsWith('http') ? NetworkImage(ref) : null;
  }

  @override
  Widget build(BuildContext context) {
    if (matiz(ref) case final h?) {
      final w = CustomPaint(painter: _Exemplo(h, alinha), child: const SizedBox.expand());
      return inteira ? AspectRatio(aspectRatio: 1.5, child: w) : w;
    }
    final p = provedor(context, ref);
    const vazia = ColoredBox(color: Color(0xffe9ebf0), child: SizedBox.expand());
    if (p == null) return inteira ? const AspectRatio(aspectRatio: 1.5, child: vazia) : vazia;
    return LayoutBuilder(
      builder: (c, l) {
        final w = l.maxWidth.isFinite ? (l.maxWidth * MediaQuery.devicePixelRatioOf(c)).ceil() : null;
        return Image(
          image: ResizeImage.resizeIfNeeded(w == null || w == 0 ? null : (inteira ? w : (w * 1.4).ceil()), null, p),
          fit: inteira ? BoxFit.fitWidth : BoxFit.cover,
          width: double.infinity,
          height: inteira ? null : double.infinity,
          alignment: alinha,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => inteira ? const AspectRatio(aspectRatio: 1.5, child: vazia) : vazia,
        );
      },
    );
  }
}

class _Exemplo extends CustomPainter {
  const _Exemplo(this.h, this.alinha);
  final double h;
  final Alignment alinha;
  @override
  void paint(Canvas c, Size s) {
    final k = math.max(s.width / 1200, s.height / 800);
    c
      ..save()
      ..clipRect(Offset.zero & s)
      ..translate((s.width - 1200 * k) * (alinha.x + 1) / 2, (s.height - 800 * k) * (alinha.y + 1) / 2)
      ..scale(k)
      ..drawRect(const Rect.fromLTWH(0, 0, 1200, 800), Paint()..color = HSLColor.fromAHSL(1, h, .45, .5).toColor())
      ..drawCircle(const Offset(860, 260), 110, Paint()..color = const Color(0xb3ffffff))
      ..restore();
  }

  @override
  bool shouldRepaint(_Exemplo o) => o.h != h;
}

// ---- botões

/// O fundo de tudo que se toca aqui: uma cor parada, outra com o mouse.
class FundoToque extends CustomPainter {
  FundoToque(this.c, {this.cor = const Color(0x0016181d), required this.sobre, this.raio = 999, this.sombras, this.anel})
    : super(repaint: c?.muda);
  final Clique? c;
  final Color cor, sobre;
  final double raio;
  final List<BoxShadow>? sombras;

  /// Contorno por dentro: largura e cor.
  final (double, Color)? anel;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(raio)).scaleRadii();
    if (sombras != null) pintaSombraFora(canvas, r, sombras!);
    final x = Color.lerp(cor, sobre, c?.sobre ?? 0)!;
    if (x.a > 0) canvas.drawRRect(r, Paint()..color = x);
    if (anel case (final w, final k)?) {
      canvas.drawRRect(r.deflate(w / 2), Paint()..style = PaintingStyle.stroke..strokeWidth = w..color = k);
    }
  }

  @override
  bool shouldRepaint(FundoToque o) => o.cor != cor || o.sobre != sobre || o.raio != raio || o.anel != anel || o.sombras != sombras;
}

/// `.nt-rd`: botão redondo só com ícone.
class Redondo extends StatelessWidget {
  const Redondo(this.rotulo, this.icone, this.aoTocar, {super.key, this.lado = 36, this.tamanho = 20, this.cor = Cores.tinta, this.fundo, this.sobre, this.sombras, this.traco, this.raio = 99, this.ligado, this.focusNode});
  final String rotulo;
  final DadoIcone icone;
  final void Function(BuildContext c)? aoTocar;
  final double lado, tamanho, raio;
  final double? traco;
  final Color cor;
  final Color? fundo, sobre;
  final List<BoxShadow>? sombras;
  final bool? ligado;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => Clicavel(
    rotulo: rotulo,
    raio: raio,
    escala: .93,
    ligado: ligado,
    focusNode: focusNode,
    aoTocar: aoTocar == null ? null : () => aoTocar!(context),
    construtor: (_, c) => CustomPaint(
      painter: FundoToque(c, cor: fundo ?? const Color(0x0016181d), sobre: sobre ?? tinta(.07), raio: raio, sombras: sombras),
      child: SizedBox.square(dimension: lado, child: Center(child: Icone(icone, tamanho: tamanho, traco: traco, cor: cor))),
    ),
  );
}

/// `.nt-bt`: pílula com texto; [escuro] é a ação principal.
class BotaoNota extends StatelessWidget {
  const BotaoNota(this.texto, this.aoTocar, {super.key, this.icone, this.escuro = false, this.altura = 36, this.lados, this.tamanho = 14, this.cor, this.fundo, this.sobre, this.sombras, this.peso = 600});
  final String texto;
  final void Function(BuildContext c)? aoTocar;
  final DadoIcone? icone;
  final bool escuro;
  final double altura, tamanho, peso;
  final double? lados;
  final Color? cor, fundo, sobre;
  final List<BoxShadow>? sombras;

  @override
  Widget build(BuildContext context) => Clicavel(
    rotulo: texto,
    escala: .97,
    aoTocar: aoTocar == null ? null : () => aoTocar!(context),
    construtor: (_, c) => CustomPaint(
      painter: FundoToque(c, cor: fundo ?? (escuro ? Cores.tinta : tinta(.075)), sobre: sobre ?? (escuro ? const Color(0xff2c303a) : tinta(.13)), sombras: sombras),
      child: Container(
        height: altura,
        padding: EdgeInsets.only(left: lados ?? (escuro ? 18 : 12), right: lados ?? (escuro ? 18 : 15)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 7,
          children: [
            if (icone != null) Icone(icone!, tamanho: 18, cor: cor ?? (escuro ? const Color(0xffffffff) : Cores.tinta)),
            Flexible(child: Text(texto, softWrap: false, overflow: TextOverflow.ellipsis, style: figtree(tamanho, peso: peso, cor: cor ?? (escuro ? const Color(0xffffffff) : Cores.tinta)))),
          ],
        ),
      ),
    ),
  );
}

/// `.nt-in`: campo de uma linha com fundo cinza.
class CampoNota extends StatefulWidget {
  const CampoNota(this.rotulo, {super.key, this.dica, this.controle, this.aoMudar, this.aoEnviar, this.aoTecla, this.maximo = 50, this.foca = true, this.seleciona = false});
  final String rotulo;
  final String? dica;
  final TextEditingController? controle;
  final ValueChanged<String>? aoMudar;
  final VoidCallback? aoEnviar;
  final KeyEventResult Function(KeyEvent e)? aoTecla;
  final int maximo;
  final bool foca, seleciona;
  @override
  State<CampoNota> createState() => _CampoNotaState();
}

class _CampoNotaState extends State<CampoNota> {
  late final _c = widget.controle ?? TextEditingController();
  late final _f = FocusNode(onKeyEvent: (_, e) => widget.aoTecla?.call(e) ?? KeyEventResult.ignored)..addListener(() => setState(() {}));

  @override
  void initState() {
    super.initState();
    if (widget.seleciona) _c.selection = TextSelection(baseOffset: 0, extentOffset: _c.text.length);
    if (widget.foca) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _f.requestFocus() : null);
  }

  @override
  void dispose() {
    _f.dispose();
    if (widget.controle == null) _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: FundoToque(null, cor: tinta(.06), sobre: tinta(.06), raio: 13, anel: _f.hasFocus ? (2, Cores.tinta) : null),
    child: Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: CampoTexto(
        rotulo: widget.rotulo,
        dica: widget.dica,
        controller: _c,
        focusNode: _f,
        estilo: figtree(15, peso: 600),
        aoMudar: (v) {
          if (v.length > widget.maximo) {
            _c.text = v = v.substring(0, widget.maximo);
            _c.selection = TextSelection.collapsed(offset: v.length);
          }
          widget.aoMudar?.call(v);
        },
        aoEnviar: (_) => widget.aoEnviar?.call(),
      ),
    ),
  );
}

/// A fileira de cores redondas.
class EscolheCor extends StatelessWidget {
  const EscolheCor({super.key, required this.cores, required this.atual, required this.aoEscolher, this.lado = 28, this.nomes = nomesCor});
  final Map<String, Color> cores;
  final Map<String, String> nomes;
  final String? atual;
  final ValueChanged<String> aoEscolher;
  final double lado;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 7,
    runSpacing: 7,
    children: [
      for (final MapEntry(:key, :value) in cores.entries)
        Clicavel(
          rotulo: nomes[key] ?? 'Branco',
          escolhido: key == atual,
          escala: 1.1,
          aoTocar: () => aoEscolher(key),
          construtor: (_, c) => CustomPaint(
            painter: _Bolinha(value, key == atual, c),
            child: SizedBox.square(dimension: lado),
          ),
        ),
    ],
  );
}

class _Bolinha extends CustomPainter {
  _Bolinha(this.cor, this.on, this.c) : super(repaint: c.muda);
  final Color cor;
  final bool on;
  final Clique c;
  @override
  void paint(Canvas k, Size s) {
    final o = s.center(Offset.zero), r = s.width / 2;
    if (on) {
      k
        ..drawCircle(o, r + 4.5, Paint()..color = Cores.tinta)
        ..drawCircle(o, r + 2.5, Paint()..color = const Color(0xffffffff));
    }
    final e = r * (on ? 1 : 1 + .1 * c.sobre);
    k.drawCircle(o, e, Paint()..color = cor);
    if (!on) k.drawCircle(o, e - .5, Paint()..style = PaintingStyle.stroke..color = const Color(0x240a0c18));
  }

  @override
  bool shouldRepaint(_Bolinha o) => o.cor != cor || o.on != on;
}

// ---- caixinhas

/// Uma caixa que flutua perto de um botão. Só existe uma por vez; fecha com
/// Esc ou com um toque fora, que continua valendo para o que está embaixo.
class Pop {
  Pop._(this._camada, this._de, this._conteudo, this._aoFechar, this._foca, this._acima);
  final OverlayState _camada;
  final Rect _de;
  final Widget Function(BuildContext, Pop) _conteudo;
  final VoidCallback? _aoFechar;
  final bool _foca;
  final bool? _acima;
  late final OverlayEntry _entrada = OverlayEntry(builder: (_) => _Caixa(this, key: _chave));
  final _chave = GlobalKey<_CaixaState>();
  FocusNode? _antes;
  bool _some = false;
  static Pop? aberto;

  /// [de] é o lugar do botão na janela.
  static Pop abre(BuildContext c, Rect de, Widget Function(BuildContext c, Pop p) conteudo, {VoidCallback? aoFechar, bool foca = true, bool? acima}) {
    aberto?.fecha();
    final notas = c.getInheritedWidgetOfExactType<Notas>();
    final p = Pop._(Overlay.of(c), de, (c, p) => notas == null ? conteudo(c, p) : notas.com(Builder(builder: (c) => conteudo(c, p))), aoFechar, foca, acima);
    p._antes = FocusManager.instance.primaryFocus;
    aberto = p;
    p._camada.insert(p._entrada);
    return p;
  }

  bool get vivo => !_some;
  void refaz() => _entrada.markNeedsBuild();

  void fecha({bool devolve = false}) {
    if (_some) return;
    _some = true;
    if (aberto == this) aberto = null;
    if (devolve && (_antes?.context?.mounted ?? false)) _antes!.requestFocus();
    _aoFechar?.call();
    final s = _chave.currentState;
    s == null ? _tira() : s.sai();
  }

  void _tira() {
    if (_entrada.mounted) _entrada.remove();
  }
}

class _Caixa extends StatefulWidget {
  const _Caixa(this.p, {super.key});
  final Pop p;
  @override
  State<_Caixa> createState() => _CaixaState();
}

class _CaixaState extends State<_Caixa> with SingleTickerProviderStateMixin {
  late final _t = TransicoesCss(this, [Transicao(duracao: 170), Transicao(duracao: 170, valor: .94)], aoParar: () {
    if (widget.p._some) widget.p._tira();
  });
  final _escopo = FocusScopeNode(debugLabel: 'caixinha');
  bool _cima = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.p._some) return;
      final seco = calmo(context);
      _t
        ..vai(0, 1, seco: seco)
        ..vai(1, 1, seco: seco);
      if (widget.p._foca && !_escopo.hasFocus) {
        _escopo.requestFocus();
        if (_escopo.focusedChild == null) _escopo.nextFocus();
      }
    });
  }

  void sai() {
    if (calmo(context) || !TickerMode.valuesOf(context).enabled) return WidgetsBinding.instance.addPostFrameCallback((_) => widget.p._tira());
    setState(() {});
    if (_t[0] == 0) return widget.p._tira();
    _t.troca(0, 0, duracao: 140, curva: curvaSaida);
  }

  @override
  void dispose() {
    _t.dispose();
    _escopo.dispose();
    super.dispose();
  }

  KeyEventResult _tecla(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    switch (e.logicalKey) {
      case LogicalKeyboardKey.escape:
        widget.p.fecha(devolve: true);
      case LogicalKeyboardKey.arrowDown:
        _escopo.nextFocus();
      case LogicalKeyboardKey.arrowUp:
        _escopo.previousFocus();
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final camada = context.findAncestorRenderObjectOfType<RenderBox>();
    final o = p._camada.context.findRenderObject() as RenderBox? ?? camada;
    final de = o == null ? p._de : p._de.shift(-o.localToGlobal(Offset.zero));
    return CustomSingleChildLayout(
      delegate: _Perto(de, p._acima, (c) => _cima = c),
      child: IgnorePointer(
        ignoring: p._some,
        child: Movido(
          repinta: _t,
          opacidade: () => _t[0],
          transforma: (s) => _t[1] == 1 ? null : matrizCss(sx: _t[1], centro: Offset(20, _cima ? s.height : 0)),
          child: TapRegion(
            onTapOutside: (_) => p.fecha(),
            child: FocusScope(
              node: _escopo,
              onKeyEvent: _tecla,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  color: Color(0xffffffff),
                  borderRadius: BorderRadius.all(Radius.circular(18)),
                  boxShadow: [
                    BoxShadow(color: Color(0x0f161828), spreadRadius: 1),
                    BoxShadow(color: Color(0x38141832), offset: Offset(0, 18), blurRadius: 43),
                    BoxShadow(color: Color(0x14141832), offset: Offset(0, 3), blurRadius: 7),
                  ],
                ),
                child: p._conteudo(context, p),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Perto extends SingleChildLayoutDelegate {
  _Perto(this.de, this.acima, this.diz);
  final Rect de;
  final bool? acima;
  final void Function(bool cima) diz;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => BoxConstraints(maxWidth: math.max(0, c.maxWidth - 24), maxHeight: math.max(0, c.maxHeight - 24));

  @override
  Offset getPositionForChild(Size s, Size f) {
    var y = de.bottom + 8, cima = false;
    if (acima ?? (y + f.height > s.height - 12 && de.top - f.height - 8 > 12)) {
      y = de.top - f.height - 8;
      cima = true;
    }
    diz(cima);
    return Offset(math.max(12, math.min(s.width - f.width - 12, de.left)), math.max(12, math.min(s.height - f.height - 12, y)));
  }

  @override
  bool shouldRelayout(_Perto o) => o.de != de;
}

/// Uma linha de menu. [risco] separa grupos.
class Item {
  const Item(this.texto, this.faz, {this.icone, this.peca, this.mal = false, this.on, this.recuo = 0}) : risco = false;
  const Item.risco() : texto = '', faz = null, icone = null, peca = null, mal = false, on = null, recuo = 0, risco = true;
  final String texto;
  final VoidCallback? faz;
  final DadoIcone? icone;
  final Widget? peca;
  final bool mal, risco;
  final bool? on;
  final double recuo;
}

Pop abreMenu(BuildContext c, Rect de, List<Item> itens, {VoidCallback? aoFechar}) => Pop.abre(
  c,
  de,
  aoFechar: aoFechar,
  (c, p) => ConstrainedBox(
    constraints: const BoxConstraints(minWidth: 226, maxHeight: 440),
    child: IntrinsicWidth(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final i in itens)
              if (i.risco)
                Container(height: 1, margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), color: tinta(.09))
              else
                LinhaMenu(i, () {
                  p.fecha(devolve: true);
                  i.faz?.call();
                }),
          ],
        ),
      ),
    ),
  ),
);

class LinhaMenu extends StatelessWidget {
  const LinhaMenu(this.i, this.aoTocar, {super.key, this.direita, this.compacta = false});
  final Item i;
  final VoidCallback aoTocar;
  final String? direita;
  final bool compacta;

  @override
  Widget build(BuildContext context) {
    final cor = i.mal ? Cores.perigoTexto : Cores.tinta;
    return Clicavel(
      rotulo: i.texto,
      raio: 12,
      escala: 1,
      anel: false,
      marcado: i.on,
      aoTocar: aoTocar,
      construtor: (_, c) => CustomPaint(
        painter: FundoToque(c, cor: c.foco ? tinta(.07) : const Color(0x0016181d), sobre: tinta(.07), raio: 12),
        child: Container(
          height: 38,
          padding: EdgeInsets.only(left: 12 + i.recuo, right: 12),
          child: Row(
            children: [
              ?i.peca,
              if (i.icone != null) Icone(i.icone!, tamanho: 18, cor: cor),
              if (i.peca != null || i.icone != null) const SizedBox(width: 11),
              Expanded(child: Text(i.texto, softWrap: false, overflow: TextOverflow.fade, style: figtree(14.5, peso: 500, cor: cor))),
              if (direita != null) Text(direita!, style: figtree(13, cor: cinzaNota)),
              if (i.on ?? false) const Icone(Icones.certo, tamanho: 17, traco: 2.3),
            ],
          ),
        ),
      ),
    );
  }
}

/// `.nt-cx`: caixinha com título e conteúdo empilhado.
class CaixaNota extends StatelessWidget {
  const CaixaNota({super.key, this.titulo, this.largura = 344, required this.children});
  final String? titulo;
  final double largura;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: largura,
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [if (titulo != null) Text(titulo!, style: figtree(15, peso: 600)), ...children],
      ),
    ),
  );
}

/// As fotos que podem virar capa, e o botão de enviar outra.
class EscolheFoto extends StatefulWidget {
  const EscolheFoto({super.key, required this.atual, required this.aoEscolher, this.colunas = 4, this.altura = 232});
  final String? atual;
  final ValueChanged<String> aoEscolher;
  final int colunas;
  final double altura;

  /// Há de onde escolher? Sem isso, o comando não aparece.
  static bool tem(BuildContext c) {
    final n = Notas.de(c);
    return n.apoio.escolheImagem != null || n.apoio.fotos != null || usadas(n.loja).isNotEmpty;
  }

  static List<String> usadas(LojaAnotacoes l) => {
    for (final p in l.pastas) ?p.capa,
    for (final n in l.todas) ?n.capa,
    for (final t in l.tabelas)
      for (final c in t.colunas)
        if (c.tipo == TipoColuna.foto)
          for (final n in l.linhasDe(t))
            if (n.props[c.id] case final String s) s,
  }.toList();

  @override
  State<EscolheFoto> createState() => _EscolheFotoState();
}

class _EscolheFotoState extends State<EscolheFoto> {
  late String? _atual = widget.atual;
  late List<String> _fotos = EscolheFoto.usadas(Notas.de(context).loja);

  @override
  void initState() {
    super.initState();
    unawaited(Notas.de(context).apoio.fotos?.call().then((l) {
      if (mounted) setState(() => _fotos = {..._fotos, ...l}.toList());
    }));
  }

  void _pega(String f) {
    setState(() => _atual = f);
    widget.aoEscolher(f);
  }

  Future<void> _envia() async {
    final f = await Notas.de(context).apoio.escolheImagem!();
    if (f == null || !mounted) return;
    _fotos = {f, ..._fotos}.toList();
    _pega(f);
  }

  @override
  Widget build(BuildContext context) {
    final envia = Notas.de(context).apoio.escolheImagem != null, n = _fotos.length + (envia ? 1 : 0);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: widget.altura),
      child: GridView.builder(
        shrinkWrap: true,
        padding: const EdgeInsets.all(3),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: widget.colunas, mainAxisSpacing: 8, crossAxisSpacing: 8, childAspectRatio: 1 / 1.15),
        itemCount: n,
        itemBuilder: (_, i) {
          if (envia && i == 0) {
            return Clicavel(
              rotulo: 'Enviar foto',
              raio: 11,
              aoTocar: () => unawaited(_envia()),
              construtor: (_, c) => CustomPaint(
                painter: FundoToque(c, cor: tinta(.06), sobre: tinta(.1), raio: 11),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 3,
                  children: [
                    const Icone(Icones.mais, tamanho: 20, traco: 2),
                    if (widget.colunas < 6) Text('Enviar foto', textAlign: TextAlign.center, style: figtree(11.5, peso: 600, altura: 1.15)),
                  ],
                ),
              ),
            );
          }
          final f = _fotos[i - (envia ? 1 : 0)];
          return Clicavel(
            rotulo: 'Foto ${i + 1}',
            raio: 11,
            escala: 1,
            escolhido: f == _atual,
            aoTocar: () => _pega(f),
            construtor: (_, c) => CustomPaint(
              painter: f == _atual ? const _Escolhida() : null,
              child: ClipRRect(borderRadius: BorderRadius.circular(11), child: FotoNota(f)),
            ),
          );
        },
      ),
    );
  }
}

class _Escolhida extends CustomPainter {
  const _Escolhida();
  @override
  void paint(Canvas c, Size s) {
    final r = RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(11));
    c
      ..drawRRect(r.inflate(4), Paint()..color = Cores.tinta)
      ..drawRRect(r.inflate(2), Paint()..color = const Color(0xffffffff));
  }

  @override
  bool shouldRepaint(_Escolhida o) => false;
}

// ---- aviso

/// O recado de baixo: um só. Outro troca o texto nele; com o mouse em cima, o
/// tempo para.
class Aviso extends StatefulWidget {
  const Aviso({super.key});
  @override
  State<Aviso> createState() => AvisoState();
}

class AvisoState extends State<Aviso> with SingleTickerProviderStateMixin {
  late final _t = TransicoesCss(this, [Transicao(duracao: 260)], aoParar: () {
    if (!_aberto && mounted) setState(() => _texto = null);
  });
  String? _texto;
  VoidCallback? _desfaz;
  bool _aberto = false;
  Timer? _hora;

  void mostra(String t, [VoidCallback? desfaz]) {
    setState(() {
      _texto = t;
      _desfaz = desfaz;
      _aberto = true;
    });
    _t.troca(0, 1, duracao: 260, seco: calmo(context));
    _conta();
  }

  void _conta([int ms = 5000]) {
    _hora?.cancel();
    _hora = Timer(Duration(milliseconds: ms), some);
  }

  void some() {
    _hora?.cancel();
    if (!_aberto || !mounted) return;
    _aberto = false;
    if (calmo(context)) return setState(() => _texto = null);
    _t.troca(0, 0, duracao: 160, curva: curvaSaida);
  }

  @override
  void dispose() {
    _hora?.cancel();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = _texto;
    if (t == null) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 26),
        child: Movido(
          repinta: _t,
          opacidade: () => _t[0],
          transforma: (_) => Matrix4.translationValues(0, 16 * (1 - _t[0]), 0),
          child: MouseRegion(
            onEnter: (_) => _hora?.cancel(),
            onExit: (_) => _aberto ? _conta(1500) : null,
            child: Semantics(
              liveRegion: true,
              child: Container(
                height: 48,
                padding: EdgeInsets.only(left: 20, right: _desfaz == null ? 22 : 8),
                decoration: const BoxDecoration(
                  color: Cores.tinta,
                  borderRadius: BorderRadius.all(Radius.circular(99)),
                  boxShadow: [BoxShadow(color: Color(0x42141832), offset: Offset(0, 10), blurRadius: 28)],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 16,
                  children: [
                    Flexible(child: Text(t, softWrap: false, overflow: TextOverflow.ellipsis, style: figtree(15, peso: 500, cor: const Color(0xffffffff)))),
                    if (_desfaz != null)
                      BotaoNota('Desfazer', altura: 34, lados: 15, cor: const Color(0xffffffff), fundo: const Color(0x29ffffff), sobre: const Color(0x42ffffff), (_) {
                        final f = _desfaz;
                        some();
                        f?.call();
                      }),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// O lugar de um widget na janela.
Rect lugarDe(BuildContext c) => retanguloGlobal(c) ?? Rect.zero;
Rect pontoEm(Offset p) => Rect.fromLTWH(p.dx, p.dy, 0, 0);
