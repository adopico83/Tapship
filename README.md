# Tapship

![Logo de Tapship: brújula de latón hecha reloj](docs/logo-tapship.jpg)

**Mis agentes de IA, a un toque de la muñeca.**

Tapship convierte un Garmin vívoactive 4S en el mando de mis agentes de IA. Cuando un agente necesita
algo de mí (aprobar un cambio, elegir entre dos opciones o saber si puedo atenderle), me llega una
**tarjeta** al reloj. La leo, toco y sigo con lo que estaba haciendo. No hace falta sacar el móvil ni
volver al ordenador.

El primer caso real: cuando se abre un PR en **Perfilio** y la CI está en verde, puedo fusionarlo desde la
muñeca, con doble confirmación y quedando registrado.

## Principios

- **El reloj decide, el servidor actúa.** El reloj nunca tiene tokens de GitHub, solo un token propio
  que se puede revocar.
- **Nada peligroso por accidente.** Para fusionar o para comentar en GitHub en mi nombre hay que
  confirmar dos veces, y el servidor vuelve a comprobar el PR y sus tests justo antes de hacerlo.
- **Todo queda apuntado.** Cada decisión se guarda en un registro que solo crece.
- **Mi salud es mía.** Pulso, estrés y Body Battery van solo a mi Supabase, con lo mínimo y durante
  7 días. Nunca van al repositorio.
- **Respetar mi cuerpo.** Si estoy entrenando o agotado, los agentes esperan.

## Arquitectura

```mermaid
flowchart LR
    subgraph Muñeca
        W["⌚ App Tapship<br/>(Monkey C, vívoactive 4S)"]
    end
    subgraph Móvil
        GC["Garmin Connect<br/>(puente Bluetooth)"]
        NT["ntfy<br/>(notificación)"]
    end
    subgraph Nube
        BE["Backend<br/>Vercel"]
        DB[("Supabase<br/>tarjetas · decisiones ·<br/>registro · salud")]
        MCP["Servidor MCP<br/>/api/mcp"]
    end
    GH["GitHub<br/>adopico83/perfilio"]
    AG["🤖 Agentes de IA<br/>(Claude Code, etc.)"]

    W <-- "makeWebRequest<br/>(JSON < 2 KB)" --> GC
    GC <-- HTTPS --> BE
    BE --> NT
    NT -. "notificación reflejada<br/>(vibra)" .-> W
    GH -- "webhook PR / CI<br/>(firmado)" --> BE
    BE -- "squash merge<br/>(token solo aquí)" --> GH
    BE <--> DB
    AG <-- "enviar_tarjeta ·<br/>esperar_decision ·<br/>leer_estado" --> MCP
    MCP <--> BE
```

Detalle de endpoints, tablas, herramientas MCP y secretos en [docs/arquitectura.md](docs/arquitectura.md).
Lo que el reloj puede y no puede hacer está en [docs/limites-del-reloj.md](docs/limites-del-reloj.md).

## Hoja de ruta

| Fase | Objetivo | Listo cuando… |
|---|---|---|
| **0. Diseño** | Documentar límites del reloj, arquitectura e instalación | Este PR está fusionado |
| **1. Tarjetas de prueba en el reloj** | App Monkey C que empareja con un código, lista tarjetas de prueba del backend y envía decisiones | Veo una tarjeta falsa en la muñeca, toco «Sí» y aparece en Supabase |
| **2. MVP: fusionar un PR real de Perfilio** | Webhook de GitHub, aviso por ntfy, doble confirmación y squash merge con token limitado a Perfilio | Fusiono un PR real de Perfilio desde la muñeca y queda en el registro |
| **3. MCP para cualquier agente** | Servidor MCP con `enviar_tarjeta`, `esperar_decision` y `leer_estado` | Un agente me hace una pregunta en el reloj y sigue con mi respuesta |
| **4. Estado del cuerpo** | El reloj envía pulso, estrés y Body Battery; regla de «no molestar» | Si estoy entrenando o agotado, las tarjetas esperan |
| **5. Tienda, portfolio y X** | Publicar en Connect IQ Store, caso de estudio en el portfolio y hilo en X | La app está en la tienda y el proyecto está contado |

### Más adelante

Ideas que se quitaron del MVP para no complicarlo. Mientras tanto, se hace a mano desde el panel de Supabase.

- **Telegram como aviso alternativo**, por si ntfy no llega bien al reloj.
- **Página `/log`** para ver el registro de decisiones (ahora: tabla `audit_log` en Supabase).
- **Páginas `/devices` y `/agents`** para revocar relojes y claves de agente (ahora: poner `revoked_at` en Supabase).
- **`pg_cron`** (tareas programadas dentro de la base de datos) para borrar los datos de salud de más de 7 días
  (ahora: el backend los borra al guardar una muestra nueva).

## Documentación

- [docs/limites-del-reloj.md](docs/limites-del-reloj.md): API, memoria, red, fondo, avisos y sensores del vívoactive 4S.
- [docs/arquitectura.md](docs/arquitectura.md): endpoints, tablas de Supabase, herramientas MCP y secretos.
- [docs/instalar-en-el-reloj.md](docs/instalar-en-el-reloj.md): cargar el `.prg` por USB desde Windows.

## Estado

**Fase 0 (diseño):** hecha.

**Fase 1 («hola reloj»): código listo, falta probarlo en el reloj.** Guía paso a paso en [docs/fase-1.md](docs/fase-1.md).

- ✅ Backend en `backend/`: `GET /api/watch/cards`, `POST /api/watch/decision`, migración de Supabase
  (`cards`, `decisions`, `audit_log`), script con 3 tarjetas de prueba y tests (endpoints y SQL).
- ✅ App del reloj en `watch/`: lista de tarjetas, Aprobar o Rechazar con botones y toques, recargar,
  y mensajes de error claros (sin móvil, sin red, 401).
- ⏳ Compilar con el SDK de Garmin y probar en el simulador y en el reloj (no se pudo compilar en la nube).
- ✅ Icono del lanzador (30×30, paleta de 64 colores del vívoactive 4S) generado desde
  `docs/logo-tapship.jpg`.
