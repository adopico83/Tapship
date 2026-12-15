# Límites del reloj: Garmin vívoactive 4S y Connect IQ

> Comprobado el 15-12-2026. Desde el entorno de trabajo no se pudo abrir `developer.garmin.com`
> directamente (el dominio está bloqueado en la red), así que los datos salen de los fragmentos
> de esas páginas que devuelve el buscador y de los foros oficiales de Garmin para desarrolladores.
> Los límites de memoria salen de la ficha oficial del dispositivo (sección 2).
> Lo marcado con **(confirmar)** hay que comprobarlo en el SDK instalado o en el reloj antes de
> darlo por bueno.

## Resumen rápido

| Tema | Lo que hay | Qué significa para Tapship |
|---|---|---|
| ¿Sigue soportado? | Sí, `vívoactive 4S` aparece en la tabla de dispositivos compatibles | Se puede compilar y cargar la app |
| Nivel de API | **3.3** | Tenemos `SensorHistory` con estrés y Body Battery, pero **no** el módulo `Notifications` (5.1) |
| Pantalla | 218 × 218, redonda, MIP de 64 colores | Tarjetas con poco texto y botones grandes |
| Memoria de la app | **1 MB** para watch app (1048576 B) ([ficha oficial](https://developer.garmin.com/connect-iq/articles/device-reference/vivoactive4s.html)) | Hay sitio de sobra para la interfaz |
| Memoria en segundo plano | **64 KB** (65536 B) ([ficha oficial](https://developer.garmin.com/connect-iq/articles/device-reference/vivoactive4s.html)) | El servicio de fondo solo debe traer un resumen mínimo |
| Datos que devuelve el fondo | ~8 KB por `Background.exit()` | El backend debe mandar «hay N tarjetas», no las tarjetas enteras |
| Respuesta web | Sin límite documentado; en la práctica falla entre ~16 y 44 KB y necesita ~3 veces su tamaño en memoria | Respuestas de 2 a 4 KB como máximo |
| Frecuencia del fondo | Un evento cada **5 minutos** como mínimo, **~30 s** de ejecución | Comprobar el buzón cada 5 min como mucho |
| ¿Puede avisarme? | Desde el fondo solo `requestApplicationWake()`, que muestra «¿abrir app?» **sin vibrar** en muchos relojes | Hace falta un aviso por el móvil (ver arquitectura) |
| Vibrar | `Attention.vibrate()` solo con la app abierta | Vibrar al llegar una tarjeta si ya estoy dentro |

## 1. Soporte y nivel de API

- La tabla oficial lista: `vívoactive® 4S | 218 x 218 | round | Memory-In-Pixel (64 colors) | 3.3`.
  Fuente: [Compatible Devices](https://developer.garmin.com/connect-iq/compatible-devices/) ·
  [Ficha del dispositivo](https://developer.garmin.com/connect-iq/device-reference/vivoactive4s/)
- No se ha encontrado ningún anuncio de que el SDK 8 lo haya retirado. Desde julio de 2025 la tienda
  pide compilar con **SDK 8.1 o superior** para subir apps.
  Fuente: [Anuncio SDK 8.2](https://forums.garmin.com/developer/connect-iq/b/news-announcements/posts/connect-iq-sdk-8-2-now-available)
- Consecuencia: compilamos con el SDK actual apuntando a `vivoactive4s` y `minApiLevel` 3.3.0.

## 2. Memoria

Datos de la ficha oficial del dispositivo:
[Device Reference: vívoactive 4S](https://developer.garmin.com/connect-iq/articles/device-reference/vivoactive4s.html)

| Tipo de app | Memoria | En bytes |
|---|---|---|
| Watch App (Tapship) | 1 MB | 1048576 |
| Background (servicio en segundo plano) | 64 KB | 65536 |
| Widget | 512 KB | 524288 |
| Watch Face | 512 KB | 524288 |

- Tapship es una **Watch App**: 1 MB da de sobra para la interfaz de tarjetas.
- El **servicio de fondo** tiene 64 KB, que incluyen el propio código del fondo, así que lo útil es
  menos. Por eso el fondo solo pide `inbox/count`, no tarjetas enteras.
- Los mismos valores están en el SDK, en `Devices/vivoactive4s/compiler.json` (`appTypes`).

## 3. Peticiones web (`Communications.makeWebRequest`)

- El reloj no tiene wifi ni datos propios para esto: la petición viaja por Bluetooth hasta la app
  **Garmin Connect** del móvil, que la hace a internet.
  Fuente: [Toybox.Communications](https://developer.garmin.com/connect-iq/api-docs/Toybox/Communications.html) ·
  [Core topic: HTTPS](https://developer.garmin.com/connect-iq/core-topics/https/)
- Errores que veremos:
  - `-104` (`BLE_CONNECTION_UNAVAILABLE`): el móvil no está conectado. En iPhone pasa a menudo si
    Garmin Connect no se ha abierto hace poco.
    Fuente: [Foro: makeWebRequest on iOS needs Garmin Connect open](https://forums.garmin.com/developer/connect-iq/f/discussion/343216/makewebrequest-on-ios-needs-garmin-connect-open-on-the-phone)
  - `-402`: la respuesta es demasiado grande. `-403`: no hay memoria para convertirla.
    Fuente: [Foro: -403 vs -402](https://forums.garmin.com/developer/connect-iq/f/discussion/235206/-403-vs--402) ·
    [Foro: Understanding -402](https://forums.garmin.com/developer/connect-iq/f/discussion/414966/understanding--402-response-limit-for-makewebrequest)
  - `-400`: el tipo de respuesta no coincide con el esperado (por ejemplo, se pidió JSON y llegó texto).
    Fuente: [Foro: plain text on iOS](https://forums.garmin.com/developer/connect-iq/i/bug-reports/bug-report-connectiq-api-web-request-via-gcm-ios-is-not-passing-http-response-as-plain-text)
- El límite de tamaño no está documentado. Hay quien procesa 44 KB y quien falla con 32 KB en un
  Fenix 7 Pro, y convertir el JSON necesita unas 3 veces su tamaño en memoria.
  Fuente: [Bug CIQQA-3307: documentar los límites](https://forums.garmin.com/developer/connect-iq/i/bug-reports/request-for-documentation-and-simulator-accuracy-on-makewebrequest-limits)
- En los JSON que enviamos con POST, mejor mandar valores como texto: hay errores en el reloj real con
  enteros y con arrays.
  Fuente: [Foro: -201 con arrays JSON](https://forums.garmin.com/developer/connect-iq/f/discussion/5493/makewebrequest--201-response-when-sending-a-post-request-containing-a-json-array/43392)
- **Regla de Tapship:** respuestas JSON planas, menores de 4 KB y de una en una. Solo HTTPS. Probar
  siempre en el reloj real, porque el simulador no reproduce estos límites.

## 4. Servicio en segundo plano (`Toybox.Background`)

- `registerForTemporalEvent()`: un evento como mínimo **cada 5 minutos**. Si se pide menos, salta
  `InvalidBackgroundTimeException`.
  Fuente: [Toybox.Background](https://developer.garmin.com/connect-iq/api-docs/Toybox/Background.html)
- Cada ejecución dura **~30 segundos** como máximo. Si pasa de ahí, `onBackgroundData` no llega.
  Fuente: [Foro: Feature request: proper background process](https://forums.garmin.com/developer/connect-iq/f/discussion/376427/feature-request-proper-background-process)
- `Background.exit(datos)` admite **~8 KB**. Cada llamada sustituye lo que estuviera pendiente.
  Fuente: [Toybox.Background](https://developer.garmin.com/connect-iq/api-docs/Toybox/Background.html)
- Solo se ejecuta un servicio de fondo a la vez: si otra app también tiene uno, se ponen en cola.
- El fondo sí puede llamar a `makeWebRequest` (con su límite de memoria).

## 5. ¿Puede la app avisarme o despertar el reloj?

- **`Background.requestApplicationWake(mensaje)`** (desde API 2.3.0): muestra una pregunta para abrir
  la app. En muchos relojes **ni vibra ni suena**, en algunos no aparece y hay que contar con que le
  dé a «no». Solo es fiable si se llama dentro de `onTemporalEvent`, no desde el callback de una
  petición web.
  Fuentes: [Toybox.Background](https://developer.garmin.com/connect-iq/api-docs/Toybox/Background.html) ·
  [Foro: requestApplicationWake does not buzz](https://forums.garmin.com/developer/connect-iq/f/discussion/5726/fr735xt---requestapplicationwake-does-not-buzz-nor-beep) ·
  [Foro: no reaction on Venu](https://forums.garmin.com/developer/connect-iq/f/discussion/255184/background-requestapplicationwake-no-reaction-on-venu) ·
  [Foro: Can a CIQ app sound an alert from the background?](https://forums.garmin.com/developer/connect-iq/f/discussion/445482/can-a-connect-iq-app-sound-an-alert-from-the-background/2068936)
- **`Toybox.Notifications.showNotification()`** existe desde la **API 5.1.0**, así que **no está en el
  vívoactive 4S (3.3)**.
  Fuente: [Toybox.Notifications](https://developer.garmin.com/connect-iq/api-docs/Toybox/Notifications.html)
- **`Attention.vibrate()` / `playTone()`**: el 4S no tiene altavoz, pero sí vibra; solo con la app en
  primer plano.
  Fuente: [Toybox.Attention](https://developer.garmin.com/connect-iq/api-docs/Toybox/Attention.html)
- **Conclusión:** la app no puede avisarme de forma fiable. El aviso tiene que ser una **notificación
  normal del móvil**, que Garmin Connect reenvía al reloj (notificaciones inteligentes) y que sí vibra.
  Garmin Connect solo reenvía notificaciones hechas con la API estándar de Android/iOS y de apps
  permitidas en *Ajustes > Notificaciones*. Hay un informe de que Garmin Connect 5.18 para Android dejó de
  hacer vibrar el reloj con estas notificaciones.
  Fuente: [Foro: Garmin Connect solo reenvía notificaciones estándar](https://forums.garmin.com/apps-software/mobile-apps-web/f/garmin-connect-mobile-andriod/213877/notifications/1133609)

## 6. Datos del cuerpo (`Toybox.SensorHistory` y `ActivityMonitor`)

Requiere el permiso `SensorHistory` en el manifiesto.
Fuente: [Toybox.SensorHistory](https://developer.garmin.com/connect-iq/api-docs/Toybox/SensorHistory.html)

| Dato | Función | Desde API | ¿En el 4S? |
|---|---|---|---|
| Pulso | `getHeartRateHistory()` / `Activity.getActivityInfo().currentHeartRate` | 2.x | Sí |
| Estrés (0-100) | `getStressHistory()` | 3.3.0 | Sí |
| Body Battery (0-100) | `getBodyBatteryHistory()` | 3.3.0 | Sí **(confirmar en el reloj)** |
| SpO2 | `getOxygenSaturationHistory()` | 3.2.0 | Probable **(confirmar)** |
| ¿Estoy entrenando? | `Activity.getActivityInfo()` solo dentro de la app; `ActivityMonitor` para los totales del día | — | Sí |

Notas:
- Antes de llamar, comprobar con `has`: `Toybox has :SensorHistory` y después
  `SensorHistory has :getBodyBatteryHistory`.
  Fuente: [Foro: Basic BodyBattery code example](https://forums.garmin.com/developer/connect-iq/f/discussion/288035/basic-bodybattery-code-example)
- Las muestras pueden ser `null` (reloj quitado) y hay un bug con las horas de
  `getOldestSampleTime()`/`getNewestSampleTime()` en estrés y Body Battery.
  Fuente: [Bug: sample times](https://forums.garmin.com/developer/connect-iq/i/bug-reports/oldest-and-newest-sample-time-of-the-body-battery-and-stress-iterator-are-not-properly-initialized)
- En el simulador estas funciones a veces fallan: probar en el reloj.
  Fuente: [Foro: Tests on new System5 API (Stress and BodyBattery)](https://forums.garmin.com/developer/connect-iq/f/discussion/275893/tests-on-new-system5-api-stress-and-bodybattery)

## Pendiente de confirmar (Fase 1)

1. Probar en el reloj si `requestApplicationWake()` vibra en el 4S.
2. Medir el tamaño máximo de respuesta que aguanta el 4S (empezar en 2 KB y subir).
3. Comprobar `getBodyBatteryHistory()` en el reloj real.
