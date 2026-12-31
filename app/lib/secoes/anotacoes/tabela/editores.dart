import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../comum/comum.dart';
import '../../../dados/anotacoes.dart';
import '../../calendario/tipos.dart' show coresNota, tiposParaCriar;
import '../cartoes.dart' show CampoLivre;
import '../icones_notas.dart';
import '../pecas.dart';
import 'escolhe_data.dart';
import 'valores.dart';

/// Para onde ir depois de editar.
enum Saida { fica, baixo, dir, esq }

/// Edita o valor de [c] na linha [n], ancorado em [de] (lugar na janela).
/// [fim] recebe nulo quando a pessoa foi para outro lugar.
void editaValor(BuildContext context, Rect de, Nota n, Coluna c, {String? tecla, Listenable? rola, required void Function(Saida? s) fim}) {
  final loja = Notas.de(context).loja, v = valorDe(n, c);
  void poe(Object? v) => loja.poe(n, c, v);
  switch (c.tipo) {
    case TipoColuna.criada:
      return;
    case TipoColuna.caixa:
      poe(v != true);
      return fim(Saida.fica);
    case TipoColuna.nota:
      final k = int.tryParse(tecla ?? '');
      if (k != null && k >= 1 && k <= 5) poe(k);
      return fim(Saida.fica);
    case TipoColuna.selecao || TipoColuna.multi || TipoColuna.status:
      var saiu = false;
      late Pop p;
      p = Pop.abre(context, de, aoFechar: () => saiu ? null : fim(null), (_, _) => EscolheOpcao(
        nota: n,
        coluna: c.id,
        tecla: tecla,
        aoSair: (s) {
          saiu = true;
          p.fecha();
          fim(s);
        },
      ));
    case TipoColuna.evento:
      abreMenu(context, de, aoFechar: () => fim(null), [
        if (!vazio(v)) ...[Item('Limpar', () => poe(null), icone: Icones.fechar), const Item.risco()],
        for (final t in tiposParaCriar) Item(t.nome, () => poe(t.chave), peca: Container(width: 12, height: 12, decoration: BoxDecoration(color: corNota(t.cor), shape: BoxShape.circle)), on: v == t.chave),
      ]);
    case TipoColuna.data:
      Pop.abre(context, de, aoFechar: () => fim(null), (_, p) => EscolheData(valor: v as String?, aoMudar: poe, aoFechar: () => p.fecha(devolve: true)));
    case TipoColuna.foto:
      late Pop p;
      p = Pop.abre(context, de, aoFechar: () => fim(null), (_, _) => CaixaNota(
        titulo: 'Foto',
        children: [
          EscolheFoto(atual: v as String?, aoEscolher: poe),
          if (v != null) BotaoNota('Tirar a foto', (_) {
            poe(null);
            p.fecha(devolve: true);
          }, lados: 14),
        ],
      ));
    case _:
      _escreve(context, de, n, c, tecla, rola, fim);
  }
}

void _escreve(BuildContext context, Rect de, Nota n, Coluna c, String? tecla, Listenable? rola, void Function(Saida? s) fim) {
  final notas = Notas.de(context), v = valorDe(n, c), t = c.tipo, camada = Overlay.of(context);
  final texto = TextEditingController(text: tecla ?? (t == TipoColuna.numero ? numeroTexto(v as num?, Formato.puro) : '${v ?? ''}'));
  texto.selection = tecla != null ? TextSelection.collapsed(offset: tecla.length) : TextSelection(baseOffset: 0, extentOffset: texto.text.length);
  late OverlayEntry e;
  late FocusNode foco;
  late VoidCallback perde;
  var foi = false;
  void sai(bool grava, Saida? s) {
    if (foi) return;
    foi = true;
    rola?.removeListener(perde);
    e.remove();
    if (grava) {
      final x = texto.text.replaceAll(RegExp(r'\n+'), t == TipoColuna.texto ? '\n' : ' ').trim();
      final Object? novo = t == TipoColuna.numero ? leNumero(x) : (x.isEmpty ? (t == TipoColuna.nome ? '' : null) : x);
      if (t == TipoColuna.numero && x.isNotEmpty && novo == null) {
        notas.avisa('“${x.length > 24 ? x.substring(0, 24) : x}” não é um número. O valor não mudou.');
      } else if (novo != (v ?? (t == TipoColuna.nome ? '' : null))) {
        notas.loja.poe(n, c, novo);
      }
    }
    fim(s);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      foco.dispose();
      texto.dispose();
    });
  }

  perde = () => sai(true, null);
  foco = FocusNode(
    onKeyEvent: (_, k) {
      if (k is KeyUpEvent || (texto.value.composing.isValid && !texto.value.composing.isCollapsed)) return KeyEventResult.ignored;
      final sh = HardwareKeyboard.instance.isShiftPressed;
      switch (k.logicalKey) {
        case LogicalKeyboardKey.escape:
          sai(false, Saida.fica);
        case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter when !(sh && t == TipoColuna.texto):
          sai(true, Saida.baixo);
        case LogicalKeyboardKey.tab:
          sai(true, sh ? Saida.esq : Saida.dir);
        case _:
          return KeyEventResult.ignored;
      }
      return KeyEventResult.handled;
    },
  );
  foco.addListener(() => foco.hasFocus ? null : sai(true, null));
  final larg = math.max(de.width, t == TipoColuna.texto ? 260.0 : 150.0);
  e = OverlayEntry(
    builder: (c2) {
      final o = camada.context.findRenderObject()! as RenderBox, r = de.shift(-o.localToGlobal(Offset.zero));
      return Positioned(
        left: math.max(8, math.min(r.left, o.size.width - larg - 8)),
        top: r.top,
        width: larg,
        child: TapRegion(
          onTapOutside: (_) => sai(true, null),
          child: Container(
            constraints: BoxConstraints(minHeight: r.height),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
            decoration: const BoxDecoration(
              color: Color(0xffffffff),
              borderRadius: BorderRadius.all(Radius.circular(12)),
              boxShadow: [BoxShadow(color: Color(0x2e141832), offset: Offset(0, 14), blurRadius: 34), BoxShadow(color: azulNota, spreadRadius: 2)],
            ),
            child: Semantics(
              label: c.nome,
              child: CampoLivre(
                controle: texto,
                foco: foco,
                estilo: figtree(15, altura: 1.5, peso: t == TipoColuna.nome ? 500 : 400),
                alinha: t == TipoColuna.numero ? TextAlign.right : TextAlign.start,
                numero: t == TipoColuna.numero,
                maiusculas: t == TipoColuna.nome || t == TipoColuna.texto ? TextCapitalization.sentences : TextCapitalization.none,
              ),
            ),
          ),
        ),
      );
    },
  );
  camada.insert(e);
  rola?.addListener(perde);
  WidgetsBinding.instance.addPostFrameCallback((_) => foi ? null : foco.requestFocus());
}

/// Buscar, criar, escolher e editar as opções de uma coluna.
class EscolheOpcao extends StatefulWidget {
  const EscolheOpcao({super.key, required this.nota, required this.coluna, this.tecla, required this.aoSair});
  final Nota nota;
  final String coluna;
  final String? tecla;
  final void Function(Saida? s) aoSair;
  @override
  State<EscolheOpcao> createState() => _EscolheOpcaoState();
}

class _EscolheOpcaoState extends State<EscolheOpcao> {
  late final _t = TextEditingController(text: widget.tecla)..selection = TextSelection.collapsed(offset: widget.tecla?.length ?? 0);
  late final _f = FocusNode(onKeyEvent: _tecla);
  late final loja = Notas.de(context).loja;
  Tabela get tab => loja.tabelaDe(widget.nota)!;
  Coluna get c => tab.coluna(widget.coluna)!;
  bool get multi => c.tipo == TipoColuna.multi;
  int _s = 0;
  Opcao? _edita;

  List<String> get atual => switch (valorDe(widget.nota, c)) {
    final List l => [for (final x in l) '$x'],
    null => const [],
    final x => ['$x'],
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _f.requestFocus() : null);
  }

  @override
  void dispose() {
    _t.dispose();
    _f.dispose();
    super.dispose();
  }

  List<Opcao> get _mostra {
    final x = _t.text.trim(), q = semAcento(x);
    return [
      for (final o in c.opcoes) if (semAcento(o.nome).contains(q)) o,
      if (x.isNotEmpty && !c.opcoes.any((o) => semAcento(o.nome) == q)) Opcao('', x, 'grafite'),
    ];
  }

  void _poe(Object? v) => setState(() => loja.poe(widget.nota, c, v is List && v.isEmpty ? null : v));

  void _pega(Opcao o) {
    if (o.id.isEmpty) o = loja.novaOpcao(tab, c.id, o.nome);
    if (!multi) {
      _poe(o.id);
      return widget.aoSair(Saida.fica);
    }
    final a = atual;
    _t.clear();
    _s = 0;
    _poe(a.contains(o.id) ? [for (final x in a) if (x != o.id) x] : [...a, o.id]);
    _f.requestFocus();
  }

  KeyEventResult _tecla(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final m = _mostra;
    switch (e.logicalKey) {
      case LogicalKeyboardKey.arrowDown when m.isNotEmpty:
        setState(() => _s = (_s + 1) % m.length);
      case LogicalKeyboardKey.arrowUp when m.isNotEmpty:
        setState(() => _s = (_s - 1 + m.length) % m.length);
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter:
        if (_s < m.length) _pega(m[_s]);
      case LogicalKeyboardKey.backspace when _t.text.isEmpty && atual.isNotEmpty:
        _poe(multi ? atual.sublist(0, atual.length - 1) : null);
      case LogicalKeyboardKey.tab:
        if (_t.text.trim().isNotEmpty && _s < m.length && !atual.contains(m[_s].id)) {
          final o = m[_s].id.isEmpty ? loja.novaOpcao(tab, c.id, m[_s].nome) : m[_s];
          loja.poe(widget.nota, c, multi ? [...atual, o.id] : o.id);
        }
        widget.aoSair(HardwareKeyboard.instance.isShiftPressed ? Saida.esq : Saida.dir);
      case _:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 288,
    child: Padding(padding: const EdgeInsets.all(8), child: _edita != null ? _editor(_edita!) : _lista()),
  );

  Widget _lista() {
    final m = _mostra, st = c.tipo == TipoColuna.status;
    if (_s >= m.length) _s = 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
          decoration: BoxDecoration(color: tinta(.05), borderRadius: BorderRadius.circular(12)),
          child: Wrap(
            spacing: 5,
            runSpacing: 5,
            children: [
              for (final id in atual)
                if (c.opcao(id) case final o?) Pilulinha(o.nome, corNota(o.cor), ponto: st, aoTirar: () => _poe(multi ? [for (final x in atual) if (x != id) x] : null)),
              SizedBox(width: atual.isEmpty ? 250 : 110, height: 26, child: Center(child: CampoTexto(rotulo: 'Buscar ou criar opção', dica: atual.isEmpty ? 'Buscar ou criar' : null, controller: _t, focusNode: _f, estilo: figtree(14.5), aoMudar: (_) => setState(() => _s = 0)))),
            ],
          ),
        ),
        if (m.isNotEmpty) const SizedBox(height: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 258),
          child: ListView.builder(
            shrinkWrap: true,
            itemExtent: 40,
            itemCount: m.length,
            itemBuilder: (_, i) {
              final o = m[i], on = i == _s, nova = o.id.isEmpty;
              return MouseRegion(
                onHover: (_) => _s == i ? null : setState(() => _s = i),
                child: DecoratedBox(
                  decoration: BoxDecoration(color: on ? tinta(.06) : null, borderRadius: BorderRadius.circular(11)),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          button: true,
                          selected: atual.contains(o.id),
                          label: nova ? 'Criar ${o.nome}' : o.nome,
                          excludeSemantics: true,
                          onTap: () => _pega(o),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _pega(o),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 9),
                              child: Row(
                                spacing: 7,
                                children: [
                                  if (nova) Text('Criar', style: figtree(14)),
                                  Flexible(child: Pilulinha(o.nome, corNota(o.cor), ponto: st)),
                                  if (!nova && atual.contains(o.id)) ...[const Spacer(), const Icone(Icones.certo, tamanho: 16, traco: 2.4)],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (!nova && on) Padding(padding: const EdgeInsets.only(right: 4), child: Redondo('Editar opção ${o.nome}', IconesNotas.mais3, (_) => setState(() => _edita = o), lado: 30, tamanho: 16)),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _editor(Opcao o) {
    void volta() {
      setState(() => _edita = null);
      _f.requestFocus();
    }

    return Padding(
      padding: const EdgeInsets.all(6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          BotaoNota('Opções', (_) => volta(), icone: Icones.esquerda, altura: 30, lados: 4, fundo: const Color(0x00ffffff)),
          _NomeOpcao(o, (t) => loja.mudaOpcao(tab, c.id, o.id, nome: t), volta),
          EscolheCor(
            cores: coresNota,
            atual: c.opcao(o.id)?.cor,
            aoEscolher: (k) => setState(() => loja.mudaOpcao(tab, c.id, o.id, cor: k)),
          ),
          BotaoNota('Apagar opção', (_) {
            final t = tab;
            loja.apagaOpcao(t, c.id, o.id);
            Notas.de(context).avisa('Opção “${o.nome}” apagada', () => loja.desfaz(t));
            volta();
          }, icone: IconesNotas.lixo, cor: Cores.perigoTexto, fundo: const Color(0x14b3261e), sobre: const Color(0x24b3261e)),
        ],
      ),
    );
  }
}

class _NomeOpcao extends StatefulWidget {
  const _NomeOpcao(this.o, this.muda, this.volta);
  final Opcao o;
  final ValueChanged<String> muda;
  final VoidCallback volta;
  @override
  State<_NomeOpcao> createState() => _NomeOpcaoState();
}

class _NomeOpcaoState extends State<_NomeOpcao> {
  late final _t = TextEditingController(text: widget.o.nome);
  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CampoNota(
    'Nome da opção',
    controle: _t,
    seleciona: true,
    aoMudar: (t) => t.trim().isEmpty ? null : widget.muda(t.trim()),
    aoEnviar: widget.volta,
    aoTecla: (e) {
      if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
      widget.volta();
      return KeyEventResult.handled;
    },
  );
}
