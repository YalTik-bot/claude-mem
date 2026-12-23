# Checklist for the physical Samsung UE55KU6000

Status: **not run yet.** Automated tests use a mock and prove nothing about this TV.

TV software version: ________  iPhone / iOS: ________  Date: ________

## First connection
- [ ] iPhone asks for Local Network access after "Find my TV"
- [ ] The TV is found by itself. Seconds: ____
- [ ] It is also found by typing its IP address
- [ ] Denying Local Network access leads to a clear message
- [ ] Diagnostics: port 8002 available? ____ token pairing? ____ power reporting? ____ wake address? ____
- [ ] If 8002 is missing: the app asks before using the unencrypted port
- [ ] The TV shows its permission question; the app waits and does not say "Connected"
- [ ] Deny: the app explains it. Trying again works after allowing
- [ ] Allow: the app connects
- [ ] Restarting the app connects without a new question

## Keys (watch the TV, not the app)
- [ ] Up  - [ ] Down  - [ ] Left  - [ ] Right  - [ ] OK
- [ ] Back  - [ ] Home  - [ ] Menu
- [ ] Volume up  - [ ] Volume down  - [ ] Mute
- [ ] Channel up  - [ ] Channel down  - [ ] 0–9 tune to a channel
- [ ] Play  - [ ] Pause  - [ ] Stop  - [ ] Rewind  - [ ] Fast forward
- [ ] Holding volume keeps changing it and stops on release
- [ ] Holding an arrow keeps moving and stops on release
- [ ] Ten quick taps on volume give ten steps, or fewer without lag

## Source
- [ ] Source list opens and can be used with the arrows
- [ ] Next HDMI works? ____  TV tuner works? ____

## Text, apps, touchpad
- [ ] "The TV is ready for text" appears in the web browser's address bar
- [ ] Text with accents arrives; deleting works; Send confirms
- [ ] YouTube search accepts text? ____  Netflix? ____
- [ ] Apps shows the TV's own apps, with icons? ____
- [ ] Netflix, YouTube and Prime Video open; a check mark appears
- [ ] Swipes, tap and hold-for-Back work on the touchpad
- [ ] Pointer mode appears in the TV's web browser and works

## Power
- [ ] Power turns the TV off; the app says so only afterwards. Seconds: ____
- [ ] Turn on right after turning off
- [ ] Turn on after 10 minutes, and after a night
- [ ] Turn on with network standby disabled gives an honest message

## Staying connected
- [ ] Switching to another app and back reconnects within a few seconds
- [ ] iPhone Wi-Fi off and on reconnects
- [ ] Unplugging the TV is noticed; plugging it back in and tapping "Try again" works
- [ ] A new IP address for the TV: Find another TV recognises it as the same one
