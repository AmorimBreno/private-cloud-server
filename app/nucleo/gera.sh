#!/bin/sh
# Refaz a ponte depois de mudar src/api.
cd "$(dirname "$0")/.." && flutter_rust_bridge_codegen generate
