import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../pele.dart';
import 'cartao.dart';

/// Um cartão a caminho de outra fileira ou do aviso.
class Voo {
  Voo(this.id, {required this.de, required this.para, required this.sai, required this.chega, this.fila, this.raio = (14, 14), this.fixo = false, this.aoFim});
  final String id;

  /// Lugares na janela.
  final Rect de, para;
  final Widget sai, chega;

  /// A fileira que recebe; nula quando o destino é o aviso.
  final TipoCartao? fila;
  final (double, double) raio;

  /// O destino não anda com a rolagem.
  final bool fixo;
  final VoidCallback? aoFim;
}

/// Os cartões que estão no ar agora.
class Voos extends ChangeNotifier {
  final _v = <String, Voo>{};
  Iterable<Voo> get todos => _v.values;
  Voo? operator [](String id) => _v[id];

  void leva(Voo v) {
    _v.remove(v.id)?.aoFim?.call();
    _v[v.id] = v;
    notifyListeners();
  }

  void fim(String id, [Voo? so]) {
    final v = _v[id];
    if (v == null || (so != null && so != v)) return;
    _v.remove(id);
    notifyListeners();
    v.aoFim?.call();
  }
}

/// Desenha os [Voos] por cima da página, acompanhando a rolagem.
class CamadaVoos extends StatelessWidget {
  const CamadaVoos({super.key, required this.voos, required this.rolagem});
  final Voos voos;
  final ScrollController rolagem;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: ExcludeFocus(
        child: ListenableBuilder(
          listenable: voos,
          builder: (context, _) => Stack(
            fit: StackFit.expand,
            children: [
              for (final v in voos.todos)
                _Voa(key: ObjectKey(v), voo: v, rolagem: rolagem, aoFim: () => voos.fim(v.id, v)),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Voa extends StatefulWidget {
  const _Voa({super.key, required this.voo, required this.rolagem, required this.aoFim});
  final Voo voo;
  final ScrollController rolagem;
  final VoidCallback aoFim;
  @override
  State<_Voa> createState() => _VoaState();
}

class _VoaState extends State<_Voa> with SingleTickerProviderStateMixin {
  final _a = ViajaControle(), _b = ViajaControle();
  late final _t = TransicoesCss(this, [Transicao(duracao: 170, atraso: 70, curva: curvaEase)]);
  late final double _s0 = widget.rolagem.hasClients ? widget.rolagem.offset : 0;

  @override
  void initState() {
    super.initState();
    final v = widget.voo;
    _b
        .vai(de: v.de, modo: ModoViagem.janela, raio: v.raio, rigidez: Molas.viaja)
        .then((_) => mounted ? widget.aoFim() : null);
    _a.vai(para: v.para, modo: ModoViagem.janela, raio: v.raio, rigidez: Molas.viaja);
    _t.vai(0, 1);
    _s0;
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.voo;
    final o = (context.findAncestorRenderObjectOfType<RenderStack>()?.localToGlobal(Offset.zero)) ?? Offset.zero;
    return Movido(
      repinta: widget.rolagem,
      transforma: (_) => v.fixo || !widget.rolagem.hasClients
          ? null
          : Matrix4.translationValues(0, _s0 - widget.rolagem.offset, 0),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fromRect(rect: v.para.shift(-o), child: Viaja(controle: _b, child: v.chega)),
          Positioned.fromRect(
            rect: v.de.shift(-o),
            child: Movido(repinta: _t, opacidade: () => 1 - _t[0], child: Viaja(controle: _a, child: v.sai)),
          ),
        ],
      ),
    );
  }
}
