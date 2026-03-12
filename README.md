# Keep Slack Activo

Script para macOS que simula actividad (ratón/tecla) para que Slack no te marque como ausente. Opcionalmente puede leer tu estado 🟢/🟡 en Slack con un token de API.

## Estructura del proyecto

```
keep-active-bash/
├── KeepSlackActivo.command   # Punto de entrada (doble clic o Terminal)
├── lib/                      # Módulos reutilizables
│   ├── config.sh             # Rutas, constantes, contadores
│   ├── colors.sh             # Códigos de color para terminal
│   ├── utils.sh              # jq, pregunta(), obtener_hora()
│   ├── token.sh              # Carga/guardado del token de Slack
│   ├── slack_api.sh          # Llamada a API de presencia
│   ├── activity.sh           # Actividad simulada y permisos
│   └── menu.sh               # Menús principal y API Key
├── configs/                  # Datos locales (no versionados)
│   └── slack_token.txt       # Token de API (creado al configurar)
└── README.md
```

El script principal solo hace: definir `SCRIPT_DIR`, cargar los módulos de `lib/` y arrancar el menú. Toda la lógica está en `lib/` por responsabilidad.

## Uso

1. Doble clic en `KeepSlackActivo.command` (o ejecutar en Terminal).
2. Opción **1** para iniciar.
3. Opción **2** para configurar el token (solo si quieres ver el estado en Slack).

## Token

El token se guarda en `configs/slack_token.txt` (no se sube al repo). Obtén un **User OAuth Token** en [api.slack.com](https://api.slack.com/apps) → tu app → OAuth & Permissions → Install App → User OAuth Token.

## Requisitos

- macOS, Terminal.
- `jq` (el script intenta instalarlo con Homebrew si falta).
- Permisos de **Accesibilidad** para Terminal (Preferencias del Sistema → Seguridad y Privacidad → Privacidad → Accesibilidad).
