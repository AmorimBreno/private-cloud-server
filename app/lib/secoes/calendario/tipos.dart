import 'package:flutter/painting.dart';

import '../../comum/icones.dart';

/// O que um campo do evento guarda.
enum TipoCampo { texto, hora, numero, real, caixa, link, pessoas, obra, postit }

class Campo {
  const Campo(this.chave, this.nome, [this.tipo = TipoCampo.texto, this.dica = '']);
  final String chave, nome, dica;
  final TipoCampo tipo;
}

/// Um tipo de evento: como nasce, o que guarda e a cor de fábrica.
class TipoEvento {
  const TipoEvento(
    this.chave,
    this.nome,
    this.cor,
    this.icone, {
    this.dura,
    this.dia = false,
    this.feito = false,
    this.fora = false,
    this.campos = const [],
  });
  final String chave, nome, cor;
  final DadoIcone icone;

  /// Minutos de quem nasce com hora. Nulo: não diz (conta como 60).
  final int? dura;

  /// Nasce o dia inteiro.
  final bool dia;

  /// Dá para concluir.
  final bool feito;

  /// Não nasce de uma página: vem do Entretenimento ou da lista de feriados.
  final bool fora;
  final List<Campo> campos;
}

const _local = Campo('local', 'Local');
const _pessoas = Campo('pessoas', 'Pessoas', TipoCampo.pessoas);
const _postit = Campo('postit', 'Cor', TipoCampo.postit);

const _lista = <TipoEvento>[
  TipoEvento('evento', 'Evento', 'azul', Icones.tipoEvento, dura: 60, campos: [
    _local, _pessoas, Campo('link', 'Link', TipoCampo.link), //
  ]),
  TipoEvento('lembrete', 'Lembrete', 'amarelo', Icones.tipoLembrete, dura: 0, feito: true, campos: [_postit]),
  TipoEvento('compras', 'Lista de compras', 'verde', Icones.tipoCompras, dia: true, feito: true, campos: [_postit]),
  TipoEvento('reuniao', 'Reunião', 'turquesa', Icones.tipoReuniao, dura: 45, campos: [
    _pessoas, Campo('link', 'Link da chamada', TipoCampo.link), _local, //
  ]),
  TipoEvento('viagem', 'Viagem', 'azul', Icones.tipoViagem, dura: 180, campos: [
    Campo('de', 'Saindo de', TipoCampo.texto, 'São Paulo'),
    Campo('deSigla', 'Sigla', TipoCampo.texto, 'GRU'),
    Campo('para', 'Indo para', TipoCampo.texto, 'Recife'),
    Campo('paraSigla', 'Sigla', TipoCampo.texto, 'REC'),
    Campo('chega', 'Chegada da ida', TipoCampo.hora),
    Campo('voo', 'Voo da ida'),
    Campo('assento', 'Assento da ida'),
    Campo('portao', 'Portão da ida'),
    Campo('voltaChega', 'Chegada da volta', TipoCampo.hora),
    Campo('vooVolta', 'Voo da volta'),
    Campo('assentoVolta', 'Assento da volta'),
    Campo('portaoVolta', 'Portão da volta'),
    Campo('localizador', 'Localizador'),
  ]),
  TipoEvento('filme', 'Filme', 'coral', Icones.tipoFilme, dura: 130, feito: true, campos: [
    Campo('obra', 'Filme', TipoCampo.obra),
    Campo('local', 'Cinema'),
    Campo('sala', 'Sala'),
    Campo('lugar', 'Poltrona'),
    Campo('formato', 'Formato', TipoCampo.texto, 'Legendado'),
  ]),
  TipoEvento('show', 'Show', 'lilas', Icones.tipoShow, dura: 180, campos: [
    Campo('artista', 'Artista'),
    _local,
    Campo('portoes', 'Abertura dos portões', TipoCampo.hora),
    Campo('setor', 'Setor'),
  ]),
  TipoEvento('restaurante', 'Restaurante', 'coral', Icones.tipoRestaurante, dura: 100, campos: [
    Campo('local', 'Endereço'),
    Campo('mesa', 'Mesa para', TipoCampo.numero),
    Campo('nomeReserva', 'Reserva em nome de'),
    _pessoas,
  ]),
  TipoEvento('aniversario', 'Aniversário', 'rosa', Icones.tipoAniversario, dia: true, campos: [
    Campo('nasceu', 'Ano em que nasceu', TipoCampo.numero),
    Campo('presente', 'Ideia de presente'),
  ]),
  TipoEvento('treino', 'Treino', 'verde', Icones.tipoTreino, dura: 50, feito: true, campos: [
    Campo('km', 'Distância (km)', TipoCampo.numero),
    Campo('ritmo', 'Ritmo', TipoCampo.texto, '5:40 /km'),
    _local,
  ]),
  TipoEvento('prazo', 'Prazo', 'amarelo', Icones.tipoPrazo, dia: true, feito: true, campos: [
    Campo('link', 'Onde entregar', TipoCampo.link), //
  ]),
  TipoEvento('conta', 'Conta', 'verde', Icones.tipoConta, dia: true, feito: true, campos: [
    Campo('valor', 'Valor', TipoCampo.real),
    Campo('codigo', 'Código para pagar'),
  ]),
  TipoEvento('consulta', 'Consulta', 'turquesa', Icones.tipoConsulta, dura: 50, campos: [
    Campo('quem', 'Com quem'),
    Campo('local', 'Endereço'),
    Campo('levar', 'Levar'),
  ]),
  TipoEvento('encomenda', 'Encomenda', 'creme', Icones.tipoEncomenda, dia: true, feito: true, campos: [
    Campo('loja', 'Loja'),
    Campo('rastreio', 'Rastreio'),
    Campo('etapa', 'Etapa (1 a 4)', TipoCampo.numero),
  ]),
  TipoEvento('lancamento', 'Lançamento', 'grafite', Icones.tipoLancamento, dia: true, fora: true),
  TipoEvento('feriado', 'Feriado', 'grafite', Icones.tipoFeriado, dia: true, fora: true),
];

final Map<String, TipoEvento> tiposEvento = {for (final t in _lista) t.chave: t};

/// Os que a pessoa pode criar, na ordem do menu.
final List<TipoEvento> tiposParaCriar = [for (final t in _lista) if (!t.fora) t];

TipoEvento tipoEvento(String? k) => tiposEvento[k] ?? tiposEvento['evento']!;

// ---- cores

const coresNota = <String, Color>{
  'grafite': Color(0xff343842),
  'azul': Color(0xff4f86de),
  'turquesa': Color(0xff2f9f9b),
  'verde': Color(0xff3f9d6c),
  'amarelo': Color(0xffeab42c),
  'coral': Color(0xffe0634f),
  'rosa': Color(0xffde6f9a),
  'lilas': Color(0xff8d72cf),
  'creme': Color(0xffe6dcc8),
};
const nomesCor = <String, String>{
  'grafite': 'Grafite',
  'azul': 'Azul',
  'turquesa': 'Turquesa',
  'verde': 'Verde',
  'amarelo': 'Amarelo',
  'coral': 'Coral',
  'rosa': 'Rosa',
  'lilas': 'Lilás',
  'creme': 'Creme',
};
const coresPostit = <String, Color>{
  'amarelo': Color(0xfffbeeb0),
  'rosa': Color(0xfffbd9e3),
  'azul': Color(0xffd6e6fb),
  'verde': Color(0xffd5efdc),
  'lilas': Color(0xffe5dcf8),
  'branco': Color(0xffffffff),
};

/// A cor cheia, o fundo pastel do cartão, o meio-tom e a tinta que se lê nele.
class Tons {
  const Tons(this.cheia, this.fundo, this.meio, this.tinta);
  final Color cheia, fundo, meio, tinta;
}

Color _nevoa(Color a, Color b, double k) {
  int c(double x, double y) => ((x * 255).round() + ((y - x) * 255) * k + .5).floor();
  return Color.fromARGB(255, c(a.r, b.r), c(a.g, b.g), c(a.b, b.b));
}

Color _daChave(String? k) {
  final c = coresNota[k];
  if (c != null) return c;
  if (k != null && RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(k)) {
    return Color(0xff000000 | int.parse(k.substring(1), radix: 16));
  }
  return coresNota['azul']!;
}

final _tons = <String?, Tons>{};
Tons tonsDaCor(String? k) => _tons[k] ??= () {
  final c = _daChave(k);
  final forte = k == 'amarelo' || k == 'creme' ? .62 : .42;
  return Tons(
    c,
    _nevoa(c, const Color(0xffffffff), .82),
    _nevoa(c, const Color(0xffffffff), .62),
    _nevoa(c, const Color(0xff10121c), forte),
  );
}();
