import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../comum/comum.dart';
import '../../dados/anotacoes.dart';
import '../../movimento/pecas/pecas.dart';
import '../calendario/tipos.dart' show coresNota;
import 'caderno.dart';
import 'pecas.dart';

/// Nome e cor de uma divisória, nova ou que já existe.
class CaixaDivisoria extends StatefulWidget {
  const CaixaDivisoria({super.key, this.ja, required this.cor, required this.aoSalvar});
  final Pasta? ja;
  final String cor;
  final void Function(String nome, String cor) aoSalvar;
  @override
  State<CaixaDivisoria> createState() => _CaixaDivisoriaState();
}

class _CaixaDivisoriaState extends State<CaixaDivisoria> {
  late final _nome = TextEditingController(text: widget.ja?.nome);
  late String _cor = widget.ja?.cor ?? widget.cor;

  void _salva() {
    final n = _nome.text.trim();
    if (n.isNotEmpty) widget.aoSalvar(n, _cor);
  }

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CaixaNota(
    titulo: widget.ja == null ? 'Nova divisória' : 'Divisória',
    children: [
      CampoNota('Nome da divisória', dica: 'Nome', controle: _nome, maximo: 40, aoEnviar: _salva),
      EscolheCor(cores: coresNota, atual: _cor, aoEscolher: (c) => setState(() => _cor = c)),
      Row(children: [Expanded(child: BotaoNota(widget.ja == null ? 'Criar divisória' : 'Salvar', (_) => _salva(), escuro: true))]),
    ],
  );
}

/// Escolher a capa da nota.
class CaixaCapa extends StatelessWidget {
  const CaixaCapa({super.key, required this.nota, required this.loja, required this.aoTirar});
  final Nota nota;
  final LojaAnotacoes loja;
  final VoidCallback aoTirar;
  @override
  Widget build(BuildContext context) => CaixaNota(
    titulo: 'Capa da nota',
    children: [
      EscolheFoto(atual: nota.capa, aoEscolher: (f) => loja.muda(nota.id, {'capa': f})),
      if (nota.capa != null) BotaoNota('Tirar a capa e mostrar a prévia', (_) => aoTirar(), lados: 14),
    ],
  );
}

typedef DadosDoCaderno = ({String nome, FormaPasta forma, String cor, String? capa, bool etiqueta});

/// Criar ou editar um caderno, com ele à vista enquanto muda.
class FichaCaderno extends StatefulWidget {
  const FichaCaderno({super.key, this.ja, required this.aoSalvar, required this.aoFechar});
  final Pasta? ja;
  final void Function(DadosDoCaderno) aoSalvar;
  final VoidCallback aoFechar;
  @override
  State<FichaCaderno> createState() => _FichaCadernoState();
}

class _FichaCadernoState extends State<FichaCaderno> with TickerProviderStateMixin {
  late final _nome = TextEditingController(text: widget.ja?.nome)..addListener(() => setState(() {}));
  late FormaPasta _forma = widget.ja?.forma ?? FormaPasta.caderno;
  late String _cor = widget.ja?.cor ?? 'azul';
  late String? _capa = widget.ja?.capa;
  late bool _etiqueta = widget.ja?.etiqueta ?? true;
  late final _gira = AnimationController(vsync: this, duration: const Duration(milliseconds: 420), value: 1);
  late final _vem = AnimationController(vsync: this, duration: const Duration(milliseconds: 200), reverseDuration: const Duration(milliseconds: 170));
  final _escopo = FocusScopeNode();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_vem.value == 0 && !_vem.isAnimating) calmo(context) ? _vem.value = 1 : _vem.forward();
  }

  void _muda(VoidCallback f) {
    setState(f);
    if (!calmo(context)) _gira.forward(from: 0);
  }

  Future<void> _fecha() async {
    if (!calmo(context)) await _vem.reverse().orCancel.catchError((_) {});
    if (mounted) widget.aoFechar();
  }

  void _salva() {
    final n = _nome.text.trim();
    if (n.isEmpty) return;
    widget.aoSalvar((nome: n, forma: _forma, cor: _cor, capa: _capa, etiqueta: _etiqueta));
    _fecha();
  }

  @override
  void dispose() {
    _nome.dispose();
    _gira.dispose();
    _vem.dispose();
    _escopo.dispose();
    super.dispose();
  }

  Widget _amostra(double w) => AnimatedBuilder(
    animation: _gira,
    builder: (_, f) {
      final k = 1 - const Cubic(.25, 1.2, .4, 1).transform(_gira.value);
      return k == 0 ? f! : Transform(transform: Caderno.giro(-26 * k, 900, Offset(w / 2, w / 1.52)), alignment: null, child: Transform.scale(scale: 1 - .04 * k, child: f));
    },
    child: Caderno(w: w, nome: _nome.text, forma: _forma, cor: _cor, capa: _capa, etiqueta: _etiqueta, abas: _forma == FormaPasta.fichario ? const ['coral', 'azul', 'verde'] : const []),
  );

  @override
  Widget build(BuildContext context) {
    final titulo = widget.ja == null ? 'Novo caderno' : 'Editar caderno';
    Widget h3(String t) => Padding(padding: const EdgeInsets.only(top: 16, bottom: 9), child: Text(t, style: figtree(13.5, peso: 600, cor: Cores.apagado)));
    final campos = Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Transform.translate(
            offset: const Offset(8, 0),
            child: Row(
              children: [
                Transform.translate(offset: const Offset(-8, 0), child: Text(titulo, style: figtree(20, peso: 800, espaco: -.01))),
                const Spacer(),
                Redondo('Fechar', Icones.fechar, (_) => _fecha(), traco: 2),
              ],
            ),
          ),
          const SizedBox(height: 12),
          CampoNota('Nome do caderno', dica: 'Nome do caderno', controle: _nome, maximo: 40, aoEnviar: _salva),
          const SizedBox(height: 12),
          Row(
            spacing: 8,
            children: [
              for (final (f, t, s) in const [(FormaPasta.caderno, 'Caderno', 'Só notas'), (FormaPasta.espiral, 'Espiral', 'Só notas'), (FormaPasta.fichario, 'Fichário', 'Com divisórias')])
                Expanded(
                  child: Clicavel(
                    rotulo: t,
                    raio: 15,
                    escala: 1,
                    escolhido: _forma == f,
                    aoTocar: () => _muda(() => _forma = f),
                    construtor: (_, c) => CustomPaint(
                      painter: FundoToque(c, cor: _forma == f ? const Color(0xffffffff) : tinta(.045), sobre: _forma == f ? const Color(0xffffffff) : tinta(.08), raio: 15, anel: _forma == f ? (2, Cores.tinta) : null),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(4, 12, 4, 10),
                        child: Column(
                          children: [
                            Caderno(w: 36, nome: '', etiqueta: false, forma: f, cor: 'azul', pequeno: true, abas: f == FormaPasta.fichario ? const ['coral', 'azul', 'verde'] : const []),
                            const SizedBox(height: 9),
                            Text(t, style: figtree(14, peso: 700, altura: 1.2)),
                            Text(s, style: figtree(12, altura: 1.2, cor: Cores.apagado)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          h3('Cor'),
          EscolheCor(cores: coresNota, atual: _capa == null ? _cor : null, aoEscolher: (c) => _muda(() {
            _cor = c;
            _capa = null;
          })),
          if (EscolheFoto.tem(context)) ...[
            h3('Foto na capa'),
            EscolheFoto(key: ValueKey(_capa == null), atual: _capa, colunas: 6, altura: 128, aoEscolher: (f) => _muda(() {
              _capa = f;
              _etiqueta = false;
            })),
          ],
          const SizedBox(height: 16),
          LinhaInterruptor('Etiqueta com o nome', _etiqueta, (v) => setState(() => _etiqueta = v)),
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerRight, child: BotaoNota(widget.ja == null ? 'Criar caderno' : 'Salvar', (_) => _salva(), escuro: true, altura: 42, lados: 22, tamanho: 15)),
        ],
      ),
    );
    return FocusScope(
      node: _escopo,
      onKeyEvent: (_, e) {
        if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
        _fecha();
        return KeyEventResult.handled;
      },
      child: Movido(
        repinta: _vem,
        opacidade: () => _vem.value,
        child: Stack(
          children: [
            Positioned.fill(child: GestureDetector(behavior: HitTestBehavior.opaque, excludeFromSemantics: true, onTap: _fecha, child: const ColoredBox(color: Color(0x4d181b2c)))),
            Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Semantics(
                  scopesRoute: true,
                  namesRoute: true,
                  explicitChildNodes: true,
                  label: titulo,
                  child: Container(
                    width: 760,
                    clipBehavior: Clip.antiAlias,
                    decoration: const BoxDecoration(color: Color(0xffffffff), borderRadius: BorderRadius.all(Radius.circular(28)), boxShadow: [BoxShadow(color: Color(0x57141832), offset: Offset(0, 30), blurRadius: 80)]),
                    child: SingleChildScrollView(
                      child: DecoratedBox(
                        decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xffeceef3), Color(0xffeceef3), Color(0xffffffff), Color(0xffffffff)], stops: [0, 82 / 182, 82 / 182, 1])),
                        child: Row(
                          children: [
                            Expanded(flex: 82, child: Center(child: _amostra(218))),
                            Expanded(flex: 100, child: campos),
                          ],
                        ),
                      ),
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
}

/// Um texto com o interruptor do lado; a linha toda liga e desliga.
class LinhaInterruptor extends StatelessWidget {
  const LinhaInterruptor(this.texto, this.ligado, this.aoMudar, {super.key, this.icone, this.direita = false});
  final String texto;
  final bool ligado, direita;
  final ValueChanged<bool>? aoMudar;
  final DadoIcone? icone;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: direita ? 38 : 26,
    child: Row(
      spacing: 11,
      children: [
        if (!direita) Interruptor(rotulo: texto, ligado: ligado, aoMudar: aoMudar),
        if (icone != null) Icone(icone!, tamanho: 17, cor: cinzaNota),
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: aoMudar == null ? null : () => aoMudar!(!ligado),
            child: ExcludeSemantics(child: Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis, style: figtree(direita ? 14.5 : 15, peso: 500))),
          ),
        ),
        if (direita) Interruptor(rotulo: texto, ligado: ligado, aoMudar: aoMudar),
      ],
    ),
  );
}
