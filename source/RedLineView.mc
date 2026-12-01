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
    private var _fontTime;    // DSEG7 regular — active mode (backlight on)
    private var _fontBold;    // DSEG7 bold — passive/sleep mode (backlight off)
    private var _fontSmall;   // DSEG14 — small segmented readouts and text
    private var _fontLabel;   // tiny sans — field labels

    // Cached layout coordinates
    var _width;
    var _height;
    var _cx;
    var _cy;
    var _yTmpLabel;
    var _yTmpVal;
    var _xSideL;
    var _xSideR;
    var _ySideLabel;
    var _ySideVal;
    var _yUnitLabel;
    var _xHrs;
    var _xSec;
    var _yTime;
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
    private var _nextSunrise = null;          // Moment of the next sunrise
    private var _weatherMinute = -99;         // last refresh minute-of-day
    hidden const WEATHER_INTERVAL = 15;       // refresh every 15 minutes

    function initialize() {
        WatchFace.initialize();
        loadSettings();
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

        _fontTime  = WatchUi.loadResource(Rez.Fonts.DSEG7Time);
        _fontBold  = WatchUi.loadResource(Rez.Fonts.DSEG7Bold);
        _fontSmall = WatchUi.loadResource(Rez.Fonts.DSEG14Small);
        _fontLabel = WatchUi.loadResource(Rez.Fonts.LabelTiny);

        _hTime  = dc.getFontHeight(_fontTime);
        _hSmall = dc.getFontHeight(_fontSmall);
        _hLabel = dc.getFontHeight(_fontLabel);

        // Top cluster — TMP big in the centre, HRT / BAT either side
        _yTmpLabel  = _height * 12 / 100;
        _yTmpVal    = _height * 225 / 1000;
        _xSideL     = _cx - _width * 21 / 100;
        _xSideR     = _cx + _width * 21 / 100;
        _ySideLabel = _height * 20 / 100;
        _ySideVal   = _height * 27 / 100;

        // Time block — centred, framed by a bracket box
        _yTime  = _cy;
        _timeW  = dc.getTextWidthInPixels("00:00:00", _fontBold);
        var pairW = dc.getTextWidthInPixels("00", _fontBold);
        _xHrs   = _cx - _timeW / 2 + pairW / 2;
        _xSec   = _cx + _timeW / 2 - pairW / 2;

        var frameGap = _height * 35 / 1000;
        _lineW     = (_width / 227 > 2) ? _width / 227 : 2;
        _cornerGap = _lineW * 2;
        _yFrameTop = _yTime - _hTime / 2 - frameGap;
        _yFrameBot = _yTime + _hTime / 2 + frameGap;
        _xFrameL   = _cx - _timeW / 2 - _width * 3 / 100;
        _xFrameR   = _cx + _timeW / 2 + _width * 3 / 100;
        _yUnitLabel = _yFrameTop - _hLabel / 2 - _height * 2 / 100;

        // Day of month sits under the SEC column, breaking the bottom line
        _dayHalfW = dc.getTextWidthInPixels("00", _fontSmall) / 2;
        _dayGap   = _width * 2 / 100;
        _yDay     = _yFrameBot + _lineW + _hSmall / 2 + 1;

        _ySunrise = _height * 765 / 1000;

        System.println("hTime=" + _hTime + " timeW=" + _timeW + " hSmall=" + _hSmall +
                       " frame=" + _xFrameL + ".." + _xFrameR + " x " +
                       _yFrameTop + ".." + _yFrameBot + " screen=" + _width);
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

        // In sleep mode, show only the time block — hide readings and sunrise
        if (!_sleeping) {
            _drawReadings(dc, Activity.getActivityInfo(), System.getSystemStats());
            _drawSunrise(dc);
        }
    }

    // Refresh expensive sensor caches on their respective intervals
    hidden function _refreshCaches(minuteOfDay) {
        var weatherAge = minuteOfDay - _weatherMinute;
        if (weatherAge < 0) { weatherAge = weatherAge + 1440; } // midnight wrap
        if (weatherAge >= WEATHER_INTERVAL || _cachedWeather == null) {
            _cachedWeather = Weather.getCurrentConditions();
            _nextSunrise   = _findNextSunrise(Time.now());
            _weatherMinute = minuteOfDay;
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
        var clipY = _yTime - _hTime / 2 - 2;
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

        // Regular font when active, bold when passive (better MIP readability without backlight)
        var font = _sleeping ? _fontBold : _fontTime;

        // Always show HH:MM:SS format — in passive mode freeze seconds at "00"
        var secStr  = _sleeping ? "00" : clockTime.sec.format("%02d");
        var timeStr = h12.format("%02d") + ":" + clockTime.min.format("%02d") + ":" + secStr;

        dc.setColor(CLR_PRIMARY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, _yTime, font, timeStr,
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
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

        // Side bars — full height, stopping short of the bottom line
        var barH = _yFrameBot - cg - _yFrameTop;
        dc.fillRectangle(_xFrameL, _yFrameTop, lw, barH);
        dc.fillRectangle(_xFrameR - lw, _yFrameTop, lw, barH);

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
        var now = Time.now();
        if (_nextSunrise != null && _nextSunrise.compare(now) <= 0) {
            _nextSunrise = _findNextSunrise(now);
        }

        var countdown = "--:--";
        if (_nextSunrise != null) {
            var mins = _nextSunrise.compare(now) / 60;
            countdown = (mins / 60).format("%02d") + ":" + (mins % 60).format("%02d");
        }

        dc.setColor(CLR_PRIMARY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_cx, _ySunrise, _fontSmall, "SUNRISE IN " + countdown,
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

    // Next sunrise after `now` at the weather observation location (null if unknown)
    function _findNextSunrise(now) {
        if (!(Weather has :getSunrise) || _cachedWeather == null ||
            _cachedWeather.observationLocationPosition == null) {
            return null;
        }
        var loc = _cachedWeather.observationLocationPosition;
        var sunrise = Weather.getSunrise(loc, now);
        if (sunrise != null && sunrise.compare(now) <= 0) {
            sunrise = Weather.getSunrise(loc, now.add(new Time.Duration(Gregorian.SECONDS_PER_DAY)));
        }
        return sunrise;
    }
}
