#!/bin/bash
# testes_em_copia.sh <pasta de trabalho> <testes...>
# Roda os testes numa cópia do app. Dois `flutter test` no mesmo .dart_tool recompilam as peças
# nativas (minutos) e podem falhar; cada cópia tem o seu.
set -e
APP=$(cd "$(dirname "$0")/.." && pwd); C=$1; shift
mkdir -p "$C"; cd "$C"
find . -mindepth 1 -maxdepth 1 ! -name .dart_tool ! -name build -exec rm -rf {} +
tar -C "$APP" --exclude=./.dart_tool --exclude=./build --exclude=ephemeral --exclude=.plugin_symlinks --exclude=./nucleo/target -cf - . | tar -xf -
mkdir -p nucleo; ln -sfn "$APP/nucleo/target" nucleo/target
flutter pub get >/dev/null
flutter test "$@"
