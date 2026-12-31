import '../../nucleo/nucleo.dart';

const _meses = [
  'janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', //
  'agosto', 'setembro', 'outubro', 'novembro', 'dezembro',
];

/// "Hoje", "Ontem", "22 de dezembro".
String dia(DateTime quando, DateTime agora) {
  final d = quando.toLocal();
  final atras = DateTime.utc(agora.year, agora.month, agora.day).difference(DateTime.utc(d.year, d.month, d.day)).inDays;
  if (atras <= 0) return 'Hoje';
  if (atras == 1) return 'Ontem';
  final s = '${d.day} de ${_meses[d.month - 1]}';
  return d.year == agora.year ? s : '$s de ${d.year}';
}

String some(int dias) => switch (dias) {
  0 => 'Some hoje',
  1 => 'Some amanhã',
  _ => 'Some em $dias dias',
};

String onde(ItemLixeira i) => i.onde.isEmpty ? 'Início' : i.onde;

const _acentos = {'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'é': 'e', 'ê': 'e', 'í': 'i', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ú': 'u', 'ü': 'u', 'ç': 'c'};
final _comAcento = RegExp('[${_acentos.keys.join()}]');

/// Sem maiúscula nem acento, para a busca.
String plano(String s) => s.toLowerCase().replaceAllMapped(_comAcento, (m) => _acentos[m[0]]!);
