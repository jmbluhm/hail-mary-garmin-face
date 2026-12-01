using Toybox.Test;

// Run: monkeyc --unit-test ... then monkeydo <prg> fenix7pro -t
// Expected values are published sunrise times (UTC); allow ±2 minutes.

(:test)
function sunriseNewYorkSolstice(logger) {
    // 2026-06-21, published 09:25 UTC (5:25 EDT)
    return _sunriseNear(40.7128, -74.0060, 1782014400, 1782033900, logger);
}

(:test)
function sunriseLondonWinter(logger) {
    // 2026-12-21, published 08:04 UTC
    return _sunriseNear(51.5074, -0.1278, 1797811200, 1797840240, logger);
}

(:test)
function sunriseSydneySouthernHemisphere(logger) {
    // 2026-01-01 local, published 18:47 UTC on 2025-12-31 (5:47 AEDT)
    return _sunriseNear(-33.8688, 151.2093, 1767189600, 1767206820, logger);
}

(:test)
function sunriseRollsToTomorrowAfterSunrise(logger) {
    // NYC at 12:00 UTC on 2026-06-21 -> 2026-06-22 ~09:25 UTC
    return _sunriseNear(40.7128, -74.0060, 1782043200, 1782120300, logger);
}

(:test)
function sunrisePolarNightIsNull(logger) {
    // Tromsø, 2026-12-21 — sun never rises
    return SunCalc.nextSunrise(69.65, 18.96, 1797811200) == null;
}

function _sunriseNear(lat, lon, nowUnix, expectedUnix, logger) {
    var rise = SunCalc.nextSunrise(lat, lon, nowUnix);
    if (rise == null) {
        logger.error("no sunrise");
        return false;
    }
    logger.debug("got " + rise + " expected " + expectedUnix + " diff " + (rise - expectedUnix) + "s");
    return (rise - expectedUnix).abs() <= 120;
}
