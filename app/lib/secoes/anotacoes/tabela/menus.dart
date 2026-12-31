import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../comum/comum.dart';
import '../../../dados/anotacoes.dart';
import '../../calendario/tipos.dart' show tiposParaCriar;
import '../caixas.dart' show LinhaInterruptor;
import '../icones_notas.dart';
import '../pecas.dart';
import 'escolhe_data.dart';
import 'valores.dart';

void _logo(VoidCallback f) => WidgetsBinding.instance.addPostFrameCallback((_) => f());

void escolheTipo(BuildContext c, Rect de, TipoColuna? atual, ValueChanged<TipoColuna> pega) =>
    abreMenu(c, de, [for (final t in TipoColuna.escolhas) Item(t.rotulo, () => pega(t), icone: IconesNotas.tipo(t), on: t == atual ? true : null)]);

/// Cria uma coluna: escolhe o tipo e já abre o nome dela.
void criaColuna(BuildContext c, Rect de, Tabela t, {Rect? Function(String id)? onde}) => escolheTipo(c, de, null, (tipo) {
  final nova = Notas.de(c).loja.novaColuna(t, tipo);
  _logo(() => _logo(() => c.mounted ? menuColuna(c, onde?.call(nova.id) ?? de, t, nova.id, nova: true) : null));
});

/// Nome, tipo, formato e o resto de uma coluna.
void menuColuna(BuildContext c, Rect de, Tabela t, String id, {bool nova = false}) {
  late Pop p;
  final chave = GlobalKey<_MenuColunaState>();
  p = Pop.abre(c, de, aoFechar: () => chave.currentState?.grava(), (_, _) => _MenuColuna(key: chave, de: de, t: t, id: id, nova: nova, fora: c, fecha: () => p.fecha(devolve: true)));
}

class _MenuColuna extends StatefulWidget {
  const _MenuColuna({super.key, required this.de, required this.t, required this.id, required this.nova, required this.fora, required this.fecha});
  final Rect de;
  final Tabela t;
  final String id;
  final bool nova;
  final BuildContext fora;
  final VoidCallback fecha;
  @override
  State<_MenuColuna> createState() => _MenuColunaState();
}

class _MenuColunaState extends State<_MenuColuna> {
  Tabela get t => widget.t;
  late Coluna c = t.coluna(widget.id)!;
  late final _nome = TextEditingController(text: widget.nova ? '' : c.nome);
  late LojaAnotacoes loja;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    loja = Notas.de(context).loja;
  }

  void grava() {
    final s = _nome.text.trim();
    if (s.isNotEmpty && t.coluna(c.id) != null && s != t.coluna(c.id)!.nome) loja.mudaColuna(t, c.id, (x) => x.copia(nome: s));
  }

  void _faz(VoidCallback f) {
    grava();
    widget.fecha();
    _logo(f);
  }

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  Widget _linha(String t, DadoIcone i, VoidCallback f, {String? direita, bool mal = false}) => LinhaMenu(Item(t, null, icone: i, mal: mal), f, direita: direita);
  Widget _risco() => Container(height: 1, margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 10), color: tinta(.08));

  @override
  Widget build(BuildContext context) {
    final nm = c.tipo == TipoColuna.nome, k = t.colunas.indexWhere((x) => x.id == c.id), fora = widget.fora, avisa = Notas.de(context).avisa;
    void nova(int i) => _faz(() => loja.novaColuna(t, TipoColuna.texto, onde: i));
    return SizedBox(
      width: 290,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CampoNota('Nome da coluna', controle: _nome, dica: c.nome, seleciona: true, aoEnviar: () {
              grava();
              widget.fecha();
            }),
            const SizedBox(height: 8),
            if (!nm)
              _linha('Tipo', IconesNotas.tipo(c.tipo), direita: c.tipo.rotulo, () => _faz(() => escolheTipo(fora, widget.de, c.tipo, (x) {
                if (x == c.tipo) return;
                // O nome que veio do tipo antigo acompanha o novo.
                final padrao = t.coluna(c.id)!.nome == c.tipo.rotulo;
                loja.trocaTipo(t, c.id, x);
                if (padrao) loja.mudaColuna(t, c.id, (y) => y.copia(nome: x.rotulo), guarda: false);
              }))),
            if (c.tipo == TipoColuna.numero)
              _linha('Formato', IconesNotas.formato, direita: (c.formato ?? Formato.num).rotulo, () => _faz(() => abreMenu(fora, widget.de, [
                for (final f in Formato.values)
                  Item(f.rotulo, () => loja.mudaColuna(t, c.id, (x) => x.copia(formato: f)), on: (c.formato ?? Formato.num) == f ? true : null, peca: SizedBox(width: 74, child: Text(numeroTexto(1250, f), style: figtree(13.5, peso: 500, cor: cinzaNota)))),
              ]))),
            if (!widget.nova) ...[
              if (!nm || c.tipo == TipoColuna.numero) _risco(),
              _linha('Ordenar do menor para o maior', IconesNotas.sobe, () => _faz(() => loja.mudaTabela(t, (t) => t.ordem = Ordem(c.id, true)))),
              _linha('Ordenar do maior para o menor', IconesNotas.desce, () => _faz(() => loja.mudaTabela(t, (t) => t.ordem = Ordem(c.id, false)))),
              if (c.tipo != TipoColuna.foto && c.tipo != TipoColuna.criada) _linha('Filtrar', IconesNotas.filtrar, () => _faz(() => novoFiltro(fora, widget.de, t, c))),
              _risco(),
              if (!nm) _linha('Nova coluna antes', Icones.mais, () => nova(k)),
              _linha('Nova coluna depois', Icones.mais, () => nova(k + 1)),
            ],
            if (!nm) ...[
              _risco(),
              if (!widget.nova) _linha('Esconder', IconesNotas.esconde, () => _faz(() => loja.mudaColuna(t, c.id, (x) => x.copia(some: true)))),
              _linha('Apagar coluna', IconesNotas.lixo, mal: true, () => _faz(() {
                final n = t.coluna(c.id)!.nome;
                loja.apagaColuna(t, c.id);
                avisa('Coluna “$n” apagada', () => loja.desfaz(t));
              })),
            ],
          ],
        ),
      ),
    );
  }
}

/// Acrescenta um filtro e já abre o que falta dizer nele.
void novoFiltro(BuildContext c, Rect de, Tabela t, Coluna col) {
  final f = Filtro(col.id, operacoes(col.tipo).first.$1);
  Notas.de(c).loja.mudaTabela(t, (t) => t.filtros = [...t.filtros, f]);
  _logo(() => c.mounted ? editaFiltro(c, de, t, t.filtros.length - 1) : null);
}

void editaFiltro(BuildContext c, Rect de, Tabela t, int i) {
  t.novas.clear();
  Pop.abre(c, de, (_, p) => _CaixaFiltro(t: t, i: i, fecha: () => p.fecha(devolve: true)));
}

class _CaixaFiltro extends StatefulWidget {
  const _CaixaFiltro({required this.t, required this.i, required this.fecha});
  final Tabela t;
  final int i;
  final VoidCallback fecha;
  @override
  State<_CaixaFiltro> createState() => _CaixaFiltroState();
}

class _CaixaFiltroState extends State<_CaixaFiltro> {
  late Filtro f = widget.t.filtros[widget.i];
  late final c = widget.t.coluna(f.coluna)!;
  late final _texto = TextEditingController(text: c.tipo == TipoColuna.numero ? numeroTexto(f.valor as num?, Formato.puro) : '${f.valor ?? ''}');
  Timer? _hora;

  void _muda(Filtro n) {
    setState(() => f = n);
    if (widget.i >= widget.t.filtros.length) return;
    Notas.de(context).loja.mudaTabela(widget.t, guarda: false, (t) => t.filtros = [...t.filtros]..[widget.i] = n);
  }

  @override
  void dispose() {
    _hora?.cancel();
    _texto.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CaixaNota(
    titulo: c.nome,
    largura: 320,
    children: [
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final (k, texto) in operacoes(c.tipo))
            Clicavel(
              rotulo: texto,
              ligado: f.op == k,
              aoTocar: () => _muda(Filtro(f.coluna, k, f.valor)),
              construtor: (_, q) => CustomPaint(
                painter: FundoToque(q, cor: f.op == k ? Cores.tinta : tinta(.055), sobre: f.op == k ? Cores.tinta : tinta(.1)),
                child: Container(height: 32, padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7), child: Text(texto, style: figtree(13.5, peso: 500, cor: f.op == k ? const Color(0xffffffff) : const Color(0xff33363f)))),
              ),
            ),
        ],
      ),
      if (f.op != 'vazio' && f.op != 'cheio') _valor(),
    ],
  );

  Widget _valor() {
    if (c.tipo.comOpcoes || c.tipo == TipoColuna.evento) {
      final os = c.tipo == TipoColuna.evento ? [for (final t in tiposParaCriar) (t.chave, t.nome, corNota(t.cor))] : [for (final o in c.opcoes) (o.id, o.nome, corNota(o.cor))];
      if (os.isEmpty) return Text('Esta coluna ainda não tem opções.', style: figtree(14, cor: cinzaNota));
      final v = switch (f.valor) {
        final List l => [for (final x in l) '$x'],
        null => <String>[],
        final x => ['$x'],
      };
      return Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final (id, nome, cor) in os)
            Clicavel(
              rotulo: nome,
              raio: 11,
              ligado: v.contains(id),
              aoTocar: () => _muda(Filtro(f.coluna, f.op, v.contains(id) ? [for (final x in v) if (x != id) x] : [...v, id])),
              construtor: (_, q) => CustomPaint(
                painter: FundoToque(q, sobre: tinta(.05), raio: 11, anel: v.contains(id) ? (2, Cores.tinta) : null),
                child: Padding(padding: const EdgeInsets.all(3), child: Pilulinha(nome, cor)),
              ),
            ),
        ],
      );
    }
    if (c.tipo == TipoColuna.data) return Transform.translate(offset: const Offset(-10, 0), child: EscolheData(valor: f.valor as String?, soDia: true, aoMudar: (v) => _muda(Filtro(f.coluna, f.op, v)), aoFechar: () {}));
    return CampoNota(
      'Valor do filtro',
      dica: 'Valor',
      controle: _texto,
      aoEnviar: widget.fecha,
      aoMudar: (s) {
        _hora?.cancel();
        _hora = Timer(const Duration(milliseconds: 150), () => _muda(Filtro(f.coluna, f.op, c.tipo == TipoColuna.numero || c.tipo == TipoColuna.nota ? leNumero(s) : (s.isEmpty ? null : s))));
      },
    );
  }
}

String filtroTexto(Filtro f, Coluna c) {
  final op = operacoes(c.tipo).firstWhere((o) => o.$1 == f.op, orElse: () => operacoes(c.tipo).first).$2;
  if (f.op == 'vazio' || f.op == 'cheio') return '${c.nome} $op';
  final v = vazio(f.valor)
      ? ''
      : c.tipo.comOpcoes || c.tipo == TipoColuna.evento
      ? pilulasVarias(f.valor, c).join(' ou ')
      : valorTexto(f.valor, c);
  return '${c.nome} $op${v.isEmpty ? '…' : ' $v'}';
}

List<String> pilulasVarias(Object? v, Coluna c) => [for (final x in v is List ? v : [?v]) ...[for (final p in pilulasDe(x, c)) p.$1]];

/// Quais colunas aparecem, por qual agrupar e criar outra.
void menuColunas(BuildContext c, Rect de, Tabela t, {required bool quadro, required Coluna? grupo, Rect? Function(String id)? onde}) {
  final loja = Notas.de(c).loja;
  Pop.abre(
    c,
    de,
    (_, p) => ListenableBuilder(
      listenable: loja.sino(t.id),
      builder: (_, _) {
        final gs = [for (final x in t.colunas) if (x.tipo == TipoColuna.selecao || x.tipo == TipoColuna.status) x];
        return CaixaNota(
          titulo: 'Colunas',
          largura: 290,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 300),
              child: SingleChildScrollView(
                child: Column(
                  spacing: 2,
                  children: [
                    for (final x in t.colunas)
                      if (x.tipo != TipoColuna.nome) LinhaInterruptor(x.nome, !x.some, (v) => loja.mudaColuna(t, x.id, (y) => y.copia(some: !v)), icone: IconesNotas.tipo(x.tipo), direita: true),
                  ],
                ),
              ),
            ),
            if (quadro && gs.length > 1 && grupo != null)
              BotaoNota('Agrupar por ${grupo.nome.toLowerCase()}', (_) {
                p.fecha();
                _logo(() => abreMenu(c, de, [for (final x in gs) Item(x.nome, () => loja.mudaTabela(t, (t) => t.grupo = x.id), icone: IconesNotas.tipo(x.tipo), on: x.id == grupo.id ? true : null)]));
              }, lados: 14),
            SizedBox(width: double.infinity, child: BotaoNota('Nova coluna', (_) {
              p.fecha();
              _logo(() => criaColuna(c, de, t, onde: onde));
            }, icone: Icones.mais)),
          ],
        );
      },
    ),
  );
}

void menuConta(BuildContext c, Rect de, Tabela t, Coluna col) {
  final loja = Notas.de(c).loja, q = t.contas[col.id], num = col.tipo == TipoColuna.numero || col.tipo == TipoColuna.nota;
  abreMenu(c, de, [
    for (final k in num ? Conta.values : const [Conta.cont, Conta.cheio]) Item(k.rotulo, () => loja.mudaTabela(t, (t) => t.contas = {...t.contas, col.id: k}), on: q == k ? true : null),
    if (q != null) ...[const Item.risco(), Item('Tirar o cálculo', () => loja.mudaTabela(t, (t) => t.contas = {...t.contas}..remove(col.id)), icone: Icones.fechar)],
  ]);
}

