import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../cartoes/base.dart';
import '../entende.dart' show leHora;
import 'controle.dart';
import 'escolhe.dart';
import 'pecas.dart';

const _icones = <String, DadoIcone>{
  'local': Icones.campoLocal,
  'link': Icones.campoLink,
  'pessoas': Icones.campoPessoas,
  'quem': Icones.campoPessoas,
  'nomeReserva': Icones.campoPessoas,
  'artista': Icones.campoPessoas,
  'chega': Icones.campoHora,
  'voltaChega': Icones.campoHora,
  'portoes': Icones.campoHora,
  'valor': Icones.campoReal,
  'codigo': Icones.campoCodigo,
  'localizador': Icones.campoCodigo,
  'rastreio': Icones.campoCodigo,
  'de': Icones.campoDe,
  'para': Icones.campoLocal,
  'lugar': Icones.campoLugar,
  'assento': Icones.campoLugar,
  'assentoVolta': Icones.campoLugar,
  'presente': Icones.campoPresente,
  'etapa': Icones.campoEtapa,
  'mesa': Icones.campoNumero,
  'nasceu': Icones.campoNumero,
  'km': Icones.campoNumero,
  'loja': Icones.tipoCompras,
};
const _maiusculas = {'deSigla', 'paraSigla', 'voo', 'vooVolta', 'assento', 'assentoVolta', 'localizador', 'rastreio', 'lugar'};

const _caixa = BorderRadius.all(Radius.circular(12));

/// A linha de um campo: o ícone, o nome e o controle.
class LinhaDeCampo extends StatelessWidget {
  const LinhaDeCampo(this.icone, {super.key, required this.child, this.nome});
  final DadoIcone icone;
  final String? nome;
  final Widget child;
  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 38),
    child: Row(
      children: [
        const SizedBox(width: 10),
        Icone(icone, tamanho: 18, cor: Cores.apagado),
        const SizedBox(width: 11),
        if (nome != null) ...[
          Txt(nome!, 14, peso: 500, cor: Cores.apagado, linhas: 1),
          const SizedBox(width: 10),
        ],
        Expanded(child: child),
      ],
    ),
  );
}

/// Os campos de um tipo, na ordem dele. [so] escolhe quais.
class CamposDoTipo extends StatelessWidget {
  const CamposDoTipo(
    this.c,
    this.tipo,
    this.ev, {
    super.key,
    this.so,
    required this.aoMudar,
    this.aoEnviar,
    this.comNome = true,
  });
  final ControleCalendario c;
  final TipoEvento tipo;
  final Mapa ev;
  final List<String>? so;
  final void Function(Mapa) aoMudar;
  final VoidCallback? aoEnviar;
  final bool comNome;

  @override
  Widget build(BuildContext context) {
    final l = so == null ? tipo.campos : [for (final k in so!) ...tipo.campos.where((f) => f.chave == k)];
    return Column(children: [for (final f in l) _um(context, f)]);
  }

  Widget _um(BuildContext context, Campo f) {
    final v = ev[f.chave], chave = ValueKey('${tipo.chave}.${f.chave}');
    final icone = _icones[f.chave] ?? Icones.campoTexto;
    void poe(Object? x) => aoMudar({f.chave: x});
    final nome = comNome ? f.nome : null;
    switch (f.tipo) {
      case TipoCampo.pessoas:
        return LinhaDeCampo(
          icone,
          key: chave,
          child: CampoPessoas([for (final x in v is List ? v : const []) '$x'], c, poe),
        );
      case TipoCampo.obra:
        final o = c.loja.obras?.get('$v');
        if (c.loja.obras == null) return const SizedBox();
        return LinhaDeCampo(
          Icones.tipoFilme,
          key: chave,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Builder(
              builder: (b) => BotaoTexto(
                o?.titulo ?? 'Escolher o filme',
                () => abreObras(c, retanguloDe(b), (x) => aoMudar({'obra': x.id})),
                lado: 9,
                cor: o == null ? Cores.apagado : null,
              ),
            ),
          ),
        );
      case TipoCampo.postit:
        final atual = v ?? 'amarelo';
        return LinhaDeCampo(
          Icones.agendaCor,
          key: chave,
          child: Row(
            children: [
              for (final MapEntry(key: k, value: cor) in coresPostit.entries)
                Clicavel(
                  rotulo: 'Papel ${k == 'branco' ? 'branco' : nomesCor[k]!.toLowerCase()}',
                  marcado: k == atual,
                  aoTocar: () => poe(k),
                  construtor: (_, _) => Container(
                    margin: const EdgeInsets.all(4),
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: cor,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: k == atual ? tintaForte : const Color.fromRGBO(22, 24, 29, .14),
                        width: k == atual ? 2 : 1,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      case TipoCampo.caixa:
        return LinhaDeCampo(
          Icones.campoCaixa,
          key: chave,
          nome: f.nome,
          child: Align(
            alignment: Alignment.centerRight,
            child: Caixa(rotulo: f.nome, marcada: v == true, aoMudar: poe),
          ),
        );
      case TipoCampo.numero when f.chave == 'etapa':
        final n = (num.tryParse('$v') ?? 0).round();
        return LinhaDeCampo(
          Icones.campoEtapa,
          key: chave,
          child: Row(
            children: [
              for (var i = 1; i <= 4; i++)
                Expanded(
                  child: Clicavel(
                    rotulo: 'Etapa $i',
                    marcado: n == i,
                    aoTocar: () => poe(i),
                    construtor: (_, _) => Container(
                      height: 28,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.only(right: 5),
                      child: Container(
                        height: 6,
                        decoration: BoxDecoration(
                          color: i <= n ? tintaForte : const Color.fromRGBO(22, 24, 29, .12),
                          borderRadius: BorderRadius.circular(9),
                        ),
                      ),
                    ),
                  ),
                ),
              Txt(n == 0 ? 'Etapa' : '$n de 4', 13.5, peso: 500, cor: Cores.apagado),
            ],
          ),
        );
      case _:
        final numero = f.tipo == TipoCampo.numero || f.tipo == TipoCampo.real;
        return LinhaDeCampo(
          icone,
          key: chave,
          nome: nome,
          child: CampoSolto(
            rotulo: f.nome,
            dica: f.dica.isNotEmpty ? f.dica : (comNome ? '' : f.nome),
            valor: f.tipo == TipoCampo.hora ? horaTexto('${v ?? ''}'.isEmpty ? null : '$v') : (v == null ? '' : (numero ? '$v'.replaceAll('.', ',') : '$v')),
            aoEnviar: aoEnviar,
            maiusculas: _maiusculas.contains(f.chave),
            le: (t) {
              if (t.trim().isEmpty) return '';
              if (f.tipo == TipoCampo.hora) return leHora(t);
              if (numero) return num.tryParse(t.replaceAll(RegExp(r'[^\d,.]'), '').replaceAll(',', '.'));
              return t;
            },
            aoMudar: poe,
          ),
        );
    }
  }
}

Rect retanguloDe(BuildContext c) {
  final r = c.findRenderObject()! as RenderBox;
  return r.localToGlobal(Offset.zero) & r.size;
}

/// Um campo de texto sem moldura. O que [le] não entender não é gravado e
/// volta ao que era ao sair.
class CampoSolto extends StatefulWidget {
  const CampoSolto({
    super.key,
    required this.rotulo,
    required this.valor,
    required this.aoMudar,
    this.le,
    this.dica = '',
    this.aoEnviar,
    this.maiusculas = false,
    this.estilo,
    this.foco,
    this.autofocus = false,
  });
  final String rotulo, valor, dica;
  final Object? Function(String)? le;
  final ValueChanged<Object?> aoMudar;
  final VoidCallback? aoEnviar;
  final bool maiusculas, autofocus;
  final TextStyle? estilo;
  final FocusNode? foco;
  @override
  State<CampoSolto> createState() => _CampoSoltoState();
}

class _CampoSoltoState extends State<CampoSolto> {
  late final _t = TextEditingController(text: widget.valor);
  FocusNode? _meu;
  FocusNode get _f => widget.foco ?? (_meu ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _f.addListener(_foco);
  }

  void _foco() {
    if (!_f.hasFocus && _t.text != widget.valor) _t.text = widget.valor;
  }

  @override
  void didUpdateWidget(CampoSolto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_f.hasFocus && _t.text != widget.valor) _t.text = widget.valor;
  }

  @override
  void dispose() {
    _f.removeListener(_foco);
    _meu?.dispose();
    _t.dispose();
    super.dispose();
  }

  void _muda(String t) {
    if (widget.maiusculas && t != t.toUpperCase()) {
      _t.value = _t.value.copyWith(text: t = t.toUpperCase());
    }
    final le = widget.le;
    if (le == null) return widget.aoMudar(t);
    final v = le(t);
    if (v != null) widget.aoMudar(v);
  }

  @override
  Widget build(BuildContext context) => CampoTexto(
    rotulo: widget.rotulo,
    controller: _t,
    focusNode: _f,
    dica: widget.dica,
    autofocus: widget.autofocus,
    estilo: widget.estilo ?? figtree(14.5, peso: 500),
    aoMudar: _muda,
    aoEnviar: (_) => widget.aoEnviar?.call(),
  );
}

/// Uma hora escrita: aceita 830, 8h30, 8:30; setas andam 15 minutos.
class CampoHora extends StatelessWidget {
  const CampoHora(this.rotulo, this.h, this.aoMudar, {super.key});
  final String rotulo;
  final String? h;
  final ValueChanged<String> aoMudar;

  void _soma(int n) => aoMudar(hora((minutos(h ?? '09:00') + n) % 1440));

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      BotaoRedondo('$rotulo, meia hora antes', Icones.esquerda, () => _soma(-30), casa: 28, tamanho: 15, dica: false),
      CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowUp): () => _soma(15),
          const SingleActivator(LogicalKeyboardKey.arrowDown): () => _soma(-15),
        },
        child: Container(
          width: 62,
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 9),
          decoration: const BoxDecoration(color: Color.fromRGBO(22, 24, 29, .055), borderRadius: _caixa),
          child: CampoSolto(
            key: ValueKey(rotulo),
            rotulo: rotulo,
            valor: horaTexto(h),
            le: leHora,
            aoMudar: (v) => aoMudar(v! as String),
          ),
        ),
      ),
      BotaoRedondo('$rotulo, meia hora depois', Icones.direita, () => _soma(30), casa: 28, tamanho: 15, dica: false),
    ],
  );
}

/// Pessoas como fichas: vírgula ou Enter fecha uma, apagar no vazio tira.
class CampoPessoas extends StatefulWidget {
  const CampoPessoas(this.nomes, this.c, this.aoMudar, {super.key});
  final List<String> nomes;
  final ControleCalendario c;
  final ValueChanged<List<String>> aoMudar;
  @override
  State<CampoPessoas> createState() => _CampoPessoasState();
}

class _CampoPessoasState extends State<CampoPessoas> {
  final _t = TextEditingController();
  final _f = FocusNode();

  /// Quem já apareceu em algum evento de perto.
  late final _conhecidos = {
    for (final e in widget.c.loja.entre(mais(Agora.hoje, -200), mais(Agora.hoje, 200))) ...e.pessoas,
  };

  @override
  void initState() {
    super.initState();
    _f.addListener(_saiu);
  }

  void _saiu() {
    if (!_f.hasFocus) _fecha(_t.text);
  }

  @override
  void dispose() {
    _f.removeListener(_saiu);
    _t.dispose();
    _f.dispose();
    super.dispose();
  }

  void _fecha(String t) {
    final n = [
      for (final x in t.split(',')) if (x.trim().isNotEmpty && !widget.nomes.contains(x.trim())) x.trim(),
    ];
    _t.clear();
    if (n.isNotEmpty) widget.aoMudar([...widget.nomes, ...n]);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final q = _t.text.trim().toLowerCase();
    final s = q.isEmpty
        ? const <String>[]
        : [for (final n in _conhecidos) if (n.toLowerCase().startsWith(q) && !widget.nomes.contains(n)) n].take(3);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Wrap(
        spacing: 5,
        runSpacing: 5,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final n in widget.nomes)
            Clicavel(
              rotulo: 'Tirar $n',
              aoTocar: () => widget.aoMudar([for (final x in widget.nomes) if (x != n) x]),
              construtor: (_, _) => Container(
                height: 28,
                padding: const EdgeInsets.symmetric(horizontal: 9),
                decoration: BoxDecoration(color: corDaPessoa(n).fundo, borderRadius: BorderRadius.circular(99)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 5,
                  children: [
                    Txt(n, 13.5, peso: 600, cor: corDaPessoa(n).tinta, linhas: 1),
                    Icone(Icones.agendaX, tamanho: 12, cor: corDaPessoa(n).tinta),
                  ],
                ),
              ),
            ),
          SizedBox(
            width: 130,
            height: 28,
            child: CallbackShortcuts(
              bindings: {
                if (_t.text.isEmpty && widget.nomes.isNotEmpty)
                  const SingleActivator(LogicalKeyboardKey.backspace): () =>
                      widget.aoMudar(widget.nomes.sublist(0, widget.nomes.length - 1)),
              },
              child: CampoTexto(
                rotulo: 'Pessoas',
                dica: widget.nomes.isEmpty ? 'Pessoas' : 'Mais alguém',
                controller: _t,
                focusNode: _f,
                estilo: figtree(14.5, peso: 500),
                aoMudar: (t) => t.contains(',') ? _fecha(t) : setState(() {}),
                aoEnviar: (t) {
                  _fecha(t);
                  _f.requestFocus();
                },
              ),
            ),
          ),
          for (final n in s) BotaoTexto(n, () => _fecha(n), altura: 28, lado: 9, fundo: .055),
        ],
      ),
    );
  }
}
