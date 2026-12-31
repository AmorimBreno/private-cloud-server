import 'dart:math' as math;

/// Onde uma obra está na leitura.
enum Situacao { andamento, fila, fim }

/// Um livro ou mangá da estante. Não muda: quem guarda os dados cria outra
/// com [copia] e entrega a lista nova.
class Obra {
  const Obra({
    required this.id,
    required this.titulo,
    required this.autor,
    this.ano,
    this.manga = false,
    this.volumes,
    required this.paginas,
    this.volumeAtual = 1,
    this.pagina = 0,
    this.situacao = Situacao.fila,
    this.nota = 0,
    this.terminadaEm,
    required this.cor,
    this.cores,
    this.altura = .88,
    this.grossura,
    this.grossuras,
    this.lembra,
  });

  factory Obra.json(Map<String, dynamic> j) {
    final em = j['em'] as Map, esp = j['esp'];
    return Obra(
      id: j['id'] as String,
      titulo: j['titulo'] as String,
      autor: j['autor'] as String,
      ano: j['ano'] as int?,
      manga: j['tipo'] == 'manga',
      volumes: j['vols'] as int?,
      paginas: j['pag'] as int,
      volumeAtual: em['v'] as int? ?? 1,
      pagina: em['p'] as int,
      situacao: Situacao.values.byName(j['status'] as String),
      nota: j['nota'] as int? ?? 0,
      terminadaEm: j['fim'] == null ? null : DateTime.parse(j['fim'] as String),
      cor: _cor(j['cor'] as String),
      cores: (j['cores'] as List?)?.map((c) => _cor(c as String)).toList(),
      altura: (j['alt'] as num).toDouble(),
      grossura: esp is num ? esp.toDouble() : null,
      grossuras: esp is List
          ? [for (final e in esp) (e as num).toDouble()]
          : null,
    );
  }

  final String id;
  final String titulo;
  final String autor;
  final int? ano;
  final bool manga;

  /// Quantos volumes; `null` para livro único.
  final int? volumes;

  /// Páginas do livro ou de cada volume.
  final int paginas;
  final int volumeAtual;
  final int pagina;
  final Situacao situacao;

  /// De 0 (sem nota) a 5.
  final int nota;
  final DateTime? terminadaEm;

  /// Cor em 0xRRGGBB.
  final int cor;

  /// Cor de cada volume, quando muda.
  final List<int>? cores;

  /// Altura em relação ao livro mais alto da estante (0 a 1).
  final double altura;

  /// Grossura da lombada em relação à altura; sem ela, sai das páginas.
  final double? grossura;
  final List<double>? grossuras;

  /// Página em que cada volume ficou, para voltar a ele de onde parou.
  final Map<int, int>? lembra;

  bool get terminada => situacao == Situacao.fim;
  bool get lendo => situacao == Situacao.andamento;

  double espessura(int volume) {
    final e = grossuras;
    if (e != null) {
      final v = volume == 0 ? volumeAtual : volume;
      return e[v.clamp(1, e.length) - 1];
    }
    if (grossura != null) return grossura!;
    if (manga) return .115;
    return math.min(.5, ((.085 + paginas / 704 * .1) * 1000).round() / 1000);
  }

  int corDo(int volume) {
    final c = cores;
    return c != null && volume > 0 && volume <= c.length ? c[volume - 1] : cor;
  }

  Obra copia({
    int? volumeAtual,
    int? pagina,
    Situacao? situacao,
    int? nota,
    DateTime? terminadaEm,
    Map<int, int>? lembra,
  }) => Obra(
    id: id,
    titulo: titulo,
    autor: autor,
    ano: ano,
    manga: manga,
    volumes: volumes,
    paginas: paginas,
    volumeAtual: volumeAtual ?? this.volumeAtual,
    pagina: pagina ?? this.pagina,
    situacao: situacao ?? this.situacao,
    nota: nota ?? this.nota,
    terminadaEm: (situacao ?? this.situacao) == Situacao.fim
        ? terminadaEm ?? this.terminadaEm
        : null,
    cor: cor,
    cores: cores,
    altura: altura,
    grossura: grossura,
    grossuras: grossuras,
    lembra: lembra ?? this.lembra,
  );

  /// Parou na página [p]. A última página termina o volume ou a obra.
  Obra naPagina(int p, DateTime hoje) {
    p = math.max(0, p);
    if (p < paginas) return copia(pagina: p, situacao: Situacao.andamento);
    final n = volumes;
    if (n != null && volumeAtual < n) {
      return copia(
        volumeAtual: volumeAtual + 1,
        pagina: 0,
        situacao: Situacao.andamento,
      );
    }
    return terminadaAgora(hoje);
  }

  /// Troca de volume e volta à página em que ele ficou.
  Obra noVolume(int v) {
    final m = {...?lembra, if (lendo && pagina < paginas) volumeAtual: pagina};
    return copia(
      volumeAtual: v,
      pagina: m[v] ?? 0,
      situacao: Situacao.andamento,
      lembra: m,
    );
  }

  Obra terminadaAgora(DateTime hoje) => copia(
    volumeAtual: volumes ?? volumeAtual,
    pagina: paginas,
    situacao: Situacao.fim,
    terminadaEm: hoje,
  );

  Obra naSituacao(Situacao s, DateTime hoje) =>
      s == Situacao.fim ? terminadaAgora(hoje) : copia(situacao: s);

  /// Mesma leitura, sem olhar a nota.
  bool mesmaLeitura(Obra o) =>
      volumeAtual == o.volumeAtual &&
      pagina == o.pagina &&
      situacao == o.situacao;

  static int _cor(String h) => int.parse(h.substring(1), radix: 16);
}

/// Mistura duas cores 0xRRGGBB como `color-mix` em sRGB.
int misturaCor(int a, int b, double t) {
  int c(int d) {
    final x = (a >> d) & 255, y = (b >> d) & 255;
    return (x + (y - x) * t + .5).floor() << d;
  }

  return c(16) | c(8) | c(0);
}

/// Claridade de 0 a 1.
double luzDaCor(int c) =>
    (((c >> 16) & 255) * .3 + ((c >> 8) & 255) * .59 + (c & 255) * .11) / 255;

/// A cor da fita que marca a página.
int corDaFita(int c) {
  final l = luzDaCor(c);
  return l > .6
      ? misturaCor(c, 0x281a12, .42)
      : l < .15
      ? misturaCor(c, 0x96282e, .8)
      : misturaCor(c, 0, .08);
}
