import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../casca/toque.dart' show Linha;
import '../../comum/comum.dart';
import '../../movimento/pecas/base.dart';
import '../../movimento/transicao.dart';
import '../../nucleo/nucleo.dart';
import 'pecas.dart';

const _gb = 1 << 30;
const _azul = Color(0xff5b97ee), _roxo = Color(0xff6446b8), _rosa = Color(0xfff5a3c1);

/// O que ocupa este computador: o cache, o limite dele e o que nunca sai.
class TelaNestePc extends StatefulWidget {
  const TelaNestePc(this.cache, {super.key});
  final CacheArquivos cache;
  @override
  State<TelaNestePc> createState() => _TelaNestePcState();
}

class _TelaNestePcState extends State<TelaNestePc> {
  UsoCache? _uso;

  /// Os que estavam fixados ao chegar: desligar não tira a linha da tela, para
  /// a pessoa poder voltar atrás.
  final _itens = <String, ItemArquivo>{};
  final _fixados = <String>{};
  int? _limite;
  String? _erro;
  bool _vista = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final vista = TickerMode.valuesOf(context).enabled;
    if (vista && !_vista) unawaited(_le(chegou: true));
    _vista = vista;
  }

  Future<void> _le({bool chegou = false}) => _tenta(() async {
    final uso = await widget.cache.uso(), fixados = await widget.cache.fixados();
    if (!mounted) return;
    setState(() {
      _uso = uso;
      _limite = null;
      if (chegou) _itens.clear();
      _fixados
        ..clear()
        ..addAll(fixados.map((i) => i.id));
      _itens.addAll({for (final i in fixados) i.id: i});
    });
  });

  Future<void> _tenta(Future<void> Function() f) async {
    String? erro;
    try {
      await f();
    } on ErroNucleo catch (e) {
      erro = e.mensagem;
    }
    if (mounted && erro != _erro) setState(() => _erro = erro);
  }

  Future<void> _faz(Future<void> Function() f) => _tenta(() async {
    try {
      await f();
    } finally {
      await _le();
    }
  });

  void _fixa(ItemArquivo i, bool v) {
    setState(() => v ? _fixados.add(i.id) : _fixados.remove(i.id));
    unawaited(_faz(() => widget.cache.fixa(i.id, v)));
  }

  @override
  Widget build(BuildContext context) {
    final u = _uso;
    return PaginaAjustes(
      titulo: 'Neste PC',
      filhos: [
        if (u != null) Cartao(filhos: [_espaco(u), _controle(u)]),
        if (_erro case final e?) Recado(e),
        if (_itens.isNotEmpty) ...[
          const Subtitulo('Sempre neste PC'),
          Cartao(
            filhos: [
              for (final i in _itens.values)
                LinhaLiga(
                  desenho: _desenho(i),
                  rotulo: i.nome,
                  sub: i.tamanho > 0 ? bytes(i.tamanho) : null,
                  ligado: _fixados.contains(i.id),
                  aoMudar: (v) => _fixa(i, v),
                  ultima: i == _itens.values.last,
                ),
            ],
          ),
        ],
      ],
    );
  }

  static const _tons = {
    'azul': (Color(0xff2f63c6), Color(0xff8fb7f3)),
    'amarelo': (Color(0xffc98d0a), Color(0xffffd96a)),
    'turquesa': (Color(0xff17807b), Color(0xff8adfd7)),
    'rosa': (Color(0xffc2356d), Color(0xfff5a3c1)),
    'lilas': (Color(0xff6446b8), Color(0xffbba6ec)),
    'coral': (Color(0xffc24433), Color(0xffffa898)),
    'verde': (Color(0xff2f7d4c), Color(0xff9ed8b0)),
  };

  Widget _desenho(ItemArquivo i) {
    final t = _tons[i.estilo['color']];
    return Icone(i.ehPasta ? Icones.pasta : Icones.arquivo, tamanho: 32, cor: t?.$1, cor2: t?.$2);
  }

  Widget _espaco(UsoCache u) {
    final partes = [
      (u.arquivos, 'Mais vistos', _azul),
      (u.fixados, 'Sempre aqui', _roxo),
      (u.miniaturas, 'Miniaturas', _rosa),
    ];
    final total = u.arquivos + u.fixados + u.miniaturas, limite = _limite ?? u.limite;
    final [numero, unidade] = bytes(total).split(' ');
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      numero,
                      style: figtree(40, peso: 800, espaco: -.02, altura: 1.1, numerosIguais: true),
                    ),
                    const SizedBox(width: 5),
                    Linha(unidade, tamanho: 14, peso: 700),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Linha('de ${bytes(limite)}', tamanho: 14, peso: 600, cor: Cores.apagado),
                    ),
                  ],
                ),
              ),
              Opacity(
                opacity: u.arquivos == 0 ? .4 : 1,
                child: BotaoAjuste('Limpar', aoTocar: u.arquivos == 0 ? null : () => unawaited(_faz(widget.cache.limpa))),
              ),
            ],
          ),
          SizedBox(
            height: 44,
            child: Center(
              child: _Barra([for (final (n, _, _) in partes) n / math.max(math.max(limite, total), 1)]),
            ),
          ),
          Wrap(
            spacing: 20,
            runSpacing: 8,
            children: [
              for (final (n, nome, cor) in partes)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 8,
                  children: [
                    SizedBox.square(
                      dimension: 10,
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: cor, borderRadius: BorderRadius.circular(4)),
                      ),
                    ),
                    Linha(nome, tamanho: 13, cor: Cores.apagado),
                    Linha(bytes(n), tamanho: 13, peso: 700),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _controle(UsoCache u) {
    final limite = _limite ?? u.limite;
    return DecoratedBox(
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color.fromRGBO(22, 24, 29, .08)))),
      child: Padding(
        padding: const EdgeInsets.only(top: 11, bottom: 10),
        child: Row(
          spacing: 16,
          children: [
            const Linha('Limite', tamanho: 15, peso: 600),
            Expanded(
              child: _Regua(
                valor: limite / _gb,
                aoMudar: (v) => setState(() => _limite = v * _gb),
                aoSoltar: (v) => unawaited(_faz(() => widget.cache.defineLimite(arquivos: v * _gb))),
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 52),
              child: Text(
                bytes(limite),
                textAlign: TextAlign.right,
                style: figtree(15, peso: 700, numerosIguais: true),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// As três partes do espaço usado, cada uma correndo até a nova largura.
class _Barra extends StatefulWidget {
  const _Barra(this.partes);
  final List<double> partes;
  @override
  State<_Barra> createState() => _BarraState();
}

class _BarraState extends State<_Barra> with SingleTickerProviderStateMixin {
  late final _t = TransicoesCss(this, [
    for (final p in widget.partes) Transicao(duracao: 400, valor: p),
  ]);

  @override
  void didUpdateWidget(_Barra v) {
    super.didUpdateWidget(v);
    for (final (i, p) in widget.partes.indexed) {
      _t.vai(i, p, seco: calmo(context));
    }
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      RepaintBoundary(child: CustomPaint(size: const Size(double.infinity, 22), painter: _PintorBarra(_t)));
}

class _PintorBarra extends CustomPainter {
  _PintorBarra(this.t) : super(repaint: t);
  final TransicoesCss t;

  @override
  void paint(Canvas canvas, Size s) {
    canvas
      ..clipRRect(RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(11)))
      ..drawColor(const Color.fromRGBO(22, 24, 29, .08), BlendMode.srcOver);
    var x = 0.0;
    for (final (i, cor) in const [_azul, _roxo, _rosa].indexed) {
      final w = t[i] * s.width;
      if (w <= 0) continue;
      canvas.drawRect(Rect.fromLTWH(x, 0, w, s.height), Paint()..color = cor);
      x += w + 2;
    }
  }

  @override
  bool shouldRepaint(_PintorBarra v) => v.t != t;
}

/// O `input range` do design: de 10 a 100 GB, de um em um.
class _Regua extends StatefulWidget {
  const _Regua({required this.valor, required this.aoMudar, required this.aoSoltar});
  final double valor;
  final ValueChanged<int> aoMudar, aoSoltar;
  @override
  State<_Regua> createState() => _ReguaState();
}

class _ReguaState extends State<_Regua> {
  static const _de = 10, _ate = 100;
  bool _foco = false;

  /// O valor sob o dedo: soltar pode vir antes de a tela refazer.
  int _puxado = _de;

  int get _v => widget.valor.round().clamp(_de, _ate);
  double get _parte => ((widget.valor - _de) / (_ate - _de)).clamp(0, 1);

  int _em(double x) {
    final w = context.size!.width;
    return (_de + ((x - 8) / (w - 16)).clamp(0, 1) * (_ate - _de)).round();
  }

  void _puxa(double x) => widget.aoMudar(_puxado = _em(x));
  void _anda(int d) => widget.aoSoltar((_v + d).clamp(_de, _ate));

  KeyEventResult _tecla(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final d = switch (e.logicalKey) {
      LogicalKeyboardKey.arrowRight || LogicalKeyboardKey.arrowUp => 1,
      LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.arrowDown => -1,
      LogicalKeyboardKey.pageUp => 10,
      LogicalKeyboardKey.pageDown => -10,
      LogicalKeyboardKey.home => _de - _ate,
      LogicalKeyboardKey.end => _ate - _de,
      _ => 0,
    };
    if (d == 0) return KeyEventResult.ignored;
    _anda(d);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Semantics(
    slider: true,
    label: 'Limite em GB',
    value: '$_v GB',
    increasedValue: '${math.min(_v + 1, _ate)} GB',
    decreasedValue: '${math.max(_v - 1, _de)} GB',
    onIncrease: () => _anda(1),
    onDecrease: () => _anda(-1),
    child: Focus(
      onKeyEvent: _tecla,
      onFocusChange: (f) => setState(() => _foco = f && FocusManager.instance.highlightMode == FocusHighlightMode.traditional),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTapUp: (d) => widget.aoSoltar(_em(d.localPosition.dx)),
          onHorizontalDragStart: (d) => _puxa(d.localPosition.dx),
          onHorizontalDragUpdate: (d) => _puxa(d.localPosition.dx),
          onHorizontalDragEnd: (_) => widget.aoSoltar(_puxado),
          child: CustomPaint(size: const Size(double.infinity, 44), painter: _PintorRegua(_parte, _foco)),
        ),
      ),
    ),
  );
}

class _PintorRegua extends CustomPainter {
  const _PintorRegua(this.parte, this.foco);
  final double parte;
  final bool foco;

  @override
  void paint(Canvas canvas, Size s) {
    final y = s.height / 2, x = 8 + (s.width - 16) * parte;
    RRect trilho(double ate) => RRect.fromLTRBR(0, y - 4, ate, y + 4, const Radius.circular(4));
    canvas
      ..drawRRect(trilho(s.width), Paint()..color = const Color(0xffefefef))
      ..drawRRect(
        trilho(s.width).deflate(.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = const Color(0xffb2b2b2),
      )
      ..drawRRect(trilho(x), Paint()..color = Cores.tinta)
      ..drawCircle(Offset(x, y), 8, Paint()..color = Cores.tinta);
    if (foco) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(4)).inflate(1),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Cores.tinta,
      );
    }
  }

  @override
  bool shouldRepaint(_PintorRegua v) => v.parte != parte || v.foco != foco;
}
