<div align="center">

# ⚡ macOS Battery Calibration ⚡

</div>

When using optimized charging and/or charge limit on macOS, your operating will [occasionally override the charge limit to calibrate the battery](https://support.apple.com/en-us/102338#:~:text=Whether%20using%20Optimized%20Battery%20Charging,state%2Dof%2Dcharge%20estimates.). While this behavior is expected, macOS provides almost no documentation on how to tell when a calibration is happening.

## Step #1: Notification Flag
When the charge limit is bypassed, macOS sets a notification flag that can be read with the following command:
```shell
# Is the charge limit overridden? 1 = yes, 0 = no
notifyutil -g com.apple.system.powersources.chargingtofulloverride
```

This is the most immediate method this app uses to determine if a calibration is happening, as the app can listen in the background for changes in this flag, and will be notified immediately by the operating system when the flag flips.

## Step #2: Log Analysis
While the notification flag is the most immediate method, the flag alone is not enough to determine if a macOS-induced calibration is occuring. The flag can flip for other reasons, such as optimized charging, or if the user manually overrides the charge limit. The app must also check the macOS logs to confirm that a calibration is happening. The following command can be used to check the logs for calibration events: (**NOTE:** this is for macOS 27)
```shell
/usr/bin/log show --last 7d --info --debug --style compact --predicate 'process == "powerd" AND subsystem == "com.apple.powerd" AND ((category == "batterygauging" AND composedMessage BEGINSWITH "Charge To Full System Level Request:1") OR (category == "charging" AND composedMessage BEGINSWITH "chargeControl charge to full requested:"))'
```

This checks for batterygauging and charge limit override in the past 7 days. Look for the below messages in the output:
```shell
[com.apple.powerd:batterygauging] Charge To Full System Level Request:1 # calibration requested by macOS
[com.apple.powerd:charging] chargeControl charge to full requested:1 # charge limit override requested
```
1 means a request is active, and 0 means there is no active request to override the charge limit.
