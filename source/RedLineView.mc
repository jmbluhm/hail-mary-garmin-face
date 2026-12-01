using Toybox.Application;
using Toybox.Graphics;
using Toybox.Lang;
using Toybox.System;
using Toybox.WatchUi;
using Toybox.Time;
using Toybox.Time.Gregorian;
using Toybox.Activity;
using Toybox.ActivityMonitor;
using Toybox.Weather;
using Toybox.Math;
using Toybox.Position;

// Layout:
//                  TMP
//         HRT       73       BAT
//         72                 85%
//     HRS         MIN          SEC
//    |‾‾‾‾‾‾‾‾‾‾‾‾‾ ‾‾‾‾‾‾‾‾‾‾‾‾‾‾|
//    |   04 : 38 : 04             |
//    |______________________ 27 __|
//          SUNRISE IN 10:25
class RedLineView extends WatchUi.WatchFace {

    // Colors (loaded from settings)
    // MIP display: high contrast matters, not luminance
    hidden var CLR_PRIMARY   = 0xFF5500;
    hidden var CLR_SECONDARY = 0xAA3300;
    hidden var CLR_GHOST     = 0x551100;
    hidden var CLR_BG        = 0x000000;

    // Font references
    private var _fontTime;    // DSEG7 bold — time and TMP
    private var _fontSmall;   // DSEG14 — small segmented readouts and text
    private var _fontLabel;   // tiny sans — field labels

    // Cached layout coordinates
    var _width;
    var _height;
    var _cx;
    var _cy;
    var _edge;      // inset from the screen circle — just inside the bezel
    var _yTmpLabel;
    var _yTmpVal;
    var _xSideL;
    var _xSideR;
    var _ySideLabel;
    var _ySideVal;
    var _yUnitLabel;
    var _xHrs;
    var _xSec;
    var _yTimeTop;  // top edge of the time digits
    var _timeW;
    var _xFrameL;
    var _xFrameR;
    var _yFrameTop;
    var _yFrameBot;
    var _lineW;
    var _cornerGap;
    var _yDay;
    var _dayHalfW;
    var _dayGap;
    var _ySunrise;

    // Font height caches
    var _hTime;
    var _hSmall;
    var _hLabel;

    // Sleep state
    var _sleeping = false;

    // Sensor data caches — expensive calls refreshed on intervals
    private var _cachedWeather = null;        // Weather.getCurrentConditions()
    private var _nextSunrise = null;          // Unix seconds of the next sunrise
    private var _weatherMinute = -99;         // last refresh minute-of-day
    hidden const WEATHER_INTERVAL = 15;       // refresh every 15 minutes

    // Last known location (degrees) — persisted so sunrise works without GPS / phone
    private var _lat = null;
    private var _lon = null;

    function initialize() {
        WatchFace.initialize();
        loadSettings();

        var loc = Application.Storage.getValue("location");
        if (loc instanceof Lang.Array && loc.size() == 2) {
            _lat = loc[0];
            _lon = loc[1];
        }
    }

    function loadSettings() {
        // Load color — MIP-optimized preset palette
        var color = Application.Properties.getValue("foregroundColor");
        if (color != null && color instanceof Number) {
            CLR_PRIMARY = color;
        } else {
            CLR_PRIMARY = 0xFF5500;
        }
        // Lookup secondary (~65%) and ghost (~35%) per color
        // Preset values tuned for MIP 64-color palette contrast
        CLR_SECONDARY = _lookupSecondary(CLR_PRIMARY);
        CLR_GHOST = _lookupDim(CLR_PRIMARY);

        // Load background color (0 = black, or actual color value)
        // Backward compat: old value 1 meant white
        var bgPref = Application.Properties.getValue("BackgroundColor");
        if (bgPref != null && bgPref instanceof Number && bgPref > 1) {
            CLR_BG = bgPref;
        } else if (bgPref != null && bgPref instanceof Number && bgPref == 1) {
            CLR_BG = 0xFFFFFF;
        } else {
            CLR_BG = 0x000000;
        }
    }

    hidden function _lookupSecondary(primary) {
        switch (primary) {
            case 0xFFFFFF: return 0xAAAAAA;
            case 0xFFAA00: return 0xAA7700;
            case 0xFF5500: return 0xAA3300;
            case 0xAA5500: return 0x553300;
            case 0xFF0000: return 0xAA0000;
            case 0xFF0055: return 0xAA0033;
            case 0xFF00AA: return 0xAA0055;
            case 0x00FF00: return 0x00AA00;
            case 0x00FFFF: return 0x00AAAA;
            case 0xFFFF00: return 0xAAAA00;
            case 0xFF5555: return 0xAA3333;
            case 0x55AAFF: return 0x3377AA;
        }
        // Fallback: derive mathematically
        var r = (primary >> 16) & 0xFF;
        var g = (primary >> 8) & 0xFF;
        var b = primary & 0xFF;
        return ((r * 2 / 3) << 16) | ((g * 2 / 3) << 8) | (b * 2 / 3);
    }

    hidden function _lookupDim(primary) {
        switch (primary) {
            case 0xFFFFFF: return 0x555555;
            case 0xFFAA00: return 0x553300;
            case 0xFF5500: return 0x551100;
            case 0xAA5500: return 0x331100;
            case 0xFF0000: return 0x550000;
            case 0xFF0055: return 0x550022;
            case 0xFF00AA: return 0x550033;
            case 0x00FF00: return 0x005500;
            case 0x00FFFF: return 0x005555;
            case 0xFFFF00: return 0x555500;
            case 0xFF5555: return 0x551111;
            case 0x55AAFF: return 0x113355;
        }
        // Fallback: derive mathematically
        var r = (primary >> 16) & 0xFF;
        var g = (primary >> 8) & 0xFF;
        var b = primary & 0xFF;
        return ((r / 3) << 16) | ((g / 3) << 8) | (b / 3);
    }

    function onLayout(dc) {
        _width  = dc.getWidth();
        _height = dc.getHeight();
        _cx     = _width / 2;
        _cy     = _height / 2;

        _fontTime  = WatchUi.loadResource(Rez.Fonts.DSEG7Bold);
        _fontSmall = WatchUi.loadResource(Rez.Fonts.DSEG14Small);
        _fontLabel = WatchUi.loadResource(Rez.Fonts.LabelTiny);

        _hTime  = dc.getFontHeight(_fontTime);
        _hSmall = dc.getFontHeight(_fontSmall);
        _hLabel = dc.getFontHeight(_fontLabel);

        // Everything is pushed out to the screen circle, inset by _edge.
        // The bezel hides nothing, so use all of the glass.
        _edge = _width * 15 / 1000;
        var gap = _height * 1 / 100;

        // Time block — centred, frame spans the full chord at its height
        // Positioned by top edge (not VCENTER) so the frame gaps are exactly equal
        _yTimeTop = _cy - _hTime / 2;
        _timeW  = dc.getTextWidthInPixels("00:00:00", _fontTime);
        var pairW = dc.getTextWidthInPixels("00", _fontTime);
        _xHrs   = _cx - _timeW / 2 + pairW / 2;
        _xSec   = _cx + _timeW / 2 - pairW / 2;

        var frameGap = _height * 2 / 100;
        _lineW     = (_width / 227 > 2) ? _width / 227 : 2;
        _cornerGap = _lineW * 2;
        _yFrameTop = _yTimeTop - frameGap - _lineW;
        _yFrameBot = _yTimeTop + _hTime + frameGap;
        var frameHalf = _chordHalf(_yFrameTop) - _edge;
        _xFrameL   = _cx - frameHalf;
        _xFrameR   = _cx + frameHalf;
        _yUnitLabel = _yFrameTop - gap - _hLabel / 2;

        // Top row and sunrise sit one row-gap away from the time block,
        // so the face stays balanced around the frame
        var rowGap = _height * 8 / 100;

        // Top row — TMP, HRT and BAT values share a bottom edge
        var rowBottom = _yUnitLabel - _hLabel / 2 - rowGap;
        _yTmpVal   = rowBottom - _hTime / 2;
        _yTmpLabel = _yTmpVal - _hTime / 2 - gap - _hLabel / 2;

        // HRT / BAT slots pushed out to the side edges.
        // HRT slot fits "000", BAT slot fits "100%"; values centre in their slot.
        _ySideVal   = rowBottom - _hSmall / 2;
        _ySideLabel = _ySideVal - _hSmall / 2 - gap * 2 - _hLabel / 2;
        var sideHalf = _chordHalf(_ySideVal - _hSmall / 2) - _edge;
        _xSideL = _cx - sideHalf + dc.getTextWidthInPixels("000", _fontSmall) / 2;
        _xSideR = _cx + sideHalf - dc.getTextWidthInPixels("100%", _fontSmall) / 2;

        // Day of month sits under the SEC column, breaking the bottom line
        _dayHalfW = dc.getTextWidthInPixels("00", _fontSmall) / 2;
        _dayGap   = _width * 2 / 100;
        _yDay     = _yFrameBot + _lineW + gap + _hSmall / 2;

        // Sunrise — mirrors the top row's gap below the day of month
        _ySunrise = _yDay + _hSmall / 2 + rowGap + _hSmall / 2;
        var sunFits = dc.getTextWidthInPixels("SUNRISE IN 00:00", _fontSmall) / 2
                    <= _chordHalf(_ySunrise + _hSmall / 2) - _edge;

        System.println("hTime=" + _hTime + " timeW=" + _timeW + " frame=" + _xFrameL + ".." + _xFrameR +
                       " timePad=" + (frameHalf - _lineW - _timeW / 2) +
                       " side=" + _xSideL + "/" + _xSideR + "@" + _ySideVal +
                       " tmp@" + _yTmpVal + " day@" + _yDay + " sunrise@" + _ySunrise + (sunFits ? "" : " SUNRISE CLIPS") +
                       " screen=" + _width);
    }

    // Half-width of the screen circle at row y
    hidden function _chordHalf(y) {
        var dy = (y - _cy).abs().toFloat();
        var r  = _cy.toFloat();
        if (dy >= r) { return 0; }
        return Math.sqrt(r * r - dy * dy).toNumber();
    }

    function onUpdate(dc) {
        dc.setColor(CLR_BG, CLR_BG);
        dc.clear();

        var clockTime = System.getClockTime();
        var now       = Gregorian.info(Time.now(), Time.FORMAT_SHORT);

        // Expensive calls — cached with interval-based refresh
        var minuteOfDay = clockTime.hour * 60 + clockTime.min;
        _refreshCaches(minuteOfDay);

        _drawTimeBlock(dc, now);
        _drawTime(dc, clockTime);

        // Always draw everything — the backlight button doesn't wake a watch
        // face, so anything hidden in sleep would stay hidden. On MIP this
        // costs nothing extra: sleep mode only redraws once a minute.
        _drawReadings(dc, Activity.getActivityInfo(), System.getSystemStats());
        _drawSunrise(dc);
    }

    // Refresh expensive sensor caches on their respective intervals
    hidden function _refreshCaches(minuteOfDay) {
        var weatherAge = minuteOfDay - _weatherMinute;
        if (weatherAge < 0) { weatherAge = weatherAge + 1440; } // midnight wrap
        if (weatherAge >= WEATHER_INTERVAL || _cachedWeather == null) {
            _cachedWeather = Weather.getCurrentConditions();
            _weatherMinute = minuteOfDay;
            _updateLocation();
            _nextSunrise   = _computeNextSunrise();
        } else if (_lat == null) {
            // No location yet — keep looking so sunrise appears as soon as one arrives
            _updateLocation();
            _nextSunrise = _computeNextSunrise();
        }
    }

    function onPartialUpdate(dc) {
        // In sleep mode we only show HH:MM (no seconds) — skip partial updates
        // This saves battery: no per-second redraws when backlight is off
        if (_sleeping) {
            return;
        }

        // Clip to the digits only so the surrounding frame is left intact
        var clipX = _cx - _timeW / 2 - 2;
        var clipY = _yTimeTop - 2;
        var clipW = _timeW + 4;
        var clipH = _hTime + 4;

        dc.setClip(clipX, clipY, clipW, clipH);
        dc.setColor(CLR_BG, CLR_BG);
        dc.fillRectangle(clipX, clipY, clipW, clipH);
        _drawTime(dc, System.getClockTime());
        dc.clearClip();
    }

    function onEnterSleep() {
        _sleeping = true;
        WatchUi.requestUpdate();
    }

    function onExitSleep() {
        _sleeping = false;
        WatchUi.requestUpdate();
    }

    // ── Drawing helpers ──────────────────────────────────────

    function _drawTime(dc, clockTime) {
        var h12 = clockTime.hour % 12;
        if (h12 == 0) { h12 = 12; }

        // Always show HH:MM:SS format — in passive mode freeze seconds at "00"
        var secStr  = _sleeping ? "00" : clockTime.sec.format("%02d");
        var timeStr = h12.format("%02d") + ":" + clockTime.min.format("%02d") + ":" + secStr;

        dc.setColor(CLR_PRIMARY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, _yTimeTop, _fontTime, timeStr, Graphics.TEXT_JUSTIFY_CENTER);
    }

    // HRS / MIN / SEC labels, bracket frame, and day of month
    function _drawTimeBlock(dc, now) {
        var justify = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var lw = _lineW;
        var cg = _cornerGap;

        dc.setColor(CLR_PRIMARY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_xHrs, _yUnitLabel, _fontLabel, "HRS", justify);
        dc.drawText(_cx,   _yUnitLabel, _fontLabel, "MIN", justify);
        dc.drawText(_xSec, _yUnitLabel, _fontLabel, "SEC", justify);

        // Side bars — two segments split at the time's midline, like a
        // segment display, stopping short of the bottom line
        var barMidGap = cg * 3 / 2;
        var mid  = _yTimeTop + _hTime / 2;
        var topH = mid - barMidGap / 2 - _yFrameTop;
        var botY = mid + barMidGap / 2;
        var botH = _yFrameBot - cg - botY;
        dc.fillRectangle(_xFrameL, _yFrameTop, lw, topH);
        dc.fillRectangle(_xFrameL, botY, lw, botH);
        dc.fillRectangle(_xFrameR - lw, _yFrameTop, lw, topH);
        dc.fillRectangle(_xFrameR - lw, botY, lw, botH);

        // Top line — split in the middle under MIN, corners left open
        var lineL = _xFrameL + lw + cg;
        var lineR = _xFrameR - lw - cg;
        dc.fillRectangle(lineL, _yFrameTop, _cx - cg - lineL, lw);
        dc.fillRectangle(_cx + cg, _yFrameTop, lineR - _cx - cg, lw);

        // Bottom line — broken around the day of month
        var dayL = _xSec - _dayHalfW - _dayGap;
        var dayR = _xSec + _dayHalfW + _dayGap;
        dc.fillRectangle(lineL, _yFrameBot, dayL - lineL, lw);
        dc.fillRectangle(dayR, _yFrameBot, lineR - dayR, lw);
        dc.drawText(_xSec, _yDay, _fontSmall, now.day.format("%02d"), justify);
    }

    // TMP (centre, large), HRT (left), BAT (right)
    function _drawReadings(dc, actInfo, sysStat) {
        var justify = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

        var tmp = "--";
        if (_cachedWeather != null && _cachedWeather.temperature != null) {
            tmp = (_cachedWeather.temperature.toFloat() * 9.0 / 5.0 + 32.0).toNumber().toString();
        }

        var hrt = "--";
        var hr = _getHeartRate(actInfo);
        if (hr != null) {
            hrt = hr.toString();
        }

        var bat = "--";
        if (sysStat != null) {
            bat = sysStat.battery.toNumber().toString() + "%";
        }

        dc.setColor(CLR_PRIMARY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx,     _yTmpLabel,  _fontLabel, "TMP", justify);
        dc.drawText(_xSideL, _ySideLabel, _fontLabel, "HRT", justify);
        dc.drawText(_xSideR, _ySideLabel, _fontLabel, "BAT", justify);

        dc.drawText(_cx,     _yTmpVal,  _fontTime,  tmp, justify);
        dc.drawText(_xSideL, _ySideVal, _fontSmall, hrt, justify);
        dc.drawText(_xSideR, _ySideVal, _fontSmall, bat, justify);
    }

    // Countdown to the next sunrise, e.g. "SUNRISE IN 10:25"
    function _drawSunrise(dc) {
        var now = Time.now().value();
        if (_nextSunrise != null && _nextSunrise <= now) {
            _nextSunrise = _computeNextSunrise();
        }

        // No location yet reads differently from "no sunrise" (polar night / day)
        var text = "NO LOCATION";
        if (_nextSunrise != null) {
            var mins = (_nextSunrise - now) / 60;
            text = "SUNRISE IN " + (mins / 60).format("%02d") + ":" + (mins % 60).format("%02d");
        } else if (_lat != null) {
            text = "SUNRISE IN --:--";
        }

        dc.setColor(CLR_PRIMARY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, _ySunrise, _fontSmall, text,
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // ── Data helpers ────────────────────────────────────────

    // Live HR when available, otherwise the most recent sample from history
    function _getHeartRate(actInfo) {
        if (actInfo != null && actInfo.currentHeartRate != null) {
            return actInfo.currentHeartRate;
        }
        if (ActivityMonitor has :getHeartRateHistory) {
            var sample = ActivityMonitor.getHeartRateHistory(1, true).next();
            if (sample != null && sample.heartRate != ActivityMonitor.INVALID_HR_SAMPLE) {
                return sample.heartRate;
            }
        }
        return null;
    }

    // Pick up a fresh location from the watch's last known position, else the
    // activity GPS fix, else the weather report's location, and persist it so sunrise keeps working without either
    function _updateLocation() {
        var loc = null;
        var posInfo = (Toybox has :Position) ? Position.getInfo() : null;
        var actInfo = Activity.getActivityInfo();
        if (posInfo != null && posInfo.position != null &&
            posInfo.accuracy != Position.QUALITY_NOT_AVAILABLE) {
            loc = posInfo.position;                     // last known fix, no GPS power-up
        } else if (actInfo != null && actInfo.currentLocation != null) {
            loc = actInfo.currentLocation;
        } else if (_cachedWeather != null && _cachedWeather.observationLocationPosition != null) {
            loc = _cachedWeather.observationLocationPosition;
        }
        if (loc == null) {
            return;
        }

        var deg = loc.toDegrees();
        var lat = deg[0].toFloat();
        var lon = deg[1].toFloat();
        // Reject "no fix" placeholders (0,0 and the 180° invalid marker)
        if (lat.abs() > 90 || lon.abs() > 180 || (lat.abs() < 0.01 && lon.abs() < 0.01)) {
            return;
        }

        // Only write storage when we've moved ~1 km — keeps flash writes rare
        if (_lat == null || (lat - _lat).abs() > 0.01 || (lon - _lon).abs() > 0.01) {
            _lat = lat;
            _lon = lon;
            Application.Storage.setValue("location", [lat, lon]);
        }
    }

    // Unix seconds of the next sunrise at the last known location (null if unknown)
    function _computeNextSunrise() {
        if (_lat == null) {
            return null;
        }
        return SunCalc.nextSunrise(_lat, _lon, Time.now().value());
    }
}
