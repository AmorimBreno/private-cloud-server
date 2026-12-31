import 'package:flutter_test/flutter_test.dart';
import 'package:meu_drive/dados/entretenimento.dart';
import 'package:meu_drive/nucleo/nucleo.dart';
import 'package:meu_drive/nucleo/nucleo_falso.dart';
import 'package:meu_drive/secoes/entretenimento/exemplos.dart';

Future<LojaEntretenimento> _nova(Nucleo n) async {
  final l = LojaEntretenimento(n, agora: () => hojeDosExemplos);
  await l.carrega();
  return l;
}

void main() {
  test('o corpo guarda tudo, ida e volta', () {
    for (final o in exemplosDeObras()) {
      expect(o.copia().corpo, o.corpo, reason: o.id);
    }
  });

  test('progresso, volume, fim, nota e aviso ficam guardados', () async {
    final n = NucleoFalso();
    await gravaExemplos(n);
    final l = await _nova(n), ouviu = <(String, Que)>[];
    l.ouve((id, q) => ouviu.add((id, q)));
    expect(l.lista([TipoObra.anime], [Estado.andamento]).first.id, 'frieren');
    l.avanca('frieren');
    l.episodio('frieren', 2, 10);
    l.pagina('berserk', 90);
    l.volume('berserk', 5);
    l.volume('berserk', 3);
    l.nota('dracula', 4);
    l.avisar('garagem', false);
    expect(ouviu.first, ('frieren', Que.progresso));
    expect(ouviu, contains(('frieren', Que.fim)));
    expect(l.get('frieren')!.fim, hojeDosExemplos);
    await l.guardado();
    final m = await _nova(n);
    expect(m.get('frieren')!.estado, Estado.fim);
    expect((m.get('berserk')!.v, m.get('berserk')!.p), (3, 90));
    expect(m.get('dracula')!.nota, 4);
    expect(m.get('garagem')!.avisar, isFalse);
    l.pagina('berserk', 240);
    expect((l.get('berserk')!.v, l.get('berserk')!.p), (4, 0));
    final antes = m.obras.map((o) => o.id).toList();
    m.ordena([antes[3], antes[0]]);
    expect(m.obras.first.id, antes[3]);
    m.remove('dracula');
    await m.guardado();
    expect(await n.documentos.le('obras', 'dracula'), isNull);
    // a primeira loja soube pela porta do disco
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(l.get('dracula'), isNull);
    l.dispose();
    m.dispose();
  });

  test('corpo estranho não derruba a tela', () {
    final o = Titulo.doCorpo('x', {'tipo': 'serie', 'temps': [], 'em': {'t': 9, 'e': 'a'}, 'autor': ['A', 'B']});
    expect((o.pct, o.seguinte, o.parada, o.autor), (0, null, 'Não comecei', 'A, B'));
    final p = Titulo.doCorpo('y', {});
    expect((p.titulo, p.pct, p.parada), ('Sem título', 0, 'Livro'));
  });

  test('a arrumação da estante espera, grava uma vez e volta', () async {
    final n = NucleoFalso(), l = LojaEntretenimento(n);
    await l.carrega();
    expect(await l.leEstante(), isNull);
    for (var i = 0; i < 20; i++) {
      l.guardaEstante({'seq': i});
    }
    expect(await n.documentos.le(Colecoes.ajustes, 'estante'), isNull);
    await l.guardado();
    l.dispose();
    final m = LojaEntretenimento(n);
    expect((await m.leEstante())!['seq'], 19);
    // fechar no meio da espera não perde a última
    m
      ..guardaEstante({'seq': 20})
      ..dispose();
    await Future<void>.delayed(Duration.zero);
    expect((await n.documentos.le(Colecoes.ajustes, 'estante'))!.corpo['seq'], 20);
  });
}
