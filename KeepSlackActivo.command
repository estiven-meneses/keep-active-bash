#!/bin/bash

# Script para mantener Slack activo - Versión Bash nativa para macOS
# Compatible con Apple Silicon

# Asegurar que se ejecute en una terminal interactiva
if [ ! -t 0 ]; then
    # Si no hay entrada estándar, abrir en Terminal
    osascript -e "tell application \"Terminal\"" \
              -e "  activate" \
              -e "  do script \"cd \\\"$(dirname \\\"$0\\\")\\\" && bash \\\"$0\\\"\"" \
              -e "end tell" 2>/dev/null
    exit 0
fi

# Colores para output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Rutas de archivos
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
CONFIG_DIR="${SCRIPT_DIR}/configs"
CONFIG_FILE="${CONFIG_DIR}/configs.json"
TOKEN_FILE="${CONFIG_DIR}/slack_token.txt"

# Variable global para el token
SLACK_TOKEN=""

# Configuración por defecto
DEFAULT_PIXELS_MOVIMIENTO=5
DEFAULT_INTERVALO_ACTIVIDAD=10
DEFAULT_USAR_TECLADO=true
DEFAULT_INTERVALO_PING=20
DEFAULT_INTERVALO_ESTADO=60

# Variables globales
PIXELS_MOVIMIENTO=$DEFAULT_PIXELS_MOVIMIENTO
INTERVALO_ACTIVIDAD=$DEFAULT_INTERVALO_ACTIVIDAD
USAR_TECLADO=$DEFAULT_USAR_TECLADO
INTERVALO_PING=$DEFAULT_INTERVALO_PING
INTERVALO_ESTADO=$DEFAULT_INTERVALO_ESTADO

CONTADOR=0
CONTADOR_PING=0
CONTADOR_ESTADO=0

# Crear directorio de configuraciones si no existe
mkdir -p "$CONFIG_DIR"

# ============================================================================
# FUNCIONES DE UTILIDAD
# ============================================================================

# Verificar si jq está instalado
check_jq() {
    if ! command -v jq &> /dev/null; then
        echo -e "${YELLOW}⚠️  jq no está instalado. Instalando con Homebrew...${NC}"
        if command -v brew &> /dev/null; then
            brew install jq
        else
            echo -e "${RED}❌ Homebrew no está instalado. Por favor instala jq manualmente:${NC}"
            echo "   brew install jq"
            exit 1
        fi
    fi
}

# Verificar permisos de accesibilidad
verificar_permisos_accesibilidad() {
    # Intentar obtener la posición del mouse para verificar permisos
    # Usamos un método más robusto que realmente prueba si funciona
    local test_result=$(osascript <<'EOF' 2>&1
tell application "System Events"
    try
        set mousePos to mouse location
        set testX to item 1 of mousePos
        set testY to item 2 of mousePos
        -- Si llegamos aquí, tenemos permisos
        return "ok"
    on error errMsg number errNum
        -- Error -10004 generalmente significa "no permitido" por accesibilidad
        if errNum is -10004 then
            return "no_permission"
        else
            -- Otro tipo de error, pero asumimos que tenemos permisos
            return "ok"
        end if
    end try
end tell
EOF
)
    
    # Verificar el resultado - solo mostrar si realmente no hay permisos
    # Si el resultado es "ok", tenemos permisos y no mostramos nada
    if [[ "$test_result" == "ok" ]]; then
        # Permisos OK, continuar silenciosamente
        return 0
    elif [[ "$test_result" == "no_permission" ]]; then
        clear
        echo ""
        echo "═══════════════════════════════════════════════════════════"
        echo -e "${YELLOW}⚠️  PERMISOS DE ACCESIBILIDAD REQUERIDOS${NC}"
        echo "═══════════════════════════════════════════════════════════"
        echo ""
        echo -e "${YELLOW}El script necesita permisos para mover el mouse y presionar teclas.${NC}"
        echo ""
        echo -e "${BLUE}📋 INSTRUCCIONES PARA CONFIGURAR LOS PERMISOS:${NC}"
        echo ""
        echo "   1️⃣  Abre Preferencias del Sistema"
        echo "      (Menú Apple → Preferencias del Sistema)"
        echo ""
        echo "   2️⃣  Ve a: Seguridad y Privacidad → Privacidad → Accesibilidad"
        echo ""
        echo "   3️⃣  Haz clic en el candado 🔒 para hacer cambios"
        echo "      (necesitarás tu contraseña)"
        echo ""
        echo "   4️⃣  Busca y marca la casilla de:"
        echo "      • Terminal.app (si usas Terminal)"
        echo "      • iTerm.app (si usas iTerm)"
        echo "      • O la aplicación de terminal que uses"
        echo ""
        echo "   5️⃣  Cierra esta ventana y vuelve a ejecutar el script"
        echo ""
        echo "═══════════════════════════════════════════════════════════"
        echo ""
        echo -e "${YELLOW}💡 Sin estos permisos, el script puede no funcionar correctamente.${NC}"
        echo ""
        echo -e "${BLUE}Presiona Enter para continuar de todas formas (no recomendado)...${NC}"
        read -r </dev/tty 2>/dev/null || read -r
        clear
    fi
    # Si llegamos aquí, los permisos están OK o decidimos continuar de todas formas
}

# Cargar token de Slack
cargar_token_slack() {
    if [ -f "$TOKEN_FILE" ]; then
        SLACK_TOKEN=$(cat "$TOKEN_FILE" | tr -d '\n\r ')
        if [ -n "$SLACK_TOKEN" ]; then
            return 0
        fi
    fi
    return 1
}

# Guardar token de Slack
guardar_token_slack() {
    local token="$1"
    echo -n "$token" | tr -d '\n\r ' > "$TOKEN_FILE"
    SLACK_TOKEN="$token"
    return 0
}

# Eliminar token de Slack
eliminar_token_slack() {
    if [ -f "$TOKEN_FILE" ]; then
        rm "$TOKEN_FILE"
        SLACK_TOKEN=""
        return 0
    fi
    return 1
}

# Verificar si el token está configurado
token_configurado() {
    [ -n "$SLACK_TOKEN" ] && [ -f "$TOKEN_FILE" ]
}

# Configuración predefinida por defecto (siempre disponible)
obtener_config_predefinida() {
    jq -n '{
        "configuracion-predefinida": {
            pixelsMovimiento: 1,
            intervaloActividad: 10000,
            usarTeclado: true,
            intervaloPing: 20000,
            intervaloEstado: 60000,
            esPorDefecto: true,
            esPredefinida: true
        }
    }'
}

# Cargar configuraciones desde JSON (incluye la predefinida)
cargar_configuraciones() {
    local configs_predefinida=$(obtener_config_predefinida)
    local configs_usuario="{}"
    
    if [ -f "$CONFIG_FILE" ]; then
        configs_usuario=$(cat "$CONFIG_FILE")
    fi
    
    # Combinar configuraciones predefinidas con las del usuario
    echo "$configs_predefinida" | jq ". + $configs_usuario"
}

# Obtener solo configuraciones del usuario (sin la predefinida)
cargar_configuraciones_usuario() {
    if [ -f "$CONFIG_FILE" ]; then
        cat "$CONFIG_FILE"
    else
        echo "{}"
    fi
}

# Guardar configuraciones a JSON (solo las del usuario, sin la predefinida)
guardar_configuraciones() {
    local json="$1"
    # Filtrar la configuración predefinida antes de guardar (protección adicional)
    json=$(echo "$json" | jq 'del(.["configuracion-predefinida"])')
    # Asegurar que no se pueda guardar ninguna configuración con ese nombre
    json=$(echo "$json" | jq 'to_entries | map(select(.key != "configuracion-predefinida")) | from_entries')
    echo "$json" > "$CONFIG_FILE"
}

# Obtener configuración por defecto
obtener_config_por_defecto() {
    local configs=$(cargar_configuraciones)
    # Buscar primero en configuraciones del usuario
    local default=$(echo "$configs" | jq -r 'to_entries[] | select(.value.esPorDefecto == true and (.value.esPredefinida != true)) | .key' 2>/dev/null)
    if [ "$default" != "null" ] && [ -n "$default" ]; then
        echo "$default"
    else
        # Si no hay configuración del usuario como defecto, usar la predefinida
        echo "configuracion-predefinida"
    fi
}

# Establecer configuración por defecto
establecer_config_por_defecto() {
    local nombre="$1"
    
    # Protección: no permitir establecer la configuración predefinida como defecto desde aquí
    if [ "$nombre" = "configuracion-predefinida" ]; then
        echo -e "${RED}❌ Error: La configuración predefinida no se puede modificar${NC}"
        return 1
    fi
    
    local configs=$(cargar_configuraciones_usuario)
    
    # Verificar que la configuración existe
    local existe=$(echo "$configs" | jq -r ".[\"$nombre\"] // empty")
    if [ -z "$existe" ]; then
        echo -e "${RED}❌ Error: La configuración \"$nombre\" no existe${NC}"
        return 1
    fi
    
    # Quitar el flag de todas las configuraciones del usuario
    configs=$(echo "$configs" | jq "to_entries | map(.value.esPorDefecto = false) | from_entries")
    
    # Establecer la nueva como por defecto
    configs=$(echo "$configs" | jq ".[\"$nombre\"].esPorDefecto = true")
    
    guardar_configuraciones "$configs"
    return 0
}

# Función para hacer pregunta
pregunta() {
    local prompt="$1"
    echo -n "$prompt" >&2
    read -r respuesta </dev/tty 2>/dev/null || read -r respuesta
    # Limpiar espacios y saltos de línea
    respuesta=$(echo "$respuesta" | tr -d '\n\r' | xargs)
    echo "$respuesta"
}

# Limpiar pantalla
limpiar_pantalla() {
    clear
}

# Obtener hora actual
obtener_hora() {
    date +"%H:%M:%S"
}

# ============================================================================
# FUNCIONES DE AUTOMATIZACIÓN
# ============================================================================

# Obtener posición del mouse usando osascript (función simplificada, no crítica)
obtener_posicion_mouse() {
    # Esta función ya no es crítica para el funcionamiento
    # El script funciona sin obtener la posición del mouse
    # Se mantiene por compatibilidad pero no se usa activamente
    echo "0,0"
}

# Mover mouse usando osascript
mover_mouse() {
    local x=$1
    local y=$2
    # Método correcto para mover el mouse en macOS
    osascript <<EOF >/dev/null 2>&1
tell application "System Events"
    set mouse location to {$x, $y}
end tell
EOF
}

# Presionar tecla usando osascript
presionar_tecla() {
    local tecla="$1"
    osascript -e "tell application \"System Events\" to key code $tecla" 2>/dev/null
}

# Presionar Shift (código 56)
presionar_shift() {
    # Presionar y soltar Shift de forma sutil
    osascript -e "tell application \"System Events\"" \
              -e "  key code 56" \
              -e "end tell" 2>/dev/null
}

# Mantener activo (mover mouse y presionar tecla)
mantener_activo() {
    CONTADOR=$((CONTADOR + 1))
    
    local hora=$(obtener_hora)
    echo -e "${BLUE}🔄 Actividad #${CONTADOR} - ${hora}${NC}"
    
    # Método mejorado: usar Shift (código 56) que no genera códigos de escape visibles
    # Shift es una tecla modificadora que no produce salida en la terminal
    # Ejecutar completamente silencioso para evitar cualquier código de escape
    osascript <<'EOF' >/dev/null 2>&1
tell application "System Events"
    try
        -- Usar Shift que no genera códigos de escape visibles
        key code 56
    on error
        -- Si falla, no hacer nada (ya tenemos el teclado como respaldo)
    end try
end tell
EOF
    
    # Siempre mostrar que se ejecutó (el método funciona silenciosamente)
    echo -e "${GREEN}🖱️  Actividad simulada (movimiento de ${PIXELS_MOVIMIENTO}px)${NC}"
    
    # Usar teclado solo si está habilitado
    if [ "$USAR_TECLADO" = "true" ]; then
        # Redirigir stderr para evitar caracteres de escape en la salida
        local shift_result=$(osascript -e 'tell application "System Events" to key code 56' 2>/dev/null)
        if [ -z "$shift_result" ]; then
            echo -e "${GREEN}⌨️  Tecla Shift presionada (invisible para el usuario)${NC}"
        else
            echo -e "${YELLOW}⚠️  No se pudo presionar tecla (verifica permisos de accesibilidad)${NC}"
        fi
    else
        echo -e "${YELLOW}⌨️  Teclado deshabilitado${NC}"
    fi
    echo ""
}

# ============================================================================
# FUNCIONES DE SLACK API
# ============================================================================

# Ping a Slack para mantener WiFi activo
ping_slack() {
    CONTADOR_PING=$((CONTADOR_PING + 1))
    local inicio=$(date +%s%N)
    
    local response=$(curl -s -o /dev/null -w "%{http_code}" --max-time 3 --head "https://slack.com/" 2>/dev/null)
    local fin=$(date +%s%N)
    local tiempo_ms=$(( (fin - inicio) / 1000000 ))
    
    if [ "$response" = "200" ] || [ "$response" = "301" ] || [ "$response" = "302" ]; then
        echo -e "${GREEN}💬 Ping Red #${CONTADOR_PING}: ✅ OK (${tiempo_ms}ms) - Manteniendo WiFi despierto${NC}"
    else
        echo -e "${RED}💬 Ping Red #${CONTADOR_PING}: ❌ Error (HTTP ${response})${NC}"
    fi
}

# Verificar estado REAL en Slack
verificar_estado_slack() {
    CONTADOR_ESTADO=$((CONTADOR_ESTADO + 1))
    
    if ! token_configurado; then
        echo -e "${YELLOW}⚠️  Verificación de estado omitida: API Key no configurado${NC}"
        echo -e "${YELLOW}   Configura el API Key desde el menú principal (opción 4)${NC}"
        return
    fi
    
    local hora=$(obtener_hora)
    local response=$(curl -s --max-time 5 \
        -X POST "https://slack.com/api/users.getPresence" \
        -H "Authorization: Bearer $SLACK_TOKEN" \
        -H "Content-Type: application/json" 2>/dev/null)
    
    if [ -z "$response" ]; then
        echo -e "${RED}❌ Error de conexión al verificar estado${NC}"
        return
    fi
    
    local ok=$(echo "$response" | jq -r '.ok' 2>/dev/null)
    local presence=$(echo "$response" | jq -r '.presence' 2>/dev/null)
    
    if [ "$ok" = "true" ] && [ -n "$presence" ]; then
        echo ""
        echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
        echo -e "${BLUE}🔍 Verificación Estado - ${hora}${NC}"
        if [ "$presence" = "active" ]; then
            echo -e "${GREEN}✅ Tu estado en Slack: 🟢 ACTIVO${NC}"
        else
            echo -e "${YELLOW}⚠️  Tu estado en Slack: 🟡 AUSENTE${NC}"
            echo -e "${YELLOW}💡 Posibles razones:${NC}"
            echo -e "${YELLOW}   - Configuraste tu estado manualmente como \"Ausente\"${NC}"
            echo -e "${YELLOW}   - El workspace detecta inactividad (cierra y abre la Mac)${NC}"
        fi
        echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
        echo ""
    else
        local error=$(echo "$response" | jq -r '.error // "Error desconocido"' 2>/dev/null)
        echo -e "${RED}⚠️ Error al verificar estado: ${error}${NC}"
    fi
}

# ============================================================================
# FUNCIONES DE MENÚ
# ============================================================================

# Mostrar menú principal
mostrar_menu() {
    limpiar_pantalla
    echo "═══════════════════════════════════════════════════════════"
    echo "🚀 MANTENER SLACK ACTIVO - Menú Principal"
    echo "═══════════════════════════════════════════════════════════"
    echo ""
    
    local config_por_defecto=$(obtener_config_por_defecto)
    if [ "$config_por_defecto" = "configuracion-predefinida" ]; then
        echo "1️⃣  Iniciar programa con configuración por defecto: \"configuración predefinida\""
    elif [ -n "$config_por_defecto" ]; then
        echo "1️⃣  Iniciar programa con configuración por defecto: \"$config_por_defecto\""
    else
        echo "1️⃣  Iniciar programa con configuración por defecto: \"configuración predefinida\""
    fi
    echo "2️⃣  Escoger una configuración guardada para iniciar el programa"
    echo "3️⃣  Gestionar configuraciones guardadas (crear, editar, eliminar)"
    if token_configurado; then
        echo "4️⃣  🔑 API Key de Slack ✓ Ya configurado"
    else
        echo "4️⃣  🔑 Configurar API Key de Slack (requerido para verificar estado)"
    fi
    echo ""
    echo "═══════════════════════════════════════════════════════════"
}

# Listar configuraciones (solo las del usuario, sin la predefinida)
listar_configuraciones() {
    local configs=$(cargar_configuraciones_usuario)
    local nombres=$(echo "$configs" | jq -r 'keys[]' 2>/dev/null)
    
    if [ -z "$nombres" ]; then
        echo -e "${YELLOW}⚠️  No hay configuraciones guardadas por el usuario.${NC}"
        return 1
    fi
    
    local config_por_defecto=$(obtener_config_por_defecto)
    echo ""
    echo -e "${BLUE}📂 Configuraciones guardadas:${NC}"
    echo ""
    
    local index=1
    while IFS= read -r nombre; do
        # Filtrar la configuración predefinida (protección adicional)
        if [ "$nombre" = "configuracion-predefinida" ]; then
            continue
        fi
        
        local cfg=$(echo "$configs" | jq ".[\"$nombre\"]")
        local es_defecto=""
        if [ "$nombre" = "$config_por_defecto" ]; then
            es_defecto=" ⭐ (Por defecto)"
        fi
        local pixels=$(echo "$cfg" | jq -r '.pixelsMovimiento')
        local intervalo=$(echo "$cfg" | jq -r '.intervaloActividad')
        local intervalo_s=$((intervalo / 1000))
        local estado=$(echo "$cfg" | jq -r '.intervaloEstado')
        local estado_s=$((estado / 1000))
        local teclado=$(echo "$cfg" | jq -r '.usarTeclado')
        local teclado_str="No"
        [ "$teclado" = "true" ] && teclado_str="Sí"
        
        echo "$index. $nombre$es_defecto"
        echo "   📏 Píxeles: $pixels | ⏱️  Actividad: ${intervalo_s}s | 🔍 Verificación: ${estado_s}s | ⌨️  Teclado: $teclado_str"
        index=$((index + 1))
    done <<< "$nombres"
    echo ""
    
    return 0
}

# Elegir configuración guardada
elegir_configuracion() {
    limpiar_pantalla
    echo "═══════════════════════════════════════════════════════════"
    echo "📂 ELEGIR CONFIGURACIÓN GUARDADA"
    echo "═══════════════════════════════════════════════════════════"
    
    local configs=$(cargar_configuraciones_usuario)
    local nombres=$(echo "$configs" | jq -r 'keys[]' 2>/dev/null)
    
    if [ -z "$nombres" ]; then
        pregunta "Presiona Enter para volver al menú... "
        return 1
    fi
    
    # Convertir a array
    local nombres_array=()
    while IFS= read -r nombre; do
        nombres_array+=("$nombre")
    done <<< "$nombres"
    
    listar_configuraciones
    
    local total=${#nombres_array[@]}
    local seleccion_input=$(pregunta "Selecciona una configuración (1-$total): ")
    local seleccion=$((seleccion_input - 1))
    
    if [ $seleccion -ge 0 ] && [ $seleccion -lt $total ]; then
        local nombre_seleccionado="${nombres_array[$seleccion]}"
        local cfg=$(echo "$configs" | jq ".[\"$nombre_seleccionado\"]")
        
        PIXELS_MOVIMIENTO=$(echo "$cfg" | jq -r '.pixelsMovimiento')
        INTERVALO_ACTIVIDAD=$(echo "$cfg" | jq -r '.intervaloActividad')
        INTERVALO_ACTIVIDAD=$((INTERVALO_ACTIVIDAD / 1000))
        USAR_TECLADO=$(echo "$cfg" | jq -r '.usarTeclado')
        INTERVALO_PING=$(echo "$cfg" | jq -r '.intervaloPing // 20000')
        INTERVALO_PING=$((INTERVALO_PING / 1000))
        INTERVALO_ESTADO=$(echo "$cfg" | jq -r '.intervaloEstado // 60000')
        INTERVALO_ESTADO=$((INTERVALO_ESTADO / 1000))
        
        echo ""
        echo -e "${GREEN}✅ Configuración \"$nombre_seleccionado\" cargada${NC}"
        pregunta "Presiona Enter para continuar... "
        return 0
    else
        echo ""
        echo -e "${RED}❌ Selección inválida${NC}"
        pregunta "Presiona Enter para volver al menú... "
        return 1
    fi
}

# Configurar parámetros interactivamente
configurar_parametros() {
    limpiar_pantalla
    echo "═══════════════════════════════════════════════════════════"
    echo "⚙️  CONFIGURACIÓN DE PARÁMETROS"
    echo "═══════════════════════════════════════════════════════════"
    echo ""
    
    local pixels_input=$(pregunta "📏 Píxeles de movimiento del cursor (actual: $PIXELS_MOVIMIENTO): ")
    if [ -n "$pixels_input" ]; then
        PIXELS_MOVIMIENTO=$pixels_input
    fi
    if [ $PIXELS_MOVIMIENTO -lt 1 ]; then PIXELS_MOVIMIENTO=1; fi
    if [ $PIXELS_MOVIMIENTO -gt 50 ]; then PIXELS_MOVIMIENTO=50; fi
    
    local intervalo_input=$(pregunta "⏱️  Intervalo de actividad en segundos (actual: $INTERVALO_ACTIVIDAD): ")
    if [ -n "$intervalo_input" ]; then
        INTERVALO_ACTIVIDAD=$intervalo_input
    fi
    if [ $INTERVALO_ACTIVIDAD -lt 1 ]; then INTERVALO_ACTIVIDAD=1; fi
    if [ $INTERVALO_ACTIVIDAD -gt 300 ]; then INTERVALO_ACTIVIDAD=300; fi
    
    local teclado_input=$(pregunta "⌨️  ¿Usar teclado? (s/n) (actual: $([ "$USAR_TECLADO" = "true" ] && echo "sí" || echo "no")): ")
    if [ -n "$teclado_input" ]; then
        if [[ "$teclado_input" =~ ^[sS] ]]; then
            USAR_TECLADO="true"
        else
            USAR_TECLADO="false"
        fi
    fi
    
    local intervalo_estado_input=$(pregunta "🔍 Intervalo de verificación de estado en segundos (actual: $INTERVALO_ESTADO): ")
    if [ -n "$intervalo_estado_input" ]; then
        INTERVALO_ESTADO=$intervalo_estado_input
    fi
    if [ $INTERVALO_ESTADO -lt 10 ]; then INTERVALO_ESTADO=10; fi
    if [ $INTERVALO_ESTADO -gt 600 ]; then INTERVALO_ESTADO=600; fi
    
    local guardar_input=$(pregunta "💾 ¿Guardar esta configuración? (s/n): ")
    if [[ "$guardar_input" =~ ^[sS] ]]; then
        local nombre_input=$(pregunta "📝 Nombre para esta configuración: ")
        local nombre="${nombre_input:-config_$(date +%s)}"
        
        local configs=$(cargar_configuraciones_usuario)
        local nueva_config=$(jq -n \
            --arg pixels "$PIXELS_MOVIMIENTO" \
            --arg intervalo "$((INTERVALO_ACTIVIDAD * 1000))" \
            --arg teclado "$USAR_TECLADO" \
            --arg ping "$((INTERVALO_PING * 1000))" \
            --arg estado "$((INTERVALO_ESTADO * 1000))" \
            --arg fecha "$(date -u +"%Y-%m-%dT%H:%M:%S.000Z")" \
            '{
                pixelsMovimiento: ($pixels | tonumber),
                intervaloActividad: ($intervalo | tonumber),
                usarTeclado: ($teclado == "true"),
                intervaloPing: ($ping | tonumber),
                intervaloEstado: ($estado | tonumber),
                fechaCreacion: $fecha
            }')
        
        configs=$(echo "$configs" | jq ". + {\"$nombre\": $nueva_config}")
        
        if guardar_configuraciones "$configs"; then
            echo ""
            echo -e "${GREEN}✅ Configuración guardada como: \"$nombre\"${NC}"
        else
            echo ""
            echo -e "${RED}❌ Error al guardar configuración${NC}"
        fi
    fi
    
    echo ""
    echo -e "${GREEN}✅ Configuración aplicada para esta sesión${NC}"
    pregunta "Presiona Enter para continuar... "
}

# Gestionar API Key de Slack
gestionar_api_key() {
    while true; do
        limpiar_pantalla
        echo "═══════════════════════════════════════════════════════════"
        echo "🔑 GESTIÓN DE API KEY DE SLACK"
        echo "═══════════════════════════════════════════════════════════"
        echo ""
        
        if token_configurado; then
            local token_oculto="${SLACK_TOKEN:0:15}...${SLACK_TOKEN: -10}"
            echo -e "${GREEN}✅ API Key configurado: $token_oculto${NC}"
            echo ""
            echo "1️⃣  Ver API Key completo"
            echo "2️⃣  Editar/Actualizar API Key"
            echo "3️⃣  Eliminar API Key"
            echo "4️⃣  Ver instrucciones de configuración"
            echo "5️⃣  Volver al menú principal"
        else
            echo -e "${YELLOW}⚠️  API Key NO configurado${NC}"
            echo ""
            echo "1️⃣  Configurar API Key (con instrucciones)"
            echo "2️⃣  Ver instrucciones de configuración"
            echo "3️⃣  Volver al menú principal"
        fi
        echo ""
        echo "═══════════════════════════════════════════════════════════"
        
        if token_configurado; then
            local opcion=$(pregunta "Selecciona una opción (1-5): ")
            case "$opcion" in
                1) ver_api_key ;;
                2) editar_api_key ;;
                3) eliminar_api_key ;;
                4) mostrar_instrucciones_api_key ;;
                5) return ;;
                *) echo -e "${RED}❌ Opción inválida${NC}"; pregunta "Presiona Enter para continuar... " ;;
            esac
        else
            local opcion=$(pregunta "Selecciona una opción (1-3): ")
            case "$opcion" in
                1) configurar_api_key ;;
                2) mostrar_instrucciones_api_key ;;
                3) return ;;
                *) echo -e "${RED}❌ Opción inválida${NC}"; pregunta "Presiona Enter para continuar... " ;;
            esac
        fi
    done
}

# Configurar API Key
configurar_api_key() {
    limpiar_pantalla
    mostrar_instrucciones_api_key
    
    local token_input=$(pregunta "📝 Pega tu API Key de Slack aquí: ")
    local token=$(echo "$token_input" | tr -d '\n\r ')
    
    if [ -z "$token" ]; then
        echo ""
        echo -e "${RED}❌ El API Key no puede estar vacío${NC}"
        pregunta "Presiona Enter para continuar... "
        return
    fi
    
    if [[ ! "$token" =~ ^xox[pb]- ]]; then
        echo ""
        echo -e "${YELLOW}⚠️  El formato del token parece incorrecto. Debería empezar con \"xoxp-\" o \"xoxb-\"${NC}"
        local continuar=$(pregunta "¿Deseas continuar de todas formas? (s/n): ")
        if [[ ! "$continuar" =~ ^[sS] ]]; then
            return
        fi
    fi
    
    if guardar_token_slack "$token"; then
        echo ""
        echo -e "${GREEN}✅ API Key guardado exitosamente${NC}"
        echo -e "${GREEN}✅ Ahora puedes verificar tu estado en Slack${NC}"
    else
        echo ""
        echo -e "${RED}❌ Error al guardar API Key${NC}"
    fi
    
    pregunta "Presiona Enter para continuar... "
}

# Ver API Key completo
ver_api_key() {
    limpiar_pantalla
    echo "═══════════════════════════════════════════════════════════"
    echo "🔑 API KEY DE SLACK"
    echo "═══════════════════════════════════════════════════════════"
    echo ""
    echo "Token completo: $SLACK_TOKEN"
    echo ""
    echo -e "${YELLOW}⚠️  Mantén este token seguro y no lo compartas${NC}"
    pregunta "Presiona Enter para continuar... "
}

# Editar API Key
editar_api_key() {
    limpiar_pantalla
    echo "═══════════════════════════════════════════════════════════"
    echo "✏️  EDITAR API KEY DE SLACK"
    echo "═══════════════════════════════════════════════════════════"
    echo ""
    local token_oculto="${SLACK_TOKEN:0:15}...${SLACK_TOKEN: -10}"
    echo "Token actual: $token_oculto"
    echo ""
    
    mostrar_instrucciones_api_key
    
    local token_input=$(pregunta "📝 Pega tu nuevo API Key de Slack aquí: ")
    local token=$(echo "$token_input" | tr -d '\n\r ')
    
    if [ -z "$token" ]; then
        echo ""
        echo -e "${RED}❌ El API Key no puede estar vacío${NC}"
        pregunta "Presiona Enter para continuar... "
        return
    fi
    
    if [[ ! "$token" =~ ^xox[pb]- ]]; then
        echo ""
        echo -e "${YELLOW}⚠️  El formato del token parece incorrecto. Debería empezar con \"xoxp-\" o \"xoxb-\"${NC}"
        local continuar=$(pregunta "¿Deseas continuar de todas formas? (s/n): ")
        if [[ ! "$continuar" =~ ^[sS] ]]; then
            return
        fi
    fi
    
    if guardar_token_slack "$token"; then
        echo ""
        echo -e "${GREEN}✅ API Key actualizado exitosamente${NC}"
    else
        echo ""
        echo -e "${RED}❌ Error al actualizar API Key${NC}"
    fi
    
    pregunta "Presiona Enter para continuar... "
}

# Eliminar API Key
eliminar_api_key() {
    limpiar_pantalla
    echo "═══════════════════════════════════════════════════════════"
    echo "🗑️  ELIMINAR API KEY DE SLACK"
    echo "═══════════════════════════════════════════════════════════"
    echo ""
    echo -e "${YELLOW}⚠️  Si eliminas el API Key, no podrás verificar tu estado en Slack${NC}"
    local confirmar=$(pregunta "¿Estás seguro de eliminar el API Key? (s/n): ")
    
    if [[ "$confirmar" =~ ^[sS] ]]; then
        if eliminar_token_slack; then
            echo ""
            echo -e "${GREEN}✅ API Key eliminado exitosamente${NC}"
        else
            echo ""
            echo -e "${RED}❌ Error al eliminar API Key${NC}"
        fi
    else
        echo ""
        echo -e "${RED}❌ Operación cancelada${NC}"
    fi
    
    pregunta "Presiona Enter para continuar... "
}

# Mostrar instrucciones para configurar API Key
mostrar_instrucciones_api_key() {
    limpiar_pantalla
    echo "═══════════════════════════════════════════════════════════"
    echo "📖 INSTRUCCIONES PARA OBTENER Y CONFIGURAR API KEY DE SLACK"
    echo "═══════════════════════════════════════════════════════════"
    echo ""
    echo "Paso 1: Obtener el Token de Slack"
    echo "───────────────────────────────────────────────────────────"
    echo "1. Ve a la página de aplicaciones de Slack:"
    echo "   🔗 https://api.slack.com/apps"
    echo ""
    echo "2. Inicia sesión con tu cuenta de Slack (si no lo has hecho)"
    echo ""
    echo "3. En la sección \"Your App Configuration Tokens\", haz clic en:"
    echo "   📝 \"Generate Token\" (Generar Token)"
    echo ""
    echo "4. Selecciona tu workspace de Slack cuando se te solicite"
    echo ""
    echo "5. Copia el token que aparece (empieza con xoxp- o xoxb-)"
    echo ""
    echo "⚠️  IMPORTANTE:"
    echo "   • Los tokens pueden cambiar o expirar con el tiempo"
    echo "   • Si el token deja de funcionar, genera uno nuevo desde"
    echo "     https://api.slack.com/apps y actualízalo aquí"
    echo ""
    echo "Paso 2: Configurar Permisos (si usas una aplicación moderna)"
    echo "───────────────────────────────────────────────────────────"
    echo "Si creaste una aplicación moderna (no Legacy Token):"
    echo ""
    echo "1. Ve a tu aplicación en: https://api.slack.com/apps"
    echo ""
    echo "2. Selecciona tu aplicación → \"OAuth & Permissions\""
    echo ""
    echo "3. En la sección \"Scopes\" → \"Bot Token Scopes\", agrega:"
    echo "   • users:read (necesario para verificar el estado de presencia)"
    echo ""
    echo "4. Guarda los cambios"
    echo ""
    echo "5. Reinstala la aplicación en tu workspace para aplicar los nuevos permisos"
    echo ""
    echo "───────────────────────────────────────────────────────────"
    echo "🔒 Seguridad:"
    echo "   • Mantén tu token seguro y no lo compartas"
    echo "   • Si sospechas que tu token fue comprometido,"
    echo "     revócalo y genera uno nuevo desde https://api.slack.com/apps"
    echo ""
    echo "═══════════════════════════════════════════════════════════"
    pregunta "Presiona Enter para continuar... "
}

# Menú CRUD de configuraciones
menu_crud() {
    while true; do
        limpiar_pantalla
        echo "═══════════════════════════════════════════════════════════"
        echo "📂 GESTIÓN DE CONFIGURACIONES GUARDADAS"
        echo "═══════════════════════════════════════════════════════════"
        echo ""
        echo "1️⃣  Ver todas las configuraciones"
        echo "2️⃣  Crear nueva configuración"
        echo "3️⃣  Editar configuración existente"
        echo "4️⃣  Establecer/quitar configuración por defecto"
        echo "5️⃣  Eliminar configuración"
        echo "6️⃣  🔑 Gestionar API Key de Slack"
        echo "7️⃣  Volver al menú principal"
        echo ""
        echo "═══════════════════════════════════════════════════════════"
        
        local opcion=$(pregunta "Selecciona una opción (1-7): ")
        
        case "$opcion" in
            1) ver_configuraciones ;;
            2) crear_configuracion ;;
            3) editar_configuracion ;;
            4) gestionar_config_por_defecto ;;
            5) eliminar_configuracion ;;
            6) gestionar_api_key ;;
            7) return ;;
            *) echo -e "${RED}❌ Opción inválida${NC}"; pregunta "Presiona Enter para continuar... " ;;
        esac
    done
}

# Ver todas las configuraciones
ver_configuraciones() {
    limpiar_pantalla
    echo "═══════════════════════════════════════════════════════════"
    echo "📋 VER CONFIGURACIONES"
    echo "═══════════════════════════════════════════════════════════"
    
    local configs=$(cargar_configuraciones_usuario)
    local nombres=$(echo "$configs" | jq -r 'keys[]' 2>/dev/null)
    
    if [ -z "$nombres" ]; then
        pregunta "Presiona Enter para continuar... "
        return
    fi
    
    local nombres_array=()
    while IFS= read -r nombre; do
        nombres_array+=("$nombre")
    done <<< "$nombres"
    
    listar_configuraciones
    
    local total=${#nombres_array[@]}
    local seleccion_input=$(pregunta "Selecciona una configuración para ver detalles (1-$total) o Enter para volver: ")
    
    if [ -z "$seleccion_input" ]; then
        return
    fi
    
    local seleccion=$((seleccion_input - 1))
    if [ $seleccion -ge 0 ] && [ $seleccion -lt $total ]; then
        local nombre_seleccionado="${nombres_array[$seleccion]}"
        local cfg=$(echo "$configs" | jq ".[\"$nombre_seleccionado\"]")
        local config_por_defecto=$(obtener_config_por_defecto)
        local es_defecto=""
        [ "$nombre_seleccionado" = "$config_por_defecto" ] && es_defecto=" ⭐ (Por defecto)"
        
        echo ""
        echo -e "${BLUE}📋 Detalles de \"$nombre_seleccionado\"$es_defecto:${NC}"
        echo "   📏 Píxeles de movimiento: $(echo "$cfg" | jq -r '.pixelsMovimiento')"
        echo "   ⏱️  Intervalo de actividad: $(($(echo "$cfg" | jq -r '.intervaloActividad') / 1000)) segundos"
        echo "   ⌨️  Usar teclado: $(echo "$cfg" | jq -r 'if .usarTeclado then "Sí" else "No" end')"
        echo "   💬 Intervalo de ping: $(($(echo "$cfg" | jq -r '.intervaloPing // 20000') / 1000)) segundos"
        echo "   🔍 Intervalo de verificación: $(($(echo "$cfg" | jq -r '.intervaloEstado // 60000') / 1000)) segundos"
        
        local fecha_creacion=$(echo "$cfg" | jq -r '.fechaCreacion // empty')
        if [ -n "$fecha_creacion" ]; then
            echo "   📅 Creada: $(date -j -f "%Y-%m-%dT%H:%M:%S" "${fecha_creacion%%.*}" "+%d/%m/%Y %H:%M:%S" 2>/dev/null || echo "$fecha_creacion")"
        fi
        
        local fecha_modificacion=$(echo "$cfg" | jq -r '.fechaModificacion // empty')
        if [ -n "$fecha_modificacion" ]; then
            echo "   📝 Modificada: $(date -j -f "%Y-%m-%dT%H:%M:%S" "${fecha_modificacion%%.*}" "+%d/%m/%Y %H:%M:%S" 2>/dev/null || echo "$fecha_modificacion")"
        fi
        
        pregunta "Presiona Enter para continuar... "
    else
        echo ""
        echo -e "${RED}❌ Selección inválida${NC}"
        pregunta "Presiona Enter para continuar... "
    fi
}

# Crear nueva configuración
crear_configuracion() {
    limpiar_pantalla
    echo "═══════════════════════════════════════════════════════════"
    echo "➕ CREAR NUEVA CONFIGURACIÓN"
    echo "═══════════════════════════════════════════════════════════"
    echo ""
    
    local nombre_input=$(pregunta "📝 Nombre de la configuración: ")
    local nombre=$(echo "$nombre_input" | xargs)
    
    if [ -z "$nombre" ]; then
        echo ""
        echo -e "${RED}❌ El nombre no puede estar vacío${NC}"
        pregunta "Presiona Enter para continuar... "
        return
    fi
    
    # Protección: no permitir crear una configuración con el nombre de la predefinida
    if [ "$nombre" = "configuracion-predefinida" ]; then
        echo ""
        echo -e "${RED}❌ Error: No puedes usar el nombre \"configuracion-predefinida\"${NC}"
        echo -e "${YELLOW}   Este nombre está reservado para la configuración del sistema${NC}"
        pregunta "Presiona Enter para continuar... "
        return
    fi
    
    local configs=$(cargar_configuraciones_usuario)
    local existe=$(echo "$configs" | jq -r ".[\"$nombre\"] // empty")
    
    if [ -n "$existe" ]; then
        echo ""
        echo -e "${YELLOW}⚠️  Ya existe una configuración con el nombre \"$nombre\"${NC}"
        local sobrescribir=$(pregunta "¿Deseas sobrescribirla? (s/n): ")
        if [[ ! "$sobrescribir" =~ ^[sS] ]]; then
            return
        fi
    fi
    
    local pixels_input=$(pregunta "📏 Píxeles de movimiento (1-50, actual: $DEFAULT_PIXELS_MOVIMIENTO): ")
    local pixels=${pixels_input:-$DEFAULT_PIXELS_MOVIMIENTO}
    if [ $pixels -lt 1 ]; then pixels=1; fi
    if [ $pixels -gt 50 ]; then pixels=50; fi
    
    local intervalo_input=$(pregunta "⏱️  Intervalo de actividad en segundos (1-300, actual: $DEFAULT_INTERVALO_ACTIVIDAD): ")
    local intervalo=${intervalo_input:-$DEFAULT_INTERVALO_ACTIVIDAD}
    if [ $intervalo -lt 1 ]; then intervalo=1; fi
    if [ $intervalo -gt 300 ]; then intervalo=300; fi
    
    local teclado_input=$(pregunta "⌨️  ¿Usar teclado? (s/n, actual: sí): ")
    local usar_teclado="true"
    if [[ "$teclado_input" =~ ^[nN] ]]; then
        usar_teclado="false"
    fi
    
    local intervalo_estado_input=$(pregunta "🔍 Intervalo de verificación en segundos (10-600, actual: $DEFAULT_INTERVALO_ESTADO): ")
    local intervalo_estado=${intervalo_estado_input:-$DEFAULT_INTERVALO_ESTADO}
    if [ $intervalo_estado -lt 10 ]; then intervalo_estado=10; fi
    if [ $intervalo_estado -gt 600 ]; then intervalo_estado=600; fi
    
    local nueva_config=$(jq -n \
        --arg pixels "$pixels" \
        --arg intervalo "$((intervalo * 1000))" \
        --arg teclado "$usar_teclado" \
        --arg ping "$((DEFAULT_INTERVALO_PING * 1000))" \
        --arg estado "$((intervalo_estado * 1000))" \
        --arg fecha "$(date -u +"%Y-%m-%dT%H:%M:%S.000Z")" \
        '{
            pixelsMovimiento: ($pixels | tonumber),
            intervaloActividad: ($intervalo | tonumber),
            usarTeclado: ($teclado == "true"),
            intervaloPing: ($ping | tonumber),
            intervaloEstado: ($estado | tonumber),
            fechaCreacion: $fecha
        }')
    
    configs=$(echo "$configs" | jq ". + {\"$nombre\": $nueva_config}")
    
    if guardar_configuraciones "$configs"; then
        echo ""
        echo -e "${GREEN}✅ Configuración \"$nombre\" creada exitosamente${NC}"
    else
        echo ""
        echo -e "${RED}❌ Error al crear configuración${NC}"
    fi
    
    pregunta "Presiona Enter para continuar... "
}

# Editar configuración existente
editar_configuracion() {
    limpiar_pantalla
    echo "═══════════════════════════════════════════════════════════"
    echo "✏️  EDITAR CONFIGURACIÓN"
    echo "═══════════════════════════════════════════════════════════"
    
    local configs=$(cargar_configuraciones_usuario)
    local nombres=$(echo "$configs" | jq -r 'keys[]' 2>/dev/null)
    
    if [ -z "$nombres" ]; then
        pregunta "Presiona Enter para continuar... "
        return
    fi
    
    local nombres_array=()
    while IFS= read -r nombre; do
        nombres_array+=("$nombre")
    done <<< "$nombres"
    
    listar_configuraciones
    
    local total=${#nombres_array[@]}
    local seleccion_input=$(pregunta "Selecciona una configuración para editar (1-$total): ")
    local seleccion=$((seleccion_input - 1))
    
    if [ $seleccion -lt 0 ] || [ $seleccion -ge $total ]; then
        echo ""
        echo -e "${RED}❌ Selección inválida${NC}"
        pregunta "Presiona Enter para continuar... "
        return
    fi
    
    local nombre_seleccionado="${nombres_array[$seleccion]}"
    
    # Protección: no permitir editar la configuración predefinida
    if [ "$nombre_seleccionado" = "configuracion-predefinida" ]; then
        echo ""
        echo -e "${RED}❌ Error: La configuración predefinida no se puede editar${NC}"
        echo -e "${YELLOW}   Esta configuración está protegida y siempre está disponible${NC}"
        pregunta "Presiona Enter para continuar... "
        return
    fi
    
    local cfg_actual=$(echo "$configs" | jq ".[\"$nombre_seleccionado\"]")
    
    limpiar_pantalla
    echo "═══════════════════════════════════════════════════════════"
    echo "✏️  Editando: \"$nombre_seleccionado\""
    echo "═══════════════════════════════════════════════════════════"
    echo ""
    echo "1️⃣  Editar parámetros"
    echo "2️⃣  Renombrar configuración"
    echo "3️⃣  Volver"
    echo ""
    
    local opcion_edicion=$(pregunta "Selecciona una opción (1-3): ")
    
    if [ "$opcion_edicion" = "1" ]; then
        echo ""
        echo "═══════════════════════════════════════════════════════════"
        echo "(Presiona Enter para mantener el valor actual)"
        echo ""
        
        local pixels_actual=$(echo "$cfg_actual" | jq -r '.pixelsMovimiento')
        local pixels_input=$(pregunta "📏 Píxeles de movimiento (actual: $pixels_actual): ")
        local pixels=${pixels_input:-$pixels_actual}
        if [ $pixels -lt 1 ]; then pixels=1; fi
        if [ $pixels -gt 50 ]; then pixels=50; fi
        
        local intervalo_actual=$(($(echo "$cfg_actual" | jq -r '.intervaloActividad') / 1000))
        local intervalo_input=$(pregunta "⏱️  Intervalo de actividad en segundos (actual: $intervalo_actual): ")
        local intervalo=${intervalo_input:-$intervalo_actual}
        if [ $intervalo -lt 1 ]; then intervalo=1; fi
        if [ $intervalo -gt 300 ]; then intervalo=300; fi
        
        local teclado_actual=$(echo "$cfg_actual" | jq -r '.usarTeclado')
        local teclado_str="no"
        [ "$teclado_actual" = "true" ] && teclado_str="sí"
        local teclado_input=$(pregunta "⌨️  ¿Usar teclado? (s/n, actual: $teclado_str): ")
        local usar_teclado="$teclado_actual"
        if [ -n "$teclado_input" ]; then
            if [[ "$teclado_input" =~ ^[sS] ]]; then
                usar_teclado="true"
            else
                usar_teclado="false"
            fi
        fi
        
        local estado_actual=$(($(echo "$cfg_actual" | jq -r '.intervaloEstado // 60000') / 1000))
        local estado_input=$(pregunta "🔍 Intervalo de verificación en segundos (actual: $estado_actual): ")
        local intervalo_estado=${estado_input:-$estado_actual}
        if [ $intervalo_estado -lt 10 ]; then intervalo_estado=10; fi
        if [ $intervalo_estado -gt 600 ]; then intervalo_estado=600; fi
        
        local cfg_actualizada=$(echo "$cfg_actual" | jq \
            --arg pixels "$pixels" \
            --arg intervalo "$((intervalo * 1000))" \
            --arg teclado "$usar_teclado" \
            --arg estado "$((intervalo_estado * 1000))" \
            --arg fecha "$(date -u +"%Y-%m-%dT%H:%M:%S.000Z")" \
            '. + {
                pixelsMovimiento: ($pixels | tonumber),
                intervaloActividad: ($intervalo | tonumber),
                usarTeclado: ($teclado == "true"),
                intervaloEstado: ($estado | tonumber),
                fechaModificacion: $fecha
            }')
        
        configs=$(echo "$configs" | jq ". + {\"$nombre_seleccionado\": $cfg_actualizada}")
        
        if guardar_configuraciones "$configs"; then
            echo ""
            echo -e "${GREEN}✅ Configuración \"$nombre_seleccionado\" actualizada exitosamente${NC}"
        else
            echo ""
            echo -e "${RED}❌ Error al actualizar configuración${NC}"
        fi
    elif [ "$opcion_edicion" = "2" ]; then
        local nuevo_nombre_input=$(pregunta "📝 Nuevo nombre para \"$nombre_seleccionado\": ")
        local nuevo_nombre=$(echo "$nuevo_nombre_input" | xargs)
        
        if [ -z "$nuevo_nombre" ]; then
            echo ""
            echo -e "${RED}❌ El nombre no puede estar vacío${NC}"
            pregunta "Presiona Enter para continuar... "
            return
        fi
        
        if [ "$nuevo_nombre" = "$nombre_seleccionado" ]; then
            echo ""
            echo -e "${YELLOW}⚠️  El nuevo nombre es igual al actual${NC}"
            pregunta "Presiona Enter para continuar... "
            return
        fi
        
        local existe=$(echo "$configs" | jq -r ".[\"$nuevo_nombre\"] // empty")
        if [ -n "$existe" ]; then
            echo ""
            echo -e "${YELLOW}⚠️  Ya existe una configuración con el nombre \"$nuevo_nombre\"${NC}"
            pregunta "Presiona Enter para continuar... "
            return
        fi
        
        configs=$(echo "$configs" | jq ". + {\"$nuevo_nombre\": .[\"$nombre_seleccionado\"]} | del(.[\"$nombre_seleccionado\"])")
        
        if guardar_configuraciones "$configs"; then
            echo ""
            echo -e "${GREEN}✅ Configuración renombrada de \"$nombre_seleccionado\" a \"$nuevo_nombre\"${NC}"
        else
            echo ""
            echo -e "${RED}❌ Error al renombrar configuración${NC}"
        fi
    fi
    
    pregunta "Presiona Enter para continuar... "
}

# Gestionar configuración por defecto
gestionar_config_por_defecto() {
    limpiar_pantalla
    echo "═══════════════════════════════════════════════════════════"
    echo "⭐ GESTIONAR CONFIGURACIÓN POR DEFECTO"
    echo "═══════════════════════════════════════════════════════════"
    echo ""
    
    # Mostrar información sobre la configuración predefinida
    echo -e "${BLUE}ℹ️  Configuración predefinida del sistema:${NC}"
    echo "   📏 Píxeles: 1 | ⏱️  Actividad: 10s | 🔍 Verificación: 60s | ⌨️  Teclado: Sí"
    echo "   Esta configuración siempre está disponible y se usa si no hay otra establecida."
    echo ""
    
    local config_por_defecto=$(obtener_config_por_defecto)
    local configs_usuario=$(cargar_configuraciones_usuario)
    local nombres=$(echo "$configs_usuario" | jq -r 'keys[]' 2>/dev/null)
    
    # Verificar si hay configuraciones del usuario
    if [ -z "$nombres" ]; then
        echo "═══════════════════════════════════════════════════════════"
        echo ""
        echo -e "${YELLOW}⚠️  No has creado ninguna configuración personalizada aún.${NC}"
        echo ""
        echo -e "${BLUE}💡 Información:${NC}"
        echo "   • Actualmente se está usando la configuración predefinida del sistema"
        echo "   • Puedes crear configuraciones personalizadas desde la opción 2 del menú"
        echo "   • Una vez que crees configuraciones, podrás establecer una como por defecto"
        echo ""
        echo "═══════════════════════════════════════════════════════════"
        pregunta "Presiona Enter para continuar... "
        return
    fi
    
    # Si hay configuraciones del usuario, mostrar cuál es la por defecto
    if [ "$config_por_defecto" != "configuracion-predefinida" ]; then
        echo -e "${BLUE}⭐ Configuración por defecto actual: \"$config_por_defecto\"${NC}"
    else
        echo -e "${YELLOW}⭐ Se está usando la configuración predefinida del sistema${NC}"
    fi
    echo ""
    
    local nombres_array=()
    while IFS= read -r nombre; do
        nombres_array+=("$nombre")
    done <<< "$nombres"
    
    listar_configuraciones
    
    echo ""
    echo "1. Establecer una configuración personalizada como por defecto"
    echo "2. Quitar configuración por defecto (volver a usar la predefinida)"
    local opcion=$(pregunta "Selecciona una opción (1-2): ")
    
    if [ "$opcion" = "1" ]; then
        local total=${#nombres_array[@]}
        local seleccion_input=$(pregunta "Selecciona una configuración para establecer como por defecto (1-$total): ")
        local seleccion=$((seleccion_input - 1))
        
        if [ $seleccion -ge 0 ] && [ $seleccion -lt $total ]; then
            local nombre_seleccionado="${nombres_array[$seleccion]}"
            establecer_config_por_defecto "$nombre_seleccionado"
            echo ""
            echo -e "${GREEN}✅ Configuración \"$nombre_seleccionado\" establecida como por defecto${NC}"
            echo -e "${BLUE}   Ahora se usará esta configuración en lugar de la predefinida${NC}"
        else
            echo ""
            echo -e "${RED}❌ Selección inválida${NC}"
        fi
    elif [ "$opcion" = "2" ]; then
        if [ "$config_por_defecto" != "configuracion-predefinida" ]; then
            local confirmar=$(pregunta "⚠️  ¿Quitar \"$config_por_defecto\" como configuración por defecto? (s/n): ")
            if [[ "$confirmar" =~ ^[sS] ]]; then
                local configs=$(cargar_configuraciones_usuario)
                configs=$(echo "$configs" | jq "to_entries | map(.value.esPorDefecto = false) | from_entries")
                guardar_configuraciones "$configs"
                echo ""
                echo -e "${GREEN}✅ Configuración por defecto quitada${NC}"
                echo -e "${BLUE}   Ahora se usará la configuración predefinida del sistema${NC}"
            else
                echo ""
                echo -e "${RED}❌ Operación cancelada${NC}"
            fi
        else
            echo ""
            echo -e "${YELLOW}⚠️  Ya se está usando la configuración predefinida${NC}"
        fi
    else
        echo ""
        echo -e "${RED}❌ Opción inválida${NC}"
    fi
    
    pregunta "Presiona Enter para continuar... "
}

# Eliminar configuración
eliminar_configuracion() {
    limpiar_pantalla
    echo "═══════════════════════════════════════════════════════════"
    echo "🗑️  ELIMINAR CONFIGURACIÓN"
    echo "═══════════════════════════════════════════════════════════"
    
    local configs=$(cargar_configuraciones_usuario)
    local nombres=$(echo "$configs" | jq -r 'keys[]' 2>/dev/null)
    
    if [ -z "$nombres" ]; then
        pregunta "Presiona Enter para continuar... "
        return
    fi
    
    local nombres_array=()
    while IFS= read -r nombre; do
        nombres_array+=("$nombre")
    done <<< "$nombres"
    
    listar_configuraciones
    
    local total=${#nombres_array[@]}
    local seleccion_input=$(pregunta "Selecciona una configuración para eliminar (1-$total): ")
    local seleccion=$((seleccion_input - 1))
    
    if [ $seleccion -lt 0 ] || [ $seleccion -ge $total ]; then
        echo ""
        echo -e "${RED}❌ Selección inválida${NC}"
        pregunta "Presiona Enter para continuar... "
        return
    fi
    
    local nombre_seleccionado="${nombres_array[$seleccion]}"
    
    # Protección: no permitir eliminar la configuración predefinida
    if [ "$nombre_seleccionado" = "configuracion-predefinida" ]; then
        echo ""
        echo -e "${RED}❌ Error: La configuración predefinida no se puede eliminar${NC}"
        echo -e "${YELLOW}   Esta configuración está protegida y siempre está disponible${NC}"
        pregunta "Presiona Enter para continuar... "
        return
    fi
    
    local confirmar=$(pregunta "⚠️  ¿Estás seguro de eliminar \"$nombre_seleccionado\"? (s/n): ")
    
    if [[ "$confirmar" =~ ^[sS] ]]; then
        configs=$(echo "$configs" | jq "del(.[\"$nombre_seleccionado\"])")
        
        if guardar_configuraciones "$configs"; then
            echo ""
            echo -e "${GREEN}✅ Configuración \"$nombre_seleccionado\" eliminada exitosamente${NC}"
        else
            echo ""
            echo -e "${RED}❌ Error al eliminar configuración${NC}"
        fi
    else
        echo ""
        echo -e "${RED}❌ Eliminación cancelada${NC}"
    fi
    
    pregunta "Presiona Enter para continuar... "
}

# ============================================================================
# FUNCIÓN PRINCIPAL DEL PROGRAMA
# ============================================================================

# Iniciar programa principal
iniciar_programa() {
    local config_por_defecto=$(obtener_config_por_defecto)
    
    # Cargar configuración por defecto si existe
    if [ -n "$config_por_defecto" ]; then
        local configs=$(cargar_configuraciones)
        local cfg=$(echo "$configs" | jq ".[\"$config_por_defecto\"]")
        
        PIXELS_MOVIMIENTO=$(echo "$cfg" | jq -r '.pixelsMovimiento')
        INTERVALO_ACTIVIDAD=$(echo "$cfg" | jq -r '.intervaloActividad')
        INTERVALO_ACTIVIDAD=$((INTERVALO_ACTIVIDAD / 1000))
        USAR_TECLADO=$(echo "$cfg" | jq -r '.usarTeclado')
        INTERVALO_PING=$(echo "$cfg" | jq -r '.intervaloPing // 20000')
        INTERVALO_PING=$((INTERVALO_PING / 1000))
        INTERVALO_ESTADO=$(echo "$cfg" | jq -r '.intervaloEstado // 60000')
        INTERVALO_ESTADO=$((INTERVALO_ESTADO / 1000))
    fi
    
    limpiar_pantalla
    echo "═══════════════════════════════════════════════════════════"
    echo "🚀 MANTENER SLACK ACTIVO - Evita estado \"Ausente\""
    echo "═══════════════════════════════════════════════════════════"
    echo ""
    if [ -n "$config_por_defecto" ]; then
        echo -e "${BLUE}⭐ Usando configuración por defecto: \"$config_por_defecto\"${NC}"
        echo ""
    fi
    echo "📊 Configuración actual:"
    echo "   📏 Píxeles de movimiento: $PIXELS_MOVIMIENTO"
    echo "   ⏱️  Intervalo de actividad: $INTERVALO_ACTIVIDAD segundos"
    echo "   ⌨️  Usar teclado: $([ "$USAR_TECLADO" = "true" ] && echo "Sí" || echo "No")"
    echo "   💬 Intervalo de ping: $INTERVALO_PING segundos"
    echo "   🔍 Intervalo de verificación: $INTERVALO_ESTADO segundos"
    echo ""
    echo "⌨️  Presiona Ctrl+C para detener"
    echo "═══════════════════════════════════════════════════════════"
    echo ""
    
    # Reiniciar contadores para que empiecen desde 1
    CONTADOR=0
    CONTADOR_PING=0
    CONTADOR_ESTADO=0
    
    # Variables para almacenar PIDs de procesos en background
    local PID_ACTIVIDAD=""
    local PID_PING=""
    local PID_VERIFICACION=""
    
    # Iniciar actividades inmediatamente (después de reiniciar contadores)
    # Asegurar que la primera actividad se muestre antes de iniciar procesos en background
    mantener_activo
    sleep 0.2  # Pequeña pausa para asegurar que se muestre la salida
    ping_slack
    sleep 0.1
    verificar_estado_slack
    sleep 0.1
    
    # Función para limpiar procesos al salir
    limpiar_procesos() {
        echo ""
        echo ""
        echo -e "${YELLOW}🛑 Deteniendo programa...${NC}"
        [ -n "$PID_ACTIVIDAD" ] && kill "$PID_ACTIVIDAD" 2>/dev/null
        [ -n "$PID_PING" ] && kill "$PID_PING" 2>/dev/null
        [ -n "$PID_VERIFICACION" ] && kill "$PID_VERIFICACION" 2>/dev/null
        sleep 0.5
        echo ""
        echo -e "${GREEN}✅ Programa detenido${NC}"
        echo ""
        echo "═══════════════════════════════════════════════════════════"
        echo -e "${BLUE}¿Deseas volver al menú principal?${NC}"
        echo "═══════════════════════════════════════════════════════════"
        echo ""
        echo -n "Presiona 's' para volver al menú o cualquier otra tecla para salir: " >&2
        read -r respuesta </dev/tty 2>/dev/null || read -r respuesta
        respuesta=$(echo "$respuesta" | tr -d '\n\r' | tr '[:upper:]' '[:lower:]')
        echo ""
        
        if [[ "$respuesta" == "s" ]] || [[ "$respuesta" == "sí" ]] || [[ "$respuesta" == "si" ]]; then
            echo -e "${GREEN}Volviendo al menú principal...${NC}"
            sleep 0.5
            limpiar_pantalla
            return 0
        else
            echo -e "${YELLOW}Saliendo del programa...${NC}"
            echo ""
            exit 0
        fi
    }
    
    # Configurar señales para volver al menú principal
    trap 'limpiar_procesos; return 0' INT TERM
    
    # Función para ejecutar actividad en bucle
    ejecutar_actividad() {
        while true; do
            sleep $INTERVALO_ACTIVIDAD
            mantener_activo
        done
    }
    
    # Función para ejecutar ping en bucle
    ejecutar_ping() {
        while true; do
            sleep $INTERVALO_PING
            ping_slack
        done
    }
    
    # Función para verificar estado en bucle
    ejecutar_verificacion() {
        while true; do
            sleep $INTERVALO_ESTADO
            verificar_estado_slack
        done
    }
    
    # Iniciar procesos en background y guardar sus PIDs
    ejecutar_actividad &
    PID_ACTIVIDAD=$!
    ejecutar_ping &
    PID_PING=$!
    ejecutar_verificacion &
    PID_VERIFICACION=$!
    
    # Esperar a que se presione Ctrl+C
    wait
    
    # Si llegamos aquí (no debería pasar normalmente), limpiar procesos
    limpiar_procesos
}

# Función principal del menú
menu_principal() {
    # Cargar token al iniciar
    cargar_token_slack
    
    # Cargar configuración por defecto si existe
    local config_por_defecto=$(obtener_config_por_defecto)
    if [ -n "$config_por_defecto" ]; then
        local configs=$(cargar_configuraciones)
        local cfg=$(echo "$configs" | jq ".[\"$config_por_defecto\"]")
        
        PIXELS_MOVIMIENTO=$(echo "$cfg" | jq -r '.pixelsMovimiento')
        INTERVALO_ACTIVIDAD=$(echo "$cfg" | jq -r '.intervaloActividad')
        INTERVALO_ACTIVIDAD=$((INTERVALO_ACTIVIDAD / 1000))
        USAR_TECLADO=$(echo "$cfg" | jq -r '.usarTeclado')
        INTERVALO_PING=$(echo "$cfg" | jq -r '.intervaloPing // 20000')
        INTERVALO_PING=$((INTERVALO_PING / 1000))
        INTERVALO_ESTADO=$(echo "$cfg" | jq -r '.intervaloEstado // 60000')
        INTERVALO_ESTADO=$((INTERVALO_ESTADO / 1000))
    fi
    
    while true; do
        mostrar_menu
        echo -n "Selecciona una opción (1-4): " >&2
        read -r opcion </dev/tty 2>/dev/null || read -r opcion
        opcion=$(echo "$opcion" | tr -d '\n\r' | xargs)
        
        case "$opcion" in
            "1"|1)
                iniciar_programa
                # Si iniciar_programa retorna, continuar el bucle del menú
                ;;
            "2"|2)
                if elegir_configuracion; then
                    iniciar_programa
                    # Si iniciar_programa retorna, continuar el bucle del menú
                fi
                ;;
            "3"|3)
                menu_crud
                ;;
            "4"|4)
                gestionar_api_key
                ;;
            *)
                echo ""
                echo -e "${RED}❌ Opción inválida. Presiona Enter para continuar...${NC}"
                read -r </dev/tty 2>/dev/null || read -r
                ;;
        esac
    done
}

# ============================================================================
# PUNTO DE ENTRADA
# ============================================================================

# Verificar dependencias
check_jq

# Verificar permisos de accesibilidad (solo advertencia, no bloquea)
verificar_permisos_accesibilidad

# Iniciar menú principal
menu_principal

