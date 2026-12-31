import 'dart:async';

import 'package:flutter/foundation.dart';

import '../nucleo/nucleo.dart';

/// A fila de envios ainda anda sozinha? Pausado e falho esperam a pessoa.
class FilaDeEnvios {
  const FilaDeEnvios(this.nucleo);
  final Nucleo nucleo;

  static bool espera(Transferencia t) =>
      t.sentido == SentidoTransferencia.envio &&
      switch (t.estado) {
        EstadoTransferencia.naFila || EstadoTransferencia.andando || EstadoTransferencia.esperandoRede => true,
        _ => false,
      };

  Future<bool> get temPendente async => (await nucleo.transferencias.lista()).any(espera);

  /// Completa quando não falta nada, ou quando [desiste] completa.
  Future<void> acaba(Future<void> desiste) async {
    final fim = Completer<void>();
    unawaited(
      desiste.then((_) {
        if (!fim.isCompleted) fim.complete();
      }),
    );
    final ouve = nucleo.transferencias.observa().listen((t) async {
      if (espera(t) || fim.isCompleted) return;
      if (!await temPendente && !fim.isCompleted) fim.complete();
    });
    try {
      if (await temPendente) await fim.future;
    } finally {
      await ouve.cancel();
    }
  }
}

/// O caminho de fechar o app: esconde a janela, espera a fila se a pessoa quis,
/// grava e termina. Abrir de novo durante a espera traz a janela de volta.
class Fechamento {
  Fechamento({
    required this.fila,
    required this.continuaEnviando,
    required this.esconde,
    required this.mostra,
    required this.grava,
    required this.guarda,
    required this.encerra,
    this.prepara,
  });
  final FilaDeEnvios fila;
  final bool Function() continuaEnviando;
  final Future<void> Function() esconde, mostra;

  /// Põe no disco o que estava na memória, com tudo ainda aberto.
  final Future<void> Function() grava;

  /// Grava e fecha o banco. Não segura o fim por mais de dois segundos.
  final Future<void> Function() guarda;
  final Future<void> Function() encerra;

  /// Com o banco ainda aberto, diz o que rodar depois de fechá-lo: o instalador
  /// de uma versão nova.
  final Future<Future<void> Function()?> Function()? prepara;

  Completer<void>? _volta;
  bool _fechando = false, _acabando = false;

  /// Escondida, esperando a fila.
  bool get esperando => _volta != null;

  Future<void> fecha() async {
    if (_fechando) return;
    _fechando = true;
    await _tenta(esconde);
    if (continuaEnviando()) {
      final volta = _volta = Completer<void>();
      await _tenta(() async {
        if (!await fila.temPendente) return;
        await grava();
        await fila.acaba(volta.future);
      });
      if (volta.isCompleted) return;
      _volta = null;
    }
    Future<void> Function()? depois;
    await _tenta(() async => depois = await prepara?.call());
    await _acaba(depois);
  }

  /// Fecha já, sem esperar envio, e faz [depois] com os dados gravados.
  Future<void> encerraCom(Future<void> Function() depois) async {
    if (_acabando) return;
    _fechando = true;
    await _tenta(esconde);
    await _acaba(depois);
  }

  Future<void> _acaba(Future<void> Function()? depois) async {
    if (_acabando) return;
    _acabando = true;
    await _tenta(() => guarda().timeout(const Duration(seconds: 2)));
    if (depois != null) await _tenta(depois);
    await encerra();
  }

  /// Abriram o app outra vez. Se ele já está terminando, o outro processo espera
  /// este sair e abre no lugar.
  Future<void> abre() async {
    if (_acabando) return;
    if (_volta case final v?) {
      _volta = null;
      _fechando = false;
      v.complete();
    }
    await mostra();
  }

  static Future<void> _tenta(Future<void> Function() f) async {
    try {
      await f();
    } on Object catch (e) {
      debugPrint('ao fechar: $e');
    }
  }
}
