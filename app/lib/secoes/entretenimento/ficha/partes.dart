import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../pele.dart';
import 'cores.dart';

/// Escolha de uma opção, com a pílula que corre (`.fi-seg`).
class Segmentos extends StatelessWidget {
  const Segmentos({super.key, required this.rotulo, required this.itens, required this.escolhido, required this.aoTocar, required this.tinta, this.apertado = false});
  final String rotulo;
  final List<String> itens;
  final int escolhido;
  final ValueChanged<int> aoTocar;
  final TintaFicha tinta;
  final bool apertado;

  @override
  Widget build(BuildContext context) {
    final estilo = figtree(14, peso: 600), e = MediaQuery.textScalerOf(context);
    final w = itens.map((t) => larguraDe(t, estilo, e)).reduce(math.max) + (apertado ? 22 : 32) + .5;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: rotulo,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: tinta.pele, borderRadius: BorderRadius.circular(99)),
        child: Pilula(
          ativo: escolhido < 0 ? null : escolhido,
          cor: tinta.ver ? const Color.fromRGBO(255, 255, 255, .24) : const Color.fromRGBO(255, 255, 255, .8),
          sombra: tinta.ver
              ? const []
              : const [BoxShadow(color: Color.fromRGBO(30, 34, 50, .14), offset: Offset(0, 1), blurRadius: 4)],
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (i, t) in itens.indexed)
                PilulaAlvo(
                  id: i,
                  child: Clicavel(
                    rotulo: t,
                    escolhido: i == escolhido,
                    escala: 1,
                    aoTocar: () => aoTocar(i),
                    construtor: (_, c) => SizedBox(
                      width: w,
                      height: 34,
                      child: Center(
                        child: Text(
                          t,
                          maxLines: 1,
                          style: estilo.copyWith(color: c.apontado || i == escolhido ? tinta.texto : tinta.segundo),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// O botão grande da ficha (`.fi-pri`).
class BotaoGrande extends StatelessWidget {
  const BotaoGrande({super.key, required this.icone, required this.texto, required this.aoTocar, required this.tinta, this.numero, this.calmo = false, this.marcado});
  final DadoIcone icone;
  final String texto;
  final int? numero;
  final VoidCallback? aoTocar;
  final TintaFicha tinta;
  final bool calmo;
  final bool? marcado;

  @override
  Widget build(BuildContext context) {
    final cor = calmo ? tinta.texto : (tinta.ver ? const Color(0xff101218) : const Color(0xffffffff));
    final estilo = figtree(17, peso: 700, altura: 1.12, cor: cor, numerosIguais: numero != null);
    return Clicavel(
      rotulo: numero == null ? texto : '$texto $numero',
      aoTocar: aoTocar,
      marcado: marcado,
      construtor: (_, c) => Movido(
        repinta: c.muda,
        transforma: (s) => matrizCss(sx: 1 + .025 * c.sobre, centro: s.center(Offset.zero)),
        child: Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 24),
          decoration: BoxDecoration(color: calmo ? tinta.pele : tinta.texto, borderRadius: BorderRadius.circular(26)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Foi(chave: '$texto$numero', child: Icone(icone, tamanho: 22, traco: 2.2, cor: cor, cor2: cor)),
              const SizedBox(width: 10),
              Rola(numero == null ? texto : '$texto $numero', estilo: estilo),
            ],
          ),
        ),
      ),
    );
  }
}

/// O visto que dá um salto quando a ação do botão muda.
class _Foi extends StatefulWidget {
  const _Foi({required this.chave, required this.child});
  final String chave;
  final Widget child;
  @override
  State<_Foi> createState() => _FoiState();
}

class _FoiState extends State<_Foi> with SingleTickerProviderStateMixin {
  late final _t = TransicoesCss(this, [Transicao(duracao: 420, valor: 1)]);
  @override
  void didUpdateWidget(_Foi old) {
    super.didUpdateWidget(old);
    if (old.chave != widget.chave) {
      _t.troca(0, 1, duracao: 420, curva: const Cubic(.3, 1.5, .5, 1), de: 0, seco: calmo(context));
    }
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Movido(
    repinta: _t,
    transforma: (s) => matrizCss(sx: .4 + .6 * _t[0], graus: -18 * (1 - _t[0]), centro: s.center(Offset.zero)),
    child: widget.child,
  );
}

/// "Desfazer", com um anel que se esvazia em 6 segundos.
class BotaoDesfazer extends StatefulWidget {
  const BotaoDesfazer({super.key, required this.aceso, required this.vez, required this.aoTocar, required this.tinta, this.curto = false});
  final bool aceso;

  /// Muda a cada mudança que se pode desfazer: recomeça o anel.
  final int vez;
  final VoidCallback aoTocar;
  final TintaFicha tinta;
  final bool curto;

  @override
  State<BotaoDesfazer> createState() => _BotaoDesfazerState();
}

class _BotaoDesfazerState extends State<BotaoDesfazer> with SingleTickerProviderStateMixin {
  // 0 aparece, 1 chega, 2 anel
  late final _t = TransicoesCss(this, [
    Transicao(duracao: 200, curva: curvaEase),
    Transicao(duracao: 300, curva: const Cubic(.2, .9, .25, 1)),
    Transicao(duracao: 6000, curva: Curves.linear),
  ]);

  @override
  void didUpdateWidget(BotaoDesfazer old) {
    super.didUpdateWidget(old);
    final s = calmo(context);
    if (old.aceso != widget.aceso) {
      _t
        ..vai(0, widget.aceso ? 1 : 0, seco: s)
        ..vai(1, widget.aceso ? 1 : 0, seco: s);
    }
    if (widget.aceso && old.vez != widget.vez && !s) {
      _t.troca(2, 1, duracao: 6000, curva: Curves.linear, de: 0);
    }
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: !widget.aceso,
    child: ExcludeFocus(
      excluding: !widget.aceso,
      child: ExcludeSemantics(
        excluding: !widget.aceso,
        child: Movido(
          repinta: _t,
          opacidade: () => _t[0].clamp(0, 1),
          transforma: (_) => Matrix4.translationValues(10 * (1 - _t[1]), 0, 0),
          child: Clicavel(
            rotulo: 'Desfazer',
            aoTocar: widget.aoTocar,
            escala: 1,
            construtor: (_, c) {
              final cor = c.apontado ? widget.tinta.texto : widget.tinta.segundo;
              return Container(
                height: 40,
                width: widget.curto ? 40 : null,
                padding: widget.curto ? null : const EdgeInsets.only(right: 14),
                decoration: BoxDecoration(
                  color: c.apontado ? widget.tinta.pele : null,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CustomPaint(
                      painter: _Anel(_t, cor),
                      child: SizedBox(
                        width: 40,
                        height: 40,
                        child: Center(child: Icone(Icones.voltar, tamanho: 18, cor: cor)),
                      ),
                    ),
                    if (!widget.curto) Text('Desfazer', style: figtree(14, peso: 600, cor: cor)),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    ),
  );
}

class _Anel extends CustomPainter {
  _Anel(this.t, this.cor) : super(repaint: t);
  final TransicoesCss t;
  final Color cor;
  @override
  void paint(Canvas canvas, Size s) => canvas.drawArc(
    Rect.fromCircle(center: s.center(Offset.zero), radius: 14),
    -math.pi / 2,
    2 * math.pi * (1 - t[2]),
    false,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = cor.withValues(alpha: cor.a * .55),
  );
  @override
  bool shouldRepaint(_Anel old) => old.cor != cor;
}

/// O número enorme da página: roda ao mudar e vira campo quando tocado.
class NumeroDaPagina extends StatefulWidget {
  const NumeroDaPagina({super.key, required this.pagina, required this.total, required this.tamanho, required this.tinta, required this.aoGravar});
  final int pagina, total;
  final double tamanho;
  final TintaFicha tinta;
  final ValueChanged<int> aoGravar;

  @override
  State<NumeroDaPagina> createState() => _NumeroDaPaginaState();
}

class _NumeroDaPaginaState extends State<NumeroDaPagina> {
  final _texto = TextEditingController();
  late final _foco = FocusNode(onKeyEvent: _tecla);
  bool _escreve = false;

  @override
  void initState() {
    super.initState();
    _foco.addListener(() {
      if (!_foco.hasFocus && _escreve) _fecha(true);
    });
  }

  void _abre() {
    _texto
      ..text = '${widget.pagina}'
      ..selection = TextSelection(baseOffset: 0, extentOffset: _texto.text.length);
    setState(() => _escreve = true);
    _foco.requestFocus();
  }

  void _fecha(bool grava) {
    if (!_escreve) return;
    final v = int.tryParse(_texto.text);
    setState(() => _escreve = false);
    if (grava && v != null) widget.aoGravar(v.clamp(0, widget.total));
  }

  KeyEventResult _tecla(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.escape) {
      _fecha(false);
      return KeyEventResult.handled;
    }
    final d = k == LogicalKeyboardKey.arrowUp ? 1 : (k == LogicalKeyboardKey.arrowDown ? -1 : 0);
    if (d == 0) return KeyEventResult.ignored;
    final v = (int.tryParse(_texto.text) ?? 0) + d * (HardwareKeyboard.instance.isShiftPressed ? 10 : 1);
    _texto.text = '${v.clamp(0, widget.total)}';
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    _foco.dispose();
    _texto.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final estilo = figtree(widget.tamanho, peso: 800, altura: 1.12, cor: widget.tinta.texto, numerosIguais: true);
    final casas = '${widget.total}'.length;
    return Transform.translate(
      offset: const Offset(-6, 0),
      child: Clicavel(
        rotulo: 'Página atual, ${widget.pagina} de ${widget.total}',
        raio: 16,
        escala: 1,
        aoTocar: _escreve ? null : _abre,
        construtor: (_, c) => MouseRegion(
          cursor: SystemMouseCursors.text,
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: _escreve
                    ? SizedBox(
                        width: widget.tamanho * .66 * casas,
                        child: EditableText(
                          controller: _texto,
                          focusNode: _foco,
                          style: estilo,
                          cursorColor: widget.tinta.texto,
                          backgroundCursorColor: widget.tinta.pele,
                          selectionColor: widget.tinta.pele2,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(casas),
                          ],
                          onSubmitted: (_) => _fecha(true),
                        ),
                      )
                    : Rola('${widget.pagina}', estilo: estilo),
              ),
              Positioned(
                left: 12,
                right: 12,
                bottom: 4,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 180),
                  opacity: _escreve ? 1 : (c.apontado ? .4 : .16),
                  child: Container(
                    height: 3,
                    decoration: BoxDecoration(color: widget.tinta.texto, borderRadius: BorderRadius.circular(3)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// − e +: um toque anda uma; segurar acelera e grava uma vez só, ao soltar.
class BotaoSegura extends StatefulWidget {
  const BotaoSegura({super.key, required this.rotulo, required this.icone, required this.passo, required this.valor, required this.maximo, required this.aoAndar, required this.aoSoltar, required this.aoSegurar});
  final String rotulo;
  final DadoIcone icone;
  final int passo, valor, maximo;
  final ValueChanged<int> aoAndar, aoSoltar;
  final ValueChanged<bool> aoSegurar;

  @override
  State<BotaoSegura> createState() => _BotaoSeguraState();
}

class _BotaoSeguraState extends State<BotaoSegura> {
  Timer? _t;
  int? _v;
  bool _foiPonteiro = false;

  void _anda(double espera, int k) {
    _v = (_v! + widget.passo).clamp(0, widget.maximo);
    widget.aoAndar(_v!);
    _t = Timer(
      Duration(milliseconds: (k > 0 ? espera : 380).round()),
      () => _anda(math.max(28, espera * .86), k + 1),
    );
  }

  void _fim() {
    final v = _v;
    if (v == null) return;
    _t?.cancel();
    _v = null;
    widget.aoSegurar(false);
    widget.aoSoltar(v);
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (e) {
      if (e.buttons != kPrimaryButton || _v != null) return;
      _foiPonteiro = true;
      _v = widget.valor;
      widget.aoSegurar(true);
      _anda(130, 0);
    },
    onPointerUp: (_) => _fim(),
    onPointerCancel: (_) => _fim(),
    child: Clicavel(
      rotulo: widget.rotulo,
      escala: .9,
      aoTocar: () {
        if (_foiPonteiro) {
          _foiPonteiro = false;
          return;
        }
        widget.aoSoltar((widget.valor + widget.passo).clamp(0, widget.maximo));
      },
      construtor: (_, c) => Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Color.fromRGBO(255, 255, 255, c.apontado ? .95 : .6),
        ),
        child: Center(child: Icone(widget.icone, tamanho: 24, traco: 2.2, cor: Cores.tinta)),
      ),
    ),
  );
}

/// Onde assistir: o nome na cor da marca.
class Plataforma extends StatelessWidget {
  const Plataforma(this.nome, {super.key});
  final String nome;

  static const _cores = {
    'Netflix': [Color(0xff000000)],
    'Prime Video': [Color(0xff0578ff)],
    'Max': [Color(0xff3a3af1)],
    'Disney+': [Color(0xff0b8fa0), Color(0xff083e50), Color(0xff04253a)],
    'Crunchyroll': [Color(0xffff6600)],
  };

  @override
  Widget build(BuildContext context) {
    final c = _cores[nome] ?? const [Cores.tinta2];
    return Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: c.length == 1 ? c.first : null,
        gradient: c.length == 1
            ? null
            : LinearGradient(colors: c, stops: const [0, .52, 1], begin: Alignment.centerLeft, end: Alignment.centerRight),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: const Color.fromRGBO(255, 255, 255, .16)),
      ),
      child: Center(
        widthFactor: 1,
        child: Text(
          nome == 'Cinema' ? 'Nos cinemas' : nome,
          style: figtree(15, peso: 700, altura: 1, espaco: -.005, cor: nome == 'Crunchyroll' ? Cores.tinta : const Color(0xffffffff)),
        ),
      ),
    );
  }
}

/// Quem está no elenco: um círculo com as cores da obra e as iniciais.
class Pessoa extends StatelessWidget {
  const Pessoa(this.nome, this.papel, this.i, this.cor, this.tinta, {super.key});
  final String nome, papel;
  final int i, cor;
  final TintaFicha tinta;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Row(
      spacing: 12,
      children: [
        ExcludeSemantics(
          child: CustomPaint(
            painter: _Rosto(i, cor),
            child: SizedBox(
              width: 52,
              height: 52,
              child: Center(
                child: Text(
                  nome.split(' ').where((s) => s.isNotEmpty).take(2).map((s) => s.characters.first).join(),
                  style: figtree(16, peso: 800, cor: const Color(0xffffffff)).copyWith(
                    shadows: const [Shadow(color: Color.fromRGBO(0, 0, 0, .35), blurRadius: 3, offset: Offset(0, 1))],
                  ),
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(nome, style: figtree(15, peso: 700, altura: 1.3, cor: tinta.texto)),
              Text(papel, style: figtree(14, peso: 500, cor: tinta.segundo)),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Rosto extends CustomPainter {
  const _Rosto(this.i, this.cor);
  final int i, cor;
  @override
  void paint(Canvas canvas, Size s) {
    final r = Offset.zero & s, c = [corDe(cor), escura(cor, .05), clara(cor, .3)];
    canvas
      ..save()
      ..clipPath(Path()..addOval(r))
      ..drawRect(
        r,
        Paint()..shader = gradienteCss(r, 40.0 + i * 67, [c[(i + 1) % 3], c[(i + 1) % 3], c[i % 3], c[i % 3]], const [0, .48, .49, 1]),
      );
    final m = Offset(s.width * (22 + i * 23 % 60) / 100, s.height * (24 + i * 37 % 56) / 100);
    // até o canto mais longe, como o CSS mede
    final longe = [r.topLeft, r.topRight, r.bottomLeft, r.bottomRight].map((p) => (p - m).distance).reduce(math.max);
    canvas
      ..drawCircle(m, longe * .345, Paint()..color = c[(i + 2) % 3])
      ..restore();
  }

  @override
  bool shouldRepaint(_Rosto old) => old.i != i || old.cor != cor;
}
