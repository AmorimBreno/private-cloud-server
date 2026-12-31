import '../../dados/arquivos.dart';

const _meses = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];

/// "570 KB", "2,3 MB", "48 MB".
String tamanho(int bytes) {
  if (bytes < 1000) return '$bytes B';
  var v = bytes / 1000;
  var u = 0;
  while (v >= 999.5 && u < 3) {
    v /= 1000;
    u++;
  }
  final n = u > 0 && v < 9.95 ? v.toStringAsFixed(1).replaceAll('.', ',') : '${v.round()}';
  return '$n ${const ['KB', 'MB', 'GB', 'TB'][u]}';
}

String hora(DateTime d) => '${'${d.hour}'.padLeft(2, '0')}:${'${d.minute}'.padLeft(2, '0')}';

int _diasAtras(DateTime d, DateTime hoje) =>
    DateTime.utc(hoje.year, hoje.month, hoje.day).difference(DateTime.utc(d.year, d.month, d.day)).inDays;

/// "Hoje, 09:12", "Ontem", "12 dez 2026".
String data(DateTime quando, DateTime agora) {
  final d = quando.toLocal();
  return switch (_diasAtras(d, agora)) {
    0 => 'Hoje, ${hora(d)}',
    1 => 'Ontem',
    _ => '${d.day} ${_meses[d.month - 1]} ${d.year}',
  };
}

/// O título do grupo dos recentes e a hora que cabe na linha.
(String, String) grupoRecente(DateTime quando, DateTime agora) {
  final d = quando.toLocal();
  final dia = '${d.day} ${_meses[d.month - 1]}';
  return switch (_diasAtras(d, agora)) {
    <= 0 => ('Hoje', hora(d)),
    1 => ('Ontem', ''),
    <= 7 => ('Últimos 7 dias', dia),
    _ => ('Antes', d.year == agora.year ? dia : '$dia ${d.year}'),
  };
}

String itens(int n) => n == 1 ? '1 item' : '$n itens';

/// "PDF", "JPG". Vazio quando o nome não tem final.
String extensao(String nome) {
  final p = nome.lastIndexOf('.');
  if (p <= 0 || p == nome.length - 1 || nome.length - p > 6) return '';
  return nome.substring(p + 1).toUpperCase();
}

String especie(ItemArquivo i) {
  if (i.ehPasta) return 'Pasta';
  final e = extensao(i.nome);
  return e.isEmpty ? 'Arquivo' : 'Arquivo $e';
}

/// O tipo por extenso, no alto do visualizador.
String especieLonga(ItemArquivo i) {
  final e = extensao(i.nome);
  final base = switch (i.tipo) {
    TipoItem.pasta => 'Pasta',
    TipoItem.imagem => 'Imagem',
    TipoItem.video => 'Vídeo',
    TipoItem.audio => 'Áudio',
    TipoItem.planilha => 'Planilha',
    TipoItem.compactado => 'Arquivo compactado',
    _ when ehCodigo(i) => 'Código',
    TipoItem.outro => 'Arquivo',
    _ => 'Documento',
  };
  return i.tipo == TipoItem.planilha || i.tipo == TipoItem.compactado || e.isEmpty ? base : '$base $e';
}

const _codigo = {
  'PY', 'JS', 'TS', 'RS', 'DART', 'GO', 'C', 'H', 'CPP', 'JAVA', 'KT', 'CS', 'SH', 'PS1', 'BAT', 'SQL', //
  'JSON', 'YAML', 'YML', 'TOML', 'XML', 'HTML', 'CSS', 'INI', 'LOG', 'CSV', 'TXT', 'MD',
};
bool ehCodigo(ItemArquivo i) => _codigo.contains(extensao(i.nome));

String? medidas(ItemArquivo i) => i.largura == null || i.altura == null ? null : '${i.largura} × ${i.altura}';
