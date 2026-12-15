# Fase 1: «hola reloj»

Objetivo: el reloj enseña tarjetas de prueba que vienen del backend y mis decisiones (Aprobar o
Rechazar) vuelven al backend y quedan en `audit_log`. Todavía **nada** de GitHub, fusiones, MCP ni
datos de salud.

```
watch/  (Monkey C)  ── makeWebRequest ──▶  Garmin Connect (móvil)  ──▶  backend/ (Vercel)  ──▶  Supabase
   GET  /api/watch/cards      → tarjetas pendientes (máx. 5, < 2 KB)
   POST /api/watch/decision   → { card_id, option_id } → decisions + audit_log
```

> Autenticación **provisional**: un único token de desarrollo (`TAPSHIP_DEV_TOKEN`). El emparejamiento
> con código de [arquitectura.md](arquitectura.md#emparejamiento) llega en la Fase 2.

---

## 1. Backend

### 1.1 Crear las tablas en Supabase

1. Entra en tu proyecto de Supabase → **SQL Editor** → **New query**.
2. Abre `backend/supabase/migrations/20261215120000_fase1_tarjetas_y_decisiones.sql`, copia todo,
   pégalo y pulsa **Run**.
3. En **Table Editor** deberías ver `cards`, `decisions` y `audit_log`.

Crea las tablas `cards` (tarjetas), `decisions` (decisiones) y `audit_log` (registro que solo crece:
no deja modificar ni borrar), además de la función `decide_card`. Esta guarda la decisión, marca la
tarjeta y lo apunta en el registro de una sola vez, así que una tarjeta no se puede decidir dos veces.

### 1.2 Publicar en Vercel

1. En Vercel: **Add New → Project** → importa `adopico83/Tapship`.
2. **Root Directory:** `backend`. **Framework Preset:** `Other`. No hace falta comando de build.
3. En **Environment Variables** añade (los nombres están en `backend/.env.example`):
   - `SUPABASE_URL` y `SUPABASE_SERVICE_ROLE_KEY` (Supabase → Project Settings → API).
   - `TAPSHIP_DEV_TOKEN`: invéntate uno largo. En PowerShell:
     ```powershell
     node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"
     ```
     Tiene que tener **32 caracteres o más**; si no, el backend rechaza todas las peticiones.
4. **Deploy**. Anota la URL, por ejemplo `https://tapship-xxxx.vercel.app`.

### 1.3 Crear las 3 tarjetas de prueba

En PowerShell, desde la carpeta del repo:

```powershell
cd backend
copy .env.example .env.local
notepad .env.local
```

Rellena `SUPABASE_URL` y `SUPABASE_SERVICE_ROLE_KEY`, guarda y ejecuta:

```powershell
npm install
npm run seed
```

Sale `✔ Hola reloj`, `✔ ¿Desplegar la demo?` y `✔ Texto largo de prueba`. Puedes repetirlo cuando
quieras más tarjetas. `.env.local` no se sube al repo (está en `.gitignore`).

### 1.4 Comprobar que responde

```powershell
curl.exe -H "Authorization: Bearer TU_TOKEN" https://tapship-xxxx.vercel.app/api/watch/cards
```

Debe devolver `{"ok":"1","n":"3","cards":[...]}`. Sin token, `401`.

### 1.5 Tests

```powershell
npm test            # endpoints con un almacén en memoria
npm run typecheck   # tipos de TypeScript
```

Las pruebas de la migración (`supabase/tests/fase1_test.sql`) necesitan un Postgres vacío y `psql`,
así que las ejecuta GitHub Actions en cada PR (`.github/workflows/backend.yml`) junto con las anteriores.

---

## 2. App del reloj

### 2.1 Instalar las herramientas (una sola vez)

1. Descarga el **Connect IQ SDK Manager** para Windows desde
   <https://developer.garmin.com/connect-iq/sdk/> e instálalo.
2. Ábrelo, inicia sesión con tu cuenta de Garmin y descarga:
   - el **SDK** más reciente (8.x),
   - en **Devices**, el **vívoactive® 4S**.
3. Instala **Visual Studio Code** y, dentro, la extensión **Monkey C** (de Garmin).
4. En VS Code: `Ctrl+Shift+P` → **Monkey C: Verify Installation**.
5. Clave de desarrollador (firma los `.prg`): `Ctrl+Shift+P` → **Monkey C: Generate a Developer Key**.
   Guárdala **fuera del repo**, por ejemplo en `C:\Users\TU_USUARIO\garmin\developer_key.der`.

### 2.2 Poner la URL y el token (sin subirlos al repo)

La URL y el token son **ajustes de la app** (`resources/settings/properties.xml`), vacíos en el repo.
Para tu reloj se rellenan en una carpeta local que Git ignora:

```powershell
cd watch
mkdir resources-vivoactive4s
xcopy /E /I ajustes-locales.ejemplo\settings resources-vivoactive4s\settings
notepad resources-vivoactive4s\settings\properties.xml
```

Pon tu URL de Vercel (con `https://` y sin `/` al final) y el mismo `TAPSHIP_DEV_TOKEN`. Las carpetas
`resources-vivoactive4s` solo se usan al compilar para ese reloj y sustituyen a los valores vacíos.

> ⚠️ El `.prg` compilado así **lleva el token dentro**. No lo compartas. Si se te pierde o lo
> compartes por error, cambia `TAPSHIP_DEV_TOKEN` en Vercel y vuelve a compilar.

### 2.3 Probar en el simulador

1. En VS Code: **File → Open Folder** → la carpeta `watch`.
2. `Ctrl+Shift+P` → **Monkey C: Run** (o `F5`) → elige **vívoactive 4S**.
3. Se abre el simulador con la app. Si no has hecho el paso 2.2, puedes poner los ajustes ahí mismo:
   **File → Edit Persistent Storage → Edit Application.Properties data**.
4. Qué probar:
   - Arranca → «Cargando...» → se abre la lista con 3 tarjetas.
   - Toca una tarjeta → título y texto → toca → **Aprobar** o **Rechazar** → «Guardado» (vibra) →
     vuelve y la tarjeta ya no está.
   - En Supabase: una fila nueva en `decisions` y otra en `audit_log` (`card_decided`).
   - Último elemento de la lista: **Recargar**. En la pantalla principal, lo mismo hace
     mantener pulsado el botón **Atrás** (el de abajo): es `onMenu` en `MainView.mc`.
   - **Errores** (la app no se cuelga, enseña un mensaje y «Toca para recargar»):
     - Token malo en los ajustes → «Token no válido. Revisa los ajustes» (401).
     - Sin móvil: en el simulador, **Settings → Connection Type → Bluetooth** desactivado (o
       **Settings → Phone connected**, según la versión) → «Sin móvil. Abre Garmin Connect».
     - URL mal escrita → «No encontrado. Revisa la URL» o «Sin conexión».
     - Sin tarjetas → «Sin tarjetas pendientes».
5. Memoria: **File → View Memory** debe estar muy por debajo de 1 MB (límite de la Watch App en
   [limites-del-reloj.md](limites-del-reloj.md#2-memoria)).

Botones del vívoactive 4S en la app. Solo hay dos, a la derecha
([descripción del dispositivo](https://www8.garmin.com/manuals/webhelp/vivoactive4_4S/ES-XM/GUID-E8D90973-F651-4F66-9A08-A8858C2CB98E.html)):

| Acción | Botón | Pantalla táctil |
|---|---|---|
| Abrir / elegir | **De acción** (arriba), pulsación corta | Tocar |
| Volver | **Atrás** (abajo), pulsación corta | Deslizar a la derecha |
| Recargar (pantalla principal) | **Atrás** (abajo), mantener pulsado | Elemento «Recargar» de la lista |

Recargar llama a `onMenu`. En Connect IQ eso es el botón de menú
([`BehaviorDelegate.onMenu`](https://developer.garmin.com/connect-iq/api-docs/Toybox/WatchUi/BehaviorDelegate.html)).
En este reloj el menú no es un botón aparte: es mantener pulsado **Atrás**, el mismo que con una
pulsación corta vuelve atrás. El manual lo dice así: mantener **Atrás** abre el menú de opciones de
la pantalla en la que estás.

No hay botón central. En la [ficha de dispositivos](https://developer.garmin.com/connect-iq/device-reference/)
«mantener el botón del medio a la izquierda» vale para relojes sin pantalla táctil (como los fēnix).
El 4S es táctil y el de arriba es el de acción: mantenerlo dos segundos abre el menú de controles
del sistema (apagar, bloquear la pantalla), no recarga Tapship.

### 2.4 Compilar el `.prg`

En VS Code: `Ctrl+Shift+P` → **Monkey C: Build for Device** → **vívoactive 4S** → elige una carpeta de
salida, por ejemplo `watch\bin`. Sale `watch\bin\Tapship.prg` (está en `.gitignore`).

Desde la terminal sería lo mismo (cambia las rutas por las tuyas):

```powershell
monkeyc -d vivoactive4s -f monkey.jungle -o bin\Tapship.prg -y C:\Users\TU_USUARIO\garmin\developer_key.der
```

El icono del lanzador mide **30×30**: es el «Icon Size» del vívoactive 4S en la
[ficha de dispositivos](https://developer.garmin.com/connect-iq/device-reference/)
(pantalla 218×218, 64 colores). Se genera con `python watch/tools/make_launcher_icon.py`
a partir de `docs/logo-tapship.jpg`: recorta la esfera y lo pasa a la paleta del reloj
(cada canal solo puede ser `0x00`, `0x55`, `0xAA` o `0xFF`). Sin el logo, el script dibuja un
círculo azul provisional. Si el compilador avisa del tamaño, lo escala; con 30×30 no debería.

### 2.5 Cargarlo en el reloj por USB

Sigue [instalar-en-el-reloj.md](instalar-en-el-reloj.md) (copiar `Tapship.prg` a `GARMIN\APPS`).
En la Fase 1 **no hay código de emparejamiento**: la app usa la URL y el token del paso 2.2.
Necesita el móvil cerca, con Garmin Connect abierto y Bluetooth activo.

---

## 3. Hecho cuando…

- [ ] Las 3 tarjetas de prueba se ven en el reloj de verdad.
- [ ] Aprobar o Rechazar crea la fila en `decisions` y en `audit_log`.
- [ ] Sin móvil, con token malo o sin red, la app enseña el error y no se cierra.

## 4. Notas y límites conocidos

- La app **no se ha compilado todavía**: el SDK de Garmin no se puede descargar desde el entorno donde
  se escribió. La primera compilación en tu PC es parte de esta fase; si da errores, se corrigen ahí.
- Que `resources-vivoactive4s/settings/properties.xml` sustituya a los ajustes vacíos es el
  comportamiento normal de las carpetas por dispositivo del SDK, pero hay que comprobarlo la primera vez
  que se compile: la app debe arrancar sin el mensaje «Configura la URL y el token».
- El texto largo de una tarjeta se corta con «...». Leerlo entero llegará más adelante.
- La app solo pide tarjetas al abrirse y al recargar. No avisa de tarjetas nuevas (eso es de la Fase 2).
