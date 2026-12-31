/// A agenda de exemplo do design, para testes e para a cópia de demonstração.
/// Tudo inventado.
library;

import '../../nucleo/nucleo.dart';
import 'evento.dart' show Mapa;

/// O "agora" dos exemplos: terça, 29 de dezembro de 2026, 11h20.
const diaDosExemplos = '2026-12-29';
const minutoDosExemplos = 680;

Mapa _p(String t) => {
  'type': 'paragraph',
  if (t.isNotEmpty) 'content': [{'type': 'text', 'text': t}],
};
Mapa _h(String t) => {'type': 'heading', 'attrs': {'level': 2}, 'content': [{'type': 'text', 'text': t}]};
Mapa _ul(List<String> l) => {
  'type': 'bulletList',
  'content': [for (final t in l) {'type': 'listItem', 'content': [_p(t)]}],
};

/// `+` já feita, `-` por fazer.
Mapa _tarefas(List<String> l) => {
  'type': 'taskList',
  'content': [
    for (final t in l) {'type': 'taskItem', 'attrs': {'checked': t[0] == '+'}, 'content': [_p(t.substring(1))]},
  ],
};

typedef _Linha = (String titulo, String quando, String tipo, Mapa ev, List<Mapa>? doc, Mapa mais);

const _chamada = 'https://exemplo.com/chamada';
final List<_Linha> _agenda = [
  ('Reunião de fechamento', '2026-12-22T10:00/2026-12-22T11:00', 'reuniao', {'pessoas': ['Marina', 'Otávio', 'Lívia']}, [_ul(['Números de dezembro', 'O que fica para janeiro'])], {'feito': true}),
  ('Renovar a carteirinha', '2026-12-26T09:00', 'lembrete', {'postit': 'azul'}, null, {}),
  ('Entrega do relatório', '2026-12-18', 'prazo', {}, [_tarefas(['+Revisar referências', '+Gerar o PDF', '+Enviar'])], {'feito': true}),
  ('Corrida leve', '2026-12-27T07:00/2026-12-27T07:40', 'treino', {'km': 6, 'ritmo': '6:05 /km', 'local': 'Parque'}, null, {'feito': true}),
  ('Alinhamento da semana', '2026-12-28T09:30/2026-12-28T10:15', 'reuniao', {'pessoas': ['Marina', 'Otávio'], 'link': _chamada}, null, {'rep': {'q': 'semana', 'feitos': ['2026-12-28']}}),
  ('Corrida no parque', '2026-12-29T07:00/2026-12-29T07:50', 'treino', {'km': 8, 'ritmo': '5:50 /km', 'local': 'Parque'}, [_p('Leve, sem olhar o relógio.')], {'feito': true}),
  ('Conversa sobre o app', '2026-12-29T10:00/2026-12-29T11:00', 'reuniao', {'pessoas': ['Marina', 'Otávio', 'Lívia', 'Caio'], 'link': _chamada}, [_h('Pauta'), _ul(['Calendário', 'O que mostrar primeiro', 'Datas de janeiro'])], {}),
  ('Ligar para a oficina', '2026-12-29T14:00', 'lembrete', {'postit': 'amarelo'}, [_p('Perguntar da revisão e se abre dia 2.')], {}),
  ('Mercado', '2026-12-29', 'compras', {'postit': 'verde'}, [_tarefas(['+Café', '-Ovos', '-Pão integral', '-Banana', '-Azeite'])], {}),
  ('Última Órbita', '2026-12-29T20:10/2026-12-29T22:20', 'filme', {'obra': 'orbita', 'local': 'Cine Central', 'sala': '4', 'lugar': 'F12', 'formato': 'Legendado'}, null, {}),
  ('Internet', '2026-12-30', 'conta', {'valor': 119.9, 'codigo': '23793.38128 60000.000003 00000.000400 1 00000000011990'}, null, {'rep': {'q': 'mes'}}),
  ('Jantar de fim de ano', '2026-12-30T20:00/2026-12-30T22:30', 'restaurante', {'local': 'Rua das Acácias, 120', 'mesa': 6, 'nomeReserva': 'Marina', 'pessoas': ['Lívia', 'Caio', 'Júlia']}, null, {}),
  ('Fone de ouvido', '2026-12-30', 'encomenda', {'loja': 'Loja de áudio', 'rastreio': 'BR123456789', 'etapa': 3}, null, {}),
  ('Virada', '2026-12-31T21:00/2027-01-01T02:00', 'evento', {'local': 'Casa da Júlia', 'pessoas': ['Júlia', 'Caio']}, [_tarefas(['-Levar gelo', '-Playlist'])], {'cor': 'lilas'}),
  ('Capítulo 3 do TCC', '2027-01-04', 'prazo', {}, [_tarefas(['+Coleta', '+Limpeza dos dados', '-Gráficos', '-Texto', '-Revisão'])], {}),
  ('Dentista', '2027-01-04T15:00/2027-01-04T15:50', 'consulta', {'quem': 'Dra. Helena', 'local': 'Av. Brasil, 900, sala 32', 'levar': 'Exame antigo'}, null, {}),
  ('Planejamento de janeiro', '2027-01-05T09:00/2027-01-05T10:30', 'reuniao', {'pessoas': ['Marina', 'Otávio', 'Lívia'], 'link': _chamada}, null, {}),
  ('Almoço com o Caio', '2027-01-06T12:30/2027-01-06T13:40', 'restaurante', {'local': 'Rua do Porto, 45', 'mesa': 2, 'pessoas': ['Caio']}, null, {}),
  ('Tiros de 400 m', '2027-01-07T06:40/2027-01-07T07:30', 'treino', {'km': 7, 'ritmo': '4:50 /km', 'local': 'Pista'}, null, {}),
  ('Recife', '2027-01-08T08:35/2027-01-15T18:20', 'viagem', {'de': 'São Paulo', 'deSigla': 'GRU', 'para': 'Recife', 'paraSigla': 'REC', 'chega': '11:45', 'voo': 'XY 3310', 'assento': '12A', 'portao': '22', 'voltaChega': '21:40', 'vooVolta': 'XY 3347', 'assentoVolta': '9F', 'portaoVolta': '7', 'localizador': 'K7QX2M'}, [_h('Levar'), _tarefas(['-Protetor solar', '-Carregador', '-Livro']), _h('Lugares'), _ul(['Recife Antigo', 'Olinda', 'Praia dos Carneiros'])], {}),
  ('Noite no Marco Zero', '2027-01-09T21:00/2027-01-10T00:30', 'show', {'artista': 'Banda Maré Alta', 'local': 'Marco Zero, Recife', 'portoes': '19:30', 'setor': 'Pista'}, null, {}),
  ('Comprar presente da mãe', '2027-01-16T10:00', 'lembrete', {'postit': 'rosa'}, null, {}),
  ('Aluguel', '2027-01-05', 'conta', {'valor': 1450}, null, {'rep': {'q': 'mes'}}),
  ('Semana acadêmica', '2027-01-18/2027-01-22', 'evento', {'local': 'Auditório'}, null, {'cor': 'turquesa'}),
  ('Boi de Vidro', '2027-01-23T19:30/2027-01-23T21:30', 'filme', {'obra': 'boi', 'local': 'Cine Central', 'sala': '1', 'lugar': 'H8', 'formato': 'Nacional'}, null, {}),
];
final List<_Linha> _pessoas = [
  for (final (nome, d, nasceu, presente) in const [
    ('Lívia', '2027-01-02', 2001, 'Um caderno de capa dura'),
    ('Mãe', '2027-01-17', 1971, 'Aquele vaso azul'),
    ('Otávio', '2026-12-26', 1996, null),
    ('Caio', '2027-02-11', 2000, null),
  ])
    (nome, d, 'aniversario', {'nasceu': nasceu, 'presente': ?presente}, null, {}),
];

List<MudancaDocumento> exemplosDaAgenda() {
  final r = <MudancaDocumento>[];
  void base(int ordem, String id, String nome, String cor, String coluna, List<_Linha> linhas) {
    final ids = [for (var i = 0; i < linhas.length; i++) '$id-${i.toString().padLeft(2, '0')}'];
    r.add(MudancaDocumento.grava(Colecoes.tabelas, id, {
      'nome': nome,
      'cor': cor,
      'vista': 'tabela',
      'criada': '2026-12-20T00:00:0$ordem',
      'cols': [
        {'id': 'nome', 'nome': 'Nome', 'tipo': 'nome', 'w': 260},
        {'id': 'quando', 'nome': coluna, 'tipo': 'data', 'w': 210},
        {'id': 'tipo', 'nome': 'Tipo de evento', 'tipo': 'evento', 'w': 170},
      ],
      'filtros': <Object?>[],
      'calc': <String, Object?>{},
      'linhas': ids,
    }));
    for (final (i, (titulo, quando, tipo, ev, doc, mais)) in linhas.indexed) {
      r.add(MudancaDocumento.grava(Colecoes.notas, ids[i], {
        'tipo': 'nota',
        'titulo': titulo,
        'base': id,
        'criada': '2026-12-20',
        'props': {'quando': quando, 'tipo': tipo},
        'ev': ev,
        'doc': doc ?? [_p('')],
        ...mais,
      }));
    }
  }

  base(0, 'agenda', 'Agenda', 'azul', 'Quando', _agenda);
  base(1, 'pessoas', 'Aniversários', 'rosa', 'Data', _pessoas);
  return r;
}

Future<void> gravaExemplosDaAgenda(Nucleo nucleo) => nucleo.documentos.lote(exemplosDaAgenda());
