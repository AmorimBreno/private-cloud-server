/// Eventos e lembretes na hora certa, com o app aberto.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../dados/calendario.dart';
import 'datas.dart';

/// Quem mostra um aviso do sistema.
abstract interface class Avisos {
  /// [id] volta em [aoTocar] quando a pessoa toca no aviso.
  Future<void> mostra(String id, String titulo, String texto);
  set aoTocar(void Function(String id)? f);
}

/// Guarda o que mostraria: para testes e para onde não há avisos.
class AvisosFalsos implements Avisos {
  final mostrados = <(String, String, String)>[];
  void Function(String id)? _toca;

  @override
  Future<void> mostra(String id, String titulo, String texto) async => mostrados.add((id, titulo, texto));
  @override
  set aoTocar(void Function(String id)? f) => _toca = f;
  void toca(String id) => _toca?.call(id);
}

/// O aviso do Windows. O sistema só é chamado no primeiro lembrete, e se ele
/// recusar o app segue sem avisos.
class AvisosDoWindows implements Avisos {
  void Function(String id)? _toca;
  Future<FlutterLocalNotificationsPlugin?>? _pronto;

  @override
  set aoTocar(void Function(String id)? f) => _toca = f;

  Future<FlutterLocalNotificationsPlugin?> _liga() async {
    try {
      final p = FlutterLocalNotificationsPlugin();
      final ok = await p
          .initialize(
            settings: const InitializationSettings(
              windows: WindowsInitializationSettings(
                appName: 'Meu Drive',
                appUserModelId: 'MeuDrive.App',
                guid: '5b1c0f0e-7f0a-4a51-9d0b-6a7e3c2f4d18',
              ),
            ),
            onDidReceiveNotificationResponse: (r) {
              if (r.payload case final id? when id.isNotEmpty) _toca?.call(id);
            },
          )
          .timeout(const Duration(seconds: 5));
      return ok == false ? null : p;
    } catch (e) {
      debugPrint('Sem avisos do sistema: $e');
      return null;
    }
  }

  @override
  Future<void> mostra(String id, String titulo, String texto) async {
    try {
      final p = await (_pronto ??= _liga());
      await p?.show(
        id: id.hashCode & 0x7fffffff,
        title: titulo,
        body: texto,
        notificationDetails: const NotificationDetails(windows: WindowsNotificationDetails()),
        payload: id,
      );
    } catch (e) {
      debugPrint('Aviso não mostrado: $e');
    }
  }
}

/// Confere a cada minuto se chegou a hora de algum evento ou lembrete. O que passou com
/// o computador dormindo, no mesmo dia, avisa ao acordar.
class VigiaDeLembretes {
  VigiaDeLembretes(this.loja, this.avisos) {
    _dia = Agora.hoje;
    _ate = Agora.minuto;
    _marca();
  }
  final LojaCalendario loja;
  final Avisos avisos;
  late String _dia;
  late int _ate;
  Timer? _tique;

  /// Outra conferência que pega carona no mesmo relógio.
  VoidCallback? tambem;

  void _marca() => _tique = Timer(Duration(seconds: 60 - DateTime.now().second), () {
    confere();
    tambem?.call();
    _marca();
  });

  void confere() {
    final hoje = Agora.hoje, m = Agora.minuto;
    if (hoje != _dia) {
      _dia = hoje;
      _ate = -1;
    }
    if (m <= _ate) return;
    final de = _ate;
    _ate = m;
    for (final e in loja.dia(hoje)) {
      if (e.tipo == 'lancamento' || e.dia || e.feito || e.d != hoje || e.ini <= de || e.ini > m) continue;
      final t = loja.texto(e);
      unawaited(avisos.mostra(e.id, e.titulo, t.isEmpty ? horaTexto(e.h) : '${horaTexto(e.h)}, $t'));
    }
  }

  void dispose() => _tique?.cancel();
}
