<div align="center"> 

# 🍍 PineappleJuiced 🍍 

</div>

A lightweight macOS app that continously monitors whether the battery is overriding its charge limit to calibrate battery measurement, and notifies you when a calibration starts and ends.

For more information on how to track macOS battery calibration, see [macOS Battery Calibration](docs/macOSBatteryCalibration.md).

# App Installation Steps
**Requires:** macOS 26 or later on Apple Silicon (M1 or newer), and an admin account

Without an admin account, the app can't read the macOS logs that confirm a calibration, so it shows "Unsure if calibrating" instead.

1. Go to the [latest release](https://github.com/msoud2509/pineapplejuiced/releases/latest)

2. Download the zipped application by clicking "PineappleJuiced.zip"
![PineappleJuiced.zip under the release assets](docs/images/install-1-download-zip.png)

3. Unzip the file and move the unzipped application to the "Applications" folder and open it

4. MacOS will not allow you to open it, must go to "System Settings" > "Privacy & Security", then click on "Open Anyway" for PineappleJuiced.
![Open Anyway button in Privacy & Security settings](docs/images/install-2-open-anyway.png)

5. Allow notifications when asked, to be notified when a calibration starts and ends

# Developer Usage
```shell
# build and open the packaged app: .build/PineappleJuiced.app
scripts/package.sh && open .build/PineappleJuiced.app

# fake a calibration to test notifications: "calibrating" on launch, "ended" 5 seconds later
# requires notifications to be allowed for the debug app, otherwise the calibration never ends
# quit it afterwards, since it doesn't check for real calibrations
scripts/package.sh --debug && open -n .build/PineappleJuiced-Debug.app --args --fake-calibration

# run tests
swift test
```
