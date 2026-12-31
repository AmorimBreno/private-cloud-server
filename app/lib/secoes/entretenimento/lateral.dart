import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../casca/lateral.dart';
import 'pele.dart';

/// O que está em andamento, na barra lateral, para marcar sem abrir nada.
class EmAndamento extends StatefulWidget {
  const EmAndamento({super.key, required this.loja, required this.ler, required this.aoAbrir});
  final LojaEntretenimento loja;
  final bool ler;
  final void Function(String id, Rect? capa) aoAbrir;
  @override
  State<EmAndamento> createState() => _EmAndamentoState();
}

class _EmAndamentoState extends State<EmAndamento> with SingleTickerProviderStateMixin {
  // a lista antiga apaga no lugar enquanto a nova chega inteira
  late final _t = TransicoesCss(this, [
    Transicao(duracao: 220, atraso: 220, valor: 0),
    Transicao(duracao: 90, curva: Curves.easeIn, valor: 1),
  ]);
  late VoidCallback _solta = widget.loja.ouve(_mudou);
  List<String> _ids = const [], _velhos = const [];
  final _saindo = <String, Timer>{};
  int _cabem = 4;

  @override
  void initState() {
    super.initState();
    _solta;
    _refaz();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _mede();
      _t.vai(0, 1, seco: chegaPronta(context));
    });
  }

  /// Quantas linhas cabem até o fim da rolagem da barra.
  void _mede() {
    final r = Scrollable.maybeOf(context)?.position, eu = context.findRenderObject();
    if (r == null || eu is! RenderBox || !r.hasViewportDimension) return;
    final v = Scrollable.of(context).context.findRenderObject()! as RenderBox;
    final y = eu.localToGlobal(Offset.zero, ancestor: v).dy + r.pixels - 26;
    final n = ((r.viewportDimension - y + 6) / 48).floor().clamp(1, 5);
    if (n != _cabem) {
      setState(() {
        _cabem = n;
        _refaz();
      });
    }
  }

  List<TipoObra> get _tipos => widget.ler ? TipoObra.ler : TipoObra.ver;
  void _refaz() => _ids = [
    for (final o in widget.loja.lista(_tipos, const [Estado.andamento]).take(_cabem)) o.id,
  ];

  @override
  void didUpdateWidget(EmAndamento oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.loja != widget.loja) {
      _solta();
      _solta = widget.loja.ouve(_mudou);
    }
    if (oldWidget.ler == widget.ler && oldWidget.loja == widget.loja) return;
    final s = calmo(context);
    _velhos = s ? const [] : _ids;
    for (final t in _saindo.values) {
      t.cancel();
    }
    _saindo.clear();
    _refaz();
    _t
      ..troca(0, 1, duracao: 220, atraso: 40, de: 0, seco: s)
      ..troca(1, 0, duracao: 90, curva: Curves.easeIn, de: 1, seco: s);
  }

  void _mudou(String id, Que que) {
    if (!mounted) return;
    final o = widget.loja.get(id);
    setState(() {
      if (o == null) {
        _ids = [..._ids]..remove(id);
      } else if (_ids.contains(id)) {
        if (o.estado != Estado.andamento) {
          _saindo[id] ??= Timer(const Duration(milliseconds: 900), () {
            _saindo.remove(id);
            if (mounted) setState(() => _ids = [..._ids]..remove(id));
          });
        } else {
          _saindo.remove(id)?.cancel();
        }
      } else if (o.estado == Estado.andamento && _tipos.contains(o.tipo) && _ids.length < _cabem) {
        _ids = [..._ids, id];
      }
    });
  }

  @override
  void dispose() {
    _solta();
    for (final t in _saindo.values) {
      t.cancel();
    }
    _t.dispose();
    super.dispose();
  }

  Widget _linhas(List<String> ids) => Flip<String>(
    itens: ids,
    id: (i) => i,
    entra: false,
    item: (_, id) => _Linha(id: id, loja: widget.loja, aoAbrir: widget.aoAbrir),
    monta: (_, l) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 2, children: l),
  );

  @override
  Widget build(BuildContext context) {
    if (_ids.isEmpty && _velhos.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TituloLateral('Em andamento'),
        Stack(
          children: [
            if (_velhos.isNotEmpty)
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: ExcludeFocus(
                      child: Movido(repinta: _t, opacidade: () => _t[1].clamp(0, 1), child: _linhas(_velhos)),
                    ),
                  ),
                ),
              ),
            Movido(
              repinta: _t,
              opacidade: () => _t[0].clamp(0, 1),
              transforma: (_) => Matrix4.translationValues(0, 6 * (1 - _t[0]), 0),
              child: KeyedSubtree(key: ValueKey(widget.ler), child: _linhas(_ids)),
            ),
          ],
        ),
      ],
    );
  }
}

class _Linha extends StatefulWidget {
  const _Linha({required this.id, required this.loja, required this.aoAbrir});
  final String id;
  final LojaEntretenimento loja;
  final void Function(String id, Rect? capa) aoAbrir;
  @override
  State<_Linha> createState() => _LinhaState();
}

class _LinhaState extends State<_Linha> {
  final _capa = GlobalKey();
  Timer? _verde;

  @override
  void dispose() {
    _verde?.cancel();
    super.dispose();
  }

  static String _curto(Titulo o) => o.estado == Estado.fim
      ? 'Terminado'
      : o.serial
      ? o.textoDoEpisodio(o.em)
      : o.filme
      ? o.parada
      : '${o.vols == null ? '' : 'vol. ${o.v} · '}pág. ${o.p}';

  @override
  Widget build(BuildContext context) {
    final o = widget.loja.get(widget.id);
    if (o == null) return const SizedBox(height: 46);
    final x = o.serial ? o.seguinte : null;
    return SizedBox(
      height: 46,
      child: Stack(
        alignment: Alignment.centerRight,
        children: [
          Clicavel(
            rotulo: o.titulo,
            escala: 1,
            raio: 12,
            aoTocar: () => widget.aoAbrir(o.id, retanguloGlobal(_capa.currentContext)),
            construtor: (_, c) => Container(
              padding: const EdgeInsets.only(left: 10, right: 6),
              decoration: BoxDecoration(
                color: Color.fromRGBO(255, 255, 255, c.apontado ? .34 : 0),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  SizedBox(
                    key: _capa,
                    width: 24,
                    height: 36,
                    child: Capa(
                      o,
                      raio: 4,
                      fonte: 8,
                      sombra: const [
                        BoxShadow(color: Color.fromRGBO(20, 24, 40, .22), offset: Offset(0, 1), blurRadius: 4),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          o.titulo,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: figtree(14, peso: 500, altura: 1.25),
                        ),
                        Rola(_curto(o), estilo: figtree(12, altura: 1.25, cor: Cores.apagado, numerosIguais: true)),
                      ],
                    ),
                  ),
                  if (x != null || _verde != null) const SizedBox(width: 32),
                ],
              ),
            ),
          ),
          if (x != null || _verde != null)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Clicavel(
                rotulo: x == null ? 'Visto' : 'Vi o episódio ${x.e} de ${o.titulo}',
                escala: .9,
                aoTocar: () {
                  widget.loja.avanca(o.id);
                  _verde?.cancel();
                  setState(() {
                    _verde = Timer(
                      const Duration(milliseconds: 700),
                      () => mounted ? setState(() => _verde = null) : null,
                    );
                  });
                },
                construtor: (_, c) => Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _verde != null ? const Color(0xff2e8b63) : Cores.tinta.withValues(alpha: c.apontado ? 1 : 0),
                  ),
                  child: Icone(
                    Icones.certo,
                    tamanho: 17,
                    traco: 2.2,
                    cor: c.apontado || _verde != null ? const Color(0xffffffff) : Cores.apagado,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
