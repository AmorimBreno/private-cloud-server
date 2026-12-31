import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../movimento/mola.dart';
import '../cartoes/base.dart';
import '../cartoes/cartao.dart';
import 'controle.dart';
import 'embalo.dart';
import 'fluxo.dart';
import 'grade_conta.dart';
import 'grade_pagina.dart';
import 'mes_conta.dart';
import 'pecas.dart';
import 'resumo.dart';

/// A semana e o dia: a mesma grade de horas, com sete colunas ou uma.
class VistaGrade extends StatefulWidget {
  const VistaGrade(this.c, {super.key, required this.umDia, required this.minuto});
  final ControleCalendario c;
  final bool umDia;
  final ValueNotifier<int> minuto;
  @override
  State<VistaGrade> createState() => VistaGradeState();
}

/// O evento na mão ou esticado, já onde ele ficaria.
class _Leva {
  _Leva(this.e, this.novo, {this.estica = false});
  final Evento e;
  Evento novo;
  final bool estica;
}

Evento _com(Evento e, String d, int? ini, int dura) => Evento(
  id: e.id,
  pagina: e.pagina,
  cal: e.cal,
  tipo: e.tipo,
  titulo: e.titulo,
  d: d,
  h: ini == null ? null : hora(ini),
  df: ini == null
      ? (e.dia && e.df != null ? mais(d, entreDias(e.d, e.df!)) : null)
      : (ini + dura > 1440 ? mais(d, (ini + dura) ~/ 1440) : null),
  hf: ini == null || dura == 0 ? null : hora((ini + dura) % 1440),
  ini: ini ?? 0,
  dura: ini == null ? 0 : dura,
  cor: e.cor,
  ev: e.ev,
  feito: e.feito,
  perna: e.perna,
  idade: e.idade,
  ocor: e.ocor,
  rep: e.rep,
  obra: e.obra,
  txt: e.txt,
);

class VistaGradeState extends State<VistaGrade> implements VistaViva, TemCenario {
  ControleCalendario get c => widget.c;
  bool get umDia => widget.umDia;
  double get ph => umDia ? 96 : 60;
  @override
  late final cena = Cenario(c);
  final _raizFoco = FocusNode(debugLabel: 'grade');
  late final _rola = ScrollController(keepScrollOffset: false, initialScrollOffset: _inicio());
  late int _alvo = _pagina(c.d);
  late final Mola _p = Mola([_alvo.toDouble()], eps: .0005, rigidez: const Rigidez(210, 26));
  late final _cab = Mola([_altoDoTopo], rigidez: Molas.altura);
  late final _pega = RecPega(pode: _pode, debugOwner: this)
    ..aoPegar = _pegou
    ..aoMover = _levou
    ..aoSoltar = _soltou;

  int _versao = 0;
  bool _aberta = false;
  String? _largo;
  final _dados = <int, DadosDaPagina>{};
  _Leva? _leva;
  (String, int, int)? _escolha;
  String? _diaEscolha;
  int _minEscolha = 0;
  Mao? _mao;
  String? _sumida, _pousando;
  Offset _onde = Offset.zero;
  double _w = 0, _h = 0, _esq = 0, _gradeW = 0;

  int _pagina(String d) => umDia ? numeroDia(d) : semanaNumero(d);
  List<String> _dias(int n) => umDia ? [diaNumero(n)] : [for (var i = 0; i < 7; i++) mais(domingoDe(n), i)];

  @override
  void initState() {
    super.initState();
    c.loja.addListener(_refaz);
    c.rascunho.addListener(_refaz);
    widget.minuto.addListener(_passaMinuto);
  }

  void _passaMinuto() => setState(() {});

  @override
  void deactivate() {
    if (_rola.hasClients) c.saiuDaGrade = (_rola.offset / ph * 60, DateTime.now());
    super.deactivate();
  }

  @override
  void dispose() {
    c.loja.removeListener(_refaz);
    c.rascunho.removeListener(_refaz);
    widget.minuto.removeListener(_passaMinuto);
    _anda?.cancel();
    _tLado?.cancel();
    _tRoda?.cancel();
    _pega.dispose();
    _p.dispose();
    _cab.dispose();
    _rola.dispose();
    _raizFoco.dispose();
    _mao?.dispose();
    cena.fluxo.solta();
    super.dispose();
  }

  /// Onde as horas começam, antes de haver rolagem: hoje, o agora a um terço
  /// (mais acima se algo começou há pouco); nos outros dias, o primeiro evento.
  /// Já nasce no lugar, para os cartões que voam saberem aonde vão.
  double _inicio() {
    final dias = _dias(_alvo), p = _de(_alvo), pm = ph / 60, janela = _h - _cab.alvo[0], alto = max(200.0, janela);
    final i = dias.indexOf(Agora.hoje), m = Agora.minuto.toDouble();
    double a;
    if (i >= 0) {
      a = m - alto * .34 / pm;
      final antes = [for (final b in p.blocos[i]) if (b.ini >= m - 180 && b.ini < m) b.ini];
      if (antes.isNotEmpty) a = max(m - alto * .6 / pm, min(a, antes.reduce(min) - 20.0));
    } else {
      final l = [for (final d in p.blocos) for (final b in d) b.ini];
      a = l.isEmpty ? 480 : l.reduce(min) - 40.0;
    }
    if (c.saiuDaGrade case (final h, final t) when DateTime.now().difference(t).inMilliseconds < 1500) a = h;
    return (max(0, a) * pm).roundToDouble().clamp(0, max(0.0, ph * 24 + (umDia ? 40 : 28) - janela));
  }

  void _refaz() {
    if (!mounted) return;
    if (_leva != null && c.loja.evento(_leva!.e.id) == null) _pega.desiste();
    cena.fluxo.mede(seco: calmo(context));
    setState(() {
      _versao++;
      _dados.clear();
    });
    _mudaTopo();
    if (c.rascunho.value case final r?) _mostra(r);
  }

  DadosDaPagina _de(int n) => _dados[n] ??= () {
    final dias = _dias(n), l = _leva, r = c.rascunho.value;
    var evs = c.loja.entre(mais(dias.first, -1), dias.last);
    if (l != null) evs = [for (final e in evs) if (e.id != l.e.id) e, l.novo];
    evs = [...evs, ?r];
    final minimo = (26 * 60 / ph).ceil();
    return DadosDaPagina(
      dias,
      [for (final d in dias) blocosDoDia(d, evs, minimo)],
      umDia
          ? const []
          : faixaDaSemana(n, [for (final e in evs) if (e.ultimoDia.compareTo(dias.first) >= 0) e]),
    );
  }();

  int get _pistas {
    final n = _de(_alvo).pistasUsadas;
    return _aberta || n <= 3 ? min(n, 6) : 2;
  }

  double get _altoDoTopo {
    if (umDia) return 14;
    final n = _de(_alvo).pistasUsadas, v = _pistas;
    return 66 + v * umaFaixa + (n > v ? 22 : 0);
  }

  void _mudaTopo() {
    if (_cab.alvo[0] != _altoDoTopo) _cab.vai([_altoDoTopo], semMovimento: calmo(context));
  }

  // ---- andar

  void _vaiPagina(int n, {String? d, bool mudo = false}) {
    final longe = (n - _p.x[0]).abs() > 2.2;
    if (n == _alvo && !_p.anda && _p.x[0] == n) return;
    setState(() {
      if (longe) {
        _p.para();
        _p.x[0] = _p.visto[0] = n - (n - _p.x[0]).sign * .5;
        _p.v[0] = 0;
      }
      _alvo = n;
      _largo = null;
      _aberta = false;
    });
    _mudaTopo();
    if (!mudo) {
      final dias = _dias(n);
      c.vai(d: d ?? (dias.contains(Agora.hoje) ? Agora.hoje : dias[umDia ? 0 : diaSemana(c.d)]), quieto: true);
    }
    _p.vai([n.toDouble()], semMovimento: calmo(context)).then((b) {
      if (b && mounted) setState(() => _dados.removeWhere((k, _) => (k - n).abs() > 3));
    });
  }

  @override
  void vai(String d) => _vaiPagina(_pagina(d), d: d, mudo: true);

  /// Traz o evento para dentro da rolagem.
  void _mostra(Evento e) {
    if (e.dia || !_rola.hasClients) return;
    final a = e.ini * ph / 60, z = a + max(26.0, e.dura * ph / 60), o = _rola.offset;
    final alto = _rola.position.viewportDimension - _cab.alvo[0];
    if (a >= o + 8 && z <= o + alto - 8) return;
    final para = (a - alto * .3).clamp(0.0, _rola.position.maxScrollExtent);
    calmo(context)
        ? _rola.jumpTo(para)
        : unawaited(_rola.animateTo(para, duration: const Duration(milliseconds: 320), curve: curvaPadrao));
  }

  Timer? _tRoda;
  final _embalo = Embalo();
  double _pico = 0;

  /// Roda de lado: a fita acompanha a mão e encaixa; o resto do embalo não
  /// conta até um empurrão novo.
  void _rodaLado(double d, Duration quando, bool shift) {
    if (d == 0 || _leva != null || !_embalo.vale(d, quando)) return;
    if (_dedo == 0) {
      _pico = 0;
      setState(() => _dedo = 1e-9);
    }
    _tRoda?.cancel();
    _pico = max(_pico, d.abs());
    _dedo = (_dedo + d / max(320, _w)).clamp(-1.02, 1.02);
    if (!calmo(context)) _p.vai([_alvo + _dedo], rigidez: Molas.dedo);
    final x = _dedo.abs();
    if ((shift && d.abs() >= 90) || x >= 1 || (x > .16 && d.abs() < _pico * .55 && d.sign == _dedo.sign)) {
      return _soltaRoda(_dedo.sign.toInt());
    }
    _tRoda = Timer(const Duration(milliseconds: 90), () {
      _embalo.recomeca();
      _soltaRoda(x > .22 ? _dedo.sign.toInt() : 0, cauda: false);
    });
  }

  void _soltaRoda(int s, {bool cauda = true}) {
    if (!mounted) return;
    if (cauda) _embalo.corta();
    setState(() => _dedo = 0);
    _p.rigidez = const Rigidez(210, 26);
    s == 0 ? _p.vai([_alvo.toDouble()], semMovimento: calmo(context)) : _vaiPagina(_alvo + s);
  }

  double _dedo = 0;

  // ---- lugares

  RenderBox get _caixa => cena.fluxo.raiz.currentContext!.findRenderObject()! as RenderBox;

  List<(double, double)> _larguras(int n) {
    final w = max(1.0, _gradeW - margemDasHoras - 12), dias = _dias(n), i = dias.indexOf(_largo ?? '');
    if (i < 0) return [for (var k = 0; k < dias.length; k++) (margemDasHoras + k * w / dias.length, w / dias.length)];
    // o dia alargado leva quatro partes
    final u = w / (dias.length + 3), r = <(double, double)>[];
    var x = margemDasHoras;
    for (var k = 0; k < dias.length; k++) {
      final l = k == i ? 4 * u : u;
      r.add((x, l));
      x += l;
    }
    return r;
  }

  String _diaEm(Offset p) {
    final l = _larguras(_alvo), x = p.dx - _esq;
    final i = l.indexWhere((q) => x < q.$1 + q.$2);
    return _dias(_alvo)[i < 0 ? l.length - 1 : i];
  }

  double _minutoEm(double dy) => (dy - _cab.visto[0] + _rola.offset) / ph * 60;

  Rect _rectDe(Evento e) {
    final dias = _dias(_alvo), i = dias.indexOf(e.d);
    if (i < 0) return Rect.fromLTWH(_esq + _gradeW, _h / 2, 100, 26);
    final (x, w) = _larguras(_alvo)[i];
    if (e.dia) {
      final f = _de(_alvo).faixa.where((q) => q.e.id == e.id).firstOrNull;
      return Rect.fromLTWH(_esq + x, 64 + (f?.t ?? 0) * umaFaixa, w - 5, 24);
    }
    final b = _de(_alvo).blocos[i].where((q) => q.e.id == e.id).firstOrNull;
    final u = w / (b?.de ?? 1);
    return Rect.fromLTWH(
      _esq + x + (b?.coluna ?? 0) * u,
      _cab.visto[0] + e.ini * ph / 60 - _rola.offset,
      u - 5,
      max(24, e.dura * ph / 60 - 2),
    );
  }

  @override
  Rect? lugarDoDia(String d) {
    final i = _dias(_alvo).indexOf(d);
    if (i < 0) return null;
    final r = c.rascunho.value;
    if (r != null && r.d == d) {
      final q = _rectDe(r);
      return _caixa.localToGlobal(q.topLeft) & q.size;
    }
    final (x, w) = _larguras(_alvo)[i];
    return _caixa.localToGlobal(Offset(_esq + x, _cab.visto[0])) & Size(w - 5, min(200, _h - _cab.visto[0]));
  }

  /// Rola as horas em [d] pontos.
  @visibleForTesting
  void rolaPara(double d) => _rola.jumpTo(_rola.offset + d);

  /// A coluna de um dia na semana, numa vista deste tamanho.
  static Rect colunaNaSemana(Size p, String d) {
    final w = (p.width - margemDasHoras - 12) / 7;
    return Rect.fromLTWH(margemDasHoras + diaSemana(d) * w, 0, w, p.height);
  }

  /// A coluna inteira do dia, até o pé da vista.
  Rect? colunaDoDia(String d) {
    final i = _dias(_alvo).indexOf(d);
    if (i < 0) return null;
    final (x, w) = _larguras(_alvo)[i];
    return _caixa.localToGlobal(Offset(_esq + x, 0)) & Size(w, _h);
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
    final e = c.loja.evento(id);
    if (e != null) _mostra(e);
    if (cena.fluxo.lugar(id) case (_, final k)?) cena.fluxo.acena(k);
  }

  @override
  void foca() {
    final l = _emOrdem(c.d);
    final f = l.map((k) => cena.focos[k]).nonNulls.firstOrNull;
    (f ?? _raizFoco).requestFocus();
  }

  // ---- levar, esticar, criar arrastando

  bool _pode(PointerDownEvent e) {
    final a = cena.alvo(e.pointer);
    return a != null && (a.dia != null || !a.e!.fixo);
  }

  int _quinze(double m) => (m / 15).round() * 15;

  void _pegou(PointerDownEvent ev) {
    final a = cena.alvo(ev.pointer)!, p = _caixa.globalToLocal(ev.position);
    HardwareKeyboard.instance.addHandler(_esc);
    _onde = p;
    if (a.dia case final d?) {
      if (p.dy < _cab.visto[0]) return _pega.desiste();
      _diaEscolha = d;
      _minEscolha = (_minutoEm(p.dy) / 15).floor() * 15;
      setState(() => _escolha = (d, _minEscolha, _minEscolha + 15));
      return;
    }
    final e = a.e!;
    if (a.alca) {
      setState(() => _leva = _Leva(e, e, estica: true));
      return;
    }
    final l = cena.fluxo.itens[a.k];
    if (l == null) return _pega.desiste();
    _mao?.dispose();
    final r = _caixa.globalToLocal(l.localToGlobal(Offset.zero)) & l.size;
    final bloco = a.k!.split('|').first != 'faixa' && a.k!.split('|').first != 'resumo';
    _mao = Mao(e, r, p - r.topLeft, tamanho: bloco ? Tamanho.bloco : Tamanho.linha, altura: bloco ? null : 24)..levanta();
    _leva = _Leva(e, e);
    _refaz();
    _anda = Timer.periodic(const Duration(milliseconds: 16), (_) => _beiras());
  }

  bool _esc(KeyEvent e) {
    if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.escape) return false;
    _pega.desiste();
    return true;
  }

  void _levou(Offset global) {
    final p = _onde = _caixa.globalToLocal(global);
    if (_diaEscolha case final d?) {
      final m = _quinze(_minutoEm(p.dy)).clamp(0, 1440);
      final s = m <= _minEscolha ? (d, m, _minEscolha + 15) : (d, _minEscolha, max(m, _minEscolha + 15));
      if (s != _escolha) setState(() => _escolha = s);
      return;
    }
    _assenta();
  }

  void _assenta() {
    final l = _leva;
    if (l == null) return;
    final p = _onde, e = l.e;
    if (l.estica) {
      final n = entreDias(e.d, _dias(_alvo).contains(e.d) ? e.d : _diaEm(p));
      final fim = max(e.ini + 15, _quinze(_minutoEm(p.dy)) + n * 1440).clamp(0, 1440 * (n + 1) - (n == 0 ? 0 : 1));
      if (fim - e.ini == l.novo.dura) return;
      l.novo = _com(e, e.d, e.ini, fim - e.ini);
      _refaz();
      return;
    }
    final m = _mao!, d = _diaEm(p), nafaixa = umDia ? p.dx < _esq : p.dy < _cab.visto[0];
    final (_, w) = _larguras(_alvo)[_dias(_alvo).indexOf(d)];
    final dura = e.dura > 0 ? e.dura : (e.dia ? (e.t.dura ?? 60) : 0);
    Evento novo;
    if (nafaixa && e.perna == null) {
      novo = _com(e, d, null, 0);
      m.leva(Rect.fromLTWH(p.dx - min(m.gancho.dx, w - 5), p.dy - 12, w - 5, 24), seco: calmo(context));
    } else {
      final gy = e.dia ? 12.0 : m.gancho.dy;
      final ini = _quinze(_minutoEm(p.dy - gy)).clamp(0, 1425);
      novo = _com(e, d, ini, dura);
      final gx = m.gancho.dx.clamp(0.0, w - 5);
      m.leva(Rect.fromLTWH(p.dx - gx, p.dy - gy, w - 5, max(24, dura * ph / 60 - 2)), seco: calmo(context));
    }
    if (novo.d == l.novo.d && novo.h == l.novo.h) return;
    l.novo = novo;
    _refaz();
  }

  Timer? _anda, _tLado;
  int _lado = 0;
  void _beiras() {
    final p = _onde, cab = _cab.visto[0];
    if (_rola.hasClients && p.dy > cab && p.dx > _esq) {
      final s = p.dy < cab + 28 ? (p.dy - cab - 28) / 3 : (p.dy > _h - 36 ? (p.dy - _h + 36) / 3 : 0.0);
      if (s != 0) {
        final o = (_rola.offset + s).clamp(0.0, _rola.position.maxScrollExtent);
        if (o != _rola.offset) {
          _rola.jumpTo(o);
          _assenta();
        }
      }
    }
    final lado = p.dx > _w - 14 ? 1 : (p.dx < _esq + margemDasHoras - 20 && p.dx > _esq - 20 ? -1 : 0);
    if (lado == _lado) return;
    _lado = lado;
    _tLado?.cancel();
    if (lado == 0) return;
    void vira() {
      _vaiPagina(_alvo + _lado);
      _assenta();
      _tLado = Timer(const Duration(milliseconds: 950), vira);
    }

    _tLado = Timer(const Duration(milliseconds: 620), vira);
  }

  void _soltou(bool vale) {
    HardwareKeyboard.instance.removeHandler(_esc);
    _anda?.cancel();
    _tLado?.cancel();
    _lado = 0;
    if (!mounted) return;
    if (_diaEscolha != null) {
      final s = _escolha!;
      _diaEscolha = null;
      setState(() => _escolha = null);
      if (vale) c.cria(d: s.$1, h: hora(s.$2), hf: hora(s.$3 % 1440), df: s.$3 >= 1440 ? mais(s.$1, 1) : null, de: _rectGlobal(s));
      return;
    }
    final l = _leva, m = _mao;
    if (l == null) return;
    final n = l.novo, mudou = vale && (n.d != l.e.d || n.h != l.e.h || (l.estica && n.dura != l.e.dura));
    _leva = null;
    Evento? e = l.e;
    if (mudou) {
      final volta = c.volta(l.e);
      if (l.estica) {
        final fim = l.e.ini + n.dura;
        e = l.e.perna != null
            ? c.loja.estica(l.e, fim)
            : c.loja.muda(l.e, df: fim >= 1440 ? mais(l.e.d, fim ~/ 1440) : null, hf: hora(fim % 1440));
        c.avisa('Termina às ${horaTexto(hora(fim % 1440))}', volta);
      } else {
        e = c.loja.move(l.e, n.d, n.h);
        c.avisa('Movido para ${dataLonga(n.d)}${n.h == null ? '' : ', ${horaTexto(n.h)}'}', volta);
      }
    }
    _refaz();
    if (m == null || l.estica || e == null) return;
    final fica = e, pre = umDia && fica.dia ? 'resumo|' : (naFaixa(fica) ? 'faixa|' : '');
    final k = naFaixa(fica) && fimNoMes(fica) != fica.d ? '$pre${fica.id}|${semanaNumero(fica.d)}' : '$pre${fica.id}';
    _pousando = k;
    cena.fluxo.esconde(k);
    Rect? onde() {
      if (!(umDia && fica.dia)) return _rectDe(fica);
      final q = cena.fluxo.itens[k];
      return q == null || !q.attached ? null : _caixa.globalToLocal(q.localToGlobal(Offset.zero)) & Size(q.size.width, 24);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _mao != m) return;
      m.pousa(onde, seco: calmo(context)).then((_) => _tiraMao(m));
    });
  }

  Rect _rectGlobal((String, int, int) s) {
    final (x, w) = _larguras(_alvo)[max(0, _dias(_alvo).indexOf(s.$1))];
    return _caixa.localToGlobal(Offset(_esq + x, _cab.visto[0] + s.$2 * ph / 60 - _rola.offset)) &
        Size(w - 5, (s.$3 - s.$2) * ph / 60);
  }

  void _tiraMao(Mao m) {
    if (_mao != m || !mounted) return;
    if (_pousando case final k?) cena.fluxo.mostra(k);
    setState(() => _mao = _pousando = null);
    WidgetsBinding.instance.addPostFrameCallback((_) => m.dispose());
  }

  // ---- teclado

  /// As marcas dos cartões de um dia, de cima para baixo.
  List<String> _emOrdem(String d) {
    final p = _de(_alvo), i = p.dias.indexOf(d);
    if (i < 0) return const [];
    return [
      for (final f in p.faixa) if (f.a <= i && f.z >= i) 'faixa|${f.k}',
      for (final e in umDia ? c.loja.dia(d) : const <Evento>[]) if (naFaixa(e)) 'resumo|${e.id}',
      for (final b in p.blocos[i]) b.k,
    ];
  }

  KeyEventResult _aoAndar(Evento e, KeyEvent ev) {
    if (ev is KeyUpEvent) return KeyEventResult.ignored;
    final k = ev.logicalKey;
    final (dx, dy) = k == LogicalKeyboardKey.arrowLeft
        ? (-1, 0)
        : k == LogicalKeyboardKey.arrowRight
        ? (1, 0)
        : k == LogicalKeyboardKey.arrowUp
        ? (0, -1)
        : k == LogicalKeyboardKey.arrowDown
        ? (0, 1)
        : (0, 0);
    if (k == LogicalKeyboardKey.escape) {
      _raizFoco.requestFocus();
      return KeyEventResult.handled;
    }
    if (dx == 0 && dy == 0) return KeyEventResult.ignored;
    if (HardwareKeyboard.instance.isAltPressed) {
      if (e.fixo || (dy != 0 && e.dia)) return KeyEventResult.handled;
      final m = (e.ini + dy * 15).clamp(0, 1425), volta = c.volta(e);
      final n = c.loja.move(e, mais(e.d, dx), e.dia ? null : hora(m));
      if (n != null) {
        c.avisa('Movido para ${dataLonga(n.d)}${n.h == null ? '' : ', ${horaTexto(n.h)}'}', volta);
        if (_pagina(n.d) != _alvo) _vaiPagina(_pagina(n.d), d: n.d);
      }
      return KeyEventResult.handled;
    }
    if (dy != 0) {
      final l = _emOrdem(e.d), i = l.indexWhere((q) => q.contains(e.id));
      final j = i + dy;
      if (i >= 0 && j >= 0 && j < l.length) _focaEm(l[j]);
      return KeyEventResult.handled;
    }
    for (var n = 1; n < 7; n++) {
      final d = mais(e.d, dx * n);
      if (_pagina(d) != _alvo) break;
      final p = _de(_alvo).blocos[_dias(_alvo).indexOf(d)];
      if (p.isNotEmpty) {
        _focaEm(p.reduce((a, b) => (a.ini - e.ini).abs() <= (b.ini - e.ini).abs() ? a : b).k);
        return KeyEventResult.handled;
      }
    }
    _vaiPagina(_alvo + dx);
    _raizFoco.requestFocus();
    return KeyEventResult.handled;
  }

  void _focaEm(String k) {
    cena.focos[k]?.requestFocus();
    final e = _de(_alvo).blocos.expand((l) => l).where((b) => b.k == k).firstOrNull?.e;
    if (e != null) _mostra(e);
  }

  KeyEventResult _tecla(FocusNode n, KeyEvent ev) {
    if (ev is KeyUpEvent || !n.hasPrimaryFocus) return KeyEventResult.ignored;
    final k = ev.logicalKey;
    if (k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.arrowUp) {
      final l = _emOrdem(c.d);
      if (l.isNotEmpty) _focaEm(l.first);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.space) {
      c.nova();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.escape && _largo != null) {
      _alarga(null);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _alarga(String? d) {
    cena.fluxo.mede(seco: calmo(context));
    setState(() => _largo = d);
  }

  // ---- a tela

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, z) {
      _w = z.maxWidth;
      _h = z.maxHeight;
      final lado = umDia ? (_w * .33).clamp(212.0, 520.0) : 0.0, vao = umDia ? (_w * .03).clamp(20.0, 56.0) : 0.0;
      _esq = umDia ? 28 + lado + vao - 20 : 0;
      _gradeW = umDia ? min(980.0, _w - _esq) : _w;
      final n0 = min(_alvo, _p.visto[0].floor()) - (_dedo != 0 ? 1 : 0);
      final n1 = max(_alvo, _p.visto[0].ceil()) + (_dedo != 0 ? 1 : 0);
      final gesto = EmGesto(levado: _leva?.e.id, escolha: _escolha);
      final temHoje = _dias(_alvo).contains(Agora.hoje);
      Widget paginas(double alto, Widget Function(int) monta) => ClipRect(
        clipper: const _DasHoras(),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (var n = n0; n <= n1; n++)
              Positioned.fill(
                key: ValueKey(n),
                child: ExcludeFocus(
                  excluding: n != _alvo,
                  child: Movido(
                    repinta: _p,
                    transforma: (s) => n == _p.visto[0]
                        ? null
                        : Matrix4.translationValues((n - _p.visto[0]) * (s.width - margemDasHoras + 8), 0, 0),
                    child: RepaintBoundary(child: monta(n)),
                  ),
                ),
              ),
          ],
        ),
      );
      final grade = CustomMultiChildLayout(
        delegate: _Dois(_cab),
        children: [
          LayoutId(
            id: 'grade',
            // as horas passam por baixo do topo e somem aos poucos
            child: ShaderMask(
              shaderCallback: (z) {
                final alto = _cab.visto[0], h = max(1.0, z.height);
                return LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: umDia ? [0, 26 / h] : [0, max(0, alto - 26) / h, (alto + 8) / h],
                  colors: umDia
                      ? const [Color(0x00ffffff), branco]
                      : const [Color(0x00ffffff), Color(0x47ffffff), branco],
                ).createShader(z);
              },
              child: CustomSingleChildLayout(
                delegate: _Embaixo(_cab),
                child: SingleChildScrollView(
              clipBehavior: Clip.none,
              controller: _rola,
              child: SizedBox(
                height: ph * 24 + (umDia ? 40 : 28),
                child: Stack(
                  children: [
                    Positioned.fill(
                      bottom: umDia ? 40 : 28,
                      child: HorasDaGrade(ph, temHoje ? widget.minuto.value : null),
                    ),
                    Positioned.fill(
                      child: paginas(
                        0,
                        (n) => PaginaDaGrade(
                          p: _de(n),
                          ph: ph,
                          larguras: _larguras(n),
                          cena: cena,
                          versao: _versao,
                          minuto: widget.minuto.value,
                          gesto: gesto,
                          novo: c.rascunho.value?.id,
                          aoCriar: (d, m) => _largo != null && d == _largo && _w == 0
                              ? _alarga(null)
                              : c.cria(d: d, h: hora(m), hf: hora((m + 60) % 1440), df: m >= 1380 ? mais(d, 1) : null, de: _rectGlobal((d, m, m + 60))),
                          aoAlargar: (d) => umDia ? c.vai(vista: Vista.agenda, d: d) : _alarga(_largo == d ? null : d),
                          aoAndar: _aoAndar,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            ),
            ),
          ),
          LayoutId(
            id: 'topo',
            child: umDia
                ? const SizedBox()
                : Stack(
                    children: [
                      Positioned.fill(
                        bottom: 10,
                        child: ClipRect(
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                            child: const SizedBox.expand(),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: paginas(
                          0,
                          (n) => TopoDaSemana(
                            p: _de(n),
                            larguras: _larguras(n),
                            cena: cena,
                            pistas: n == _alvo ? _pistas : 3,
                            gesto: gesto,
                            novo: c.rascunho.value?.id,
                            versao: _versao,
                            aoDia: (d) => _largo == d ? _alarga(null) : c.vai(vista: Vista.dia, d: d),
                            aoMais: _troca,
                            aoCriar: (d) => c.cria(d: d),
                            aoAndar: _aoAndar,
                          ),
                        ),
                      ),
                      if (_de(_alvo).pistasUsadas > 3)
                        Positioned(
                          left: margemDasHoras - 40,
                          top: 64,
                          child: RotatedBox(
                            quarterTurns: _aberta ? 2 : 0,
                            child: BotaoRedondo(_aberta ? 'Recolher o dia inteiro' : 'Mostrar tudo do dia inteiro', Icones.agendaBaixo, _troca, casa: 28, tamanho: 16),
                            ),
                        ),
                    ],
                  ),
          ),
        ],
      );
      return Focus(
        focusNode: _raizFoco,
        onKeyEvent: _tecla,
        child: Listener(
          onPointerSignal: (e) {
            if (e is! PointerScrollEvent) return;
            final d = e.scrollDelta, lado = HardwareKeyboard.instance.isShiftPressed && d.dx == 0 ? d.dy : d.dx;
            if (lado.abs() <= (HardwareKeyboard.instance.isShiftPressed ? 0 : d.dy.abs())) return;
            GestureBinding.instance.pointerSignalResolver.register(
              e,
              (_) => _rodaLado(lado, e.timeStamp, HardwareKeyboard.instance.isShiftPressed),
            );
          },
          child: RawGestureDetector(
            gestures: {
              RecPega: GestureRecognizerFactoryWithHandlers<RecPega>(() => _pega, (_) {}),
              HorizontalDragGestureRecognizer: GestureRecognizerFactoryWithHandlers<HorizontalDragGestureRecognizer>(
                () => HorizontalDragGestureRecognizer(
                  supportedDevices: {PointerDeviceKind.touch, PointerDeviceKind.trackpad},
                ),
                (r) => r
                  ..onUpdate = (d) {
                    if (_dedo == 0) setState(() => _dedo = 1e-9);
                    _dedo -= d.delta.dx / _gradeW;
                    _p.vai([_alvo + _dedo.clamp(-1, 1)], rigidez: Molas.toque);
                  }
                  ..onEnd = (d) {
                    final x = _dedo - (d.primaryVelocity ?? 0) * .18 / _gradeW, a = _alvo;
                    setState(() => _dedo = 0);
                    _p.rigidez = const Rigidez(210, 26);
                    final n = a + (x.abs() < .16 ? 0 : x.sign.toInt());
                    n == a ? _p.vai([a.toDouble()]) : _vaiPagina(n);
                  },
              ),
            },
            child: MouseRegion(
              cursor: _leva == null
                  ? MouseCursor.defer
                  : (_leva!.estica ? SystemMouseCursors.resizeUpDown : SystemMouseCursors.grabbing),
              child: Opacity(
                opacity: 1,
                child: Stack(
                  key: cena.fluxo.raiz,
                  children: [
                    if (umDia)
                      Positioned(
                        left: 28,
                        width: lado,
                        top: 0,
                        bottom: 0,
                        child: ResumoDoDia(
                          d: diaNumero(_alvo),
                          c: c,
                          cena: cena,
                          largura: _w,
                          aoAndar: _aoAndar,
                        ),
                      ),
                    Positioned(left: _esq, width: _gradeW, top: 0, bottom: 0, child: grade),
                    if (_leva == null) ..._maisTarde(),
                    Positioned.fill(child: Fantasmas(cena.fluxo)),
                    if (_mao case final m?) Positioned.fill(child: CartaoNaMao(m, c.loja, raio: 14)),
                    if (_leva case final l?) _etiqueta(l),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );

  /// Um sinal no pé do dia que tem algo mais para baixo.
  Iterable<Widget> _maisTarde() sync* {
    final l = _larguras(_alvo), p = _de(_alvo);
    for (final (i, d) in p.dias.indexed) {
      if (p.blocos[i].isEmpty) continue;
      yield Positioned(
        left: _esq + l[i].$1,
        width: l[i].$2 - 5,
        bottom: 12,
        child: Center(
          child: ListenableBuilder(
            listenable: _rola,
            builder: (_, _) {
              if (!_rola.hasClients || !_rola.position.hasViewportDimension) return const SizedBox();
              final fim = (_rola.offset + _rola.position.viewportDimension - 12) / ph * 60;
              final b = p.blocos[i].where((b) => b.ini >= fim).firstOrNull;
              if (b == null) return const SizedBox();
              return Clicavel(
                rotulo: 'Mais tarde em ${dataLonga(d)}: ${b.e.titulo}, ${horaTexto(b.e.h)}',
                aoTocar: () => _mostra(b.e),
                construtor: (_, _) => Container(
                  height: 25,
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                  decoration: BoxDecoration(
                    color: branco,
                    borderRadius: BorderRadius.circular(99),
                    boxShadow: [sombraCss(2, 8, .14)],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: tonsCartao(b.e.cor).cheia),
                      ),
                      if (umDia) Txt(horaTexto(b.e.h), 13, peso: 600, iguais: true),
                      const Icone(Icones.agendaBaixo, tamanho: 11, cor: Cores.apagado),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      );
    }
  }

  void _troca() {
    cena.fluxo.mede(seco: calmo(context));
    setState(() => _aberta = !_aberta);
    _mudaTopo();
  }

  /// O horário em que o que está na mão ficaria.
  Widget _etiqueta(_Leva l) {
    final n = l.novo;
    final t = n.dia
        ? 'O dia inteiro'
        : (n.dura > 0 ? intervalo(n.ini, n.ini + n.dura) : horaTexto(n.h));
    Widget f = Container(
      height: 25,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: tintaForte,
        borderRadius: BorderRadius.circular(99),
        boxShadow: const [BoxShadow(color: Color.fromRGBO(24, 28, 44, .22), offset: Offset(0, 3), blurRadius: 10)],
      ),
      child: Txt(t, 12.5, linha: 25, peso: 600, cor: branco, linhas: 1, iguais: true),
    );
    final m = _mao;
    if (m == null) {
      final r = _rectDe(n);
      return Positioned(left: r.left + 8, top: r.bottom + 4, child: IgnorePointer(child: f));
    }
    f = Movido(
      repinta: m,
      transforma: (_) => Matrix4.translationValues(m.rect.left + 8, m.rect.top - 19, 0),
      child: f,
    );
    return Positioned(left: 0, top: 0, child: IgnorePointer(child: f));
  }
}

/// Recorta só na margem das horas: a página entra por baixo dela.
class _DasHoras extends CustomClipper<Rect> {
  const _DasHoras();
  @override
  Rect getClip(Size z) => Rect.fromLTRB(margemDasHoras - 8, 0, z.width, z.height);
  @override
  bool shouldReclip(_DasHoras o) => false;
}

/// O topo por cima, com a altura que a mola der; a grade ocupa tudo.
class _Dois extends MultiChildLayoutDelegate {
  _Dois(this.m) : super(relayout: m);
  final Mola m;
  @override
  void performLayout(Size z) {
    layoutChild('topo', BoxConstraints.tight(Size(z.width, m.visto[0])));
    layoutChild('grade', BoxConstraints.tight(z));
  }

  @override
  bool shouldRelayout(_Dois o) => o.m != m;
}

/// As horas, com a janela de rolagem começando embaixo do topo.
class _Embaixo extends SingleChildLayoutDelegate {
  _Embaixo(this.m) : super(relayout: m);
  final Mola m;
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) =>
      BoxConstraints.tight(Size(c.maxWidth, max(0.0, c.maxHeight - m.visto[0])));
  @override
  Offset getPositionForChild(Size z, Size filho) => Offset(0, m.visto[0]);
  @override
  bool shouldRelayout(_Embaixo o) => o.m != m;
}
