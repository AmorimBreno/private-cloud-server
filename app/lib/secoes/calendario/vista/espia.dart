import 'package:flutter/widgets.dart';

import '../cartoes/base.dart';
import '../cartoes/cartao.dart';
import 'campos.dart';
import 'controle.dart';
import 'escolhe.dart';
import 'folha.dart';
import 'pecas.dart';

/// Espiar um evento: o cartão cheio e, embaixo, o que se muda sem sair dali.
class Espia extends StatefulWidget {
  const Espia(this.c, this.id, {super.key, this.largo = false});
  final ControleCalendario c;
  final String id;
  final bool largo;
  @override
  State<Espia> createState() => _EspiaState();
}

class _EspiaState extends State<Espia> {
  late String _id = widget.id;
  Evento? _e;
  bool _edita = false;
  ControleCalendario get c => widget.c;

  @override
  void initState() {
    super.initState();
    _e = c.loja.evento(_id);
    c.loja.addListener(_muda);
  }

  @override
  void dispose() {
    c.loja.removeListener(_muda);
    super.dispose();
  }

  void _muda() => setState(() => _e = c.loja.evento(_id) ?? _e);

  void _faz(Evento? n) {
    if (n != null) _id = n.id;
    _muda();
  }

  @override
  Widget build(BuildContext context) {
    final e = _e;
    if (e == null) return const SizedBox();
    final liga = Ligacoes.de(context), p = e.pagina;
    final cal = c.loja.calendario(e.cal), texto = c.loja.texto(e);
    final q = p == null
        ? Quando(e.d)
        : e.ocor == null
        ? Quando.le(_cru(p)) ?? Quando(e.d)
        : Quando(e.d, h: e.h, df: e.df, hf: e.hf);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: Cartao(e, c.loja, Tamanho.cheio, vivo: !widget.largo),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (p != null) ...[
                _linha(
                  Icones.calendario,
                  quandoInteiro(q.d, q.h, q.df, q.hf),
                  (de) => abreData(
                    c,
                    de,
                    q,
                    viagem: e.tipo == 'viagem',
                    (n) => _faz(c.loja.muda(_e!, d: n.d, h: n.h, df: n.df, hf: n.hf)),
                  ),
                ),
                if (e.tipo != 'viagem' && e.tipo != 'aniversario')
                  _linha(
                    Icones.denovo,
                    repeteTexto(e.rep, e.d),
                    (de) => abreRepeticao(c, de, e.d, e.rep, (k) => _faz(c.loja.repete(_e!, k))),
                  ),
                Row(
                  children: [
                    Expanded(
                      child: _linha(
                        e.t.icone,
                        e.t.nome,
                        (de) => abreTipos(c, de, e.tipo, (k) => _faz(c.loja.muda(_e!, tipo: k))),
                      ),
                    ),
                    if (cal != null)
                      Expanded(
                        child: _linha(
                          Icones.agendaCal,
                          cal.nome,
                          cor: tonsCartao(cal.cor).cheia,
                          (de) => abreCalendarios(c, de, cal.id, (k) => _faz(c.loja.muda(_e!, base: k))),
                        ),
                      ),
                  ],
                ),
                if (texto.isNotEmpty && !_edita && e.tipo != 'lembrete')
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
                    child: Txt(texto, 14, linha: 20, cor: const Color(0xff41464f), linhas: 3),
                  ),
                if (_edita) ...[
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 6, horizontal: 10),
                    child: SizedBox(height: 1, child: ColoredBox(color: Cores.linha)),
                  ),
                  LinhaDeCampo(
                    Icones.agendaNome,
                    child: CampoSolto(
                      rotulo: 'Nome',
                      dica: 'Nome',
                      autofocus: true,
                      valor: p.tituloCru,
                      aoMudar: (t) => _faz(c.loja.muda(_e!, titulo: '$t')),
                      aoEnviar: () => setState(() => _edita = false),
                    ),
                  ),
                  CamposDoTipo(
                    c,
                    e.t,
                    e.ev,
                    aoMudar: (m) => _faz(c.loja.muda(_e!, ev: m)),
                    aoEnviar: () => setState(() => _edita = false),
                  ),
                ],
                const SizedBox(height: 4),
                Row(
                  children: [
                    if (e.tipo == 'compras')
                      BotaoRedondo(
                        e.feito ? 'Marcar como não feito' : 'Concluir',
                        Icones.certo,
                        () => _faz(c.loja.conclui(e)),
                        tamanho: 18,
                        fundo: e.feito ? .1 : 0,
                      ),
                    BotaoRedondo(
                      _edita ? 'Pronto' : 'Editar',
                      _edita ? Icones.certo : Icones.agendaLapis,
                      () => setState(() => _edita = !_edita),
                      tamanho: 18,
                    ),
                    Builder(
                      builder: (b) => BotaoRedondo('Cor', Icones.agendaCor, () => abreCores(c, e, retanguloDe(b)), tamanho: 18),
                    ),
                    BotaoRedondo('Apagar', Icones.lixo2, () => c.apaga(e, comNome: true), tamanho: 18),
                    const Spacer(),
                    if (c.aoAbrirPagina != null) BotaoTexto('Abrir a página', () => c.abre(e)),
                  ],
                ),
              ] else if (e.obra != null && liga?.aoAbrirObra != null)
                Align(
                  alignment: Alignment.centerRight,
                  child: BotaoTexto('Ver em Entretenimento', () => liga!.aoAbrirObra!(e.obra!.id)),
                ),
            ],
          ),
        ),
      ],
    );
  }

  static Object? _cru(Pagina p) =>
      p.corpo['quando'] ?? p.props.values.where((v) => Quando.le(v) != null).firstOrNull;

  Widget _linha(DadoIcone icone, String texto, void Function(Rect) aoTocar, {Color? cor}) => Builder(
    builder: (b) => Clicavel(
      rotulo: texto,
      raio: 12,
      escala: 1,
      aoTocar: () => aoTocar(retanguloDe(b)),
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
    ),
  );
}
