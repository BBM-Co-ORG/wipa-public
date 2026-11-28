#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODELS_ROOT="${HOME}/Library/Application Support/Wipa/Models"
VENV_DIR="${MODELS_ROOT}/.venv"
PORT="${WIPA_ASR_PORT:-18081}"

if [ ! -x "${VENV_DIR}/bin/python" ]; then
  echo "OpenThai ASR environment not found. Please run ./scripts/setup-openthai-asr.sh first."
  exit 1
fi

echo "==> Starting Wipa OpenThai 2.0 ASR Streaming Server on http://127.0.0.1:${PORT} ..."
exec "${VENV_DIR}/bin/python" -m uvicorn openthai_asr_server:app \
  --app-dir "${ROOT_DIR}/scripts" \
  --host 127.0.0.1 \
  --port "${PORT}"
