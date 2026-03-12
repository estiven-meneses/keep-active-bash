# =============================================================================
# Gestión del token de API de Slack (lectura, guardado, eliminación)
# =============================================================================

SLACK_TOKEN=""

cargar_token_slack() {
    if [ -f "$TOKEN_FILE" ]; then
        SLACK_TOKEN=$(cat "$TOKEN_FILE" | tr -d '\n\r ')
        [ -n "$SLACK_TOKEN" ] && return 0
    fi
    return 1
}

guardar_token_slack() {
    echo -n "$1" | tr -d '\n\r ' > "$TOKEN_FILE"
    SLACK_TOKEN="$1"
}

eliminar_token_slack() {
    rm -f "$TOKEN_FILE"
    SLACK_TOKEN=""
    return 0
}

token_configurado() {
    [ -n "$SLACK_TOKEN" ] && [ -f "$TOKEN_FILE" ]
}

mostrar_instrucciones_token() {
    echo ""
    echo -e "${BLUE}📌 Cómo obtener el token (proceso paso a paso):${NC}"
    echo ""
    echo "   1. Abre:  https://api.slack.com/apps"
    echo ""
    echo "   2. Si aún no tienes app:"
    echo "      • \"Create an App\" → \"From scratch\""
    echo "      • Nombre (ej. Keep Active) y elige tu workspace → \"Create App\""
    echo ""
    echo "   3. En el menú izquierdo haz clic en:  OAuth & Permissions"
    echo ""
    echo "   4. En \"Ámbitos de tokens de usuario\" (User Token Scopes):"
    echo "      • \"Agregar un ámbito de OAuth\" (Add an OAuth Scope)"
    echo "      • Escribe \"users\" en el buscador"
    echo "      • Elige:  users:read  (Ver miembros de un espacio de trabajo)"
    echo ""
    echo "   5. En el menú izquierdo haz clic en:  Install App"
    echo ""
    echo "   6. Pulsa \"Install to Workspace\" (o \"Reinstall to Workspace\")"
    echo "      y autoriza en la pantalla de Slack."
    echo ""
    echo "   7. En esa misma página verás \"User OAuth Token\" (empieza con xoxp-)."
    echo "      Haz clic en Copy y pégalo aquí en el script."
    echo ""
    echo -e "${YELLOW}   Si ves \"token_revoked\": repite desde Install App y copia el token nuevo.${NC}"
    echo ""
}
