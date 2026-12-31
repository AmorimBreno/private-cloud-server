// As contas de data, de repetição, do texto livre e da loja contra o
// JavaScript original (ver gera.js).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/dados/calendario.dart';
import 'package:meu_drive/nucleo/nucleo.dart';
import 'package:meu_drive/nucleo/nucleo_falso.dart';
import 'package:meu_drive/secoes/calendario/datas.dart';
import 'package:meu_drive/secoes/calendario/entende.dart';
import 'package:meu_drive/secoes/calendario/tipos.dart';

final _j =
    jsonDecode(File(Platform.environment['CONTAS'] ?? 'test/calendario/contas.json').readAsStringSync())
        as Map<String, Object?>;
List<List<Object?>> _t(String k) => [for (final x in _j[k]! as List) (x as List).cast<Object?>()];
String _hex(dynamic c) => '#${(c.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0')}';

List<Object?>? _resumo(Evento? e) => e == null
    ? null
    : [
        e.id, e.tipo, e.titulo, e.d, e.h, e.df, e.hf, e.ini, e.dura, e.cor, e.feito, e.ocor, e.perna, e.idade, //
      ];

void main() {
  setUp(() {
    Agora.diaFixo = '2026-12-29';
    Agora.minutoFixo = 680;
  });

  test('dias, semanas e meses', () {
    for (final x in _t('dias')) {
      final [d as String, n as int, m, s, b as String, e, dom, nome, longa] = x;
      expect([mais(d, n), diaSemana(d), entreDias(d, b), semanaDe(d).first, nomeDoDia(b), dataLonga(b)], [
        m, s, e, dom, nome, longa, //
      ], reason: '$x');
    }
    for (final (i, x) in _t('meses').indexed) {
      final m = x[0]! as String;
      expect([mesMais('2010-03', i), diasNoMes(m), gradeDoMes(m).first, gradeDoMes(m).length, mesMais(m, (-i * 3).remainder(50))], x);
    }
    for (final x in _t('fer')) {
      expect([for (final f in feriados(x[0]! as int)) f.$1], x[1]);
    }
  });

  test('repetição', () {
    for (final x in _t('rep')) {
      final [q as String, d0 as String, a as String, z as String, dias, txt] = x;
      expect(vezes(q, d0, a, z), dias, reason: '$q $d0 $a $z');
      expect(repeteTexto(q, d0), txt);
    }
  });

  test('textos e cores', () {
    for (final x in _t('txt')) {
      final m = x[0]! as int;
      expect([m, duracaoTexto(m), hora(m), horaTexto(hora(m)).isEmpty ? '' : horaTexto(hora(m))], [x[0], x[1], x[2], m == 0 ? '0h' : x[3]]);
    }
    for (final x in _t('real')) {
      expect(reais(x[0]! as num), x[1]);
    }
    for (final x in _t('cor')) {
      final t = tonsDaCor(x[0]! as String), m = x[1]! as Map;
      expect({'cheia': _hex(t.cheia), 'fundo': _hex(t.fundo), 'meio': _hex(t.meio), 'tinta': _hex(t.tinta)}, m, reason: '${x[0]}');
    }
  });

  test('o que se escreve vira data, hora e tipo', () {
    for (final x in _t('entende')) {
      Agora.diaFixo = x[0]! as String;
      final r = entende(x[1]! as String);
      expect(
        [r.titulo, r.d, r.df, r.h, r.hf, r.dia, r.tipo, r.rep, [for (final m in r.marcas) [m.$1, m.$2, m.$3]]],
        x[2],
        reason: '${x[0]} "${x[1]}"',
      );
    }
    for (final x in _t('leHora')) {
      expect(leHora(x[0]! as String), x[1], reason: '${x[0]}');
    }
  });

  test('colunas de quem bate no mesmo horário', () {
    for (final x in _t('colunas')) {
      final evs = [
        for (final e in x[0]! as List)
          Evento(id: e[0] as String, cal: '', tipo: 'evento', titulo: '', d: '2026-12-29', h: '00:00', ini: e[1] as int, dura: e[2] as int, cor: 'azul'),
      ];
      final r = colunasDoDia(evs);
      expect({for (final e in r.entries) e.key: [e.value.$1, e.value.$2]}, {
        for (final e in x[1]! as List) e[0]: [e[1], e[2]],
      });
    }
  });

  test('a loja faz o mesmo que a do design, passo a passo', () async {
    var passos = 0;
    for (final volta in _j['loja']! as List) {
      final n = NucleoFalso();
      Map<String, Object?> tab(String nome, String? cor, bool tipo) => {
        'nome': nome, 'cor': ?cor, 'criada': nome == 'Agenda' ? '1' : nome == 'Pessoas' ? '2' : '3', //
        'cols': [
          {'id': 'nome', 'nome': 'Nome', 'tipo': 'nome'},
          {'id': 'quando', 'nome': 'Quando', 'tipo': 'data'},
          if (tipo) {'id': 'tipo', 'nome': 'Tipo', 'tipo': 'evento'},
        ],
        'linhas': <String>[],
      };
      await n.documentos.lote([
        MudancaDocumento.grava(Colecoes.tabelas, 'agenda', tab('Agenda', 'azul', true)),
        MudancaDocumento.grava(Colecoes.tabelas, 'pessoas', tab('Pessoas', 'rosa', true)),
        MudancaDocumento.grava(Colecoes.tabelas, 'zero', tab('Zero', null, false)),
      ]);
      var k = 0;
      LojaCalendario.idFixo = () => 'n${++k}';
      final c = LojaCalendario(n);
      await c.carrega();
      void Function()? desfaz;
      MudarTodos? todos;
      for (final (i, p) in (volta as List).indexed) {
        if (p == null) continue;
        passos++;
        final [op as String, id as String?, a0, de as String, ate as String, evs as List, depois, pend, prox] = p as List;
        final a = (a0 as Map?)?.cast<String, Object?>() ?? const {};
        final e = id == null ? null : c.entre(de, ate).where((x) => x.id == id).firstOrNull;
        if (id != null) expect(e, isNotNull, reason: '$i $op $id');
        String? s(String q) => a[q] as String?;
        void Function()? volta;
        switch (op) {
          case 'cria':
            c.cria(tipo: s('tipo')!, titulo: s('titulo')!, d: s('d')!, h: s('h'), df: s('df'), hf: s('hf'), ev: (a['ev']! as Map).cast(), base: s('base'), cor: s('cor'), rep: s('rep'));
            todos = null;
          case 'move':
            a['modo'] == 0 ? c.move(e!, s('d')!) : c.move(e!, s('d')!, s('h'));
            todos = c.ultima;
          case 'estica':
            c.estica(e!, a['fim']! as int);
            todos = c.ultima;
          case 'muda':
            c.muda(e!, titulo: s('titulo'), cor: s('cor'), h: s('h'));
            todos = c.ultima;
          case 'tipo':
            c.muda(e!, tipo: s('tipo'));
            todos = null;
          case 'base':
            c.muda(e!, base: s('base'));
            todos = null;
          case 'repete':
            c.repete(e!, s('q')!);
            todos = null;
          case 'conclui':
            c.conclui(e!);
            todos = null;
          case 'apaga':
            volta = c.apaga(e!);
            todos = c.ultima;
          case 'todos':
            todos?.faz();
            todos = null;
          case 'desfaz':
            desfaz?.call();
            todos = null;
        }
        desfaz = volta;
        final aqui = '$i $op $id $a';
        expect([for (final x in c.entre(de, ate)) _resumo(x)], evs, reason: aqui);
        // no design, o que repetia e virou viagem ou aniversário some da
        // janela aberta; aqui ela segue o evento
        final x = c.evento(id);
        if (depois != null || !const {'viagem', 'aniversario'}.contains(x?.tipo)) {
          expect(_resumo(x), depois, reason: aqui);
        }
        expect([for (final x in c.pendentes) x.id], pend, reason: aqui);
        expect(c.proximo?.id, prox, reason: aqui);
      }
      // o que ficou no disco, lido de novo, dá a mesma agenda
      await c.guardado();
      final outra = LojaCalendario(n);
      await outra.carrega();
      expect([for (final x in outra.entre('2026-11-01', '2027-03-31')) _resumo(x)], [
        for (final x in c.entre('2026-11-01', '2027-03-31')) _resumo(x),
      ]);
      c.dispose();
      outra.dispose();
      LojaCalendario.idFixo = null;
    }
    printOnFailure('$passos passos');
    expect(passos, greaterThan(300));
  });
}
