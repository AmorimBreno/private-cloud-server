import 'dart:async';

import 'package:flutter/foundation.dart';

import '../nucleo/nucleo.dart';
import '../secoes/calendario/avisos.dart';
import 'ajustes.dart';
import 'sistema.dart';

/// A versão deste programa. Um teste confere com a do `pubspec.yaml`.
const versaoDoApp = '0.1.0';

enum FaseAtualizacao { procurando, nova, baixando, pronta, emDia, falhou }

/// A versão nova do app: achar, baixar e instalar. Uma só para todas as abas.
class LojaAtualizacao extends ChangeNotifier {
  LojaAtualizacao(this.nucleo, this.ajustes, {this.instalador, this.avisos});
  final Nucleo nucleo;
  final Ajustes ajustes;
  final Instalador? instalador;
  final Avisos? avisos;

  /// Grava tudo, faz o que recebe e fecha o app.
  Future<void> Function(Future<void> Function() depois)? encerra;

  FaseAtualizacao _fase = FaseAtualizacao.procurando;
  FaseAtualizacao get fase => _fase;
  VersaoNova? versao;

  /// 0 a 1, enquanto baixa.
  double parte = 0;

  /// O que não deu certo, pronto para a tela.
  String? erro;

  StreamSubscription<double>? _baixa;
  Timer? _tique;
  bool _procurando = false, _fim = false;

  void _vai(FaseAtualizacao f) {
    if (_fim) return;
    _fase = f;
    notifyListeners();
  }

  /// Procura agora e de seis em seis horas.
  void vigia() {
    _tique ??= Timer.periodic(const Duration(hours: 6), (_) => unawaited(procura(calada: true, avisa: true)));
    unawaited(procura(calada: true, avisa: true));
  }

  /// [calada] não troca a tela por "Procurando" quando já há resposta.
  /// [avisa] mostra um aviso do sistema, uma vez por versão: na tela de Ajustes
  /// ele sobraria.
  Future<void> procura({bool calada = false, bool avisa = false}) async {
    if (_procurando || _fase == FaseAtualizacao.baixando || _fase == FaseAtualizacao.pronta) return;
    _procurando = true;
    if (!calada && _fase != FaseAtualizacao.nova) _vai(FaseAtualizacao.procurando);
    try {
      final v = versao = await nucleo.atualizacoes.procura();
      erro = null;
      if (v == null) return _vai(FaseAtualizacao.emDia);
      final pronta = await nucleo.atualizacoes.instalador(v) != null;
      _vai(pronta ? FaseAtualizacao.pronta : FaseAtualizacao.nova);
      if (!pronta && ajustes.atualizaSozinho) baixa();
      if (ajustes.versaoAvisada == v.versao) return;
      ajustes.versaoAvisada = v.versao;
      if (avisa) unawaited(avisos?.mostra(v.id, 'Versão ${v.versao}', 'Nova versão do Meu Drive'));
    } on ErroNucleo catch (e) {
      versao = null;
      erro = e.mensagem;
      _vai(FaseAtualizacao.falhou);
    } finally {
      _procurando = false;
    }
  }

  void baixa() {
    final v = versao;
    if (v == null || _fase == FaseAtualizacao.baixando) return;
    parte = 0;
    erro = null;
    _vai(FaseAtualizacao.baixando);
    _baixa = nucleo.atualizacoes.baixa(v).listen(
      (x) {
        parte = x.clamp(0, 1);
        if (x >= 1) {
          _larga();
          _vai(FaseAtualizacao.pronta);
        } else {
          notifyListeners();
        }
      },
      onError: (Object e) {
        _larga();
        erro = e is ErroNucleo ? e.mensagem : 'Não foi possível baixar.';
        _vai(FaseAtualizacao.nova);
      },
      onDone: () {
        // Acabou sem chegar ao fim.
        if (_fase == FaseAtualizacao.baixando) _vai(FaseAtualizacao.nova);
      },
      cancelOnError: true,
    );
  }

  void _larga() {
    unawaited(_baixa?.cancel());
    _baixa = null;
  }

  /// O que já desceu fica: baixar de novo continua.
  void cancela() {
    _larga();
    _vai(FaseAtualizacao.nova);
  }

  void poeSozinho(bool v) {
    ajustes.atualizaSozinho = v;
    if (v && _fase == FaseAtualizacao.nova) baixa();
  }

  /// O que rodar com o app já fechado. O caminho sai antes: com o banco fechado
  /// não há mais a quem perguntar.
  Future<Future<void> Function()?> _prepara({required bool reabre}) async {
    final v = versao, i = instalador;
    if (v == null || i == null) return null;
    final caminho = await nucleo.atualizacoes.instalador(v);
    if (caminho == null) return null;
    ajustes.poeInstalada(v.versao, v.novidades);
    await ajustes.guardado();
    return () => i.roda(caminho, reabre: reabre);
  }

  /// Fechou o app com "Atualizar sozinho" e a versão já baixada: instala sem
  /// abrir de novo.
  Future<Future<void> Function()?> aoFechar() async =>
      ajustes.atualizaSozinho && _fase == FaseAtualizacao.pronta ? _prepara(reabre: false) : null;

  /// Fecha com os dados gravados, instala e volta.
  Future<void> reinicia() async {
    if (encerra == null) return;
    final roda = await _prepara(reabre: true);
    if (roda == null) return _vai(FaseAtualizacao.nova);
    await encerra!(roda);
  }

  @override
  void dispose() {
    _fim = true;
    _tique?.cancel();
    _larga();
    super.dispose();
  }
}
