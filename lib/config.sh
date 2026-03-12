# =============================================================================
# Configuración central: rutas, constantes y variables de estado
# =============================================================================

# Rutas (SCRIPT_DIR debe estar definido por el script que hace source)
CONFIG_DIR="${SCRIPT_DIR}/configs"
TOKEN_FILE="${CONFIG_DIR}/slack_token.txt"

# Valores por defecto
INTERVALO_ACTIVIDAD=60
INTERVALO_ESTADO=60
USAR_TECLADO=true
PIXELS_MOVIMIENTO=1

# Contadores de estado (se modifican en activity.sh y slack_api.sh)
CONTADOR=0
CONTADOR_ESTADO=0

# Crear directorio de configuración si no existe
mkdir -p "$CONFIG_DIR"
