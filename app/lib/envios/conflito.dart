import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../casca/css.dart' show curvaQuica;
import '../casca/toque.dart' show Linha, pintaSombraFora;
import '../comum/cores.dart';
import '../comum/icones.dart';
import '../comum/icones_pe.dart';
import '../comum/interacao.dart';
import '../comum/superficie.dart' show Vidro;
import '../comum/tipo.dart';
import '../dados/conflitos.dart';
import '../movimento/pecas/base.dart';
import '../movimento/transicao.dart';
import '../nucleo/nucleo.dart' show ImagemMiniatura;
import '../secoes/arquivos/camada.dart';
import '../secoes/arquivos/previa.dart';
import '../secoes/arquivos/textos.dart' show data, hora, tamanho;
import 'icones.dart';
import 'miniatura.dart';
import 'pecas.dart';

/// Abre a escolha entre as versões. Sem [um], passa por todas, uma a uma.
void abreConflitos(BuildContext context, LojaConflitos loja, {Conflito? um, FocusNode? volta}) {
  if (um == null && loja.lista.isEmpty) return;
  abreCamada(
    context,
    rotulo: 'Duas versões',
    volta: volta ?? FocusManager.instance.primaryFocus ?? FocusNode(),
    monta: (_, remove) => EscolheVersao(loja: loja, um: um, aoFechar: remove),
  );
}

/// "hoje, 14:20", "ontem, 14:20", "12 dez 2026, 14:20".
String quandoMudou(DateTime q, DateTime agora) {
  final d = data(q, agora).toLowerCase();
  return d.contains(',') ? d : '$d, ${hora(q.toLocal())}';
}

class EscolheVersao extends StatefulWidget {
  const EscolheVersao({super.key, required this.loja, required this.aoFechar, this.um});
  final LojaConflitos loja;
  final Conflito? um;
  final VoidCallback aoFechar;

  @override
  State<EscolheVersao> createState() => _EscolheVersaoState();
}

class _EscolheVersaoState extends State<EscolheVersao> with TickerProviderStateMixin {
  // 0: véu, 1: entrada, 2: saída
  late final _t = TransicoesCss(this, [
    Transicao(duracao: 260, curva: curvaEase),
    Transicao(duracao: 340, curva: curvaQuica),
    Transicao(duracao: 160, curva: Curves.easeIn),
  ], aoParar: () {
    if (_saindo) widget.aoFechar();
  });
  late final List<Conflito> _fila = widget.um == null ? List.of(widget.loja.lista) : [widget.um!];
  int _i = 0;
  EscolhaConflito _escolha = EscolhaConflito.minha;
  (VistaVersao, VistaVersao)? _vistas;
  TipoAparelho? _tipo;
  bool _montou = false, _saindo = false, _gravando = false;
  String _erro = '';

  Conflito get _c => _fila[_i];

  @override
  void initState() {
    super.initState();
    unawaited(_le());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_montou) return;
    _montou = true;
    _t
      ..vai(0, 1, seco: calmo(context))
      ..vai(1, 1, seco: calmo(context));
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  Future<void> _le() async {
    final c = _c;
    final (v, t) = await (widget.loja.vistas(c), widget.loja.tipoDe(c.aparelho)).wait;
    if (!mounted || c != _c) return;
    setState(() {
      _vistas = v;
      _tipo = t;
    });
  }

  void _fecha() {
    if (_saindo) return;
    _saindo = true;
    calmo(context) ? widget.aoFechar() : _t.vai(2, 1);
  }

  Future<void> _pronto() async {
    if (_gravando || _saindo) return;
    _gravando = true;
    try {
      await widget.loja.resolve(_c, _escolha);
    } on ErroNucleo catch (e) {
      if (mounted) setState(() => _erro = e.mensagem);
      return;
    } finally {
      _gravando = false;
    }
    if (!mounted) return;
    // Enquanto se escolhia, a próxima pode ter sido resolvida em outro lugar.
    final ainda = {for (final c in widget.loja.lista) c.id};
    final j = _fila.indexWhere((c) => ainda.contains(c.id), _i + 1);
    if (j < 0) return _fecha();
    setState(() {
      _i = j;
      _escolha = EscolhaConflito.minha;
      _vistas = null;
      _tipo = null;
      _erro = '';
    });
    unawaited(_le());
  }

  void _poe(EscolhaConflito e) => setState(() => _escolha = e);

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    onKeyEvent: (_, e) => teclaDaCamada(e, {const SingleActivator(LogicalKeyboardKey.escape): _fecha}),
    child: Stack(
      fit: StackFit.expand,
      children: [
        Veu(
          repinta: _t,
          opacidade: () => _t[0] * (1 - _t[2]),
          aoTocar: _fecha,
          cor: const Color.fromRGBO(226, 228, 236, .46),
          desfoque: 14,
        ),
        Center(
          child: SizedBox(
            width: 640,
            child: Vidro(
              raio: 32,
              cor: const Color.fromRGBO(255, 255, 255, .88),
              borda: const Color(0xffffffff),
              desfoque: 0,
              sombras: const [
                BoxShadow(offset: Offset(0, 24), blurRadius: 60, color: Color.fromRGBO(20, 24, 50, .2)),
              ],
              repinta: _t,
              opacidade: () => _t[1].clamp(0.0, 1.0) * (1 - _t[2]),
              transforma: (s) => _t[1] == 1 ? null : matrizCss(sx: .9 + .1 * _t[1], centro: s.center(Offset.zero)),
              child: Padding(
                padding: const EdgeInsets.all(29),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 24,
                  children: [
                    _cabeca(),
                    _i == 0
                        ? _folhas()
                        : Nasce(key: ValueKey(_c.id), child: _folhas()),
                    _botoes(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _cabeca() => Row(
    spacing: 14,
    children: [
      const FolhaDocumento(lado: 44),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 2,
          children: [
            Semantics(
              header: true,
              child: Text(
                _c.nome.isEmpty ? 'Sem título' : _c.nome,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: figtree(20, peso: 800, espaco: -.01, altura: 24 / 20),
              ),
            ),
            const Linha('Mudou nos dois aparelhos', tamanho: 14, cor: Cores.apagado),
          ],
        ),
      ),
    ],
  );

  Widget _folhas() {
    final c = _c, v = _vistas;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 24,
      children: [
        Expanded(
          child: _Versao(
            loja: widget.loja,
            vista: v?.$1,
            minha: true,
            nome: 'Este PC',
            icone: IconesPe.nestePc,
            em: c.minhaEm,
            marcada: _escolha != EscolhaConflito.doServidor,
            sobe: _escolha == EscolhaConflito.minha,
            aoTocar: () => _poe(EscolhaConflito.minha),
          ),
        ),
        Expanded(
          child: _Versao(
            loja: widget.loja,
            vista: v?.$2,
            minha: false,
            nome: c.aparelho ?? 'Servidor',
            icone: c.aparelho == null
                ? IconesPe.servidor
                : _tipo == TipoAparelho.computador
                ? IconesPe.nestePc
                : IconesEnvios.celular,
            em: c.doServidorEm,
            marcada: _escolha != EscolhaConflito.minha,
            sobe: _escolha == EscolhaConflito.doServidor,
            aoTocar: () => _poe(EscolhaConflito.doServidor),
          ),
        ),
      ],
    );
  }

  Widget _botoes() => Row(
    spacing: 10,
    children: [
      Expanded(
        child: Semantics(
          liveRegion: true,
          child: Linha(
            _erro.isNotEmpty
                ? _erro
                : _fila.length > 1
                ? '${_i + 1} de ${_fila.length}'
                : '',
            tamanho: 13,
            cor: Cores.apagado,
            corta: TextOverflow.ellipsis,
          ),
        ),
      ),
      _botao('Guardar as duas', 22, _escolha == EscolhaConflito.ambas, () => _poe(EscolhaConflito.ambas), marca: true),
      _botao('Pronto', 26, true, () => unawaited(_pronto())),
    ],
  );

  Widget _botao(String nome, double lado, bool cheio, VoidCallback f, {bool marca = false}) => Clicavel(
    rotulo: nome,
    ligado: marca ? cheio : null,
    aoTocar: f,
    construtor: (_, _) => Container(
      height: 48,
      padding: EdgeInsets.symmetric(horizontal: lado),
      decoration: BoxDecoration(
        color: cheio ? Cores.tinta : const Color.fromRGBO(22, 24, 29, .07),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Center(
        widthFactor: 1,
        child: Text(nome, style: figtree(15, peso: 600, cor: cheio ? const Color(0xffffffff) : Cores.tinta)),
      ),
    ),
  );
}

/// Uma das duas folhas, com o aparelho e a hora embaixo.
class _Versao extends StatelessWidget {
  const _Versao({
    required this.loja,
    required this.vista,
    required this.minha,
    required this.nome,
    required this.icone,
    required this.em,
    required this.marcada,
    required this.sobe,
    required this.aoTocar,
  });
  final LojaConflitos loja;

  /// Nula enquanto se lê.
  final VistaVersao? vista;
  final bool minha, marcada, sobe;
  final String nome;
  final DadoIcone icone;
  final DateTime? em;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final seco = calmo(context);
    final sob = [
      if (em case final e?) quandoMudou(e, loja.agora()),
      if (vista?.tamanho case final t?) tamanho(t),
    ].join(' · ');
    return Clicavel(
      rotulo: sob.isEmpty ? nome : '$nome, $sob',
      ligado: marcada,
      aoTocar: aoTocar,
      raio: 18,
      construtor: (_, _) => Column(
        children: [
          TweenAnimationBuilder(
            tween: Tween<double>(end: sobe ? 1 : 0),
            duration: Duration(milliseconds: seco ? 0 : 340),
            curve: curvaQuica,
            builder: (_, y, filho) => Transform.translate(offset: Offset(0, -6 * y), child: filho),
            child: TweenAnimationBuilder(
              tween: Tween<double>(end: marcada ? 1 : 0),
              duration: Duration(milliseconds: seco ? 0 : 250),
              curve: Curves.ease,
              builder: (_, m, filho) => CustomPaint(
                painter: _Papel(m),
                foregroundPainter: _Aro(m),
                child: filho,
              ),
              child: SizedBox(
                height: 250,
                width: double.infinity,
                child: Stack(
                  children: [
                    Positioned.fill(child: _dentro(context)),
                    Positioned(right: 12, bottom: 12, child: _bolinha()),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 7,
            children: [
              Icone(icone, tamanho: 20),
              Flexible(child: Linha(nome, tamanho: 15, peso: 700, corta: TextOverflow.ellipsis)),
            ],
          ),
          if (sob.isNotEmpty) ...[
            const SizedBox(height: 3),
            Linha(sob, tamanho: 13, cor: Cores.apagado, corta: TextOverflow.ellipsis),
          ],
        ],
      ),
    );
  }

  Widget _dentro(BuildContext context) {
    final v = vista;
    if (v == null) return const SizedBox();
    if (v.foto case final f?) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Image(
          image: ImagemMiniatura.de(
            loja.nucleo,
            f,
            lado: ladoPrevia(const Size(279, 250), MediaQuery.devicePixelRatioOf(context)),
          ),
          fit: BoxFit.cover,
          gaplessPlayback: true,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => CustomPaint(painter: _Riscos(minha)),
        ),
      );
    }
    if (v.linhas.isEmpty) return CustomPaint(painter: _Riscos(minha));
    return Padding(
      padding: const EdgeInsets.all(24),
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topLeft,
          maxHeight: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [for (final l in _aVista(v.linhas)) _linha(l)],
          ),
        ),
      ),
    );
  }

  /// O título e o texto a partir de um pouco antes da primeira mudança.
  static Iterable<LinhaVersao> _aVista(List<LinhaVersao> l) {
    final titulo = l.where((x) => x.titulo).take(1), resto = [for (final x in l) if (!x.titulo) x];
    final p = resto.indexWhere((x) => x.mudou);
    return titulo.followedBy(resto.skip(math.max(0, p - 2)).take(12));
  }

  Widget _linha(LinhaVersao l) => Text.rich(
    TextSpan(
      text: l.texto,
      style: TextStyle(
        backgroundColor: !l.mudou
            ? null
            : minha
            ? const Color.fromRGBO(75, 176, 138, .3)
            : const Color.fromRGBO(91, 151, 238, .3),
      ),
    ),
    maxLines: l.titulo ? 2 : 4,
    overflow: TextOverflow.ellipsis,
    style: l.titulo ? figtree(14, peso: 700, altura: 1.35) : figtree(12, altura: 1.4),
  );

  Widget _bolinha() => DecoratedBox(
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: marcada ? Cores.tinta : const Color.fromRGBO(255, 255, 255, .9),
      border: Border.all(width: 1.5, color: const Color.fromRGBO(22, 24, 29, .2)),
    ),
    child: SizedBox.square(
      dimension: 28,
      child: marcada
          ? Center(child: Icone(IconesEnvios.certo, tamanho: 16, traco: 3, cor: const Color(0xffffffff)))
          : null,
    ),
  );
}

RRect _borda(Size s) => RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(18));

/// A folha branca e a sombra, que cresce quando escolhida.
class _Papel extends CustomPainter {
  const _Papel(this.m);
  final double m;
  @override
  void paint(Canvas canvas, Size s) {
    final r = _borda(s);
    pintaSombraFora(
      canvas,
      Offset.zero & s,
      Path()..addRRect(r),
      Color.fromRGBO(30, 34, 50, .08 + .08 * m),
      12 + 22 * m,
      Offset(0, 4 + 12 * m),
    );
    canvas.drawRRect(r, Paint()..color = const Color(0xffffffff));
  }

  @override
  bool shouldRepaint(_Papel v) => v.m != m;
}

class _Aro extends CustomPainter {
  const _Aro(this.m);
  final double m;
  @override
  void paint(Canvas canvas, Size s) {
    final r = _borda(s);
    canvas.drawDRRect(
      r,
      r.deflate(1 + 1.5 * m),
      Paint()..color = Color.lerp(const Color.fromRGBO(22, 24, 29, .08), Cores.tinta, m)!,
    );
  }

  @override
  bool shouldRepaint(_Aro v) => v.m != m;
}

/// A folha do design, para o que não dá para ler.
class _Riscos extends CustomPainter {
  const _Riscos(this.minha);
  final bool minha;
  @override
  void paint(Canvas canvas, Size s) {
    const cinza = Color.fromRGBO(22, 24, 29, .13);
    const verde = Color.fromRGBO(75, 176, 138, .55), azul = Color.fromRGBO(91, 151, 238, .55);
    final w = s.width - 56;
    var y = 28.0;
    void risco(double parte, Color c) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(28, y, w * parte, 7), const Radius.circular(3.5)),
        Paint()..color = c,
      );
      y += 17;
    }

    risco(.62, const Color.fromRGBO(22, 24, 29, .5));
    y += 14;
    for (final (p, c) in [
      (1.0, cinza),
      (.94, cinza),
      if (minha) ...[(1.0, verde), (.71, verde)],
      (.88, cinza),
      if (!minha) (.97, azul),
      (1.0, cinza),
      (.54, cinza),
    ]) {
      risco(p, c);
    }
  }

  @override
  bool shouldRepaint(_Riscos v) => v.minha != minha;
}
