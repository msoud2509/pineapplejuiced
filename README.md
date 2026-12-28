<div align="center"> 

# 🍍 PineappleJuiced 🍍 

</div>

A lightweight macOS app to check if battery is currently overriding charge limit to calibrate battery measurement.

# App Installation Steps
**Requires:** macOS 15 or later on Apple Silicon (M1 or newer), and an admin account

Without an admin account, the app can't read the macOS logs that confirm a calibration, so it shows "Unsure if calibrating" instead.

1. Go to the [latest release](https://github.com/msoud2509/pineapplejuiced/releases/latest)

2. Download the zipped application by clicking "PineappleJuiced.zip"
![PineappleJuiced.zip under the release assets](docs/images/install-1-download-zip.png)

3. Unzip the file and move the unzipped application to the "Applications" folder and open it

4. MacOS will not allow you to open it, must go to "System Settings" > "Privacy & Security", then click on "Open Anyway" for PineappleJuiced.
![Open Anyway button in Privacy & Security settings](docs/images/install-2-open-anyway.png)

# Developer Usage
```shell
# build and run application locally
swift run

# run tests
swift test
```
