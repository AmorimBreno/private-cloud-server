import 'package:flutter/widgets.dart';

import '../casca/css.dart';
import '../casca/desenho.dart';
import '../casca/janela.dart';
import '../casca/toque.dart';
import '../comum/comum.dart';
import '../movimento/pecas/base.dart';
import '../movimento/transicao.dart';

const _e = Pintura(Papel.atual);

const iconeCasa = DadoIcone(
  nome: 'casa da entrada',
  largura: 24,
  altura: 24,
  espessura: 1.9,
  formas: [Forma('M4 10.5L12 4l8 6.5V20h-5.5v-5.5h-5V20H4z', tracado: _e)],
);
const _trocar = DadoIcone(
  nome: 'trocar de servidor',
  largura: 24,
  altura: 24,
  espessura: 1.9,
  formas: [
    Forma(
      'M5 8.5h13M14.5 5L18 8.5 14.5 12M19 15.5H6M9.5 12L6 15.5 9.5 19',
      tracado: _e,
    ),
  ],
);
const _roda = DadoIcone(
  nome: 'roda',
  largura: 24,
  altura: 24,
  espessura: 2,
  formas: [Forma('M19.5 12a7.5 7.5 0 1 1-2.3-5.4M19.5 4v4.5H15', tracado: _e)],
);
const _visto = DadoIcone(
  nome: 'visto da entrada',
  largura: 24,
  altura: 24,
  espessura: 2.4,
  formas: [Forma('M5 12.5l4.5 4.5L19 7.5', tracado: _e)],
);
const _notebook = DadoIcone(
  nome: 'este computador',
  largura: 24,
  altura: 24,
  espessura: null,
  formas: [
    Forma(
      'M6.6 4.5H17.4A2.6 2.6 0 0 1 20 7.1V13.4A2.6 2.6 0 0 1 17.4 16H6.6A2.6 2.6 0 0 1 4 13.4V7.1A2.6 2.6 0 0 1 6.6 4.5Z',
      preenchimento: Pintura.fixa(0xffa7abb5),
    ),
    Forma(
      'M3.3 16.5H20.7A1.5 1.5 0 0 1 20.7 19.5H3.3A1.5 1.5 0 0 1 3.3 16.5Z',
      preenchimento: Pintura.fixa(0xff22252d),
    ),
  ],
);

/// A faixa de cima: os três botões, e o resto arrasta a janela.
class BarraDaJanela extends StatelessWidget {
  const BarraDaJanela({super.key, required this.janela});
  final Janela janela;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 56,
    child: Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onPanStart: (_) => janela.arrasta(),
            onDoubleTap: janela.alterna,
          ),
        ),
        Positioned(
          right: 12,
          top: 10,
          child: ListenableBuilder(
            listenable: janela,
            builder: (_, _) => Row(
              spacing: 2,
              children: [
                _botao('Minimizar', Icones.minimizar, janela.minimiza),
                janela.maximizada
                    ? _botao('Restaurar', IconesCasca.restaurar, janela.alterna)
                    : _botao(
                        'Maximizar',
                        IconesCasca.maximizar,
                        janela.alterna,
                      ),
                _botao('Fechar', Icones.fechar2, janela.fecha),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  static Widget _botao(String rotulo, DadoIcone icone, VoidCallback f) =>
      SizedBox(
        width: 46,
        height: 36,
        child: BotaoCasca(
          rotulo: rotulo,
          sobre: Cores.sobre,
          aoTocar: f,
          filho: (_, _) => Center(child: Icone(icone, tamanho: 18, traco: 1.7)),
        ),
      );
}

/// Rótulo em cima, caixa de 50 px e o que houver no canto direito.
class CampoDeEntrada extends StatelessWidget {
  const CampoDeEntrada({
    super.key,
    required this.rotulo,
    required this.texto,
    required this.foco,
    required this.aoMudar,
    required this.aoEnviar,
    this.erro = false,
    this.oculto = false,
    this.soLeitura = false,
    this.fim,
  });
  final String rotulo;
  final TextEditingController texto;
  final FocusNode foco;
  final VoidCallback aoMudar, aoEnviar;
  final bool erro, oculto, soLeitura;
  final Widget? fim;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 6,
    children: [
      Padding(
        padding: const EdgeInsets.only(left: 4),
        child: ExcludeSemantics(
          child: Linha(rotulo, tamanho: 13, peso: 600, cor: Cores.apagado),
        ),
      ),
      SizedBox(
        height: 50,
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                excludeFromSemantics: true,
                onTap: foco.requestFocus,
                child: ListenableBuilder(
                  listenable: foco,
                  builder: (_, filho) => CustomPaint(
                    foregroundPainter: foco.hasPrimaryFocus
                        ? const _Contorno()
                        : null,
                    child: filho,
                  ),
                  child: AnimatedContainer(
                    duration: Duration(milliseconds: calmo(context) ? 0 : 200),
                    curve: curvaEase,
                    decoration: BoxDecoration(
                      color: const Color.fromRGBO(255, 255, 255, .8),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        width: 1.5,
                        color: erro
                            ? const Color(0xffc4483f)
                            : const Color.fromRGBO(22, 24, 29, .12),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 17.5,
              right: 53.5,
              top: 0,
              bottom: 0,
              child: Center(
                child: CampoTexto(
                  rotulo: rotulo,
                  controller: texto,
                  focusNode: foco,
                  estilo: figtree(16, peso: 500),
                  oculto: oculto,
                  soLeitura: soLeitura,
                  aoMudar: (_) => aoMudar(),
                  aoEnviar: (_) => aoEnviar(),
                ),
              ),
            ),
            if (fim != null)
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                child: Center(child: fim),
              ),
          ],
        ),
      ),
    ],
  );
}

/// `outline: 2px solid #16181d; outline-offset: 2px`.
class _Contorno extends CustomPainter {
  const _Contorno();
  @override
  void paint(Canvas canvas, Size size) => canvas.drawRRect(
    RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(16),
    ).inflate(3),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Cores.tinta,
  );
  @override
  bool shouldRepaint(_Contorno v) => false;
}

class MensagemDeErro extends StatelessWidget {
  const MensagemDeErro(this.texto, {super.key});
  final String texto;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        texto,
        style: figtree(13, peso: 600, cor: const Color(0xffa5261e)),
      ),
    ),
  );
}

/// O botão escuro de largura inteira: gira enquanto espera e fica verde no fim.
class BotaoPrincipal extends StatelessWidget {
  const BotaoPrincipal({
    super.key,
    required this.rotulo,
    required this.aoTocar,
    this.ocupado = false,
    this.pronto,
  });
  final String rotulo;
  final VoidCallback aoTocar;
  final bool ocupado;

  /// Presente quando deu certo: anda enquanto o visto nasce.
  final Animation<double>? pronto;

  @override
  Widget build(BuildContext context) => Clicavel(
    rotulo: rotulo,
    aoTocar: aoTocar,
    construtor: (_, c) => AnimatedContainer(
      height: 50,
      duration: Duration(milliseconds: calmo(context) ? 0 : 300),
      curve: curvaEase,
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        color: pronto != null ? const Color(0xff2f8a66) : Cores.tinta,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 10,
        children: [
          if (ocupado) const _Girando(),
          if (pronto case final p?)
            _Nasce(p)
          else
            Text(
              rotulo,
              style: figtree(16, peso: 600, cor: const Color(0xffffffff)),
            ),
        ],
      ),
    ),
  );
}

/// `nasce`: .34s com quique, de 90% e transparente.
class _Nasce extends StatelessWidget {
  const _Nasce(this.tempo);
  final Animation<double> tempo;

  @override
  Widget build(BuildContext context) {
    const icone = Icone(_visto, tamanho: 20, cor: Color(0xffffffff));
    if (calmo(context)) return icone;
    return AnimatedBuilder(
      animation: tempo,
      child: icone,
      builder: (_, filho) {
        final t = curvaQuica.transform((tempo.value * 600 / 340).clamp(0, 1));
        return Opacity(
          opacity: t.clamp(0, 1),
          child: Transform.scale(scale: .9 + .1 * t, child: filho),
        );
      },
    );
  }
}

/// `roda`: uma volta a cada 1,1 s. Só existe enquanto se espera.
class _Girando extends StatefulWidget {
  const _Girando();
  @override
  State<_Girando> createState() => _GirandoState();
}

class _GirandoState extends State<_Girando>
    with SingleTickerProviderStateMixin {
  late final _t = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    calmo(context) ? _t.reset() : _t.repeat();
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
    turns: _t,
    child: const Icone(_roda, tamanho: 19, cor: Color(0xffffffff)),
  );
}

/// Toca uma vez ao aparecer. Base de [Sobe] e [Treme].
abstract class _UmaVez<T extends StatefulWidget> extends State<T>
    with SingleTickerProviderStateMixin<T> {
  late final tempo = AnimationController(vsync: this, duration: duracao);
  Duration get duracao;

  void toca() => calmo(context) ? tempo.value = 1 : tempo.forward(from: 0);

  @override
  void dispose() {
    tempo.dispose();
    super.dispose();
  }
}

/// `sobe`: o passo que chega sobe 16 px aparecendo, em .3s.
class Sobe extends StatefulWidget {
  const Sobe({super.key, required this.child});
  final Widget child;
  @override
  State<Sobe> createState() => _SobeState();
}

class _SobeState extends _UmaVez<Sobe> {
  @override
  Duration get duracao => const Duration(milliseconds: 300);
  bool _comecou = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_comecou) return;
    _comecou = true;
    toca();
  }

  late final _t = CurvedAnimation(parent: tempo, curve: curvaPadrao);

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _t,
    child: AnimatedBuilder(
      animation: _t,
      child: widget.child,
      builder: (_, filho) => Transform.translate(
        offset: Offset(0, 16 * (1 - _t.value)),
        child: filho,
      ),
    ),
  );
}

/// `nao`: a tremida de .38s. Treme quando [vezes] muda para mais que zero.
class Treme extends StatefulWidget {
  const Treme({super.key, required this.vezes, required this.child});
  final int vezes;
  final Widget child;
  @override
  State<Treme> createState() => _TremeState();
}

class _TremeState extends _UmaVez<Treme> {
  @override
  Duration get duracao => const Duration(milliseconds: 380);

  @override
  void didUpdateWidget(Treme v) {
    super.didUpdateWidget(v);
    if (widget.vezes > 0 && widget.vezes != v.vezes) toca();
  }

  static const _quadros = [0.0, -6.0, 6.0, -6.0, 6.0, 0.0];

  // a curva do CSS vale para cada trecho entre quadros-chave
  double get _x {
    final t = tempo.value * 5;
    final i = t.floor().clamp(0, 4);
    return _quadros[i] +
        (_quadros[i + 1] - _quadros[i]) *
            curvaEase.transform((t - i).clamp(0, 1));
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: tempo,
    child: widget.child,
    builder: (_, filho) =>
        Transform.translate(offset: Offset(_x, 0), child: filho),
  );
}

/// O servidor que respondeu, com o botão de trocar.
class CartaoDoServidor extends StatelessWidget {
  const CartaoDoServidor({
    super.key,
    required this.nome,
    required this.endereco,
    required this.aoTrocar,
  });
  final String nome, endereco;
  final VoidCallback? aoTrocar;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: const PintorCaixa(
      raio: 26,
      fundo: Color.fromRGBO(255, 255, 255, .62),
      sombra: Color.fromRGBO(30, 34, 50, .08),
    ),
    child: SizedBox(
      height: 52,
      child: Padding(
        padding: const EdgeInsets.only(left: 16, right: 6),
        child: Row(
          spacing: 10,
          children: [
            const SizedBox.square(
              dimension: 8,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xff4bb08a),
                ),
              ),
            ),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (nome.isNotEmpty)
                    Linha(
                      nome,
                      tamanho: 14,
                      peso: 700,
                      corta: TextOverflow.ellipsis,
                    ),
                  Linha(
                    endereco,
                    tamanho: 12,
                    cor: Cores.apagado,
                    corta: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Botao(
              rotulo: 'Trocar de servidor',
              dica: 'Trocar de servidor',
              tipo: TipoBotao.simples,
              corSobre: Cores.sobre,
              altura: 40,
              icone: const Icone(_trocar, tamanho: 19),
              aoTocar: aoTrocar,
            ),
          ],
        ),
      ),
    ),
  );
}

class NomeDoAparelho extends StatelessWidget {
  const NomeDoAparelho(this.nome, {super.key});
  final String nome;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    spacing: 8,
    children: [
      const Icone(_notebook, tamanho: 20),
      Flexible(
        child: Linha(
          nome,
          tamanho: 13,
          peso: 600,
          cor: Cores.apagado,
          corta: TextOverflow.ellipsis,
        ),
      ),
    ],
  );
}
