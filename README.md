# Hail Mary Watch Face — Garmin fēnix 7 Pro

A 7-segment watch face for the fēnix 7 Pro (260×260 MIP display):

```
              TMP
    HRT        73        BAT
    72                   85%
  HRS         MIN          SEC
 |‾‾‾‾‾‾‾‾‾‾‾‾‾ ‾‾‾‾‾‾‾‾‾‾‾‾‾‾|
 |   04 : 38 : 04             |
 |______________________ 27 __|
        SUNRISE IN 10:25
```

- **TMP**: current temperature (°F) from the phone's weather feed
- **HRT**: heart rate
- **BAT**: watch battery %
- **Time**: 12-hour `HH:MM:SS`; the number under SEC is the day of the month
- **SUNRISE IN**: countdown to the next sunrise, calculated on the watch from your last known location

In low-power (wrist down) mode everything stays on screen, but the seconds freeze at `00`. Raise your wrist to make them tick again. The backlight button only lights the screen; it doesn't wake a watch face.

---

## 1. One-time setup (macOS)

### 1.1 Java
The Connect IQ compiler runs on Java. Check with `java -version`. If it's missing:
```bash
brew install openjdk
```

### 1.2 Connect IQ SDK + fēnix 7 Pro device files
1. Download the **Connect IQ SDK Manager** from https://developer.garmin.com/connect-iq/sdk/ and open it.
2. Sign in with your Garmin account.
3. **SDK** tab: download the latest SDK (built and tested with 9.1.0) and click **Use as Default**.
4. **Devices** tab: download **fēnix® 7 Pro** (`fenix7pro`).

The SDK installs to:
```
~/Library/Application Support/Garmin/ConnectIQ/Sdks/connectiq-sdk-mac-<version>/
```

### 1.3 Developer key
Every build is signed with a personal key. Generate one once and keep it somewhere safe (not in this repo):
```bash
openssl genrsa -out ~/developer_key.pem 4096
openssl pkcs8 -topk8 -inform PEM -outform DER -in ~/developer_key.pem -out ~/developer_key.der -nocrypt
```
In VS Code you can instead run **Monkey C: Generate a Developer Key**.

### 1.4 VS Code (optional, but the easiest way to use the simulator)
1. Install VS Code: https://code.visualstudio.com
2. Install the **Monkey C** extension (published by Garmin).
3. Run **Monkey C: Verify Installation** from the command palette (`Cmd+Shift+P`). Point it at your developer key when it asks.

### 1.5 OpenMTP (for copying files to the watch)
macOS can't see the watch's storage in Finder, because the fēnix uses MTP rather than USB mass storage. Install OpenMTP:
```bash
brew install --cask openmtp
```
or download it from https://openmtp.ganeshrvel.com.

---

## 2. Build

### From the command line
Put the SDK's `bin` folder on your PATH (adjust the version to match yours):
```bash
export PATH="$HOME/Library/Application Support/Garmin/ConnectIQ/Sdks/connectiq-sdk-mac-9.1.0-2026-03-09-6a872a80b/bin:$PATH"
```

Then, from the repo root:
```bash
monkeyc -f monkey.jungle -d fenix7pro -o bin/face1.prg -y ~/developer_key.der -r
```
`-r` is a release build: smaller, with no debug info. The output is `bin/face1.prg`.

### From VS Code
`Cmd+Shift+P` → **Monkey C: Build for Device** → pick **fenix7pro** → choose an output folder.

---

## 3. Try it in the simulator

**VS Code:** open any `.mc` file, then **Run → Run Without Debugging** (`Ctrl+F5`) and pick **fenix7pro**.

**Command line:**
```bash
connectiq &                               # start the simulator, leave it running
monkeyc -f monkey.jungle -d fenix7pro -o bin/face1.prg -y ~/developer_key.der
monkeydo bin/face1.prg fenix7pro
```

Useful simulator menu items:
- **Low power mode toggle** (in the menus): preview the wrist-down view.
- **Set Position**: give the simulator a location, so the sunrise countdown has something to work with.
- **Activity Data**: feed heart rate and other sensor values.
- **Watchface Diagnostics**: check the power budget.

---

## 4. Install on the watch

1. **Quit Garmin Express** if it's running, because it takes over the USB connection.
2. Plug the fēnix into the Mac with the Garmin charging cable.
3. Open **OpenMTP**. The watch's storage appears in the right-hand pane.
4. Open the **`GARMIN`** folder, then **`Apps`**:
   ```
   <watch storage>/GARMIN/Apps/
   ```
5. Drag `bin/face1.prg` from the left (Mac) pane into `GARMIN/Apps/`.
6. Close OpenMTP and unplug the watch. The watch installs the face when it disconnects.
7. On the watch, **hold UP (Menu)** from the watch face → **Watch Face** → scroll to the new face → **Apply**.

**Updating:** rebuild, then copy the new `face1.prg` over the old one in `GARMIN/Apps/`.

**Removing:** delete `face1.prg` from `GARMIN/Apps/`, or remove it on the watch from the Watch Face list.

### Settings
A face you install yourself doesn't appear in the Connect IQ phone app. Change the settings on the watch: **hold UP → Watch Face → Customize**. The options are:
- **Accent Color**
- **Background**

---

## 5. Where the data comes from

| Field | Source | Shows `--` when… |
|---|---|---|
| TMP | `Weather.getCurrentConditions()` (synced from the phone through Garmin Connect) | the watch hasn't received weather yet |
| HRT | live heart rate, falling back to the latest heart-rate history sample | the wrist sensor has no reading |
| BAT | `System.getSystemStats().battery` | — |
| SUNRISE IN | calculated on the watch (`source/SunCalc.mc`) from the watch's last known position, the activity GPS fix, or the weather report's location | The line reads `NO LOCATION` until a position is found. Record any GPS activity outdoors, or let the phone sync weather. The location is then saved and reused. |

In polar night or midnight sun, when there's no sunrise in the next few days, the countdown shows `--:--`.

---

## 6. Development notes

### Project layout
```
source/RedLineView.mc       all drawing and layout (no XML layouts)
source/SunCalc.mc           sunrise equation
source/SunCalcTest.mc       unit tests for SunCalc
source/RedLineApp.mc        app entry + on-watch settings menu
resources/fonts/            generated bitmap fonts (.fnt + .png)
tools/make_fonts.py         regenerates the bitmap fonts from tools/fonts/*.ttf
```

### Layout
Positions are computed in `onLayout` from the screen size. Elements are pushed out to the edge of the round display, `_edge` pixels inside it. Layout numbers are printed to the simulator console at startup.

### Fonts
Fonts are pre-rendered bitmaps, generated 1-bit for crisp MIP output. To change a size, edit `FONTS` in `tools/make_fonts.py` and run:
```bash
pip install pillow   # once
python3 tools/make_fonts.py
```

### Unit tests
```bash
monkeyc -f monkey.jungle -d fenix7pro -o /tmp/test.prg -y ~/developer_key.der --unit-test
monkeydo /tmp/test.prg fenix7pro -t
```

### Credits
- [DSEG](https://github.com/keshikan/DSEG) 7/14-segment fonts by keshikan, SIL Open Font License (`tools/fonts/DSEG-LICENSE.txt`)
- [DejaVu Sans](https://dejavu-fonts.github.io) for the small labels, Bitstream Vera license (`tools/fonts/LICENSE_DEJAVU`)
