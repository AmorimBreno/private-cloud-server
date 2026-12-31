import 'dart:async';
import 'dart:collection';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../nucleo/nucleo.dart';
import '../../vidro/pasta.dart';
import 'arte.dart';

/// O estilo de uma pasta como o servidor guarda (`folder_style`):
/// `{color, stickers: [{sticker_id, x, y, rotation}]}`.
Map<String, Object?> estiloPasta(CorPasta cor, Iterable<(String, double, double, double)> figurinhas) => {
  'color': cor.id,
  'stickers': [
    for (final (id, x, y, g) in figurinhas) {'sticker_id': id, 'x': x, 'y': y, 'rotation': g},
  ],
};

CorPasta corDaPasta(Map<String, Object?> estilo) =>
    CorPasta.todas.firstWhere((c) => c.id == estilo['color'], orElse: () => CorPasta.vidro);

/// Monta a aparência das pastas. Os papéis são miniaturas do que há dentro;
/// sem elas, os papéis do design. Avisa quando uma miniatura chega.
class Peles extends ChangeNotifier {
  Peles(this.nucleo);
  final Nucleo nucleo;

  /// Quantos papéis de miniatura ficam guardados (92 KB cada).
  static const limite = 180;
  final LinkedHashMap<String, ui.Image> _papeis = LinkedHashMap();
  final Map<String, PedidoMiniatura> _pedidos = {};
  final Set<String> _sem = {};

  PelePasta de(ItemArquivo i) {
    final m = [for (final p in i.previas.take(3)) ?_papel(i.fonte, p)];
    final cor = corDaPasta(i.estilo);
    final arte = i.estilo['papers'];
    final nomes = arte is List && arte.length == 3 ? arte.cast<String?>() : const ['azul', null, 'verde'];
    // Pasta vazia não tem papel nenhum.
    ui.Image? padrao(int k) => i.itens == 0 || nomes[k] == null ? null : ArteArquivos.papel(nomes[k]!);
    return PelePasta(
      cor: cor,
      papel1: m.isNotEmpty ? m[0] : padrao(0),
      papel2: m.length > 2 ? m[1] : (m.isEmpty ? padrao(1) : null),
      papel3: m.length > 1 ? m.last : padrao(2),
      figurinhas: [
        if (i.estilo['stickers'] case final List<Object?> l)
          for (final s in l.take(3))
            if (s case {'sticker_id': final String id, 'x': final num x, 'y': final num y})
              Figurinha(
                ArteArquivos.figurinha(id),
                x.toDouble(),
                y.toDouble(),
                (((s as Map)['rotation'] as num?) ?? 0).toDouble(),
              ),
      ],
    );
  }

  ui.Image? _papel(String fonte, String id) {
    final ja = _papeis.remove(id);
    if (ja != null) return _papeis[id] = ja;
    if (_sem.contains(id) || _pedidos.containsKey(id)) return null;
    unawaited(_busca(fonte, id));
    return null;
  }

  Future<void> _busca(String fonte, String id) async {
    final p = _pedidos[id] = nucleo.miniaturas.pede(fonte, id, lado: 240, prioridade: -1);
    try {
      final m = await p.pronta;
      if (m == null) {
        _sem.add(id);
        return;
      }
      final c = await ui.instantiateImageCodec(m.bytes);
      final q = (await c.getNextFrame()).image;
      c.dispose();
      if (_fim) return q.dispose();
      _papeis[id] = _corta(q);
      q.dispose();
      // Quem ainda está na tela segura a própria referência.
      while (_papeis.length > limite) {
        _papeis.remove(_papeis.keys.first);
      }
      notifyListeners();
    } on Object {
      _sem.add(id);
    } finally {
      _pedidos.remove(id);
    }
  }

  /// O meio da foto na proporção do papel (80 × 96).
  static ui.Image _corta(ui.Image i) {
    const w = 138.0, h = 166.0;
    final g = ui.PictureRecorder();
    final src = Offset.zero & Size(i.width.toDouble(), i.height.toDouble());
    final f = applyBoxFit(BoxFit.cover, src.size, const Size(w, h));
    Canvas(g).drawImageRect(
      i,
      Alignment.center.inscribe(f.source, src),
      const Rect.fromLTWH(0, 0, w, h),
      Paint()..filterQuality = FilterQuality.medium,
    );
    return g.endRecording().toImageSync(w.toInt(), h.toInt());
  }

  bool _fim = false;
  @override
  void dispose() {
    _fim = true;
    for (final p in [..._pedidos.values]) {
      p.cancela();
    }
    super.dispose();
  }
}
