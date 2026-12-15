# Instalar Tapship en el reloj (Windows, por USB)

Esto sirve para probar la app antes de que esté en la tienda Connect IQ. Necesitas el archivo
`Tapship.prg` compilado para **vívoactive 4S** (en el SDK el dispositivo se llama `vivoactive4s`).

## Pasos

1. **Cierra Garmin Express** si lo tienes abierto. A veces se queda con el reloj y Windows no lo deja ver.
2. **Conecta el reloj** al PC con su cable USB. Usa un puerto del ordenador, no un hub.
3. Abre el **Explorador de archivos** (`Win + E`) y entra en **Este equipo**.
   - El vívoactive 4S aparece como **dispositivo portátil** (MTP), con su nombre, por ejemplo
     `vívoactive 4S`. No sale como unidad con letra (`E:`), es normal.
4. Entra en `vívoactive 4S` → `Internal Storage` (o `Almacenamiento interno`) → `GARMIN` → `APPS`.
5. **Copia** `Tapship.prg` en esa carpeta `APPS` (arrástralo o `Ctrl+C` / `Ctrl+V`).
   - Si ya había una versión, acepta sustituirla.
6. Espera a que termine la copia y **desconecta el reloj** con normalidad.
   El reloj tarda unos segundos en instalar la app.
7. En el reloj: pulsa el botón de arriba (**A**) → busca **Tapship** en la lista de apps.
   - Para tenerla a mano: *Ajustes → Actividades y apps* para moverla arriba, o asignarla al
     botón de acceso rápido.

## La primera vez

> En la **Fase 1** todavía no hay emparejamiento: la URL y el token de desarrollo van en los ajustes
> locales al compilar ([fase-1.md](fase-1.md#22-poner-la-url-y-el-token-sin-subirlos-al-repo)). Lo de abajo es para la Fase 2.

1. Abre Tapship en el reloj. Muestra un **código de 6 cifras** que caduca a los 2 minutos.
2. En el móvil o en el PC, entra en la web de Tapship (`/pair`), inicia sesión y escribe el código.
   Comprueba que la hora y el modelo («vívoactive 4S») coinciden con lo que acabas de hacer y pulsa «Aprobar».

   > ⚠️ Aprueba solo un código que estés viendo en **tu propio reloj** en ese momento. Nadie debe
   > pasarte un código por mensaje, correo o teléfono. Si te llega uno así, no lo apruebes.
3. El reloj dice **«Emparejado»**. Desde ese momento puede leer tus tarjetas.
   Ningún token de GitHub llega nunca al reloj.
4. Comprueba que el móvil tiene **Garmin Connect** abierto o en segundo plano y el Bluetooth activo:
   todas las peticiones del reloj salen por ahí.
5. Para recibir avisos: instala **ntfy** en el móvil, suscríbete al tema privado de Tapship y en Garmin
   Connect activa *Ajustes → Notificaciones → Notificaciones de apps → ntfy*.

## Si algo falla

| Problema | Qué probar |
|---|---|
| No veo el reloj en Windows | Otro cable o puerto. Cierra Garmin Express. Reinicia el reloj (mantén pulsado **A** unos 15 s). |
| Veo el reloj pero no la carpeta `APPS` | Crea la carpeta `APPS` dentro de `GARMIN`, con ese nombre en mayúsculas. |
| La app no aparece tras desconectar | El `.prg` no es para `vivoactive4s` o se compiló con un nivel de API mayor que 3.3. Vuelve a compilar. |
| La app sale con un icono `IQ!` y se cierra | Ha fallado. Mira `GARMIN/APPS/LOGS/CIQ_LOG.YML` (o `.TXT`) y guárdalo para revisarlo. |
| Error `-104` en pantalla | El móvil no está conectado: abre Garmin Connect en el móvil. |
| Error `-402` o `-403` | La respuesta del servidor es demasiado grande para el reloj: hay que recortarla en el backend. |

### Ver mensajes de depuración

Crea un archivo de texto **vacío** llamado `TAPSHIP.TXT` dentro de `GARMIN/APPS/LOGS/` (crea la carpeta
`LOGS` si no existe). Lo que la app escriba con `System.println()` se guardará ahí. Bórralo cuando
termines, porque ocupa espacio.

## Desinstalar

Conecta el reloj, entra en `GARMIN/APPS` y borra `Tapship.prg`.

> Nota: las apps cargadas a mano no se pueden configurar desde la app Garmin Connect. Por eso Tapship
> se empareja con un código en lugar de pedir ajustes.
