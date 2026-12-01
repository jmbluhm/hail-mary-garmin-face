using Toybox.Application;
using Toybox.WatchUi;
using Toybox.System;

class RedLineDelegate extends WatchUi.WatchFaceDelegate {

    hidden var _view;

    function initialize(view) {
        WatchFaceDelegate.initialize();
        _view = view;
    }

    function onMenu() {
        var menu = new WatchUi.Menu2({:title => "Settings"});

        // Color item
        var curColor = Application.Properties.getValue("foregroundColor");
        menu.addItem(new WatchUi.MenuItem(
            "Accent Color", _colorLabel(curColor), "color", null));

        // Background item
        var curBg = Application.Properties.getValue("BackgroundColor");
        var bgLabel = (curBg != null && curBg == 1) ? "White" : "Black";
        menu.addItem(new WatchUi.MenuItem(
            "Background", bgLabel, "background", null));

        WatchUi.pushView(menu, new RedLineSettingsDelegate(_view), WatchUi.SLIDE_UP);
        return true;
    }

    function onPowerBudgetExceeded(powerInfo) {
        System.println("WARNING: Power budget exceeded in onPartialUpdate");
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
            case 0xFF0000: return "Red";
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
}
