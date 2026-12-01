using Toybox.Application;
using Toybox.WatchUi;

class RedLineApp extends Application.AppBase {

    hidden var _view;

    function initialize() {
        AppBase.initialize();
    }

    function onStart(state) {
    }

    function onStop(state) {
    }

    function getInitialView() {
        _view = new RedLineView();
        return [_view, new RedLineDelegate(_view)];
    }

    // Hook into on-watch Customize menu (MENU → Watch Face → RedLine → Customize)
    function getSettingsView() {
        var menu = new WatchUi.Menu2({:title => "Settings"});

        var curColor = Application.Properties.getValue("foregroundColor");
        menu.addItem(new WatchUi.MenuItem(
            "Accent Color", _colorLabel(curColor), "color", null));

        var curBg = Application.Properties.getValue("BackgroundColor");
        menu.addItem(new WatchUi.MenuItem(
            "Background", _bgLabel(curBg), "background", null));

        return [menu, new RedLineSettingsDelegate(_view)];
    }

    function onSettingsChanged() {
        if (_view != null) {
            _view.loadSettings();
        }
        WatchUi.requestUpdate();
    }

    // Color value -> display label (20 MIP-palette-exact colors)
    hidden function _colorLabel(val) {
        if (val == null) { return "Orange"; }
        switch (val) {
            case 0xFFFFFF: return "White";
            case 0xFFFFAA: return "Cream";
            case 0xFFFF00: return "Yellow";
            case 0xFFFF55: return "Light Yellow";
            case 0xFFAA00: return "Amber";
            case 0xFFAA55: return "Peach";
            case 0xFF5500: return "Orange";
            case 0xAA5500: return "Rust";
            case 0xFF0000: return "Red";
            case 0xFF0055: return "Crimson";
            case 0xFF00AA: return "Raspberry";
            case 0xFF5555: return "Coral";
            case 0xFF55AA: return "Hot Pink";
            case 0xFF55FF: return "Magenta";
            case 0xAAAAFF: return "Lavender";
            case 0xAA55FF: return "Purple";
            case 0x55AAFF: return "Sky Blue";
            case 0x00FFFF: return "Cyan";
            case 0x55FFFF: return "Ice Blue";
            case 0x00FFAA: return "Seafoam";
            case 0x00FF00: return "Green";
            case 0x55FF55: return "Light Green";
            case 0xAAFF00: return "Lime";
        }
        return "Custom";
    }

    // Background color value -> display label
    hidden function _bgLabel(val) {
        if (val == null) { return "Black"; }
        switch (val) {
            case 0x000000: return "Black";
            case 0:        return "Black";
            case 0x555555: return "Dark Gray";
            case 0x000055: return "Dark Navy";
            case 0x005500: return "Dark Green";
            case 0x005555: return "Dark Teal";
            case 0xFFFFFF: return "White";
        }
        return "Black";
    }
}
