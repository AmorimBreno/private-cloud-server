/// As peças que se repetem nas telas de Ajustes. Medidas de
/// `design/telas-aprovadas/telas/Ajustes.dc.html`.
library;

import 'package:flutter/widgets.dart';

import '../../casca/toque.dart' show Linha, PintorCaixa;
import '../../comum/comum.dart';
import '../../movimento/pecas/base.dart';

const vermelho = Color(0xffa5261e);
const apagadoFundo = Color.fromRGBO(22, 24, 29, .07);
const _risco = BorderSide(color: Color.fromRGBO(22, 24, 29, .08));

/// "18,4 GB", "820 MB". Em potências de 1024, como o limite do cache.
String bytes(int n) {
  final gb = n / (1 << 30);
  if (gb >= .9995) return '${gigas(n)} GB';
  final mb = n / (1 << 20);
  return mb >= 1 || n == 0 ? '${mb.round()} MB' : '${(n / 1024).ceil()} KB';
}

/// Só o número: "18,4", "40".
String gigas(int n) {
  final t = (n / (1 << 30)).toStringAsFixed(1);
  return (t.endsWith('.0') ? t.substring(0, t.length - 2) : t).replaceAll('.', ',');
}

/// A coluna centralizada de uma subtela. Aparece em .26s ao chegar.
class PaginaAjustes extends StatefulWidget {
  const PaginaAjustes({super.key, required this.titulo, required this.filhos, this.largura = 720});
  final String titulo;
  final List<Widget> filhos;
  final double largura;

  @override
  State<PaginaAjustes> createState() => _PaginaAjustesState();
}

class _PaginaAjustesState extends State<PaginaAjustes> with SingleTickerProviderStateMixin {
  late final _t = AnimationController(vsync: this, duration: const Duration(milliseconds: 260));
  late final _surge = CurvedAnimation(parent: _t, curve: curvaEase);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_t.isAnimating || _t.isCompleted) return;
    calmo(context) ? _t.value = 1 : _t.forward();
  }

  @override
  void dispose() {
    _surge.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _surge,
    child: SingleChildScrollView(
      key: PageStorageKey(widget.titulo),
      padding: const EdgeInsets.fromLTRB(40, 22, 40, 40),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: widget.largura),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 44,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Semantics(
                    header: true,
                    child: Linha(widget.titulo, tamanho: 26, peso: 800, espaco: -.02),
                  ),
                ),
              ),
              for (final (i, f) in widget.filhos.indexed) ...[
                // o subtítulo desce 6 e puxa o cartão 6 para perto
                SizedBox(
                  height: f is Subtitulo
                      ? 24
                      : i > 0 && widget.filhos[i - 1] is Subtitulo
                      ? 12
                      : 18,
                ),
                f,
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

class Subtitulo extends StatelessWidget {
  const Subtitulo(this.texto, {super.key});
  final String texto;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4),
    child: Semantics(
      header: true,
      child: Linha(texto, tamanho: 18, peso: 700),
    ),
  );
}

/// O cartão branco translúcido.
class Cartao extends StatelessWidget {
  const Cartao({super.key, required this.filhos, this.raio = 24, this.folga = const EdgeInsets.symmetric(horizontal: 20, vertical: 4), this.alinha = CrossAxisAlignment.stretch});
  final List<Widget> filhos;
  final double raio;
  final EdgeInsets folga;
  final CrossAxisAlignment alinha;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: PintorCaixa(
      raio: raio,
      fundo: const Color.fromRGBO(255, 255, 255, .62),
      sombra: const Color.fromRGBO(30, 34, 50, .06),
      desfoque: 10,
    ),
    child: Padding(
      padding: folga,
      child: Column(crossAxisAlignment: alinha, children: filhos),
    ),
  );
}

/// Ícone, nome e o que a pessoa mexe na ponta. Risco embaixo, menos na última.
class LinhaAjuste extends StatelessWidget {
  const LinhaAjuste({super.key, this.icone, this.desenho, required this.rotulo, this.sub, this.fim, this.ultima = false});
  final DadoIcone? icone;

  /// No lugar do [icone], quando não é um de 26.
  final Widget? desenho;
  final String rotulo;
  final String? sub;
  final Widget? fim;
  final bool ultima;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(border: Border(bottom: ultima ? BorderSide.none : _risco)),
    child: ConstrainedBox(
      constraints: BoxConstraints(minHeight: ultima ? 66 : 67),
      child: Padding(
        padding: EdgeInsets.only(bottom: ultima ? 0 : 1),
        child: Row(
          spacing: 16,
          children: [
            desenho ?? Icone(icone!, tamanho: 26),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Linha(rotulo, tamanho: 15, peso: 600, corta: TextOverflow.ellipsis),
                  if (sub case final s?) Linha(s, tamanho: 13, cor: Cores.apagado, corta: TextOverflow.ellipsis),
                ],
              ),
            ),
            ?fim,
          ],
        ),
      ),
    ),
  );
}

/// Uma linha que só liga e desliga.
class LinhaLiga extends StatelessWidget {
  const LinhaLiga({super.key, this.icone, this.desenho, required this.rotulo, this.sub, required this.ligado, required this.aoMudar, this.ultima = false});
  final DadoIcone? icone;
  final Widget? desenho;
  final String rotulo;
  final String? sub;
  final bool ligado, ultima;
  final ValueChanged<bool> aoMudar;

  @override
  Widget build(BuildContext context) => LinhaAjuste(
    icone: icone,
    desenho: desenho,
    rotulo: rotulo,
    sub: sub,
    ultima: ultima,
    fim: Interruptor(rotulo: rotulo, ligado: ligado, aoMudar: aoMudar, grande: true),
  );
}

/// A pílula `.pr`: clareia 4% sob o ponteiro e afunda ao apertar.
class BotaoAjuste extends StatelessWidget {
  const BotaoAjuste(
    this.texto, {
    super.key,
    required this.aoTocar,
    this.rotulo,
    this.altura = 44,
    this.folga = 20,
    this.tamanho = 14,
    this.fundo = apagadoFundo,
    this.cor = Cores.tinta,
    this.desenho,
  });
  final String texto;
  final String? rotulo;
  final VoidCallback? aoTocar;
  final double altura, folga, tamanho;
  final Color fundo, cor;
  final Widget? desenho;

  @override
  Widget build(BuildContext context) => Clicavel(
    rotulo: rotulo ?? texto,
    aoTocar: aoTocar,
    construtor: (_, c) => CustomPaint(
      painter: _Pilula(c, fundo),
      child: SizedBox(
        height: altura,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: folga),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              ?desenho,
              Linha(texto, tamanho: tamanho, peso: 600, cor: cor),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Pilula extends CustomPainter {
  _Pilula(this.c, this.cor) : super(repaint: c.muda);
  final Clique c;
  final Color cor;

  @override
  void paint(Canvas canvas, Size s) {
    final f = 1 + .04 * c.sobre;
    double claro(double v) => (v * f).clamp(0.0, 1.0);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(s.height / 2)),
      Paint()..color = Color.from(alpha: cor.a, red: claro(cor.r), green: claro(cor.g), blue: claro(cor.b)),
    );
  }

  @override
  bool shouldRepaint(_Pilula v) => v.cor != cor || v.c != c;
}

/// O que o núcleo respondeu de errado, no lugar do conteúdo.
class Recado extends StatelessWidget {
  const Recado(this.texto, {super.key});
  final String texto;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(texto, style: figtree(14, cor: Cores.apagado, altura: 1.3)),
    ),
  );
}
