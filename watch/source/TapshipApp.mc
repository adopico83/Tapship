import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

// Tapship · Fase 1: enseña tarjetas de prueba del backend y le devuelve mis decisiones.
class TapshipApp extends Application.AppBase {
    var api as Api;
    var mainView as MainView or Null;

    function initialize() {
        AppBase.initialize();
        api = new Api();
    }

    function getInitialView() as [WatchUi.Views] or [WatchUi.Views, WatchUi.InputDelegates] {
        var view = new MainView();
        mainView = view;
        return [view, new MainDelegate(view)];
    }

    // Si cambio la URL o el token (simulador o Garmin Connect), se vuelve a cargar.
    function onSettingsChanged() as Void {
        var view = mainView;
        if (view != null) {
            view.reload();
        }
    }
}

function getApp() as TapshipApp {
    return Application.getApp() as TapshipApp;
}
