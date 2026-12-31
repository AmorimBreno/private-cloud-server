import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../movimento/mola.dart';
import '../../../movimento/pecas/pecas.dart';
import '../pecas.dart';

/// Peças que mudam de lugar: cada uma vai de onde era vista até o lugar novo.
/// Quem nasce acende; o que não está à vista não custa nada.
class Desliza {
  final passo = Mola([1], eps: .002, rigidez: Molas.lista);
  final _onde = <Object, BuildContext>{};
  final _de = <Object, Offset?>{};
  bool _pedido = false;

  void dispose() => passo.dispose();

  /// Chame antes de a tela mudar. [solta] diz de onde vem quem estava na mão.
  void antes({bool seco = false, (Object, Offset)? solta}) {
    if (_pedido) return;
    if (seco) {
      _de.clear();
      return;
    }
    final era = <Object, Offset>{for (final MapEntry(:key, :value) in _onde.entries) if (value.mounted) key: lugarDe(value).topLeft + (_de[key] ?? Offset.zero) * (1 - passo.valor)};
    if (solta != null) era[solta.$1] = solta.$2;
    if (era.isEmpty) return;
    _pedido = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pedido = false;
      _de.clear();
      var mexeu = false;
      for (final MapEntry(:key, :value) in _onde.entries) {
        if (!value.mounted) continue;
        final a = era[key], d = a == null ? null : a - lugarDe(value).topLeft;
        if (d != null && d.distance < .5) continue;
        _de[key] = d;
        mexeu = true;
      }
      if (!mexeu) return;
      passo.x[0] = passo.visto[0] = 0;
      unawaited(passo.vai([1]).then((ok) => ok ? _de.clear() : null));
    });
  }
}

class PecaQueDesliza extends StatefulWidget {
  const PecaQueDesliza({super.key, required this.desliza, required this.id, required this.child});
  final Desliza desliza;
  final Object id;

  final Widget child;
  @override
  State<PecaQueDesliza> createState() => _PecaQueDeslizaState();
}

class _PecaQueDeslizaState extends State<PecaQueDesliza> {
  Desliza get d => widget.desliza;

  @override
  void initState() {
    super.initState();
    d._onde[widget.id] = context;
  }

  @override
  void didUpdateWidget(PecaQueDesliza old) {
    super.didUpdateWidget(old);
    if (old.id == widget.id) return;
    if (d._onde[old.id] == context) d._onde.remove(old.id);
    d._onde[widget.id] = context;
  }

  @override
  void dispose() {
    if (d._onde[widget.id] == context) d._onde.remove(widget.id);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Movido(
    repinta: d.passo,
    opacidade: () => d._de.containsKey(widget.id) && d._de[widget.id] == null ? d.passo.valor.clamp(0, 1) : 1,
    transforma: (_) {
      final o = d._de[widget.id];
      if (o == null || d.passo.valor == 1) return null;
      final k = 1 - d.passo.valor;
      return Matrix4.translationValues(o.dx * k, o.dy * k, 0);
    },
    child: widget.child,
  );
}
