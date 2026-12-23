# Dynamic Island for KDE Plasma

A notch at the top of your screen for KDE Plasma 6 on Wayland. It shows what's playing, replaces Plasma's volume and notification popups, and opens into a small panel with a calendar, weather, a timer and a few tools.

A 16-second demo, recorded on my laptop with demo data:


https://github.com/user-attachments/assets/41d47ead-64d6-4dfa-99cd-7c2cd56dae01


I wanted something like the Dynamic Island on macOS for my Arch setup, inspired by Notchy. I built it with Claude as a coding assistant: Claude wrote most of the code, and I decided what it should do and tried it out on my laptop (CachyOS, Plasma 6, Wayland) as it grew.

## Install

### Requirements

- KDE Plasma 6 on Wayland. It uses KWin and Plasma services, so it won't work on X11 or other desktops. For Plasma 5 on X11, see the [`port/plasma5-x11`](https://github.com/Alnyz/dynamic-island/tree/port/plasma5-x11) branch, maintained by [@viktorg1](https://github.com/viktorg1).
- It uses Plasma's private music and volume modules. A Plasma update can change those and break the music or mixer parts.
- Browser downloads only show if Plasma's browser integration add-on is installed in the browser.

Packages on Arch:

```sh
sudo pacman -S --needed cmake ninja qt6-base qt6-declarative qt6-shadertools \
    layer-shell-qt kirigami kcalendarcore kguiaddons kconfig kidletime kglobalaccel kwindowsystem \
    plasma-workspace plasma-pa wireplumber networkmanager bluez-utils spectacle
```

### Build and run

```sh
cmake -S . -B build -G Ninja -DCMAKE_INSTALL_PREFIX="$HOME/.local"
cmake --build build
./build/dynamic-island
```

To install it and add it to the app menu:

```sh
cmake --install build
```

This puts the island in `~/.local/bin/dynamic-island`, and next to it `dyctl`, a small script that starts and stops it:

```sh
dyctl on        # start it in the background (also: start; the default)
dyctl off       # stop it (also: stop)
dyctl restart   # after installing a new build
dyctl status
dyctl run       # run it in this terminal, e.g. with --trace
dyctl log       # follow its log (~/.local/state/dynamic-island/dynamic-island.log)
```

To start it at login, turn on Settings → General → Start at login.

Run the tests with:

```sh
cd build && ctest
```

## Using it

| Do this | What happens |
|---|---|
| Click the pill, or press Meta+Ctrl+N or Meta+Shift+N | Opens the panel. Using another window folds it back, except on the Shelf tab |
| Press the shortcut again, or Esc | Folds the panel back into the pill. For Esc, click the panel first if you were in another window |
| Move the pointer to the bottom edge of the open panel, and click the bar that appears | Folds the panel back into the pill |
| Move the pointer to the panel's bottom right corner and click the small latch that comes up outside it, or press P | The latch snaps into the rounded corner: the panel stays open while you use other windows, until you click it again |
| Drag files onto the pill, or to the top edge while it's folded away | Opens the shelf to drop them in; dragged off again, it closes |
| Press Meta+N | Shows the pill for a few seconds (Settings → Behaviour → Show for a moment), even if it is folded away; press it again to fold it away now |
| Point at the pill | Shows the song title and a seek bar you can drag |
| Scroll on the pill | Changes the volume, or the minutes left while the timer shows |
| Middle-click the pill | Plays or pauses |
| Swipe on the touchpad | Switches between music and the timer |
| Right-click the pill | Quick menu: pause notifications for an hour, start a 5, 10 or 25 minute timer, hide the island for an hour, open Settings |
| Press Meta+Ctrl+V | Opens clipboard history with the search box ready |

When you open the panel with Meta+Ctrl+N or a click, the keyboard works too:

| Key | What it does |
| --- | --- |
| ← → | Move along the tabs, which open as you go, from Home to the colour picker |
| Tab | Go to the buttons on the right (power, quick buttons, settings), one button at a time, then back to the open tab; Shift+Tab goes the other way |
| ↓ | Go into the open tab, or the list opened from a button. In Notes it starts typing; Esc stops |
| ↑ ↓ ← → in a tab | Move to the nearest button; ↑ from the first one goes back to the top. On a volume slider ← → change it |
| Enter, Shift+Enter | Click, right-click what the ring is on, or what the mouse points at if you moved it last (the power and quick buttons have right-click lists). On a text box Enter starts typing, ↑ or ↓ leaves it |
| Enter twice on a clipboard item | Shows it, then copies it; the row takes the accent colour |
| 1 to 9 | Switch tabs |
| Ctrl+← Ctrl+→ | Move the tab or quick button under the ring one place |
| Space | Play or pause |
| Shift+← Shift+→ | Seek 5 seconds |
| Esc | Close the open list, then the panel |

You can change the shortcuts in System Settings → Shortcuts → Dynamic Island. To use Meta+V for clipboard history, first take Meta+V off Plasma's own clipboard popup there.

### When it shows

Settings → Behaviour → Visibility has the same choices as Plasma's panels:

- **Always visible:** windows leave room for it at the top.
- **Auto hide:** it's folded away until the pointer reaches the top edge or you press Meta+N. Alerts still come out.
- **Dodge windows:** it folds away only while a window is under it.
- **Windows go below:** it stays in front of windows.

An app in full screen folds it away in all four.

With more than one screen, Settings → Behaviour → Show on puts it on the primary screen or on all of them. On all of them alerts show everywhere, and the panel is open on one screen at a time: the shortcuts open it on the one you're working on, and move it there when it's open on another.

## What it does

### The pill

- **Music:** cover art and a small level meter that moves with the sound. When a song has timed lyrics, the line being sung replaces the title and the notch grows to fit it. It only scrolls when the line is wider than the screen.
- **Headphones:** when headphones or Bluetooth audio disconnect, music pauses instead of carrying on out of the speakers. Turn it off in Settings → Behaviour.
- **Timer:** the countdown. When music plays too, the pill takes turns between them.
- **Downloads and copies:** while a download, copy or extraction runs, the pill shows the file name (or "3 jobs"), the total percent and a thin line filling along the bottom. Point at it to see each job and its time left. On the music and timer turns, a small blue chip shows jobs are still running.
- **When nothing is going on:** either a glance or an animation. A glance shows the next thing worth knowing: an event starting soon, low battery on the laptop or a wireless device, your next To-Do task (with a circle to tick it off), the time, the weather, or how many system updates are waiting. The updates count is off by default; click it to see the packages and update them in a terminal. The animations are aurora, wave, fireflies, a pixel cat, or your own GIF or WebP.
- **Battery:** point at the battery ring to see the charge, whether it's charging, and the time until full or empty.
- **Missed notifications:** an amber bell counts the ones you haven't looked at yet. Click it to open them.

### Alerts

Short alerts pop up in the pill for:

- Volume, brightness, and Caps Lock or Num Lock. These replace Plasma's on-screen box.
- Notifications. These replace Plasma's popups. Click one to open its app, or use the app's own buttons (Mark as read, Accept, ...) right on the alert. Typed replies still go through Plasma's popup, because only Plasma can deliver them to the app.
- Downloads and copies finishing or failing. Click a finished one to open its folder.
- The battery of a connected device getting low: at 10% and at 5%, or the percentages you set in Settings → Alerts (`lowLevels` under `[devices]`). Each is told once until the device is charged, and each AirPod counts by itself.
- An app starting to use the microphone or camera, a Bluetooth device connecting, and the charger being plugged in or out.
- The internet going down while Wi-Fi is on, and coming back. Once a minute the island loads Arch's small NetworkManager test page (ping.archlinux.org) to tell.
- A calendar event 5 minutes before it starts. Click it to join when the event has a Meet, Zoom or Teams link.
- An earthquake felt near you, in Indonesia only. Every 2 minutes the island downloads BMKG's public list of felt earthquakes and works out the distance on your computer, so BMKG never learns where you are. Click it for BMKG's page.
- A VPN connecting or dropping, Tailscale and WireGuard included.
- Memory reaching 90% used, and the processor staying at 95°C or more for a minute. Each warns once, then again only after it has come back down.
- A drive getting past 90% full, once until it drops back under 85%. Click it to open Filelight (or the file manager) on your home folder.

Every notification is saved, even ones that never popped up (because of do not disturb, a locked screen, or the panel being open).

Over a full-screen game or film, alerts still show for a moment. Notifications only show there if their app is on your urgent list or the notification is marked critical, unless you turn on "All notifications". You can turn each kind off under Settings → Alerts → Over full-screen apps.

### Panel tabs

- **Home:** music, the month calendar, weather for the next few hours, upcoming events and the timer. Click a day in the calendar to see its events; public holidays are orange and festivals have an orange dot. Click the weather for the full forecast on weather.com. Events with a Meet, Zoom or Teams link get a Join button.
- **Music:** the cover's colours over the whole panel below the tabs, seeking, shuffle, repeat and player volume. With more than one player open, pick which one the island follows. The volume is the app's own, the same one as on the Sound mixer; a browser's can only be changed while it plays. When the song has lyrics they scroll along in a dark box beside the player, the line being sung in white. Click a line, or pick one with the arrow keys and press Enter, to jump the song there; scrolling by hand holds the page for a few seconds. The lyrics button turns the box on and off, and so does Settings → Behaviour. The level bars, seek bars and a thin edge on the pill can take the cover's main colour (Settings → Look).
- **Timer:** drag the minute tape or pick a preset, or start a Pomodoro (25 minutes of focus, 5 minute breaks, a long break every fourth). The pill's countdown is red while you focus and green on a break.
- **Sound mixer:** output and input devices, and volume for each app.
- **Notifications:** the saved ones from the last 7 days, grouped by app, with new ones marked. Click one to open its app. In Settings you choose how long they're kept and which kinds and apps are saved.
- **To-Do:** add tasks, tick them off and clear the done ones.
- **System:** how busy the processor is and how hot (a one minute graph), memory, graphics, drive space, battery, network speed, and the three apps using the most. Stop closes an app the normal way, after asking. It reads nothing while the tab is closed.
- **Tools, each with its own tab:** clipboard history, notes, a shelf for dragged files (with the icons your file manager shows), quick links to sites and folders, and a colour picker.

Deleting a note, clipboard item or task shows Undo for a few seconds.

Turn off the tabs you don't use in Settings → Panel. They leave the row and the keyboard skips them, but they keep their content, and a file dropped on the island or the clipboard shortcut still opens theirs. With Home off, the panel opens on your first tab.

### Rearranging

Hold down a tab or a quick button, or right-click the settings button, to rearrange the open panel. Then drag tabs and quick buttons along their row, and the cards on Home up, down or into another column; a column left empty gives its room to the others. Every drop is saved. Reset goes back to the default order; Done or Esc ends it.

### Devices

The Devices tab shows the battery of every wireless device that's connected. One gets the whole tab, more share it, and the names on top pick one to see alone.

- **AirPods:** one picture of both sides and the case. Two arcs in the accent color mark the ones in your ear; the ones you put back slide into the case. The battery of each is below it. When the case doesn't tell its battery, its last known level shows, paler. The single number on the quick button is the emptier of the earbuds in use.
- **Mouse or keyboard on a Logi Bolt receiver:** this needs permission to read the receiver. Run `dyctl logitech` once; it asks for your password to add a udev rule for that receiver only.
- **Other Bluetooth devices:** if they share their battery with Bluetooth.

With one device showing (pick its name, or click its card), its settings are beside it. Only the ones the device says it has are there:

- **AirPods:** noise control, adaptive strength, conversation awareness, personalized volume, noise cancelling with one AirPod, pausing when you fall asleep, tone volume, press speed, and press and hold time. The AirPods keep these.
- **Logitech mice:** pointer speed. A mouse forgets it when it's switched off, so the island keeps it (`mice` under `[devices]`) and puts it back when the mouse comes on.

To stop the island from asking AirPods and the receiver, turn it off in Settings → Alerts (`read` under `[devices]`).

### Quick buttons

The panel has buttons for battery, the battery of a connected device, volume, Wi-Fi, Bluetooth (with a badge for a connected device's battery), do not disturb, keeping the screen awake, screenshot and lock. They use `wpctl`, `nmcli`, `bluetoothctl`, `spectacle` and `loginctl`.

Do not disturb keeps notification, finished-job and calendar pop-ups away until you turn it off. Notifications are still saved in the Notifications tab, and Plasma's own pop-ups go quiet too. Notifications only reach the island while Plasma's notification service runs, which needs a system tray or the Notifications widget in a panel or on the desktop.

Click Wi-Fi or Bluetooth to turn it on or off. Right-click one of these for a list:

- **Wi-Fi:** the networks in range. Click a saved or open one to connect; a new secured one asks for its password in the list. Work or school networks (802.1X) and WEP open Wi-Fi settings instead.
- **Device battery:** the connected devices; the one you pick is what the button shows. A click opens the Devices tab.
- **Bluetooth:** your paired devices. Click one to connect it, or a connected one to disconnect it. Pair new devices in Bluetooth settings, linked from the list.

### Look

- A notch joined to the top edge, or a floating pill. Switching between them animates.
- Dark or light colours, Plasma's colour scheme, or any colour you pick. Text turns dark or light to stay readable.
- An opacity slider makes it see-through, with KWin's blur behind it if you want. The blur strength slider changes KWin's own setting, so it affects every blurred window.

## Settings

Open Settings with the gear button in the panel. It covers style and accent colour, sizes, a 12-hour clock, behaviour, which alerts to show, the idle pill, calendars, weather, the panel's tabs and quick buttons, and quick links.

### Calendar

- Public holidays and festivals come from Google's public holiday calendar for your country. That's the country your weather location is in, or else the one from your system language (en_IN gives India, for example). Pick another country, or turn festivals or holidays off, in Settings → Calendar.
- For your own events, paste your calendar's secret iCal address. In Google Calendar it's under Settings → your calendar → Integrate calendar → Secret address in iCal format. The address is kept in the settings file and never shown or logged.

### Weather

Weather comes from [Open-Meteo](https://open-meteo.com). The place is found in this order:

1. A city you set in Settings, if you set one.
2. The system's location service, [GeoClue](https://gitlab.freedesktop.org/geoclue/geoclue). It may send the Wi-Fi networks around you to its location provider ([BeaconDB](https://beacondb.net) unless your system is set up differently). The island rounds the answer to about 1 km before sending it to Open-Meteo for the forecast and to BigDataCloud for the place's name. Answers off by more than 5 km are not used. Turn this off in Settings → Weather.
3. Your IP address, through geojs.io. This can be a town or more off. If it gives no city name, the place is named from its coordinates through BigDataCloud.

GeoClue needs the `geoclue` and `qt6-positioning` packages (on Ubuntu `geoclue-2.0` and `qml6-module-qtpositioning`); without them the IP address is used. The system may ask whether the island can see your location. To allow it for good, put this in `/etc/geoclue/conf.d/dynamic-island.conf`:

```ini
[dynamic-island]
allowed=true
system=false
users=
```

### Lyrics and missing covers

- Lyrics come from [BetterLyrics](https://lyrics-api.boidu.dev) and [lrc.red](https://lrc.red), which time each word. If none of them has the song, [LRCLIB](https://lrclib.net) is asked. They're only asked while lyrics are on screen, and they get the artist, title, album and length. Turn lyrics, any one source, the box on the Music tab, or the pill's lyric line off in Settings → Behaviour.
- Browsers often leave out the cover of a song you skip to. When one is missing, the island looks the song up on the iTunes Search API, sending only the artist and title. Turn this off in Settings → Behaviour.

## Where things are stored

- Settings: `~/.config/dynamic-island.conf` (only you can read it, since it can hold calendar addresses)
  - The order you drag things into is kept in its `[layout]` section and used again at every start. You can also write it yourself: stop the island (`dyctl off`), edit, then start it (`dyctl on`). Keys you leave out go to their usual place, and an empty value means the default order:

    ```ini
    [layout]
    tabs=home, music, timer, mixer, notifications, divider, todo, devices, system, clipboard, notes, shelf, links, color
    # tabs to leave out
    hiddenTabs=shelf, color
    buttons=battery, device, volume, wifi, bluetooth, dnd, awake, screenshot, lock
    # Home's three columns, with | between them; every card once
    home=music, calendar, |, weather, upnext, |, clock, notifications
    ```
- Clipboard history: `~/.local/share/dynamic-island/clipboard`
- Notes: `~/.local/share/dynamic-island/notes`, one text file per note
- To-Do list: `~/.local/share/dynamic-island/todo.json`
- Saved notifications: `~/.local/share/dynamic-island/notifications.json` (only you can read it, since it holds message text)

## License

MIT, see [LICENSE](LICENSE).
