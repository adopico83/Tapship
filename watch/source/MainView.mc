import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

enum {
    STATE_LOADING,
    STATE_ERROR,
    STATE_EMPTY,
    STATE_READY
}

// Pantalla principal: estado de la carga, errores y acceso a la lista.
// Cuando llegan tarjetas, abre la lista directamente.
class MainView extends WatchUi.View {
    // Lo pone a true quien vuelve aquí después de decidir o de pulsar «Recargar».
    var needsReload as Boolean = false;

    private var _state as Number = STATE_LOADING;
    private var _message as String = "Cargando...";
    private var _cards as Array<Dictionary> = [] as Array<Dictionary>;
    private var _total as Number = 0;
    private var _listOpen as Boolean = false;
    private var _started as Boolean = false;

    function initialize() {
        View.initialize();
    }

    function onShow() as Void {
        // Si esta vista se ve, la lista ya no está abierta.
        _listOpen = false;
        if (!_started || needsReload) {
            _started = true;
            needsReload = false;
            reload();
        }
    }

    // Pide las tarjetas al backend.
    function reload() as Void {
        var api = getApp().api;
        if (api.isBusy()) {
            return;
        }
        var problem = api.prepare();
        if (problem != null) {
            showMessage(STATE_ERROR, problem);
            return;
        }
        showMessage(STATE_LOADING, "Cargando...");
        api.fetchCards(method(:onCards));
    }

    function onCards(code as Number, data) as Void {
        if (code != 200) {
            showMessage(STATE_ERROR, errorText(code));
            return;
        }
        if (!(data instanceof Dictionary)) {
            showMessage(STATE_ERROR, "Respuesta no válida del servidor");
            return;
        }
        var cards = (data as Dictionary)["cards"];
        if (!(cards instanceof Array)) {
            showMessage(STATE_ERROR, "Respuesta no válida del servidor");
            return;
        }
        _cards = cards as Array<Dictionary>;
        var n = (data as Dictionary)["n"];
        var total = (n instanceof String) ? n.toNumber() : null;
        _total = (total != null) ? total : _cards.size();

        if (_cards.size() == 0) {
            showMessage(STATE_EMPTY, "Sin tarjetas pendientes");
            return;
        }
        showMessage(STATE_READY, _total.toString() + (_total == 1 ? " tarjeta" : " tarjetas"));
        openList();
    }

    // Botón de acción (arriba) o toque en la pantalla.
    function primaryAction() as Void {
        if (_state == STATE_READY) {
            openList();
        } else if (_state != STATE_LOADING) {
            reload();
        }
    }

    function openList() as Void {
        if (_listOpen || _cards.size() == 0) {
            return;
        }
        var shown = _cards.size();
        var title = (_total > shown)
            ? shown.toString() + " de " + _total.toString()
            : "Tarjetas (" + shown.toString() + ")";
        var menu = new WatchUi.Menu2({ :title => title });
        for (var i = 0; i < shown; i++) {
            var card = _cards[i];
            var label = cardText(card, "t");
            if ("alta".equals(card["u"])) {
                label = "! " + label;
            }
            menu.addItem(new WatchUi.MenuItem(label, shorten(cardText(card, "b"), 22), i, null));
        }
        menu.addItem(new WatchUi.MenuItem("Recargar", null, :reload, null));
        _listOpen = true;
        WatchUi.pushView(menu, new CardListDelegate(self), WatchUi.SLIDE_LEFT);
    }

    function getCard(index as Number) as Dictionary or Null {
        return (index >= 0 && index < _cards.size()) ? _cards[index] : null;
    }

    private function showMessage(state as Number, message as String) as Void {
        _state = state;
        _message = message;
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();

        dc.setColor(Graphics.COLOR_BLUE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, h * 14 / 100, Graphics.FONT_SMALL, "Tapship", Graphics.TEXT_JUSTIFY_CENTER);

        dc.setColor(_state == STATE_ERROR ? Graphics.COLOR_ORANGE : Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        var text = Graphics.fitTextToArea(_message, Graphics.FONT_SMALL, w * 78 / 100, h * 42 / 100, true);
        if (text != null) {
            dc.drawText(w / 2, h / 2, Graphics.FONT_SMALL, text,
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }

        var hint = "";
        if (_state == STATE_READY) {
            hint = "Toca para ver";
        } else if (_state != STATE_LOADING) {
            hint = "Toca para recargar";
        }
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, h * 76 / 100, Graphics.FONT_XTINY, hint, Graphics.TEXT_JUSTIFY_CENTER);
    }
}

// Botones del 4S: Acción (arriba) o toque = acción principal;
// mantener Atrás (abajo) = onMenu = recargar; pulsación corta de Atrás = salir.
class MainDelegate extends WatchUi.BehaviorDelegate {
    private var _view as MainView;

    function initialize(view as MainView) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    function onSelect() as Boolean {
        _view.primaryAction();
        return true;
    }

    function onMenu() as Boolean {
        _view.reload();
        return true;
    }
}

// Lista de tarjetas (Menu2: funciona con botones y con toques sin código extra).
class CardListDelegate extends WatchUi.Menu2InputDelegate {
    private var _main as MainView;

    function initialize(main as MainView) {
        Menu2InputDelegate.initialize();
        _main = main;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :reload) {
            _main.needsReload = true;
            WatchUi.popView(WatchUi.SLIDE_RIGHT);
            return;
        }
        var card = _main.getCard(id as Number);
        if (card != null) {
            WatchUi.pushView(new CardView(card), new CardDelegate(card, _main), WatchUi.SLIDE_LEFT);
        }
    }
}

function shorten(text as String, max as Number) as String {
    if (text.length() <= max) {
        return text;
    }
    return (text.substring(0, max - 3) as String) + "...";
}
