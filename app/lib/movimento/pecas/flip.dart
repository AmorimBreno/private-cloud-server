import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../mola.dart';
import 'base.dart';

/// Lista que se reorganiza (`MOV.flip`): cada item vai do lugar em que era
/// visto para o novo, com a velocidade que tinha; os novos entram em cadeia e
/// os que saem apagam encolhendo, por cima.
///
/// A animação começa quando a lista de ids (ou [versao]) muda. [monta] recebe
/// os itens já embrulhados, na ordem de [itens], e monta o layout que quiser;
/// o conteúdo de cada um só é construído quando o layout o usa, então serve
/// também para listas preguiçosas (embrulhe a rolagem inteira).
class Flip<T> extends StatefulWidget {
  const Flip({
    super.key,
    required this.itens,
    required this.id,
    required this.item,
    required this.monta,
    this.versao,
    this.entra = true,
    this.sai = true,
    this.tamanho = false,
    this.sobe = 10,
    this.cadeia = 18,
    this.rigidez = Molas.lista,
  });

  final List<T> itens;
  final Object Function(T) id;
  final Widget Function(BuildContext, T) item;
  final Widget Function(BuildContext, List<Widget>) monta;

  /// Mude quando o layout muda sem mudar a lista (colunas, um título).
  final Object? versao;
  final bool entra;
  final bool sai;

  /// Anima também o tamanho (escala) de quem muda de tamanho.
  final bool tamanho;

  /// De quantos px abaixo o item novo sobe.
  final double sobe;

  /// Atraso entre um item novo e o seguinte, em ms (no máximo 8 degraus).
  final double cadeia;
  final Rigidez rigidez;

  @override
  State<Flip<T>> createState() => FlipState<T>();
}

/// x, y em px; sx, sy, opacidade em %.
const _repouso = [0.0, 0.0, 100.0, 100.0, 100.0];

class _Fantasma<T> {
  _Fantasma(this.id, this.dado, this.onde, this.mola);
  final Object id;
  final T dado;
  final Rect onde;
  final Mola mola;
}

abstract class _DonoDoFlip {
  void _prepara(Object id, _RenderItem r);
  Mola? _mola(Object id);
  Map<Object, _RenderItem> get _renders;
}

class FlipState<T> extends State<Flip<T>> implements _DonoDoFlip {
  final _raiz = GlobalKey();
  @override
  final _renders = <Object, _RenderItem>{};
  final _molas = <Object, Mola>{};
  final _fantasmas = <_Fantasma<T>>[];
  List<Object> _ids = const [];
  Map<Object, T> _dados = const {};

  // A mudança deste quadro.
  Map<Object, Rect>? _de;
  Set<Object> _novos = const {};
  final _feitos = <Object>{};
  int _ordem = 0;
  Size _tela = Size.infinite;

  /// Itens (e fantasmas) ainda em movimento.
  int get emMovimento => _molas.length + _fantasmas.length;

  @override
  Mola? _mola(Object id) => _molas[id];

  @override
  void initState() {
    super.initState();
    _guarda();
  }

  void _guarda() {
    _dados = {for (final t in widget.itens) widget.id(t): t};
    _ids = [for (final t in widget.itens) widget.id(t)];
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tela = MediaQuery.maybeSizeOf(context) ?? Size.infinite;
    if (!TickerMode.valuesOf(context).enabled) _limpa();
  }

  @override
  void didUpdateWidget(Flip<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    final antes = _ids, dados = _dados;
    _guarda();
    if (listEquals(antes, _ids) && oldWidget.versao == widget.versao) return;
    if (calmo(context) || !TickerMode.valuesOf(context).enabled) {
      _limpa();
      return;
    }
    final raiz = _raiz.currentContext?.findRenderObject();
    if (raiz == null) return;
    // Mede onde cada item é visto agora, antes de o layout mudar.
    final de = <Object, Rect>{
      for (final MapEntry(key: id, value: r) in _renders.entries)
        if (r.attached && r.hasSize && r.child != null)
          id: MatrixUtils.transformRect(
            r.child!.getTransformTo(raiz),
            Offset.zero & r.child!.size,
          ),
    };
    final agora = _ids.toSet();
    for (final id in antes) {
      if (agora.contains(id)) continue;
      final a = _molas.remove(id);
      final onde = de[id];
      if (widget.sai && onde != null) _sai(id, dados[id] as T, onde, a);
      a?.dispose();
    }
    _fantasmas.removeWhere((f) {
      if (!agora.contains(f.id)) return false;
      f.mola.dispose();
      return true;
    });
    _de = de;
    _novos = agora.difference(antes.toSet());
    _feitos.clear();
    _ordem = 0;
    for (final r in _renders.values) {
      r.markNeedsPaint();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _de = null);
  }

  void _sai(Object id, T dado, Rect onde, Mola? a) {
    final f = _Fantasma<T>(
      id,
      dado,
      onde,
      Mola([a?.x[4] ?? 100, 100], rigidez: Molas.pilula),
    );
    _fantasmas.add(f);
    f.mola.vai([0, 94]).then((chegou) {
      if (!chegou || !mounted) return;
      setState(() => _fantasmas.remove(f));
      f.mola.dispose();
    });
  }

  /// Chamado na pintura do item, com o layout novo pronto.
  @override
  void _prepara(Object id, _RenderItem r) {
    final de = _de;
    if (de == null || !_feitos.add(id)) return;
    final raiz = _raiz.currentContext?.findRenderObject();
    if (raiz == null) return;
    final novo = MatrixUtils.transformRect(
      r.getTransformTo(raiz),
      Offset.zero & r.size,
    );
    final naTela = r.localToGlobal(Offset.zero) & r.size;
    final fora = naTela.bottom < -80 || naTela.top > _tela.height + 80;
    var mola = _molas[id];
    final d = de[id];
    final List<double> x;
    var v = List<double>.filled(5, 0);
    var espera = 0.0;
    if (d != null) {
      final sx = widget.tamanho
          ? d.width / novo.width * 100
          : mola?.x[2] ?? 100;
      final sy = widget.tamanho
          ? d.height / novo.height * 100
          : mola?.x[3] ?? 100;
      x = [
        d.left - novo.left - novo.width / 2 * (1 - sx / 100),
        d.top - novo.top - novo.height / 2 * (1 - sy / 100),
        sx,
        sy,
        mola?.x[4] ?? 100,
      ];
      if (mola != null) {
        v = List.of(mola.v);
        espera = mola.espera;
      } else if (x[0].abs() + x[1].abs() + (sx - 100).abs() + (sy - 100).abs() <
          .6) {
        return;
      }
      // saiu de fora da tela e continua fora: ninguém vê
      final antesY = naTela.top + d.top - novo.top;
      if (fora && (antesY > _tela.height + 80 || antesY + d.height < -80)) {
        _molas.remove(id)?.dispose();
        return;
      }
    } else {
      if (!widget.entra || fora || !_novos.contains(id)) return;
      x = [0, widget.sobe, 96, 96, 0];
      espera = math.min(_ordem++, 8) * widget.cadeia;
    }
    mola ??= _molas[id] = Mola(x, rigidez: widget.rigidez);
    mola.x.setAll(0, x);
    mola.visto.setAll(0, x);
    mola.vai(_repouso, v: v, espera: espera).then((chegou) {
      if (!chegou || _molas[id] != mola) return;
      _molas.remove(id);
      _renders[id]
        ?..repinta = null
        ..markNeedsPaint();
      mola!.dispose();
    });
  }

  void _limpa() {
    _de = null;
    for (final r in _renders.values) {
      r.repinta = null;
      r.markNeedsPaint();
    }
    for (final m in _molas.values) {
      m.dispose();
    }
    _molas.clear();
    for (final f in _fantasmas) {
      f.mola.dispose();
    }
    _fantasmas.clear();
  }

  @override
  void dispose() {
    for (final m in _molas.values) {
      m.dispose();
    }
    for (final f in _fantasmas) {
      f.mola.dispose();
    }
    super.dispose();
  }

  Widget _conteudo(T dado) => Builder(builder: (c) => widget.item(c, dado));

  @override
  Widget build(BuildContext context) => KeyedSubtree(
    key: _raiz,
    child: _Raiz(
      child: Stack(
        fit: StackFit.passthrough,
        clipBehavior: Clip.none,
        children: [
          widget.monta(context, [
            for (final t in widget.itens)
              _ItemFlip(
                key: ValueKey(widget.id(t)),
                dono: this,
                id: widget.id(t),
                child: _conteudo(t),
              ),
          ]),
          for (final f in _fantasmas)
            Positioned.fromRect(
              key: ValueKey(('saindo', f.id)),
              rect: f.onde,
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: ExcludeFocus(
                    child: Movido(
                      repinta: f.mola,
                      opacidade: () => (f.mola.visto[0] / 100).clamp(0, 1),
                      transforma: (s) => matrizCss(
                        sx: f.mola.visto[1] / 100,
                        centro: s.center(Offset.zero),
                      ),
                      child: _conteudo(f.dado),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Referência de coordenadas do [Flip].
class _Raiz extends SingleChildRenderObjectWidget {
  const _Raiz({super.child});
  @override
  RenderProxyBox createRenderObject(BuildContext context) => RenderProxyBox();
}

class _ItemFlip extends SingleChildRenderObjectWidget {
  const _ItemFlip({
    super.key,
    required this.dono,
    required this.id,
    super.child,
  });
  final _DonoDoFlip dono;
  final Object id;

  @override
  _RenderItem createRenderObject(BuildContext context) => _RenderItem(dono, id);

  @override
  void updateRenderObject(BuildContext context, _RenderItem r) => r.muda(id);
}

class _RenderItem extends RenderMovido {
  _RenderItem(this.dono, this.id) : super(null, null, null, null) {
    transforma = (s) {
      final m = dono._mola(id);
      if (m == null) return null;
      final x = m.visto;
      return matrizCss(
        dx: x[0],
        dy: x[1],
        sx: x[2] / 100,
        sy: x[3] / 100,
        centro: s.center(Offset.zero),
      );
    };
    opacidade = () => ((dono._mola(id)?.visto[4] ?? 100) / 100).clamp(0, 1);
  }

  final _DonoDoFlip dono;
  Object id;

  void muda(Object novo) {
    if (novo == id) return;
    _sai();
    id = novo;
    if (attached) dono._renders[id] = this;
    markNeedsPaint();
  }

  void _sai() {
    if (dono._renders[id] == this) dono._renders.remove(id);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    dono._renders[id] = this;
  }

  @override
  void detach() {
    _sai();
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    dono._prepara(id, this);
    repinta = dono._mola(id);
    super.paint(context, offset);
  }
}
