import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../dados/entretenimento.dart' show Titulo;
import '../../entretenimento/pele.dart' show Capa;
import '../cartoes/base.dart';
import 'campos.dart';
import 'controle.dart';
import 'folha.dart';
import 'pecas.dart';

/// 'terça, 29 de dezembro, 9h às 10h'
String quandoInteiro(String d, String? h, String? df, String? hf) {
  final a = '${diasSemana[diaSemana(d)]}, ${dataLonga(d)}';
  final varios = df != null && df != d;
  if (h == null) return varios ? '${dataLonga(d)} a ${dataLonga(df)}' : a;
  if (!varios) return '$a, ${hf == null ? horaTexto(h) : '${horaTexto(h)} às ${horaTexto(hf)}'}';
  return '$a, ${horaTexto(h)}, até ${dataLonga(df)}${hf == null ? '' : ', ${horaTexto(hf)}'}';
}

void abreData(
  ControleCalendario c,
  Rect de,
  Quando q,
  ValueChanged<Quando> aoMudar, {
  bool viagem = false,
}) => c.abreFolha(
  Folha(de, rotulo: 'Quando', largura: 320, (_, fecha) => EscolheData(q, aoMudar, viagem: viagem)),
);

/// O mês para escolher o dia, com a hora e o fim. Cada mudança vale na hora.
class EscolheData extends StatefulWidget {
  const EscolheData(this.q, this.aoMudar, {super.key, this.viagem = false});
  final Quando q;
  final ValueChanged<Quando> aoMudar;
  final bool viagem;
  @override
  State<EscolheData> createState() => _EscolheDataState();
}

class _EscolheDataState extends State<EscolheData> {
  late Quando _q = widget.q;
  late String _m = _q.d.substring(0, 7);

  /// Os toques no mês mudam o fim, e não o começo.
  bool _noFim = false;

  void _poe(Quando q) {
    setState(() => _q = q);
    widget.aoMudar(q);
  }

  void _dia(String d) {
    final f = _q.df;
    if (_noFim) {
      _poe(Quando(_q.d.compareTo(d) <= 0 ? _q.d : d, h: _q.h, df: d == _q.d ? null : d, hf: _q.hf));
    } else {
      _poe(Quando(d, h: _q.h, df: f == null ? null : mais(f, entreDias(_q.d, d)), hf: _q.hf));
    }
  }

  void _hora(String h) {
    final hf = _q.hf;
    if (hf == null || _q.df != null) return _poe(Quando(_q.d, h: h, df: _q.df, hf: hf));
    final fim = minutos(h) + max(15, minutos(hf) - minutos(_q.h));
    _poe(Quando(_q.d, h: h, df: fim >= 1440 ? mais(_q.d, 1) : null, hf: hora(fim % 1440)));
  }

  void _fim(String hf) {
    final umDia = _q.df == null || _q.df == mais(_q.d, 1);
    _poe(Quando(_q.d, h: _q.h, df: umDia ? (minutos(hf) <= minutos(_q.h) ? mais(_q.d, 1) : null) : _q.df, hf: hf));
  }

  @override
  Widget build(BuildContext context) {
    final casas = gradeDoMes(_m), a = _q.d, z = _q.df ?? _q.d;
    Widget lado(String nome, String d, bool fim) => Expanded(
      child: Clicavel(
        rotulo: '$nome, ${dataLonga(d)}',
        marcado: _noFim == fim,
        raio: 12,
        aoTocar: () => setState(() {
          _noFim = fim;
          _m = d.substring(0, 7);
        }),
        construtor: (_, _) => Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          decoration: BoxDecoration(
            color: Color.fromRGBO(22, 24, 29, _noFim == fim ? .08 : .03),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Txt(nome, 12, linha: 16, cor: Cores.apagado),
              Txt('${diasSemana[diaSemana(d)].substring(0, 3)}, ${curtaData(d)}', 14, linha: 19, peso: 600, linhas: 1),
            ],
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const SizedBox(width: 8),
              Expanded(
                child: Txt('${maiuscula(meses[mes('$_m-01') - 1])} ${ano('$_m-01')}', 15, peso: 700, linhas: 1),
              ),
              if (!Agora.hoje.startsWith(_m) || (_noFim ? z : a) != Agora.hoje)
                BotaoTexto('Hoje', () {
                  _dia(Agora.hoje);
                  setState(() => _m = Agora.hoje.substring(0, 7));
                }, altura: 30, lado: 10),
              BotaoRedondo('Mês anterior', Icones.esquerda, () => setState(() => _m = mesMais(_m, -1)), casa: 30, tamanho: 17, dica: false),
              BotaoRedondo('Mês seguinte', Icones.direita, () => setState(() => _m = mesMais(_m, 1)), casa: 30, tamanho: 17, dica: false),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              for (final s in const ['D', 'S', 'T', 'Q', 'Q', 'S', 'S'])
                Expanded(child: Txt(s, 12, linha: 22, peso: 500, cor: Cores.apagado, alinha: TextAlign.center)),
            ],
          ),
          for (var w = 0; w < casas.length; w += 7)
            Row(
              children: [
                for (final d in casas.sublist(w, w + 7))
                  Expanded(
                    child: Clicavel(
                      rotulo: dataLonga(d),
                      marcado: d.compareTo(a) >= 0 && d.compareTo(z) <= 0,
                      aoTocar: () => _dia(d),
                      raio: 12,
                      construtor: (_, q) {
                        final ponta = d == a || d == z, dentro = d.compareTo(a) > 0 && d.compareTo(z) < 0;
                        return Container(
                          height: 38,
                          alignment: Alignment.center,
                          margin: const EdgeInsets.all(1),
                          decoration: BoxDecoration(
                            color: ponta
                                ? tintaForte
                                : (dentro || q.apontado ? const Color.fromRGBO(22, 24, 29, .07) : null),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Txt(
                            '${diaDo(d)}',
                            14.5,
                            peso: ponta || d == Agora.hoje ? 700 : 500,
                            iguais: true,
                            cor: ponta
                                ? branco
                                : d == Agora.hoje
                                ? const Color(0xffc2341d)
                                : d.startsWith(_m)
                                ? tintaForte
                                : const Color(0xff9a9ea9),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 8),
          Row(
            spacing: 6,
            children: [lado(widget.viagem ? 'Ida' : 'Começa', a, false), lado(widget.viagem ? 'Volta' : 'Termina', z, true)],
          ),
          const SizedBox(height: 6),
          _linha('Hora', _q.h != null, (on) => _poe(on ? Quando(a, h: '09:00', df: _q.df, hf: _q.df == null ? '10:00' : '18:00') : Quando(a, df: _q.df)), [
            if (_q.h != null) CampoHora('Hora', _q.h, _hora),
          ]),
          if (_q.h != null)
            _linha(widget.viagem ? 'Hora da volta' : 'Fim', _q.hf != null, (on) => _poe(Quando(a, h: _q.h, df: _q.df, hf: on ? hora((minutos(_q.h) + 60) % 1440) : null)), [
              if (_q.hf != null) CampoHora('Fim', _q.hf, _fim),
            ]),
        ],
      ),
    );
  }

  Widget _linha(String nome, bool on, ValueChanged<bool> aoMudar, List<Widget> campo) => SizedBox(
    height: 40,
    child: Row(
      children: [
        const SizedBox(width: 8),
        Expanded(child: Txt(nome, 14.5, peso: 500, linhas: 1)),
        ...campo,
        const SizedBox(width: 8),
        Interruptor(rotulo: nome, ligado: on, aoMudar: aoMudar, pequeno: true),
      ],
    ),
  );
}

void abreTipos(ControleCalendario c, Rect de, String atual, ValueChanged<String> aoEscolher) {
  final nos = [for (final _ in tiposParaCriar) FocusNode()];
  c.abreFolha(
  Folha(de, rotulo: 'Tipo', largura: 344, (_, fecha) {
    void escolhe(String k) {
      fecha();
      aoEscolher(k);
    }

    return Focus(
      onKeyEvent: (_, ev) {
        // uma letra pula para o tipo que começa com ela
        final l = ev is KeyDownEvent ? ev.character?.toLowerCase() : null;
        if (l == null || !RegExp('[a-z]').hasMatch(l)) return KeyEventResult.ignored;
        final i = tiposParaCriar.indexWhere((t) => t.nome.toLowerCase().startsWith(l));
        if (i >= 0) nos[i].requestFocus();
        return KeyEventResult.handled;
      },
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            for (var i = 0; i < tiposParaCriar.length; i += 2)
              Row(
                children: [
                  for (final (j, t) in tiposParaCriar.skip(i).take(2).indexed)
                    Expanded(
                      child: Clicavel(
                        rotulo: t.nome,
                        marcado: t.chave == atual,
                        raio: 13,
                        focusNode: nos[i + j],
                        aoTocar: () => escolhe(t.chave),
                        construtor: (_, q) => Container(
                          height: 42,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          decoration: BoxDecoration(
                            color: t.chave == atual || q.apontado || q.foco ? const Color.fromRGBO(22, 24, 29, .06) : null,
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: Row(
                            spacing: 9,
                            children: [
                              Container(
                                width: 28,
                                height: 28,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: tonsCartao(t.cor).fundo,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Icone(t.icone, tamanho: 17, cor: tonsCartao(t.cor).tinta),
                              ),
                              Flexible(child: Txt(t.nome, 14, peso: 600, linhas: 1)),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }),
  );
}

void abreRepeticao(ControleCalendario c, Rect de, String d, String? atual, ValueChanged<String> aoEscolher) => c.abreFolha(
  Folha(
    de,
    rotulo: 'Repetição',
    (_, fecha) => LinhasDeMenu(fecha: fecha, [
      for (final (k, nome) in repeticoes(d))
        LinhaDeMenu(nome, null, () => aoEscolher(k), marcado: k == (atual ?? '')),
    ]),
  ),
);

/// Os calendários em que se pode criar.
void abreCalendarios(ControleCalendario c, Rect de, String atual, ValueChanged<String> aoEscolher) => c.abreFolha(
  Folha(
    de,
    rotulo: 'Calendário',
    (_, fecha) => LinhasDeMenu(fecha: fecha, [
      for (final k in c.loja.calendarios)
        if (k.origem == Origem.base)
          LinhaDeMenu(k.nome, Icones.agendaCal, () => aoEscolher(k.id), marcado: k.id == atual, corIcone: tonsCartao(k.cor).cheia),
    ]),
  ),
);

void abreObras(ControleCalendario c, Rect de, ValueChanged<Titulo> aoEscolher) => c.abreFolha(
  Folha(
    de,
    rotulo: 'Filme',
    largura: 312,
    (_, fecha) => _Obras(c, (o) {
      fecha();
      aoEscolher(o);
    }),
  ),
);

class _Obras extends StatefulWidget {
  const _Obras(this.c, this.aoEscolher);
  final ControleCalendario c;
  final ValueChanged<Titulo> aoEscolher;
  @override
  State<_Obras> createState() => _ObrasState();
}

class _ObrasState extends State<_Obras> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final l = [
      for (final o in widget.c.loja.obras!.obras)
        if (o.tipo.name == 'filme' && o.titulo.toLowerCase().contains(_q.toLowerCase())) o,
    ].take(40).toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: SizedBox(
            height: 28,
            child: CampoTexto(
              rotulo: 'Buscar filme',
              dica: 'Buscar',
              autofocus: true,
              estilo: figtree(14.5, peso: 500),
              aoMudar: (t) => setState(() => _q = t),
              aoEnviar: (_) => l.isEmpty ? null : widget.aoEscolher(l.first),
            ),
          ),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 290),
          child: ListView.builder(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
            itemCount: l.length,
            itemExtent: 58,
            itemBuilder: (_, i) => Clicavel(
              rotulo: l[i].titulo,
              raio: 12,
              escala: 1,
              aoTocar: () => widget.aoEscolher(l[i]),
              construtor: (_, q) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: q.apontado || q.foco ? const Color.fromRGBO(22, 24, 29, .06) : null,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  spacing: 11,
                  children: [
                    SizedBox(width: 32, height: 46, child: Capa(l[i], raio: 7, fonte: 6)),
                    Expanded(child: Txt(l[i].titulo, 14.5, peso: 600, linhas: 1)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
