import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// De que se trata um aviso do sistema. Cada um liga e desliga em Ajustes.
enum TipoAviso { eventos, lancamentos, envios, atualizacoes }

/// As preferências deste aparelho. Não vão para o servidor.
///
/// Com [Ajustes.abre] moram num JSON na pasta de dados; com o construtor, só na
/// memória. O que o arquivo tiver de estranho vale como o padrão.
class Ajustes extends ChangeNotifier {
  Ajustes([Map<String, Object?> guardado = const {}]) : _m = {...guardado}, _arquivo = null;
  Ajustes._(this._arquivo, this._m);

  static Future<Ajustes> abre(String pasta) async {
    final a = File('$pasta/ajustes.json');
    var m = <String, Object?>{};
    try {
      if (await a.exists()) {
        m = (jsonDecode(await a.readAsString()) as Map).cast<String, Object?>();
      }
    } on Object catch (e) {
      debugPrint('ajustes.json não serviu, vale o padrão: $e');
    }
    return Ajustes._(a, m);
  }

  final File? _arquivo;
  final Map<String, Object?> _m;

  bool _sim(String k, bool padrao) => switch (_m[k]) {
    final bool v => v,
    _ => padrao,
  };
  String? _txt(String k) => switch (_m[k]) {
    final String v => v,
    _ => null,
  };
  List<String> _lista(String k) => switch (_m[k]) {
    final List<Object?> l => [...l.whereType<String>()],
    _ => const [],
  };

  void _poe(String k, Object? v) {
    if (v == null ? !_m.containsKey(k) : _m[k] == v) return;
    v == null ? _m.remove(k) : _m[k] = v;
    notifyListeners();
    _grava();
  }

  /// O id da seção em que o app abre.
  String get telaInicial => _txt('telaInicial') ?? 'arquivos';
  set telaInicial(String v) => _poe('telaInicial', v);

  /// Fechar a janela com envio pendente só a esconde até a fila acabar.
  bool get continuaEnviando => _sim('continuaEnviando', true);
  set continuaEnviando(bool v) => _poe('continuaEnviando', v);

  /// Sem o fundo colorido e sem desfoque.
  bool get leves => _sim('leves', false);
  set leves(bool v) => _poe('leves', v);

  bool avisa(TipoAviso t) => _sim('aviso.${t.name}', t != TipoAviso.envios);
  void poeAviso(TipoAviso t, bool v) => _poe('aviso.${t.name}', v);

  /// Das 22h às 7h os avisos esperam.
  bool get silencio => _sim('silencio', true);
  set silencio(bool v) => _poe('silencio', v);

  bool get atualizaSozinho => _sim('atualizaSozinho', false);
  set atualizaSozinho(bool v) => _poe('atualizaSozinho', v);

  /// A versão de que já se avisou, para não repetir a cada abertura.
  String? get versaoAvisada => _txt('versaoAvisada');
  set versaoAvisada(String? v) => _poe('versaoAvisada', v);

  /// O que veio na última versão instalada daqui: `(versão, frases)`.
  (String, List<String>)? get instalada {
    final v = _txt('instalada');
    return v == null ? null : (v, _lista('novidades'));
  }

  void poeInstalada(String versao, List<String> novidades) {
    _m['novidades'] = [...novidades];
    _m.remove('instalada');
    _poe('instalada', versao);
  }

  /// `true` na primeira vez que [id] aparece em [dia]: o lançamento avisa uma
  /// vez só, mesmo abrindo o app de novo.
  bool marcaLancamento(String dia, String id) {
    final ja = _txt('lancamentos.dia') == dia ? _lista('lancamentos.ids') : const <String>[];
    if (ja.contains(id)) return false;
    _m['lancamentos.dia'] = dia;
    _m['lancamentos.ids'] = [...ja, id];
    _grava();
    return true;
  }

  Future<void>? _gravando;
  bool _denovo = false;

  void _grava() {
    if (_arquivo == null) return;
    _denovo = true;
    _gravando ??= _escreve().whenComplete(() => _gravando = null);
  }

  /// Escreve ao lado e troca de nome: queda de energia no meio não deixa o
  /// arquivo pela metade.
  Future<void> _escreve() async {
    while (_denovo) {
      _denovo = false;
      final novo = File('${_arquivo!.path}.novo');
      try {
        await _arquivo.parent.create(recursive: true);
        await novo.writeAsString(jsonEncode(_m), flush: true);
        await novo.rename(_arquivo.path);
      } on Object catch (e) {
        debugPrint('ajustes não gravados: $e');
      }
    }
  }

  /// Completa quando a última mudança está no disco.
  Future<void> guardado() async => _gravando;
}
