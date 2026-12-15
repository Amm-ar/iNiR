#!/usr/bin/env bash
# The built-in editors writer skips OpenCode on this machine; this runs the same generator on every theme change.
set -euo pipefail
source "${INIR_COLOR_RUNTIME:?run by iNiR: inir theme apply opencode-theme}"
COLOR_MODULE_ID="opencode-theme"
[[ "$(config_bool '.appearance.wallpaperTheming.enableOpenCode' false)" == true ]] || exit 0
source "$SHELL_ROOT/scripts/lib/accel.sh"
[[ -x "${INIR_ACCEL:-}" ]] || { log_module "inir-accel not found, skipping"; exit 0; }
if out="$("$INIR_ACCEL" opencode-themegen 2>&1)"; then log_module "${out##*$'\n'}"; else log_module "opencode-themegen failed: ${out##*$'\n'}"; fi
exit 0
