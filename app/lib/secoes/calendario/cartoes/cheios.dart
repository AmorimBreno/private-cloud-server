import 'package:flutter/services.dart';
import 'dart:io';

import 'package:flutter/widgets.dart';

import '../../anotacoes/pecas.dart' show FotoNota;

import 'base.dart';
import 'desenhos.dart';
import 'linhas.dart' show corPostit, papelPostit;

// ---- peças dos cartões cheios

TextStyle estiloTitulo(Evento e, {Color? cor}) => figtree(
  17,
  peso: e.feito ? 600 : 700,
  altura: 22 / 17,
  espaco: -.012,
  cor: cor ?? (e.feito ? const Color(0xff4d525e) : tintaForte),
);

const _semRisco = {'reuniao', 'evento', 'conta', 'aniversario', 'restaurante', 'consulta', 'encomenda'};

class Titulo17 extends StatelessWidget {
  const Titulo17(this.e, {super.key, this.cor});
  final Evento e;
  final Color? cor;
  @override
  Widget build(BuildContext context) =>
      Riscado(e.titulo, estiloTitulo(e, cor: cor), riscado: e.feito && !_semRisco.contains(e.tipo));
}

/// Título, a linha de baixo e, onde há, a caixa de concluir.
class Cabeca extends StatelessWidget {
  const Cabeca(this.e, this.sub, {super.key, this.loja, this.cor, this.vao = 12});
  final Evento e;
  final String sub;

  /// Com ela vem a caixa de concluir.
  final LojaCalendario? loja;
  final Color? cor;
  final double vao;
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (loja != null) ...[BotaoConcluir(e, loja!), SizedBox(width: vao)],
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Titulo17(e, cor: cor),
            if (sub.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3), child: Txt(sub, 14, linha: 19, peso: 500)),
          ],
        ),
      ),
    ],
  );
}

class BotaoConcluir extends StatelessWidget {
  const BotaoConcluir(this.e, this.loja, {super.key});
  final Evento e;
  final LojaCalendario loja;
  @override
  Widget build(BuildContext context) => Controle(
    rotulo: '${e.feito ? 'Reabrir' : 'Concluir'} ${e.titulo}',
    marcado: e.feito,
    raio: 7,
    escala: .86,
    aoTocar: () => loja.conclui(e, !e.feito),
    construtor: (_, _) => CaixaCartao(marcada: e.feito),
  );
}

class LinhaMarcar extends StatelessWidget {
  const LinhaMarcar(this.t, this.aoTocar, {super.key, this.bloco = false, this.altura = 31, this.pauta});
  final Tarefa t;
  final VoidCallback aoTocar;
  final bool bloco;
  final double altura;
  final Color? pauta;
  @override
  Widget build(BuildContext context) => Controle(
    rotulo: t.txt.isEmpty ? 'Item' : t.txt,
    marcado: t.feito,
    raio: 7,
    escala: 1,
    aoTocar: aoTocar,
    construtor: (_, _) => Container(
      constraints: BoxConstraints(minHeight: bloco ? 24 : altura),
      decoration: pauta == null ? null : BoxDecoration(border: Border(bottom: BorderSide(color: pauta!))),
      child: Row(
        children: [
          CaixaCartao(marcada: t.feito, tamanho: bloco ? 16 : 22),
          SizedBox(width: bloco ? 8 : 11),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              heightFactor: 1,
              child: Riscado(
                t.txt,
                figtree(bloco ? 13 : 15, altura: bloco ? 17 / 13 : 20 / 15, cor: Color(t.feito ? 0xff5f6470 : 0xff33363f)),
                riscado: t.feito,
                linhas: bloco ? 1 : null,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

List<Widget> itensDoCartao(Evento e, LojaCalendario loja, List<Tarefa> t, int n, {bool bloco = false, Color? pauta}) => [
  for (final (i, x) in t.take(n).indexed)
    LinhaMarcar(x, () => loja.marca(e, i), key: ValueKey('item$i'), bloco: bloco, altura: 33, pauta: pauta),
];

/// A pílula dos cartões ("Entrar", "Pagar").
class BotaoCartao extends StatelessWidget {
  const BotaoCartao(
    this.texto,
    this.aoTocar, {
    super.key,
    this.icone,
    required this.fundo,
    required this.sobre,
    this.cor = branco,
    this.altura = 38,
    this.rotulo,
    this.ligado,
    this.cheio = false,
  });
  final String texto;
  final String? rotulo;
  final VoidCallback aoTocar;
  final DadoIcone? icone;
  final Color fundo, sobre, cor;
  final double altura;
  final bool? ligado;
  final bool cheio;
  @override
  Widget build(BuildContext context) => Controle(
    rotulo: rotulo ?? texto,
    ligado: ligado,
    aoTocar: aoTocar,
    construtor: (_, c) => ListenableBuilder(
      listenable: c.muda,
      builder: (_, child) => DecoratedBox(
        decoration: BoxDecoration(color: Color.lerp(fundo, sobre, c.sobre), borderRadius: BorderRadius.circular(99)),
        child: child,
      ),
      child: SizedBox(
        height: altura,
        child: Padding(
          padding: EdgeInsets.fromLTRB(icone == null ? 16 : 13, 0, 16, 0),
          child: Row(
            mainAxisSize: cheio ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 8,
            children: [
              if (icone != null) Icone(icone!, tamanho: 18, cor: cor),
              Txt(texto, 14, linha: 20, peso: 700, cor: cor),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Copia um código. Por um instante o desenho vira um visto.
class BotaoCopia extends StatefulWidget {
  const BotaoCopia(this.rotulo, this.texto, {super.key, required this.fundo, required this.sobre});
  final String rotulo, texto;
  final Color fundo, sobre;
  @override
  State<BotaoCopia> createState() => _BotaoCopiaState();
}

class _BotaoCopiaState extends State<BotaoCopia> with SingleTickerProviderStateMixin {
  late final _volta = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) setState(() => _ok = false);
    });
  bool _ok = false;

  @override
  void dispose() {
    _volta.dispose();
    super.dispose();
  }

  Future<void> _copia() async {
    await Clipboard.setData(ClipboardData(text: widget.texto));
    if (!mounted) return;
    setState(() => _ok = true);
    _volta.forward(from: 0);
  }

  Widget _um(bool aparece, DadoIcone i, Color c) => Anda(
    alvo: aparece ? 1 : 0,
    ms: 220,
    curva: const Cubic(.3, 1.35, .45, 1),
    construtor: (_, v) => FadeTransition(
      opacity: v.drive(prende01),
      child: ScaleTransition(scale: v.drive(Tween(begin: .6, end: 1)), child: Icone(i, tamanho: 18, cor: c)),
    ),
  );

  @override
  Widget build(BuildContext context) => Dica(
    widget.rotulo,
    child: Controle(
      rotulo: _ok ? 'Copiado' : widget.rotulo,
      aoTocar: _copia,
      construtor: (_, c) => ListenableBuilder(
        listenable: c.muda,
        builder: (_, f) => Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(shape: BoxShape.circle, color: Color.lerp(widget.fundo, widget.sobre, c.sobre)),
          child: f,
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [_um(!_ok, iconeCopia, const Color(0xff2b2f39)), _um(_ok, iconeCerto, const Color(0xff2a6b4b))],
        ),
      ),
    ),
  );
}

/// O papel do cartão: cor, raio e a sombra que sobe com o ponteiro.
class PapelCheio extends StatelessWidget {
  const PapelCheio({
    super.key,
    required this.cor,
    this.raio = 20,
    this.folga = const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
    this.contorno = false,
    this.vivo = false,
    required this.child,
  });
  final Color cor;
  final double raio;
  final EdgeInsets folga;
  final bool contorno, vivo;
  final Widget child;
  @override
  Widget build(BuildContext context) => Sobre(
    ms: 250,
    construtor: (_, s) => CustomPaint(
      painter: Pinta((c, z) {
        final r = RRect.fromRectAndRadius(Offset.zero & z, Radius.circular(raio)), k = vivo ? 0.0 : s.value;
        if (contorno) {
          pintaSombraFora(c, r, [
            const BoxShadow(color: Color.fromRGBO(22, 24, 40, .16), spreadRadius: .7),
            BoxShadow(
              color: Color.fromRGBO(30, 34, 60, .07 + .06 * k),
              offset: Offset(0, 2 + 7 * k),
              blurRadius: 5 + 13 * k,
            ),
          ]);
        } else if (k > 0) {
          pintaSombraFora(c, r, [
            BoxShadow(color: Color.fromRGBO(30, 34, 60, .1 * k), offset: const Offset(0, 8), blurRadius: 22),
          ]);
        }
        c.drawRRect(r, Paint()..color = cor);
      }, (cor, raio, contorno, vivo), repaint: s),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(raio),
        child: Padding(padding: folga, child: SizedBox(width: double.infinity, child: child)),
      ),
    ),
  );
}

// ---- das colunas da pessoa, as três que dizem mais

typedef Dado = ({String nome, String txt, String? cor, bool real});

List<Dado> melhoresDados(Evento e, LojaCalendario loja) {
  final b = loja.tabelaDe(e);
  if (b == null || e.pagina == null) return const [];
  final l = <(int, int, Dado)>[];
  for (final p in loja.propriedades(e)) {
    final c = b.colunas.where((c) => c.nome == p.nome && c.tipo == p.tipo).firstOrNull, f = c?.corpo['fmt'];
    final peso = switch (p.tipo) {
      'numero' => f == 'real'
          ? 0
          : f == 'puro'
          ? 4
          : 2,
      'status' => 1,
      'selecao' => 3,
      'nota' => 5,
      'texto' => 6,
      _ => null,
    };
    if (peso == null) continue;
    final v = e.pagina!.props[c?.id], um = v is List ? v.firstOrNull : v;
    String? cor;
    for (final o in (c?.corpo['opc'] as List? ?? const [])) {
      if (o is Map && o['id'] == um) cor = o['cor'] as String?;
    }
    l.add((peso, l.length, (nome: p.nome, txt: p.txt, cor: cor, real: f == 'real')));
  }
  l.sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
  return [for (final x in l.take(3)) x.$3];
}

abstract final class Folheto {
  static List<Widget> pecas(List<Dado> d, {bool bloco = false}) {
    final v = d.where((p) => p.real).firstOrNull;
    return [
      if (v != null) Txt(v.txt, bloco ? 17 : 22, linha: bloco ? 20 : 26, peso: 700, espaco: -.02, cor: tintaForte, linhas: 1),
      for (final p in d)
        if (p != v)
          if (p.cor == null)
            Txt(p.txt, bloco ? 13 : 14, linha: 20, peso: 500, linhas: bloco ? 1 : null)
          else
            Align(
              alignment: Alignment.centerLeft,
              widthFactor: 1,
              heightFactor: 1,
              child: Container(
                height: bloco ? 24 : 26,
                padding: bloco ? const EdgeInsets.fromLTRB(8, 0, 9, 0) : const EdgeInsets.fromLTRB(9, 0, 11, 0),
                decoration: BoxDecoration(color: const Color.fromRGBO(255, 255, 255, .82), borderRadius: BorderRadius.circular(99)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: bloco ? 5 : 7,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: tonsCartao(p.cor!).cheia),
                    ),
                    Flexible(child: Txt(p.txt, bloco ? 12 : 13, linha: 18, peso: 600, cor: const Color(0xff2b2f39), linhas: 1)),
                  ],
                ),
              ),
            ),
    ];
  }
}

// ---- evento, reunião, papéis e treino

class EventoCheio extends StatelessWidget {
  const EventoCheio(this.e, this.loja, {super.key, this.vivo = false});
  final Evento e;
  final LojaCalendario loja;
  final bool vivo;
  @override
  Widget build(BuildContext context) {
    final t = tonsCartao(e.cor), g = e.pessoas, d = melhoresDados(e, loja), sub = quandoCurto(e);
    final fundo = e.feito ? mescla(t.fundo, branco, .6) : t.fundo, v = d.where((p) => p.real).toList();
    final foto = loja.foto(e);
    return PapelCheio(
      cor: foto == null ? fundo : branco,
      vivo: vivo,
      raio: foto == null ? 20 : 16,
      contorno: foto != null,
      folga: foto == null ? const EdgeInsets.symmetric(horizontal: 20, vertical: 18) : const EdgeInsets.all(8),
      child: ComFoto(
        foto,
        child: Tinta(
        foto == null ? t.tinta : const Color(0xff4f5561),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Cabeca(e, sub),
            if (e.texto('local').isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 12), child: LinhaIcone(iconeLugar, e.texto('local'))),
            if (d.isNotEmpty) ...[
              const SizedBox(height: 12),
              ...Folheto.pecas(v),
              if (v.isNotEmpty && d.length > 1) const SizedBox(height: 7),
              if (d.length > v.length)
                Wrap(
                  spacing: 12,
                  runSpacing: 7,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: Folheto.pecas([for (final p in d) if (!p.real) p]),
                ),
            ],
            if (g.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Row(
                  spacing: 11,
                  children: [
                    Caras(g, max: 5, papel: fundo, vivo: vivo),
                    Expanded(child: Txt(juntaNomes(g), 14, linha: 19, peso: 500, linhas: 1)),
                  ],
                ),
              ),
          ],
        ),
        ),
      ),
    );
  }
}

/// A foto da página em cima do texto; com largura, ao lado dele.
class ComFoto extends StatelessWidget {
  const ComFoto(this.foto, {super.key, required this.child});
  final String? foto;
  final Widget child;

  Widget _foto(BuildContext context, double largura) {
    final f = foto!;
    if (FotoNota.matiz(f) != null) return FotoNota(f);
    final p =
        Ligacoes.de(context)?.imagem?.call(f) ??
        (f.startsWith('arquivo:') ? FileImage(File(f.substring(8))) : f.startsWith('http') ? NetworkImage(f) : null)
            as ImageProvider?;
    const vazia = ColoredBox(color: Color(0xffe9ebf0), child: SizedBox.expand());
    if (p == null) return vazia;
    final w = (largura * 1.4 * MediaQuery.devicePixelRatioOf(context)).ceil();
    return Image(
      image: ResizeImage.resizeIfNeeded(w, null, p),
      fit: BoxFit.cover,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => vazia,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (foto == null) return child;
    Widget corte(Widget f) => ClipRRect(borderRadius: BorderRadius.circular(9), child: f);
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth + 16 >= 400
          ? Stack(
              children: [
                Positioned(left: 0, top: 0, bottom: 0, width: 156, child: corte(_foto(context, 156))),
                Padding(
                  padding: const EdgeInsets.fromLTRB(174, 13, 12, 11),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 92),
                    child: Align(alignment: Alignment.centerLeft, heightFactor: 1, child: child),
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AspectRatio(aspectRatio: 16 / 9, child: corte(_foto(context, c.maxWidth))),
                Padding(padding: const EdgeInsets.fromLTRB(12, 13, 12, 11), child: child),
              ],
            ),
    );
  }
}

/// O link da chamada, enquanto ela ainda não passou. `true` quando já dá para
/// entrar.
(String, bool)? portaDaChamada(Evento e) {
  final u = e.texto('link');
  if (!RegExp('^https?://', caseSensitive: false).hasMatch(u) || e.feito) return null;
  final m = Agora.minuto, n = entreDias(Agora.hoje, e.d);
  if (n < 0 || (n == 0 && !e.dia && e.ini + e.dura < m)) return null;
  return (u, n == 0 && !e.dia && m >= e.ini - 10);
}

class ReuniaoCheia extends StatelessWidget {
  const ReuniaoCheia(this.e, {super.key, this.vivo = false});
  final Evento e;
  final bool vivo;
  @override
  Widget build(BuildContext context) {
    final porta = portaDaChamada(e), abre = Ligacoes.de(context)?.aoAbrirLink, ja = porta?.$2 ?? false;
    return PapelCheio(
      cor: Color(e.feito ? 0xff39404c : 0xff1b1f27),
      raio: 22,
      folga: const EdgeInsets.all(8),
      vivo: vivo,
      child: Tinta(
        Color(e.feito ? 0xffc9d0da : 0xffb4bcc9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (e.pessoas.isNotEmpty)
              LayoutBuilder(builder: (_, c) => TelasDaChamada(e, largura: c.maxWidth + 16, vivo: vivo)),
            Padding(
              padding: const EdgeInsets.fromLTRB(11, 13, 6, 9),
              child: Row(
                spacing: 12,
                children: [
                  Expanded(
                    child: Cabeca(
                      e,
                      [quandoCurto(e), e.texto('local')].where((x) => x.isNotEmpty).join(', '),
                      cor: Color(e.feito ? 0xffeef1f5 : 0xffffffff),
                    ),
                  ),
                  if (porta != null && abre != null)
                    BotaoCartao(
                      'Entrar',
                      () => abre(porta.$1),
                      rotulo: 'Entrar na chamada',
                      icone: Icones.tipoReuniao,
                      fundo: Color(ja ? 0xff46cf8b : 0xff343b48),
                      sobre: Color(ja ? 0xff5bdc9c : 0xff414a59),
                      cor: ja ? const Color(0xff0b2417) : branco,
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

class LembreteCheio extends StatelessWidget {
  const LembreteCheio(this.e, this.loja, {super.key, this.vivo = false});
  final Evento e;
  final LojaCalendario loja;
  final bool vivo;
  @override
  Widget build(BuildContext context) {
    final s = loja.texto(e);
    // concluído, ele assenta: endireita, perde a dobra e a altura
    return Anda(
      alvo: e.feito ? 0 : 1,
      ms: e.feito ? 400 : 300,
      curva: e.feito ? const Cubic(.4, 0, .2, 1) : Curves.easeOut,
      construtor: (_, v) => MatrixTransition(
        animation: v,
        onTransform: (k) => Matrix4.rotationZ(-.7 * k * 3.14159265 / 180),
        child: _Postit(
          e,
          raio: 3,
          assenta: v,
          vivo: vivo,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
            child: Tinta(
              const Color(0xff4b4f5a),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  BotaoConcluir(e, loja),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Titulo17(e, cor: e.feito ? null : const Color(0xff24272f)),
                        if (s.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Txt(s, 14.5, linha: 21, linhas: 4, cor: Color(e.feito ? 0xff5f6470 : 0xff4b4f5a)),
                          ),
                        if (!e.dia)
                          Padding(
                            padding: const EdgeInsets.only(top: 14),
                            child: Txt(e.quando, 13, linha: 19, peso: 500, cor: const Color(0xff565a65)),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Postit extends StatelessWidget {
  const _Postit(this.e, {required this.raio, required this.assenta, this.vivo = false, required this.child});
  final Evento e;
  final double raio;
  final Animation<double> assenta;
  final bool vivo;
  final Widget child;
  @override
  Widget build(BuildContext context) => Sobre(
    ms: 300,
    construtor: (_, s) => CustomPaint(
      painter: Pinta((c, z) {
        final k = assenta.value, x = vivo ? 0.0 : s.value * k;
        papelPostit(
          c, z, corPostit(e), 22 * k, raio, 7, //
          feito: k == 0,
          sombras: k == 0 ? const [] : [((.09 + .04 * x) * k, 4 + 10 * x, 2 + 7 * x)],
        );
      }, (e.feito, e.texto('postit'), e.tipo), repaint: Listenable.merge([s, assenta])),
      child: SizedBox(width: double.infinity, child: child),
    ),
  );
}

class ComprasCheio extends StatelessWidget {
  const ComprasCheio(this.e, this.loja, {super.key, this.vivo = false});
  final Evento e;
  final LojaCalendario loja;
  final bool vivo;
  @override
  Widget build(BuildContext context) {
    final t = loja.tarefas(e), n = t.length > 7 ? 6 : 7, papel = corPostit(e);
    const funda = Color(0xff5a5f78);
    return Sobre(
      ms: 300,
      construtor: (_, s) => CustomPaint(
        painter: Pinta((c, z) {
          final p = semFuros(
            caixaPath(Offset.zero & z, tl: 5, tr: 5, br: 5, bl: 5),
            [for (final x in fileira(z.width, 21)) Offset(x, 13)],
            4.5,
          );
          final k = vivo ? 0.0 : s.value;
          sombraForma(c, p, [
            (.2, .6, 0),
            if (!e.feito) (.09 + .04 * k, 4 + 10 * k, 2 + 7 * k),
          ], const Color(0xff161828));
          c.drawPath(p, Paint()..color = mescla(papel, branco, e.feito ? .62 : .72));
        }, (papel, e.feito, vivo), repaint: s),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 32, 20, 16),
          child: Tinta(
            const Color(0xff4b4f5a),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(width: 1.5, color: mescla(papel, funda, .7))),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    spacing: 12,
                    children: [
                      Expanded(child: Titulo17(e, cor: e.feito ? null : const Color(0xff24272f))),
                      if (t.isNotEmpty) Txt('${t.where((x) => x.feito).length}/${t.length}', 13, linha: 18, peso: 600, iguais: true),
                    ],
                  ),
                ),
                ...itensDoCartao(e, loja, t, n, pauta: mescla(papel, funda, .8)),
                if (t.length > n)
                  Padding(
                    padding: const EdgeInsets.only(left: 33, top: 7),
                    child: Txt('mais ${t.length - n}', 13, linha: 19, peso: 500),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

num? _km(Evento e) => e.numero('km');
String _tempo(Evento e) {
  final r = RegExp(r"(\d+)[:h'](\d\d)").firstMatch(e.texto('ritmo')), k = _km(e);
  if (r != null && k != null && k != 0) {
    return duracaoTexto((k * (int.parse(r[1]!) + int.parse(r[2]!) / 60)).round());
  }
  return e.dia || e.dura == 0 ? '' : duracaoTexto(e.dura);
}

class TreinoCheio extends StatelessWidget {
  const TreinoCheio(this.e, this.loja, {super.key, this.vivo = false});
  final Evento e;
  final LojaCalendario loja;
  final bool vivo;
  @override
  Widget build(BuildContext context) => PapelCheio(
    cor: branco,
    raio: 22,
    folga: EdgeInsets.zero,
    contorno: true,
    vivo: vivo,
    child: Tinta(
      const Color(0xff4f5561),
      child: LayoutBuilder(
        builder: (_, c) {
          final w = c.maxWidth, km = _km(e), aperta = w <= 299, ritmo = e.texto('ritmo');
          Widget dado(String r, String v) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 3,
            children: [
              Txt(r, 13, linha: 15, peso: 500),
              Txt(v, aperta ? 14 : 16, linha: 18, peso: 700, cor: tintaForte, linhas: 1),
            ],
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: (w * .34).clamp(118, 190), child: MapaDoTreino(e, vivo: vivo)),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 15, 18, 17),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Cabeca(e, [e.dia ? '' : e.quando, e.texto('local')].where((x) => x.isNotEmpty).join(', '), loja: loja),
                    if (km != null || ritmo.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 15),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          spacing: aperta ? 14 : 24,
                          children: [
                            if (km != null)
                              Distancia(
                                km,
                                tamanho: aperta ? 38 : 46,
                                linha: aperta ? 32 : 36,
                                cor: tintaForte,
                                unidade: 17,
                                corUnidade: const Color(0xff4f5561),
                              ),
                            if (km != null) const Spacer(),
                            if (ritmo.isNotEmpty) dado('Ritmo', ritmo),
                            if (_tempo(e).isNotEmpty) dado('Tempo', _tempo(e)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class FeriadoCheio extends StatelessWidget {
  const FeriadoCheio(this.e, {super.key});
  final Evento e;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
    decoration: BoxDecoration(color: const Color.fromRGBO(22, 24, 29, .045), borderRadius: BorderRadius.circular(14)),
    child: Row(
      spacing: 9,
      children: [
        Icone(Icones.tipoFeriado, tamanho: 18, cor: const Color(0xff575d69)),
        Expanded(child: Txt(e.titulo, 14, linha: 20, peso: 600, cor: const Color(0xff575d69))),
      ],
    ),
  );
}
