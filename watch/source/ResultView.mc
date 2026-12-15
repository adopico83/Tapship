import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Timer;
import Toybox.WatchUi;

// Resultado de una decisión. Se cierra solo (si fue bien) o con un toque,
// y vuelve a la pantalla principal, que recarga la lista.
class ResultView extends WatchUi.View {
    private var _message as String;
    private var _ok as Boolean;
    private var _main as MainView;
    private var _timer as Timer.Timer or Null = null;
    private var _closed as Boolean = false;

    function initialize(message as String, ok as Boolean, main as MainView) {
        View.initialize();
        _message = message;
        _ok = ok;
        _main = main;
    }

    function onShow() as Void {
        if (_ok && _timer == null) {
            var timer = new Timer.Timer();
            timer.start(method(:close), 1500, false);
            _timer = timer;
        }
    }

    // Pila: [principal, lista, tarjeta, resultado] → vuelve a la principal.
    // _closed evita cerrar dos veces (temporizador y botón a la vez), que sacaría de la app.
    function close() as Void {
        if (_closed) {
            return;
        }
        _closed = true;
        var timer = _timer;
        if (timer != null) {
            timer.stop();
        }
        _main.needsReload = true;
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);   // resultado
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);   // tarjeta
        WatchUi.popView(WatchUi.SLIDE_RIGHT);       // lista
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();

        var color = _ok ? Graphics.COLOR_GREEN : Graphics.COLOR_ORANGE;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(4);
        dc.drawCircle(w / 2, h * 30 / 100, h * 11 / 100);
        dc.drawText(w / 2, h * 30 / 100, Graphics.FONT_MEDIUM, _ok ? "OK" : "!",
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        var text = Graphics.fitTextToArea(_message, Graphics.FONT_SMALL, w * 78 / 100, h * 34 / 100, true);
        if (text != null) {
            dc.drawText(w / 2, h * 50 / 100, Graphics.FONT_SMALL, text, Graphics.TEXT_JUSTIFY_CENTER);
        }
    }
}

class ResultDelegate extends WatchUi.BehaviorDelegate {
    private var _view as ResultView;

    function initialize(view as ResultView) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    function onSelect() as Boolean {
        _view.close();
        return true;
    }

    function onBack() as Boolean {
        _view.close();
        return true;
    }
}
