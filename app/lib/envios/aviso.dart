import 'package:flutter/foundation.dart';

import '../casca/aviso_servidor.dart';
import '../dados/conexao.dart';
import '../dados/conflitos.dart';
import '../secoes/arquivos/textos.dart' show data, hora;
import 'conflito.dart';

/// "desde 14:02"; de outro dia, a data.
String desdeQuando(DateTime quando, DateTime agora) {
  final q = quando.toLocal();
  final hoje = q.year == agora.year && q.month == agora.month && q.day == agora.day;
  return 'desde ${hoje ? hora(q) : data(q, agora).toLowerCase()}';
}

/// O que o cartão do servidor mostra no lugar do disco.
class AvisoDaConexao extends ValueNotifier<AvisoServidor?> {
  AvisoDaConexao(this.conexao, this.conflitos) : super(null) {
    conexao.addListener(_le);
    conflitos.addListener(_le);
    _le();
  }
  final LojaConexao conexao;
  final LojaConflitos conflitos;

  void _le() {
    final c = conexao;
    if (c.rede == Rede.ligada) {
      final n = conflitos.lista.length;
      value = n == 0
          ? null
          : AvisoServidor(
              estado: 'Duas versões',
              conectado: true,
              numero: n,
              texto: 'para escolher',
              aoTocar: (context) => abreConflitos(context, conflitos),
            );
      return;
    }
    final n = c.faltam;
    value = AvisoServidor(
      estado: c.sem ? 'Sem conexão' : 'Sincronizando',
      conectado: !c.sem,
      numero: n == 0 ? null : n,
      texto: n == 0
          ? desdeQuando(c.desde!, c.agora())
          : n == 1
          ? 'mudança guardada'
          : 'mudanças guardadas',
    );
  }

  @override
  void dispose() {
    conexao.removeListener(_le);
    conflitos.removeListener(_le);
    super.dispose();
  }
}
