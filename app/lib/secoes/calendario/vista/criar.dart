import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../cartoes/base.dart';
import '../entende.dart';
import 'campos.dart';
import 'controle.dart';
import 'escolhe.dart';
import 'pecas.dart';

const _principais = <String, List<String>>{
  'evento': ['local', 'pessoas'],
  'reuniao': ['pessoas', 'link'],
  'viagem': ['de', 'para', 'voo', 'chega'],
  'filme': ['obra', 'local', 'sala', 'lugar'],
  'show': ['artista', 'local', 'portoes'],
  'aniversario': ['nasceu', 'presente'],
  'restaurante': ['local', 'mesa', 'nomeReserva'],
  'treino': ['km', 'local'],
  'conta': ['valor', 'codigo'],
  'prazo': ['link'],
  'encomenda': ['loja', 'rastreio', 'etapa'],
  'consulta': ['quem', 'local'],
  'lembrete': ['postit'],
  'compras': ['postit'],
};
const _dicas = <String, String>{
  'evento': 'Novo evento',
  'lembrete': 'Lembrar de…',
  'compras': 'Lista de compras',
  'reuniao': 'Assunto',
  'viagem': 'Para onde',
  'filme': 'Qual filme',
  'show': 'De quem',
  'restaurante': 'Onde',
  'aniversario': 'De quem',
  'treino': 'Treino',
  'prazo': 'Entregar o quê',
  'conta': 'Conta de quê',
  'consulta': 'Consulta',
  'encomenda': 'O que vai chegar',
};
const _horas = <String, String>{
  'reuniao': '10:00',
  'viagem': '08:00',
  'filme': '20:00',
  'show': '21:00',
  'restaurante': '20:00',
  'treino': '07:00',
  'consulta': '10:00',
};

/// O texto do título com o que virou data ou hora marcado.
class _TextoMarcado extends TextEditingController {
  List<(int, int, String)> marcas = const [];
  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final t = text;
    if (marcas.isEmpty || marcas.any((m) => m.$2 > t.length)) return TextSpan(text: t, style: style);
    final l = [...marcas]..sort((a, b) => a.$1 - b.$1);
    var i = 0;
    return TextSpan(
      style: style,
      children: [
        for (final (a, z, q) in l)
          if (a >= i) ...[
            TextSpan(text: t.substring(i, a)),
            TextSpan(
              text: t.substring(a, i = z),
              style: TextStyle(
                color: q == 'h' ? const Color(0xff2c6b43) : const Color(0xff2f5fae),
                backgroundColor: q == 'h' ? const Color(0xffdff1e6) : const Color(0xffe0eafb),
              ),
            ),
          ],
        TextSpan(text: t.substring(i)),
      ],
    );
  }
}

/// Criar: uma linha de texto livre que vira o evento, e o resto à mão.
class Criar extends StatefulWidget {
  const Criar(this.c, this.p, {super.key, required this.treme});
  final ControleCalendario c;
  final PedeCria p;
  final VoidCallback treme;
  @override
  State<Criar> createState() => CriarState();
}

class CriarState extends State<Criar> {
  final _t = _TextoMarcado();
  final _f = FocusNode();
  String? _tipo, _rep, _base;
  Quando? _q;
  final Mapa _ev = {};
  final _itens = <String>[];
  final _item = TextEditingController();
  final _fItem = FocusNode();
  Entendido _r = Entendido();
  bool _feito = false;
  ControleCalendario get c => widget.c;

  @override
  void initState() {
    super.initState();
    _t.addListener(_leu);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _mostra();
    });
  }

  @override
  void dispose() {
    _t.dispose();
    _f.dispose();
    _item.dispose();
    _fItem.dispose();
    super.dispose();
  }

  String _lido = '';
  void _leu() {
    if (_t.text == _lido) return;
    _lido = _t.text;
    _r = entende(_t.text, widget.p.d);
    _t.marcas = _r.marcas;
    setState(() {});
    _mostra();
  }

  String get tipo => _tipo ?? _r.tipo ?? widget.p.tipo;
  String? get rep => _rep ?? _r.rep;

  Quando get quando {
    if (_q case final q?) return q;
    final p = widget.p, t = tipoEvento(tipo), d = _r.d ?? p.d;
    if (_r.dia || (t.dia && _r.h == null)) return Quando(d, df: _r.df ?? (_r.d == null && p.h == null ? p.df : null));
    var h = _r.h ?? p.h ?? _horas[tipo];
    if (_r.h == null && p.h == null && tipo == 'restaurante' && RegExp('almo[çc]o', caseSensitive: false).hasMatch(_t.text)) {
      h = '12:30';
    }
    if (h == null) return Quando(d, df: _r.df ?? (_r.d == null ? p.df : null));
    final do_ = h == p.h && _r.h == null;
    var hf = _r.hf ?? (do_ ? p.hf : null), df = _r.df ?? (do_ && _r.d == null && p.h != null ? p.df : null);
    // o fim do clique é uma hora; o tipo sabe quanto dura
    if (do_ && tipo != 'evento' && _r.hf == null && p.hf != null && minutos(p.hf) - minutos(p.h) == 60) hf = df = null;
    if (hf == null && (t.dura ?? 0) > 0 && tipo != 'viagem') {
      final m = minutos(h) + t.dura!;
      hf = hora(m % 1440);
      df ??= m >= 1440 ? mais(d, 1) : null;
    }
    return Quando(d, h: h, df: df, hf: hf);
  }

  String get _titulo {
    if (_r.titulo.trim().isNotEmpty) return _r.titulo.trim();
    String v(String k) => '${_ev[k] ?? ''}'.trim();
    return switch (tipo) {
      'filme' => c.loja.obras?.get(v('obra'))?.titulo ?? '',
      'viagem' => v('para'),
      'show' => v('artista'),
      'encomenda' => v('loja'),
      'compras' => _itens.isEmpty ? '' : 'Compras',
      _ => '',
    };
  }

  String get _cal {
    if (_base case final b?) return b;
    // aniversário vai para a tabela que já guarda aniversários
    final l = c.loja.calendarios.where((k) => k.origem == Origem.base);
    if (tipo == 'aniversario') {
      final a = c.loja.entre(mais(Agora.hoje, -366), mais(Agora.hoje, 366)).where((e) => e.tipo == tipo).firstOrNull;
      if (a != null) return a.cal;
    }
    return l.any((k) => k.id == c.loja.agenda.id) || l.isEmpty ? c.loja.agenda.id : l.first.id;
  }

  void _mostra() {
    if (_feito) return;
    final q = quando, t = tipoEvento(tipo), df = q.df != null && q.df!.compareTo(q.d) > 0 ? q.df : null;
    final ini = minutos(q.h);
    c.rascunho.value = Evento(
      id: 'rascunho',
      cal: _cal,
      tipo: tipo,
      titulo: _titulo.isEmpty ? t.nome : _titulo,
      d: q.d,
      h: q.h,
      df: df,
      hf: q.hf,
      ini: q.h == null ? 0 : ini,
      dura: q.h == null
          ? 0
          : (q.hf == null ? t.dura ?? 60 : max(0, (df == null ? 0 : entreDias(q.d, df) * 1440) + minutos(q.hf) - ini)),
      cor: tipo == 'evento' ? c.loja.calendario(_cal)?.cor ?? t.cor : t.cor,
      ev: {..._ev},
    );
  }

  void _muda(VoidCallback f) {
    setState(f);
    _mostra();
  }

  Evento? _cria() {
    if (_feito) return null;
    if (_item.text.trim().isNotEmpty) _poeItem(_item.text);
    if (_titulo.isEmpty) {
      widget.treme();
      _f.requestFocus();
      return null;
    }
    _feito = true;
    final q = quando, tit = _titulo, cal = _cal;
    final ev = {..._ev};
    if (tipo == 'viagem' && '${ev['para'] ?? ''}'.isEmpty) ev['para'] = tit;
    c.janela.value = null;
    final e = c.loja.cria(
      tipo: tipo,
      titulo: tit,
      d: q.d,
      h: q.h,
      df: q.df,
      hf: q.hf,
      ev: ev,
      base: cal,
      rep: tipo == 'viagem' || tipo == 'aniversario' || (rep ?? '').isEmpty ? null : rep,
      doc: _itens.isEmpty || tipo != 'compras'
          ? null
          : [
              {
                'type': 'taskList',
                'content': [
                  for (final t in _itens)
                    {
                      'type': 'taskItem',
                      'attrs': {'checked': false},
                      'content': [
                        {'type': 'paragraph', 'content': [{'type': 'text', 'text': t}]},
                      ],
                    },
                ],
              },
            ],
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => c.viva?.acena(e.id));
    return e;
  }

  /// Clicaram fora: com algo escrito, o evento é criado. `true`: já se fechou.
  bool deixa() {
    if (_t.text.trim().isEmpty || _titulo.isEmpty) return false;
    final e = _cria();
    if (e == null) return false;
    c.avisa('“${e.titulo}” em ${dataLonga(e.d)}', () => c.loja.apaga(e, todas: true));
    return true;
  }

  void _abrePagina() {
    final e = _cria();
    if (e != null) c.abre(e);
  }

  void _poeItem(String t) {
    final n = [for (final x in t.split(',')) if (x.trim().isNotEmpty) x.trim()];
    _item.clear();
    if (n.isNotEmpty) _muda(() => _itens.addAll(n));
  }

  @override
  Widget build(BuildContext context) {
    final t = tipoEvento(tipo), q = quando, cal = c.loja.calendario(_cal);
    return CallbackShortcuts(
      bindings: {
        if (c.aoAbrirPagina != null)
          const SingleActivator(LogicalKeyboardKey.enter, control: true): _abrePagina,
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 18, 14, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: SizedBox(
                height: 34,
                child: CampoTexto(
                  rotulo: 'Título',
                  dica: _dicas[tipo],
                  controller: _t,
                  focusNode: _f,
                  autofocus: true,
                  estilo: figtree(23, peso: 600, espaco: -.015),
                  aoEnviar: (_) => _cria(),
                ),
              ),
            ),
            const SizedBox(height: 12),
            _FilaDeTipos(tipo, (k) => _muda(() => _tipo = k)),
            const SizedBox(height: 8),
            Builder(
              builder: (b) => _Linha(
                Icones.calendario,
                quandoInteiro(q.d, q.h, q.df, q.hf),
                () => abreData(c, retanguloDe(b), quando, (n) => _muda(() => _q = n), viagem: tipo == 'viagem'),
              ),
            ),
            if (tipo != 'viagem' && tipo != 'aniversario')
              Builder(
                builder: (b) => _Linha(
                  iconeRepete,
                  repeteTexto(rep, q.d),
                  () => abreRepeticao(c, retanguloDe(b), quando.d, rep, (k) => _muda(() => _rep = k)),
                ),
              ),
            CamposDoTipo(
              c,
              t,
              _ev,
              so: _principais[tipo],
              comNome: false,
              aoMudar: (m) => _muda(() => _ev.addAll(m)),
              aoEnviar: _cria,
            ),
            if (tipo == 'compras') ...[
              for (final (i, x) in _itens.indexed)
                SizedBox(
                  height: 34,
                  child: Row(
                    children: [
                      const SizedBox(width: 9),
                      const CaixaCartao(marcada: false, tamanho: 19),
                      const SizedBox(width: 11),
                      Expanded(child: Txt(x, 14.5, peso: 500, linhas: 1)),
                      BotaoRedondo('Tirar $x', Icones.agendaX, () => _muda(() => _itens.removeAt(i)), casa: 28, tamanho: 14, dica: false),
                    ],
                  ),
                ),
              LinhaDeCampo(
                Icones.mais,
                child: CampoTexto(
                  rotulo: 'Item da lista',
                  dica: 'Item da lista',
                  controller: _item,
                  focusNode: _fItem,
                  estilo: figtree(14.5, peso: 500),
                  aoEnviar: (x) {
                    if (x.trim().isEmpty) {
                      _cria();
                      return;
                    }
                    _poeItem(x);
                    _fItem.requestFocus();
                  },
                ),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                if (cal != null)
                  Flexible(
                    child: Builder(
                      builder: (b) => _Linha(
                        Icones.agendaCal,
                        cal.nome,
                        () => abreCalendarios(c, retanguloDe(b), cal.id, (k) => _muda(() => _base = k)),
                        cor: tonsCartao(cal.cor).cheia,
                      ),
                    ),
                  ),
                const Spacer(),
                if (c.aoAbrirPagina != null) BotaoTexto('Criar e abrir a página', _abrePagina),
                const SizedBox(width: 6),
                BotaoTexto('Criar', () => unawaited(Future.sync(_cria)), escuro: true, altura: 38, lado: 18),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Linha extends StatelessWidget {
  const _Linha(this.icone, this.texto, this.aoTocar, {this.cor});
  final DadoIcone icone;
  final String texto;
  final VoidCallback aoTocar;
  final Color? cor;
  @override
  Widget build(BuildContext context) => Clicavel(
    rotulo: texto,
    raio: 12,
    escala: 1,
    aoTocar: aoTocar,
    construtor: (_, q) => Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: q.apontado ? const Color.fromRGBO(22, 24, 29, .055) : null,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icone(icone, tamanho: 18, cor: cor ?? Cores.apagado),
          const SizedBox(width: 11),
          Flexible(child: Txt(texto, 14.5, peso: 500, linhas: 1)),
        ],
      ),
    ),
  );
}

/// Os tipos lado a lado; só o escolhido mostra o nome.
class _FilaDeTipos extends StatelessWidget {
  const _FilaDeTipos(this.atual, this.aoEscolher);
  final String atual;
  final ValueChanged<String> aoEscolher;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final t in tiposParaCriar)
          Clicavel(
            rotulo: t.nome,
            marcado: t.chave == atual,
            aoTocar: () => aoEscolher(t.chave),
            construtor: (_, q) {
              final eu = t.chave == atual, k = tonsCartao(t.cor);
              return Dica(
                t.nome,
                child: Container(
                  height: 40,
                  padding: EdgeInsets.symmetric(horizontal: eu ? 13 : 10),
                  decoration: BoxDecoration(
                    color: eu
                        ? k.fundo
                        : q.apontado
                        ? const Color.fromRGBO(22, 24, 29, .055)
                        : null,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Row(
                    spacing: 7,
                    children: [
                      Icone(t.icone, tamanho: 20, cor: eu ? k.tinta : Cores.apagado),
                      if (eu) Txt(t.nome, 14, peso: 650, cor: k.tinta, linhas: 1),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    ),
  );
}
