import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../comum/comum.dart';
import '../../dados/anotacoes.dart';
import '../../movimento/pecas/pecas.dart';
import '../calendario/tipos.dart' show coresPostit;
import 'abertura.dart';
import 'cabecalho.dart';
import 'caixas.dart';
import 'cartoes.dart';
import 'folha.dart';
import 'grade.dart';
import 'icones_notas.dart';
import 'mao.dart';
import 'navega.dart';
import 'pecas.dart';
import 'rapida.dart';

/// Uma tela inteira da estante: cabeçalho e grade, com a rolagem dela.
class _Camada {
  _Camada(this.onde, {double y = 0}) : rola = ScrollController(initialScrollOffset: y);
  Onde onde;
  String busca = '';
  final ScrollController rola;
  final chave = GlobalKey();
  final flip = GlobalKey();
  final mini = GlobalKey();
  final campo = TextEditingController();
  final foco = FocusNode();
  final rolado = ValueNotifier(false);
  void dispose() {
    rola.dispose();
    campo.dispose();
    foco.dispose();
    rolado.dispose();
  }
}

/// Uma nota aberta como página.
class _Folha {
  _Folha(this.id, {this.cena, this.focaTitulo = false});
  final String id;
  CenaPagina? cena;
  final bool focaTitulo;
  bool saindo = false;
  final chave = GlobalKey<FolhaAbertaState>();
  final some = ValueNotifier(1.0);
}

class PaginaNotas extends StatefulWidget {
  const PaginaNotas({super.key, required this.navega, required this.apoio});
  final NavegaNotas navega;
  final ApoioNotas apoio;
  @override
  State<PaginaNotas> createState() => PaginaNotasState();
}

class PaginaNotasState extends State<PaginaNotas> with TickerProviderStateMixin implements TelaDasNotas, DonoDaGrade {
  @override
  NavegaNotas get navega => widget.navega;
  @override
  LojaAnotacoes get loja => widget.navega.loja;
  @override
  final naMao = ValueNotifier<String?>(null);
  @override
  final folhas = <String, BuildContext>{};
  @override
  final composicao = TextEditingController();

  late _Camada _c = _Camada(navega.onde);
  _Camada? _sai;
  CenaCaderno? _cena;
  VoidCallback? _fila;
  final _folhas = <_Folha>[];
  String? _rapida;
  var _rapidaKey = GlobalKey<FolhaRapidaState>();
  Widget Function(BuildContext)? _dialogo;
  Widget Function(BuildContext)? _cobre;
  final _aviso = GlobalKey<AvisoState>();
  final _raiz = GlobalKey();
  final _foco = FocusNode(debugLabel: 'anotacoes');
  final _rolaRapidas = ScrollController();
  final _guardaY = <String, double>{};
  Timer? _bt;
  late final _mao = MaoComNota(
    vsync: this,
    navega: navega,
    naMao: naMao,
    rola: () => _c.rola,
    area: () => lugarDe(_raiz.currentContext!),
    camada: () => Overlay.of(context),
  );

  @override
  void initState() {
    super.initState();
    navega.tela = this;
    loja.addListener(_mudou);
    loja.texto.addListener(_mudou);
    _ouve(_c);
    // A página saiu da memória com uma nota aberta: volta com ela.
    if (loja.nota(navega.aberta) case final n?) _folhas.add(_Folha(n.id));
  }

  void _ouve(_Camada c) {
    c.campo.addListener(() => _digita(c));
    c.rola.addListener(() => c.rolado.value = c.rola.hasClients && c.rola.offset > 1);
  }

  void _mudou() {
    if (!mounted) return;
    setState(() {
      if (_c.onde.t == Parte.pasta && loja.pasta(_c.onde.id) == null) {
        _c.onde = const Onde.casa();
      } else if (_c.onde.div != null && loja.pasta(_c.onde.div) == null) {
        _c.onde = Onde(Parte.pasta, _c.onde.id);
      }
      _folhas.removeWhere((f) => loja.nota(f.id) == null && !f.saindo);
    });
    _diz();
  }

  void _diz() {
    final a = _folhas.where((f) => !f.saindo).lastOrNull?.id;
    if (navega.onde == _c.onde && navega.aberta == a) return;
    navega.poe(onde: _c.onde, aberta: a, fecha: a == null);
  }

  BuildContext get raiz => _raiz.currentContext!;
  void focaPagina() => _foco.requestFocus();

  /// Volta para a nota [id]: se ela está logo embaixo, só fecha a de cima.
  void voltaPara(String id) {
    final v = _folhas.where((f) => !f.saindo).toList();
    v.length > 1 && v[v.length - 2].id == id ? fecha() : abreNota(id);
  }

  void _poeCobre(Widget Function(BuildContext c, VoidCallback fecha) tela) {
    late final Widget Function(BuildContext) f;
    f = (c) => tela(c, () => mounted && _cobre == f ? setState(() => _cobre = null) : null);
    setState(() => _cobre = f);
  }

  void avisa(String t, [VoidCallback? desfaz]) => _aviso.currentState?.mostra(t, desfaz);
  bool get _seco => calmo(context) || !TickerMode.valuesOf(context).enabled;

  /// Pedir algo no meio da cena não se perde: ela corre até o fim e o pedido
  /// acontece em seguida.
  bool _depois(VoidCallback f) {
    if (_cena == null) return false;
    _fila = f;
    _cena!.apressa();
    return true;
  }

  // ---- busca
  void _digita(_Camada c) {
    final t = c.campo.text.trim();
    _bt?.cancel();
    void vai() {
      if (!mounted || c != _c || t == c.busca) return;
      setState(() => c.busca = t);
    }

    c.busca.isEmpty || t.isEmpty ? vai() : _bt = Timer(const Duration(milliseconds: 90), vai);
  }

  // ---- andar
  @override
  void vai(Onde q) {
    if (_depois(() => vai(q))) return;
    Pop.aberto?.fecha();
    _rapidaKey.currentState?.fecha();
    final tinhaNota = _folhas.any((f) => !f.saindo), buscava = _c.busca.isNotEmpty, antes = _c.onde;
    _bt?.cancel();
    if (buscava || _c.campo.text.isNotEmpty) {
      _c.busca = '';
      _c.campo.clear();
    }
    if (_c.rola.hasClients) _guardaY[antes.chave] = _c.rola.offset;
    if (tinhaNota) {
      _poeOnde(q);
      return _fechaFolhas();
    }
    if (q == antes) return setState(() {});
    if (q.id == antes.id && q.t == antes.t) return _poeOnde(q, fica: true);
    if (!_seco && !buscava && _c.onde.t == Parte.casa && q.t == Parte.pasta && q.div == null && _visivel(navega.alvoDe(q.id))) return unawaited(_abreCaderno(q));
    if (!_seco && !buscava && antes.t == Parte.pasta && q.t == Parte.casa && loja.pasta(antes.id) != null) return unawaited(_fechaCaderno());
    _poeOnde(q);
  }

  bool _visivel(AlvoNotaState? a) {
    if (a == null) return false;
    final r = lugarEm(a.context, _raiz.currentContext!), h = _raiz.currentContext!.size!.height;
    return r.top > 0 && r.top < h - 80;
  }

  void _poeOnde(Onde q, {bool fica = false}) {
    setState(() => _c.onde = q);
    _diz();
    if (fica) return;
    final y = q.t == Parte.pasta ? 0.0 : _guardaY[q.chave] ?? 0.0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _c.rola.hasClients) _c.rola.jumpTo(y.clamp(0, _c.rola.position.maxScrollExtent));
    });
    _foco.requestFocus();
  }

  (Offset, double) _canto(BuildContext c) {
    final r = lugarEm(c, _raiz.currentContext!);
    return (r.topLeft, r.width);
  }

  void _marcaVoos(CenaCaderno cena, _Camada c) {
    final raiz = _raiz.currentContext!, h = raiz.size!.height, notas = c.onde.div != null ? loja.de(c.onde.div) : loja.tudo(c.onde.id!);
    var i = 0;
    for (final n in notas) {
      if (i > 13) break;
      final f = folhas[n.id];
      if (f == null || !f.mounted) continue;
      final r = lugarEm(f, raiz);
      if (r.top < h + 40 && r.bottom > 40) cena.poeVoo(n.id, r, i++);
    }
  }

  Future<void> _abreCaderno(Onde q) async {
    final cena = CenaCaderno(abre: true, vsync: this)
      ..pasta = loja.pasta(q.id)
      ..frente = loja.tudo(q.id!).firstOrNull
      ..tela = _raiz.currentContext!.size!;
    // O caderno da estante, parado, sem o levantar do mouse.
    final cd = navega.alvoDe(q.id)!.cadernoAqui.currentContext!;
    cena.naEstante = cena.noTitulo = _canto(cd);
    final nova = _Camada(q);
    _ouve(nova);
    setState(() {
      _sai = _c;
      _c = nova;
      _cena = cena;
    });
    _diz();
    await _roda(cena, () {
      final m = nova.mini.currentContext;
      if (m != null) cena.noTitulo = _canto(m);
      _marcaVoos(cena, nova);
    });
  }

  Future<void> _fechaCaderno() async {
    final cena = CenaCaderno(abre: false, vsync: this)
      ..pasta = loja.pasta(_c.onde.id)
      ..frente = _c.onde.div != null ? loja.de(_c.onde.div).firstOrNull : loja.tudo(_c.onde.id!).firstOrNull
      ..tela = _raiz.currentContext!.size!;
    if (_c.mini.currentContext case final m?) cena.noTitulo = cena.naEstante = _canto(m);
    _marcaVoos(cena, _c);
    final id = _c.onde.id, nova = _Camada(const Onde.casa(), y: _guardaY[Parte.casa.name] ?? 0);
    _ouve(nova);
    setState(() {
      _sai = _c;
      _c = nova;
      _cena = cena;
    });
    _diz();
    await _roda(cena, () {
      final cd = navega.alvoDe(id)?.cadernoAqui.currentContext;
      if (cd != null) cena.naEstante = _canto(cd);
    });
  }

  Future<void> _roda(CenaCaderno cena, VoidCallback mede) async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    mede();
    setState(() {});
    await cena.relogio.forward().orCancel.catchError((_) {});
    if (!mounted) return;
    final velha = _sai;
    setState(() {
      _cena = null;
      _sai = null;
    });
    _foco.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      cena.dispose();
      velha?.dispose();
    });
    final f = _fila;
    _fila = null;
    f?.call();
  }

  // ---- notas abertas
  bool _dentro(BuildContext c) {
    final r = lugarEm(c, _raiz.currentContext!);
    return r.top < _raiz.currentContext!.size!.height + 40 && r.bottom > 40;
  }

  Origem _origemDaFolha(Nota n, BuildContext f) => Origem(
    r: lugarEm(f, _raiz.currentContext!),
    raio: 14,
    capa: n.capa != null,
    ponto: n.titulo.isEmpty ? null : Offset.zero,
    letra: f.size!.width * .05 * 1.52,
    copia: FolhaNota(n, loja: loja, fundo: _c.onde.t == Parte.pasta && loja.pasta(_c.onde.id)?.forma == FormaPasta.fichario ? const Color(0xfffbfbfd) : const Color(0xffffffff)),
  );

  /// [de] é de onde a página cresce; sem isso, ela só aparece.
  void abreNota(String id, {Origem? de, bool focaTitulo = false, bool porCima = false}) {
    if (_depois(() => abreNota(id, focaTitulo: focaTitulo))) return;
    if (loja.nota(id) == null) return;
    Pop.aberto?.fecha();
    final ja = _folhas.where((f) => f.id == id).lastOrNull;
    if (ja != null && ja.saindo && ja == _folhas.last) {
      setState(() => ja.saindo = false);
      unawaited(ja.cena?.vai(1).then((ok) => ok ? _chegou(ja) : null));
      return _diz();
    }
    if (ja != null && ja == _folhas.last) return;
    final f = _Folha(id, cena: de == null || _seco ? null : CenaPagina(de), focaTitulo: focaTitulo);
    final velhas = porCima ? const <_Folha>[] : _folhas.where((x) => !x.saindo).toList();
    setState(() => _folhas.add(f));
    _diz();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final c = f.cena;
      if (c == null) {
        setState(() => _folhas.removeWhere(velhas.contains));
        return;
      }
      _acertaPar(f);
      unawaited(c.vai(1).then((ok) {
        if (!ok || !mounted) return;
        _folhas.removeWhere(velhas.contains);
        _chegou(f);
      }));
    });
  }

  void _chegou(_Folha f) {
    if (!mounted) return;
    final c = f.cena;
    setState(() => f.cena = null);
    WidgetsBinding.instance.addPostFrameCallback((_) => c?.dispose());
  }

  void _acertaPar(_Folha f) {
    final c = f.cena!, s = f.chave.currentState, o = c.origem;
    if (s == null) return;
    final raiz = _raiz.currentContext!;
    if (o.capa) {
      final b = s.lugarDaCapa(raiz);
      if (b == null) return;
      double k(Rect r) => r.width / 1200 > r.height / 800 ? r.width / 1200 : r.height / 800;
      c.par = (o.r.center, b.center, k(o.r) / k(b));
    } else if (o.ponto != null && o.letra != null) {
      final b = s.lugarDoTitulo(raiz);
      if (b == null || b.top < 0) return;
      final margem = o.ponto == Offset.zero ? o.r.width * .095 : 0.0;
      c.par = (o.r.topLeft + o.ponto! + Offset(margem, margem), b.topLeft, o.letra! / s.letraDoTitulo);
    }
  }

  /// Volta para de onde a página [f] veio.
  void _sai1(_Folha f, Origem? para) {
    setState(() => f.saindo = true);
    _diz();
    void fora() {
      if (!mounted) return;
      setState(() => _folhas.remove(f));
      final c = f.cena;
      WidgetsBinding.instance.addPostFrameCallback((_) => c?.dispose());
    }

    if (_seco) return fora();
    if (para == null) {
      final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 160));
      c.addListener(() => f.some.value = 1 - curvaEase.transform(c.value));
      c.forward().then((_) {
        c.dispose();
        fora();
      });
      return;
    }
    final velha = f.cena, c = CenaPagina(para, de: velha?.x.x[0] ?? 1, v: velha?.x.v[0] ?? 0);
    f.cena = c;
    _acertaPar(f);
    setState(() {});
    if (velha != null) WidgetsBinding.instance.addPostFrameCallback((_) => velha.dispose());
    unawaited(c.vai(0).then((ok) => ok && f.saindo ? fora() : null));
  }

  void _fechaFolhas() {
    final vivas = _folhas.where((f) => !f.saindo).toList();
    if (vivas.isEmpty) return;
    final f = vivas.last;
    if (vivas.length > 1) _folhas.removeWhere((x) => x != f && vivas.contains(x));
    loja.colhe();
    setState(() => f.saindo = true);
    _foco.requestFocus();
    // Quem fecha a nota vê a grade já atualizada: a origem é medida nela.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final n = loja.nota(f.id), g = folhas[f.id];
      final tem = n != null && !n.rapida && g != null && g.mounted && g.findRenderObject() is RenderBox && _dentro(g);
      _sai1(f, tem ? _origemDaFolha(n, g) : null);
    });
  }

  @override
  bool fecha() {
    if (_dialogo != null) {
      setState(() => _dialogo = null);
      return true;
    }
    if (_rapida != null) {
      _rapidaKey.currentState?.fecha();
      return true;
    }
    final vivas = _folhas.where((f) => !f.saindo).toList();
    if (vivas.isEmpty) return false;
    if (vivas.length > 1) {
      final f = vivas.last, embaixo = vivas[vivas.length - 2];
      loja.colhe();
      _sai1(f, embaixo.chave.currentState?.origemDaLinha(f.id, _raiz.currentContext!));
      embaixo.chave.currentState?.voltou(f.id);
      return true;
    }
    _fechaFolhas();
    return true;
  }

  @override
  void abre(String id) {
    if (_depois(() => abre(id))) return;
    _rapidaKey.currentState?.fecha();
    final n = loja.nota(id);
    if (n == null) return;
    final f = folhas[id], ve = _folhas.isEmpty && f != null && f.mounted && _dentro(f);
    if (n.rapida) return abreRapida(id, ve ? f : null);
    abreNota(id, de: ve ? _origemDaFolha(n, f) : null);
  }

  void abreRapida(String id, [BuildContext? de]) {
    if (_rapida != null && _rapida != id) _rapidaKey = GlobalKey();
    setState(() => _rapida = id);
  }

  @override
  void nova({bool rapida = false}) {
    if (_depois(() => nova(rapida: rapida))) return;
    if (rapida) {
      final n = loja.nova(rapida: true, cor: _corDaVez);
      return abreRapida(n.id);
    }
    final n = loja.nova(pasta: _c.onde.pasta);
    abreNota(n.id, focaTitulo: true);
  }

  String get _corDaVez => coresPostit.keys.elementAt(loja.rapidas.length % 5);

  @override
  void criaRapida(String texto, Rect de) {
    loja.nova(
      rapida: true,
      cor: _corDaVez,
      doc: [
        for (final l in texto.split('\n')) {'type': 'paragraph', if (l.isNotEmpty) 'content': [{'type': 'text', 'text': l}]},
      ],
    );
  }

  // ---- cartões
  @override
  void abreCartao(Nota n, BuildContext folha) {
    if (_mao.houve || _cena != null) return;
    n.rapida ? abreRapida(n.id, folha) : abreNota(n.id, de: _origemDaFolha(n, folha));
  }

  @override
  void abrePasta(Pasta p) => vai(Onde(Parte.pasta, p.id));
  @override
  void trocaDivisoria(String? div) => vai(Onde(Parte.pasta, _c.onde.id, div));
  @override
  void pegaNota(PointerDownEvent e, Nota n, BuildContext folha) => _cena == null ? _mao.pega(e, n, folha) : null;

  @override
  void opcoesDaNota(Nota n, Rect de, BuildContext? folha) {
    abreMenu(_ctx, de, [
      if (folha != null) Item('Abrir', () => folha.mounted ? abreCartao(n, folha) : abre(n.id), icone: IconesNotas.amplia),
      if (n.rapida)
        Item('Virar nota', () => loja.muda(n.id, LojaAnotacoes.promove(n)), icone: IconesNotas.folha)
      else if (n.capa != null || EscolheFoto.tem(_ctx))
        Item(n.capa != null ? 'Trocar capa' : 'Colocar capa', () => capaDe(n, de), icone: IconesNotas.foto),
      if (n.base == null) Item(n.pasta != null ? 'Mudar de caderno' : 'Guardar em um caderno', () => paraOnde(n, de), icone: IconesNotas.caderno),
      const Item.risco(),
      Item(folha != null ? 'Apagar' : n.base != null ? 'Apagar página' : 'Apagar nota', () => apaga(n.id), icone: IconesNotas.lixo, mal: true),
    ]);
  }

  /// Contexto de dentro da página, com a loja à mão.
  BuildContext get _ctx => _aviso.currentContext!;

  void capaDe(Nota n, Rect de) {
    late Pop p;
    p = Pop.abre(_ctx, de, (_, _) => ListenableBuilder(listenable: loja, builder: (_, _) => CaixaCapa(nota: n, loja: loja, aoTirar: () {
      loja.muda(n.id, {'capa': null});
      p.fecha(devolve: true);
    })));
  }

  void paraOnde(Nota n, Rect de) {
    Widget lombada(String cor) => CustomPaint(size: const Size(14, 18), painter: _Lombada(corNota(cor)));
    abreMenu(_ctx, de, [
      if (n.pasta != null) ...[Item('Tirar do caderno', () => loja.move(n.id, null), icone: IconesNotas.tira), const Item.risco()],
      for (final p in loja.topo) ...[
        Item(p.nome, () => _leva(n, p.id), peca: lombada(p.cor)),
        for (final d in loja.divisorias(p.id)) Item(d.nome, () => _leva(n, d.id), peca: lombada(d.cor), recuo: 20),
      ],
      const Item.risco(),
      Item('Novo caderno', () => fazCaderno(feito: (p) => loja.move(n.id, p.id)), icone: Icones.mais),
    ]);
  }

  void _leva(Nota n, String pasta) {
    if (_depois(() => _leva(n, pasta))) return;
    final f = folhas[n.id];
    if (_seco || _folhas.isNotEmpty || f == null || !f.mounted || !_dentro(f)) return loja.move(n.id, pasta);
    var a = navega.alvoDe(pasta);
    if (!_visivel(a)) a = navega.alvoDe(pasta, caderno: false) ?? navega.alvoDe(loja.pasta(pasta)?.pai, caderno: false);
    a == null || a.widget.id != pasta ? loja.move(n.id, pasta) : unawaited(_mao.leva(n, f, a));
  }

  void apaga(String id) {
    final n = loja.nota(id);
    if (n == null) return;
    if (_folhas.any((f) => f.id == id && !f.saindo)) fecha();
    final desfaz = loja.apaga(id);
    avisa(n.base != null ? 'Página apagada' : 'Nota apagada', desfaz);
  }

  @override
  void opcoesDaPasta(Pasta p, Rect de) {
    final dv = p.forma == FormaPasta.divisoria, que = p.forma == FormaPasta.fichario ? 'fichário' : 'caderno';
    abreMenu(_ctx, de, [
      dv
          ? Item('Mudar nome ou cor', () => novaDivisoria(loja.pasta(p.pai)!, de, ja: p), icone: IconesNotas.lapis)
          : Item('Editar $que', () => fazCaderno(ja: p), icone: IconesNotas.lapis),
      if (p.forma == FormaPasta.fichario) Item('Nova divisória', () => novaDivisoria(p, de), icone: Icones.mais),
      const Item.risco(),
      Item(dv ? 'Apagar divisória' : 'Apagar $que', icone: IconesNotas.lixo, mal: true, () {
        final volta = _c.onde, desfaz = loja.apagaPasta(p.id);
        avisa(dv ? 'Divisória apagada. As notas ficaram no fichário.' : '${maiuscula(que)} apagado. As notas ficaram soltas.', () {
          desfaz();
          if (_folhas.isEmpty) vai(volta);
        });
      }),
    ]);
  }

  static String maiuscula(String t) => t[0].toUpperCase() + t.substring(1);

  @override
  void novaDivisoria(Pasta p, Rect de, {Pasta? ja}) {
    final cor = const ['coral', 'azul', 'verde', 'lilas', 'rosa', 'turquesa'][loja.divisorias(p.id).length % 6];
    late Pop pop;
    pop = Pop.abre(_ctx, de, (_, _) => CaixaDivisoria(ja: ja, cor: cor, aoSalvar: (nome, cor) {
      pop.fecha(devolve: true);
      if (ja != null) return loja.mudaPasta(ja.id, {'nome': nome, 'cor': cor});
      final d = loja.criaPasta(nome: nome, cor: cor, forma: FormaPasta.divisoria, pai: p.id);
      if (_c.onde.id == p.id) vai(Onde(Parte.pasta, p.id, d.id));
    }));
  }

  @override
  void criaCaderno() => fazCaderno();

  void fazCaderno({Pasta? ja, void Function(Pasta)? feito}) => setState(() {
    _dialogo = (_) => FichaCaderno(
      ja: ja,
      aoFechar: () {
        setState(() => _dialogo = null);
        _foco.requestFocus();
      },
      aoSalvar: (d) {
        if (ja != null) return loja.mudaPasta(ja.id, {'nome': d.nome, 'forma': d.forma.name, 'cor': d.cor, 'capa': d.capa, 'etiqueta': d.etiqueta});
        final p = loja.criaPasta(nome: d.nome, forma: d.forma, cor: d.cor, capa: d.capa, etiqueta: d.etiqueta);
        if (feito != null) return feito(p);
        vai(const Onde.casa());
        // O caderno novo fica à vista na estante.
        WidgetsBinding.instance.addPostFrameCallback((_) => WidgetsBinding.instance.addPostFrameCallback((_) {
          final a = navega.alvoDe(p.id);
          if (a != null && mounted) Scrollable.ensureVisible(a.context, alignment: .5, duration: Duration(milliseconds: _seco ? 1 : 300), curve: curvaPadrao);
        }));
      },
    );
  });

  @override
  void dispose() {
    if (navega.tela == this) navega.tela = null;
    loja.removeListener(_mudou);
    loja.texto.removeListener(_mudou);
    _bt?.cancel();
    _mao.dispose();
    _cena?.dispose();
    for (final f in _folhas) {
      f.cena?.dispose();
    }
    _c.dispose();
    _sai?.dispose();
    composicao.dispose();
    _foco.dispose();
    _rolaRapidas.dispose();
    naMao.dispose();
    super.dispose();
  }

  /// Aberta e quieta: o que ficou embaixo não precisa ser pintado.
  bool _parada(_Folha f) => f.cena == null && !f.saindo;

  Widget _camada(_Camada c, {required bool nova}) {
    final cena = _cena, voa = cena != null && (cena.abre == nova);
    final tela = Stack(
      children: [
        Positioned.fill(
          child: Grade(chaveFlip: c.flip, dono: this, onde: c.onde, busca: c.busca, rola: c.rola, rolaRapidas: c == _c ? _rolaRapidas : null),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: CabecalhoNotas(
            loja: loja,
            onde: c.onde,
            busca: c.busca,
            campo: c.campo,
            foco: c.foco,
            rolado: c.rolado,
            miniKey: c.mini,
            miniSome: cena != null,
            desliza: cena?.abre ?? false,
            aparece: voa ? (cena, () => cena.cabeca) : null,
            aoVoltar: () => c.busca.isNotEmpty ? c.campo.clear() : vai(const Onde.casa()),
            aoOpcoes: opcoesDaPasta,
          ),
        ),
      ],
    );
    return Positioned.fill(
      key: c.chave,
      child: IgnorePointer(
        ignoring: cena != null,
        child: DentroDaCena(cena: cena, voa: voa, child: FundoDaCena(cena: voa ? null : cena, child: tela)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final aberta = _folhas.isNotEmpty;
    return Notas(
      loja: loja,
      apoio: widget.apoio,
      avisa: avisa,
      cobre: _poeCobre,
      child: Focus(
        focusNode: _foco,
        onKeyEvent: (_, e) {
          if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
          if (fecha()) return KeyEventResult.handled;
          if (_c.onde.t == Parte.casa) return KeyEventResult.ignored;
          vai(const Onde.casa());
          return KeyEventResult.handled;
        },
        child: LayoutBuilder(
          builder: (_, l) => Stack(
            key: _raiz,
            clipBehavior: Clip.hardEdge,
            children: [
              if (!loja.pronta)
                const SizedBox.shrink()
              else
                Positioned.fill(
                  child: Offstage(
                    offstage: _folhas.any(_parada),
                    child: ExcludeFocus(
                    excluding: aberta && _folhas.any((f) => !f.saindo),
                    child: TickerMode(
                      enabled: !aberta || _folhas.any((f) => f.cena != null || f.saindo),
                      child: Stack(
                        children: [
                          if (_sai != null && _cena!.abre) _camada(_sai!, nova: false),
                          if (_sai != null && !_cena!.abre) ...[_camada(_c, nova: true), _camada(_sai!, nova: false)] else _camada(_c, nova: true),
                          if (_cena != null) Positioned.fill(child: _cena!.livro(loja)),
                        ],
                      ),
                    ),
                  ),
                  ),
                ),
              for (final (i, f) in _folhas.indexed)
                Positioned.fill(
                  key: ValueKey(f),
                  child: Offstage(
                    offstage: _folhas.skip(i + 1).any(_parada),
                    child: IgnorePointer(
                    ignoring: f.saindo || i < _folhas.length - 1,
                    child: ValueListenableBuilder(
                      valueListenable: f.some,
                      builder: (_, v, w) => Opacity(opacity: v, child: w),
                      child: PaginaNaCena(
                        cena: f.cena,
                        tela: l.biggest,
                        fundo: _parada(f) ? const SizedBox.shrink() : const ColoredBox(color: Color(0xfff6f7f8)),
                        pagina: FolhaAberta(key: f.chave, id: f.id, dono: this, focaTitulo: f.focaTitulo, parada: f.cena == null && !f.saindo),
                      ),
                    ),
                  ),
                  ),
                ),
              if (_rapida != null)
                Positioned.fill(
                  child: FolhaRapida(
                    key: _rapidaKey,
                    id: _rapida!,
                    dono: this,
                    raiz: _raiz,
                    aoSair: (id) {
                      if (_rapida == id) setState(() => _rapida = null);
                    },
                  ),
                ),
              if (_cobre != null) Positioned.fill(child: _cobre!(context)),
              if (_dialogo != null) Positioned.fill(child: _dialogo!(context)),
              Positioned(left: 20, right: 20, bottom: 0, child: Aviso(key: _aviso)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Lombada extends CustomPainter {
  const _Lombada(this.cor);
  final Color cor;
  @override
  void paint(Canvas c, Size s) {
    final r = RRect.fromRectAndCorners(Offset.zero & s, topLeft: const Radius.circular(2), bottomLeft: const Radius.circular(2), topRight: const Radius.circular(4), bottomRight: const Radius.circular(4));
    c
      ..drawRRect(r, Paint()..color = cor)
      ..save()
      ..clipRRect(r)
      ..drawRect(Rect.fromLTWH(0, 0, s.width * .22, s.height), Paint()..color = const Color(0x4d000000))
      ..restore();
  }

  @override
  bool shouldRepaint(_Lombada o) => o.cor != cor;
}
