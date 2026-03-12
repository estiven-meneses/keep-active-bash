#!/bin/bash
# Mantener Slack activo - macOS (Apple Silicon compatible)
# Punto de entrada: abre en Terminal si hace falta y carga los módulos de lib/

if [ ! -t 0 ]; then
    osascript -e "tell application \"Terminal\"" \
              -e "  activate" \
              -e "  do script \"cd \\\"$(dirname \\\"$0\\\")\\\" && bash \\\"$0\\\"\"" \
              -e "end tell" 2>/dev/null
    exit 0
fi

# Directorio del script (raíz del proyecto)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR

# Cargar módulos en orden de dependencia
# config → colors → utils → token → slack_api → activity → menu
source "${SCRIPT_DIR}/lib/config.sh"
source "${SCRIPT_DIR}/lib/colors.sh"
source "${SCRIPT_DIR}/lib/utils.sh"
source "${SCRIPT_DIR}/lib/token.sh"
source "${SCRIPT_DIR}/lib/slack_api.sh"
source "${SCRIPT_DIR}/lib/activity.sh"
source "${SCRIPT_DIR}/lib/menu.sh"

# Comprobaciones previas y arranque
check_jq
verificar_permisos_accesibilidad
menu_principal
