import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../casca/css.dart';
import '../casca/toque.dart' show Linha;
import '../comum/cores.dart';
import '../comum/icones.dart';
import '../dados/envios.dart';
import '../secoes/arquivos/textos.dart' show tamanho;
import 'icones.dart';
import 'miniatura.dart';
import 'pecas.dart';

/// O painel de Envios: a conta e o mosaico à esquerda, o que sobe e a fila à
/// direita. Só ele liga o andamento da loja.
class PainelEnvios extends StatefulWidget {
  const PainelEnvios({super.key, required this.loja});
  final LojaEnvios loja;

  static const largura = 560.0;

  @override
  State<PainelEnvios> createState() => _PainelEnviosState();
}

class _PainelEnviosState extends State<PainelEnvios> {
  LojaEnvios get _l => widget.loja;

  @override
  void initState() {
    super.initState();
    _l.abre();
  }

  @override
  void dispose() {
    _l.fecha();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(21),
    child: SizedBox(
      height: 336,
      child: ListenableBuilder(
        listenable: _l,
        builder: (_, _) => Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: 176, child: _conta()),
            const SizedBox(width: 26),
            Expanded(child: _l.tudoPronto ? const _Pronto() : _Lista(loja: _l)),
          ],
        ),
      ),
    ),
  );

  Widget _conta() {
    final fim = _l.tudoPronto;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Linha('ENVIOS', tamanho: 11, peso: 800, espaco: .1, cor: Cores.apagado),
        const SizedBox(height: 3),
        NumeroGrande('${_l.feitos}', '/ ${_l.total}'),
        SizedBox(
          height: 15,
          child: fim
              ? const Linha('Tudo enviado', tamanho: 12, peso: 600, cor: Cores.apagado)
              : ValueListenableBuilder(
                  valueListenable: _l.ritmo,
                  builder: (_, r, _) =>
                      Linha('Faltam ${tamanho(r.falta)}', tamanho: 12, peso: 600, cor: Cores.apagado, iguais: true),
                ),
        ),
        const SizedBox(height: 18),
        Expanded(child: _mosaico()),
        SizedBox(height: 44, child: fim ? null : _pe()),
      ],
    );
  }

  /// Cinco por linha. Numa rodada grande, as linhas em volta do que sobe.
  Widget _mosaico() => LayoutBuilder(
    builder: (_, c) {
      final t = _l.todos.toList();
      final linhas = (t.length / 5).ceil(), cabem = math.max(1, (c.maxHeight - 16 + 8) ~/ 36);
      final onde = t.indexWhere((e) => !e.pronto);
      final de = math.max(0, math.min((onde < 0 ? linhas : onde ~/ 5) - 1, linhas - cabem)) * 5;
      return OverflowBox(
        alignment: Alignment.topLeft,
        maxHeight: double.infinity,
        child: Wrap(
          spacing: 9,
          runSpacing: 8,
          children: [
            for (final e in t.skip(de).take(cabem * 5))
              MiniaturaEnvio(key: ValueKey(e.id), nucleo: _l.nucleo, envio: e, lado: 28, raio: 8),
          ],
        ),
      );
    },
  );

  Widget _pe() {
    final parado = _l.parado;
    return Row(
      children: [
        BotaoRedondo(
          rotulo: parado ? 'Continuar tudo' : 'Pausar tudo',
          aoTocar: () => unawaited(_l.alterna()),
          child: Nasce(
            key: ValueKey(parado),
            child: parado
                ? Icone(IconesEnvios.toca, tamanho: 19, cor: const Color(0xffffffff))
                : Icone(IconesEnvios.pausa, tamanho: 20, cor: const Color(0xffffffff)),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: ValueListenableBuilder(
            valueListenable: _l.ritmo,
            builder: (_, r, _) => Linha(
              parado
                  ? (_l.soFalhas ? 'Falhou' : 'Pausado')
                  : _l.semRede
                  ? 'Sem conexão'
                  : r.porSegundo > 0
                  ? '${tamanho(r.porSegundo)}/s'
                  : '',
              tamanho: 13,
              peso: 700,
              iguais: true,
            ),
          ),
        ),
      ],
    );
  }
}

/// O número de 40 com o resto pequeno ao lado, na mesma linha de base.
class NumeroGrande extends StatelessWidget {
  const NumeroGrande(this.numero, this.resto, {super.key});
  final String numero, resto;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 44,
    child: OverflowBox(
      maxHeight: 48,
      minHeight: 48,
      alignment: Alignment.centerLeft,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        spacing: 5,
        children: [
          Linha(numero, tamanho: 40, peso: 800, espaco: -.02, iguais: true),
          Linha(resto, tamanho: 14, peso: 700),
        ],
      ),
    ),
  );
}

class _Pronto extends StatelessWidget {
  const _Pronto();
  @override
  Widget build(BuildContext context) => const Nasce(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: 14,
      children: [
        CertoVerde(
          lado: 64,
          icone: 32,
          sombra: (10, 24, Color.fromRGBO(75, 176, 138, .35)),
        ),
        Linha('Tudo enviado', tamanho: 18, peso: 800),
      ],
    ),
  );
}

class _Lista extends StatelessWidget {
  const _Lista({required this.loja});
  final LojaEnvios loja;

  @override
  Widget build(BuildContext context) {
    final (cima, fila) = loja.divide;
    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: CustomScrollView(
        slivers: [
          SliverFixedExtentList.builder(
            itemExtent: 56,
            itemCount: cima.length,
            itemBuilder: (_, i) => _Subindo(key: ValueKey(cima[i].id), loja: loja, envio: cima[i]),
          ),
          if (fila.isNotEmpty) ...[
            if (cima.isNotEmpty)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: SizedBox(height: 1, child: ColoredBox(color: Color.fromRGBO(22, 24, 29, .08))),
                ),
              ),
            SliverFixedExtentList.builder(
              itemExtent: 42,
              itemCount: fila.length,
              itemBuilder: (_, i) => _NaFila(key: ValueKey(fila[i].id), loja: loja, envio: fila[i]),
            ),
          ],
        ],
      ),
    );
  }
}

class _Subindo extends StatelessWidget {
  const _Subindo({super.key, required this.loja, required this.envio});
  final LojaEnvios loja;
  final Envio envio;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      MiniaturaEnvio(nucleo: loja.nucleo, envio: envio, lado: 36, raio: 10),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 6,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              spacing: 10,
              children: [
                Expanded(child: Linha(envio.nome, tamanho: 14, peso: 600, corta: TextOverflow.ellipsis)),
                ListenableBuilder(
                  listenable: envio,
                  builder: (_, _) =>
                      Linha('${math.min(envio.pronto ? 100 : 99, (envio.parte * 100).round())}%', tamanho: 12, peso: 600, cor: Cores.apagado, iguais: true),
                ),
              ],
            ),
            _Barra(envio),
          ],
        ),
      ),
      const SizedBox(width: 12),
      BotaoX(rotulo: 'Cancelar envio de ${envio.nome}', aoTocar: () => unawaited(loja.cancela(envio))),
    ],
  );
}

class _Barra extends StatefulWidget {
  const _Barra(this.envio);
  final Envio envio;
  @override
  State<_Barra> createState() => _BarraState();
}

class _BarraState extends State<_Barra> with SingleTickerProviderStateMixin {
  late final _v = ValorCss(this, widget.envio.parte);

  @override
  void initState() {
    super.initState();
    widget.envio.addListener(_mudou);
  }

  void _mudou() => _v.vai(widget.envio.parte, ms: 500, curva: Curves.linear, pula: semMovimento(context));

  @override
  void didUpdateWidget(_Barra v) {
    super.didUpdateWidget(v);
    if (v.envio == widget.envio) return;
    v.envio.removeListener(_mudou);
    widget.envio.addListener(_mudou);
    _v.vai(widget.envio.parte, ms: 0, pula: true);
  }

  @override
  void dispose() {
    widget.envio.removeListener(_mudou);
    _v.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(size: const Size(double.infinity, 4), painter: _PintorBarra(_v)),
  );
}

class _PintorBarra extends CustomPainter {
  _PintorBarra(this.v) : super(repaint: v);
  final ValorCss v;
  @override
  void paint(Canvas canvas, Size s) {
    final tudo = RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(9));
    canvas
      ..drawRRect(tudo, Paint()..color = const Color.fromRGBO(22, 24, 29, .09))
      ..clipRRect(tudo)
      ..drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, s.width * v.value, s.height), const Radius.circular(9)),
        Paint()..color = Cores.tinta,
      );
  }

  @override
  bool shouldRepaint(_PintorBarra o) => o.v != v;
}

class _NaFila extends StatelessWidget {
  const _NaFila({super.key, required this.loja, required this.envio});
  final LojaEnvios loja;
  final Envio envio;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 12,
    children: [
      MiniaturaEnvio(nucleo: loja.nucleo, envio: envio, lado: 28, raio: 8),
      Expanded(child: Linha(envio.nome, tamanho: 13, peso: 500, corta: TextOverflow.ellipsis)),
      Linha(envio.falhou ? 'Falhou' : tamanho(envio.total), tamanho: 12, cor: Cores.apagado, iguais: true),
      BotaoX(rotulo: 'Tirar ${envio.nome} da fila', aoTocar: () => unawaited(loja.cancela(envio))),
    ],
  );
}
