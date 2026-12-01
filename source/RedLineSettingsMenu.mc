using Toybox.Application;
using Toybox.WatchUi;

class RedLineSettingsDelegate extends WatchUi.Menu2InputDelegate {

    hidden var _view;

    function initialize(view) {
        Menu2InputDelegate.initialize();
        _view = view;
    }

    function onSelect(item) {
        var id = item.getId();

        if (id.equals("background")) {
            // Push background sub-menu — MIP-palette dark backgrounds
            var menu = new WatchUi.Menu2({:title => "Background"});
            menu.addItem(new WatchUi.MenuItem("Black",      null, 0x000000, null));
            menu.addItem(new WatchUi.MenuItem("Dark Gray",   null, 0x555555, null));
            menu.addItem(new WatchUi.MenuItem("Dark Navy",   null, 0x000055, null));
            menu.addItem(new WatchUi.MenuItem("Dark Green",  null, 0x005500, null));
            menu.addItem(new WatchUi.MenuItem("Dark Teal",   null, 0x005555, null));
            menu.addItem(new WatchUi.MenuItem("White",       null, 0xFFFFFF, null));
            WatchUi.pushView(menu, new BackgroundPickerDelegate(_view), WatchUi.SLIDE_LEFT);
        } else if (id.equals("color")) {
            // Push color sub-menu — 20 MIP-palette-exact high-contrast colors
            var menu = new WatchUi.Menu2({:title => "Accent Color"});
            menu.addItem(new WatchUi.MenuItem("White",        null, 0xFFFFFF, null));
            menu.addItem(new WatchUi.MenuItem("Cream",        null, 0xFFFFAA, null));
            menu.addItem(new WatchUi.MenuItem("Yellow",       null, 0xFFFF00, null));
            menu.addItem(new WatchUi.MenuItem("Light Yellow", null, 0xFFFF55, null));
            menu.addItem(new WatchUi.MenuItem("Amber",        null, 0xFFAA00, null));
            menu.addItem(new WatchUi.MenuItem("Peach",        null, 0xFFAA55, null));
            menu.addItem(new WatchUi.MenuItem("Orange",       null, 0xFF5500, null));
            menu.addItem(new WatchUi.MenuItem("Rust",         null, 0xAA5500, null));
            menu.addItem(new WatchUi.MenuItem("Red",          null, 0xFF0000, null));
            menu.addItem(new WatchUi.MenuItem("Crimson",      null, 0xFF0055, null));
            menu.addItem(new WatchUi.MenuItem("Raspberry",    null, 0xFF00AA, null));
            menu.addItem(new WatchUi.MenuItem("Coral",        null, 0xFF5555, null));
            menu.addItem(new WatchUi.MenuItem("Hot Pink",     null, 0xFF55AA, null));
            menu.addItem(new WatchUi.MenuItem("Magenta",      null, 0xFF55FF, null));
            menu.addItem(new WatchUi.MenuItem("Lavender",     null, 0xAAAAFF, null));
            menu.addItem(new WatchUi.MenuItem("Purple",       null, 0xAA55FF, null));
            menu.addItem(new WatchUi.MenuItem("Sky Blue",     null, 0x55AAFF, null));
            menu.addItem(new WatchUi.MenuItem("Cyan",         null, 0x00FFFF, null));
            menu.addItem(new WatchUi.MenuItem("Ice Blue",     null, 0x55FFFF, null));
            menu.addItem(new WatchUi.MenuItem("Seafoam",      null, 0x00FFAA, null));
            menu.addItem(new WatchUi.MenuItem("Green",        null, 0x00FF00, null));
            menu.addItem(new WatchUi.MenuItem("Light Green",  null, 0x55FF55, null));
            menu.addItem(new WatchUi.MenuItem("Lime",         null, 0xAAFF00, null));
            WatchUi.pushView(menu, new ColorPickerDelegate(_view), WatchUi.SLIDE_LEFT);
        }
    }

    function onBack() {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}

// Handles color selection from the color sub-menu
class ColorPickerDelegate extends WatchUi.Menu2InputDelegate {

    hidden var _view;

    function initialize(view) {
        Menu2InputDelegate.initialize();
        _view = view;
    }

    function onSelect(item) {
        var colorVal = item.getId();
        Application.Properties.setValue("foregroundColor", colorVal);
        _view.loadSettings();
        // Pop submenu + parent menu so sublabels rebuild correctly next open
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
        WatchUi.requestUpdate();
    }

    function onBack() {
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }
}

// Handles background selection
class BackgroundPickerDelegate extends WatchUi.Menu2InputDelegate {

    hidden var _view;

    function initialize(view) {
        Menu2InputDelegate.initialize();
        _view = view;
    }

    function onSelect(item) {
        var bgVal = item.getId();
        Application.Properties.setValue("BackgroundColor", bgVal);
        _view.loadSettings();
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
        WatchUi.requestUpdate();
    }

    function onBack() {
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }
}
