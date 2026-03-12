# =============================================================================
# Llamadas a la API de Slack (estado de presencia)
# =============================================================================

verificar_estado_slack() {
    CONTADOR_ESTADO=$((CONTADOR_ESTADO + 1))

    if ! token_configurado; then
        echo -e "${YELLOW}⚠️  Sin API Key: no se verifica estado. Configúralo en opción 2.${NC}"
        return
    fi

    local response
    response=$(curl -s --max-time 5 -X POST "https://slack.com/api/users.getPresence" \
        -H "Authorization: Bearer $SLACK_TOKEN" \
        -H "Content-Type: application/json" 2>/dev/null)

    local ok
    ok=$(echo "$response" | jq -r '.ok' 2>/dev/null)
    local presence
    presence=$(echo "$response" | jq -r '.presence' 2>/dev/null)

    if [ "$ok" = "true" ] && [ -n "$presence" ]; then
        echo ""
        if [ "$presence" = "active" ]; then
            echo -e "${GREEN}✅ Estado Slack: 🟢 ACTIVO${NC}"
        else
            echo -e "${YELLOW}⚠️  Estado Slack: 🟡 AUSENTE${NC}"
        fi
        echo ""
    else
        local err
        err=$(echo "$response" | jq -r '.error // "desconocido"' 2>/dev/null)
        echo -e "${RED}Error estado: ${err}${NC}"
        [ "$err" = "token_revoked" ] && echo -e "${YELLOW}   → Genera un token nuevo en opción 2 (API Key)${NC}"
    fi
}
