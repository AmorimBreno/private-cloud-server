import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../cena/capas.dart';
import '../../../cena/enfeite_contrato.dart';
import '../../../cena/estante.dart' show CliqueEm;
import '../../../cena/geral.dart';
import '../../../cena/motor.dart';
import '../../../cena/obra.dart';
import '../../../cena/pintor.dart';
import '../../../cena/tela3d.dart';
import '../../../movimento/pecas/base.dart' show calmo;
import 'nomes.dart';
import 'por_cima_aberta.dart';
import 'por_cima_geral.dart';

export '../../../cena/capas.dart' show CapaReal;
export '../../../cena/geral.dart'
    show Arrumacao, FiltroEstante, MemoriaEstante, Secao;
export '../../../cena/obra.dart' show Obra, Situacao;

/// Comanda uma [VistaEstante] de fora.
class ControleEstante extends ChangeNotifier {
  _VistaEstanteState? _v;

  /// `true` com a prateleira aberta à vista.
  bool get naFileira => _v?._motor?.modo == ModoEstante.fileira;

  /// Leva a câmera até uma obra.
  void mergulha(String id, [int volume = 0]) {
    final v = _v, m = v?._motor;
    if (m != null) return m.mergulha(id, volume);
    // Ainda se preparando: vai assim que aparecer.
    v?._logoQueAbrir = (m) => m.mergulha(id, volume);
  }

  /// Volta para a estante inteira. `false` se já estava nela.
  bool volta() {
    if (!naFileira) return false;
    _v!._motor!.volta();
    return true;
  }

  /// Abre a bandeja de enfeites.
  void decora() {
    volta();
    _v?._bandeja.value = true;
  }

  /// Rola a estante até o começo.
  void inicio() => _v?._motor?.geral.vai(0, 8);

  /// O que foi arrumado à mão e a altura da rolagem, para guardar.
  MemoriaEstante? get memoria => _v?._motor?.geral.memoria();

  // A vista avisa também no meio da montagem (mudou de tamanho, chegou obra);
  // quem escuta de fora só pode refazer a tela depois do quadro.
  bool _avisa = false, _foi = false;
  void _mudou() {
    if (_avisa) return;
    if (SchedulerBinding.instance.schedulerPhase !=
        SchedulerPhase.persistentCallbacks) {
      return notifyListeners();
    }
    _avisa = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _avisa = false;
      if (!_foi) notifyListeners();
    });
  }

  @override
  void dispose() {
    _foi = true;
    super.dispose();
  }
}

/// A estante de livros e mangás: a estante inteira, a prateleira aberta e o
/// voo entre as duas, num desenho só.
class VistaEstante extends StatefulWidget {
  const VistaEstante({
    super.key,
    required this.obras,
    required this.aoMudar,
    required this.aoAbrir,
    this.controle,
    this.arrumacao = const {},
    this.enfeites,
    this.filtro = FiltroEstante.tudo,
    this.capaReal,
    this.memoria,
    this.aoGuardar,
    this.busca,
    this.hoje,
  });

  final List<Obra> obras;

  /// A pessoa mudou página, volume, nota ou situação de uma obra.
  final void Function(Obra antes, Obra depois) aoMudar;

  /// Tocaram na capa do livro aberto. [capa] é onde ela está na janela, para o
  /// voo até a ficha.
  final void Function(Obra obra, int volume, Rect capa) aoAbrir;
  final ControleEstante? controle;
  final Arrumacao arrumacao;
  final LojaDeEnfeites? enfeites;
  final FiltroEstante filtro;
  final CapaReal? capaReal;

  /// O que [ControleEstante.memoria] devolveu da outra vez.
  final MemoriaEstante? memoria;

  /// A arrumação feita à mão mudou, ou a vista vai embora.
  final ValueChanged<MemoriaEstante>? aoGuardar;

  /// O botão de busca da seção, no alto à direita das duas vistas.
  final Widget? busca;

  /// O dia de hoje; de fora só nos testes.
  final DateTime Function()? hoje;

  @override
  State<VistaEstante> createState() => _VistaEstanteState();
}

class _VistaEstanteState extends State<VistaEstante>
    with SingleTickerProviderStateMixin {
  late final Ticker _relogio = createTicker(_tique);
  final FocusNode _foco = FocusNode(debugLabel: 'estante');
  final ValueNotifier<bool> _bandeja = ValueNotifier(false);
  final ValueNotifier<int> _seta = ValueNotifier(0);
  final Stopwatch _tempo = Stopwatch()..start(); // só para o ritmo dos gestos
  final GlobalKey _cena = GlobalKey();
  static Future<Tela3D>? _carregando;

  MotorEstante? _motor;
  Tela3D? _tela;
  Duration _ant = Duration.zero;
  Duration? _parouEm; // no relógio dos quadros
  Timer? _habito;
  bool _ligada = true, _ja = false, _acordou = false;
  int _leitura = 0, _guardada = -1;

  // A preparação, antes de aparecer.
  MotorEstante? _fazendo;
  (Size, double)? _medida;
  List<String>? _aCriar;
  Timer? _fatia, _sobras;
  int _fatias = 0;
  void Function(MotorEstante)? _logoQueAbrir;

  double get _agora => _tempo.elapsedMicroseconds / 1000;

  @override
  void initState() {
    super.initState();
    widget.controle?._v = this;
    // Os degradês e o shader são os mesmos para toda a vida do app.
    (_carregando ??= Tela3D.carrega()).then((t) {
      _carregando = null;
      if (!mounted) return t.solta();
      setState(() => _tela = t);
    });
  }

  @override
  void didUpdateWidget(VistaEstante velha) {
    super.didUpdateWidget(velha);
    if (velha.controle != widget.controle) {
      velha.controle?._v = null;
      widget.controle?._v = this;
    }
    final m = _motor;
    if (m == null) return;
    if (!identical(velha.obras, widget.obras)) m.trocaObras(widget.obras);
    if (velha.filtro != widget.filtro) m.trocaFiltro(widget.filtro);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ligada = TickerMode.valuesOf(context).enabled;
    if (ligada == _ligada) return;
    _ligada = ligada;
    if (ligada) {
      _acorda();
      if (_medida != null) _prepara();
      // As setas valem assim que a estante aparece, sem tirar o foco de
      // quem já o tem.
      if (FocusManager.instance.primaryFocus is FocusScopeNode?) {
        _foco.requestFocus();
      }
    } else {
      _habito?.cancel();
      _fatia?.cancel();
      _sobras?.cancel();
      _fatia = _sobras = null;
      _motor?.geral
        ?..cancelaArrasto()
        ..saiu();
      _motor?.pintor?.descansa();
      _bandeja.value = false;
      _guarda();
    }
  }

  @override
  void dispose() {
    if (widget.controle?._v == this) widget.controle?._v = null;
    _guarda();
    _habito?.cancel();
    _fatia?.cancel();
    _sobras?.cancel();
    _relogio.dispose();
    final m = _motor ?? _fazendo;
    if (m != null) {
      m.solta();
    } else {
      _tela?.solta();
    }
    _foco.dispose();
    _bandeja.dispose();
    _seta.dispose();
    super.dispose();
  }

  void _guarda() {
    final g = _motor?.geral;
    if (g != null) widget.aoGuardar?.call(g.memoria());
  }

  /// Os enfeites e as capas à vista ficam prontos aos poucos, um pedaço por
  /// volta, para a entrada não disputar quadro com desenho nenhum.
  void _prepara() {
    if (_ligada && _motor == null) {
      _fatia ??= Timer(Duration.zero, _umPouco);
    }
  }

  void _umPouco() {
    _fatia = null;
    final loja = widget.enfeites;
    final (t, dens) = _medida!;
    final falta = _aCriar ??= loja == null
        ? []
        : EstanteGeral.especiesEm(widget.arrumacao, widget.memoria, loja);
    if (falta.isNotEmpty) {
      _le(loja!, falta.removeLast());
      return _prepara();
    }
    final m = _fazendo ??= _faz(t, dens);
    if (m.aquece() && _fatias++ < 80) return _prepara();
    setState(() {
      _fazendo = null;
      _motor = m;
    });
    m.geral.entra();
    _logoQueAbrir?.call(m);
    _logoQueAbrir = null;
  }

  final Set<String> _lidas = {};

  /// Criar o primeiro de cada espécie lê o desenho, que fica guardado.
  void _le(LojaDeEnfeites loja, String nome) {
    if (_lidas.add(nome)) loja.cria(nome, calmo: true)?.solta();
  }

  /// As espécies que só a bandeja mostra, uma por vez, com a estante quieta.
  void _leSobras() {
    final loja = widget.enfeites;
    if (_sobras != null || loja == null) return;
    final nome = loja.nomes.where((n) => !_lidas.contains(n)).firstOrNull;
    if (nome == null) return;
    _sobras = Timer(const Duration(milliseconds: 90), () {
      _sobras = null;
      if (_relogio.isActive && !_motor!.soEnfeites) return;
      _le(loja, nome);
      _leSobras();
    });
  }

  MotorEstante _faz(Size t, double dens) {
    final m = MotorEstante(
      w: t.width,
      h: t.height,
      obras: widget.obras,
      arrumacao: widget.arrumacao,
      loja: widget.enfeites,
      calmo: calmo(context),
      filtro: widget.filtro,
      memoria: widget.memoria,
      pintor: PintorDeCena(_tela!, Capas(capaReal: widget.capaReal)),
    );
    m
      ..densidade = dens
      ..aoAcordar = _acorda
      ..aoMudar = _anota;
    if (widget.hoje != null) m.geral.hoje = widget.hoje!;
    m.avisos.addListener(() => widget.controle?._mudou());
    return m;
  }

  void _anota(Obra antes, Obra depois) => widget.aoMudar(antes, depois);

  // ---------- o relógio: só anda enquanto algo se mexe

  void _acorda() {
    _habito?.cancel();
    _habito = null;
    _ja = true;
    if (!_ligada || !mounted || _relogio.isActive || _motor == null) return;
    _acordou = true;
    unawaited(_relogio.start());
  }

  void _tique(Duration t) {
    final m = _motor!, agora = SchedulerBinding.instance.currentFrameTimeStamp;
    var ms = (t - _ant).inMicroseconds / 1000;
    if (_acordou) {
      // O primeiro quadro já vale: conta desde que parou.
      final p = _parouEm;
      ms = p == null ? 0 : (agora - p).inMicroseconds / 1000;
      _ant = t;
      _acordou = false;
      if (ms <= 0) return;
      final cena = math.min(ms, 1000 / 60);
      m.dormiu(math.min(ms - cena, 60000));
      ms = cena;
    } else {
      // Um enfeite sozinho se mexendo não precisa de mais que 60 quadros por
      // segundo, mesmo numa tela de 120.
      if (ms <= 0 || m.soEnfeites && !_ja && ms < 15) return;
      _ant = t;
      if (ms > 48) m.dormiu(math.min(ms - 48, 60000));
    }
    _ja = false;
    final mexe = m.passo(math.min(ms, 48));
    _olhaSeta();
    if (!mexe || m.soEnfeites) {
      m.adianta();
      _leSobras();
    }
    if (mexe) return;
    _relogio.stop();
    _parouEm = agora;
    _lePorCima();
    if (_guardada != m.geral.geracao) {
      _guardada = m.geral.geracao;
      _guarda();
    }
    final h = m.proximoHabito;
    if (h != null) {
      // Um pouco antes, para cair no quadro certo e não no seguinte.
      _habito = Timer(
        Duration(microseconds: math.max(1000, ((h - 4) * 1000).round())),
        _acorda,
      );
    }
  }

  /// Quem lê a tela só recebe a lista nova quando a cena para, e só se mudou.
  void _lePorCima() {
    if (!SemanticsBinding.instance.semanticsEnabled) return;
    final m = _motor!, g = m.geral, f = m.aberta.foco;
    final l = Object.hash(
      m.modo,
      identityHashCode(f?.obra),
      _aberta ? m.capaAberta() : null,
      g.s,
      _aberta
          ? 0
          : Object.hashAllUnordered([
              for (final c in g.vivos)
                if (!c.saindo) Object.hash(c.chave, c.obra, c.i, c.cx),
            ]),
    );
    if (l != _leitura) setState(() => _leitura = l);
  }

  // ---------- ponteiro

  bool get _aberta => _motor!.modo == ModoEstante.fileira;

  void _olhaSeta() {
    final m = _motor!, g = m.geral;
    final int s;
    if (_aberta) {
      s = m.voando
          ? 0
          : m.aberta.arrastando
          ? 3
          : m.aberta.sobreAlgo
          ? 1
          : 2;
    } else {
      s = g.arrastando || g.puxando
          ? 3
          : g.sobre != null || g.mira >= 0
          ? 1
          : 0;
    }
    _seta.value = s;
  }

  static const _setas = [
    SystemMouseCursors.basic,
    SystemMouseCursors.click,
    SystemMouseCursors.grab,
    SystemMouseCursors.grabbing,
  ];

  int? _dedo;

  void _desce(PointerDownEvent e) {
    if (_dedo != null || e.buttons & kPrimaryButton == 0) return;
    _dedo = e.pointer;
    _bandeja.value = false;
    _foco.requestFocus();
    final p = e.localPosition, m = _motor!;
    if (_aberta) {
      if (!m.voando) m.aberta.aperta(p.dx, p.dy);
    } else {
      m.geral
        ..poeFoco(null)
        ..aperta(p.dx, p.dy, _agora, toque: e.kind != PointerDeviceKind.mouse);
    }
    _acorda();
  }

  void _anda(PointerEvent e) {
    final p = e.localPosition, m = _motor!;
    if (_aberta) {
      if (e.pointer == _dedo && e.down) {
        m.aberta.arrasta(p.dx, p.dy, _agora);
      } else if (!e.down) {
        m.aberta.mouse(p.dx, p.dy);
      }
      if (!m.voando) _acorda();
      return;
    }
    if (e.down && e.pointer != _dedo) return;
    m.geral.move(p.dx, p.dy, _agora, toque: e.kind != PointerDeviceKind.mouse);
    _olhaSeta();
  }

  void _sobe(PointerEvent e) {
    if (e.pointer != _dedo) return;
    _dedo = null;
    final cancela = e is PointerCancelEvent, m = _motor!;
    if (_aberta) {
      final c = m.aberta.solta(_agora, cancela: cancela);
      switch (c?.em) {
        case CliqueEm.aberto:
          _abre();
        case CliqueEm.volume:
          _volume(c!.caixa.volume);
        case CliqueEm.enfeite:
          final n = c!.caixa.enfeite!;
          n.mal ? n.conserta() : n.toque();
        default:
      }
      if (e.kind != PointerDeviceKind.mouse) m.aberta.mouseSaiu();
    } else {
      final c = m.geral.solta(_agora, cancela: cancela);
      if (c != null) m.mergulha(c.id, c.volume);
      if (e.kind != PointerDeviceKind.mouse) m.geral.saiu();
    }
    _acorda();
  }

  void _sai(PointerExitEvent _) {
    final m = _motor;
    if (m == null) return;
    m.aberta.mouseSaiu();
    m.geral.saiu();
    _acorda();
  }

  void _roda(PointerSignalEvent e) {
    if (e is! PointerScrollEvent ||
        HardwareKeyboard.instance.isControlPressed) {
      return;
    }
    GestureBinding.instance.pointerSignalResolver.register(e, (e) {
      final d = (e as PointerScrollEvent).scrollDelta;
      _rola(d.dx, d.dy);
    });
  }

  void _rola(double dx, double dy) {
    final m = _motor!;
    if (_aberta) {
      if (!m.voando) {
        m.aberta.roda(dx.abs() > dy.abs() ? dx : dy, _agora);
      }
    } else if (dy != 0) {
      m.geral.roda(dy);
    }
    _acorda();
  }

  // Dois dedos no touchpad: a estante segue os dedos e sai no embalo.
  final List<(double, double)> _dois = [];

  void _doisDedos(PointerPanZoomUpdateEvent e) {
    _rola(-e.panDelta.dx, -e.panDelta.dy);
    _dois.add((_agora, e.pan.dy));
    if (_dois.length > 6) _dois.removeAt(0);
  }

  void _doisDedosFim(PointerPanZoomEndEvent _) {
    if (!_aberta && _dois.length > 1) {
      final a = _dois.first, b = _dois.last, dt = _agora - a.$1;
      final v = _agora - b.$1 < 60 && dt > 0 ? -(b.$2 - a.$2) / dt * 1000 : 0.0;
      if (v.abs() > 200) {
        final g = _motor!.geral;
        g.vai(g.alvoS + v.clamp(-6000, 6000) * .32, 6.5);
      }
    }
    _dois.clear();
  }

  // ---------- o que se faz com o livro aberto

  void _abre() {
    final m = _motor!, f = m.aberta.foco;
    if (f == null || m.voando) return;
    final r = m.capaAberta(), o = _cena.currentContext?.findRenderObject();
    if (r == null || o is! RenderBox) return;
    widget.aoAbrir(
      f.obra,
      f.daVez.volume,
      MatrixUtils.transformRect(o.getTransformTo(null), r),
    );
  }

  void _volume(int v) {
    final m = _motor!, o = m.aberta.foco!.obra;
    if (!o.lendo) {
      m.aberta.mostraVolume(v);
    } else if (v != o.volumeAtual) {
      m.muda(o.noVolume(v));
    }
    _acorda();
  }

  // ---------- teclado

  KeyEventResult _tecla(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent || !_foco.hasPrimaryFocus) {
      return KeyEventResult.ignored;
    }
    final t = HardwareKeyboard.instance;
    if (t.isControlPressed || t.isAltPressed || t.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final k = e.logicalKey, m = _motor;
    if (m == null) return KeyEventResult.ignored;
    final foi = _aberta ? _teclaAberta(k, m) : _teclaGeral(k, m, t);
    if (foi) _acorda();
    return foi ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  bool _teclaAberta(LogicalKeyboardKey k, MotorEstante m) {
    final b = m.aberta, r = b.rumo;
    switch (k) {
      case LogicalKeyboardKey.escape:
        m.volta();
      case LogicalKeyboardKey.arrowRight || LogicalKeyboardKey.arrowDown:
        b.vai(r + 1);
      case LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.arrowUp:
        b.vai(r - 1);
      case LogicalKeyboardKey.home:
        b.vai(0);
      case LogicalKeyboardKey.end:
        b.vai(b.fila.length - 1);
      case LogicalKeyboardKey.pageDown:
        b.vai(r + 5);
      case LogicalKeyboardKey.pageUp:
        b.vai(r - 5);
      case LogicalKeyboardKey.enter:
        _abre();
      default:
        return false;
    }
    return true;
  }

  bool _teclaGeral(LogicalKeyboardKey k, MotorEstante m, HardwareKeyboard t) {
    final g = m.geral, c = g.comFoco;
    switch (k) {
      case LogicalKeyboardKey.escape:
        if (g.arrastando) {
          g.cancelaArrasto();
        } else if (_bandeja.value) {
          _bandeja.value = false;
        } else if (c != null) {
          g.poeFoco(null);
        } else {
          return false;
        }
      case LogicalKeyboardKey.arrowRight:
        g.foca(1);
      case LogicalKeyboardKey.arrowLeft:
        g.foca(-1);
      case LogicalKeyboardKey.arrowDown:
        g.rola(110);
      case LogicalKeyboardKey.arrowUp:
        g.rola(-110);
      case LogicalKeyboardKey.pageDown:
        g.rola(g.alto * .8);
      case LogicalKeyboardKey.pageUp:
        g.rola(-g.alto * .8);
      case LogicalKeyboardKey.home:
        g.inicio();
      case LogicalKeyboardKey.end:
        g.ate();
      case LogicalKeyboardKey.space when c == null:
        g.rola((t.isShiftPressed ? -1 : 1) * g.alto * .8);
      case LogicalKeyboardKey.enter ||
              LogicalKeyboardKey.numpadEnter ||
              LogicalKeyboardKey.space
          when c != null:
        final l = g.clica(c);
        if (l != null) m.mergulha(l.id, l.volume);
      case LogicalKeyboardKey.delete || LogicalKeyboardKey.backspace
          when c != null && c.enfeite != null:
        g.tira(c);
      default:
        return false;
    }
    return true;
  }

  // ---------- montar

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, limites) {
      final t = limites.biggest;
      if (_tela == null || t.isEmpty || !t.isFinite) {
        return const SizedBox.expand();
      }
      final dens = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1;
      final m = _motor;
      if (m == null) {
        _medida = (t, dens);
        _prepara();
        return const SizedBox.expand();
      }
      m.densidade = dens;
      final c = calmo(context);
      if (m.geral.calmo != c) m.geral.calmo = m.aberta.calmo = c;
      m.tamanho(t.width, t.height);
      if (!_relogio.isActive && _parouEm == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _acorda());
      }
      return Focus(
        focusNode: _foco,
        autofocus: true,
        onKeyEvent: _tecla,
        // A roda vale também por cima dos botões e dos títulos.
        child: Listener(
          onPointerSignal: _roda,
          onPointerPanZoomUpdate: _doisDedos,
          onPointerPanZoomEnd: _doisDedosFim,
          child: Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.hardEdge,
            children: [
              ValueListenableBuilder(
                valueListenable: _seta,
                builder: (_, s, cena) => MouseRegion(
                  cursor: _setas[s],
                  onHover: _anda,
                  onExit: _sai,
                  child: cena,
                ),
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _desce,
                  onPointerMove: _anda,
                  onPointerUp: _sobe,
                  onPointerCancel: _sobe,
                  child: RepaintBoundary(
                    key: _cena,
                    child: CustomPaint(
                      painter: PintorDaVista(
                        m,
                        leitura: _leitura,
                        aoTocar: (c) {
                          final l = m.geral.clica(c);
                          if (l != null) m.mergulha(l.id, l.volume);
                        },
                        aoAbrir: _abre,
                      ),
                      isComplex: true,
                      willChange: true,
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
              PorCimaGeral(
                motor: m,
                bandeja: _bandeja,
                busca: widget.busca,
                foco: _foco,
                loja: widget.enfeites,
                hoje: widget.hoje ?? DateTime.now,
              ),
              PorCimaAberta(
                motor: m,
                busca: widget.busca,
                foco: _foco,
                hoje: widget.hoje ?? DateTime.now,
              ),
            ],
          ),
        ),
      );
    },
  );
}
