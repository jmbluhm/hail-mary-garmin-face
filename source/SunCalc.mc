using Toybox.Math;

// Sunrise from latitude / longitude using the "sunrise equation"
// (https://en.wikipedia.org/wiki/Sunrise_equation). Accurate to about a minute.
// All times are Unix seconds (UTC); doubles keep the day-count math precise.
module SunCalc {

    const J2000_UNIX = 946728000;              // 2000-01-01 12:00 UTC
    const RAD = 0.017453292519943295d;          // degrees -> radians
    const SIN_OBLIQUITY = 0.39779d;             // sin(23.44°), Earth's axial tilt
    const SIN_HORIZON = -0.01454d;              // sin(-0.833°), refraction + solar disc

    // First sunrise after nowUnix, or null if the sun doesn't rise in the
    // next few days (polar night / midnight sun)
    function nextSunrise(lat, lon, nowUnix) {
        // Solar day whose noon most recently passed at this longitude
        var n = Math.floor((nowUnix - J2000_UNIX) / 86400.0d + lon / 360.0d).toNumber();
        for (var i = 0; i < 3; i++) {
            var rise = sunriseForDay(n + i, lat, lon);
            if (rise != null && rise > nowUnix) {
                return rise;
            }
        }
        return null;
    }

    // Sunrise for solar day n (days since J2000), or null if the sun stays
    // above / below the horizon all day
    function sunriseForDay(n, lat, lon) {
        var jStar  = n - lon / 360.0d;                               // mean solar noon
        var m      = (357.5291d + 0.98560028d * jStar) * RAD;        // solar mean anomaly
        var c      = 1.9148d * Math.sin(m) + 0.02d * Math.sin(2 * m)
                   + 0.0003d * Math.sin(3 * m);                      // equation of center (deg)
        var lambda = m + (c + 282.9372d) * RAD;                      // ecliptic longitude
        var transit = jStar + 0.0053d * Math.sin(m)
                    - 0.0069d * Math.sin(2 * lambda);                // true solar noon

        var sinDec = Math.sin(lambda) * SIN_OBLIQUITY;               // sun declination
        var cosDec = Math.sqrt(1 - sinDec * sinDec);
        var phi    = lat * RAD;
        var cosW   = (SIN_HORIZON - Math.sin(phi) * sinDec) / (Math.cos(phi) * cosDec);
        if (cosW < -1 || cosW > 1) {
            return null;
        }

        // Hour angle (radians) -> fraction of a day before solar noon
        var rise = transit - Math.acos(cosW) / (2 * Math.PI);
        return J2000_UNIX + (rise * 86400).toNumber();
    }
}
