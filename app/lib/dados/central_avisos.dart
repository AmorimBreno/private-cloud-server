import 'dart:async';

import 'package:flutter/foundation.dart';

import '../nucleo/nucleo.dart';
import '../secoes/calendario/avisos.dart';
import '../secoes/calendario/datas.dart';
import 'ajustes.dart';
import 'calendario.dart';
import 'fechamento.dart';

export 'ajustes.dart' show TipoAviso;

/// Por onde passam todos os avisos: só sai o que a pessoa deixou ligado, e das
/// 22h às 7h eles esperam a manhã.
class CentralDeAvisos {
  CentralDeAvisos(this.saida, this.ajustes, {DateTime Function()? agora}) : _agora = agora ?? DateTime.now {
    saida.aoTocar = (id) {
      final i = id.indexOf('|');
      final tipo = i < 0 ? null : TipoAviso.values.asNameMap()[id.substring(0, i)];
      if (tipo == null) return;
      aoPedirJanela?.call();
      _toques[tipo]?.call(id.substring(i + 1));
    };
    ajustes.addListener(_solta);
  }
  final Avisos saida;
  final Ajustes ajustes;
  final DateTime Function() _agora;

  /// Tocaram num aviso: a janela pode estar escondida.
  VoidCallback? aoPedirJanela;

  final _toques = <TipoAviso, void Function(String)?>{};
  final _presos = <(TipoAviso, String, String, String)>[];
  Timer? _manha;

  /// O [Avisos] de um assunto.
  Avisos canal(TipoAviso t) => _Canal(this, t);

  bool get _calado {
    final h = _agora().hour;
    return ajustes.silencio && (h >= 22 || h < 7);
  }

  Future<void> _mostra(TipoAviso t, String id, String titulo, String texto) async {
    if (!ajustes.avisa(t)) return;
    if (!_calado) return saida.mostra('${t.name}|$id', titulo, texto);
    _presos.add((t, id, titulo, texto));
    if (_manha != null) return;
    final a = _agora();
    final sete = DateTime(a.year, a.month, a.hour < 7 ? a.day : a.day + 1, 7);
    _manha = Timer(sete.difference(a), () {
      _manha = null;
      _solta();
    });
  }

  void _solta() {
    if (_presos.isEmpty || _calado) return;
    _manha?.cancel();
    _manha = null;
    final p = [..._presos];
    _presos.clear();
    for (final (t, id, titulo, texto) in p) {
      unawaited(_mostra(t, id, titulo, texto));
    }
  }

  void dispose() {
    _manha?.cancel();
    ajustes.removeListener(_solta);
  }
}

class _Canal implements Avisos {
  const _Canal(this.c, this.t);
  final CentralDeAvisos c;
  final TipoAviso t;
  @override
  Future<void> mostra(String id, String titulo, String texto) => c._mostra(t, id, titulo, texto);
  @override
  set aoTocar(void Function(String id)? f) => c._toques[t] = f;
}

/// As estreias de hoje, uma vez cada. Quem chama [confere] é o relógio dos
/// lembretes, que já anda de minuto em minuto.
class VigiaDeLancamentos {
  const VigiaDeLancamentos(this.loja, this.avisos, this.ajustes);
  final LojaCalendario loja;
  final Avisos avisos;
  final Ajustes ajustes;

  void confere() {
    if (!ajustes.avisa(TipoAviso.lancamentos)) return;
    final hoje = Agora.hoje;
    for (final e in loja.dia(hoje)) {
      if (e.tipo != 'lancamento' || e.d != hoje || e.obra == null) continue;
      if (!ajustes.marcaLancamento(hoje, e.id)) continue;
      unawaited(avisos.mostra(e.obra!.id, e.titulo, e.txt == null || e.txt!.isEmpty ? 'Hoje' : e.txt!));
    }
  }
}

/// Um aviso só quando a fila de envios termina, com o que subiu.
class VigiaDeEnvios {
  VigiaDeEnvios(this.nucleo, this.avisos) {
    _ouve = nucleo.transferencias.observa().listen(_muda);
  }
  final Nucleo nucleo;
  final Avisos avisos;
  late final StreamSubscription<Transferencia> _ouve;
  final _feitos = <String, String>{};

  Future<void> _muda(Transferencia t) async {
    if (t.sentido != SentidoTransferencia.envio) return;
    if (t.estado == EstadoTransferencia.pronta) _feitos[t.id] = t.nome;
    if (_feitos.isEmpty || FilaDeEnvios.espera(t)) return;
    try {
      if (await FilaDeEnvios(nucleo).temPendente || _feitos.isEmpty) return;
    } on ErroNucleo {
      return;
    }
    final n = _feitos.length, nome = _feitos.values.last;
    _feitos.clear();
    await avisos.mostra('fila', n == 1 ? 'Envio terminado' : '$n envios terminados', nome);
  }

  void dispose() => unawaited(_ouve.cancel());
}
