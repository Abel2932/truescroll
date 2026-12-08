# TrueScroll

A small menu bar app for Macs that stops your game hotbar from scrolling the wrong way, and fixes jumpy scroll wheels on third-party mice.

Cheap mouse wheels often send a stray tick the wrong way, so pages jerk back and forth and
the Minecraft hotbar jumps the wrong direction. macOS also speeds up scrolling unevenly and turns
**Shift + scroll** into sideways scrolling, which runs the Minecraft hotbar backwards while you sneak.
TrueScroll fixes all of this. Trackpads and the Magic Mouse are left alone.

| Setting | What it does |
|---|---|
| **Fix Shift scrolling** | Keeps Shift + wheel scrolling up and down, so the hotbar doesn't reverse while sneaking |
| **Block wrong-way ticks** | Throws away stray ticks in the middle of a scroll. Quick back-and-forth flicks still work |
| More → Ignore wheel while clicking | Ignores the wheel for a moment after a click, when cheap wheels often wobble |
| More → Steady speed | Every notch scrolls the same amount, with no acceleration |
| More → Lines per notch | How far one notch scrolls |
| More → Minecraft: 1 slot per notch | Exactly one hotbar slot per notch while Minecraft is in front |
| More → Reverse wheel direction | Flips the mouse wheel only, not the trackpad |
| More → Open at login | Start TrueScroll when you log in (on by default) |

Everything is on by default except Reverse. Click the mouse icon in the menu bar to change settings.

## Install

Works on macOS 13 Ventura or later, on Apple Silicon and Intel Macs.

### Download

1. Download **[TrueScroll.zip](https://github.com/Abel2932/truescroll/releases/latest/download/TrueScroll.zip)** and open it to unzip.
2. Drag **TrueScroll** into your **Applications** folder, then open it.
3. macOS says it can't verify the app, because it isn't notarized by Apple. Click **Done**, then go to
   **System Settings → Privacy & Security**, scroll down and click **Open Anyway**. You only do this once.

### Or with one Terminal command (no warning)

```sh
curl -fsSL https://raw.githubusercontent.com/Abel2932/truescroll/main/install.sh | sh
```

### Then allow it

Open **System Settings → Privacy & Security → Accessibility** and turn on **TrueScroll**.
It needs this to see and correct scroll wheel events. It only watches the scroll wheel and mouse
buttons, never the keyboard.

It starts working as soon as you do. Updating to a new version asks for the permission again.

## Uninstall

```sh
curl -fsSL https://raw.githubusercontent.com/Abel2932/truescroll/main/uninstall.sh | sh
```

Or: click the menu bar icon → **Quit**, turn TrueScroll off in **System Settings → General → Login Items**,
and drag it from Applications to the Trash.

## Notes

- Minecraft is recognised as any Java app in front, so other Java apps also get 1 slot per notch.
- With Fix Shift scrolling on, Shift + wheel no longer scrolls sideways in other apps either.
  Turn it off if you use that.
- It can't fix a wheel that is physically worn out, but it hides most of the symptoms.
