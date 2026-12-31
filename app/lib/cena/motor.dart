import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'enfeite_contrato.dart';
import 'estante.dart';
import 'faces.dart';
import 'geral.dart';
import 'lente.dart';
import 'pintor.dart';

export 'geral.dart' show Arrumacao, FiltroEstante, MemoriaEstante, Secao;

/// Quanto dura a ida até a prateleira aberta e a volta, em ms.
const double idaMs = 1240, voltaMs = 1040;

enum ModoEstante { estante, fileira }

class _Voo {
  _Voo(this.ida, this.pontos);
  final bool ida;
  final Pontos pontos;
  double u = 0;
  int quadros = 0;
  bool livre = false;
}

/// A estante inteira e a prateleira aberta são o mesmo lugar: aqui mora a
/// câmera que vai de uma à outra, o relógio e quem pinta.
///
/// Não tem relógio próprio. Quem hospeda chama [passo] a cada quadro enquanto
/// ele devolver `true`, e recomeça quando [aoAcordar] tocar.
class MotorEstante {
  MotorEstante({
    required double w,
    required double h,
    List<Obra> obras = const [],
    Arrumacao arrumacao = const {},
    LojaDeEnfeites? loja,
    bool calmo = false,
    FiltroEstante filtro = FiltroEstante.tudo,
    MemoriaEstante? memoria,
    this.pintor,
  }) : _obras = obras,
       geral = EstanteGeral(
         w: w,
         h: h,
         obras: obras,
         arrumacao: arrumacao,
         loja: loja,
         calmo: calmo,
         filtro: filtro,
         memoria: memoria,
       ),
       aberta = Estante(lente: Lente(w, h), obras: obras) {
    aberta
      ..calmo = calmo
      ..aoTrocarFoco = () => _avisa();
    geral
      ..aoAcordar = acorda
      ..aoMudar = (antes, depois) {
        _obras = [for (final o in _obras) o.id == antes.id ? depois : o];
        aberta.trocaObras(_obras);
        aoMudar?.call(antes, depois);
      }
      ..aoTirar = (e) {
        _comVida.remove(e.enfeite);
        pintor?.larga(e.enfeite);
        e.enfeite.solta();
      };
    pintor?.capas.aoChegar = acorda;
  }

  final EstanteGeral geral;
  final Estante aberta;
  PintorDeCena? pintor;
  List<Obra> _obras;
  double densidade = 1;

  ModoEstante _modo = ModoEstante.estante;
  ModoEstante get modo => _modo;
  _Voo? _voo;
  bool get voando => _voo != null;

  /// De 0 (estante) a 1 (prateleira aberta).
  double get u => _voo == null
      ? (_modo == ModoEstante.estante ? 0 : 1)
      : (_voo!.ida ? _voo!.u : 1 - _voo!.u);
  void Function()? _depoisDoVoo;
  int _geracaoDaAberta = -1;

  /// Precisa de quadros.
  void Function()? aoAcordar;

  /// A leitura de uma obra mudou pela estante.
  void Function(Obra antes, Obra depois)? aoMudar;

  /// Os botões de cada vista: some um conjunto e chega o outro.
  final ValueNotifier<bool> geralLivre = ValueNotifier(true);
  final ValueNotifier<bool> abertaLivre = ValueNotifier(false);

  /// Muda o que os botões mostram: livro do meio, modo, dados.
  final ValueNotifier<int> avisos = ValueNotifier(0);

  /// Sobe a cada quadro.
  final ValueNotifier<int> quadros = ValueNotifier(0);
  void _avisa() => avisos.value++;
  void acorda() => aoAcordar?.call();
  bool _solto = false;

  // ---------- os dados

  List<Obra> get obras => _obras;

  /// Chegou outra lista de fora.
  void trocaObras(List<Obra> novas) {
    if (identical(novas, _obras)) return;
    final so = _soMudaram(_obras, novas);
    if (so != null) {
      _obras = novas;
      if (so.isEmpty) return;
      aberta.trocaObras(novas, so);
      geral.trocaObras(novas, so);
      return _repassa([
        for (final (a, o) in so)
          if (!a.mesmaLeitura(o)) a,
      ], so.any((p) => p.$1.volumes != p.$2.volumes));
    }
    final antes = {for (final o in _obras) o.id: o};
    _obras = novas;
    aberta.trocaObras(novas);
    geral.trocaObras(novas);
    var mudou = novas.length != antes.length;
    final mudaram = <Obra>[];
    for (final o in novas) {
      final a = antes[o.id];
      if (a == null || a.volumes != o.volumes) {
        mudou = true;
      } else if (!identical(a, o) && !a.mesmaLeitura(o)) {
        mudaram.add(a);
      }
    }
    _repassa(mudaram, mudou);
  }

  /// O que mudou entre duas listas com as mesmas obras na mesma ordem; `null`
  /// se são listas diferentes.
  static List<(Obra, Obra)>? _soMudaram(List<Obra> a, List<Obra> b) {
    if (a.length != b.length) return null;
    final r = <(Obra, Obra)>[];
    for (var i = 0; i < a.length; i++) {
      if (identical(a[i], b[i])) continue;
      if (a[i].id != b[i].id || r.length > 40) return null;
      r.add((a[i], b[i]));
    }
    return r;
  }

  /// Uma obra mudou pela mão de quem lê, aqui na prateleira aberta.
  void muda(Obra depois) {
    final i = _obras.indexWhere((o) => o.id == depois.id);
    if (i < 0) return;
    final antes = _obras[i];
    _obras = [..._obras]..[i] = depois;
    final so = [(antes, depois)];
    aberta.trocaObras(_obras, so);
    geral.trocaObras(_obras, so);
    _repassa([if (!antes.mesmaLeitura(depois)) antes], false);
    aoMudar?.call(antes, depois);
  }

  void _repassa(List<Obra> mudaram, bool refaz) {
    if (_modo == ModoEstante.fileira) {
      if (refaz) {
        aberta.refaz(_ordena);
      } else {
        for (final a in mudaram) {
          aberta.muda(a.id, a, _ordena);
        }
      }
    }
    _avisa();
    acorda();
  }

  void _ordena() {
    geral.apressa();
    aberta.ordena(geral.fileiras());
    _geracaoDaAberta = geral.geracao;
  }

  /// Com a estante parada, já deixa a fileira pronta para o mergulho.
  void adianta() {
    if (_modo == ModoEstante.estante &&
        !voando &&
        !geral.arrastando &&
        _geracaoDaAberta != geral.geracao) {
      _ordena();
    }
  }

  void trocaFiltro(FiltroEstante f) {
    if (f == geral.filtro) return;
    if (voando) {
      final d = _depoisDoVoo;
      _depoisDoVoo = () {
        trocaFiltro(f);
        d?.call();
      };
      return;
    }
    geral.trocaFiltro(f);
    if (_modo == ModoEstante.fileira) aberta.refaz(_ordena);
    _avisa();
  }

  void tamanho(double w, double h) {
    if (w == geral.larg && h == geral.alto) return;
    if (voando) _pousa();
    geral.tamanho(w, h);
    aberta.mede(w, h);
    _geracaoDaAberta = -1;
    if (_modo == ModoEstante.fileira) {
      final f = aberta.foco;
      _ordena();
      if (f != null && f.naFila) {
        aberta.pos
          ..x = aberta.pos.alvo = f.indice.toDouble()
          ..v = 0;
      }
    }
    _avisa();
    acorda();
  }

  // ---------- o voo

  /// Leva a câmera até o livro [id]. [seco] vai sem voo.
  void mergulha(String id, [int volume = 0, bool seco = false]) {
    if (voando || _modo != ModoEstante.estante) return;
    geral.apressa();
    if (_geracaoDaAberta != geral.geracao) _ordena();
    final pontos = geral.pontos();
    final voa = aberta.prepara(volume == 0 ? id : '$id:$volume', pontos);
    if (aberta.foco?.obra.id != id) return;
    aberta.mouseSaiu();
    _modo = ModoEstante.fileira;
    geral.dorme(true);
    geralLivre.value = false;
    if (geral.calmo || seco || !voa) {
      aberta.pousa();
      abertaLivre.value = true;
      _avisa();
      acorda();
      return;
    }
    _voo = _Voo(true, pontos);
    _avisa();
    acorda();
  }

  /// Volta para a estante. No meio da ida, espera ela acabar.
  void volta() {
    if (_modo != ModoEstante.fileira) return;
    if (voando) {
      _depoisDoVoo = volta;
      return;
    }
    final f = aberta.foco;
    aberta.recolhe();
    abertaLivre.value = false;
    if (f == null) return _chegaNaEstante(null);
    final b = f.daVez, k = geral.traz(f.obra.id, b.volume);
    final pontos = geral.pontos();
    if (geral.calmo || !aberta.mergulho(1, pontos)) {
      aberta.pousa();
      return _chegaNaEstante(k);
    }
    _voo = _Voo(false, pontos);
    _avisa();
    acorda();
  }

  void _chegaNaEstante(String? chave) {
    _modo = ModoEstante.estante;
    geral.dorme(false);
    geralLivre.value = true;
    if (chave != null) geral.pulinho(chave);
    _avisa();
    acorda();
  }

  bool _voa(double ms) {
    final v = _voo!;
    // O relógio só anda depois que o primeiro quadro apareceu.
    if (v.quadros++ < 2) return true;
    v.u = math.min(1, v.u + math.min(34, ms) / (v.ida ? idaMs : voltaMs));
    aberta.mergulho(v.ida ? v.u : 1 - v.u, v.pontos);
    if (!v.livre && v.u > (v.ida ? .7 : .86)) {
      v.livre = true;
      (v.ida ? abertaLivre : geralLivre).value = true;
    }
    if (v.u >= 1) _pousa();
    return true;
  }

  void _pousa() {
    final v = _voo;
    if (v == null) return;
    _voo = null;
    aberta.pousa();
    if (v.ida) {
      abertaLivre.value = true;
      _avisa();
      acorda();
    } else {
      final f = aberta.foco!;
      _chegaNaEstante(f.daVez.chave);
    }
    final d = _depoisDoVoo;
    _depoisDoVoo = null;
    d?.call();
  }

  /// Opacidade do que está escrito na estante inteira: some quando a câmera
  /// sai (140 ms) e volta quando ela chega (200 ms).
  double get nomes {
    final v = _voo;
    if (v == null) return _modo == ModoEstante.estante ? 1 : 0;
    return v.ida
        ? math.max(0, 1 - v.u * idaMs / 140)
        : prende((v.u - .86) * voltaMs / 200, 0, 1);
  }

  /// Onde está a capa do livro aberto; `null` durante o voo.
  ui.Rect? capaAberta() {
    final f = aberta.foco, g = aberta.lente;
    if (f == null || _voo != null || _modo != ModoEstante.fileira) return null;
    final b = f.daVez, k = 1 / (1 - 30 / g.foco);
    final w = b.w * k, h = b.h * k;
    return ui.Rect.fromLTWH(g.cx - w / 2, g.horizonte + g.chao * k - h, w, h);
  }

  // ---------- o relógio

  final Set<Enfeite> _comVida = {}, _vistos = {};
  double _dormiu = 0;

  /// Molas dos botões que andam no mesmo relógio da cena.
  final List<bool Function(double ms)> juntos = [];

  /// Anda [ms] milissegundos. `true` enquanto precisa de quadros.
  bool passo(double ms) {
    var mexe = false;
    for (var i = 0; i < juntos.length; i++) {
      if (juntos[i](ms)) mexe = true;
    }
    if (_voo != null) {
      mexe = _voa(ms) || mexe;
    } else if (_modo == ModoEstante.estante) {
      mexe = geral.passo(ms) || mexe;
    } else {
      mexe = aberta.passo(ms) || mexe;
    }
    final enfeites = _enfeitesAndam(ms + _dormiu);
    _dormiu = 0;
    final capas = pintor?.capas;
    if (capas != null && capas.faltam > 0) {
      capas.faz(ms: _voo != null ? 1.2 : 2);
      mexe = true;
    }
    soEnfeites = enfeites && !mexe;
    quadros.value++;
    return mexe || enfeites;
  }

  /// No último quadro só os enfeites se mexeram.
  bool soEnfeites = false;

  /// Quanto tempo a estante passou parada desde o último quadro, para os
  /// hábitos dos enfeites.
  void dormiu(double ms) => _dormiu = ms;

  bool _enfeitesAndam(double ms) {
    _vistos.clear();
    if (_voo != null || _modo == ModoEstante.fileira) {
      for (final b in aberta.aVista) {
        if (b.enfeite != null) _vistos.add(b.enfeite!);
      }
    } else {
      for (final c in geral.vivos) {
        if (c.enfeite != null) _vistos.add(c.enfeite!);
      }
    }
    var mexe = false;
    if (_comVida.isNotEmpty) {
      _comVida.removeWhere((n) {
        if (_vistos.contains(n)) return false;
        n.vivo = false;
        return true;
      });
    }
    for (final n in _vistos) {
      if (_comVida.add(n)) n.vivo = true;
      if (n.passo(ms)) mexe = true;
    }
    return mexe;
  }

  /// Em quantos ms um enfeite quer se mexer de novo; `null` se nenhum.
  double? get proximoHabito {
    double? m;
    for (final n in _comVida) {
      final p = n.proximoHabito;
      if (p != null && (m == null || p < m)) m = p;
    }
    return m;
  }

  // ---------- pintar

  Faces? _faces;

  /// Faces do último quadro.
  int get faces => _faces?.n ?? 0;

  /// A conta do quadro, sem pintar.
  Faces monta() => _faces = _voo != null || _modo == ModoEstante.fileira
      ? aberta.monta()
      : geral.monta();

  void pinta(ui.Canvas c) {
    final p = pintor;
    if (p == null) return;
    final f = monta(), g = aberta.lente;
    final cena = _voo != null || _modo == ModoEstante.fileira;
    p.pinta(
      c,
      f,
      cx: cena ? g.cx : geral.larg / 2,
      cy: cena ? g.horizonte : geral.horizonte,
      largo: geral.larg,
      alto: geral.alto,
      densidade: densidade,
      escala: geral.escala,
    );
  }

  /// Um pedaço do trabalho de deixar pronto tudo o que está à vista (um enfeite
  /// e algumas capas). `true` enquanto falta; chamar de novo.
  bool aquece({double ms = 6}) {
    final p = pintor;
    if (p == null) return false;
    geral.posa();
    p.estreias = 1;
    final r = ui.PictureRecorder();
    pinta(ui.Canvas(r));
    r.endRecording().dispose();
    final falta = p.estreias! < 0 || p.capas.faltam > 0;
    p.estreias = null;
    p.capas.faz(ms: ms);
    return falta;
  }

  void solta() {
    if (_solto) return;
    _solto = true;
    for (final e in geral.enfeites) {
      e.enfeite.solta();
    }
    pintor?.solta();
    geralLivre.dispose();
    abertaLivre.dispose();
    avisos.dispose();
    quadros.dispose();
  }
}
