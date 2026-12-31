import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'arranjos.dart';
import 'base.dart';

// ---- o que viagem, filme e show dividem

double _luz(Color c) {
  double f(double x) => x <= .03928 ? x / 12.92 : math.pow((x + .055) / 1.055, 2.4).toDouble();
  return f(c.r) * .2126 + f(c.g) * .7152 + f(c.b) * .0722;
}

final _fortes = <Color, (Color, Color)>{};

/// A cor cheia escurecida só até o branco se ler em cima. Cor muito clara fica
/// como é e leva tinta escura. Devolve (fundo, tinta).
(Color, Color) corForte(Color c) => _fortes[c] ??= () {
  if (_luz(c) > .4) return (c, const Color(0xff1d1a14));
  Color com(double k) => Color.lerp(c, const Color(0xff121022), k)!;
  var k = 0.0;
  while (k < .9 && 1.05 / (_luz(com(k)) + .05) < 5.2) {
    k += .03;
  }
  return (com(k), branco);
}();

/// Nome pequeno e valor forte embaixo.
class CampoBilhete extends StatelessWidget {
  const CampoBilhete(this.nome, this.valor, {super.key, this.apagado});
  final String nome, valor;
  final Color? apagado;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    spacing: 4,
    children: [
      Txt(nome, 13, linha: 13, peso: 500, cor: apagado, linhas: 1),
      Txt(valor, 16, linha: 17, peso: 700, espaco: -.01, linhas: 1, iguais: true),
    ],
  );

  static List<CampoBilhete> todos(List<(String, String)> l, [Color? apagado]) => [
    for (final (n, v) in l)
      if (v.isNotEmpty) CampoBilhete(n, v, apagado: apagado),
  ];
}

/// Fileira que mostra só o que cabe inteiro na primeira linha.
class SoAPrimeiraLinha extends StatelessWidget {
  const SoAPrimeiraLinha({super.key, required this.altura, required this.vao, required this.children, this.espalha = false});
  final double altura, vao;
  final List<Widget> children;
  final bool espalha;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: altura,
    child: ClipRect(
      child: OverflowBox(
        alignment: Alignment.topLeft,
        minHeight: 0,
        maxHeight: double.infinity,
        child: Wrap(
          spacing: vao,
          runSpacing: 20,
          alignment: espalha ? WrapAlignment.spaceBetween : WrapAlignment.start,
          children: children,
        ),
      ),
    ),
  );
}

/// `9h` e, se couber, `às 10h`.
Widget horasBilhete(Evento e, bool comFim) =>
    Txt(comFim && e.hf != null ? '${horaTexto(e.h)} às ${horaTexto(e.hf)}' : horaTexto(e.h), 13, linha: 15.6, peso: 500, linhas: 1, iguais: true);

/// Colunas de campos: 1,25 para a primeira e 1 para as outras duas. O primeiro
/// número de cada item diz quantas colunas ele ocupa.
class GradeCampos extends StatelessWidget {
  const GradeCampos(this.itens, {super.key});
  final List<(int, Widget)> itens;
  @override
  Widget build(BuildContext context) {
    final linhas = <List<(int, Widget)>>[[]];
    var usa = 0;
    for (final i in itens) {
      if (usa + i.$1 > 3) {
        linhas.add([]);
        usa = 0;
      }
      linhas.last.add(i);
      usa += i.$1;
    }
    return LayoutBuilder(
      builder: (_, c) {
        final fr = (c.maxWidth - 28) / 3.25;
        double larg(int col, int n) {
          var w = 0.0;
          for (var k = col; k < col + n; k++) {
            w += k == 0 ? fr * 1.25 : fr;
          }
          return w + (n - 1) * 14;
        }

        return Column(
          spacing: 15,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final l in linhas)
              if (l.isNotEmpty)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 14,
                  children: [
                    for (final (i, x) in l.indexed)
                      SizedBox(width: math.max(0, larg(l.take(i).fold(0, (s, y) => s + y.$1), x.$1)), child: x.$2),
                  ],
                ),
          ],
        );
      },
    );
  }
}

const sombrasBilhete = [(.3, .6, 0.0), (.06, 1.5, 1.0), (.1, 16.0, 8.0)];

/// Um pedaço de bilhete: recortado de verdade, com a sombra por fora.
class PapelBilhete extends StatelessWidget {
  const PapelBilhete({super.key, required this.forma, required this.chave, this.fundo, required this.child});
  final Path Function(Size) forma;
  final Object chave;
  final Color? fundo;
  final Widget child;
  @override
  Widget build(BuildContext context) => ClipPath(
    clipper: Corta(forma, chave),
    child: fundo == null ? child : ColoredBox(color: fundo!, child: child),
  );
}

/// A sombra do bilhete inteiro, pela forma dos pedaços juntos.
Widget comSombra(Path Function(Size) forma, Object chave, Widget child) => CustomPaint(
  painter: Pinta((c, z) => sombraForma(c, forma(z), sombrasBilhete, const Color(0xff282e46)), chave),
  child: child,
);

// ---- viagem

const _av1 =
    'M5.6 12.2 2.3 3.9C2 3.1 2.5 2.3 3.4 2.3h1.9c.9 0 1.7.4 2.3 1.1l6.3 7.2H31.5c6.7 0 12.3 2.4 14.1 5.6.8 1.6-.8 3.1-4.6 3.1H13.3c-3.6 0-6.3-2.5-7.7-7.1z';
const _av2 = 'M30.5 15.4 20.8 27.3c-.6.8-1.5 1.2-2.5 1.2h-1.9c-.9 0-1.4-.8-1.2-1.6l3.3-11.5z';
const _av3 = 'M27.8 10.6 20.9 4.3c-.6-.5-1.3-.8-2.1-.8h-1.2c-.8 0-1.2.7-1 1.4l1.9 5.7z';

/// O aviãozinho de perfil, com o nariz para a direita.
void pintaAviaozinho(Canvas c, Size z, Color cor, double graus) {
  final k = math.min(z.width / 48, z.height / 31), p = Paint()..color = cor;
  c
    ..save()
    ..translate(z.width / 2, z.height / 2)
    ..rotate(graus * math.pi / 180)
    ..scale(k)
    ..translate(-24, -15.5)
    ..drawPath(caminhoSvg(_av1), p)
    ..drawPath(caminhoSvg(_av2), p)
    ..drawPath(caminhoSvg(_av3), Paint()..color = cor.withValues(alpha: cor.a * .55))
    ..restore();
}

Widget _aviaozinho(double t, Color cor, double graus) =>
    CustomPaint(size: Size(t, (t * .64).roundToDouble()), painter: Pinta((c, z) => pintaAviaozinho(c, z, cor, graus), (cor, graus)));

final _acentos = RegExp('[áàâãäéèêëíìîïóòôõöúùûüçñÁÀÂÃÉÊÍÓÔÕÚÇ]');
const _semAc = {
  'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'í': 'i', 'ì': 'i', //
  'î': 'i', 'ï': 'i', 'ó': 'o', 'ò': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u', //
  'ç': 'c', 'ñ': 'n',
};
String _sem(String s) => s.replaceAllMapped(_acentos, (m) => _semAc[m[0]!.toLowerCase()] ?? m[0]!);

/// Uma perna da viagem: de onde sai, onde chega e os dados do voo.
class Rota {
  Rota(this.e) {
    final a = (e.texto('de'), e.texto('deSigla'));
    final t = e.titulo.replaceFirst(
      RegExp(r'^(viagem|voo|ida)(\s+(para|pra|a|ao|de))?\s+', caseSensitive: false),
      '',
    );
    final b = (
      e.texto('para').isNotEmpty ? e.texto('para') : (e.texto('paraSigla').isNotEmpty ? '' : t),
      e.texto('paraSigla'),
    );
    String sigla((String, String) x) {
      if (x.$2.isNotEmpty) return x.$2.toUpperCase();
      final l = _sem(x.$1).replaceAll(RegExp('[^a-zA-Z]'), '');
      return l.substring(0, math.min(3, l.length)).toUpperCase();
    }

    volta = e.perna == 'volta';
    final (o, d) = volta ? (b, a) : (a, b);
    deCidade = o.$1;
    deSigla = sigla(o);
    paraCidade = d.$1;
    paraSigla = sigla(d);
    dura = e.h != null && e.hf != null ? (minutos(e.hf) - e.ini + 1440) % 1440 : 0;
  }
  final Evento e;
  late final bool volta;
  late final String deCidade, deSigla, paraCidade, paraSigla;
  late final int dura;

  bool get temSiglas => deSigla.isNotEmpty && paraSigla.isNotEmpty;
  bool get vira => dura > 0 && e.ini + dura >= 1440;
  String _k(String k) => e.texto(volta ? '${k}Volta' : k);
  String get voo => _k('voo');
  String get assento => _k('assento');
  String get portao => _k('portao');
  String get destino => volta && paraSigla.isEmpty
      ? 'Volta de ${deCidade.isNotEmpty ? deCidade : deSigla}'
      : paraCidade.isNotEmpty
      ? paraCidade
      : paraSigla.isNotEmpty
      ? paraSigla
      : 'Viagem';
  String get fala => [
    'Voo',
    if (deSigla.isNotEmpty) 'de ${deCidade.isNotEmpty ? deCidade : deSigla}',
    if (paraSigla.isNotEmpty) 'para ${paraCidade.isNotEmpty ? paraCidade : paraSigla}',
    if (e.h != null) 'às ${horaTexto(e.h)}',
  ].join(' ');
}

/// O céu: em cima e embaixo.
(Color, Color) ceuDe(Evento e) {
  final c = tonsCartao(e.cor).cheia;
  return e.perna == 'volta'
      ? (mescla(c, const Color(0xff33218f), .46), mescla(c, const Color(0xff8f7bf2), .56))
      : (mescla(c, const Color(0xff06246e), .74), mescla(c, const Color(0xff1ea2ee), .62));
}

/// As cenas do avião em 3D, por `volta`.
Map<bool, ImageProvider> avioes = const {
  false: AssetImage('lib/secoes/calendario/arte/aviao_ida.webp'),
  true: AssetImage('lib/secoes/calendario/arte/aviao_volta.webp'),
};

Widget _imagemAviao(bool volta, BoxFit fit) => Image(
  image: avioes[volta]!,
  fit: fit,
  gaplessPlayback: true,
  filterQuality: FilterQuality.medium,
  excludeFromSemantics: true,
  errorBuilder: (_, _, _) => const SizedBox.expand(),
);

ui.Image? _grao;

/// O granulado do céu, feito uma vez.
ui.Image _granulado() => _grao ??= () {
  final r = math.Random(7), g = ui.PictureRecorder(), c = Canvas(g);
  final baldes = List.generate(8, (_) => <Offset>[]);
  for (var y = 0; y < 160; y++) {
    for (var x = 0; x < 160; x++) {
      final v = (r.nextDouble() + r.nextDouble() + r.nextDouble()) / 3;
      final a = .9 * v - .36;
      if (a > 0) baldes[(a * 14).floor().clamp(0, 7)].add(Offset(x + .5, y + .5));
    }
  }
  for (final (i, b) in baldes.indexed) {
    c.drawPoints(
      ui.PointMode.points,
      b,
      Paint()
        ..strokeWidth = 1
        ..color = Color.fromRGBO(255, 255, 255, (i + .5) / 14),
    );
  }
  return g.endRecording().toImageSync(160, 160);
}();

void _pintaCeu(Canvas c, Size z, Color a, Color b) {
  final r = Offset.zero & z;
  c
    ..drawRect(r, Paint()..shader = ui.Gradient.linear(r.topCenter, r.bottomCenter, [a, b]))
    ..drawRect(
      r,
      Paint()
        ..color = const Color.fromRGBO(0, 0, 0, .34)
        ..shader = ui.ImageShader(_granulado(), TileMode.repeated, TileMode.repeated, Matrix4.identity().storage),
    );
}

class ViagemBloco extends StatelessWidget {
  const ViagemBloco(this.e, {super.key});
  final Evento e;

  @override
  Widget build(BuildContext context) {
    final r = Rota(e);
    final (ce, cb) = ceuDe(e);
    return Semantics(
      label: r.fala,
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (_, c) {
          final w = c.maxWidth, h = c.maxHeight;
          final raso = h < 40, meio = h >= 40 && h < 64, grande = h >= 110 && w >= 170, fino = w <= 92;
          final campos = CampoBilhete.todos([('Assento', r.assento), ('Portão', r.portao), ('Voo', r.voo)]);
          final pe = campos.isNotEmpty && h >= 150 && w >= 104, alto = h >= 96;
          final fonte = grande ? 16.0 : (raso || meio || fino ? 13.0 : 14.0), sg = grande ? 20.0 : fonte;
          Widget sigla(String s) =>
              Txt(s, sg, linha: grande ? 20 : fonte * 1.2, peso: 700, espaco: grande ? -.02 : 0, linhas: 1);
          final vao = fino ? 4.0 : 5.0;
          final tre = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (r.temSiglas) ...[
                if (!fino) ...[sigla(r.deSigla), SizedBox(width: vao)],
                if (!alto) ...[
                  _aviaozinho(15, const Color(0xffff8a66), r.volta ? 24 : -24),
                  SizedBox(width: vao),
                ] else if (!fino) ...[
                  CustomPaint(
                    size: const Size(13, 10),
                    painter: Pinta((c, _) => svg(c, 'M1 5h11M8.5 1.5 12 5 8.5 8.5', branco, traco: 1.8), 0),
                  ),
                  SizedBox(width: vao),
                ],
                Flexible(child: sigla(r.paraSigla)),
              ] else ...[
                if (!alto) ...[_aviaozinho(16, const Color(0xffff8a66), r.volta ? 24 : -24), SizedBox(width: vao)],
                Flexible(child: Txt(r.destino, fonte, linha: fonte * 1.2, peso: 700, linhas: 1)),
              ],
            ],
          );
          final hora = e.dia ? null : horasBilhete(e, w > 120 && !(raso && w <= 220));
          final texto = Padding(
            padding: raso
                ? EdgeInsets.symmetric(horizontal: fino ? 7 : 9)
                : grande
                ? const EdgeInsets.symmetric(horizontal: 14, vertical: 12)
                : EdgeInsets.fromLTRB(fino ? 7 : 10, meio ? 0 : (alto ? 10 : 8), fino ? 6 : 10, meio ? 0 : 8),
            child: raso
                ? Row(
                    spacing: 8,
                    children: [Expanded(child: tre), if (hora != null && w > 140) hora],
                  )
                : Column(
                    mainAxisSize: meio ? MainAxisSize.max : MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: meio ? 0 : 3,
                    children: [tre, ?hora],
                  ),
          );
          return PapelBilhete(
            chave: (pe, raso),
            forma: (z) => semFuros(
              Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & z, Radius.circular(raso ? 8 : 12))),
              [if (pe) Offset(0, z.height - 53), if (pe) Offset(z.width, z.height - 53)],
              5.8,
            ),
            child: Tinta(
              branco,
              child: CustomPaint(
                painter: Pinta((c, z) {
                  _pintaCeu(c, z, ce, mescla(cb, ce, .34));
                  if (pe) pontilha(c, 10, z.width - 10, z.height - 53 + 1.2, const Color.fromRGBO(255, 255, 255, .75));
                }, (ce, cb, pe)),
                child: raso || meio
                    ? Center(child: texto)
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (alto) texto else Flexible(child: ClipRect(child: texto)),
                          if (alto) Expanded(child: _imagemAviao(r.volta, w >= 150 ? BoxFit.contain : BoxFit.cover)),
                          if (pe)
                            Padding(
                              padding: EdgeInsets.fromLTRB(grande ? 14 : 10, 10, 10, 9),
                              child: SoAPrimeiraLinha(altura: 34, vao: grande ? 18 : 13, children: campos),
                            ),
                        ],
                      ),
              ),
            ),
          );
        },
      ),
    );
  }
}

const _cinza = Color(0xff575d69);

class ViagemCheia extends StatelessWidget {
  const ViagemCheia(this.e, {super.key, this.vivo = false});
  final Evento e;
  final bool vivo;

  Widget _ponta(String s, String cidade, String? h, bool mais, double t, bool dir) {
    if (s.isEmpty) return const SizedBox();
    return Column(
      crossAxisAlignment: dir ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Txt(s, t, linha: t * .9, peso: 800, espaco: -.035, linhas: 1),
        if (cidade.isNotEmpty && _sem(cidade).toUpperCase() != s)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Txt(cidade, 14, linha: 16.8, peso: 500, cor: _cinza, linhas: 1),
          ),
        if (h != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Txt(horaTexto(h), 17, linha: 21.25, peso: 700, iguais: true),
                if (mais) const Padding(padding: EdgeInsets.only(left: 3), child: Txt('+1', 13, linha: 13, peso: 600)),
              ],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = Rota(e), t = tonsCartao(e.cor), nome = e.titulo;
    String igual(String x) => _sem(x).toLowerCase();
    final repete =
        [r.deCidade, r.paraCidade].any((c) => c.isNotEmpty && igual(c) == igual(nome)) ||
        (e.texto('para').isEmpty && e.texto('paraSigla').isEmpty);
    return Semantics(
      label: r.fala,
      container: true,
      child: LayoutBuilder(
        builder: (_, c) {
          final w = c.maxWidth, larga = w >= 620, media = w >= 420 && !larga, sg = media ? 46.0 : 38.0;
          final trajeto = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            spacing: 12,
            children: [
              Flexible(flex: 0, child: _ponta(r.deSigla, r.deCidade, e.h, false, sg, false)),
              if (r.temSiglas)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(top: media ? 14 : 10),
                    child: CustomPaint(
                      painter: Pinta((c, z) {
                        final m = z.width / 2;
                        for (final x in fileira(z.width, 7)) {
                          if ((x - m).abs() > 19) c.drawCircle(Offset(x, 7.2), 1.2, Paint()..color = t.cheia);
                        }
                      }, t.cheia),
                      child: Column(
                        spacing: 9,
                        children: [
                          _aviaozinho(22, t.cheia, r.volta ? 16 : -16),
                          if (r.dura > 0) Txt(duracaoTexto(r.dura), 14, linha: 16.8, peso: 500, cor: _cinza, linhas: 1),
                        ],
                      ),
                    ),
                  ),
                ),
              Flexible(flex: 0, child: _ponta(r.paraSigla, r.paraCidade, e.hf, r.vira, sg, r.deSigla.isNotEmpty)),
            ],
          );
          final topo = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!repete && nome.isNotEmpty)
                Padding(padding: const EdgeInsets.only(bottom: 11), child: Txt(nome, 16, linha: 20, peso: 700)),
              trajeto,
            ],
          );
          final campos = CampoBilhete.todos([
            ('Voo', r.voo),
            ('Assento', r.assento),
            ('Portão', r.portao),
            ('Data', curtaData(e.d)),
            if (r.deSigla.isEmpty) ('Saída', horaTexto(e.h)),
          ], _cinza);
          final loc = CampoBilhete.todos([('Localizador', e.texto('localizador'))], _cinza);
          final canhoto = Tinta(
            tintaForte,
            child: Padding(
              padding: larga ? const EdgeInsets.symmetric(horizontal: 24, vertical: 22) : const EdgeInsets.fromLTRB(20, 19, 20, 20),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                spacing: 15,
                children: [
                  topo,
                  if (media)
                    Wrap(alignment: WrapAlignment.spaceBetween, spacing: 14, runSpacing: 15, children: [...campos, ...loc])
                  else if (larga)
                    _colunas(campos, loc)
                  else
                    GradeCampos([for (final x in campos) (1, x), for (final x in loc) (2, x)]),
                ],
              ),
            ),
          );
          final cena = _CenaVoo(e, vivo: vivo, larga: larga);
          Path formaCena(Size z) => larga
              ? semFuros(
                  caixaPath(Offset.zero & z, tl: 20, bl: 20),
                  [Offset(z.width, 0), Offset(z.width, z.height)],
                  8.8,
                )
              : semFuros(caixaPath(Offset.zero & z, tl: 20, tr: 20), [Offset(0, z.height), Offset(z.width, z.height)], 8.8);
          Path formaCanhoto(Size z) {
            final p = larga
                ? semFuros(caixaPath(Offset.zero & z, tr: 20, br: 20), [Offset.zero, Offset(0, z.height)], 8.8)
                : semFuros(caixaPath(Offset.zero & z, bl: 20, br: 20), [Offset.zero, Offset(z.width, 0)], 8.8);
            // os tracinhos do picote também são furos
            final f = Path(), fim = larga ? z.height : z.width;
            for (var x = 0.0; x < fim; x += 10) {
              f.addRect(larga ? Rect.fromLTWH(-1, x, 2.6, 5) : Rect.fromLTWH(x, -1, 5, 2.6));
            }
            return Path.combine(PathOperation.difference, p, f);
          }

          final a = PapelBilhete(forma: formaCena, chave: larga, child: cena);
          final b = PapelBilhete(forma: formaCanhoto, chave: larga, fundo: branco, child: canhoto);
          return comSombra(
            (z) => larga
                ? Path.combine(
                    PathOperation.union,
                    formaCena(Size(z.width - 300, z.height)),
                    formaCanhoto(Size(300, z.height)).shift(Offset(z.width - 300, 0)),
                  )
                : Path.combine(
                    PathOperation.union,
                    formaCena(Size(z.width, z.width / 2)),
                    formaCanhoto(Size(z.width, z.height - z.width / 2)).shift(Offset(0, z.width / 2)),
                  ),
            larga,
            larga
                ? LadoALado(larguraMax: 300, fixa: true, esquerda: a, direita: b)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [AspectRatio(aspectRatio: 2, child: a), b],
                  ),
          );
        },
      ),
    );
  }

  /// Três colunas da largura do que há nelas; o localizador atravessa duas.
  Widget _colunas(List<Widget> campos, List<Widget> loc) {
    final cols = [<Widget>[], <Widget>[], <Widget>[]];
    for (final (i, x) in campos.indexed) {
      cols[i % 3].add(x);
    }
    final i = campos.length % 3;
    if (loc.isNotEmpty) {
      cols[i == 2 ? 0 : i].add(SizedBox(width: 0, height: 34.6, child: OverflowBox(maxWidth: 160, alignment: Alignment.topLeft, child: loc.first)));
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final c in cols)
          if (c.isNotEmpty) Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 15, children: c),
      ],
    );
  }
}

/// O céu com o avião. Ele entra voando a primeira vez que o cartão aparece e
/// de novo quando o ponteiro chega.
class _CenaVoo extends StatefulWidget {
  const _CenaVoo(this.e, {required this.vivo, required this.larga});
  final Evento e;
  final bool vivo, larga;
  @override
  State<_CenaVoo> createState() => _CenaVooState();
}

class _CenaVooState extends State<_CenaVoo> with SingleTickerProviderStateMixin {
  static final _viu = <String>{};
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 1), value: 1);
  bool _nasceu = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_nasceu) return;
    _nasceu = true;
    if (!calmo(context) && (widget.vivo || _viu.add(widget.e.id))) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (ce, cb) = ceuDe(widget.e);
    final volta = widget.e.perna == 'volta';
    final (x0, dx, dy, ds) = volta ? (-.513, .22, -.48, 1.06) : (-.425, -.19, .47, .94);
    return MouseRegion(
      opaque: false,
      onEnter: (_) {
        if (!_c.isAnimating && !calmo(context)) _c.forward(from: 0);
      },
      child: CustomPaint(
        painter: Pinta((c, z) => _pintaCeu(c, z, ce, cb), (ce, cb)),
        child: ClipRect(
          child: LayoutBuilder(
            builder: (_, c) {
              final h = c.maxHeight.isFinite ? c.maxHeight : math.max(c.minHeight, c.maxWidth / 2);
              final w = math.max(c.maxWidth, h * 2);
              return AnimatedBuilder(
                animation: _c,
                builder: (_, filho) {
                  final p = 1 - const Cubic(.33, .45, .25, 1).transform(_c.value);
                  return Transform(
                    transform: Matrix4.translationValues(c.maxWidth / 2 + w * (x0 + dx * p), h * dy * p, 0)
                      ..translateByDouble(w / 2, h / 2, 0, 1)
                      ..scaleByDouble(1 + (ds - 1) * p, 1 + (ds - 1) * p, 1, 1)
                      ..translateByDouble(-w / 2, -h / 2, 0, 1),
                    child: filho,
                  );
                },
                child: SizedBox(
                  height: h,
                  child: OverflowBox(
                    alignment: Alignment.topLeft,
                    minWidth: w,
                    maxWidth: w,
                    minHeight: h,
                    maxHeight: h,
                    child: _imagemAviao(volta, BoxFit.cover),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

String nomeArtista(Evento e) => e.texto('artista').isNotEmpty ? e.texto('artista') : e.titulo;
