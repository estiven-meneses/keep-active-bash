# =============================================================================
# Utilidades: dependencias, entrada de usuario, hora
# =============================================================================

# Comprueba que jq esté instalado; si no, intenta instalarlo con Homebrew
check_jq() {
    if ! command -v jq &> /dev/null; then
        echo -e "${YELLOW}Se necesita jq. Instalando con Homebrew...${NC}"
        command -v brew &> /dev/null && brew install jq || {
            echo -e "${RED}Instala: brew install jq${NC}"
            exit 1
        }
    fi
}

# Muestra un mensaje y lee una línea del usuario (normalizada sin saltos)
pregunta() {
    echo -n "$1" >&2
    read -r r </dev/tty 2>/dev/null || read -r r
    echo "$r" | tr -d '\n\r' | xargs
}

# Devuelve la hora actual en formato HH:MM:SS
obtener_hora() {
    date +"%H:%M:%S"
}
