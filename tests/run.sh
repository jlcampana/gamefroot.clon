#!/usr/bin/env bash
# Pruebas: la librería de Lua (core/, necesita Lua 5.5: scripts/install-lua.sh)
# y el servidor (cargo test).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
echo "== Lua (core/)"
lua tests/lua/run.lua | tail -1
echo "== Servidor (Rust)"
(cd server && cargo test --quiet 2>&1 | grep -E "test result|FAILED|panicked" )
