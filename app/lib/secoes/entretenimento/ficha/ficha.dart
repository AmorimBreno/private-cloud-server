import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../palco.dart';
import '../pele.dart';
import 'pagina.dart';

class _Item {
  _Item(this.id, {this.vemDe = 0, this.lugar = 0, this.vizinhos});
  final String id;
  final int vemDe;

  /// Posição na fila de quem está passando.
  double lugar;
  List<_Item>? vizinhos;
  final chave = GlobalKey<PaginaFichaState>();

  /// De onde a imagem saiu.
  PartidaState? partida;

  /// Saiu de um lugar fora do painel (a barra lateral) ou de uma capa solta.
  Rect? solta;
  bool saindo = false;
}

/// A tela de detalhe por cima da vista: abre com a imagem viajando do cartão,
/// passa de uma obra para a vizinha e fecha devolvendo a imagem ao lugar.
class FichaEnt extends StatefulWidget {
  const FichaEnt({super.key, required this.palco, this.loja, this.adiciona, this.agenda, this.edita, this.remove, this.folga = (24, 20), required this.fundo});
  final Palco palco;

  /// Outra coleção, para a ficha de quem ainda não entrou.
  final LojaEntretenimento? loja;
  final void Function(Titulo o, Rect capa)? adiciona;
  final void Function(String id, Rect? capa)? agenda;
  final void Function(String id)? edita, remove;

  final (double, double) folga;

  /// A vista de trás, que recua enquanto a ficha chega.
  final Widget fundo;

  @override
  State<FichaEnt> createState() => FichaEntState();
}

class FichaEntState extends State<FichaEnt> with TickerProviderStateMixin implements DonoDaPagina {
  final _itens = <_Item>[];
  final _k = ValueNotifier<double>(0);
  final _foco = FocusScopeNode(debugLabel: 'ficha');
  final _porCima = OverlayPortalController();
  final _fila = Mola([0], rigidez: const Rigidez(230, 29), eps: .002);
  FocusNode? _antes;

  String? get aberta => _atual?.id;

  /// Ainda há ficha na tela, mesmo que indo embora.
  bool get ocupada => _itens.isNotEmpty;
  _Item? get _atual => _itens.where((i) => !i.saindo).lastOrNull;

  @override
  LojaEntretenimento get loja => widget.loja ?? widget.palco.loja;
  @override
  void Function(Titulo o, Rect capa)? get adiciona => widget.adiciona;
  @override
  void Function(String id, Rect? capa)? get agenda => widget.agenda;
  @override
  void Function(String id)? get edita => widget.edita;
  @override
  void Function(String id)? get remove => widget.remove;

  @override
  (double, double) get folga => widget.folga;

  VoidCallback? _solta;
  @override
  void initState() {
    super.initState();
    _solta = loja.ouve((id, que) {
      if (que == Que.saiu && _atual?.id == id) fecha();
    });
  }

  Rect get _eu => retanguloGlobal(context) ?? Rect.zero;

  /// Quanto de [r] (na janela) se vê neste painel, e o que os lados cortam.
  (double, EdgeInsets?) _visto(Rect r) {
    final v = r.intersect(_eu);
    if (v.width <= 0 || v.height <= 0) return (0, null);
    final c = EdgeInsets.fromLTRB(
      (v.left - r.left) / r.width,
      (v.top - r.top) / r.height,
      (r.right - v.right) / r.width,
      (r.bottom - v.bottom) / r.height,
    );
    final corta = [c.left, c.top, c.right, c.bottom].any((x) => x >= .004);
    return (v.width * v.height / (r.width * r.height), corta ? c : null);
  }

  /// O melhor lugar desta obra na vista: só vale o que está mesmo à mostra.
  PartidaState? _acha(String id) {
    PartidaState? m;
    var a = .35;
    for (final p in widget.palco.partidas) {
      if (p.id != id || !p.mounted) continue;
      final r = p.lugar;
      if (r == null || r.width < 4 || !_vista(p)) continue;
      final (v, _) = _visto(r);
      // entre dois lugares inteiros, o cartão largo ganha
      if (v > a || (v >= a && p.cena)) (m, a) = (p, v);
    }
    return m;
  }

  final _fundo = GlobalKey();
  bool _vista(PartidaState p) {
    var dentro = false, escondida = false;
    p.context.visitAncestorElements((e) {
      if (e.widget case Offstage(offstage: true)) escondida = true;
      if (e == _fundo.currentContext) dentro = true;
      return !dentro && !escondida;
    });
    return dentro && !escondida;
  }

  void abre(String id, {PartidaState? de, Rect? lugar}) {
    if (loja.get(id) == null || _atual?.id == id) return;
    final volta = _itens.where((i) => i.saindo && i.id == id).firstOrNull;
    if (volta != null && _atual == null && volta.chave.currentState?.viagem.de != null) {
      volta.saindo = false;
      volta.chave.currentState!
        ..saindo = false
        ..viagem.reabre(() => _pousou(volta));
      _prende();
      setState(() {});
      return;
    }
    if (de == null && lugar != null && _atual == null) de = _acha(id);
    final i = _Item(id)
      ..partida = de
      ..solta = de == null ? lugar : null;
    _desfila();
    setState(() => _itens.add(i));
    _prende();
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _parte(i) : null);
  }

  void _parte(_Item i) {
    final p = i.chave.currentState;
    if (p == null) return;
    final eu = _eu, seco = calmo(context), o = loja.get(i.id)!;
    var r = i.partida?.lugar ?? i.solta;
    if (seco || r == null || r.width < 3) r = null;
    final larga = !o.leitura && (i.partida?.cena ?? false);
    final dentro = r != null && (i.partida != null || _visto(r).$1 > .5);
    final destino = p.lugarDa(larga: larga)!.shift(-eu.topLeft);
    final t = i.partida?.lugarDoTitulo;
    if (larga && t != null && r != null) {
      p.levaTitulo((lugar: t.shift(-eu.topLeft), fonte: i.partida!.fonteTitulo));
      p.sobePoster();
    }
    p.viagem.addListener(_acompanha);
    p.viagem.parte(
      origem: r?.shift(-eu.topLeft),
      destino: destino,
      area: eu.size,
      raio: i.partida?.raio ?? 4,
      larga: larga,
      sopro: r != null && !dentro,
      corte: r != null && dentro ? _visto(r).$2 : null,
      seco: seco,
      aoFim: () => _pousou(i),
    );
    if (r != null) i.partida?.oculta = true;
    setState(() {});
  }

  void _pousou(_Item i) {
    if (!mounted) return;
    i.partida?.oculta = false;
    setState(() {
      _itens.removeWhere((x) => x != i && !x.saindo && _itens.indexOf(x) < _itens.indexOf(i));
    });
    _acompanha();
  }

  void _acompanha() {
    var k = 0.0;
    var fora = false;
    for (final i in _itens) {
      final v = i.chave.currentState?.viagem;
      if (v == null) continue;
      if (v.u > k) k = v.u;
      if (v.sopro && v.de != null) fora = true;
    }
    _k.value = k.clamp(0, 1);
    if (fora != _porCima.isShowing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) fora ? _porCima.show() : _porCima.hide();
      });
    }
  }

  void _prende() {
    if (!_foco.hasFocus) _antes = FocusManager.instance.primaryFocus;
    _foco.requestFocus();
  }

  @override
  void fecha() {
    final i = _atual, p = i?.chave.currentState;
    if (i == null || p == null) return;
    final d = _desfila();
    for (final x in _itens.where((x) => x != i && !x.saindo).toList()) {
      _itens.remove(x);
    }
    final eu = _eu, seco = calmo(context), voava = p.viagem.voa;
    var de = i.partida;
    if (!voava) {
      final r = de?.lugar;
      if (r == null || de!.id != i.id || !_vista(de) || _visto(r).$1 < .3) de = _acha(i.id);
    }
    if (de != i.partida) i.partida?.oculta = false;
    i
      ..partida = de
      ..saindo = true;
    final solta = de == null ? i.solta : null, r = seco ? null : (de?.lugar ?? solta);
    final o = loja.get(i.id), larga = o != null && !o.leitura && (de?.cena ?? false);
    p
      ..saindo = true
      ..textos(false);
    final t = de?.lugarDoTitulo;
    p.levaTitulo(larga && t != null ? (lugar: t.shift(-eu.topLeft), fonte: de!.fonteTitulo) : null);
    p.viagem.volta(
      origem: r?.shift(-eu.topLeft),
      destino: p.lugarDa(larga: voava ? p.viagem.larga : larga)!.shift(-eu.topLeft),
      area: eu.size,
      raio: de?.raio ?? 4,
      larga: larga,
      sopro: solta != null && _visto(solta).$1 < .5,
      corte: r != null && de != null ? _visto(r).$2 : null,
      desloca: d,
      persegue: () => (de?.lugar ?? solta)?.shift(-_eu.topLeft),
      seco: seco,
      aoFim: () {
        if (!mounted) return;
        de?.oculta = false;
        setState(() => _itens.remove(i));
        _acompanha();
      },
    );
    if (r != null) de?.oculta = true;
    setState(() {});
    final f = _antes;
    _foco.unfocus();
    // a vista de trás só volta a aceitar foco depois deste quadro
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _atual == null && f?.context != null) f!.requestFocus();
    });
  }

  // ---- a fila de quem está passando: uma mola só leva todos; pedir de novo
  // soma um lugar ao destino e aproveita o embalo
  @override
  void vizinha(int d) {
    final a = _atual;
    if (a == null) return;
    final l = loja.lista([loja.get(a.id)!.tipo]);
    if (l.length < 2) return;
    final id = l[(l.indexWhere((x) => x.id == a.id) + d + l.length) % l.length].id;
    a.chave.currentState?.viagem.termina();
    if (calmo(context)) {
      setState(() {
        _itens
          ..clear()
          ..add(_Item(id));
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _parte(_itens.last) : null);
      return;
    }
    final antes = [
      for (final x in [...?a.vizinhos, a])
        if (x.id != id && (x.lugar - a.lugar).abs() < 3) x,
    ];
    final n = _Item(id, vemDe: d, lugar: a.lugar + d, vizinhos: antes);
    setState(() => _itens.add(n));
    _fila.vai([n.lugar]).then((chegou) {
      if (chegou && mounted && _atual == n) setState(_desfila);
    });
    _foco.requestFocus();
  }

  /// Fica só quem está no centro. Devolve o quanto ele ainda estava fora do lugar.
  double _desfila() {
    final a = _atual;
    if (a?.vizinhos == null) return 0;
    final d = a!.lugar - _fila.valor;
    _fila.para();
    _itens.removeWhere((x) => x != a && !x.saindo);
    a
      ..lugar = 0
      ..vizinhos = null;
    _fila
      ..x[0] = 0
      ..visto[0] = 0
      ..v[0] = 0;
    return d.abs() < .01 ? 0 : d * 1.18;
  }

  @override
  void abreParecida(String id, GlobalKey capa) {
    final r = retanguloGlobal(capa.currentContext);
    abre(id, lugar: r);
  }

  KeyEventResult _tecla(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent || _atual == null) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.escape) {
      fecha();
    } else if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowRight) {
      vizinha(k == LogicalKeyboardKey.arrowLeft ? -1 : 1);
    } else if (k == LogicalKeyboardKey.keyZ &&
        (HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed)) {
      _atual!.chave.currentState?.desfaz();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    _solta?.call();
    _foco.dispose();
    _fila.dispose();
    _k.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cobre = _atual != null;
    return OverlayPortal(
      controller: _porCima,
      overlayChildBuilder: (_) => _foraDoPainel(),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Movido(
            repinta: _k,
            transforma: (s) => _k.value == 0 ? null : matrizCss(sx: 1 - .035 * _k.value, centro: s.center(Offset.zero)),
            child: ExcludeSemantics(
              excluding: cobre,
              child: IgnorePointer(
                ignoring: cobre,
                child: ExcludeFocus(
                  excluding: cobre,
                  child: TickerMode(enabled: !cobre, child: KeyedSubtree(key: _fundo, child: widget.fundo)),
                ),
              ),
            ),
          ),
          if (_itens.isNotEmpty)
            IgnorePointer(
              child: Movido(
                repinta: _k,
                opacidade: () => _k.value * .5,
                child: const ColoredBox(color: Color(0xff10121a)),
              ),
            ),
          FocusScope(
            node: _foco,
            onKeyEvent: _tecla,
            child: Stack(
              fit: StackFit.expand,
              children: [
                for (final i in _itens)
                  IgnorePointer(
                    key: ValueKey(i.chave),
                    ignoring: i != _atual,
                    child: ExcludeSemantics(
                      excluding: i != _atual,
                      child: Semantics(
                        scopesRoute: true,
                        namesRoute: true,
                        explicitChildNodes: true,
                        label: loja.get(i.id)?.titulo ?? '',
                        child: PaginaFicha(
                          key: i.chave,
                          id: i.id,
                          dono: this,
                          vemDe: i.vemDe,
                          fila: i.vizinhos == null ? null : (muda: _fila, d: () => i.lugar - _fila.valor),
                          vizinhos: i.vizinhos == null
                              ? null
                              : () => [
                                  for (final x in i.vizinhos!)
                                    if (loja.get(x.id) case final o?) (o: o, d: () => x.lugar - _fila.valor),
                                ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// A capa que ainda está fora do painel, por cima da barra lateral.
  Widget _foraDoPainel() {
    final i = _itens.where((i) => i.chave.currentState?.viagem.sopro ?? false).lastOrNull;
    final p = i?.chave.currentState;
    if (p == null || !p.mounted) return const SizedBox.shrink();
    return Positioned.fromRect(
      rect: p.viagem.para.shift(_eu.topLeft),
      child: IgnorePointer(child: ExcludeSemantics(child: p.peca(solta: true))),
    );
  }
}
