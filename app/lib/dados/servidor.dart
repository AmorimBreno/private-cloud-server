import 'dart:async';

import 'package:flutter/foundation.dart';

import '../casca/servidor.dart';
import '../nucleo/nucleo.dart';

/// O cartão do servidor na barra lateral, a partir da conta e da sincronia.
class LojaServidor extends ValueNotifier<EstadoServidor> {
  LojaServidor(this.nucleo) : super(EstadoServidor.desligado) {
    _ouve = [
      nucleo.sincronia.observa().listen((_) => _le()),
      nucleo.conta.observa().listen((_) => _le()),
    ];
    unawaited(_le());
  }

  final Nucleo nucleo;
  late final List<StreamSubscription<Object?>> _ouve;
  bool _fechada = false;

  Future<void> _le() async {
    final conta = nucleo.conta.sessao;
    if (conta == null) {
      value = EstadoServidor.desligado;
      return;
    }
    Espaco? e;
    try {
      e = await nucleo.arquivos.espaco(Arquivos.servidor);
    } on ErroNucleo {
      // Sem número conhecido o cartão mostra o traço.
    }
    if (_fechada) return;
    const gb = 1 << 30;
    value = EstadoServidor(
      nome: Uri.tryParse(conta.servidor)?.host ?? conta.servidor,
      sinal: nucleo.sincronia.agora.conexao == Conexao.conectado ? 100 : 0,
      usadoGb: e == null || e.total == 0 ? null : e.usado / gb,
      totalGb: e == null || e.total == 0 ? null : e.total / gb,
      arquivosGb: e == null ? 0 : e.usado / gb,
    );
  }

  @override
  void dispose() {
    _fechada = true;
    for (final o in _ouve) {
      o.cancel();
    }
    super.dispose();
  }
}
