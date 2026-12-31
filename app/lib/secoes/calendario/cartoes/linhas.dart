import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../entretenimento/pele.dart' show Capa, Cena;
import 'base.dart';
import 'bilhetes.dart' show Rota, ceuDe, corForte, nomeArtista, pintaAviaozinho;

/// Pedaço de um evento de vários dias: em que lados ele continua.
enum Pedaco {
  so,
  ini,
  meio,
  fim;

  bool get continuaEsq => this == meio || this == fim;
  bool get continuaDir => this == meio || this == ini;
}

const _vermelho = Color(0xffc9432f);

/// Uma linha de 24 px, no mês e na faixa do dia inteiro.
class CartaoLinha extends StatelessWidget {
  const CartaoLinha(this.e, this.loja, {super.key, this.pedaco = Pedaco.so});
  final Evento e;
  final LojaCalendario loja;
  final Pedaco pedaco;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 24,
    child: LayoutBuilder(
      builder: (context, c) => Sobre(
        construtor: (_, s) => switch (e.tipo) {
          'viagem' => _viagem(c.maxWidth),
          'filme' => _bilhete(c.maxWidth, e.titulo, _miniatura(), corObra(e, loja), pastel: true),
          'show' => _bilhete(c.maxWidth, nomeArtista(e), null, tonsDaCor(e.cor).cheia),
          'lancamento' => _lancamento(),
          _ => _papel(c.maxWidth, s),
        },
      ),
    ),
  );

  bool get _temHora => !e.dia && pedaco != Pedaco.meio && pedaco != Pedaco.fim;

  // ---- papéis

  Widget _papel(double w, Animation<double> s) {
    final t = tonsCartao(e.cor), feito = e.feito && e.t.feito;
    final n = e.tipo == 'prazo' && !feito ? entreDias(Agora.hoje, e.ultimoDia) : 0;
    final post = e.tipo == 'lembrete' || e.tipo == 'compras';
    final escuro = mescla(t.cheia, t.tinta, .48);
    final (tinta, titulo) = switch (e.tipo) {
      'reuniao' => (const Color(0xffb4bcc9), branco),
      'conta' || 'prazo' => (const Color(0xff33363f), const Color(0xff33363f)),
      'encomenda' => (const Color(0xff4a3610), const Color(0xff4a3610)),
      'aniversario' => (mescla(t.tinta, tintaForte, .84), mescla(t.tinta, tintaForte, .84)),
      'treino' => (const Color(0xff33502c), const Color(0xff33502c)),
      'consulta' => (branco, branco),
      'feriado' => (const Color(0xff575d69), const Color(0xff575d69)),
      _ when post => (const Color(0xff33363f), const Color(0xff33363f)),
      _ => (t.tinta, t.tinta),
    };
    final leve = feito || e.tipo == 'feriado';
    final dx = switch (e.tipo) {
      'prazo' => 4.0,
      _ => 8.0,
    };
    final estilo = figtree(13, peso: leve ? 500 : 600, cor: titulo, altura: 20 / 13);
    return CustomPaint(
      painter: Pinta(
        (c, z) => _fundo(c, z, t, escuro, s.value, feito),
        (e.tipo, e.cor, e.feito, e.texto('postit'), pedaco),
        repaint: s,
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(dx, 0, 8, 0),
        child: Row(
          children: [
            if (w > 61) ...[
              if (n > 0 && n < 100)
                Container(
                  width: 19,
                  height: 17,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: _vermelho, borderRadius: BorderRadius.circular(4)),
                  child: Txt('$n', 12, linha: 17, peso: 800, cor: branco, espaco: -.03),
                )
              else
                Icone(feito ? iconeCerto : e.t.icone, tamanho: 14, traco: feito ? 2.6 : 2.2, cor: tinta),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                e.titulo,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: feito
                    ? estilo.copyWith(
                        decoration: TextDecoration.lineThrough,
                        decorationColor: titulo.withValues(alpha: .55),
                      )
                    : estilo,
              ),
            ),
            if (_temHora && w > 149) ...[
              const SizedBox(width: 6),
              Txt(horaTexto(e.h), 12, peso: 500, cor: tinta, iguais: true, linhas: 1),
            ],
          ],
        ),
      ),
    );
  }

  RRect _cantos(Size z, double r, [double? baixo]) {
    final e = Radius.circular(pedaco.continuaEsq ? 0 : r), d = Radius.circular(pedaco.continuaDir ? 0 : r);
    final eb = Radius.circular(pedaco.continuaEsq ? 0 : baixo ?? r);
    final db = Radius.circular(pedaco.continuaDir ? 0 : baixo ?? r);
    return RRect.fromRectAndCorners(Offset.zero & z, topLeft: e, topRight: d, bottomLeft: eb, bottomRight: db);
  }

  void _fundo(Canvas c, Size z, Tons t, Color escuro, double s, bool feito) {
    final w = z.width, h = z.height, p = Paint();
    // passar o ponteiro escurece um pouco
    Color sob(Color a, [Color? b]) => Color.lerp(a, b ?? mescla(t.meio, t.fundo, .65), s)!;
    switch (e.tipo) {
      case 'feriado':
        c.drawRRect(_cantos(z, 8), p..color = Color.fromRGBO(22, 24, 29, .05 * s));
      case 'reuniao':
        c.drawRRect(_cantos(z, 8), p..color = sob(Color(e.feito ? 0xff39404c : 0xff1b1f27), const Color(0xff2c323d)));
      case 'consulta':
        c.drawRRect(_cantos(z, 8), p..color = sob(escuro, mescla(t.cheia, t.tinta, .36)));
      case 'prazo':
        final r = _cantos(z, 8);
        c
          ..drawRRect(r, p..color = sob(branco, t.fundo))
          ..drawDRRect(r, r.deflate(1), Paint()..color = const Color(0xffe2cfae));
      case 'conta':
        final f = Path()
          ..moveTo(0, 3)
          ..arcToPoint(const Offset(3, 0), radius: const Radius.circular(3))
          ..lineTo(w - 3, 0)
          ..arcToPoint(Offset(w, 3), radius: const Radius.circular(3))
          ..lineTo(w, h);
        // os dentes entram na folha, de baixo para cima
        dentes(f, w, 0, h, 7, 0);
        final corte = Path()..moveTo(0, h);
        dentes(corte, 0, w, h, 7, -3.5);
        final folha = Path.combine(PathOperation.difference, f..close(), corte..close());
        c
          ..save()
          ..clipPath(folha)
          ..drawRect(Offset.zero & z, p..color = sob(branco, t.fundo));
        final r = RRect.fromRectAndRadius(Offset.zero & z, const Radius.circular(3));
        c
          ..drawDRRect(r, r.deflate(1), Paint()..color = const Color(0xffcfd4dc))
          ..restore();
      case 'encomenda':
        c
          ..save()
          ..clipRRect(_cantos(z, 3))
          ..drawRect(Offset.zero & z, p..color = sob(mescla(t.cheia, branco, .62)))
          ..drawRect(Rect.fromLTRB(w - 26, 0, w - 12, h), Paint()..color = const Color.fromRGBO(255, 250, 236, .6))
          ..restore();
      case 'aniversario':
        c
          ..save()
          ..clipRRect(_cantos(z, 6, 3))
          ..drawRect(Offset.zero & z, p..color = sob(t.meio));
        final g = Paint()..color = const Color(0xfffffdfb);
        for (final x in fileira(w, 11)) {
          c.drawCircle(Offset(x, 0), 4.85, g);
        }
        c.restore();
      case 'treino':
        c
          ..save()
          ..clipRRect(_cantos(z, 8))
          ..drawRect(Offset.zero & z, p..color = sob(const Color(0xffd9eac9)));
        faixa(c, z, 112, .8, 5);
        c.restore();
      case 'restaurante':
        final x = mescla(t.cheia, t.cheia.withValues(alpha: 0), .42).withValues(alpha: .42), r = _cantos(z, 8);
        c
          ..save()
          ..clipRRect(r)
          ..drawRect(Offset.zero & z, p..color = branco);
        xadrez(c, z, x, 3);
        c
          ..restore()
          ..drawRRect(
            RRect.fromRectAndRadius((Offset.zero & z).deflate(3), const Radius.circular(5)),
            Paint()..color = sob(branco),
          );
      case 'lembrete' || 'compras':
        papelPostit(c, z, corPostit(e), feito ? 0 : 8, 8, 4, sobre: s, feito: feito, contorno: .24, dobra: e.tipo == 'lembrete' || !feito);
      default:
        c.drawRRect(_cantos(z, 8), p..color = sob(feito ? mescla(t.fundo, branco, .55) : t.fundo));
    }
  }

  // ---- bilhetes: a mordida nos lados é recorte

  Path _bilhetePath(Size z) => semFuros(
    Path()..addRRect(_cantos(z, 8)),
    [if (!pedaco.continuaEsq) Offset(0, z.height / 2), if (!pedaco.continuaDir) Offset(z.width, z.height / 2)],
    3.4,
  );

  Widget? _miniatura() {
    final o = loja.obra(e);
    if (o == null) return null;
    return Padding(
      padding: const EdgeInsets.only(left: 1),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(width: 18, height: 16, child: Cena(o)),
      ),
    );
  }

  Widget _bilhete(double w, String nome, Widget? antes, Color cor, {bool pastel = false}) {
    final (forte, sobre) = corForte(cor);
    final t = tonsCartao(e.cor);
    final tinta = pastel ? t.tinta : sobre, aperta = w <= 104;
    return CustomPaint(
      painter: Pinta((c, z) => c.drawPath(_bilhetePath(z), Paint()..color = pastel ? t.fundo : forte), (e.cor, forte, pedaco)),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: aperta ? 7 : 8),
        child: Row(
          spacing: aperta ? 5 : 6,
          children: [
            antes ??
                Padding(
                  padding: const EdgeInsets.only(left: 1),
                  child: Icone(e.t.icone, tamanho: e.tipo == 'filme' ? 15 : 14, cor: tinta),
                ),
            Expanded(child: Txt(nome, 13, linha: 24, peso: 600, cor: tinta, linhas: 1)),
            if (!e.dia && w > 131) Txt(horaTexto(e.h), 13, linha: 24, peso: 500, cor: tinta, linhas: 1),
          ],
        ),
      ),
    );
  }

  Widget _viagem(double w) {
    final r = Rota(e), aperta = w <= 104;
    final (ce, _) = ceuDe(e);
    Widget sigla(String s, [double peso = 700]) => Txt(s, 13, linha: 24, peso: 600, cor: branco, linhas: 1);
    final av = CustomPaint(
      size: Size(r.temSiglas ? 15 : 16, 10),
      painter: Pinta((c, z) => pintaAviaozinho(c, z, const Color(0xffff9a7a), r.volta ? 24 : -24), r.volta),
    );
    return Semantics(
      label: r.fala,
      excludeSemantics: true,
      child: CustomPaint(
        painter: Pinta((c, z) => c.drawRRect(_cantos(z, 8), Paint()..color = ce), (ce, pedaco)),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: aperta ? 6 : 8),
          child: Row(
            children: [
              if (r.temSiglas) ...[
                sigla(r.deSigla),
                SizedBox(width: aperta ? 4 : 5),
                av,
                SizedBox(width: aperta ? 4 : 5),
                Flexible(child: sigla(r.paraSigla)),
              ] else ...[
                av,
                const SizedBox(width: 5),
                Flexible(child: sigla(r.destino)),
              ],
              if (!e.dia && w > 131) ...[
                const Spacer(),
                Txt(horaTexto(e.h), 13, linha: 24, peso: 500, cor: branco, linhas: 1),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _lancamento() => Padding(
    padding: const EdgeInsets.only(left: 3, right: 4),
    child: Row(
      children: [
        if (loja.obra(e) case final o?)
          Container(
            width: 14,
            height: 21,
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(3),
              border: Border.all(color: const Color.fromRGBO(22, 24, 29, .2), width: .5),
            ),
            child: Capa(o, raio: 3),
          )
        else
          Icone(e.t.icone, tamanho: 16, cor: const Color(0xff4b515e)),
        const SizedBox(width: 6),
        Expanded(child: Txt(e.titulo, 13, linha: 24, peso: 500, cor: const Color(0xff4b515e), linhas: 1)),
      ],
    ),
  );
}

/// A cor do cartão de filme: a escolhida na página, ou a da obra.
Color corObra(Evento e, LojaCalendario loja) {
  final o = loja.obra(e);
  if (e.pagina?.cor != null || o == null) return tonsDaCor(e.cor).cheia;
  return Color(0xff000000 | o.cor);
}

Color corPostit(Evento e) =>
    coresPostit[e.ev['postit']] ?? coresPostit[e.tipo == 'compras' ? 'verde' : 'amarelo']!;

const _sombraPapel = Color(0xff5a5f78);

/// O post-it: papel com o canto cortado e a dobra por cima. Sem [canto] ele
/// está feito, e descansa sem dobra.
void papelPostit(
  Canvas c,
  Size z,
  Color papel,
  double canto,
  double raio,
  double raioDobra, {
  double sobre = 0,
  bool feito = false,
  double contorno = .2,
  bool dobra = true,
  List<(double, double, double)> sombras = const [],
}) {
  final w = z.width, h = z.height, d = dobra ? canto : 0.0;
  var p = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & z, Radius.circular(raio)));
  if (d > 0) {
    p = Path.combine(
      PathOperation.difference,
      p,
      Path()
        ..moveTo(w + 1, h - d - 1)
        ..lineTo(w + 1, h + 1)
        ..lineTo(w - d - 1, h + 1)
        ..close(),
    );
  }
  sombraForma(c, p, [(contorno, .6, 0), ...sombras], const Color(0xff161828));
  c.drawPath(
    p,
    Paint()..color = feito ? mescla(papel, branco, .62) : Color.lerp(papel, mescla(papel, _sombraPapel, .93), sobre)!,
  );
  if (d <= 0) return;
  final r = Rect.fromLTWH(w - d, h - d, d, d);
  c.drawPath(
    Path()
      ..moveTo(r.right, r.top)
      ..lineTo(r.left, r.bottom)
      ..lineTo(r.left, r.top + raioDobra)
      ..arcToPoint(Offset(r.left + raioDobra, r.top), radius: Radius.circular(raioDobra))
      ..close(),
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [mescla(papel, _sombraPapel, .84), mescla(papel, _sombraPapel, .94)],
        stops: const [.08, .46],
      ).createShader(r),
  );
}

/// Uma faixa branca de [largura] px atravessada, a [onde] do degradê de
/// [graus] do CSS.
void faixa(Canvas c, Size z, double graus, double onde, double largura, [Color cor = branco]) {
  final a = graus * math.pi / 180;
  final d = Offset(math.sin(a), -math.cos(a)), m = z.center(Offset.zero);
  final comp = (z.width * d.dx).abs() + (z.height * d.dy).abs();
  final x = (onde - .5) * comp;
  c
    ..save()
    ..translate(m.dx, m.dy)
    ..rotate(a - math.pi / 2)
    ..drawRect(Rect.fromLTRB(x, -2000, x + largura, 2000), Paint()..color = cor)
    ..restore();
}

/// O xadrez da toalha: listras de [passo] nos dois sentidos.
void xadrez(Canvas c, Size z, Color x, double passo) {
  final p = Paint()..color = x;
  for (var i = 0.0; i < z.width; i += passo * 2) {
    c.drawRect(Rect.fromLTWH(i, 0, passo, z.height), p);
  }
  // no CSS estas partem de baixo
  for (var i = z.height; i > 0; i -= passo * 2) {
    c.drawRect(Rect.fromLTWH(0, i - passo, z.width, passo), p);
  }
}

