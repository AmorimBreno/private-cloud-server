/// O que os Ajustes pedem ao Windows, atrás de interfaces: os testes e o
/// `--mostra` usam as versões falsas.
library;

import 'dart:io';

import 'package:nativeapi/nativeapi.dart' show LaunchAtLogin;

/// Abrir o app quando a pessoa entra no Windows.
abstract interface class AberturaComSistema {
  bool get ligada;

  /// Devolve como ficou: o sistema pode recusar.
  bool liga(bool v);
}

class AberturaFalsa implements AberturaComSistema {
  AberturaFalsa([this.ligada = false]);
  @override
  bool ligada;

  /// O sistema não deixa mudar.
  bool recusa = false;
  @override
  bool liga(bool v) => recusa ? ligada : ligada = v;
}

/// A chave `Run` do usuário (HKCU). Lê de lá a cada vez, porque a pessoa também
/// pode desligar pelo Gerenciador de Tarefas.
class AberturaComWindows implements AberturaComSistema {
  /// [args] acompanham o programa: quem usa outra pasta de dados volta a ela.
  AberturaComWindows(List<String> args) {
    _l = LaunchAtLogin.createWithIdAndDisplayName('Meu Drive', 'Meu Drive')
      ?..setProgram(Platform.resolvedExecutable, args);
  }
  late final LaunchAtLogin? _l;

  @override
  bool get ligada => _l?.isEnabled ?? false;
  @override
  bool liga(bool v) {
    v ? _l?.enable() : _l?.disable();
    return ligada;
  }
}

/// Roda o instalador já baixado. Quem chama fecha o app logo em seguida.
abstract interface class Instalador {
  Future<void> roda(String caminho, {required bool reabre});
}

class InstaladorFalso implements Instalador {
  final rodados = <(String, bool)>[];
  @override
  Future<void> roda(String caminho, {required bool reabre}) async => rodados.add((caminho, reabre));
}

/// O instalador do Inno Setup (`instalador/meu_drive.iss`), sem perguntas.
class InstaladorDoWindows implements Instalador {
  static List<String> argumentos({required bool reabre}) => [
    '/SILENT',
    '/SUPPRESSMSGBOXES',
    '/NORESTART',
    '/CLOSEAPPLICATIONS',
    if (reabre) '/REABRE=1',
  ];

  @override
  Future<void> roda(String caminho, {required bool reabre}) =>
      Process.start(caminho, argumentos(reabre: reabre), mode: ProcessStartMode.detached);
}

/// No `--mostra` não há instalador: o app só fecha e volta.
class InstaladorDeMostra implements Instalador {
  const InstaladorDeMostra(this.args);
  final List<String> args;
  @override
  Future<void> roda(String caminho, {required bool reabre}) async {
    if (reabre) await Process.start(Platform.resolvedExecutable, args, mode: ProcessStartMode.detached);
  }
}
