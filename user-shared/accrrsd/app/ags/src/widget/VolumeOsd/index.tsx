import { createBinding, createComputed, createState, createEffect } from "ags"
import { Astal, Gtk } from "ags/gtk4"
import GLib from "gi://GLib"
import Wp from "gi://AstalWp"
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

const OSD_DURATION = 1600
const REVEALER_DURATION = 200
const TRACK_WIDTH = 240

export default function VolumeOsd() {
  applyStyle(style)

  const wp = Wp.get_default()

  // `default_speaker` is a stable placeholder endpoint created with the Wp
  // singleton (`audio.default_speaker` proxies to the same object): when the
  // default device changes, the same object is re-targeted to the new node
  // and emits notify::volume/notify::mute, so no re-binding is needed.
  const endpoint = createBinding(wp, "default_speaker")()
  const volume = createBinding(endpoint, "volume")
  const mute = createBinding(endpoint, "mute")

  // AstalWp reports the volume as a linear value (0..1), the same scale that
  // pavucontrol/wpctl use, so the percentage is simply volume * 100. (Verified
  // against pavucontrol: 20% -> 20%, 97% -> 97%.)
  const percentText = createComputed(() => `${Math.round(volume() * 100)}%`)

  const iconName = createComputed(() => {
    if (mute() || volume() <= 0) return "audio-volume-muted-symbolic"
    const v = volume()
    if (v < 0.34) return "audio-volume-low-symbolic"
    if (v < 0.67) return "audio-volume-medium-symbolic"
    return "audio-volume-high-symbolic"
  })

  const fillCss = createComputed(
    () => `.volume-fill { min-width: ${Math.min(TRACK_WIDTH, Math.round(volume() * TRACK_WIDTH))}px; }`
  )

  const [shown, setShown] = createState(false)
  const [revealed, setRevealed] = createState(false)

  let durationTimer: number | null = null
  let ready = false

  // The library initializes asynchronously; ignore volume/mute changes until
  // the initial wireplumber data has been loaded (otherwise the OSD would
  // flash on login when volume syncs from 0 to the real value).
  wp.connect("ready", () => {
    ready = true
  })

  // The window is unmapped in a single step (same as the Launcher) instead of
  // waiting for the revealer to collapse: keeping the window mapped after the
  // card is gone leaves an empty background on screen for a moment.
  const hideOsd = () => {
    setShown(false)
    setRevealed(false)
  }

  const showOsd = () => {
    // Cancel any pending hide so re-triggering while collapsing re-expands
    // smoothly instead of letting a stale timer unmap the window mid-animation.
    if (durationTimer !== null) {
      GLib.source_remove(durationTimer)
      durationTimer = null
    }

    setShown(true)
    // Map the window first, then start the reveal on the next idle tick so the
    // slide-up animation doesn't compete with the window being mapped (jank).
    GLib.idle_add(GLib.PRIORITY_DEFAULT, () => {
      setRevealed(true)
      return GLib.SOURCE_REMOVE
    })

    durationTimer = GLib.timeout_add(GLib.PRIORITY_DEFAULT, OSD_DURATION, () => {
      durationTimer = null
      hideOsd()
      return GLib.SOURCE_REMOVE
    })
  }

  createEffect(() => {
    volume()
    mute()
    if (!ready) return
    showOsd()
  })

  // Concave corner widgets that flare the card outward into the screen edge,
  // mirroring the Launcher container.
  const leftFillet = createCornerWidget(
    eraserRadius,
    eraserRadius,
    0,
    0,
    eraserRadius,
    "volume-osd-fillet-left",
    Gtk.Align.END,
    () => getEffectiveOpacity()
  )

  const rightFillet = createCornerWidget(
    eraserRadius,
    eraserRadius,
    eraserRadius,
    0,
    eraserRadius,
    "volume-osd-fillet-right",
    Gtk.Align.END,
    () => getEffectiveOpacity()
  )

  return (
    <window
      visible={shown}
      name="volume-osd"
      class="volume-osd-window"
      namespace="volume-osd"
      anchor={Astal.WindowAnchor.BOTTOM}
      exclusivity={Astal.Exclusivity.IGNORE}
      layer={Astal.Layer.OVERLAY}
    >
      <Gtk.Revealer
        revealChild={revealed}
        transitionType={Gtk.RevealerTransitionType.SLIDE_UP}
        transitionDuration={REVEALER_DURATION}
      >
        <box
          orientation={Gtk.Orientation.HORIZONTAL}
          marginBottom={gaps.bottom}
          valign={Gtk.Align.END}
          class="volume-osd-window-box"
        >
          {leftFillet}
          <box
            orientation={Gtk.Orientation.HORIZONTAL}
            spacing={12}
            name="volume-osd-content"
            class="volume-osd-card"
            css={createComputed(() => `.volume-osd-card {
  background: alpha(@window_bg_color, ${getEffectiveOpacity()});
  border-top-left-radius: ${hyprRounding}px;
  border-top-right-radius: ${hyprRounding}px;
  border-bottom-left-radius: 0px;
  border-bottom-right-radius: 0px;
}`)}
          >
            <image
              iconName={iconName}
              pixelSize={22}
              class="volume-osd-icon"
            />
            <box class="volume-track" valign={Gtk.Align.CENTER}>
              <box class="volume-fill" css={fillCss} />
            </box>
            <label
              label={percentText}
              class="volume-percent"
              widthRequest={44}
              xalign={1}
            />
          </box>
          {rightFillet}
        </box>
      </Gtk.Revealer>
    </window>
  )
}