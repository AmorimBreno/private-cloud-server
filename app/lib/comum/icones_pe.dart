import 'icones_dados.dart';

const _escura = Pintura(Papel.escura);
const _clara = Pintura(Papel.clara);

/// Ícones de dois tons das telas aprovadas depois do design (Envios, Lixeira,
/// Ajustes). Formas copiadas de `design/telas-aprovadas/telas/Ajustes.dc.html`.
abstract final class IconesPe {
  static const envios = DadoIcone(
    nome: 'Envios',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M3 13.5h4.5a1.5 1.5 0 0 1 1.4 1c.4 1 1.6 1.7 3.1 1.7s2.7-.7 3.1-1.7a1.5 1.5 0 0 1 1.4-1H21V17a4 4 0 0 1-4 4H7a4 4 0 0 1-4-4z', preenchimento: _clara),
      Forma('M12 2.8a1.3 1.3 0 0 1 .9.4l3.7 3.7a1.2 1.2 0 0 1-1.7 1.7l-1.7-1.7v5.5a1.2 1.2 0 0 1-2.4 0V6.9L9.1 8.6a1.2 1.2 0 0 1-1.7-1.7l3.7-3.7a1.3 1.3 0 0 1 .9-.4z', preenchimento: _escura),
    ],
  );
  static const lixeira = DadoIcone(
    nome: 'Lixeira',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M5.3 8.5h13.4l-.9 9.7a3 3 0 0 1-3 2.8H9.2a3 3 0 0 1-3-2.8z', preenchimento: _clara),
      Forma('M9 3.8A1.8 1.8 0 0 1 10.8 2.5h2.4A1.8 1.8 0 0 1 15 3.8l.3.9h3.5a1.5 1.5 0 0 1 0 3.3H5.2a1.5 1.5 0 0 1 0-3.3h3.5z', preenchimento: _escura),
    ],
  );
  static const ajustes = DadoIcone(
    nome: 'Ajustes',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M4.2 5.8H19.8A1.7 1.7 0 0 1 21.5 7.5V7.5A1.7 1.7 0 0 1 19.8 9.2H4.2A1.7 1.7 0 0 1 2.5 7.5V7.5A1.7 1.7 0 0 1 4.2 5.8Z', preenchimento: _clara),
      Forma('M4.2 14.8H19.8A1.7 1.7 0 0 1 21.5 16.5V16.5A1.7 1.7 0 0 1 19.8 18.2H4.2A1.7 1.7 0 0 1 2.5 16.5V16.5A1.7 1.7 0 0 1 4.2 14.8Z', preenchimento: _clara),
      Forma('M12.2 7.5A3.6 3.6 0 1 0 19.4 7.5A3.6 3.6 0 1 0 12.2 7.5Z', preenchimento: _escura),
      Forma('M4.6 16.5A3.6 3.6 0 1 0 11.8 16.5A3.6 3.6 0 1 0 4.6 16.5Z', preenchimento: _escura),
    ],
  );
  static const geral = DadoIcone(
    nome: 'Geral',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M5.8 3H8.2A2.8 2.8 0 0 1 11 5.8V8.2A2.8 2.8 0 0 1 8.2 11H5.8A2.8 2.8 0 0 1 3 8.2V5.8A2.8 2.8 0 0 1 5.8 3Z', preenchimento: _escura),
      Forma('M15.8 3H18.2A2.8 2.8 0 0 1 21 5.8V8.2A2.8 2.8 0 0 1 18.2 11H15.8A2.8 2.8 0 0 1 13 8.2V5.8A2.8 2.8 0 0 1 15.8 3Z', preenchimento: _clara),
      Forma('M5.8 13H8.2A2.8 2.8 0 0 1 11 15.8V18.2A2.8 2.8 0 0 1 8.2 21H5.8A2.8 2.8 0 0 1 3 18.2V15.8A2.8 2.8 0 0 1 5.8 13Z', preenchimento: _clara),
      Forma('M15.8 13H18.2A2.8 2.8 0 0 1 21 15.8V18.2A2.8 2.8 0 0 1 18.2 21H15.8A2.8 2.8 0 0 1 13 18.2V15.8A2.8 2.8 0 0 1 15.8 13Z', preenchimento: _clara),
    ],
  );
  static const nestePc = DadoIcone(
    nome: 'Neste PC',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M6.6 4.5H17.4A2.6 2.6 0 0 1 20 7.1V13.4A2.6 2.6 0 0 1 17.4 16H6.6A2.6 2.6 0 0 1 4 13.4V7.1A2.6 2.6 0 0 1 6.6 4.5Z', preenchimento: _clara),
      Forma('M3.3 16.5H20.7A1.5 1.5 0 0 1 22.2 18V18A1.5 1.5 0 0 1 20.7 19.5H3.3A1.5 1.5 0 0 1 1.8 18V18A1.5 1.5 0 0 1 3.3 16.5Z', preenchimento: _escura),
    ],
  );
  static const avisos = DadoIcone(
    nome: 'Avisos',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M12 3a6 6 0 0 1 6 6v3.5l1.6 2.6a1.4 1.4 0 0 1-1.2 2.1H5.6a1.4 1.4 0 0 1-1.2-2.1L6 12.5V9a6 6 0 0 1 6-6z', preenchimento: _clara),
      Forma('M9.2 18.5h5.6a2.8 2.8 0 0 1-5.6 0z', preenchimento: _escura),
    ],
  );
  static const aparelhos = DadoIcone(
    nome: 'Aparelhos',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M4.5 4.5H14.5A2.5 2.5 0 0 1 17 7V13A2.5 2.5 0 0 1 14.5 15.5H4.5A2.5 2.5 0 0 1 2 13V7A2.5 2.5 0 0 1 4.5 4.5Z', preenchimento: _clara),
      Forma('M2.4 16H11.6A1.4 1.4 0 0 1 13 17.4V17.4A1.4 1.4 0 0 1 11.6 18.8H2.4A1.4 1.4 0 0 1 1 17.4V17.4A1.4 1.4 0 0 1 2.4 16Z', preenchimento: _clara),
      Forma('M16.4 8.5H20.1A2.4 2.4 0 0 1 22.5 10.9V18.6A2.4 2.4 0 0 1 20.1 21H16.4A2.4 2.4 0 0 1 14 18.6V10.9A2.4 2.4 0 0 1 16.4 8.5Z', preenchimento: _escura),
    ],
  );
  static const atualizacao = DadoIcone(
    nome: 'Atualização',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M2.5 12A9.5 9.5 0 1 0 21.5 12A9.5 9.5 0 1 0 2.5 12Z', preenchimento: _clara),
      Forma('M12 6.3a1.2 1.2 0 0 1 1.2 1.2v5.3l1.8-1.8a1.2 1.2 0 0 1 1.7 1.7l-3.8 3.8a1.3 1.3 0 0 1-1.8 0l-3.8-3.8A1.2 1.2 0 0 1 9 11l1.8 1.8V7.5A1.2 1.2 0 0 1 12 6.3z', preenchimento: _escura),
    ],
  );
  static const servidor = DadoIcone(
    nome: 'Servidor',
    largura: 24,
    altura: 24,
    espessura: null,
    formas: [
      Forma('M5.8 3.5H18.2A2.8 2.8 0 0 1 21 6.3V8.3A2.8 2.8 0 0 1 18.2 11.1H5.8A2.8 2.8 0 0 1 3 8.3V6.3A2.8 2.8 0 0 1 5.8 3.5Z', preenchimento: _clara),
      Forma('M5.8 12.9H18.2A2.8 2.8 0 0 1 21 15.7V17.7A2.8 2.8 0 0 1 18.2 20.5H5.8A2.8 2.8 0 0 1 3 17.7V15.7A2.8 2.8 0 0 1 5.8 12.9Z', preenchimento: _clara),
      Forma('M5.8 7.3A1.5 1.5 0 1 0 8.8 7.3A1.5 1.5 0 1 0 5.8 7.3Z', preenchimento: _escura),
      Forma('M5.8 16.7A1.5 1.5 0 1 0 8.8 16.7A1.5 1.5 0 1 0 5.8 16.7Z', preenchimento: _escura),
    ],
  );
}
