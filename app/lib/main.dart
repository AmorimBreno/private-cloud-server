import 'package:flutter/widgets.dart';

import 'casca/fundo.dart';
import 'comum/tipo.dart';
import 'secoes/arte_provisoria.dart';
import 'secoes/item_pasta.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MeuDrive());
}

class MeuDrive extends StatelessWidget {
  const MeuDrive({super.key});

  @override
  Widget build(BuildContext context) {
    final pastas = pastasExemplo();
    return WidgetsApp(
      title: 'Meu Drive',
      color: const Color(0xffe8e9ed),
      debugShowCheckedModeBanner: false,
      textStyle: figtree(14),
      builder: (_, _) => Fundo(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.all(20),
              sliver: SliverGrid.builder(
                gridDelegate: const GradeAuto(),
                itemCount: 500,
                itemBuilder: (_, i) {
                  final p = pastas[i % pastas.length];
                  return ItemPasta(nome: p.nome, itens: p.itens, pele: p.pele);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
