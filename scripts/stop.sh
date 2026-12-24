#!/usr/bin/env bash
set -euo pipefail
pkill -x TinyNotchApp || true
echo "Stopped TinyNotchApp (if running)."
