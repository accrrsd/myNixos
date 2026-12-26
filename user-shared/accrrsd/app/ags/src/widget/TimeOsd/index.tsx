import { createState, createComputed, createEffect } from "ags"
import { Astal, Gtk } from "ags/gtk4"
import GLib from "gi://GLib"
import style from "./style.scss"
import {
  gaps,
  hyprRounding,
  eraserRadius,
  createCornerWidget,
  configState,
  getEffectiveOpacity,
  applyStyle
} from "../../settingsParser"
import { timeOsdTriggerState } from "../../events"
import { formatDaysInMonth } from "../../dateUtils"

const REVEALER_DURATION = 200

export default function TimeOsd() {
  applyStyle(style)

  const [shown, setShown] = createState(false)
  const [revealed, setRevealed] = createState(false)
  const [clockText, setClockText] = createState("")
  const [dateText, setDateText] = createState("")

  // Stack the window above Hyprland windows (overlay) or behind them
  // (background) based on the `time_osd.above_windows` setting. Reactive so a
  // config change takes effect (applied on the next map for a mapped window).
  const windowLayer = createComputed(() =>
    configState().time_osd.above_windows
      ? Astal.Layer.OVERLAY
      : Astal.Layer.BACKGROUND
  )

  let durationTimer: number | null = null
  let tickerId: number | null = null

  const updateTime = () => {
    const now = GLib.DateTime.new_now_local()
    setClockText(now.format("%H:%M:%S") || "")
    const date = now.format("%A, %d %B %Y") || ""
    setDateText(`${date} · ${formatDaysInMonth(now)}`)
  }

  const stopTicker = () => {
    if (tickerId !== null) {
      GLib.source_remove(tickerId)
      tickerId = null
    }
  }

  // The window is unmapped in a single step (same as the Launcher/VolumeOsd)
  // instead of waiting for the revealer to collapse.
  const hideOsd = () => {
    setShown(false)
    setRevealed(false)
    stopTicker()
    if (durationTimer !== null) {
      GLib.source_remove(durationTimer)
      durationTimer = null
    }
  }

  const showOsd = () => {
    // Cancel any pending hide so re-triggering while collapsing re-expands
    // smoothly instead of letting a stale timer unmap the window mid-animation.
    if (durationTimer !== null) {
      GLib.source_remove(durationTimer)
      durationTimer = null
    }
    stopTicker()

    updateTime()
    // Keep the clock ticking once per second while the OSD is visible.
    tickerId = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, 1, () => {
      updateTime()
      return GLib.SOURCE_CONTINUE
    })

    setShown(true)
    // Map the window first, then start the reveal on the next idle tick so the
    // slide-down animation doesn't compete with the window being mapped (jank).
    GLib.idle_add(GLib.PRIORITY_DEFAULT, () => {
      setRevealed(true)
      return GLib.SOURCE_REMOVE
    })

    const timeout = configState.peek().time_osd.auto_hide_timeout
    if (timeout > 0) {
      durationTimer = GLib.timeout_add(GLib.PRIORITY_DEFAULT, timeout, () => {
        durationTimer = null
        hideOsd()
        return GLib.SOURCE_REMOVE
      })
    }
  }

  createEffect(() => {
    const trigger = timeOsdTriggerState()
    if (trigger === 0) return

    const timeout = configState.peek().time_osd.auto_hide_timeout
    // With auto-hide disabled the OSD stays on screen, so re-triggering
    // toggles it off; with a timeout configured, re-triggering just re-shows
    // it and resets the hide timer.
    if (timeout <= 0 && shown.peek()) {
      hideOsd()
    } else {
      showOsd()
    }
  })

  // Concave corner widgets that flare the card outward into the screen edge,
  // mirroring the VolumeOsd container (flipped for a top-anchored window).
  const leftFillet = createCornerWidget(
    eraserRadius,
    eraserRadius,
    0,
    eraserRadius,
    eraserRadius,
    "time-osd-fillet-left",
    Gtk.Align.START,
    () => getEffectiveOpacity()
  )

  const rightFillet = createCornerWidget(
    eraserRadius,
    eraserRadius,
    eraserRadius,
    eraserRadius,
    eraserRadius,
    "time-osd-fillet-right",
    Gtk.Align.START,
    () => getEffectiveOpacity()
  )

  return (
    <window
      visible={shown}
      name="time-osd"
      class="time-osd-window"
      namespace="time-osd"
      anchor={Astal.WindowAnchor.TOP}
      exclusivity={Astal.Exclusivity.IGNORE}
      layer={windowLayer}
    >
      <Gtk.Revealer
        revealChild={revealed}
        transitionType={Gtk.RevealerTransitionType.SLIDE_DOWN}
        transitionDuration={REVEALER_DURATION}
      >
        <box
          orientation={Gtk.Orientation.HORIZONTAL}
          marginTop={gaps.top}
          valign={Gtk.Align.START}
          class="time-osd-window-box"
        >
          {leftFillet}
          <box
            orientation={Gtk.Orientation.HORIZONTAL}
            spacing={12}
            name="time-osd-content"
            class="time-osd-card"
            css={createComputed(() => `.time-osd-card {
  background: alpha(@window_bg_color, ${getEffectiveOpacity()});
  border-top-left-radius: 0px;
  border-top-right-radius: 0px;
  border-bottom-left-radius: ${hyprRounding}px;
  border-bottom-right-radius: ${hyprRounding}px;
}`)}
          >
            <image
              iconName="preferences-system-time-symbolic"
              pixelSize={22}
              class="time-osd-icon"
              valign={Gtk.Align.CENTER}
            />
            <label label={clockText} class="time-osd-time" valign={Gtk.Align.CENTER} />
            <label label={dateText} class="time-osd-date" valign={Gtk.Align.CENTER} />
          </box>
          {rightFillet}
        </box>
      </Gtk.Revealer>
    </window>
  )
}