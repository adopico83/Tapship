# Arquitectura de Tapship

> Documento de diseño (Fase 0). Aún no hay código. Los límites del reloj en los que se apoya están en
> [limites-del-reloj.md](limites-del-reloj.md).

## Piezas

| Pieza | Dónde vive | Qué hace | Qué secretos ve |
|---|---|---|---|
| **App del reloj** (Monkey C) | vívoactive 4S | Lista tarjetas, deja aprobar, rechazar o elegir una respuesta. Lee pulso, estrés y Body Battery | Solo su **token de dispositivo** |
| **Garmin Connect** (móvil) | Android/iOS | Hace de puente: las peticiones del reloj salen a internet desde aquí | Ninguno propio |
| **Backend** | Vercel (funciones) | Buzón de tarjetas y decisiones. Webhook de GitHub. Fusiona los PR | Token de GitHub, clave de servicio de Supabase, secreto del webhook |
| **Base de datos** | Supabase (Postgres) | Tarjetas, decisiones, registro y estado del cuerpo | — |
| **Servidor MCP** | Vercel, en `/api/mcp` | Herramientas para que cualquier agente me mande tarjetas | Claves de agente (en la BD solo su hash) |
| **Avisos** | ntfy → móvil → reloj | Hace vibrar el reloj cuando hay algo nuevo | Token de ntfy |

```mermaid
sequenceDiagram
    autonumber
    participant GH as GitHub (perfilio)
    participant BE as Backend (Vercel)
    participant DB as Supabase
    participant N as ntfy → móvil
    participant W as Reloj (Tapship)

    GH->>BE: webhook pull_request / check_run (firmado)
    BE->>BE: verifica firma HMAC
    BE->>DB: crea o actualiza la tarjeta del PR
    BE->>N: "Perfilio #12 listo para fusionar"
    N-->>W: notificación del móvil (vibra)
    W->>BE: GET /api/watch/inbox
    BE-->>W: lista corta (< 2 KB)
    W->>BE: POST decisión "fusionar" (paso 1)
    BE->>GH: lee el PR y los check runs del head.sha
    BE-->>W: "¿Seguro? Squash de #12" + confirm_id (60 s)
    W->>BE: POST decisión paso 2 + confirm_id
    BE->>GH: vuelve a comprobar y PUT /merge (squash, sha fijo)
    BE->>DB: guarda la decisión y el resultado en el registro
    BE-->>W: "Fusionado ✔" o motivo del fallo
```

## Cómo me avisa si el reloj no puede

El vívoactive 4S tiene API 3.3: no tiene `Notifications.showNotification()` (llegó en la 5.1) y
`requestApplicationWake()` desde el fondo no vibra de forma fiable. Por eso:

1. **Aviso principal: notificación en el móvil que se ve en el reloj.** El backend publica en un tema
   privado de **ntfy** (app de Android/iOS que usa notificaciones estándar). Garmin Connect la reenvía
   al reloj como notificación inteligente y el reloj vibra.
   - Texto corto y sin datos sensibles: `Tapship · Perfilio #12 listo para fusionar`.
   - En Garmin Connect: *Ajustes > Notificaciones > Notificaciones de apps* → permitir ntfy.
   - Tema de ntfy con nombre aleatorio y token de acceso; nunca un tema público adivinable.
2. **Respaldo:** el servicio de fondo de la app consulta `GET /api/watch/inbox/count` cada
   **15 minutos** (el mínimo es 5, pero así se gasta menos batería) y, si hay algo urgente, llama a
   `requestApplicationWake("Tapship: 1 tarjeta")` dentro de `onTemporalEvent`.
3. **Con la app abierta**: comprueba el buzón cada 30 s y vibra con `Attention.vibrate()` cuando
   llega una tarjeta.

Flujo para mí: vibra → miro la notificación → abro Tapship (atajo en un botón o en favoritos) → decido.

## Endpoints del backend

Todo con HTTPS. Las respuestas al reloj son JSON plano y de menos de 2 KB, con los números enviados
como texto para evitar los fallos de conversión del reloj.

### Para el reloj (`Authorization: Bearer <token de dispositivo>`)

> **Fase 1** (provisional, ver [fase-1.md](fase-1.md)): token de desarrollo `TAPSHIP_DEV_TOKEN` y solo dos
> endpoints, `GET /api/watch/cards` (pendientes, máx. 5, cada una con sus opciones) y
> `POST /api/watch/decision` (`{ card_id, option_id }`, una sola confirmación). La tabla de abajo es el
> diseño completo de la Fase 2.

| Método y ruta | Qué hace | Respuesta (resumen) |
|---|---|---|
| `POST /api/watch/pair` | Primer arranque: pide emparejarse. No necesita token. Envía `{ part_number, pair_secret_hash }` | `{ "code": "482913", "pair_id": "…", "ttl": "120" }` |
| `GET /api/watch/pair/:pair_id` | El reloj pregunta si ya aprobé el código. Envía `pair_secret` | `{ "status": "pending" \| "approved" \| "expired", "token": "…" }` (el token solo una vez) |

Estos dos endpoints no llevan token, así que tienen sus propias defensas (ver [Emparejamiento](#emparejamiento)).
| `GET /api/watch/inbox/count` | Para el fondo: casi no ocupa | `{ "n": "2", "urgent": "1" }` |
| `GET /api/watch/inbox` | Hasta 5 tarjetas pendientes, resumidas | `[{ "id", "t": título≤40, "k": tipo, "u": urgencia }]` |
| `GET /api/watch/cards/:id` | Detalle de una tarjeta | `{ "t", "b": texto≤240, "opts": [{id,label}]≤4, "double": "1" }` |
| `POST /api/watch/cards/:id/decision` | Paso 1: elijo opción | Si la opción pide doble confirmación → `{ "confirm_id", "q": "¿Seguro…?", "ttl": "60" }`; si no → `{ "ok": "1" }` |
| `POST /api/watch/cards/:id/confirm` | Paso 2: `{ confirm_id }` | `{ "ok": "1", "msg": "Fusionado" }` o `{ "ok": "0", "msg": "CI en rojo" }` |
| `POST /api/watch/health` | Fase 4: `{ hr, stress, bb, active }` | `{ "ok": "1" }` |

### Para GitHub

| Método y ruta | Qué hace |
|---|---|
| `POST /api/github/webhook` | Recibe `pull_request` y `check_run` **solo de `adopico83/perfilio`** (para actualizar la tarjeta; la decisión de fusionar no se fía del webhook). Comprueba `X-Hub-Signature-256` (HMAC SHA-256 con comparación de tiempo constante) y no procesa dos veces la misma entrega (`X-GitHub-Delivery`). |

### Para agentes y el MCP (`Authorization: Bearer <clave de agente>`)

| Método y ruta | Qué hace |
|---|---|
| `POST /api/agent/cards` | Crea una tarjeta (tipo `question` o `info`; **nunca** `merge_pr`) |
| `GET /api/agent/cards/:id/decision?wait=25` | Espera la decisión hasta 25 s (long-poll; el límite lo pone Vercel) |
| `DELETE /api/agent/cards/:id` | Cancela una tarjeta que ya no hace falta |
| `GET /api/agent/state` | Estado resumido del cuerpo y si conviene molestar |
| `POST /api/mcp` | Servidor MCP (transporte HTTP «streamable») que llama a lo anterior |

### Para mí (web mínima con login de Supabase)

| Ruta | Qué hace |
|---|---|
| `/pair` | Escribo el código que muestra **mi** reloj, veo la hora y el modelo de la petición y la apruebo |

En el MVP solo existe `/pair`. Para ver el registro o revocar un reloj o una clave de agente se usa el
panel de Supabase (tabla `audit_log`, o poner `revoked_at` en `devices` o `agents`). Las páginas propias
están en «Más adelante» de la [hoja de ruta](../README.md#más-adelante).

## Emparejamiento

El reloj consigue su token de dispositivo así:

1. El reloj llama a `POST /api/watch/pair` con su `part_number` (de `System.getDeviceSettings()`) y el
   hash de un `pair_secret` aleatorio que genera y guarda en su memoria.
2. El backend crea un código de 6 cifras y lo muestra el reloj.
3. Yo entro en `/pair` con mi sesión iniciada, escribo el código y veo la petición: **hora a la que se
   pidió** (p. ej. «hoy 18:42:07, hace 25 s») y **modelo del dispositivo** (p. ej. «vívoactive 4S»).
   Si coincide con lo que acabo de hacer, pulso «Aprobar».
4. El reloj pregunta con `GET /api/watch/pair/:pair_id` y su `pair_secret`. Recibe el token una sola vez.

Defensas:

| Riesgo | Defensa |
|---|---|
| Alguien pide códigos sin parar | Límite por IP en `POST /pair`: **5 por hora**. Luego responde `429` |
| Alguien consulta el estado sin parar | Límite por IP en `GET /pair/:id`: **30 por minuto** (el reloj pregunta cada 5 s) |
| Adivinar el código en `/pair` | **5 intentos fallidos** por código: luego se anula. Además, máximo 10 intentos fallidos por hora en mi cuenta |
| Un código viejo sigue valiendo | Caduca a los **2 minutos**. Solo puede haber una petición pendiente: una nueva anula la anterior |
| Robar el token conociendo el `pair_id` | Hace falta el `pair_secret`, que solo tiene el reloj que pidió el código |
| Aprobar el reloj de otro | `/pair` enseña la hora y el modelo; si no cuadran, no se aprueba |

Los límites se guardan en la tabla `rate_limits` de Supabase (ventana fija por minuto u hora). El modelo
lo declara el propio reloj, así que sirve de pista, no de prueba.

> **Regla de oro: solo apruebo un código que estoy viendo en mi propio reloj, en mi muñeca, en ese
> momento.** Nadie debe pasarme un código por mensaje, correo o teléfono, y yo no apruebo ninguno que
> me llegue así. Quien consiga que apruebe su código podría ver mis tarjetas y decidir en mi nombre.

## Fusionar un PR de Perfilio (MVP, Fase 2)

Reglas que el backend comprueba **en el paso 1 y otra vez en el paso 2**, leyendo GitHub en ese momento
(no se fía de lo que diga la tarjeta):

1. El repositorio es exactamente `adopico83/perfilio` (lista blanca fija en el código).
2. El PR está abierto y no es borrador.
3. **Tests en verde, comprobados uno a uno.** `mergeable_state == "clean"` no basta: si los checks no
   son obligatorios en la protección de `main`, GitHub puede decir `clean` con tests fallando o sin
   ejecutar. Por eso el backend lee los check runs del commit:
   `GET /repos/adopico83/perfilio/commits/{head.sha}/check-runs?filter=latest&per_page=100`
   y exige que existan **estos cuatro** con `status == "completed"` y `conclusion == "success"`:
   **`check`, `e2e`, `gitleaks` e `ids-reales`** (en GitHub Actions, el nombre del check run es el
   nombre del job en el workflow de Perfilio).

   - La lista es fija en el código del backend, no la decide la tarjeta ni el agente.
   - Si hay varios runs con el mismo nombre (porque se relanzó), cuenta el más reciente.
   - Si **falta** alguno, está **en curso** o no está en `success` (`failure`, `cancelled`, `skipped`,
     `neutral`, `timed_out`…), **no se fusiona** y la tarjeta lo explica en corto: `Falta e2e`,
     `gitleaks: failure`, `e2e en curso`. Mientras alguno esté en curso, la tarjeta queda en `waiting_ci`
     y el botón «Fusionar» no aparece.
4. `mergeable == true` (sin conflictos) y `mergeable_state` distinto de `dirty`, `blocked` o `unknown`.
   Si no, no se fusiona y el reloj muestra el motivo.
5. El `head.sha` actual es el mismo que vi en la tarjeta. Si alguien empuja otro commit entre medias,
   la tarjeta se invalida y hay que volver a decidir.
6. El `confirm_id` existe, es de esta tarjeta y de este reloj, no ha caducado (60 s) y no se ha usado.

Después: `PUT /repos/adopico83/perfilio/pulls/{n}/merge` con `merge_method: "squash"` y `sha: <head.sha>`
(GitHub rechaza la fusión si la rama ha cambiado). Se guarda el resultado, sea bueno o malo.

Opciones de la tarjeta de un PR (**todas con doble confirmación**):
- **Fusionar**.
- **Rechazar**: deja un comentario en el PR («Rechazado desde Tapship») y lo apunta en el registro.
  No cierra el PR, para que un toque sin querer no tenga un efecto difícil de deshacer.
- **Respuestas preparadas**: dejan un comentario en el PR: «Revisa los tests», «Lo miro en el
  ordenador», «Divide este PR».

### Comentarios en mi nombre

El token es mío, así que en GitHub el comentario aparece **como si lo hubiera escrito yo**. Por eso se
trata igual que la fusión:

1. Primer toque: el reloj muestra el texto exacto y dónde va:
   `¿Comentar en Perfilio #12 como adopico83: «Revisa los tests»?`
2. Segundo toque con el `confirm_id` (60 s, un solo uso). Sin él no se publica nada.
3. El backend vuelve a comprobar que el PR sigue abierto y en `adopico83/perfilio`, y publica con
   `POST /repos/adopico83/perfilio/issues/{n}/comments`.
4. Queda en `audit_log`: `comment_requested` (paso 1), `comment_confirmed` y `commented` (con el
   texto y la URL del comentario) o `comment_failed` (con el motivo).

Los textos son fijos en el backend: el reloj solo envía el `option_id`, nunca texto libre.
Para publicar comentarios basta el permiso **Pull requests: write** que ya tiene el token.

## Tablas de Supabase

Todas con **RLS activado y sin políticas para `anon`**: solo el backend accede, con la clave de servicio.

```sql
-- Relojes emparejados
devices (
  id uuid pk, name text, token_hash text,        -- sha-256 del token, nunca el token
  created_at timestamptz, last_seen_at timestamptz, revoked_at timestamptz
)

pairings (
  id uuid pk, code text,                          -- 6 cifras, caduca a los 2 min
  pair_secret_hash text,                          -- solo el reloj que la pidió recoge el token
  part_number text, device_model text,            -- p. ej. "006-B3224-00" → "vívoactive 4S"
  ip_hash text,                                   -- hash de la IP, para el límite de peticiones
  requested_at timestamptz, expires_at timestamptz,
  failed_attempts smallint default 0,             -- intentos fallidos contra este código
  approved_at timestamptz null, token_delivered_at timestamptz null,
  device_id uuid null
)

rate_limits (key text, window_start timestamptz, hits int, primary key (key, window_start))

-- Agentes con permiso para mandar tarjetas
agents (
  id uuid pk, name text, key_hash text,
  created_at timestamptz, revoked_at timestamptz
)

cards (
  id uuid pk,
  source text check (source in ('github','agent')),
  kind text check (kind in ('merge_pr','question','info')),
  title text check (length(title) <= 40),
  body text check (length(body) <= 240),
  options jsonb,                                  -- [{id,label,double_confirm}] máx. 4; en PR, todas double_confirm
  urgency text check (urgency in ('baja','normal','alta')),
  status text check (status in ('waiting_ci','pending','confirming','decided',
                                'done','failed','expired','cancelled')),
  agent_id uuid null references agents,
  repo text null, pr_number int null, head_sha text null,
  expires_at timestamptz, created_at timestamptz, updated_at timestamptz
)

decisions (
  id uuid pk, card_id uuid references cards, device_id uuid references devices,
  option_id text,
  confirm_id uuid null, confirm_expires_at timestamptz null, confirmed_at timestamptz null,
  result text,                                    -- 'merged' | 'commented' | 'rejected' | 'error'
  result_detail text,                             -- p. ej. "falta e2e" o "gitleaks: failure"
  created_at timestamptz
)

-- Registro que solo crece: un trigger impide UPDATE y DELETE
audit_log (
  id bigint generated always as identity pk,
  at timestamptz default now(),
  actor text,                                     -- 'watch' | 'github' | 'agent' | 'backend'
  event text,                                     -- 'card_created', 'merge_attempt', 'merged',
                                                  -- 'comment_requested', 'commented', 'comment_failed', ...
  card_id uuid null, payload jsonb                -- sin tokens ni datos de salud
)

github_deliveries (delivery_id text pk, received_at timestamptz)   -- para no repetir webhooks

-- Fase 4: lo mínimo del cuerpo
health_snapshots (
  id bigint pk, taken_at timestamptz,
  heart_rate smallint, stress smallint, body_battery smallint, active boolean
)
```

Datos de salud: solo cuatro números por muestra, nada de GPS ni series completas. En el MVP, el backend
borra lo que tenga más de **7 días** cada vez que guarda una muestra nueva. Nunca se escriben en el repositorio, en los logs de
Vercel ni en el `audit_log`.

## Herramientas del servidor MCP

| Herramienta | Entrada | Salida | Notas |
|---|---|---|---|
| `enviar_tarjeta` | `titulo` (≤40), `texto` (≤240), `opciones` (2-4 etiquetas ≤14 caracteres), `urgencia`, `caduca_en_min` (por defecto 60) | `{ card_id }` | Recorta el texto al tamaño del reloj. No puede crear tarjetas de fusión |
| `esperar_decision` | `card_id`, `timeout_s` (≤ 600) | `{ estado: "decidida"\|"caducada"\|"pendiente", opcion, decidida_en }` | Por dentro repite el long-poll de 25 s hasta el tiempo pedido |
| `leer_estado` | — | `{ pulso, estres, body_battery, entrenando, hace_min, molestar: bool, motivo }` | Solo da el último dato, no el historial |

Extra opcional: `cancelar_tarjeta(card_id)`.

Regla de «no molestar» (Fase 4): no se envía notificación si `entrenando`, `estres > 75` o
`body_battery < 15`. La tarjeta se queda en el buzón, salvo que sea `urgencia: alta`.
`leer_estado` devuelve ese mismo `molestar` para que el agente decida si espera.

## Secretos

| Secreto | Dónde se guarda | Quién lo ve | Notas |
|---|---|---|---|
| `GITHUB_TOKEN_PERFILIO` | Variable de entorno de Vercel (Production, «sensitive») | Solo las funciones del backend | Token **fine-grained**, solo `adopico83/perfilio`, permisos **Contents: read & write**, **Pull requests: read & write** y **Checks: read** (solo lectura, para leer los check runs). Metadata: read lo añade GitHub siempre. Nada más. Caduca a los 90 días; renovar y anotarlo |
| `GITHUB_WEBHOOK_SECRET` | Vercel + ajustes del webhook en GitHub | Backend | Cadena aleatoria de 32 bytes o más |
| `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY` | Vercel | Backend | La clave de servicio nunca va al reloj ni a la web |
| `NTFY_TOPIC`, `NTFY_TOKEN` | Vercel | Backend | El tema no debe poder adivinarse |
| Token de dispositivo | `Application.Storage` del reloj; en BD solo su hash | Reloj | Se consigue al emparejar; se revoca poniendo `revoked_at` en Supabase. Solo sirve para leer tarjetas y decidir |
| Claves de agente | Configuración local de cada agente; en BD solo su hash | Cada agente | Se revocan poniendo `revoked_at` en Supabase |
| Clave de desarrollador Garmin (`developer_key.der`) | Solo en mi PC, fuera del repo | Yo | Firma los `.prg` |

Reglas:
- El repo solo tiene un `.env.example` con los nombres, sin valores. `.env*` y `*.der` van al `.gitignore`.
- El token de GitHub **nunca** sale del backend: ni al reloj, ni en respuestas, ni en logs.
- El reloj no recibe el token metido en el `.prg`: lo consigue al emparejarse. Así el archivo se puede
  compartir sin riesgo.
- Límite de peticiones por dispositivo y por agente (p. ej. 30/min) para frenar abusos si se filtra un token.

## Fuera del MVP

Lo que se deja para más tarde está en la sección «Más adelante» de la [hoja de ruta](../README.md#más-adelante). Además:

- Cerrar PR desde el reloj.
- Otros repositorios (se añadirán uno a uno a la lista blanca, cada uno con su token).
- Tarjetas con imágenes o texto largo.
