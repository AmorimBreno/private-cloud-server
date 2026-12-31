import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../movimento/mola.dart';
import '../../entretenimento/pele.dart' show Capa, Cena;
import 'arranjos.dart';
import 'base.dart';
import 'bilhetes.dart';
import 'linhas.dart' show corObra;

// ---- filme: a cena inteira, o nome por cima e o canhoto preso por furos

/// Anéis no canto, para o filme sem cena.
void _aneis(Canvas c, Size z, Color cor) {
  final m = Offset(z.width, 0), fim = math.max(z.width, z.height);
  c
    ..save()
    ..clipRect(Offset.zero & z)
    ..saveLayer(Offset.zero & z, Paint()..color = const Color.fromRGBO(0, 0, 0, .11));
  for (var r = 0.0; r < fim * 1.5; r += 38) {
    if (r == 0) {
      c.drawCircle(m, 15, Paint()..color = cor);
    } else {
      c.drawCircle(
        m,
        r + 7.6,
        Paint()
          ..color = cor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 15.2,
      );
    }
  }
  c
    ..drawRect(
      Offset.zero & z,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = RadialGradient(
          center: Alignment.topRight,
          radius: fim / z.shortestSide,
          colors: const [Color(0xff000000), Color(0x00000000)],
          stops: const [.2, .88],
        ).createShader(Offset.zero & z),
    )
    ..restore()
    ..restore();
}

const _veu = LinearGradient(
  begin: Alignment.bottomCenter,
  end: Alignment.topCenter,
  colors: [Color.fromRGBO(10, 10, 16, .82), Color.fromRGBO(10, 10, 16, .52), Color.fromRGBO(10, 10, 16, 0)],
  stops: [0, .42, .8],
);

Widget _tela(Evento e, LojaCalendario loja, Widget filho, {bool raso = false}) {
  final o = loja.obra(e);
  final (forte, sobre) = corForte(corObra(e, loja));
  return ColoredBox(
    color: forte,
    child: Stack(
      fit: StackFit.passthrough,
      children: [
        if (o != null) Positioned.fill(child: Cena(o)),
        Positioned.fill(
          child: o != null
              ? DecoratedBox(
                  decoration: raso
                      ? const BoxDecoration(color: Color.fromRGBO(10, 10, 16, .6))
                      : const BoxDecoration(gradient: _veu),
                )
              : CustomPaint(painter: Pinta((c, z) => _aneis(c, z, sobre), sobre)),
        ),
        Tinta(o != null ? branco : sobre, child: filho),
      ],
    ),
  );
}

class FilmeBloco extends StatelessWidget {
  const FilmeBloco(this.e, this.loja, {super.key});
  final Evento e;
  final LojaCalendario loja;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, c) {
      final w = c.maxWidth, h = c.maxHeight, raso = h < 40, baixo = h < 64, fino = w <= 92;
      final t = tonsCartao(e.cor), grande = h >= 110 && w >= 170;
      final campos = CampoBilhete.todos([('Sala', e.texto('sala')), ('Poltrona', e.texto('lugar'))]);
      final pe = campos.isNotEmpty && h >= 150 && w >= 104;
      final f = grande ? 16.0 : (raso || baixo || fino ? 13.0 : 14.0);
      final nome = Txt(e.titulo, f, linha: f * 1.2, peso: 700, linhas: baixo ? 1 : 2);
      final hora = e.dia ? null : horasBilhete(e, w > 120 && !(raso && w <= 220));
      final texto = Padding(
        padding: raso
            ? EdgeInsets.symmetric(horizontal: fino ? 7 : 9)
            : grande
            ? const EdgeInsets.symmetric(horizontal: 14, vertical: 12)
            : EdgeInsets.fromLTRB(fino ? 7 : 10, baixo ? 0 : (h >= 96 ? 10 : 8), fino ? 6 : 10, baixo ? 0 : 8),
        child: raso
            ? Row(spacing: 8, children: [Expanded(child: nome), if (hora != null && w > 140) hora])
            : Column(
                mainAxisSize: baixo ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: baixo ? 0 : 3,
                children: [nome, ?hora],
              ),
      );
      final tela = _tela(
        e,
        loja,
        SizedBox.expand(
          child: Align(alignment: h < 96 && !baixo ? Alignment.topLeft : Alignment.bottomLeft, child: baixo ? Center(child: texto) : texto),
        ),
        raso: h < 96,
      );
      return PapelBilhete(
        chave: (pe, raso),
        forma: (z) {
          final p = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & z, Radius.circular(raso ? 8 : 12)));
          return pe ? semFuros(p, [for (final x in fileira(z.width, 10)) Offset(x, z.height - 55)], 2.5) : p;
        },
        child: !pe
            ? tela
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: tela),
                  Container(
                    height: 55,
                    color: t.fundo,
                    padding: EdgeInsets.fromLTRB(grande ? 14 : 10, 12, 10, 8),
                    child: Tinta(
                      t.tinta,
                      child: SoAPrimeiraLinha(altura: 35, vao: grande ? 18 : 13, children: campos),
                    ),
                  ),
                ],
              ),
      );
    },
  );
}

/// Bolinha entre dois dados.
class Ponto extends StatelessWidget {
  const Ponto({super.key, this.lado = 9});
  final double lado;
  @override
  Widget build(BuildContext context) => Container(
    width: 3,
    height: 3,
    margin: EdgeInsets.symmetric(horizontal: lado),
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: DefaultTextStyle.of(context).style.color!.withValues(alpha: .6),
    ),
  );
}

class FilmeCheio extends StatelessWidget {
  const FilmeCheio(this.e, this.loja, {super.key, this.vivo = false});
  final Evento e;
  final LojaCalendario loja;
  final bool vivo;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final larga = c.maxWidth >= 460, o = loja.obra(e);
      final dados = [
        if (o != null && o.dur != null && o.tipo.name == 'filme') duracaoTexto(o.dur!),
        if (o != null && o.genero.isNotEmpty) o.genero.first,
      ];
      const cinza = Color(0xff575d69);
      final tela = _tela(
        e,
        loja,
        Container(
          constraints: BoxConstraints(minHeight: larga ? 200 : 176),
          alignment: Alignment.bottomLeft,
          padding: EdgeInsets.all(larga ? 24 : 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TxtEquilibrado(
                e.titulo,
                figtree(larga ? 32 : 26, peso: 800, espaco: -.025, altura: 1.08, cor: branco),
                linhas: 3,
              ),
              if (dados.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 7),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final (i, d) in dados.indexed) ...[
                        if (i > 0) const Ponto(),
                        Txt(d, 14, linha: 17.5, peso: 500),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
      final local = e.texto('local'), formato = e.texto('formato');
      final onde = local.isEmpty && formato.isEmpty
          ? null
          : CampoBilhete(
              local.isNotEmpty ? (formato.isNotEmpty ? formato : 'Cinema') : 'Formato',
              local.isNotEmpty ? local : formato,
              apagado: cinza,
            );
      final campos = CampoBilhete.todos([
        ('Data', curtaData(e.d)),
        ('Sessão', horaTexto(e.h)),
        ('Sala', e.texto('sala')),
        ('Poltrona', e.texto('lugar')),
      ], cinza);
      final canhoto = Tinta(
        tintaForte,
        child: larga
            ? Padding(
                padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 20),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 18,
                  children: [
                    ?onde,
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 26,
                      children: [
                        for (var k = 0; k < 2; k++)
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 18,
                            children: [for (var i = k; i < campos.length; i += 2) campos[i]],
                          ),
                      ],
                    ),
                  ],
                ),
              )
            : Padding(
                padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
                child: GradeCampos([if (onde != null) (2, onde), for (final x in campos) (1, x)]),
              ),
      );
      Path fTela(Size z) => larga
          ? semFuros(caixaPath(Offset.zero & z, tl: 20, bl: 20), [for (final y in fileira(z.height, 14)) Offset(z.width, y)], 3.4)
          : semFuros(caixaPath(Offset.zero & z, tl: 20, tr: 20), [for (final x in fileira(z.width, 14)) Offset(x, z.height)], 3.4);
      Path fCanhoto(Size z) => larga
          ? semFuros(caixaPath(Offset.zero & z, tr: 20, br: 20), [for (final y in fileira(z.height, 14)) Offset(0, y)], 3.4)
          : semFuros(caixaPath(Offset.zero & z, bl: 20, br: 20), [for (final x in fileira(z.width, 14)) Offset(x, 0)], 3.4);
      final a = SombraBilhete(forma: fTela, chave: larga, child: PapelBilhete(forma: fTela, chave: larga, child: tela));
      final b = SombraBilhete(
        forma: fCanhoto,
        chave: larga,
        child: PapelBilhete(forma: fCanhoto, chave: larga, fundo: branco, child: canhoto),
      );
      // o canhoto se solta pela serrilha e a mola o traz de volta
      final solto = _Mola(
        ativa: vivo,
        rigidez: const Rigidez(150, 13),
        de: 0,
        v: 230,
        espera: 260,
        construtor: (m) => Movido(
          repinta: m,
          transforma: (z) => m.valor == 0
              ? null
              : matrizCss(
                  dx: larga ? m.valor : 0,
                  dy: larga ? 0 : m.valor,
                  graus: m.valor * (larga ? .22 : -.12),
                  centro: z.center(Offset.zero),
                ),
          child: b,
        ),
      );
      return larga
          ? LadoALado(larguraMax: 210, esquerda: a, direita: solto)
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, solto]);
    },
  );
}

class SombraBilhete extends StatelessWidget {
  const SombraBilhete({super.key, required this.forma, required this.chave, required this.child});
  final Path Function(Size) forma;
  final Object chave;
  final Widget child;
  @override
  Widget build(BuildContext context) => comSombra(forma, chave, child);
}

/// Toca uma mola uma vez, quando o cartão nasce [ativa].
class _Mola extends StatefulWidget {
  const _Mola({
    required this.ativa,
    required this.rigidez,
    required this.de,
    this.v = 0,
    this.espera = 0,
    this.eps = .1,
    required this.construtor,
  });
  final bool ativa;
  final Rigidez rigidez;
  final double de, v, espera, eps;
  final Widget Function(Mola) construtor;
  @override
  State<_Mola> createState() => _MolaState();
}

class _MolaState extends State<_Mola> {
  late final _m = Mola([0], rigidez: widget.rigidez, eps: widget.eps);
  bool _foi = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_foi) return;
    _foi = true;
    if (!widget.ativa || calmo(context)) return;
    _m.x[0] = widget.de;
    _m.visto[0] = widget.de;
    _m.vai([0], v: [widget.v], espera: widget.espera);
  }

  @override
  void dispose() {
    _m.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.construtor(_m);
}

/// `text-wrap:balance`: as linhas saem parecidas, sem aumentar quantas são.
class TxtEquilibrado extends StatelessWidget {
  const TxtEquilibrado(this.texto, this.estilo, {super.key, this.linhas});
  final String texto;
  final TextStyle estilo;
  final int? linhas;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final p = TextPainter(
        text: TextSpan(text: texto, style: estilo),
        textDirection: TextDirection.ltr,
        maxLines: linhas,
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: c.maxWidth);
      var w = c.maxWidth;
      final n = p.computeLineMetrics().length;
      if (n > 1 && w.isFinite && !p.didExceedMaxLines) {
        var a = w / 2, b = w;
        while (b - a > 1) {
          final m = (a + b) / 2;
          p.layout(maxWidth: m);
          p.computeLineMetrics().length > n || p.didExceedMaxLines ? a = m : b = m;
        }
        w = b.ceilToDouble();
      }
      p.dispose();
      return ConstrainedBox(
        constraints: BoxConstraints(maxWidth: w),
        child: Text(texto, style: estilo, maxLines: linhas, overflow: TextOverflow.ellipsis),
      );
    },
  );
}

// ---- show: cor cheia, nome do tamanho do cartaz e a onda no lugar das barras

/// Letras por linha se o nome quebrar em até duas: dá o corpo do texto.
int _letras(String t) {
  final p = t.split(RegExp(r'\s+')), tot = t.length;
  if (p.length < 2) return math.max(5, tot);
  var m = tot, a = 0;
  for (var i = 0; i < p.length; i++) {
    a += p[i].length + (i > 0 ? 1 : 0);
    if (i < p.length - 1) m = math.min(m, math.max(a, tot - a - 1));
  }
  return math.max(5, m);
}

/// A onda sai do id da página: a mesma página, a mesma onda.
class Onda extends StatelessWidget {
  const Onda(this.e, {super.key, required this.quantas, required this.altura, required this.barra, required this.cor, this.vivo = false});
  final Evento e;
  final int quantas;
  final double altura, barra;
  final Color cor;
  final bool vivo;

  @override
  Widget build(BuildContext context) {
    var s = 7;
    for (final c in (e.nid ?? e.id).codeUnits) {
      s = (s * 31 + c) % 9973;
    }
    final f = s % 6;
    final alturas = [
      for (var i = 0; i < quantas; i++)
        () {
          s = (s * 137 + 211) % 9973;
          final env = .52 + .3 * math.sin(i * .37 + f) + .18 * math.sin(i * .11 + f * 2);
          return (math.max(.1, env * (.45 + .55 * s / 9973)) * 100).round() / 100;
        }(),
    ];
    // vibra como corda puxada e sossega
    return ExcludeSemantics(
      child: _Mola(
        ativa: vivo,
        rigidez: const Rigidez(210, 7),
        de: 1,
        espera: 120,
        eps: .006,
        construtor: (m) => SizedBox(
          height: altura,
          width: double.infinity,
          child: CustomPaint(
            painter: Pinta((c, z) {
              final n = math.min(quantas, ((z.width + 3) / (barra + 3)).floor());
              if (n < 1) return;
              final vao = n > 1 ? (z.width - n * barra) / (n - 1) : 0, p = Paint()..color = cor.withValues(alpha: .62);
              for (var i = 0; i < n; i++) {
                final k = m.valor == 0 ? 1.0 : math.max(.15, 1 + m.valor * math.sin(i * .5) * .8);
                final h = math.min(z.height * alturas[i] * k, z.height);
                c.drawRRect(
                  RRect.fromRectAndRadius(
                    Rect.fromLTWH(i * (barra + vao), (z.height - h) / 2, barra, h),
                    Radius.circular(barra / 2),
                  ),
                  p,
                );
              }
            }, (e.id, cor), repaint: m),
          ),
        ),
      ),
    );
  }
}

/// Serrilha nos dois lados: pontas a cada [passo].
Path _serrilha(Size z, double passo) {
  final n = math.max(1, (z.height / passo).round()), h = z.height / n, d = passo / 2, w = z.width;
  final p = Path()..moveTo(d, 0);
  for (var i = 0; i < n; i++) {
    p
      ..lineTo(0, (i + .5) * h)
      ..lineTo(d, (i + 1) * h);
  }
  p.lineTo(w - d, z.height);
  for (var i = n - 1; i >= 0; i--) {
    p
      ..lineTo(w, (i + .5) * h)
      ..lineTo(w - d, i * h);
  }
  return p..close();
}

class ShowBloco extends StatelessWidget {
  const ShowBloco(this.e, {super.key});
  final Evento e;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, c) {
      final w = c.maxWidth, h = c.maxHeight, raso = h < 40, baixo = h < 64, fino = w <= 92;
      final (forte, sobre) = corForte(tonsDaCor(e.cor).cheia);
      final a = nomeArtista(e), alto = h >= 110, grande = alto && w >= 170;
      final f = alto
          ? (.82 * w / (_letras(a) * .56)).clamp(14.0, 40.0)
          : (raso || baixo || fino ? 13.0 : 14.0);
      final est = figtree(f, peso: alto ? 900 : 800, espaco: -.02, altura: alto ? 1 : 1.2, cor: sobre);
      final nome = alto
          ? TxtEquilibrado(a, est, linhas: 4)
          : Text(a, style: est, maxLines: baixo ? 1 : 2, overflow: TextOverflow.ellipsis);
      final hora = e.dia ? null : horasBilhete(e, w > 120 && !(raso && w <= 220));
      final local = e.texto('local');
      final texto = Padding(
        padding: raso
            ? EdgeInsets.symmetric(horizontal: fino ? 7 : 9)
            : grande
            ? const EdgeInsets.fromLTRB(14, 12, 14, 0)
            : EdgeInsets.fromLTRB(fino ? 7 : 10, baixo ? 0 : (h >= 96 ? 10 : 8), fino ? 6 : 10, 0),
        child: raso
            ? Row(spacing: 8, children: [Expanded(child: nome), if (hora != null && w > 140) hora])
            : Column(
                mainAxisSize: baixo ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: baixo ? 0 : 3,
                children: [
                  nome,
                  ?hora,
                  if (local.isNotEmpty && h >= 140 && w >= 93) Txt(local, 13, linha: 15.6, peso: 500, linhas: 1),
                ],
              ),
      );
      return PapelBilhete(
        chave: (alto, raso),
        forma: (z) => alto
            ? _serrilha(z, 7)
            : (Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & z, Radius.circular(raso ? 8 : 12)))),
        fundo: forte,
        child: Tinta(
          sobre,
          child: baixo
              ? Center(child: texto)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Flexible(flex: 0, child: ClipRect(child: texto)),
                    if (alto)
                      Expanded(
                        child: LayoutBuilder(
                          builder: (_, r) => r.maxHeight < 46
                              ? const SizedBox()
                              : Padding(
                                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                                  child: Align(
                                    alignment: Alignment.bottomCenter,
                                    child: Onda(e, quantas: 72, altura: 26, barra: 3, cor: sobre),
                                  ),
                                ),
                        ),
                      ),
                  ],
                ),
        ),
      );
    },
  );
}

class ShowCheio extends StatelessWidget {
  const ShowCheio(this.e, {super.key, this.vivo = false});
  final Evento e;
  final bool vivo;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, c) {
      final (forte, sobre) = corForte(tonsDaCor(e.cor).cheia);
      final w = c.maxWidth, a = nomeArtista(e);
      final onde = [if (e.titulo != a) e.titulo, if (e.texto('local').isNotEmpty) e.texto('local')];
      final campos = CampoBilhete.todos([
        ('Portões', horaTexto(e.texto('portoes'))),
        ('Show', horaTexto(e.h)),
        ('Setor', e.texto('setor')),
        ('Data', curtaData(e.d)),
      ]);
      Path forma(Size z) => _serrilha(z, 12);
      return comSombra(
        forma,
        0,
        PapelBilhete(
          forma: forma,
          chave: 0,
          fundo: forte,
          child: Tinta(
            sobre,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, 26, 28, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TxtEquilibrado(
                    a,
                    figtree((.82 * w / (_letras(a) * .56)).clamp(28, 66), peso: 900, altura: .94, espaco: -.045, cor: sobre),
                  ),
                  if (onde.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: w <= 379
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [for (final t in onde) Txt(t, 15, linha: 20.25, peso: 500)],
                            )
                          : Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                for (final (i, t) in onde.indexed) ...[
                                  if (i > 0) const Ponto(),
                                  Txt(t, 15, linha: 20.25, peso: 500),
                                ],
                              ],
                            ),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Onda(e, quantas: 84, altura: 40, barra: 4, cor: sobre, vivo: vivo),
                  ),
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(alignment: WrapAlignment.spaceBetween, spacing: 18, runSpacing: 14, children: campos),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

// ---- lançamento: sem papel e sem cor de evento. Não é um compromisso

class LancamentoBloco extends StatelessWidget {
  const LancamentoBloco(this.e, this.loja, {super.key});
  final Evento e;
  final LojaCalendario loja;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, c) {
      final o = loja.obra(e), baixo = c.maxHeight < 64;
      return Container(
        padding: baixo ? const EdgeInsets.symmetric(horizontal: 6) : const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: const Color.fromRGBO(255, 255, 255, .55),
          border: Border.all(color: const Color.fromRGBO(22, 24, 29, .1)),
          borderRadius: BorderRadius.circular(baixo ? 8 : 12),
        ),
        child: Row(
          crossAxisAlignment: baixo ? CrossAxisAlignment.center : CrossAxisAlignment.start,
          spacing: 8,
          children: [
            if (o != null)
              SizedBox(width: baixo ? 14 : 32, height: baixo ? 21 : 48, child: Capa(o, raio: baixo ? 3 : 5))
            else
              Icone(e.t.icone, tamanho: 16, cor: const Color(0xff4b515e)),
            Expanded(
              child: Txt(e.titulo, baixo ? 13 : 14, linha: 17, peso: 600, cor: const Color(0xff4b515e), linhas: baixo ? 1 : 3),
            ),
          ],
        ),
      );
    },
  );
}

class LancamentoCheio extends StatelessWidget {
  const LancamentoCheio(this.e, this.loja, {super.key});
  final Evento e;
  final LojaCalendario loja;
  @override
  Widget build(BuildContext context) {
    final o = loja.obra(e);
    final dados = [if ((e.txt ?? '').isNotEmpty) e.txt!, if (o != null && o.onde.isNotEmpty) o.onde.first];
    const cinza = Color(0xff575d69);
    return LayoutBuilder(
      builder: (_, c) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color.fromRGBO(22, 24, 29, .1)),
        ),
        child: Row(
          spacing: 14,
          children: [
            if (o != null)
              SizedBox(width: 44, height: 66, child: Capa(o, raio: 7))
            else
              Icone(e.t.icone, tamanho: 16, cor: tintaForte),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Txt(e.titulo, 16, linha: 19.2, peso: 600, cor: tintaForte),
                  const SizedBox(height: 4),
                  Tinta(
                    cinza,
                    child: c.maxWidth <= 399
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [for (final d in dados) Txt(d, 14, linha: 18.2)],
                          )
                        : Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              for (final (i, d) in dados.indexed) ...[
                                if (i > 0) const Ponto(lado: 7),
                                Txt(d, 14, linha: 18.2),
                              ],
                            ],
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
