# =============================================================================
# Menús: API Key y menú principal
# =============================================================================

gestionar_api_key() {
    while true; do
        clear
        echo "--- API Key de Slack ---"
        echo ""

        if token_configurado; then
            echo -e "${GREEN}✅ Token configurado${NC} (${SLACK_TOKEN:0:12}...)"
            echo "1. Cambiar token    2. Eliminar token    3. Ver instrucciones    4. Volver"
        else
            echo -e "${YELLOW}Token no configurado${NC} (opcional: para ver tu estado 🟢/🟡)"
            echo "1. Configurar token    2. Ver instrucciones    3. Volver"
        fi
        echo ""

        local op
        op=$(pregunta "Opción: ")

        if token_configurado; then
            case "$op" in
                1)
                    mostrar_instrucciones_token
                    token_input=$(pregunta "Pega tu nuevo token: ")
                    token_input=$(echo "$token_input" | tr -d '\n\r ')
                    [ -n "$token_input" ] && guardar_token_slack "$token_input" && echo -e "${GREEN}Token actualizado.${NC}"
                    pregunta "Enter para continuar... "
                    ;;
                2)
                    eliminar_token_slack
                    echo -e "${GREEN}Token eliminado.${NC}"
                    pregunta "Enter para continuar... "
                    ;;
                3)
                    mostrar_instrucciones_token
                    pregunta "Enter para continuar... "
                    ;;
                4)
                    return
                    ;;
                *)
                    echo -e "${RED}Opción no válida${NC}"
                    sleep 1
                    ;;
            esac
        else
            case "$op" in
                1)
                    mostrar_instrucciones_token
                    token_input=$(pregunta "Pega tu token aquí: ")
                    token_input=$(echo "$token_input" | tr -d '\n\r ')
                    [ -n "$token_input" ] && guardar_token_slack "$token_input" && echo -e "${GREEN}Token guardado.${NC}"
                    pregunta "Enter para continuar... "
                    ;;
                2)
                    mostrar_instrucciones_token
                    pregunta "Enter para continuar... "
                    ;;
                3)
                    return
                    ;;
                *)
                    echo -e "${RED}Opción no válida${NC}"
                    sleep 1
                    ;;
            esac
        fi
    done
}

iniciar_programa() {
    clear
    echo "--- Mantener Slack activo ---"
    echo "   Actividad cada ${INTERVALO_ACTIVIDAD}s | Estado cada ${INTERVALO_ESTADO}s"
    echo "   Ctrl+C para detener"
    echo ""

    CONTADOR=0
    CONTADOR_ESTADO=0
    mantener_activo
    sleep 0.3
    verificar_estado_slack

    limpiar_al_salir() {
        echo ""
        echo -e "${YELLOW}Deteniendo...${NC}"
        # Matar procesos en segundo plano
        kill $PID_A $PID_V 2>/dev/null
        # Restaurar comportamiento de Ctrl+C para el menú
        trap - INT TERM
        echo -e "${GREEN}Detenido.${NC}"
        echo ""
        return 0
    }
    trap 'limpiar_al_salir' INT TERM

    while true; do sleep $INTERVALO_ACTIVIDAD; mantener_activo; done &
    PID_A=$!
    while true; do sleep $INTERVALO_ESTADO; verificar_estado_slack; done &
    PID_V=$!
    
    # Esperar a que los procesos terminen o se reciba una señal
    wait $PID_A $PID_V 2>/dev/null
    return 0
}

menu_principal() {
    cargar_token_slack

    while true; do
        clear
        echo "════════════════════════════"
        echo "  MANTENER SLACK ACTIVO"
        echo "════════════════════════════"
        echo ""
        echo "  1. Iniciar (mantener activo)"
        echo "  2. Configurar API Key (ver estado 🟢/🟡)"
        echo "  3. Salir"
        echo ""

        local op
        op=$(pregunta "Elige (1-3): ")

        case "$op" in
            1)
                iniciar_programa
                ;;
            2)
                gestionar_api_key
                ;;
            3)
                echo "Hasta luego."
                exit 0
                ;;
            *)
                echo -e "${RED}Opción no válida${NC}"
                sleep 1
                ;;
        esac
    done
}
