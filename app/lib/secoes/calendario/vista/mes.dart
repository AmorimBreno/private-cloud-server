import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';

import '../../../movimento/mola.dart';
import '../cartoes/base.dart';
import 'controle.dart';
import 'embalo.dart';
import 'fluxo.dart';
import 'mes_conta.dart';
import 'mes_dia.dart';
import 'mes_semana.dart';
import 'teclado.dart';

const _cab = 30.0, _pe = 12.0, _lado = 24.0;

/// O mês: um papel só, contínuo. As semanas são linhas de um rolo sem fim.
class VistaMes extends StatefulWidget {
  const VistaMes(this.c, {super.key});
  final ControleCalendario c;
  @override
  State<VistaMes> createState() => VistaMesState();
}

class VistaMesState extends State<VistaMes> implements VistaViva, TemCenario {
  ControleCalendario get c => widget.c;
  @override
  late final cena = Cenario(c);
  late final _regua = ReguaDoMes();
  late String _foco = c.d;
  late int _alvo = mesNumero(_foco);
  late final Mola _px = Mola([_alvo.toDouble()], eps: .0004)..addListener(() => _regua.poe(_px.visto[0]));
  final _folha = Mola([100], rigidez: Molas.altura);
  final _papel = FocusNode(debugLabel: 'mês');
  late final _pega = RecPega(pode: _pode, debugOwner: this)
    ..aoPegar = _pegou
    ..aoMover = _levou
    ..aoSoltar = _soltou;

  /// Semanas montadas: do que se vê até onde se vai.
  late int _de, _ate;
  (String, String)? _sel;
  String? _marcaSel;
  Levado? _leva;
  String? _sobre;
  Offset _onde = Offset.zero;
  String _pegouEm = '';
  Mao? _mao;
  String? _pousando, _sumida;
  String? _aberto;
  bool _abertoFoca = false;
  final _saindo = <String>{};
  final _abertos = <String, GlobalKey<DiaAbertoState>>{};
  (String, int) _pisca = ('', 0);
  int _versao = 0;
  final _semanas = <int, (List<NaSemana>, List<Fio>)>{};

  @override
  void initState() {
    super.initState();
    _faixa();
    c.loja.addListener(_mudou);
    c.rascunho.addListener(_refaz);
    c.janela.addListener(_janela);
    _papel.addListener(_repinta);
    PeloTeclado.vale.addListener(_repinta);
  }

  void _repinta() => setState(() {});
  void _janela() {
    if (c.janela.value is! PedeCria && _marcaSel == null && _sel != null && _leva == null) setState(() => _sel = null);
  }

  void _mudou() {
    if (_leva != null && c.loja.evento(_leva!.e.id) == null) _pega.desiste();
    _refaz();
  }

  void _refaz() {
    if (!mounted) return;
    cena.fluxo.mede(seco: calmo(context));
    setState(() {
      _versao++;
      _semanas.clear();
    });
  }

  void _faixa() {
    final (t, n) = medidaDoMes(_alvo);
    final v = _regua.alto > 0 ? _regua.t : t.toDouble(), vn = _regua.alto > 0 ? _regua.n : n.toDouble();
    _de = min(t, v.floor());
    _ate = max(t + n, (v + vn).ceil());
  }

  @override
  void dispose() {
    c.loja.removeListener(_mudou);
    c.rascunho.removeListener(_refaz);
    c.janela.removeListener(_janela);
    PeloTeclado.vale.removeListener(_repinta);
    _tRoda?.cancel();
    _tBeira?.cancel();
    _pega.dispose();
    _px.dispose();
    _folha.dispose();
    _regua.dispose();
    _papel.dispose();
    _mao?.dispose();
    cena.fluxo.solta();
    super.dispose();
  }

  // ---- o que há em cada semana, já com o que está na mão e com o rascunho

  (List<NaSemana>, List<Fio>) _semana(int w) => _semanas[w] ??= () {
    final a = domingoDe(w), z = mais(a, 6), l = _leva, r = c.rascunho.value;
    var evs = c.loja.entre(a, z);
    if (l != null && l.n != 0) {
      evs = [for (final e in evs) if (e.id != l.e.id) e, l.novo]..sort(Evento.compara);
    }
    var est = c.loja.estadas(a, z);
    if (l != null && l.n != 0 && l.e.perna != null) {
      final d = l.novo.d;
      est = [
        for (final s in est)
          s.nid != l.e.nid ? s : Estada(s.nid, s.titulo, l.e.perna == 'ida' ? d : s.d, l.e.perna == 'ida' ? s.df : d, s.cor),
      ];
    }
    return pistas(w, [...evs, ?r], est);
  }();

  // ---- andar

  void _mira(String d) {
    if (d != _foco) setState(() => _foco = d);
  }

  void _vaiMes(int k, {String? d, bool mudo = false}) {
    final perto = (k - _px.x[0]).abs() < 3.2;
    if (k != _alvo) {
      _fecha();
      if (_leva == null && _marcaSel == null) _sel = null;
    }
    setState(() {
      _alvo = k;
      _foco = d ??
          (mesNumero(_foco) == k
              ? _foco
              : mesNumero(Agora.hoje) == k
              ? Agora.hoje
              : '${mesTexto(k)}-01');
      if (!perto) {
        // longe demais: chega pela beirada do mês, sem folhear um ano inteiro
        _px.para();
        final x = k - (k - _px.x[0]).sign * .9;
        _px.x[0] = _px.visto[0] = x;
        _px.v[0] = 0;
        _regua.poe(x);
        if (!calmo(context)) {
          _folha.x[0] = _folha.visto[0] = 0;
          _folha.vai([100]);
        }
      }
      _faixa();
    });
    if (!mudo) c.vai(d: _foco, quieto: true);
    _px.vai([k.toDouble()], rigidez: Molas.viaja, semMovimento: calmo(context)).then((b) {
      if (b && mounted) setState(_poda);
    });
  }

  void _poda() {
    _faixa();
    _semanas.removeWhere((w, _) => w < _de - 6 || w > _ate + 6);
    _linhas.removeWhere((w, _) => w < _de || w >= _ate);
  }

  @override
  void vai(String d) {
    final k = mesNumero(d);
    if (k != _alvo || _roda != null) {
      _tRoda?.cancel();
      _roda = null;
      _vaiMes(k, d: d, mudo: true);
    } else if (d != _foco || d == Agora.hoje) {
      setState(() {
        _foco = d;
        _pisca = (d, _pisca.$2 + 1);
      });
    }
  }

  // ---- roda e trackpad: o papel acompanha e encaixa no mês

  double? _roda;
  int _base = 0;
  Timer? _tRoda;
  final _embalo = Embalo();
  void _rola(double d, Duration quando, {bool mao = false}) {
    if (d == 0 || (!mao && !_embalo.vale(d, quando))) return;
    if (_roda == null) {
      _base = _alvo;
      _roda = _alvo.toDouble();
      _fecha();
    }
    final x = _roda = (_roda! + (d / (_regua.alto * .9)).clamp(-.5, .5)).clamp(_base - 2.0, _base + 2.0);
    if (!calmo(context)) {
      setState(() {
        final (a, _) = medidaDoMes(x.floor() - 1);
        final (b, n) = medidaDoMes(x.ceil() + 1);
        _de = min(_de, a);
        _ate = max(_ate, b + n);
      });
      _px.vai([x], rigidez: Molas.dedo);
    }
    _tRoda?.cancel();
    if (mao) return;
    if (_embalo.acabou) return _encaixa();
    _tRoda = Timer(const Duration(milliseconds: 110), () {
      _embalo.recomeca();
      _encaixa();
    });
  }

  void _encaixa() {
    final r = _roda;
    _roda = null;
    if (r == null || !mounted) return;
    final d = r - _base;
    _vaiMes(_base + (d.abs() < .06 ? 0 : d.sign.toInt() * max(1, d.abs().round())));
  }

  double _dedo = 0;
  void _dedoAnda(DragUpdateDetails d) {
    _dedo -= d.delta.dy / _regua.alto;
    final x = _alvo + _dedo.clamp(-1.0, 1.0);
    setState(() {
      final (a, _) = medidaDoMes(_alvo - 1);
      final (b, n) = medidaDoMes(_alvo + 1);
      _de = min(_de, a);
      _ate = max(_ate, b + n);
    });
    _px.vai([x], rigidez: Molas.toque);
  }

  void _dedoSolta(DragEndDetails d) {
    final x = _dedo - (d.primaryVelocity ?? 0) * .18 / _regua.alto;
    _dedo = 0;
    _vaiMes(_alvo + (x.abs() < .16 ? 0 : x.sign.toInt()));
  }

  // ---- lugares, na régua da vista

  RenderBox get _caixa => cena.fluxo.raiz.currentContext!.findRenderObject()! as RenderBox;
  Rect _celula(int w, int col) =>
      Rect.fromLTWH(_lado + col * _regua.w / 7, _cab + _regua.y(w), _regua.w / 7, _regua.h);

  String _diaEm(Offset p) {
    final w = (_regua.t + (p.dy - _cab).clamp(0, _regua.alto - 1) / _regua.h).floor();
    return mais(domingoDe(w), ((p.dx - _lado) / _regua.w * 7).floor().clamp(0, 6));
  }

  /// Onde os dias de [a] a [z] ficam no mês de [d], numa vista deste tamanho.
  static Rect lugarDosDias(Size p, String d, String a, String z) {
    final (t, n) = medidaDoMes(mesNumero(d));
    final w = (p.width - 2 * _lado) / 7, h = (p.height - _cab - _pe) / n;
    return Rect.fromLTRB(
      _lado + diaSemana(a) * w,
      _cab + (semanaNumero(a) - t) * h,
      _lado + (diaSemana(z) + 1) * w,
      _cab + (semanaNumero(z) - t + 1) * h,
    );
  }

  @override
  Rect? lugarDoDia(String d) {
    final w = semanaNumero(d), r = _celula(w, diaSemana(d));
    if (r.center.dy < _cab || r.center.dy > _cab + _regua.alto) return null;
    return _caixa.localToGlobal(r.topLeft) & r.size;
  }

  @override
  (Rect, String)? lugar(String id) => cena.fluxo.lugar(id);
  @override
  void esconde(String? k) {
    if (_sumida != null) cena.fluxo.mostra(_sumida!);
    _sumida = k;
    if (k != null) cena.fluxo.esconde(k);
  }

  @override
  void acena(String id) {
    if (cena.fluxo.lugar(id) case (_, final k)?) cena.fluxo.acena(k);
  }

  @override
  void foca() => _papel.requestFocus();

  // ---- abrir o dia, criar

  void _abre(String d, {bool foca = false}) {
    if (_semana(semanaNumero(d)).$1.every((i) => !_no(i, d))) return;
    if (_aberto == d) return;
    _fecha();
    setState(() {
      _aberto = d;
      _abertoFoca = foca;
      _saindo.remove(d);
      _abertos[d] = GlobalKey();
    });
  }

  bool _no(NaSemana i, String d) => i.a <= diaSemana(d) && i.z >= diaSemana(d);

  void _fecha({bool foca = false}) {
    final d = _aberto;
    if (d == null) return;
    _saindo.add(d);
    _abertos[d]?.currentState?.fecha();
    if (foca) _papel.requestFocus();
    setState(() {
      _aberto = null;
      if (foca) _foco = d;
    });
  }

  void _tocaDia(String d) {
    if (_aberto != null) return _fecha();
    _novo(d, d);
  }

  void _novo(String a, String b) {
    _papel.requestFocus();
    setState(() {
      _foco = b;
      _sel = (a, b);
      _marcaSel = null;
    });
    c.cria(d: a, df: a == b ? null : b, de: lugarDoDia(b));
  }

  // ---- levar um cartão, ou escolher dias

  bool _pode(PointerDownEvent e) {
    final a = cena.alvo(e.pointer);
    return a != null && (a.dia != null || !a.e!.fixo);
  }

  void _pegou(PointerDownEvent ev) {
    final a = cena.alvo(ev.pointer)!, p = _caixa.globalToLocal(ev.position);
    HardwareKeyboard.instance.addHandler(_esc);
    _onde = p;
    if (a.dia != null) {
      _fecha();
      _pegouEm = a.dia!;
      setState(() => _sel = (_marcaSel = _pegouEm, _pegouEm));
      return;
    }
    final l = cena.fluxo.itens[a.k];
    if (l == null) return _pega.desiste();
    _mao?.dispose();
    final r = _caixa.globalToLocal(l.localToGlobal(Offset.zero)) & l.size, e = a.e!;
    // faixa comprida encolhe para caber na mão
    final w1 = min(r.width, max(_regua.w / 7 - 8, 230.0));
    _pegouEm = a.k!.startsWith('dia|') ? _aberto! : (fimNoMes(e) != e.d ? _diaEm(p) : e.d);
    _mao = Mao(e, r, Offset((p.dx - r.left) * w1 / r.width, p.dy - r.top))..levanta();
    _mao!.leva(p - _mao!.gancho & Size(w1, r.height));
    final outra = e.perna == null ? null : c.loja.evento('${e.nid}:${e.perna == 'ida' ? 'volta' : 'ida'}')?.d;
    _leva = Levado(e, outra);
    _papel.requestFocus();
    _fecha();
    _refaz();
  }

  bool _esc(KeyEvent e) {
    if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.escape) return false;
    _pega.desiste();
    return true;
  }

  void _levou(Offset global) {
    final p = _onde = _caixa.globalToLocal(global);
    if (_marcaSel != null) {
      final d = _diaEm(p), a = d.compareTo(_pegouEm) < 0;
      final s = a ? (d, _pegouEm) : (_pegouEm, d);
      if (s != _sel) setState(() => _sel = s);
    } else if (_leva != null) {
      final m = _mao!;
      m.leva(p - m.gancho & Size(m.pos.alvo[2], 24), seco: calmo(context));
      _paira();
    }
    _beira(p.dy < _cab - 4 ? -1 : (p.dy > _cab + _regua.alto - 6 ? 1 : 0));
  }

  void _paira() {
    final l = _leva!, d = _diaEm(_onde), n = entreDias(_pegouEm, d);
    if (d == _sobre && n == l.n) return;
    _sobre = d;
    if (n != l.n) {
      l.n = n;
      _refaz();
    } else {
      setState(() {});
    }
  }

  // perto da borda o papel vira: a seta aparece, e o mês passa depois de um instante
  int _borda = 0;
  Timer? _tBeira;
  void _beira(int s) {
    if (s == _borda) return;
    _tBeira?.cancel();
    setState(() => _borda = s);
    if (s == 0) return;
    void pula() {
      _vaiMes(_alvo + _borda);
      _tBeira = Timer(const Duration(milliseconds: 900), pula);
    }

    _tBeira = Timer(const Duration(milliseconds: 420), pula);
  }

  void _soltou(bool vale) {
    HardwareKeyboard.instance.removeHandler(_esc);
    if (!mounted) return;
    _beira(0);
    if (_marcaSel != null) {
      final s = _sel!;
      _marcaSel = null;
      vale ? _novo(s.$1, s.$2) : setState(() => _sel = null);
      return;
    }
    final l = _leva, m = _mao;
    if (l == null || m == null) return;
    final d = l.novo.d, mudou = vale && l.n != 0 && d != l.e.d, no = _sobre ?? _pegouEm;
    _leva = null;
    _sobre = null;
    var e = l.e;
    if (mudou) {
      final volta = c.volta(l.e);
      e = c.loja.move(l.e, d) ?? e;
      c.avisa('Movido para ${dataLonga(d)}', volta);
    }
    _refaz();
    NaSemana? i;
    final ws = [semanaNumero(no), semanaNumero(e.d)];
    for (final w in ws) {
      i ??= _semana(w).$1.where((q) => q.e.id == e.id).firstOrNull;
    }
    if (i == null) return _tiraMao(m);
    final item = i, w = i.varios ? int.parse(i.k.split('|').last) : semanaNumero(e.d);
    _pousando = i.k;
    cena.fluxo.esconde(i.k);
    Rect? onde() {
      final r = _celula(w, item.a), x0 = item.p.continuaEsq ? 0.0 : 4.0;
      final t = item.t >= _regua.cabe ? _regua.cabe * passoDaPista - 22 : item.t * passoDaPista;
      return Rect.fromLTWH(r.left + x0, r.top + _regua.topo + t, r.width * (item.z - item.a + 1) - x0 - 4, 24);
    }

    m.pousa(onde, seco: calmo(context)).then((_) => _tiraMao(m));
  }

  void _tiraMao(Mao m) {
    if (_mao != m || !mounted) return;
    final p = _pousando;
    if (p != null) cena.fluxo.mostra(p);
    setState(() => _mao = _pousando = null);
    WidgetsBinding.instance.addPostFrameCallback((_) => m.dispose());
  }

  // ---- teclado

  void _anda(String d) {
    final k = mesNumero(d);
    if (k != _alvo) {
      _vaiMes(k, d: d);
    } else {
      _mira(d);
      c.vai(d: d, quieto: true);
    }
  }

  KeyEventResult _tecla(FocusNode n, KeyEvent ev) {
    if (ev is KeyUpEvent || _leva != null) return KeyEventResult.ignored;
    final k = ev.logicalKey, l = LogicalKeyboardKey.arrowLeft;
    if (k == LogicalKeyboardKey.pageUp || k == LogicalKeyboardKey.pageDown) {
      final m = mesMais(_foco.substring(0, 7), k == LogicalKeyboardKey.pageUp ? -1 : 1);
      _anda('$m-${z2(min(diaDo(_foco), diasNoMes(m)))}');
      return KeyEventResult.handled;
    }
    final s = k == l
        ? -1
        : k == LogicalKeyboardKey.arrowRight
        ? 1
        : k == LogicalKeyboardKey.arrowUp
        ? -7
        : k == LogicalKeyboardKey.arrowDown
        ? 7
        : k == LogicalKeyboardKey.home
        ? -diaSemana(_foco)
        : k == LogicalKeyboardKey.end
        ? 6 - diaSemana(_foco)
        : null;
    if (s != null) {
      _papel.requestFocus();
      _anda(mais(_foco, s));
      return KeyEventResult.handled;
    }
    if (!_papel.hasPrimaryFocus) return KeyEventResult.ignored;
    if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.space) {
      final tem = _semana(semanaNumero(_foco)).$1.any((i) => _no(i, _foco));
      tem ? _abre(_foco, foca: true) : _novo(_foco, _foco);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.escape && _sel != null) {
      setState(() => _sel = null);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // ---- a tela

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _papel,
    onKeyEvent: _tecla,
    child: Listener(
      onPointerSignal: (e) {
        if (e is! PointerScrollEvent) return;
        GestureBinding.instance.pointerSignalResolver.register(e, (e) {
          final d = (e as PointerScrollEvent).scrollDelta;
          _rola(d.dx.abs() > d.dy.abs() ? d.dx : d.dy, e.timeStamp);
        });
      },
      // com os dedos no trackpad o papel segue a mão; soltou, encaixa
      onPointerPanZoomUpdate: (e) => _rola(
        -(e.panDelta.dx.abs() > e.panDelta.dy.abs() ? e.panDelta.dx : e.panDelta.dy),
        e.timeStamp,
        mao: true,
      ),
      onPointerPanZoomEnd: (_) => _encaixa(),
      child: RawGestureDetector(
        gestures: {
          RecPega: GestureRecognizerFactoryWithHandlers<RecPega>(() => _pega, (_) {}),
          VerticalDragGestureRecognizer: GestureRecognizerFactoryWithHandlers<VerticalDragGestureRecognizer>(
            () => VerticalDragGestureRecognizer(supportedDevices: {PointerDeviceKind.touch}),
            (r) => r
              ..onUpdate = _dedoAnda
              ..onEnd = _dedoSolta,
          ),
        },
        child: LayoutBuilder(
          builder: (context, z) {
            final w = z.maxWidth - 2 * _lado, h = z.maxHeight - _cab - _pe;
            if (w != _regua.w || h != _regua.alto) {
              _regua
                ..w = w
                ..alto = max(1, h);
              _regua.poe(_px.visto[0]);
            }
            return MouseRegion(
              cursor: _leva != null ? SystemMouseCursors.grabbing : MouseCursor.defer,
              child: Stack(
                key: cena.fluxo.raiz,
                clipBehavior: Clip.none,
                children: [
                  Positioned(left: _lado, right: _lado, top: 0, height: _cab, child: _Cabeca(_alvo, w >= 932)),
                  Positioned(
                    left: _lado,
                    right: _lado,
                    top: _cab,
                    bottom: _pe,
                    child: ClipRect(
                      child: Movido(
                        repinta: _folha,
                        opacidade: () => (_folha.visto[0] / 100).clamp(0, 1),
                        child: Flow(
                          delegate: _Rolo(_regua, _de),
                          children: [for (var k = _de; k < _ate; k++) _linha(k)],
                        ),
                      ),
                    ),
                  ),
                  Fantasmas(cena.fluxo),
                  for (final d in {..._saindo, ?_aberto})
                    if (_abertos[d] case final chave?)
                      Positioned.fill(
                        child: DiaAberto(
                          key: chave,
                          d: d,
                          cena: cena,
                          regua: _regua,
                          versao: _versao,
                          itens: [for (final i in _semana(semanaNumero(d)).$1) if (_no(i, d)) i]
                            ..sort((a, b) => a.t - b.t),
                          foca: _abertoFoca,
                          levado: _leva?.e.id,
                          aoFechar: () => _fecha(foca: true),
                          aoSumir: () => setState(() {
                            _saindo.remove(d);
                            if (_aberto != d) _abertos.remove(d);
                          }),
                          aoCriar: () {
                            _fecha();
                            _novo(d, d);
                          },
                          aoDuplo: () => c.vai(vista: Vista.dia, d: d),
                        ),
                      ),
                  if (_mao case final m?) Positioned.fill(child: CartaoNaMao(m, c.loja)),
                  _Seta(_borda, Offset(_onde.dx.clamp(30, z.maxWidth - 30), _onde.dy - _borda * 44)),
                ],
              ),
            );
          },
        ),
      ),
    ),
  );

  Widget _linha(int w) {
    final (itens, fios) = _semana(w);
    final a = domingoDe(w), z = mais(a, 6);
    bool aqui(String? d) => d != null && d.compareTo(a) >= 0 && d.compareTo(z) <= 0;
    final foco = _papel.hasPrimaryFocus && PeloTeclado.vale.value;
    final escolha = switch (_sel) { final s? when s.$1.compareTo(z) <= 0 && s.$2.compareTo(a) >= 0 => s, _ => null };
    final aberto = aqui(_aberto) ? _aberto : _saindo.where(aqui).firstOrNull;
    final marca = [
      itens, _versao, escolha, aqui(_sobre), _sobre != null || _sel != null, _leva?.e, c.rascunho.value?.id, //
      foco && _sel == null && aqui(_foco) ? _foco : null, aberto, aqui(_pisca.$1) ? _pisca : null, Agora.hoje,
    ];
    final g = _linhas[w];
    if (g != null && listEquals(g.$1, marca)) return g.$2;
    final f = SemanaDoMes(
      key: ValueKey(w),
      w: w,
      cena: cena,
      regua: _regua,
      itens: itens,
      fios: fios,
      versao: _versao,
      escolha: escolha,
      gesto: _sobre != null || _sel != null,
      alvo: aqui(_sobre) ? _sobre : null,
      corAlvo: _leva == null ? null : tonsCartao(_leva!.e.cor).fundo,
      levado: _leva?.e.id,
      novo: c.rascunho.value?.id,
      foco: foco && _sel == null && aqui(_foco) ? _foco : null,
      aberto: aberto,
      aoTocarDia: _tocaDia,
      aoAbrirDia: _abre,
      aoDuploDia: (d) => c.vai(vista: Vista.dia, d: d),
      pisca: _pisca,
    );
    _linhas[w] = (marca, f);
    return f;
  }

  /// As semanas já montadas: só se refaz a que mudou.
  final _linhas = <int, (List<Object?>, Widget)>{};
}

class _Rolo extends FlowDelegate {
  _Rolo(this.r, this.de) : super(repaint: r);
  final ReguaDoMes r;
  final int de;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints c) => BoxConstraints.tight(Size(c.maxWidth, r.alto / 4));

  @override
  void paintChildren(FlowPaintingContext context) {
    for (var i = 0; i < context.childCount; i++) {
      final y = r.y(de + i);
      if (y >= r.alto - .5 || y + r.h <= .5) continue;
      context.paintChild(i, transform: Matrix4.translationValues(0, y, 0));
    }
  }

  @override
  bool shouldRelayout(_Rolo o) => true;
  @override
  bool shouldRepaint(_Rolo o) => true;
}

class _Cabeca extends StatelessWidget {
  const _Cabeca(this.mes, this.inteiro);
  final int mes;
  final bool inteiro;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Row(
      children: [
        for (final (i, s) in diasSemana.indexed)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: 11),
              child: Txt(
                inteiro ? s : s.substring(0, 3),
                13,
                peso: i == diaSemana(Agora.hoje) && mes == mesNumero(Agora.hoje) ? 700 : 500,
                cor: i == diaSemana(Agora.hoje) && mes == mesNumero(Agora.hoje) ? tintaForte : Cores.apagado,
                linhas: 1,
              ),
            ),
          ),
      ],
    ),
  );
}

class _Seta extends StatelessWidget {
  const _Seta(this.lado, this.p);
  final int lado;
  final Offset p;
  @override
  Widget build(BuildContext context) => Positioned(
    left: p.dx - 17,
    top: p.dy - 17,
    child: IgnorePointer(
      child: Anda(
        alvo: lado == 0 ? 0 : 1,
        construtor: (_, v) => FadeTransition(
          opacity: v,
          child: ScaleTransition(
            scale: v.drive(Tween(begin: .7, end: 1)),
            child: Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: const BoxDecoration(shape: BoxShape.circle, color: tintaForte),
              child: RotatedBox(quarterTurns: lado < 0 ? 1 : 3, child: const Icone(Icones.esquerda, tamanho: 20, cor: branco)),
            ),
          ),
        ),
      ),
    ),
  );
}
