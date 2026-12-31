import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../pele.dart';
import 'cartao.dart';

/// Um item da fileira: a obra e, em "Baseado no que você viu", o porquê.
typedef ItemFileira = ({Titulo o, String? por});

/// Uma fileira que rola de lado, com setas que param na borda de um cartão.
class Fileira extends StatefulWidget {
  const Fileira({
    super.key,
    required this.titulo,
    required this.itens,
    required this.tipo,
    required this.largo,
    required this.largura,
    required this.dono,
    this.conta = false,
    this.pequena = false,
  });
  final String titulo;
  final List<ItemFileira> itens;
  final TipoCartao tipo;
  final bool largo;

  /// Largura do painel.
  final double largura;
  final DonoDoCartao dono;
  final bool conta;

  /// Dentro de Descobrir o título é menor.
  final bool pequena;

  static double cartao(TipoCartao tipo, bool largo, double lg) {
    final n = largo
        ? math.max(1, (lg / (tipo == TipoCartao.assistindo ? 430 : 345)).round())
        : math.max(2, (lg / 196).round());
    return ((lg - 28 - 16 * n) / (n + .34) * 10).round() / 10;
  }

  @override
  State<Fileira> createState() => FileiraState();
}

class FileiraState extends State<Fileira> {
  final rolagem = ScrollController();
  final _trilho = GlobalKey();
  double? _mira;
  Timer? _solta;
  (bool, bool, bool) _setas = (false, true, false);

  double get _w => Fileira.cartao(widget.tipo, widget.largo, widget.largura);
  double get _ate => math.max(0, widget.itens.length * (_w + 16) - 16 + 56 - widget.largura);

  @override
  void initState() {
    super.initState();
    rolagem.addListener(_ve);
  }

  void _ve() {
    final x = rolagem.hasClients ? rolagem.offset : 0.0, m = _ate;
    final s = (m >= 4, x < 4, x > m - 4);
    if (s != _setas) setState(() => _setas = s);
  }

  void _vai(int d) {
    final passo = _w + 16, n = math.max(1, ((widget.largura - 28) / passo).floor());
    final alvo = (((_mira ?? rolagem.offset) / passo).round() + d * n) * passo;
    _mira = alvo.clamp(0, _ate);
    unawaited(rolaAte(rolagem, _mira!, seco: calmo(context)));
    _solta?.cancel();
    _solta = Timer(const Duration(milliseconds: 600), () => _mira = null);
  }

  void inicio({required bool seco}) => unawaited(rolaAte(rolagem, 0, seco: seco));

  /// Onde está (ou estaria) o cartão de [id], na janela; nulo fora da vista.
  Rect? lugarDe(String id) {
    final i = widget.itens.indexWhere((x) => x.o.id == id), t = retanguloGlobal(_trilho.currentContext);
    if (i < 0 || t == null) return null;
    final x = t.left + 28 + i * (_w + 16) - (rolagem.hasClients ? rolagem.offset : 0);
    return Rect.fromLTWH(x, t.top + 12, _w, widget.largo ? _w * 9 / 16 : _w * 1.5);
  }

  @override
  void dispose() {
    _solta?.cancel();
    rolagem.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = _w, ass = widget.tipo == TipoCartao.assistindo;
    final m = _ate, x = rolagem.hasClients ? rolagem.offset : 0.0;
    _setas = (m >= 4, x < 4, x > m - 4);
    return Padding(
      padding: EdgeInsets.only(top: widget.pequena ? 22 : 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: SizedBox(
              height: 36,
              child: Row(
                spacing: 6,
                children: [
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Flexible(
                          child: Semantics(
                            header: true,
                            child: TrocaMacia200(
                              texto: widget.titulo,
                              estilo: figtree(widget.pequena ? 18 : 20, peso: 700, espaco: -.01),
                            ),
                          ),
                        ),
                        if (widget.conta)
                          Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: Rola('${widget.itens.length}', estilo: figtree(15, peso: 500, cor: Cores.apagado)),
                          ),
                      ],
                    ),
                  ),
                  if (_setas.$1) ...[
                    _Seta('Voltar: ${widget.titulo}', Icones.esquerda, _setas.$2 ? null : () => _vai(-1)),
                    _Seta('Avançar: ${widget.titulo}', Icones.direita, _setas.$3 ? null : () => _vai(1)),
                  ],
                ],
              ),
            ),
          ),
          SizedBox(
            key: _trilho,
            height: 12 + CartaoObra.altura(widget.tipo, widget.largo, w) + (ass ? 18 : 10),
            child: Flip<ItemFileira>(
              itens: widget.itens,
              id: (i) => i.o.id,
              sobe: 8,
              cadeia: 10,
              item: (_, i) => Align(
                alignment: Alignment.topLeft,
                child: CartaoObra(
                  obra: i.o,
                  tipo: widget.tipo,
                  largo: widget.largo,
                  w: w,
                  dono: widget.dono,
                  porque: i.por,
                ),
              ),
              monta: (_, filhos) => ListView.builder(
                controller: rolagem,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(left: 28, top: 12, right: 12),
                clipBehavior: ass ? Clip.none : Clip.hardEdge,
                itemExtent: w + 16,
                itemCount: filhos.length,
                itemBuilder: (_, i) => filhos[i],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Título de fileira que troca num esmaecer.
class TrocaMacia200 extends StatelessWidget {
  const TrocaMacia200({super.key, required this.texto, required this.estilo});
  final String texto;
  final TextStyle estilo;
  @override
  Widget build(BuildContext context) {
    final t = Text(texto, key: ValueKey(texto), maxLines: 1, overflow: TextOverflow.ellipsis, style: estilo);
    return calmo(context)
        ? t
        : AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            reverseDuration: const Duration(milliseconds: 1),
            child: t,
          );
  }
}

class _Seta extends StatelessWidget {
  const _Seta(this.rotulo, this.icone, this.aoTocar);
  final String rotulo;
  final DadoIcone icone;
  final VoidCallback? aoTocar;
  @override
  Widget build(BuildContext context) => Clicavel(
    rotulo: rotulo,
    aoTocar: aoTocar,
    escala: 1,
    construtor: (_, c) => AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: aoTocar == null ? .28 : 1,
      child: Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Color.fromRGBO(22, 24, 29, c.apontado && aoTocar != null ? .07 : 0),
        ),
        child: Icone(icone, tamanho: 19, traco: 2, cor: Cores.tinta),
      ),
    ),
  );
}
