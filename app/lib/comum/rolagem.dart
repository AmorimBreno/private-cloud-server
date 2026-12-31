import 'package:flutter/widgets.dart';

/// A rolagem do design: barra fina (10 px de faixa, polegar de 4), sempre à
/// vista quando há o que rolar, sem brilho nas pontas.
///
/// Use no `ScrollConfiguration` do app. Onde o design esconde a barra
/// (`scrollbar-width:none`), use `ScrollConfiguration.of(context)
/// .copyWith(scrollbars: false)`.
class RolagemDoDesign extends ScrollBehavior {
  const RolagemDoDesign({this.cor = const Color.fromRGBO(22, 24, 29, .18)});
  final Color cor;

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    if (axisDirectionToAxis(details.direction) == Axis.horizontal) {
      return child;
    }
    return switch (getPlatform(context)) {
      TargetPlatform.windows ||
      TargetPlatform.linux ||
      TargetPlatform.macOS => RawScrollbar(
        controller: details.controller,
        thumbVisibility: true,
        thickness: 4,
        radius: const Radius.circular(9),
        crossAxisMargin: 3,
        mainAxisMargin: 3,
        thumbColor: cor,
        child: child,
      ),
      _ => child,
    };
  }

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      switch (getPlatform(context)) {
        TargetPlatform.windows ||
        TargetPlatform.linux => const ClampingScrollPhysics(),
        _ => super.getScrollPhysics(context),
      };
}
