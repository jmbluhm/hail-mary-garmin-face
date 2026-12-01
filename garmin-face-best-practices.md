# Garmin Watch Face Development — Best Practices

Lessons learned building "RedLine" for the Fenix 7 Pro (454x454 MIP display, Monkey C, Connect IQ SDK).

---

## 1. Display: MIP Is Not AMOLED

The single most important thing to internalize. MIP (Memory-in-Pixel) transflective LCDs work fundamentally differently from AMOLED:

- **64-color palette.** The display quantizes every RGB value to the nearest of 64 fixed colors. You cannot pick arbitrary hex colors — you must design within the palette or accept silent rounding.
- **Black pixels cost nothing extra.** Unlike AMOLED where black = off, MIP has no battery difference between black and white backgrounds. Choose based on readability, not power.
- **Readability = contrast, not luminance.** In sunlight the display reflects ambient light. In the dark, a backlight illuminates from behind. Either way, what matters is the delta between foreground and background colors.
- **Best foreground colors on dark backgrounds:** white, amber (`0xFFAA00`), orange (`0xFF5500`), green (`0x00FF00`), yellow (`0xFFFF00`), cyan (`0x00FFFF`).
- **Avoid low-contrast pairs:** dark red on black, dark blue on black, dark green on black — they disappear in low light.

### Color presets, not math

For secondary and dim/ghost color variants, **use a hand-tuned lookup table per accent color** rather than computing percentages. Mathematical derivation (e.g., multiply RGB channels by 0.65) produces values that fall outside the 64-color palette and get rounded unpredictably. We built `_lookupSecondary()` and `_lookupDim()` switch tables for exactly this reason.

---

## 2. Power & Performance

### The update cadence you get (not choose)

- **`onUpdate()`** fires once per minute in low-power (sleep) mode and every second during the ~10-second high-power window after a wrist raise.
- **`onPartialUpdate()`** fires every second in low-power mode — this is your only path to a live seconds display while sleeping, but it has a strict power budget (~30ms).
- **You do not control the cadence.** Don't use timers. Don't poll. Just respond to the callbacks the system gives you.

### onPartialUpdate — minimize the clip region

```monkeyc
dc.setClip(x, y, w, h);    // restrict drawing to smallest bounding box
dc.setColor(CLR_BG, CLR_BG);
dc.fillRectangle(x, y, w, h);  // clear just that region
// ... draw seconds ...
dc.clearClip();
```

The smaller the clip region, the less power consumed. Measure with Watchface Diagnostics in the simulator.

### Skip partial updates when not needed

In sleep mode, if you're only showing HH:MM (no seconds), return early from `onPartialUpdate()`. This eliminates all per-second redraws and saves meaningful battery:

```monkeyc
function onPartialUpdate(dc) {
    if (_sleeping) { return; }
    // ... seconds drawing ...
}
```

### Cache expensive sensor calls

Calls like `Weather.getCurrentConditions()` and `SensorHistory.getBodyBatteryHistory()` are expensive. Don't call them every `onUpdate()` — cache the result and refresh on an interval:

```monkeyc
hidden var _cachedWeather = null;
hidden var _weatherMinute = -99;
hidden const WEATHER_INTERVAL = 15;  // minutes

function _refreshCaches(minuteOfDay) {
    var age = minuteOfDay - _weatherMinute;
    if (age < 0) { age = age + 1440; }  // midnight wrap
    if (age >= WEATHER_INTERVAL || _cachedWeather == null) {
        _cachedWeather = Weather.getCurrentConditions();
        _weatherMinute = minuteOfDay;
    }
}
```

### Zero allocations in draw calls

Never allocate objects (arrays, strings via `Lang.format`, new instances) inside `onUpdate()` or `onPartialUpdate()`. Pre-allocate everything in `onLayout()` or as class fields. For polygon icons, create the point arrays once and update coordinates in-place:

```monkeyc
// In onLayout():
_boltPoly = [[0,0], [0,0], [0,0], [0,0], [0,0], [0,0]];

// In draw function — mutate, don't allocate:
_boltPoly[0] = [x + 10, y];
_boltPoly[1] = [x + 4, y + 9];
// ...
dc.fillPolygon(_boltPoly);
```

---

## 3. Circular Screen Layout

### Safe zone math

On a round display, the usable width at any Y position is constrained by the circle. Compute safe half-width geometrically:

```monkeyc
private function _safeHalfWidth(y) {
    var dy = (y - _cy).abs().toFloat();
    var r  = _cy.toFloat();
    if (dy >= r) { return 0; }
    return (Math.sqrt(r * r - dy * dy) - 14.0).toNumber();  // 14px buffer
}
```

Use this during layout to verify that text/widgets won't clip at any row. Log the results — you will need them when iterating on font sizes:

```monkeyc
System.println("Time y=" + _yTime + " safeWidth=" + (_safeHalfWidth(_yTime) * 2));
```

### Never hard-code pixel positions

Compute all coordinates as proportions of screen dimensions in `onLayout()`:

```monkeyc
_yBattText = _height * 11 / 100;
_yDate     = _height * 25 / 100;
_yTime     = _cy;  // vertically centered
_yGrid1    = _height * 68 / 100;
```

This makes the face portable to other round devices with different resolutions.

### Enforce safe width at layout time

After computing grid positions, check whether your content fits within the safe zone and shift inward if needed:

```monkeyc
var safeG1 = _safeHalfWidth(_yGrid1);
var maxRight = _cx + safeG1 - 4;
if (_xRight + contentWidth > maxRight) {
    var shift = (_xRight + contentWidth) - maxRight;
    _xLeft  -= shift;
    _xRight -= shift;
}
```

---

## 4. Custom Bitmap Fonts

### The pipeline

1. Start with a TTF (e.g., DSEG7Classic-Light.ttf)
2. Use the Connect IQ SDK's BMFont tool or a compatible generator to produce a `.fnt` + `_0.png` spritesheet
3. Place both files in `resources/fonts/`
4. Register in `resources/fonts/fonts.xml`:

```xml
<font id="DSEG7Time" filename="dseg7_time.fnt" filter="0123456789: " />
```

5. Load in code: `_fontTime = WatchUi.loadResource(Rez.Fonts.DSEG7Time);`

### Filter attribute

The `filter` attribute in `fonts.xml` restricts which glyphs are included in the compiled font. For a time display, `filter="0123456789: "` is all you need — this keeps memory usage minimal.

### Multiple font weights

We use two weights — light for active/backlit mode and bold for passive/sleep mode. The bold weight has thicker strokes that are more readable on the transflective display without backlight:

```monkeyc
var font = _sleeping ? _fontBold : _fontTime;
```

### Font sizing iteration loop

Getting the right font size for a round display is trial-and-error. Build in diagnostic logging from day one:

```monkeyc
var timeW = dc.getTextWidthInPixels("00:00:00", _fontBold);
var safeW = _safeHalfWidth(_yTime) * 2;
var slack = safeW - timeW;
if (timeW > safeW) {
    System.println("TIME TOO WIDE — reduce font size by 2px");
} else if (slack > 20) {
    System.println("slack=" + slack + "px — consider increasing font size");
}
```

Regenerate the bitmap font at a different pixel size, rebuild, check the logs — repeat until slack is small but positive.

---

## 5. Settings Architecture

### Three layers of settings access

1. **Garmin Connect Mobile app** — uses `resources/settings/settings.xml` to auto-generate a settings UI. Values stored as `Application.Properties`.
2. **On-watch menu** (long-press MENU) — `getSettingsView()` in your AppBase subclass builds a `Menu2` and returns it with a delegate.
3. **On-watch via WatchFaceDelegate** — `onMenu()` in your delegate can push the same `Menu2`.

All three should write to the same `Application.Properties` keys and call the same `loadSettings()` method on the view.

### settings.xml uses decimal, code uses hex

This is a major gotcha. In `settings.xml`, list entry values must be **decimal integers**:

```xml
<listEntry value="16733440">Orange</listEntry>   <!-- 0xFF5500 in decimal -->
```

But in Monkey C code, you work with hex: `0xFF5500`. Use a converter. Getting this wrong means settings silently don't match.

### Sub-menus for picker patterns

For settings with many options (color picker, widget picker), push a sub-menu rather than cramming everything into the top-level menu:

```monkeyc
function onSelect(item) {
    if (id.equals("color")) {
        var menu = new WatchUi.Menu2({:title => "Accent Color"});
        // ... add items ...
        WatchUi.pushView(menu, new ColorPickerDelegate(_view), WatchUi.SLIDE_LEFT);
    }
}
```

After selection in the sub-menu, pop both the sub-menu and parent menu so the parent rebuilds with updated sublabels:

```monkeyc
WatchUi.popView(WatchUi.SLIDE_RIGHT);  // pop sub-menu
WatchUi.popView(WatchUi.SLIDE_RIGHT);  // pop parent menu
```

### Reload settings into the view

When settings change (from any source), call `loadSettings()` on the view then `WatchUi.requestUpdate()`:

```monkeyc
function onSettingsChanged() {
    if (_view != null) { _view.loadSettings(); }
    WatchUi.requestUpdate();
}
```

---

## 6. Monkey C Gotchas

### Null safety everywhere

Almost every sensor API can return null. Always guard:

```monkeyc
var actInfo = Activity.getActivityInfo();
if (actInfo != null && actInfo.currentHeartRate != null) {
    val = actInfo.currentHeartRate.toString();
}
```

### Feature detection with `has`

Not all devices support all fields. Use `has` before accessing optional properties:

```monkeyc
if (monInfo has :floorsClimbed && monInfo.floorsClimbed != null) {
    val = monInfo.floorsClimbed.toString();
}
```

### Integer division is truncating

`5 / 2` = `2`, not `2.5`. For float math, make at least one operand a float:

```monkeyc
var mi = monInfo.distance.toFloat() / 160934.0;
```

### String concatenation with numbers

Numbers don't auto-coerce to strings. Convert explicitly:

```monkeyc
var s = val.toNumber().toString() + "%";
```

### format("%02d") for zero-padding

Essential for time display. Works on Number types:

```monkeyc
var minStr = clockTime.min.format("%02d");
```

### Don't call View.onUpdate(dc) without layouts

If you're doing all custom drawing (no XML layouts), calling `View.onUpdate(dc)` will crash because it tries to render a null layout. Just don't call super.

### setColor before every draw

Color state can be stale. Always call `dc.setColor()` immediately before each draw operation:

```monkeyc
dc.setColor(CLR_PRIMARY, Graphics.COLOR_TRANSPARENT);
dc.drawText(...);
dc.setColor(CLR_SECONDARY, Graphics.COLOR_TRANSPARENT);  // set again!
dc.fillRectangle(...);
```

---

## 7. Icons Without SVG

Garmin has no SVG support. You have three options:

1. **`dc.fillPolygon()`** — best for complex shapes (hearts, lightning bolts, flames). Pre-allocate the point array and mutate coordinates at draw time.
2. **`dc.fillRectangle()` / `dc.fillCircle()` / `dc.drawLine()`** — combine primitives for simpler icons (bar charts, thermometers, clock faces).
3. **Bitmap resources** — highest fidelity but costs memory. Use only if polygon approximations aren't good enough.

Icon sizing tip: keep icons around 14-18px wide so they sit well next to `FONT_SMALL` text in a data grid.

---

## 8. Sleep/Wake Mode Strategy

### Simplify the sleep mode display

In sleep mode, the backlight is off and `onUpdate()` only fires once per minute. Show less information — hiding widgets and showing only the time reduces visual clutter on an unlit MIP display and makes the remaining content more readable:

```monkeyc
if (!_sleeping) {
    _drawBatteryText(dc, sysStat);
    _drawDate(dc, now);
    _drawDataGrid(dc, actInfo, monInfo, weather, sysStat);
}
```

### Font weight switching

Use a bolder font weight in sleep mode for better readability without backlight. The transflective display renders thin strokes poorly in ambient light:

```monkeyc
var font = _sleeping ? _fontBold : _fontTime;
```

### Always render full face in onUpdate

Even though you simplify content in sleep mode, always do a full redraw in `onUpdate()` — don't try to be clever with partial state. The Light button may activate the backlight without triggering `onExitSleep()`, so the face should always look correct.

---

## 9. Body Battery — The Special Snowflake

`ActivityMonitor.getInfo().bodyBattery` returns `null` on many devices (including fenix7pro). The working approach is `SensorHistory`:

```monkeyc
if ((Toybox has :SensorHistory) &&
    (Toybox.SensorHistory has :getBodyBatteryHistory)) {
    var iter = Toybox.SensorHistory.getBodyBatteryHistory({:period => 1});
    if (iter != null) {
        var sample = iter.next();
        if (sample != null && sample.data != null) {
            return sample.data.toNumber().toString();
        }
    }
}
```

This requires the `SensorHistory` permission in `manifest.xml`. Most other sensors (`ActivityMonitor`, `System`, `Weather`) do **not** need explicit permissions.

---

## 10. Project Structure

```
project/
├── manifest.xml              ← device targets, permissions, entry point
├── monkey.jungle             ← build config (usually just project.manifest)
├── resources/
│   ├── fonts/
│   │   ├── fonts.xml         ← font registration with filter attrs
│   │   ├── myfont.fnt        ← bitmap font descriptor
│   │   └── myfont_0.png      ← glyph spritesheet
│   ├── settings/
│   │   └── settings.xml      ← Garmin Connect Mobile settings UI
│   ├── strings/
│   │   └── strings.xml       ← all user-facing strings
│   ├── drawables/
│   │   └── drawables.xml
│   └── images/
│       └── launcher_icon.png
└── source/
    ├── MyApp.mc              ← AppBase — getInitialView, getSettingsView
    ├── MyView.mc             ← WatchFace — all rendering logic
    ├── MyDelegate.mc         ← WatchFaceDelegate — power budget, on-watch menu
    └── MySettingsMenu.mc     ← Menu2InputDelegate + picker delegates
```

Keep rendering logic in the view. Keep menu/settings logic in separate delegate files. The AppBase should be thin — just wiring.

---

## 11. Debugging & Iteration

### System.println is your best friend

There is no debugger for watch face rendering. Use `System.println()` liberally during development for layout diagnostics, safe zone checks, and font sizing. View output in the simulator console.

### Watchface Diagnostics

In the simulator: File > View Watchface Diagnostics. This shows `onPartialUpdate` execution time — target under 30ms.

### Build workflow

```
Ctrl+Shift+P → "Monkey C: Build for Simulator" → select device
Ctrl+F5 → Run in simulator
```

For device deployment: build `.prg`, connect watch via USB, copy to `GARMIN/Apps/`.

### Test on the actual device early

The simulator's color rendering does not match MIP. Colors that look fine in the sim may be illegible on the real display. Deploy to hardware as soon as your layout is stable.

---

## 12. Configurable Widget Grid Pattern

A reusable pattern for data complications — define widget types as constants, store slot assignments in settings, and dispatch drawing through a single function:

```monkeyc
hidden const W_NONE = 0;
hidden const W_HR   = 1;
hidden const W_STEPS = 2;
// ...

hidden var _widgetSlots = [1, 2, 10, 7];  // default config

function _drawDataGrid(dc, actInfo, monInfo, weather, sysStat) {
    for (var i = 0; i < 4; i++) {
        if (_widgetSlots[i] != W_NONE) {
            _drawWidget(dc, _slotXs[i], _slotYs[i], _widgetSlots[i],
                        actInfo, monInfo, weather, sysStat);
        }
    }
}
```

Each widget type has an icon draw function + data extraction in a switch statement. This makes adding new widgets trivial — add a constant, a case in the switch, an icon function, and a settings entry.

---

## Summary of Hard-Won Lessons

| Lesson | Why it matters |
|---|---|
| MIP has 64 colors — use preset lookup tables | Mathematical color derivation hits wrong palette entries |
| Cache sensor data with timed refresh | Weather/body battery calls are expensive per-frame |
| Compute safe width geometrically for round screens | Content clips at edges without explicit checking |
| Use `settings.xml` values in decimal, not hex | Silent mismatch between Connect Mobile and on-watch |
| Pre-allocate all arrays, use bold font in sleep | Memory/battery discipline is non-negotiable |
| Body battery needs SensorHistory, not ActivityMonitor | The "obvious" API returns null on real hardware |
| Log font width vs safe width during layout | Font sizing is iterative — diagnostics save hours |
| Pop both sub-menu and parent after picker selection | Otherwise parent menu shows stale sublabels |
| Always full-redraw in onUpdate, even sleeping | Light button doesn't trigger onExitSleep |
| Test colors on real MIP hardware, not just simulator | Simulator color rendering doesn't match the device |
