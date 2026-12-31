import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../dados/arquivos.dart';
import 'textos.dart';

/// O que há dentro de um documento, já lido e pronto para a tela.
sealed class Conteudo {
  const Conteudo();
}

class Linhas extends Conteudo {
  const Linhas(this.linhas);
  final List<String> linhas;
}

class Paragrafos extends Conteudo {
  const Paragrafos(this.textos);
  final List<String> textos;
}

class Tabela extends Conteudo {
  const Tabela(this.linhas);
  final List<List<String>> linhas;
}

class Pacote extends Conteudo {
  const Pacote(this.itens);
  final List<(String, int)> itens;
}

/// O arquivo abre, mas não há como mostrar o que tem dentro.
class SemVista extends Conteudo {
  const SemVista();
}

const _maxTexto = 512 * 1024, _maxLinhas = 5000, _maxParte = 24 * 1024 * 1024;

/// Lê [caminho] fora da linha principal.
Future<Conteudo> leDocumento(ItemArquivo i, String caminho) {
  final ext = extensao(i.nome), codigo = ehCodigo(i);
  return Isolate.run(() => leAgora(ext, caminho, codigo: codigo));
}

Conteudo leAgora(String ext, String caminho, {bool codigo = false}) {
  try {
    switch (ext) {
      case 'ZIP':
        return Pacote([for (final e in _Zip(caminho).itens) (e.nome, e.tamanho)]);
      case 'XLSX':
        return _planilha(_Zip(caminho));
      case 'DOCX':
        return _texto(_Zip(caminho));
    }
    return codigo ? Linhas(_linhas(caminho)) : const SemVista();
  } on Exception {
    return const SemVista();
  } on Error {
    // Arquivo cortado ou estragado: índice fora do lugar.
    return const SemVista();
  }
}

List<String> _linhas(String caminho) {
  final f = File(caminho).openSync();
  try {
    final b = f.readSync(math.min(f.lengthSync(), _maxTexto));
    return const LineSplitter().convert(utf8.decode(b, allowMalformed: true)).take(_maxLinhas).toList();
  } finally {
    f.closeSync();
  }
}

class _Parte {
  const _Parte(this.nome, this.tamanho, this.comprimido, this.metodo, this.onde);
  final String nome;
  final int tamanho, comprimido, metodo, onde;
}

/// Leitor de zip só com o que a tela usa: o índice e uma parte por vez.
class _Zip {
  _Zip(this.caminho) {
    final f = File(caminho).openSync();
    try {
      final n = f.lengthSync(), c = math.min(n, 65557);
      f.setPositionSync(n - c);
      final fim = f.readSync(c), d = ByteData.sublistView(fim);
      var k = c - 22;
      while (k >= 0 && d.getUint32(k, Endian.little) != 0x06054b50) {
        k--;
      }
      if (k < 0) throw const FormatException('sem índice');
      f.setPositionSync(d.getUint32(k + 16, Endian.little));
      final b = f.readSync(d.getUint32(k + 12, Endian.little)), x = ByteData.sublistView(b);
      for (var p = 0; p + 46 <= b.length && x.getUint32(p, Endian.little) == 0x02014b50;) {
        int u16(int o) => x.getUint16(p + o, Endian.little);
        int u32(int o) => x.getUint32(p + o, Endian.little);
        final nome = utf8.decode(b.sublist(p + 46, p + 46 + u16(28)), allowMalformed: true);
        if (!nome.endsWith('/')) itens.add(_Parte(nome, u32(24), u32(20), u16(10), u32(42)));
        p += 46 + u16(28) + u16(30) + u16(32);
      }
    } finally {
      f.closeSync();
    }
  }
  final String caminho;
  final itens = <_Parte>[];

  String? parte(String nome) {
    final e = itens.where((e) => e.nome == nome).firstOrNull;
    if (e == null || e.tamanho > _maxParte) return null;
    final f = File(caminho).openSync();
    try {
      f.setPositionSync(e.onde + 26);
      final h = ByteData.sublistView(f.readSync(4));
      f.setPositionSync(e.onde + 30 + h.getUint16(0, Endian.little) + h.getUint16(2, Endian.little));
      final b = f.readSync(e.comprimido);
      return utf8.decode(e.metodo == 0 ? b : ZLibDecoder(raw: true).convert(b), allowMalformed: true);
    } finally {
      f.closeSync();
    }
  }
}

String _sem(String s) => s
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&amp;', '&');

String _junta(String xml, String tag) =>
    _sem([for (final m in RegExp('<$tag(?: [^>]*)?>([^<]*)</$tag>').allMatches(xml)) m[1]!].join());

Conteudo _texto(_Zip z) {
  final x = z.parte('word/document.xml');
  if (x == null) return const SemVista();
  return Paragrafos([
    for (final m in RegExp(r'<w:p[ >].*?</w:p>', dotAll: true).allMatches(x).take(_maxLinhas))
      if (_junta(m[0]!, 'w:t') case final t when t.trim().isNotEmpty) t,
  ]);
}

Conteudo _planilha(_Zip z) {
  final folha = z.itens.map((e) => e.nome).where((n) => n.startsWith('xl/worksheets/sheet')).toList()..sort();
  final x = folha.isEmpty ? null : z.parte(folha.first);
  if (x == null) return const SemVista();
  final comuns = [
    for (final m in RegExp(r'<si>.*?</si>', dotAll: true).allMatches(z.parte('xl/sharedStrings.xml') ?? ''))
      _junta(m[0]!, 't'),
  ];
  final linhas = <List<String>>[];
  var colunas = 0;
  for (final r in RegExp(r'<row[ >].*?</row>', dotAll: true).allMatches(x).take(_maxLinhas)) {
    final l = <String>[];
    for (final c in RegExp(r'<c ([^>]*?)(?:/>|>(.*?)</c>)', dotAll: true).allMatches(r[0]!)) {
      final col = RegExp(r'r="([A-Z]+)').firstMatch(c[1]!)?[1] ?? '';
      final i = col.isEmpty ? l.length : col.codeUnits.fold(0, (a, u) => a * 26 + u - 64) - 1;
      if (i >= 26) continue;
      while (l.length <= i) {
        l.add('');
      }
      final v = _junta(c[2] ?? '', 'v');
      l[i] = c[1]!.contains('t="s"')
          ? comuns.elementAtOrNull(int.tryParse(v) ?? -1) ?? ''
          : c[1]!.contains('t="inlineStr"')
          ? _junta(c[2] ?? '', 't')
          : v.replaceAll('.', ',');
    }
    colunas = math.max(colunas, l.length);
    linhas.add(l);
  }
  for (final l in linhas) {
    while (l.length < colunas) {
      l.add('');
    }
  }
  return colunas == 0 ? const SemVista() : Tabela(linhas);
}
