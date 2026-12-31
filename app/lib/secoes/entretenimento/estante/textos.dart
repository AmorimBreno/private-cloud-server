import '../../../cena/geral.dart';
import '../../../cena/obra.dart';

String nomeDoTrecho(Secao s) => switch (s) {
  Secao.andamento => 'Lendo',
  Secao.fila => 'Na fila',
  Secao.fim => 'Terminados',
  Secao.vazia => '',
};

/// O nome da estante com o filtro ligado.
String nomeDaEstante(FiltroEstante f) => switch (f) {
  FiltroEstante.tudo => 'Estante',
  FiltroEstante.livros => 'Livros',
  FiltroEstante.mangas => 'Mangás',
};

const _meses = [
  'jan', 'fev', 'mar', 'abr', 'mai', 'jun', //
  'jul', 'ago', 'set', 'out', 'nov', 'dez',
];

/// "12 mar", com o ano quando não é o de [hoje].
String dataCurta(DateTime d, DateTime hoje) =>
    '${d.day} ${_meses[d.month - 1]}'
    '${d.year == hoje.year ? '' : ' ${d.year}'}';

String situacaoDe(Obra o, int volume, DateTime hoje) {
  if (o.terminada) {
    final d = o.terminadaEm;
    return d == null ? 'Terminado' : 'Terminado em ${dataCurta(d, hoje)}';
  }
  if (volume > 0) {
    if (volume < o.volumeAtual) return 'Lido';
    if (volume > o.volumeAtual) return o.lendo ? 'Falta ler' : 'Na fila';
    return 'pág. ${o.pagina}';
  }
  return o.lendo ? 'pág. ${o.pagina} de ${o.paginas}' : '${o.paginas} páginas';
}

String rotuloDe(Corpo c) {
  final o = c.obra;
  if (o == null) return c.enfeite!.rotulo;
  return '${o.titulo}${c.volume > 0 ? ', volume ${c.volume}' : ''}, '
      '${situacaoDe(o, c.volume, DateTime.now())}';
}
