import 'package:flutter/widgets.dart';

import 'base.dart';
import 'bilhetes.dart';
import 'blocos.dart';
import 'cheios.dart';
import 'ingressos.dart';
import 'linhas.dart';
import 'objetos.dart';

export 'base.dart' show Ligacoes, PonteiroPreso;
export 'linhas.dart' show Pedaco;

/// `linha` no mês, `bloco` na grade de horas (ocupa a altura que recebe) e
/// `cheio` na agenda, na busca e na janelinha.
enum Tamanho { linha, bloco, cheio }

/// O cartão de um evento, com o desenho do tipo dele.
class Cartao extends StatelessWidget {
  const Cartao(this.e, this.loja, this.tamanho, {super.key, this.vivo = false, this.pedaco = Pedaco.so});
  final Evento e;
  final LojaCalendario loja;
  final Tamanho tamanho;

  /// Acabou de se abrir: o desenho faz a entrada dele.
  final bool vivo;
  final Pedaco pedaco;

  @override
  Widget build(BuildContext context) {
    final v = vivo && !calmo(context);
    return switch (tamanho) {
      Tamanho.linha => CartaoLinha(e, loja, pedaco: pedaco),
      Tamanho.bloco => switch (e.tipo) {
        'viagem' => ViagemBloco(e),
        'filme' => FilmeBloco(e, loja),
        'show' => ShowBloco(e),
        'lancamento' => LancamentoBloco(e, loja),
        _ => PapelBloco(e, loja),
      },
      Tamanho.cheio => switch (e.tipo) {
        'viagem' => ViagemCheia(e, vivo: v),
        'filme' => FilmeCheio(e, loja, vivo: v),
        'show' => ShowCheio(e, vivo: v),
        'lancamento' => LancamentoCheio(e, loja),
        'reuniao' => ReuniaoCheia(e, vivo: v),
        'lembrete' => LembreteCheio(e, loja, vivo: v),
        'compras' => ComprasCheio(e, loja, vivo: v),
        'treino' => TreinoCheio(e, loja, vivo: v),
        'feriado' => FeriadoCheio(e),
        'conta' => ContaComCarimbo(e, loja, vivo: v),
        'restaurante' => RestauranteCheio(e, vivo: v),
        'aniversario' => AniversarioCheio(e, vivo: v),
        'prazo' => PrazoCheio(e, loja, vivo: v),
        'encomenda' => EncomendaCheia(e, loja, vivo: v),
        'consulta' => ConsultaCheia(e, vivo: v),
        _ => EventoCheio(e, loja, vivo: v),
      },
    };
  }
}
