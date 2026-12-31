import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../cartoes/base.dart';
import 'controle.dart';
import 'pecas.dart';

/// A lupa do cabeçalho: abre o campo para a esquerda e lista o que achou.
class CamadaDeBusca extends StatefulWidget {
  const CamadaDeBusca(this.c, {super.key});
  final ControleCalendario c;
  @override
  State<CamadaDeBusca> createState() => _CamadaDeBuscaState();
}

class _CamadaDeBuscaState extends State<CamadaDeBusca> {
  final _t = TextEditingController();
  final _f = FocusNode();
  final _rola = ScrollController();
  List<Evento> _l = const [];
  int _i = 0;
  ControleCalendario get c => widget.c;

  @override
  void initState() {
    super.initState();
    c.buscando.addListener(_muda);
  }

  @override
  void dispose() {
    c.buscando.removeListener(_muda);
    _t.dispose();
    _f.dispose();
    _rola.dispose();
    super.dispose();
  }

  void _muda() {
    if (!c.buscando.value) _t.clear();
    setState(() => _l = const []);
    if (c.buscando.value) WidgetsBinding.instance.addPostFrameCallback((_) => _f.requestFocus());
  }

  void _acha(String q) {
    final hoje = Agora.hoje, l = c.loja.busca(q);
    final futuros = [for (final e in l) if (e.ultimoDia.compareTo(hoje) >= 0) e];
    final passados = [for (final e in l.reversed) if (e.ultimoDia.compareTo(hoje) < 0) e];
    setState(() {
      _i = 0;
      _l = [...futuros, ...passados].take(40).toList();
    });
  }

  void _vai(Evento e) {
    c.buscando.value = false;
    c.vai(d: e.d);
    // depois que a vista chegar lá
    Future<void>.delayed(const Duration(milliseconds: 360), () {
      if (!mounted) return;
      c.viva?.acena(e.id);
      c.espia(e, de: c.viva?.lugar(e.id)?.$1 ?? c.viva?.lugarDoDia(e.d));
    });
  }

  void _anda(int s) {
    if (_l.isEmpty) return;
    setState(() => _i = (_i + s) % _l.length);
    if (_rola.hasClients) {
      final y = _i * 58.0, p = _rola.position;
      if (y < p.pixels) _rola.jumpTo(y);
      if (y + 58 > p.pixels + p.viewportDimension) _rola.jumpTo(min(p.maxScrollExtent, y + 58 - p.viewportDimension));
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, z) {
      final on = c.buscando.value, w = min(440.0, z.maxWidth - 56);
      return Stack(
        children: [
          if (!on)
            Positioned(
              right: 28,
              top: 19,
              child: BotaoRedondo('Buscar eventos', Icones.busca, () => c.buscando.value = true, casa: 38, tamanho: 18, fundo: .055),
            ),
          if (on) ...[
            Positioned.fill(
              child: Listener(behavior: HitTestBehavior.opaque, onPointerDown: (_) => c.buscando.value = false),
            ),
            Positioned(
              right: 28,
              top: 19,
              width: w,
              height: 38,
              child: Anda(
                alvo: 1,
                de: 38 / w,
                ms: 260,
                construtor: (_, v) => Align(
                  alignment: Alignment.centerRight,
                  child: AnimatedBuilder(
                    animation: v,
                    builder: (_, f) => ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: Align(alignment: Alignment.centerRight, widthFactor: v.value.clamp(0, 1), child: f),
                    ),
                    child: CallbackShortcuts(
                      bindings: {
                        const SingleActivator(LogicalKeyboardKey.escape): () => c.buscando.value = false,
                        const SingleActivator(LogicalKeyboardKey.arrowDown): () => _anda(1),
                        const SingleActivator(LogicalKeyboardKey.arrowUp): () => _anda(-1),
                      },
                      child: Container(
                        width: w,
                        padding: const EdgeInsets.only(left: 14, right: 5),
                        decoration: BoxDecoration(
                          color: branco,
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(color: tintaForte, width: 2),
                        ),
                        child: Row(
                          children: [
                            const Icone(Icones.busca, tamanho: 17, cor: tintaForte),
                            const SizedBox(width: 10),
                            Expanded(
                              child: CampoTexto(
                                rotulo: 'Buscar eventos',
                                dica: 'Buscar eventos',
                                controller: _t,
                                focusNode: _f,
                                estilo: figtree(14.5, peso: 500),
                                aoMudar: _acha,
                                aoEnviar: (_) => _l.isEmpty ? null : _vai(_l[_i]),
                              ),
                            ),
                            BotaoRedondo('Fechar a busca', Icones.agendaX, () => c.buscando.value = false, casa: 28, tamanho: 14, dica: false),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (_t.text.trim().isNotEmpty)
              Positioned(
                right: 28,
                top: 65,
                width: w,
                child: Container(
                  constraints: BoxConstraints(maxHeight: min(470, z.maxHeight - 90)),
                  decoration: BoxDecoration(
                    color: branco,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: const [
                      BoxShadow(color: Color.fromRGBO(22, 24, 40, .06), spreadRadius: 1),
                      BoxShadow(color: Color.fromRGBO(20, 24, 50, .22), offset: Offset(0, 18), blurRadius: 50),
                    ],
                  ),
                  child: _l.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(22),
                          child: Text.rich(
                            TextSpan(
                              text: 'Nada com ',
                              children: [TextSpan(text: _t.text.trim(), style: figtree(14.5, peso: 700))],
                            ),
                            style: figtree(14.5, peso: 500, cor: Cores.apagado),
                          ),
                        )
                      : ClipRRect(
                          borderRadius: BorderRadius.circular(24),
                          child: ListView.builder(
                            controller: _rola,
                            shrinkWrap: true,
                            padding: const EdgeInsets.all(8),
                            itemExtent: 58,
                            itemCount: _l.length,
                            itemBuilder: (_, i) => _linha(i),
                          ),
                        ),
                ),
              ),
          ],
        ],
      );
    },
  );

  String _sub(Evento e) => [
    longe(e.d).contains('dias') ? diasSemana[diaSemana(e.d)] : longe(e.d),
    if (e.perna != null) e.perna! else if (e.dia) e.t.nome.toLowerCase() else e.quando,
  ].join(', ');

  Widget _linha(int i) {
    final e = _l[i], q = _t.text.trim().toLowerCase(), k = tonsCartao(e.cor);
    final j = e.titulo.toLowerCase().indexOf(q), foi = e.ultimoDia.compareTo(Agora.hoje) < 0;
    final estilo = figtree(15, peso: 600, cor: foi ? const Color(0xff6a707c) : tintaForte);
    return MouseRegion(
      onEnter: (_) => setState(() => _i = i),
      child: Clicavel(
        rotulo: '${e.titulo}, ${dataLonga(e.d)}',
        raio: 17,
        escala: 1,
        aoTocar: () => _vai(e),
        construtor: (_, _) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: i == _i ? const Color.fromRGBO(22, 24, 29, .055) : null,
            borderRadius: BorderRadius.circular(17),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 34,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Txt('${diaDo(e.d)}', 19, linha: 20, peso: 700, iguais: true),
                    Txt(meses[mes(e.d) - 1].substring(0, 3), 12, linha: 14, cor: Cores.apagado),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: k.fundo, borderRadius: BorderRadius.circular(11)),
                child: Icone(e.t.icone, tamanho: 19, cor: k.tinta),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      j < 0
                          ? TextSpan(text: e.titulo)
                          : TextSpan(
                              children: [
                                TextSpan(text: e.titulo.substring(0, j)),
                                TextSpan(
                                  text: e.titulo.substring(j, j + q.length),
                                  style: const TextStyle(backgroundColor: Color(0xffffe894)),
                                ),
                                TextSpan(text: e.titulo.substring(j + q.length)),
                              ],
                            ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: estilo,
                    ),
                    Txt(_sub(e), 13, cor: Cores.apagado, linhas: 1),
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
