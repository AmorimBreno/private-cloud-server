import '../../nucleo/nucleo.dart';
import '../../nucleo/nucleo_falso.dart';

/// Os números das telas aprovadas, para a mostra e as fotos.
void semeia(NucleoFalso n, {DateTime? agora}) {
  final hoje = agora ?? DateTime.now();
  const gb = 1 << 30;
  ItemArquivo pasta(String nome, String cor, double t) => ItemArquivo(
    fonte: Arquivos.servidor,
    id: nome,
    pai: '',
    nome: nome,
    tipo: TipoItem.pasta,
    tamanho: (t * gb).round(),
    mudadoEm: hoje,
    estado: EstadoLocal.fixado,
    estilo: {'color': cor},
  );
  n.cache
    ..semeados.addAll([
      pasta('Faculdade', 'amarelo', 1.2),
      pasta('Viagens', 'turquesa', 3.4),
      pasta('Documentos', 'azul', 820 / 1024),
    ])
    ..vistos = (10.4 * gb).round()
    ..miniaturas = (2.6 * gb).round();
  n.cache.defineLimite(arquivos: 40 * gb);
  Aparelho aparelho(String id, String nome, TipoAparelho tipo, Duration ha, {bool este = false}) =>
      Aparelho(id: id, nome: nome, tipo: tipo, vistoEm: hoje.subtract(ha), este: este);
  n.aparelhos.semeados.addAll([
    aparelho('a1', 'Galaxy Book3 360', TipoAparelho.computador, Duration.zero, este: true),
    aparelho('a2', 'Galaxy S23', TipoAparelho.celular, const Duration(minutes: 3)),
    aparelho('a3', 'PC da faculdade', TipoAparelho.computador, const Duration(days: 12)),
  ]);
  n.atualizacoes
    ..nova = const VersaoNova(
      id: 'v1-2',
      versao: '1.2',
      bytes: 64 << 20,
      novidades: ['Pastas abrem mais rápido', 'Envio continua depois de reiniciar', 'Feriados no Calendário'],
    )
    ..anda = true;
}
