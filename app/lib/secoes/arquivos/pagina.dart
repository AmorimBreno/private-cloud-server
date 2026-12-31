import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../casca/casca.dart' show Aba;
import '../../comum/cores.dart';
import '../../comum/tipo.dart';
import '../../dados/arquivos.dart';
import '../../envios/conflito.dart';
import '../../envios/so_no_servidor.dart';
import '../../movimento/pecas/pecas.dart';
import 'area.dart';
import 'celula.dart';
import 'medidas.dart';
import 'menu.dart';
import 'nova_pasta.dart';
import 'propriedades.dart';
import 'quadro.dart';
import 'rodape.dart';
import 'secao.dart';
import 'visualizador.dart';

class PaginaDaAba extends StatefulWidget {
  const PaginaDaAba({super.key, required this.secao, required this.aba});
  final SecaoArquivos secao;
  final Aba aba;

  @override
  State<PaginaDaAba> createState() => TelaArquivos();
}

class TelaArquivos extends State<PaginaDaAba> with TickerProviderStateMixin {
  late final _q = widget.secao.quadroDe(widget.aba);
  late final _rolagem = ScrollController(initialScrollOffset: _q.rolagem, keepScrollOffset: false);
  late final _sai = AnimationController(vsync: this, duration: const Duration(milliseconds: 200));
  late final _entra = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: Entra.dura.round()),
    value: 1,
  );
  final _ms = ValueNotifier<double>(Entra.dura);
  final _foco = FocusNode(debugLabel: 'arquivos');
  final _area = GlobalKey<AreaArquivosState>();
  final _menu = GlobalKey<MenuContextoState>();
  final _zoom = GlobalKey();

  late int _chegadas;
  bool _espera = true, _volta = false, _saindoVolta = false, _semZoom = true;
  Offset? _centro;
  late Object _visto;

  SecaoArquivos get _s => widget.secao;
  LojaArquivos get _loja => _s.loja;

  @override
  void initState() {
    super.initState();
    _s.telas[widget.aba] = this;
    _s.casca.saida.addListener(_saida);
    _q
      ..addListener(_mudou)
      ..foca = _foco.requestFocus
      ..mostra = _mostra;
    _rolagem.addListener(_rolou);
    _entra.addListener(() => _ms.value = _entra.value * Entra.dura);
    _espera = !_q.lista.pronta;
    _chegadas = _q.chegadas;
    _visto = _olha();
  }

  @override
  void dispose() {
    if (_s.telas[widget.aba] == this) _s.telas.remove(widget.aba);
    _s.casca.saida.removeListener(_saida);
    _q.removeListener(_mudou);
    if (_q.mostra == _mostra) {
      _q
        ..mostra = null
        ..foca = null;
    }
    _rolagem.dispose();
    _sai.dispose();
    _entra.dispose();
    _ms.dispose();
    _foco.dispose();
    super.dispose();
  }

  // ---- o que muda a estrutura da página (o resto cada peça resolve sozinha)
  Object _olha() {
    final l = _q.lista;
    return (
      l,
      l.pronta,
      l.total,
      l.pastas,
      l.busca.trim().isEmpty,
      _q.grupos,
      (_loja.grade, _loja.propriedades, _q.chegadas),
    );
  }

  void _mudou() {
    if (!mounted) return;
    if (_q.chegadas != _chegadas) {
      _chegadas = _q.chegadas;
      _volta = _q.ultimaVolta;
      _espera = true;
      _semZoom = false;
      _sai.value = 0;
      if (_rolagem.hasClients) _rolagem.jumpTo(0);
    }
    if (_espera && _q.lista.pronta) {
      _espera = false;
      if (calmo(context)) {
        _entra.value = 1;
      } else {
        _ms.value = 0;
        unawaited(_entra.forward(from: 0));
      }
    }
    final n = _olha();
    if (n != _visto) setState(() => _visto = n);
  }

  // ---- a passagem de uma pasta para outra
  void _saida() {
    final s = _s.casca.saida.value;
    if (s == null) {
      _sai.value = 0;
      return;
    }
    if (_s.casca.aba != widget.aba || _s.casca.secao != _s) return;
    final c = _zoom.currentContext?.findRenderObject();
    _saindoVolta = s.volta;
    _centro = s.origem == null || c is! RenderBox ? null : c.globalToLocal(s.origem!);
    unawaited(_sai.forward(from: 0));
  }

  Matrix4? _transforma(Size s) {
    if (_sai.value > 0) {
      final v = curvaSaida.transform(_sai.value);
      return _saindoVolta
          ? matrizCss(sx: 1 - .1 * v, centro: Offset(s.width * .5, s.height * .34))
          : matrizCss(sx: 1 + .7 * v, centro: _centro ?? s.center(Offset.zero));
    }
    final v = _chega;
    if (v == 1 || _semZoom) return null;
    return matrizCss(sx: _volta ? 1.07 - .07 * v : .93 + .07 * v, centro: s.center(Offset.zero));
  }

  double get _chega => curvaPadrao.transform((_ms.value / 400).clamp(0.0, 1.0));

  double _opacidade() {
    if (_sai.value > 0) return 1 - Curves.easeIn.transform((_sai.value * 200 / 170).clamp(0.0, 1.0));
    if (_espera) return 0;
    return _volta && !_semZoom ? _chega : 1;
  }

  // ---- rolagem
  void _rolou() {
    _q.rolagem = _rolagem.offset;
    _pedeVista();
  }

  void _pedeVista() {
    final m = _q.medidas;
    if (m.total == 0) return;
    final y = _q.rolagem;
    final i = m.cruzam(Rect.fromLTWH(Medidas.esquerda, y - 250, m.largura, _q.alturaVista + 500));
    if (i.isEmpty) return;
    var de = -1, ate = 0;
    for (final x in i) {
      if (x >= m.total) break;
      if (de < 0) de = x;
      ate = x;
    }
    if (de >= 0) _q.lista.olha(de, ate);
  }

  void _mostra(Rect r) {
    if (!_rolagem.hasClients) return;
    final p = _rolagem.position, h = _q.alturaVista;
    final y = r.top - 12 < p.pixels
        ? r.top - 12
        : r.bottom + 12 > p.pixels + h
        ? r.bottom + 12 - h
        : p.pixels;
    // A lista pode ter crescido neste mesmo quadro.
    final max = _q.medidas.altura - h;
    final alvo = y.clamp(0.0, max < 0 ? 0.0 : max);
    if (alvo != p.pixels) p.jumpTo(alvo);
  }

  // ---- pedidos da seção
  Rect? caixaDe(int i) => _area.currentState?.caixaDe(i);

  void visualiza(ItemArquivo i, Rect? de) {
    final duas = widget.secao.conflitos;
    if (duas?.de(i.id) case final c?) return abreConflitos(context, duas!, um: c, volta: _foco);
    unawaited(_loja.usou(i));
    _abre(i, de ?? _ondeEsta(i));
  }

  /// Sem conexão, o que não está aqui oferece baixar; quando chega, abre.
  void _abre(ItemArquivo i, Rect? de) {
    final c = widget.secao.conexao;
    if (c != null && c.fora(i)) {
      return abreSoNoServidor(
        context,
        conexao: c,
        item: i,
        volta: _foco,
        aoChegar: (i) {
          if (mounted) _abre(i, null);
        },
      );
    }
    abreVisualizador(
      context,
      loja: _loja,
      item: i,
      lista: _q.lista,
      de: de,
      volta: _foco,
      fora: c?.fora,
      aoFora: (i) {
        if (mounted) _abre(i, null);
      },
    );
  }

  Rect? _ondeEsta(ItemArquivo i) {
    final k = _q.lista.indiceDe(i.id);
    return k < 0 ? null : caixaDe(k);
  }

  void novaPasta() => abreNovaPasta(
    context,
    volta: _foco,
    aoCriar: (nome, estilo) async {
      final p = await _loja.criaPasta(_q.pasta, nome, estilo: estilo);
      if (p != null) await _q.revela(p.id);
    },
  );

  void sobrevoa(Offset? em) => _q.alvo = em == null ? -1 : _area.currentState?.pastaEm(em) ?? -1;

  ItemArquivo? pastaEm(Offset em) => _q.em(_area.currentState?.pastaEm(em) ?? -1)?.$2;

  void menuNoCursor() {
    final c = _area.currentContext?.findRenderObject() as RenderBox?;
    final r = caixaDe(_q.selecao.cursor);
    if (r != null && c != null) _menu.currentState?.abre(c.globalToLocal(r.center), vazio: false);
  }

  // ---- montagem
  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _foco,
    autofocus: true,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: LayoutBuilder(builder: (context, c) => _lista(c.biggest))),
              Rodape(quadro: _q),
            ],
          ),
        ),
        ListenableBuilder(
          listenable: Listenable.merge([_q, _q.selecao]),
          builder: (context, _) {
            final um = _loja.propriedades ? _q.selecao.unico : null;
            return um == null || um.ehPasta
                ? const SizedBox.shrink()
                : SizedBox(width: 264, child: Propriedades(loja: _loja, item: um));
          },
        ),
      ],
    ),
  );

  Widget _lista(Size s) {
    final l = _q.lista, grupos = _q.grupos;
    final m = _q.medidas = Medidas(
      largura: s.width - Medidas.esquerda - Medidas.direita,
      grade: _loja.grade,
      total: l.total,
      pastas: l.pastas,
      grupos: [for (final g in grupos) g.linhas.length],
    );
    _q.alturaVista = s.height;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _pedeVista();
    });
    final vazio = l.pronta && m.quantos == 0;
    return MenuContexto(
      key: _menu,
      secao: _s,
      quadro: _q,
      child: AreaArquivos(
        key: _area,
        secao: _s,
        quadro: _q,
        rolagem: _rolagem,
        foco: _foco,
        menu: (onde, i) => _menu.currentState?.abre(onde, vazio: i < 0),
        child: ClipRect(
          child: Movido(
            key: _zoom,
            repinta: Listenable.merge([_sai, _ms]),
            transforma: _transforma,
            opacidade: _opacidade,
            child: CustomScrollView(
              controller: _rolagem,
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(Medidas.esquerda, Medidas.topo, Medidas.direita, 0),
                  sliver: m.total == 0
                      ? SliverToBoxAdapter(child: vazio || l.busca.isNotEmpty ? _nada(l) : null)
                      : SliverGrid(
                          key: ValueKey((l, m.grade)),
                          gridDelegate: DelegadoGrade(m),
                          delegate: SliverChildBuilderDelegate(
                            (context, i) => Entra(
                              ordem: i,
                              relogio: _ms,
                              child: Celula(secao: _s, quadro: _q, indice: i, grade: m.grade),
                            ),
                            childCount: m.total,
                            addAutomaticKeepAlives: false,
                          ),
                        ),
                ),
                if (grupos.isNotEmpty) ..._recentes(m, grupos),
                const SliverToBoxAdapter(child: SizedBox(height: 16)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _nada(ListaArquivos l) => !l.pronta
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Text(
            l.busca.trim().isEmpty ? 'Nada por aqui ainda.' : 'Nada encontrado com esse nome.',
            textAlign: TextAlign.center,
            style: figtree(14, cor: Cores.apagado),
          ),
        );

  Iterable<Widget> _recentes(Medidas m, List<GrupoRecente> grupos) sync* {
    var i = m.total;
    for (final (n, g) in grupos.indexed) {
      final primeiro = i;
      yield SliverPadding(
        padding: EdgeInsets.fromLTRB(Medidas.esquerda, n == 0 ? 18 : 14, Medidas.direita, 0),
        sliver: SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Entra(ordem: primeiro, relogio: _ms, child: _Titulo(g.nome)),
              const SizedBox(height: 6),
              for (final (k, x) in g.linhas.indexed)
                Padding(
                  padding: EdgeInsets.only(bottom: k == g.linhas.length - 1 ? 0 : 2),
                  child: SizedBox(
                    height: Medidas.recenteAlto,
                    child: Entra(
                      ordem: primeiro + k,
                      relogio: _ms,
                      child: LinhaRecente(
                        key: ValueKey(x.$1.id),
                        secao: _s,
                        quadro: _q,
                        indice: primeiro + k,
                        item: x.$1,
                        quando: x.$2,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
      i += g.linhas.length;
    }
  }
}

class _Titulo extends StatelessWidget {
  const _Titulo(this.texto);
  final String texto;
  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Container(
      height: 26,
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color.fromRGBO(22, 24, 29, .08))),
      ),
      child: Text(
        texto,
        style: figtree(14, peso: 700, cor: Cores.apagado, altura: 17 / 14),
      ),
    ),
  );
}
