import Toybox.Attention;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Una tarjeta: título y texto corto. Toca (o botón A) para decidir.
class CardView extends WatchUi.View {
    private var _card as Dictionary;

    function initialize(card as Dictionary) {
        View.initialize();
        _card = card;
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();

        // Título: arriba la pantalla redonda es estrecha, así que va en un área más pequeña.
        var urgent = "alta".equals(_card["u"]);
        dc.setColor(urgent ? Graphics.COLOR_ORANGE : Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        var title = Graphics.fitTextToArea(cardText(_card, "t"), Graphics.FONT_SMALL, w * 64 / 100, h * 22 / 100, true);
        if (title != null) {
            dc.drawText(w / 2, h * 9 / 100, Graphics.FONT_SMALL, title, Graphics.TEXT_JUSTIFY_CENTER);
        }

        dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(w * 25 / 100, h * 32 / 100, w * 75 / 100, h * 32 / 100);

        // Texto: si no cabe, se corta con "..." (el detalle completo llegará en fases siguientes).
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        var body = Graphics.fitTextToArea(cardText(_card, "b"), Graphics.FONT_TINY, w * 76 / 100, h * 46 / 100, true);
        if (body != null) {
            dc.drawText(w / 2, h * 35 / 100, Graphics.FONT_TINY, body, Graphics.TEXT_JUSTIFY_CENTER);
        }

        dc.setColor(Graphics.COLOR_BLUE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, h * 84 / 100, Graphics.FONT_XTINY, "Toca para decidir", Graphics.TEXT_JUSTIFY_CENTER);
    }
}

class CardDelegate extends WatchUi.BehaviorDelegate {
    private var _card as Dictionary;
    private var _main as MainView;

    function initialize(card as Dictionary, main as MainView) {
        BehaviorDelegate.initialize();
        _card = card;
        _main = main;
    }

    // Botón A o toque: abre las opciones de la tarjeta (Aprobar / Rechazar).
    function onSelect() as Boolean {
        var menu = new WatchUi.Menu2({ :title => "Decidir" });
        var options = _card["o"];
        if (options instanceof Array) {
            for (var i = 0; i < options.size(); i++) {
                var option = options[i];
                if (option instanceof Dictionary) {
                    var id = cardText(option, "id");
                    if (id.length() > 0) {
                        menu.addItem(new WatchUi.MenuItem(cardText(option, "l"), null, id, null));
                    }
                }
            }
        }
        WatchUi.pushView(menu, new OptionsDelegate(_card, _main), WatchUi.SLIDE_UP);
        return true;
    }
}

// Elegir una opción: envía la decisión y enseña el resultado.
class OptionsDelegate extends WatchUi.Menu2InputDelegate {
    private var _card as Dictionary;
    private var _main as MainView;

    function initialize(card as Dictionary, main as MainView) {
        Menu2InputDelegate.initialize();
        _card = card;
        _main = main;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var api = getApp().api;
        if (api.isBusy()) {
            return;
        }
        var problem = api.prepare();
        if (problem != null) {
            showResult(problem, false);
            return;
        }
        // Sustituye el menú por "Enviando..." mientras llega la respuesta.
        WatchUi.switchToView(new WatchUi.ProgressBar("Enviando...", null), new BusyDelegate(), WatchUi.SLIDE_IMMEDIATE);
        api.sendDecision(cardText(_card, "id"), item.getId() as String, method(:onSent));
    }

    function onSent(code as Number, data) as Void {
        if (code == 200) {
            if (Attention has :vibrate) {
                Attention.vibrate([new Attention.VibeProfile(50, 150)]);
            }
            showResult("Guardado", true);
        } else {
            showResult(errorText(code), false);
        }
    }

    private function showResult(message as String, ok as Boolean) as Void {
        var view = new ResultView(message, ok, _main);
        WatchUi.switchToView(view, new ResultDelegate(view), WatchUi.SLIDE_IMMEDIATE);
    }
}

// Mientras se envía, el botón de atrás no hace nada (la respuesta siempre llega, aunque sea un error).
class BusyDelegate extends WatchUi.BehaviorDelegate {
    function initialize() {
        BehaviorDelegate.initialize();
    }

    function onBack() as Boolean {
        return true;
    }
}
