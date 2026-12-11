# Cardiac Coherence for Omarchy

A cardiac coherence (resonance breathing) plugin for the Omarchy shell.

- **Breathing guide.** A fullscreen session in your theme colours. A ball sits at the horizontal centre of the screen and rides a sine wave that scrolls past it. You breathe in while the ball rises and out while it falls. A countdown shows the seconds left in each half-breath.
- **Reminders.** A notification every 2 hours by default, with **Start** and **In 15 min** buttons. A reminder is sent only when notifications are not silenced: under do-not-disturb it is skipped, not queued.
- **Screen stays awake.** The screensaver would otherwise start in the middle of a session. If Omarchy's *stay awake* is off, the plugin turns it on for the session and off again at the end. If you already had it on, the plugin leaves it alone.

![Session](preview.png)

## Install

```bash
omarchy plugin add https://github.com/percil/omarchy-coherence.git --enable
```

After `omarchy plugin update`, run `omarchy restart shell`: the plugin's service stays loaded through plugin reloads, so new commands (such as `coherence toggle`) only appear after a restart.

The bar widget goes to the right section. Move it like any other widget:

```bash
omarchy bar move io.github.percil.coherence --section right
```

## Use

- **Left click** on the bar icon opens the panel: next reminder, sessions done today, session length, rhythm and reminder settings.
- **Middle click** starts a session right away.
- **Esc** or **Q** stops a session early.

### Keyboard

The panel works from the keyboard alone, like Omarchy's own panels:

| Key | Action |
|---|---|
| **↑ ↓** or **k j** | Move between rows (the first press shows the cursor) |
| **← →** or **h l** | Change the setting under the cursor, by its step (1 min, 0.5 breath/min, 15 min, 1 h) |
| **Enter** or **Space** | Start or stop a session, flip *Remind me*, or type a value into a number field (**Enter** or **Esc** to finish; after clicking into a field, the first **Esc** leaves the field and the second closes the panel) |
| **S** | Start or stop a session from any row |
| **Tab** | Move to the next panel in the bar section |
| **Esc** | Close the panel |

Opening the panel and pressing **Enter** starts a session.

### Shortcut

A plugin can't add key bindings itself, so add one to `~/.config/hypr/bindings.lua`. This one starts a session with your settings, and the same keys stop it:

```lua
o.bind("SUPER + ALT + C", "Cardiac coherence", { ipc = "coherence.toggle" })
```

To open the panel from the keyboard instead:

```lua
o.bind("SUPER + ALT + SHIFT + C", "Cardiac coherence panel", { panel = "io.github.percil.coherence" })
```

Sessions always end on a whole breath, the one closest to the length you chose.

### Settings

| Setting | Default | Range |
|---|---|---|
| Session length | 5 min | 1–30 min |
| Rhythm | 6 breaths/min (5 s in, 5 s out) | 4.5–7, in half-breath steps |
| Reminders | on | on/off |
| Reminder interval | 120 min | 15–480 min |
| Active hours | all day (0–24) | any window, may wrap past midnight |

The interval restarts after every session, so a session at 10:40 moves the next reminder to 12:40. A reminder that fell due while the machine was asleep is not sent late; the schedule restarts from the moment the machine wakes.

### Command line

```bash
omarchy-shell coherence start 0      # session with the configured length
omarchy-shell coherence start 10     # 10-minute session
omarchy-shell coherence stop
omarchy-shell coherence toggle       # start with the configured length, or stop
omarchy-shell coherence snooze 30    # next reminder in 30 minutes
omarchy-shell coherence remindNow    # send a reminder now (still respects do-not-disturb)
omarchy-shell coherence status       # JSON
```

## Why 6 breaths per minute, 5 s in and 5 s out

Slow breathing near 0.1 Hz brings breathing and heart rate rhythms into step and raises heart rate variability (HRV). HRV biofeedback calls the best rate for a given person their *resonance frequency*.

- Lehrer & Gevirtz (2014): "maximum effects usually are achieved when breathing at a rate of approximately 0.1 Hz (six breaths per minute)", with an average closer to 5.5 breaths per minute in their own data. [Frontiers in Psychology](https://www.frontiersin.org/articles/10.3389/fpsyg.2014.00756/full)
- Meehan & Shaffer (2024) put the adult resonance range at 4.5 to 6.5 breaths per minute. At 6 breaths per minute, a 1:2 inhale/exhale ratio gave the same HRV as 1:1, in two studies. [Applied Psychophysiology and Biofeedback](https://doi.org/10.1007/s10484-024-09637-2)
- Lin et al. (2014) compared 6 and 5.5 breaths per minute with 5:5 and 4:6 ratios. 5.5 breaths per minute with equal inhale and exhale gave the highest HRV, and all four patterns felt more relaxing than normal breathing. [PubMed 24380741](https://pubmed.ncbi.nlm.nih.gov/24380741/)
- Van Diest et al. (2014): a longer exhale made people feel more relaxed than a longer inhale. [Applied Psychophysiology and Biofeedback](https://doi.org/10.1007/s10484-014-9253-x)

So the default is 6 breaths per minute with equal halves, which keeps the wave symmetric. If you want the rate with the strongest single result, set the rhythm to 5.5. The range is 4.5 to 7 so you can find your own resonance rate. This plugin is a breathing pacer, not a medical device.

The full notes on rhythm, inhale/exhale ratio, session length and practical tips, with quotes from each source, are in [docs/cardiac-coherence.md](docs/cardiac-coherence.md).

## Files and dependencies

- Settings and schedule: `~/.local/state/omarchy/coherence.json`
- No dependencies beyond Omarchy itself. The plugin uses `omarchy-shell` (do-not-disturb and idle state) and `omarchy-notification-send`, both shipped with Omarchy.
- No root access is needed, and the plugin never edits your configuration files.

## Remove

```bash
omarchy plugin remove io.github.percil.coherence
rm -f ~/.local/state/omarchy/coherence.json
```

If you remove the plugin during a session, *stay awake* may stay on. Turn it off from the bar or with `omarchy-shell idle enable`.

## Development

The scheduling and wave logic live in `Model.js`, which has no QML in it, so plain Node can test it:

```bash
node tests/Model.test.js
```

## License

MIT, see [LICENSE](LICENSE).
