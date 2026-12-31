import 'dart:convert';
import 'dart:developer';
import 'dart:io';
import 'dart:isolate';

/// Só para achar onde o tempo vai: precisa de `--enable-vmservice`.
Future<void> perfil(int a, int z, String nome, {String filtro = ''}) async {
  final uri = (await Service.getInfo()).serverUri;
  if (uri == null) return;
  final ws = await WebSocket.connect(uri.replace(scheme: 'ws', path: '${uri.path}ws').toString());
  ws.add(jsonEncode({
    'jsonrpc': '2.0', 'id': 1, 'method': 'getCpuSamples', //
    'params': {'isolateId': Service.getIsolateId(Isolate.current), 'timeOriginMicros': a, 'timeExtentMicros': z - a},
  }));
  final txt = await ws.first as String; print(txt.substring(0, txt.length < 300 ? txt.length : 300));
  final r = (jsonDecode(txt) as Map)['result'] as Map;
  final f = [for (final x in r['functions'] as List) ((x as Map)['function'] as Map)];
  String n(int i) {
    final o = f[i]['owner'];
    return '${o is Map ? o['name'] ?? '' : ''}.${f[i]['name']}';
  }

  final dentro = <String, int>{}, si = <String, int>{};
  final am = r['samples'] as List;
  for (final s in am) {
    final p = (s as Map)['stack'] as List;
    if (p.isEmpty) continue;
    si.update(n(p.first as int), (v) => v + 1, ifAbsent: () => 1);
    for (final k in {for (final i in p) n(i as int)}) {
      dentro.update(k, (v) => v + 1, ifAbsent: () => 1);
    }
  }
  void top(String t, Map<String, int> m, int q) {
    final l = m.entries.where((e) => q < 50 || RegExp(r'^(_?[A-Z]\w*(State)?\.build|PipelineOwner|BuildOwner|LojaC|Leitura|Regra|_Vista|Vista|Arranjo|\.\w)|erform[LR]|Controle|TextPainter|compara|Fluxo|_?Cart|Pinta|Raster|toImage|Picture|Paragraph|markNeeds').hasMatch(e.key) && !RegExp('^\\.(\\[Nat|<ano|dart)').hasMatch(e.key)).toList()..sort((a, b) => b.value - a.value);
    // ignore: avoid_print
    print('$nome $t (${am.length} amostras, ${(z - a) ~/ 1000} ms): '
        '${l.take(q).map((e) => '${e.key} ${(e.value * 100 / am.length).toStringAsFixed(1)}').join(' | ')}');
  }

  top('proprio', si, 25);
  top('dentro', dentro, 60);
  await ws.close();
}
