/// O que os cartões dos eventos dividem: texto medido como no CSS, a caixa de
/// marcar, o risco do título, as caras das pessoas e as formas recortadas.
library;

import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:path_parsing/path_parsing.dart';

import '../../../comum/comum.dart';
import '../../../dados/calendario.dart';
import '../../../movimento/pecas/pecas.dart' show calmo;
import '../../../movimento/transicao.dart';
import '../datas.dart';
import '../tipos.dart';

export 'dart:math' show max, min;

export '../../../comum/comum.dart';
export '../../../dados/calendario.dart';
export '../../../movimento/pecas/pecas.dart' show Movido, calmo, curvaEase, matrizCss;
export '../../../movimento/transicao.dart' show curvaPadrao;
export '../datas.dart';
export '../tipos.dart';

const branco = Color(0xffffffff);
const nada = Color(0x00000000);
const tintaForte = Color(0xff16181d);

/// `color-mix(in srgb, a k, b)`: [k] é quanto fica de [a].
Color mescla(Color a, Color b, double k) => Color.lerp(b, a, k)!;

/// No cartão o creme vira papelão: puro, ele some no painel branco.
const _papelao = Tons(Color(0xffc8a672), Color(0xfff5eee1), Color(0xffe6d9c1), Color(0xff5e4d32));
Tons tonsCartao(String cor) => cor == 'creme' ? _papelao : tonsDaCor(cor);

/// Texto com a altura de linha em pixels, como no CSS.
class Txt extends StatelessWidget {
  const Txt(
    this.texto,
    this.tamanho, {
    super.key,
    this.linha,
    this.peso = 400,
    this.cor,
    this.espaco = 0,
    this.linhas,
    this.alinha,
    this.iguais = false,
  });
  final String texto;
  final double tamanho;
  final double? linha;
  final double peso;
  final Color? cor;
  final double espaco;
  final int? linhas;
  final TextAlign? alinha;
  final bool iguais;

  @override
  Widget build(BuildContext context) => Text(
    texto,
    maxLines: linhas,
    softWrap: linhas != 1,
    overflow: linhas == null ? null : TextOverflow.ellipsis,
    textAlign: alinha,
    style: figtree(
      tamanho,
      peso: peso,
      cor: cor ?? DefaultTextStyle.of(context).style.color ?? tintaForte,
      altura: linha == null ? null : linha! / tamanho,
      espaco: espaco,
      numerosIguais: iguais,
    ),
  );
}

/// A tinta que o texto herda dentro do cartão.
class Tinta extends StatelessWidget {
  const Tinta(this.cor, {super.key, required this.child});
  final Color cor;
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      DefaultTextStyle.merge(style: TextStyle(color: cor), child: child);
}

/// Um valor que anda até [alvo] quando ele muda. O filho escuta e pinta; nada
/// é reconstruído por quadro. [de] diz de onde ele nasce (cartão que se abre).
class Anda extends StatefulWidget {
  const Anda({
    super.key,
    required this.alvo,
    required this.construtor,
    this.de,
    this.ms = 180,
    this.atraso = 0,
    this.curva = curvaPadrao,
  });
  final double alvo;
  final double? de;
  final double ms;
  final double atraso;
  final Curve curva;
  final Widget Function(BuildContext, Animation<double>) construtor;

  @override
  State<Anda> createState() => _AndaState();
}

class _AndaState extends State<Anda> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, value: 1);
  late final _t = Tween<double>(begin: widget.alvo, end: widget.alvo);
  late final Animation<double> _v = _t.animate(_c);
  bool _nasceu = false;

  void _vai(double de, double para) {
    _t
      ..begin = de
      ..end = para;
    final tudo = widget.ms + widget.atraso;
    _t.end = para;
    if (calmo(context) || tudo <= 0) {
      _t.begin = para;
      _c.value = 1;
      return;
    }
    _curva = Interval(widget.atraso / tudo, 1, curve: widget.curva);
    _c
      ..duration = Duration(microseconds: (tudo * 1000).round())
      ..forward(from: 0);
  }

  Curve _curva = Curves.linear;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_nasceu) return;
    _nasceu = true;
    final d = widget.de;
    if (d != null && d != widget.alvo) _vai(d, widget.alvo);
  }

  @override
  void didUpdateWidget(Anda v) {
    super.didUpdateWidget(v);
    if (v.alvo != widget.alvo) _vai(_valor(), widget.alvo);
  }

  double _valor() => _t.transform(_curva.transform(_c.value));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.construtor(context, _Valor(this, _v));
}

class _Valor extends Animation<double> with AnimationWithParentMixin<double> {
  _Valor(this.s, this.parent);
  final _AndaState s;
  @override
  final Animation<double> parent;
  @override
  double get value => s._valor();
}

/// O ponteiro em cima, de 0 a 1.
class Sobre extends StatefulWidget {
  const Sobre({super.key, required this.construtor, this.ms = 150});
  final Widget Function(BuildContext, Animation<double>) construtor;
  final double ms;
  @override
  State<Sobre> createState() => _SobreState();
}

class _SobreState extends State<Sobre> {
  bool _em = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
    opaque: false,
    onEnter: (_) => setState(() => _em = true),
    onExit: (_) => setState(() => _em = false),
    child: Anda(alvo: _em ? 1 : 0, ms: widget.ms, curva: Curves.ease, construtor: widget.construtor),
  );
}

/// Título que recebe um risco ao ser concluído e o perde ao reabrir.
class Riscado extends StatelessWidget {
  const Riscado(
    this.texto,
    this.estilo, {
    super.key,
    required this.riscado,
    this.linhas,
    this.anima = true,
  });
  final String texto;
  final TextStyle estilo;
  final bool riscado;
  final int? linhas;
  final bool anima;

  @override
  Widget build(BuildContext context) => Anda(
    alvo: riscado ? 1 : 0,
    ms: !anima
        ? 0
        : riscado
        ? 320
        : 220,
    curva: riscado ? const Cubic(.4, 0, .2, 1) : Curves.easeOut,
    construtor: (context, v) => CustomPaint(
      foregroundPainter: _Risco(texto, estilo, linhas, v, riscado, MediaQuery.textScalerOf(context)),
      child: Text(
        texto,
        style: estilo,
        maxLines: linhas,
        softWrap: linhas != 1,
        overflow: linhas == null ? null : TextOverflow.ellipsis,
      ),
    ),
  );
}

class _Risco extends CustomPainter {
  _Risco(this.texto, this.estilo, this.linhas, this.v, this.vai, this.escala) : super(repaint: v);
  final String texto;
  final TextStyle estilo;
  final int? linhas;
  final Animation<double> v;
  final bool vai;
  final TextScaler escala;
  List<Rect>? _l;
  double _w = -1;

  List<Rect> _mede(double w) {
    if (_l != null && _w == w) return _l!;
    _w = w;
    final p = TextPainter(
      text: TextSpan(text: texto, style: estilo),
      textDirection: TextDirection.ltr,
      maxLines: linhas,
      ellipsis: linhas == null ? null : '…',
      textScaler: escala,
    )..layout(maxWidth: w);
    _l = [
      for (final m in p.computeLineMetrics())
        Rect.fromLTWH(m.left, m.baseline - m.ascent, m.width, m.height),
    ];
    p.dispose();
    return _l!;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final k = v.value;
    if (k <= 0) return;
    final l = _mede(size.width);
    final tudo = l.fold(0.0, (s, r) => s + r.width);
    // ao riscar cresce da esquerda; ao desfazer encolhe para a direita
    var de = vai ? 0.0 : tudo * (1 - k), ate = vai ? tudo * k : tudo;
    final tinta = Paint()..color = estilo.color ?? tintaForte;
    for (final r in l) {
      final a = de.clamp(0.0, r.width), b = ate.clamp(0.0, r.width);
      if (b > a) {
        final y = r.top + (estilo.fontSize! * 1.2 - 1.5) * .57 + (r.height - estilo.fontSize! * 1.2) / 2;
        canvas.drawRect(Rect.fromLTWH(r.left + a, y, b - a, 1.5), tinta);
      }
      de -= r.width;
      ate -= r.width;
    }
  }

  @override
  bool shouldRepaint(_Risco o) =>
      o.v != v || o.vai != vai || o.texto != texto || o.estilo != estilo || o.linhas != linhas;
}

/// Um controle dentro do cartão: o clique, o arraste e o Enter são só dele.
class Controle extends StatelessWidget {
  const Controle({
    super.key,
    required this.rotulo,
    required this.aoTocar,
    required this.construtor,
    this.marcado,
    this.raio = 999,
    this.escala = .95,
    this.ligado,
    this.folga = 0,
  });
  final String rotulo;
  final VoidCallback aoTocar;
  final Widget Function(BuildContext, Clique) construtor;
  final bool? marcado, ligado;
  final double raio, escala, folga;

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: (e) => PonteiroPreso.prende(e.pointer),
    child: Clicavel(
      rotulo: rotulo,
      aoTocar: aoTocar,
      marcado: marcado,
      ligado: ligado,
      botao: marcado == null,
      raio: raio,
      escala: escala,
      construtor: construtor,
    ),
  );
}

/// Ponteiros que desceram num controle de dentro de um cartão. O arraste e o
/// toque do cartão em volta olham aqui antes de começar.
abstract final class PonteiroPreso {
  static final _presos = <int>{};
  static void prende(int p) {
    _presos.add(p);
    GestureBinding.instance.pointerRouter.addRoute(p, _solta);
  }

  static void _solta(PointerEvent e) {
    if (e is PointerUpEvent || e is PointerCancelEvent) {
      GestureBinding.instance.pointerRouter.removeRoute(e.pointer, _solta);
      // depois dos gestos deste mesmo evento
      Future.microtask(() => _presos.remove(e.pointer));
    }
  }

  static bool preso(int p) => _presos.contains(p);
}

/// A caixa de marcar dos cartões, igual à das notas.
class CaixaCartao extends StatelessWidget {
  const CaixaCartao({super.key, required this.marcada, this.tamanho = 22, this.sobre});
  final bool marcada;
  final double tamanho;
  final Listenable? sobre;

  @override
  Widget build(BuildContext context) => Anda(
    alvo: marcada ? 1 : 0,
    ms: 150,
    curva: Curves.ease,
    construtor: (_, v) => CustomPaint(size: Size.square(tamanho), painter: _PintaCaixa(v, marcada, tamanho < 20)),
  );
}

class _PintaCaixa extends CustomPainter {
  _PintaCaixa(this.v, this.marcada, this.pequena) : super(repaint: v);
  final Animation<double> v;
  final bool marcada, pequena;

  @override
  void paint(Canvas c, Size s) {
    final r = (Offset.zero & s).deflate(pequena ? 0 : 1), raio = Radius.circular(pequena ? 5.5 : 7);
    final rr = RRect.fromRectAndRadius(r, raio), k = v.value, g = pequena ? 1.6 : 1.8;
    if (k < 1) {
      c.drawDRRect(rr, rr.deflate(g), Paint()..color = Color.fromRGBO(22, 24, 29, .46 * (1 - k)));
    }
    if (k > 0) c.drawRRect(rr, Paint()..color = tintaForte.withValues(alpha: k));
    if (!marcada) return;
    final (x, y, w, h, l) = pequena ? (5.6, 2.4, 4.0, 8.0, 2.0) : (8.2, 4.4, 5.2, 10.0, 2.2);
    final rec = Rect.fromLTWH(x, y, w, h), m = rec.center;
    c
      ..save()
      ..translate(m.dx, m.dy)
      ..rotate(42 * math.pi / 180)
      ..translate(-m.dx, -m.dy)
      ..drawRect(Rect.fromLTRB(rec.right - l, rec.top, rec.right, rec.bottom), Paint()..color = branco)
      ..drawRect(Rect.fromLTRB(rec.left, rec.bottom - l, rec.right, rec.bottom), Paint()..color = branco)
      ..restore();
  }

  @override
  bool shouldRepaint(_PintaCaixa o) => o.v != v || o.marcada != marcada || o.pequena != pequena;
}

// ---- pessoas

final _trato = RegExp(r'^(dra?|prof|profa|sra?)\.?\s+', caseSensitive: false);
String inicial(String nome) {
  final p = nome.replaceFirst(_trato, '').trim().split(RegExp(r'\s+'));
  if (p.first.isEmpty) return '';
  return (p.first[0] + (p.length > 1 ? p.last[0] : '')).toUpperCase();
}

String primeiroNome(String nome) => nome.replaceFirst(_trato, '').split(RegExp(r'\s+')).first;

const _gente = ['coral', 'azul', 'verde', 'lilas', 'amarelo', 'rosa', 'turquesa'];

/// A mesma pessoa tem sempre a mesma cor: ela sai do nome.
Tons corDaPessoa(String nome) {
  var h = 3;
  for (final c in nome.runes) {
    h = (h * 37 + c) & 0xffffffff;
  }
  final k = tonsDaCor(_gente[h % 7]);
  return Tons(k.cheia, k.fundo, k.meio, mescla(k.tinta, const Color(0xff10121c), .85));
}

/// Círculos com a inicial, encavalados.
class Caras extends StatelessWidget {
  const Caras(this.nomes, {super.key, this.max = 4, this.tamanho = 30, required this.papel, this.vivo = false});
  final List<String> nomes;
  final int max;
  final double tamanho;
  final Color papel;
  final bool vivo;

  @override
  Widget build(BuildContext context) {
    final l = [for (final n in nomes) if (n.isNotEmpty) n];
    if (l.isEmpty) return const SizedBox();
    final n = l.length > max ? max - 1 : l.length;
    Widget um(int i, String t, Color f, Color c) => Positioned(
      left: i * (tamanho - 5),
      child: Anda(
        alvo: 1,
        de: vivo ? 0 : null,
        ms: 340,
        atraso: 200 + math.min(i, 3) * 60,
        curva: const Cubic(.3, 1.35, .45, 1),
        construtor: (_, v) => FadeTransition(
          opacity: v.drive(_Prende()),
          child: ScaleTransition(
            scale: v.drive(Tween(begin: .5, end: 1)),
            child: Container(
              width: tamanho,
              height: tamanho,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: f,
                boxShadow: [BoxShadow(color: papel, spreadRadius: 2)],
              ),
              child: Txt(t, 12, linha: 12, peso: 700, cor: c, espaco: -.01),
            ),
          ),
        ),
      ),
    );
    final q = n + (l.length > n ? 1 : 0);
    return Semantics(
      label: l.join(', '),
      image: true,
      excludeSemantics: true,
      child: SizedBox(
        width: tamanho + (q - 1) * (tamanho - 5),
        height: tamanho,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (var i = 0; i < n; i++)
              if (corDaPessoa(l[i]) case final k) um(i, inicial(l[i]), k.meio, k.tinta),
            if (l.length > n) um(n, '+${l.length - n}', branco, const Color(0xff444a56)),
          ],
        ),
      ),
    );
  }
}

/// A curva que passa do ponto não pode virar opacidade maior que 1.
class _Prende extends Animatable<double> {
  @override
  double transform(double t) => t.clamp(0, 1);
}

final prende01 = _Prende();

String juntaNomes(List<String> l) {
  final n = [for (final x in l) if (x.isNotEmpty) x];
  return n.length < 2 ? n.join() : '${n.sublist(0, n.length - 1).join(', ')} e ${n.last}';
}

// ---- textos

/// 'hoje', 'amanhã', 'em 6 dias', 'há 3 dias'
String longe(String d) => switch (entreDias(Agora.hoje, d)) {
  0 => 'hoje',
  1 => 'amanhã',
  -1 => 'ontem',
  final n when n > 0 => 'em $n dias',
  final n => 'há ${-n} dias',
};
String curtaData(String d) => '${diaDo(d)} ${meses[mes(d) - 1].substring(0, 3)}';

/// 'O dia inteiro' não diz nada num cartão que já está no dia.
String quandoCurto(Evento e) => e.dia && (e.df == null || e.df == e.d) ? '' : e.quando;

int sorte(String s, [int h = 5]) {
  for (final c in s.codeUnits) {
    h = (h * 31 + c) & 0xffffffff;
  }
  return h;
}

// ---- ícones de linha

const _a = Pintura(Papel.atual);
DadoIcone _ico(String nome, String d) =>
    DadoIcone(nome: nome, largura: 24, altura: 24, espessura: 1.9, formas: [Forma(d, tracado: _a)]);
final iconeLugar = _ico(
  'lugar',
  'M12 20.5s-6.5-5.3-6.5-10.3a6.5 6.5 0 0 1 13 0c0 5-6.5 10.3-6.5 10.3zM9.8 10.2a2.2 2.2 0 1 0 4.4 0a2.2 2.2 0 1 0 -4.4 0',
);
final iconeGente = _ico(
  'pessoas',
  'M8.3 8.2a3.7 3.7 0 1 0 7.4 0a3.7 3.7 0 1 0 -7.4 0M5 19.5c.8-3.7 3.5-5.5 7-5.5s6.2 1.8 7 5.5',
);
final iconePresente = _ico(
  'presente',
  'M6.5 11h11a2 2 0 0 1 2 2v5a2 2 0 0 1 -2 2h-11a2 2 0 0 1 -2 -2v-5a2 2 0 0 1 2 -2zM3.5 7.5h17V11h-17zM12 7.5V20M12 7.5C9 7.5 7.5 6.3 7.5 5S9.6 3 10.5 4.2 12 7.5 12 7.5zM12 7.5c3 0 4.5-1.2 4.5-2.5S14.4 3 13.5 4.2 12 7.5 12 7.5z',
);
final iconeRepete = _ico(
  'repete',
  'M5.5 10.5a6.7 6.7 0 0 1 12-2.7l1.5 1.7M19 5v4.5h-4.5M18.5 13.500a6.7 6.7 0 0 1-12 2.7l-1.500-1.700M5 19v-4.500h4.500',
);
final iconeCerto = _ico('feito', 'M5.5 12.5l4.3 4.3 8.7-9.3');
final iconeCopia = _ico(
  'copiar',
  'M11.5 8.5h5a3 3 0 0 1 3 3v5.5a3 3 0 0 1 -3 3h-5a3 3 0 0 1 -3 -3v-5.5a3 3 0 0 1 3 -3zM15.5 5.5A2.5 2.5 0 0 0 13 3.5H7A2.5 2.5 0 0 0 4.5 6v7a2.5 2.5 0 0 0 2 2.4',
);

/// Ícone e uma linha de texto (lugar, pessoas, presente).
class LinhaIcone extends StatelessWidget {
  const LinhaIcone(this.icone, this.texto, {super.key, this.bloco = false, this.cor});
  final DadoIcone icone;
  final String texto;
  final bool bloco;
  final Color? cor;
  @override
  Widget build(BuildContext context) {
    final c = cor ?? DefaultTextStyle.of(context).style.color!;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1.5),
          child: Icone(icone, tamanho: bloco ? 14 : 16, cor: c.withValues(alpha: c.a * .8)),
        ),
        SizedBox(width: bloco ? 6 : 8),
        Expanded(
          child: Txt(texto, bloco ? 13 : 14, linha: bloco ? 17 : 19, peso: 500, cor: c, linhas: bloco ? 1 : null),
        ),
      ],
    );
  }
}

/// Barras do próprio texto: o mesmo código dá sempre as mesmas barras.
class Barras extends StatelessWidget {
  const Barras(this.codigo, {super.key, this.altura = 30, this.cor = const Color(0xff23262e)});
  final String codigo;
  final double altura;
  final Color cor;
  @override
  Widget build(BuildContext context) =>
      SizedBox(height: altura, width: double.infinity, child: CustomPaint(painter: _PintaBarras(codigo, cor)));
}

class _PintaBarras extends CustomPainter {
  const _PintaBarras(this.codigo, this.cor);
  final String codigo;
  final Color cor;
  @override
  void paint(Canvas c, Size s) {
    var h = sorte(codigo), x = 0.0;
    final p = Path();
    while (x < 168) {
      h = _passo(h);
      final a = 1 + (h >> 9) % 3, v = 1.4 + (h >> 13) % 3;
      p.addRect(Rect.fromLTWH((x * 10).round() / 10, 0, a.toDouble(), 30));
      x += a + v;
    }
    c
      ..save()
      ..scale(s.width / 170, s.height / 30)
      ..drawPath(p, Paint()..color = cor)
      ..restore();
  }

  /// `(h * 1103515245 + 12345) & 0x7fffffff` com o arredondamento do
  /// JavaScript, que faz a conta em ponto flutuante.
  static int _passo(int h) => (h * 1103515245.0 + 12345.0).toInt() & 0x7fffffff;

  @override
  bool shouldRepaint(_PintaBarras o) => o.codigo != codigo || o.cor != cor;
}

/// Pinta o que [f] mandar, no tamanho que receber.
class Pinta extends CustomPainter {
  Pinta(this.f, this.chave, {super.repaint});
  final void Function(Canvas, Size) f;

  /// O que, se mudar, manda pintar de novo.
  final Object chave;
  @override
  void paint(Canvas canvas, Size size) => f(canvas, size);
  @override
  bool shouldRepaint(Pinta o) => o.chave != chave;
}

/// Recorta no caminho que [f] devolver.
class Corta extends CustomClipper<Path> {
  Corta(this.f, this.chave);
  final Path Function(Size) f;
  final Object chave;
  @override
  Path getClip(Size size) => f(size);
  @override
  bool shouldReclip(Corta o) => o.chave != chave;
}

Path caixaPath(Rect r, {double tl = 0, double tr = 0, double br = 0, double bl = 0}) => Path()
  ..addRRect(
    RRect.fromRectAndCorners(
      r,
      topLeft: Radius.circular(tl),
      topRight: Radius.circular(tr),
      bottomRight: Radius.circular(br),
      bottomLeft: Radius.circular(bl),
    ),
  );

/// Tira bolinhas de raio [raio] dos [centros].
Path semFuros(Path p, Iterable<Offset> centros, double raio) {
  final f = Path();
  for (final c in centros) {
    f.addOval(Rect.fromCircle(center: c, radius: raio));
  }
  return Path.combine(PathOperation.difference, p, f);
}

/// Centros de uma fileira de furos `round`: tantos quantos couberem de [passo].
Iterable<double> fileira(double comprimento, double passo) sync* {
  final n = math.max(1, (comprimento / passo).round());
  for (var i = 0; i < n; i++) {
    yield (i + .5) * comprimento / n;
  }
}

/// Dentes de serra na borda de baixo ou de cima, cada um com cerca de [passo].
void dentes(Path p, double x0, double x1, double y, double passo, double alto) {
  final n = math.max(1, ((x1 - x0).abs() / passo).round()), d = (x1 - x0) / n;
  for (var i = 0; i < n; i++) {
    p
      ..lineTo(x0 + (i + .5) * d, y + alto)
      ..lineTo(x0 + (i + 1) * d, y);
  }
}

/// As sombras de `drop-shadow` atrás de uma forma: (alfa, desfoque, desce).
void sombraForma(Canvas c, Path p, List<(double, double, double)> s, [Color cor = const Color(0xff1e223c)]) {
  for (final (a, d, y) in s) {
    c.drawPath(
      p.shift(Offset(0, y)),
      Paint()
        ..color = cor.withValues(alpha: a)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, d),
    );
  }
}

/// Pontinhos redondos numa linha, de [passo] em [passo].
void pontilha(Canvas c, double x0, double x1, double y, Color cor, {double passo = 7, double raio = 1.2}) {
  final p = Paint()..color = cor;
  for (final x in fileira(x1 - x0, passo)) {
    c.drawCircle(Offset(x0 + x, y), raio, p);
  }
}

final _caminhos = <String, Path>{};
Path caminhoSvg(String d) => _caminhos.putIfAbsent(d, () {
  final p = _Destino();
  writeSvgPathDataToPath(d, p);
  return p.path;
});

class _Destino extends PathProxy {
  final path = Path();
  @override
  void close() => path.close();
  @override
  void cubicTo(double x1, double y1, double x2, double y2, double x3, double y3) => path.cubicTo(x1, y1, x2, y2, x3, y3);
  @override
  void lineTo(double x, double y) => path.lineTo(x, y);
  @override
  void moveTo(double x, double y) => path.moveTo(x, y);
}

/// O que o calendário pede ao resto do app. O que vier nulo não tem botão.
class Ligacoes extends InheritedWidget {
  const Ligacoes({super.key, this.aoAbrirPagina, this.aoAbrirObra, this.aoAbrirLink, this.imagem, required super.child});
  final void Function(String id)? aoAbrirPagina, aoAbrirObra, aoAbrirLink;
  final ImageProvider? Function(String ref)? imagem;
  static Ligacoes? de(BuildContext c) => c.dependOnInheritedWidgetOfExactType<Ligacoes>();
  @override
  bool updateShouldNotify(Ligacoes v) =>
      v.aoAbrirPagina != aoAbrirPagina || v.aoAbrirObra != aoAbrirObra || v.aoAbrirLink != aoAbrirLink;
}

/// Um caminho de SVG com a tinta dada.
void svg(Canvas c, String d, Color cor, {double? traco, bool redondo = true}) => c.drawPath(
  caminhoSvg(d),
  Paint()
    ..color = cor
    ..style = traco == null ? PaintingStyle.fill : PaintingStyle.stroke
    ..strokeWidth = traco ?? 0
    ..strokeCap = redondo ? StrokeCap.round : StrokeCap.butt
    ..strokeJoin = redondo ? StrokeJoin.round : StrokeJoin.miter,
);
