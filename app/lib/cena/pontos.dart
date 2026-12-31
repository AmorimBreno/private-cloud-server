import 'enfeite_contrato.dart';
import 'obra.dart';

/// Onde uma coisa está na estante inteira, na tela dela.
class Ponto {
  const Ponto(this.i, this.x, this.y, this.a, this.z);
  Ponto.json(Map<String, dynamic> j)
    : this(
        j['i'] as int,
        (j['x'] as num).toDouble(),
        (j['y'] as num).toDouble(),
        (j['a'] as num).toDouble(),
        (j['z'] as num).toDouble(),
      );
  final int i;
  final double x, y, a, z;
}

class PontoLinha {
  const PontoLinha(this.y, this.x0, this.x1);
  final double y, x0, x1;
}

/// A fotografia da estante inteira de onde a câmera sai no mergulho.
class Pontos {
  const Pontos(this.itens, this.linhas, this.horizonte, this.borda);
  final Map<String, Ponto> itens;
  final Map<int, PontoLinha> linhas;
  final double horizonte;
  final double borda;
}

/// Um livro ou enfeite em uma prateleira, com o vão que o separa do anterior.
class LugarFila {
  const LugarFila.livro(Obra this.obra, this.volume, this.vao)
    : chave = null,
      enfeite = null,
      w = 0,
      h = 0;
  const LugarFila.enfeite(
    String this.chave,
    this.enfeite,
    this.w,
    this.h,
    this.vao,
  ) : obra = null,
      volume = 0;
  final Obra? obra;
  final int volume;
  final String? chave;
  final Enfeite? enfeite;
  final double w, h, vao;
}

class Fileira {
  const Fileira(this.i, this.lugares, this.fim);
  final int i;
  final List<LugarFila> lugares;

  /// Do último lugar até a ponta do tampo.
  final double fim;
}

/// Quem mora em cada prateleira, em que ordem e com que vão.
class Fileiras {
  const Fileiras(this.escala, this.linhas, this.soltos);
  final double escala;
  final List<Fileira> linhas;

  /// Enfeites em prateleiras sem livro: só aparecem durante o mergulho.
  final List<LugarFila> soltos;
}
