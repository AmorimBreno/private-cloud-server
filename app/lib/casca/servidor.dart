import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// De onde vem o cartão do servidor. Quem liga o app ao servidor implementa.
typedef FonteServidor = ValueListenable<EstadoServidor>;

/// O que o cartão do servidor mostra.
@immutable
class EstadoServidor {
  const EstadoServidor({
    this.nome = 'Notebook de casa',
    this.sinal = 0,
    this.usadoGb,
    this.totalGb,
    this.arquivosGb = 0,
    this.anotacoesGb = 0,
    this.entretenimentoGb = 0,
    this.arquivos = 0,
    this.anotacoes = 0,
    this.mangas = 0,
    this.animes = 0,
    this.filmes = 0,
    this.series = 0,
    this.titulos,
  });

  /// Sem servidor e sem nada guardado de antes.
  static const desligado = EstadoServidor();

  final String nome;

  /// Força do Wi-Fi do servidor, 0 a 100. Zero é não conectado.
  final int sinal;

  /// Nulos enquanto nunca se falou com o servidor. Depois disso, sem conexão
  /// valem os últimos números conhecidos.
  final double? usadoGb;
  final double? totalGb;
  final double arquivosGb, anotacoesGb, entretenimentoGb;
  final int arquivos, anotacoes;
  final int mangas, animes, filmes, series;

  /// Total do Entretenimento. Nulo: a soma dos quatro tipos.
  final int? titulos;

  bool get conectado => sinal > 0;

  /// O mesmo servidor com a conexão que se sabe agora.
  EstadoServidor ligado(bool sim) => EstadoServidor(
    nome: nome,
    sinal: sim ? math.max(sinal, 90) : 0,
    usadoGb: usadoGb,
    totalGb: totalGb,
    arquivosGb: arquivosGb,
    anotacoesGb: anotacoesGb,
    entretenimentoGb: entretenimentoGb,
    arquivos: arquivos,
    anotacoes: anotacoes,
    mangas: mangas,
    animes: animes,
    filmes: filmes,
    series: series,
    titulos: titulos,
  );
  int get barras => sinal >= 90
      ? 3
      : sinal >= 40
      ? 2
      : sinal > 0
      ? 1
      : 0;

  /// 0 a 100.
  double get ocupado {
    final u = usadoGb, t = totalGb;
    return u == null || t == null || t <= 0 ? 0 : (u / t * 100).clamp(0, 100);
  }

  String get usadoTexto => usadoGb == null ? '–' : '${usadoGb!.round()}';
  String get totalTexto => totalGb == null ? '–' : '${totalGb!.round()}';

  /// Reparte [n] casinhas entre arquivos (0), anotações (1) e entretenimento
  /// (2) na proporção do espaço de cada um; o que sobra é disco livre.
  List<int> casas(int n) {
    final d = ocupado;
    final total = d > 0 ? (d / 100 * n).round().clamp(1, n) : 0;
    final gb = [arquivosGb, anotacoesGb, entretenimentoGb];
    final soma = gb.fold(0.0, (a, b) => a + b);
    if (total == 0 || soma <= 0) return const [];
    final parte = [for (final g in gb) g / soma];
    final conta = [0, 0, 0];
    // Quem ocupa algo aparece ao menos uma vez, do maior para o menor.
    final ordem = [0, 1, 2]..sort((a, b) => parte[b].compareTo(parte[a]));
    var resto = total;
    for (final i in ordem) {
      if (resto == 0 || parte[i] == 0) break;
      conta[i] = 1;
      resto--;
    }
    while (resto-- > 0) {
      var melhor = 0;
      var falta = double.negativeInfinity;
      for (var i = 0; i < 3; i++) {
        final x = parte[i] * total - conta[i];
        if (x > falta) {
          falta = x;
          melhor = i;
        }
      }
      conta[melhor]++;
    }
    return [
      for (var i = 0; i < 3; i++)
        for (var q = 0; q < conta[i]; q++) i,
    ];
  }

  static String gb(double v) => v >= 10
      ? '${v.round()} GB'
      : '${v.toStringAsFixed(1).replaceAll('.', ',')} GB';

  static String milhar(int n) {
    final s = '$n';
    return [
      for (var i = 0; i < s.length; i++)
        '${i > 0 && (s.length - i) % 3 == 0 ? '.' : ''}${s[i]}',
    ].join();
  }
}
