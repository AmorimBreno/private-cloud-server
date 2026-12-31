import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../comum/comum.dart';
import '../../../dados/anotacoes.dart';
import '../../../movimento/pecas/pecas.dart';
import '../icones_notas.dart';
import '../pecas.dart';
import 'blocos.dart';
import 'controlador.dart';
import 'editor.dart';
import 'rico.dart';

/// Uma linha do menu que se abre com "/".
class Comando {
  const Comando(this.nome, this.sub, this.icone, this.faz, [this.chaves = '']);
  final String nome, sub, chaves;
  final DadoIcone icone;
  final void Function(EditorNotasState e, Notas n) faz;
}

List<Comando> comandosDoEditor(Notas n) => [
  Comando('Texto', 'Parágrafo simples', IconesNotas.texto, (e, _) => e.ed.poeTipo(Tb.p, alterna: false), 'paragrafo'),
  Comando('Título', 'Seção grande', IconesNotas.h1, (e, _) => e.ed.poeTipo(Tb.h, alterna: false), 'h1'),
  Comando('Subtítulo', 'Seção média', IconesNotas.h2, (e, _) => e.ed.poeTipo(Tb.h, nivel: 2, alterna: false), 'h2'),
  Comando('Tarefas', 'Lista para marcar', IconesNotas.tarefas, (e, _) => e.ed.poeTipo(Tb.tarefa), 'todo checklist'),
  Comando('Lista', 'Com marcadores', IconesNotas.lista, (e, _) => e.ed.poeTipo(Tb.ul), 'marcadores'),
  Comando('Lista numerada', '1, 2, 3', IconesNotas.numeros, (e, _) => e.ed.poeTipo(Tb.ol), 'numeros'),
  Comando('Quadro branco', 'Desenhar dentro da nota', IconesNotas.quadro, (e, _) {
    final i = e.ed.insereAqui(Bloco.atomo(Tb.lousa, {'itens': const <Object?>[]})), id = e.ed.blocos[i].id;
    WidgetsBinding.instance.addPostFrameCallback((_) => WidgetsBinding.instance.addPostFrameCallback((_) => e.filas[id]?.abreAtomo()));
  }, 'whiteboard lousa desenho'),
  if (n.apoio.escolhePdf != null)
    Comando('PDF', 'Notas à mão do Samsung Notes', IconesNotas.folha, (e, n) async {
      final p = await n.apoio.escolhePdf!();
      if (p != null && e.mounted) e.passeia(() => e.ed.insereAqui(Bloco.atomo(Tb.pdf, {'nome': p.nome, 'paginas': p.paginas, 'prop': p.proporcoes})));
    }, 'samsung mao arquivo'),
  if (n.apoio.escolheImagem != null)
    Comando('Imagem', 'Foto ou desenho', IconesNotas.foto, (e, n) async {
      final r = await n.apoio.escolheImagem!();
      if (r != null && e.mounted) e.passeia(() => e.ed.insereAqui(Bloco.atomo(Tb.imagem, {'src': r})));
    }, 'foto'),
  Comando('Tabela de páginas', 'Cada linha é uma nota, com colunas suas', IconesNotas.tabela, (e, n) {
    final t = n.loja.novaTabela();
    n.loja
      ..novaColuna(t, TipoColuna.selecao, nome: 'Tipo')
      ..novaLinha(t)
      ..novaLinha(t);
    e.passeia(() => e.ed.insereAqui(Bloco.atomo(Tb.base, {'id': t.id})));
  }, 'database banco notion colunas planilha base'),
  Comando('Citação', 'Destacar uma frase', IconesNotas.citacao, (e, _) => e.ed.alternaCitacao(), 'frase'),
  Comando('Código', 'Bloco de código', IconesNotas.codigo, (e, _) => e.ed.poeTipo(Tb.codigo), 'code'),
  Comando('Tabela simples', 'Linhas e colunas de texto', IconesNotas.tabelaSimples, (e, _) => e.passeia(() => e.ed.insereAqui(Bloco(Tb.tabela, no: tabelaVazia(3, 3)))), 'table'),
  Comando('Divisória', 'Linha entre partes', IconesNotas.risco, (e, _) => e.passeia(() => e.ed.insereAqui(Bloco.atomo(Tb.risco))), 'linha separador'),
];

Mapa celulaVazia({bool cabeca = false}) => {'type': cabeca ? 'tableHeader' : 'tableCell', 'attrs': {'colspan': 1, 'rowspan': 1, 'colwidth': null}, 'content': [{'type': 'paragraph'}]};
Mapa tabelaVazia(int l, int c) => {
  'type': 'table',
  'content': [
    for (var i = 0; i < l; i++) {'type': 'tableRow', 'content': [for (var k = 0; k < c; k++) celulaVazia(cabeca: i == 0)]},
  ],
};

/// O menu do "/", a barra de formatar e o bloco que está sendo levado: tudo o
/// que flutua por cima do texto.
class BarrasDoEditor extends ChangeNotifier {
  BarrasDoEditor(this.e);
  final EditorNotasState e;
  final camada = OverlayPortalController(debugLabel: 'barras do editor');
  Editor get _ed => e.ed;

  // ---- "/"
  List<Comando> achados = const [];
  int escolhido = 0;
  (int, int)? _barra, _negada;
  Rect _ancora = Rect.zero;
  final _rola = ScrollController();
  bool get menu => _barra != null && achados.isNotEmpty;

  // ---- formatar
  bool formata = false;
  Rect _de = Rect.zero;

  // ---- levar
  ui.Image? _foto;
  Size _tam = Size.zero;
  Offset _onde = Offset.zero;
  Rect? _risca;
  bool _ouve = false;

  void confere({bool editou = false}) {
    final b = _ed.atual, foco = e.focado;
    // Uma "/" no começo ou depois de um espaço, com o que se escreveu nela.
    (int, int)? q;
    if (foco && b != null && b.temTexto && b.t != Tb.codigo && _ed.vazia) {
      final t = b.r.t.substring(0, _ed.ponta!.o), i = t.lastIndexOf('/');
      if (i >= 0 && (i == 0 || t[i - 1] == ' ' || t[i - 1] == '\n') && !t.startsWith(' ', i + 1)) q = (b.id, i);
    }
    if (q != _negada) _negada = null;
    if (q == null || q == _negada || (_barra != q && !editou)) {
      _barra = null;
    } else {
      final busca = semAcento(b!.r.t.substring(q.$2 + 1, _ed.ponta!.o));
      final novos = [for (final c in comandosDoEditor(Notas.de(e.context))) if (semAcento('${c.nome} ${c.chaves}').contains(busca)) c];
      if (_barra != q || novos.length != achados.length) escolhido = 0;
      _barra = q;
      achados = novos;
    }
    formata = foco && !_ed.vazia && _ed.ponta != null && _ed.tocados.any((i) => _ed.blocos[i].t != Tb.codigo && _ed.blocos[i].temTexto && _ed.faixaEm(i)!.$1 < _ed.faixaEm(i)!.$2);
    _mostra();
  }

  void _mostra() {
    if ((menu || formata || _foto != null || _risca != null) && !camada.isShowing) camada.show();
    if (!_ouve) {
      _ouve = true;
      e.widget.rola.addListener(_mede);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _mede());
    notifyListeners();
  }

  void _mede() {
    if (!e.mounted || !(menu || formata)) return;
    final a = _ancora, d = _de;
    if (_barra case final q? when menu) _ancora = e.cursorNaJanela(Pos(_ed.ponta!.b, q.$2)) ?? _ancora;
    if (formata && _ed.ponta != null) {
      final x = e.cursorNaJanela(_ed.ini), y = e.cursorNaJanela(_ed.fim);
      final p = x ?? y;
      if (p != null) _de = Rect.fromLTRB(p.left, p.top, x != null && y != null && x.top == y.top ? y.left : p.left + 120, (y ?? p).bottom);
    }
    if (a != _ancora || d != _de) notifyListeners();
  }

  /// As teclas que são do menu enquanto ele está aberto.
  bool tecla(LogicalKeyboardKey k) {
    if (!menu) return false;
    switch (k) {
      case LogicalKeyboardKey.escape:
        _negada = _barra;
        _barra = null;
        _mostra();
      case LogicalKeyboardKey.arrowDown:
        aponta((escolhido + 1) % achados.length, rola: true);
      case LogicalKeyboardKey.arrowUp:
        aponta((escolhido - 1 + achados.length) % achados.length, rola: true);
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.tab || LogicalKeyboardKey.numpadEnter:
        usa(achados[escolhido]);
      default:
        return false;
    }
    return true;
  }

  void aponta(int i, {bool rola = false}) {
    escolhido = i;
    if (rola && _rola.hasClients) {
      final y = 6 + i * 50.0, p = _rola.position;
      if (y < p.pixels) _rola.jumpTo(math.max(0, y - 6));
      if (y + 50 > p.pixels + p.viewportDimension) _rola.jumpTo(math.min(p.maxScrollExtent, y + 56 - p.viewportDimension));
    }
    notifyListeners();
  }

  void usa(Comando c) {
    final (_, i) = _barra!;
    final p = _ed.ponta!;
    _ed.seleciona(Pos(p.b, i), p);
    _ed.apagaSelecao();
    _barra = null;
    c.faz(e, Notas.de(e.context));
    _mostra();
  }

  void leva(ui.Image? foto, Size tam, Offset de) {
    _foto = foto;
    _tam = tam;
    _onde = de;
    _mostra();
  }

  void mira(Offset de, Rect risca) {
    _onde = de;
    _risca = risca;
    _mostra();
  }

  void larga() {
    _foto?.dispose();
    _foto = null;
    _risca = null;
    _mostra();
  }

  @override
  void dispose() {
    _foto?.dispose();
    _rola.dispose();
    if (_ouve) e.widget.rola.removeListener(_mede);
    super.dispose();
  }

  Widget constroi(BuildContext context) => ListenableBuilder(
    listenable: this,
    builder: (c, _) {
      final o = Overlay.of(c).context.findRenderObject() as RenderBox?;
      final d = o == null || !o.hasSize ? Offset.zero : -o.localToGlobal(Offset.zero);
      return TapRegion(
        groupId: e,
        child: Stack(
          children: [
            if (_risca case final r?)
              Positioned.fromRect(
                rect: r.shift(d),
                child: const IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(color: azulNota, borderRadius: BorderRadius.all(Radius.circular(2))))),
              ),
            if (_foto != null)
              Positioned(
                left: _onde.dx + d.dx,
                top: _onde.dy + d.dy,
                child: IgnorePointer(child: Opacity(opacity: .6, child: RawImage(image: _foto, width: _tam.width, height: _tam.height, fit: BoxFit.fill))),
              ),
            Positioned.fill(
              child: Aparece(
                ve: menu,
                lado: (a, s) => _perto(_ancora.shift(d), a, s),
                child: () => _Menu(this, achados, escolhido, _rola),
              ),
            ),
            Positioned.fill(
              child: Aparece(
                ve: formata && !menu,
                lado: (a, s) {
                  final r = _de.shift(d), y = r.top - s.height - 10;
                  return Offset(math.max(12, math.min(a.width - s.width - 12, r.center.dx - s.width / 2)), y < 12 ? r.bottom + 10 : y);
                },
                child: () => ExcludeFocus(child: _Formatar(e)),
              ),
            ),
          ],
        ),
      );
    },
  );

  static Offset _perto(Rect r, Size a, Size s) {
    final cabe = r.bottom + 8 + 356 < a.height - 12 || r.top < 380;
    return Offset(math.max(12, math.min(a.width - s.width - 12, r.left)), cabe ? r.bottom + 8 : r.top - 8 - s.height);
  }
}

/// Uma caixa que entra subindo um pouco e some no lugar.
class Aparece extends StatefulWidget {
  const Aparece({super.key, required this.ve, required this.lado, required this.child});
  final bool ve;
  final Offset Function(Size area, Size tamanho) lado;
  final Widget Function() child;
  @override
  State<Aparece> createState() => _ApareceState();
}

class _ApareceState extends State<Aparece> with SingleTickerProviderStateMixin {
  late final _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 150), reverseDuration: const Duration(milliseconds: 130))
    ..addStatusListener((s) {
      if (s == AnimationStatus.dismissed && mounted) setState(() => _ult = null);
    });
  Widget? _ult;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _vai();
  }

  @override
  void didUpdateWidget(Aparece old) {
    super.didUpdateWidget(old);
    _vai();
  }

  void _vai() {
    if (widget.ve) {
      _ult = widget.child();
      calmo(context) ? _a.value = 1 : _a.forward();
    } else if (_ult != null) {
      calmo(context) ? _ult = null : _a.reverse();
      if (calmo(context)) _a.value = 0;
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _ult == null
      ? const SizedBox.shrink()
      : CustomSingleChildLayout(
          delegate: _Lugar(widget.lado),
          child: IgnorePointer(
            ignoring: !widget.ve,
            child: Movido(repinta: _a, opacidade: () => curvaPadrao.transform(_a.value), transforma: (_) => widget.ve ? Matrix4.translationValues(0, 6 * (1 - curvaPadrao.transform(_a.value)), 0) : null, child: _ult),
          ),
        );
}

class _Lugar extends SingleChildLayoutDelegate {
  const _Lugar(this.f);
  final Offset Function(Size, Size) f;
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => c.loosen();
  @override
  Offset getPositionForChild(Size s, Size f) => this.f(s, f);
  @override
  bool shouldRelayout(_Lugar o) => true;
}

class _Menu extends StatelessWidget {
  const _Menu(this.b, this.l, this.on, this.rola);
  final BarrasDoEditor b;
  final List<Comando> l;
  final int on;
  final ScrollController rola;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Blocos',
    container: true,
    explicitChildNodes: true,
    child: Container(
      width: 300,
      constraints: const BoxConstraints(maxHeight: 356),
      decoration: const BoxDecoration(
        color: Color(0xffffffff),
        borderRadius: BorderRadius.all(Radius.circular(18)),
        boxShadow: [BoxShadow(color: Color(0x0f161828), spreadRadius: 1), BoxShadow(color: Color(0x38141832), offset: Offset(0, 18), blurRadius: 43), BoxShadow(color: Color(0x14141832), offset: Offset(0, 3), blurRadius: 7)],
      ),
      child: ListView.builder(
        controller: rola,
        shrinkWrap: true,
        padding: const EdgeInsets.all(6),
        itemExtent: 50,
        itemCount: l.length,
        itemBuilder: (_, i) => MouseRegion(
          cursor: SystemMouseCursors.click,
          onHover: (_) => b.escolhido == i ? null : b.aponta(i),
          child: Semantics(
            button: true,
            selected: i == on,
            label: l[i].nome,
            excludeSemantics: true,
            onTap: () => b.usa(l[i]),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => b.usa(l[i]),
              child: Container(
                padding: const EdgeInsets.fromLTRB(6, 6, 10, 6),
                decoration: BoxDecoration(color: i == on ? tinta(.07) : null, borderRadius: BorderRadius.circular(13)),
                child: Row(
                  children: [
                    Container(width: 38, height: 38, decoration: BoxDecoration(color: i == on ? const Color(0xffffffff) : const Color(0xfff1f2f6), borderRadius: BorderRadius.circular(11)), child: Center(child: Icone(l[i].icone, tamanho: 20))),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l[i].nome, softWrap: false, style: figtree(14.5, peso: 500, altura: 1.25)),
                          Text(l[i].sub, softWrap: false, overflow: TextOverflow.ellipsis, style: figtree(12.5, cor: Cores.apagado)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Formatar extends StatelessWidget {
  const _Formatar(this.e);
  final EditorNotasState e;

  @override
  Widget build(BuildContext context) {
    final ed = e.ed;
    Widget letra(String t, bool on, {double fs = 16, FontStyle? estilo, bool risca = false, double peso = 700}) =>
        Text(t, style: figtree(fs, peso: peso, cor: on ? Cores.tinta : const Color(0xffffffff)).copyWith(fontStyle: estilo, decoration: risca ? TextDecoration.lineThrough : null));
    Widget b(String nome, bool on, VoidCallback f, Widget Function(bool on) peca) => Clicavel(
      rotulo: nome,
      raio: 10,
      escala: 1,
      ligado: on,
      aoTocar: f,
      construtor: (_, c) => CustomPaint(
        painter: FundoToque(c, cor: on ? const Color(0xffffffff) : const Color(0x00ffffff), sobre: on ? const Color(0xffffffff) : const Color(0x24ffffff), raio: 10),
        child: SizedBox.square(dimension: 34, child: Center(child: peca(on))),
      ),
    );
    Widget icone(DadoIcone i, bool on) => Icone(i, tamanho: 18, cor: on ? Cores.tinta : const Color(0xffffffff));
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Formatação',
      child: Container(
        padding: const EdgeInsets.all(5),
        decoration: const BoxDecoration(color: Cores.tinta, borderRadius: BorderRadius.all(Radius.circular(14)), boxShadow: [BoxShadow(color: Color(0x52141832), offset: Offset(0, 12), blurRadius: 30)]),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 1,
          children: [
            b('Negrito', ed.ativa(Rico.negrito), () => ed.alterna(Rico.negrito), (on) => letra('B', on)),
            b('Itálico', ed.ativa(Rico.italico), () => ed.alterna(Rico.italico), (on) => letra('I', on, estilo: FontStyle.italic, peso: 400)),
            b('Riscado', ed.ativa(Rico.riscado), () => ed.alterna(Rico.riscado), (on) => letra('S', on, risca: true, peso: 400)),
            b('Marca texto', ed.ativa(Rico.marca), () => ed.alterna(Rico.marca), (on) => icone(IconesNotas.marca, on)),
            b('Código', ed.ativa(Rico.codigo), () => ed.alterna(Rico.codigo), (on) => icone(IconesNotas.codigo, on)),
            Container(width: 1, height: 20, margin: const EdgeInsets.symmetric(horizontal: 5), color: const Color(0x38ffffff)),
            b('Título', ed.ehTipo(Tb.h, 1), () => ed.poeTipo(Tb.h), (on) => letra('T', on)),
            b('Subtítulo', ed.ehTipo(Tb.h, 2), () => ed.poeTipo(Tb.h, nivel: 2), (on) => letra('T', on, fs: 13)),
            b('Citação', ed.ehCitacao, ed.alternaCitacao, (on) => icone(IconesNotas.citacao, on)),
          ],
        ),
      ),
    );
  }
}
