import 'dart:async';

import 'package:flutter/foundation.dart';

import '../nucleo/nucleo.dart';

/// Traz um arquivo para este aparelho: põe na fila, desiste e diz quando
/// chegou. Sem conexão ele espera na fila do núcleo, mesmo com a tela fechada.
class BaixaUm extends ChangeNotifier {
  BaixaUm(this.nucleo, this.item, {required this.aoChegar}) {
    _ouve = nucleo.transferencias.observa().listen(_chegou);
    unawaited(_acha());
  }
  final Nucleo nucleo;
  final ItemArquivo item;
  final VoidCallback aoChegar;
  late final StreamSubscription<Transferencia> _ouve;
  Transferencia? _t;
  bool _fim = false;
  String erro = '';

  bool get quer => _t != null;
  bool get andando => _t?.estado == EstadoTransferencia.andando;
  int get porCento {
    final t = _t;
    return t == null || t.total <= 0 ? 0 : (t.feito * 100 ~/ t.total).clamp(0, 100);
  }

  bool _minha(Transferencia t) => t.item == item.id && t.sentido == SentidoTransferencia.recebimento;

  /// Já podia estar na fila, de uma vez anterior.
  Future<void> _acha() async {
    try {
      final l = await nucleo.transferencias.lista();
      final t = l.where((t) => _minha(t) && t.estado != EstadoTransferencia.pronta).firstOrNull;
      if (t != null && _t == null) _chegou(t);
    } on ErroNucleo {
      // Fica como não pedido.
    }
  }

  void _chegou(Transferencia t) {
    if (_fim || !_minha(t)) return;
    final antes = (_t?.estado, porCento, erro);
    erro = '';
    switch (t.estado) {
      case EstadoTransferencia.pronta:
        _fim = true;
        aoChegar();
        return;
      case EstadoTransferencia.cancelada:
        _t = null;
      case EstadoTransferencia.falhou:
        _t = null;
        erro = t.erro?.mensagem ?? 'Não foi possível baixar.';
      default:
        _t = t;
    }
    if ((_t?.estado, porCento, erro) != antes) notifyListeners();
  }

  Future<void> alterna() async {
    final t = _t;
    try {
      if (t == null) {
        _chegou(await nucleo.transferencias.baixa(item.id));
      } else {
        _t = null;
        notifyListeners();
        await nucleo.transferencias.cancela(t.id);
      }
    } on ErroNucleo catch (e) {
      if (_fim) return;
      erro = e.mensagem;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _fim = true;
    unawaited(_ouve.cancel());
    super.dispose();
  }
}
