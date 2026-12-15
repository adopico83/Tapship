import Toybox.Application;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.System;

// Habla con el backend a través del móvil (Garmin Connect).
// Solo una petición a la vez: el reloj tiene poca memoria y una cola corta.
class Api {
    private var _busy as Boolean = false;
    private var _callback as Method or Null = null;
    private var _url as String = "";
    private var _token as String = "";

    function initialize() {
    }

    function isBusy() as Boolean {
        return _busy;
    }

    // Lee y comprueba los ajustes y el móvil. Devuelve null si todo está bien,
    // o el mensaje que hay que enseñar.
    function prepare() as String or Null {
        var urlValue = Application.Properties.getValue("backendUrl");
        var tokenValue = Application.Properties.getValue("devToken");
        if (!(urlValue instanceof String) || !(tokenValue instanceof String)) {
            return "Configura la URL y el token en los ajustes";
        }
        var url = urlValue as String;
        var token = tokenValue as String;
        if (url.length() == 0 || token.length() == 0) {
            return "Configura la URL y el token en los ajustes";
        }
        if (url.find("https://") != 0) {
            return "La URL debe empezar por https://";
        }
        var last = url.substring(url.length() - 1, url.length());
        if (last != null && last.equals("/")) {
            url = url.substring(0, url.length() - 1) as String;
        }
        if (!System.getDeviceSettings().phoneConnected) {
            return "Sin móvil. Abre Garmin Connect";
        }
        _url = url;
        _token = token;
        return null;
    }

    // GET /api/watch/cards
    function fetchCards(callback as Method) as Void {
        start(callback);
        Communications.makeWebRequest(
            _url + "/api/watch/cards",
            null,
            {
                :method => Communications.HTTP_REQUEST_METHOD_GET,
                :headers => { "Authorization" => "Bearer " + _token },
                :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
            },
            method(:onResponse)
        );
    }

    // POST /api/watch/decision  { card_id, option_id }  (todo como texto)
    function sendDecision(cardId as String, optionId as String, callback as Method) as Void {
        start(callback);
        Communications.makeWebRequest(
            _url + "/api/watch/decision",
            { "card_id" => cardId, "option_id" => optionId },
            {
                :method => Communications.HTTP_REQUEST_METHOD_POST,
                :headers => {
                    "Authorization" => "Bearer " + _token,
                    "Content-Type" => Communications.REQUEST_CONTENT_TYPE_JSON
                },
                :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
            },
            method(:onResponse)
        );
    }

    private function start(callback as Method) as Void {
        _busy = true;
        _callback = callback;
    }

    function onResponse(code as Number, data) as Void {
        _busy = false;
        var callback = _callback;
        _callback = null;
        if (callback != null) {
            callback.invoke(code, data);
        }
    }
}

// Traduce los códigos de makeWebRequest y HTTP a mensajes cortos.
// Los códigos negativos son de Connect IQ (docs/limites-del-reloj.md).
function errorText(code as Number) as String {
    if (code == -104) {
        return "Sin móvil. Abre Garmin Connect";          // BLE_CONNECTION_UNAVAILABLE
    } else if (code == -2 || code == -300) {
        return "Sin respuesta. Revisa la red del móvil";  // BLE_HOST_TIMEOUT / NETWORK_REQUEST_TIMED_OUT
    } else if (code == -101) {
        return "Reloj ocupado. Prueba otra vez";          // BLE_QUEUE_FULL
    } else if (code == -400) {
        return "Respuesta no válida del servidor";        // INVALID_HTTP_BODY_IN_NETWORK_RESPONSE
    } else if (code == -402 || code == -403) {
        return "Respuesta demasiado grande";              // TOO_LARGE / OUT_OF_MEMORY
    } else if (code == -1001) {
        return "El móvil exige HTTPS válido";             // SECURE_CONNECTION_REQUIRED
    } else if (code == 401) {
        return "Token no válido. Revisa los ajustes";
    } else if (code == 404) {
        return "No encontrado. Revisa la URL";
    } else if (code == 409) {
        return "Ya estaba decidida";
    } else if (code >= 500) {
        return "Error del servidor (" + code.toString() + ")";
    } else if (code < 0) {
        return "Sin conexión (" + code.toString() + ")";
    }
    return "Error " + code.toString();
}

// Texto de una tarjeta, o "" si falta.
function cardText(card as Dictionary, key as String) as String {
    var value = card[key];
    return (value instanceof String) ? value : "";
}
