# =============================================================================
# Actividad simulada y permisos de accesibilidad
# =============================================================================

verificar_permisos_accesibilidad() {
    local test_result
    test_result=$(osascript -e 'tell application "System Events" to get mouse location' 2>&1)

    if [[ "$test_result" == *"Not authorized"* ]] || [[ "$test_result" == *"-10004"* ]]; then
        echo ""
        echo -e "${YELLOW}⚠️  Necesitas dar permisos de Accesibilidad a Terminal:${NC}"
        echo "   Preferencias del Sistema → Seguridad y Privacidad → Privacidad → Accesibilidad"
        echo "   Añade Terminal (o iTerm) y vuelve a ejecutar."
        echo ""
        read -r -p "Enter para continuar de todas formas... " </dev/tty 2>/dev/null || true
        clear
    fi
}

mantener_activo() {
    CONTADOR=$((CONTADOR + 1))
    echo -e "${BLUE}🔄 Actividad #${CONTADOR} - $(obtener_hora)${NC}"
    osascript -e 'tell application "System Events" to key code 56' 2>/dev/null
    echo -e "${GREEN}🖱️  Actividad enviada${NC}"
    [ "$USAR_TECLADO" = "true" ] && echo -e "${GREEN}⌨️  Tecla simulada${NC}"
    echo ""
}
