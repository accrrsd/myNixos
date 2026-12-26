import { createBinding, createComputed, createState, createEffect } from "ags"
import { Astal, Gtk, Gdk } from "ags/gtk4"
import GLib from "gi://GLib"
import Wp from "gi://AstalWp"
import { execAsync } from "ags/process"
import style from "./style.scss"
import AttachedPanel, { windowAnchorForPanel } from "../../attachedPanel"
import {
  gaps,
  applyStyle,
} from "../../settingsParser"

const WARM_TEMP = 3850
const NORMAL_TEMP = 6500
const WARM_THRESHOLD = 5000

export default function MiscPanel() {
  applyStyle(style)

  let win: Astal.Window
  let tempScale: Gtk.Scale | null = null
  let speakerScale: Gtk.Scale | null = null
  let micScale: Gtk.Scale | null = null

  // Display / wl-gammarelay-rs state
  const [gammaAvailable, setGammaAvailable] = createState(false)
  const [temperature, setTemperature] = createState(NORMAL_TEMP)
  let pollTimer: number | null = null
  let updatingTempFromPoll = false

  const pollTemperature = () => {
    execAsync([
      "busctl",
      "--user",
      "get-property",
      "rs.wl-gammarelay",
      "/",
      "rs.wl.gammarelay",
      "Temperature",
    ])
      .then((out) => {
        const m = out.trim().match(/^(?:q|uint16)\s+(\d+)/)
        if (m) {
          const val = parseInt(m[1], 10)
          setGammaAvailable(true)
          setTemperature(val)
          if (tempScale && Math.abs(tempScale.get_value() - val) >= 1) {
            updatingTempFromPoll = true
            tempScale.set_value(val)
            updatingTempFromPoll = false
          }
        } else {
          setGammaAvailable(false)
        }
      })
      .catch(() => {
        setGammaAvailable(false)
      })
  }

  const setGammaTemp = (val: number) => {
    const clamped = Math.max(2000, Math.min(10000, Math.round(val)))
    setTemperature(clamped)
    execAsync([
      "busctl",
      "--user",
      "set-property",
      "rs.wl-gammarelay",
      "/",
      "rs.wl.gammarelay",
      "Temperature",
      "q",
      String(clamped),
    ]).catch(() => {
      setGammaAvailable(false)
    })
  }

  const stopPolling = () => {
    if (pollTimer !== null) {
      GLib.source_remove(pollTimer)
      pollTimer = null
    }
  }

  const startPolling = () => {
    stopPolling()
    pollTemperature()
    pollTimer = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 1000, () => {
      pollTemperature()
      return GLib.SOURCE_CONTINUE
    })
  }

  // Audio / AstalWp state (with ready-guard matching VolumeOsd)
  const wp = Wp.get_default()
  const audio = wp.audio
  const defaultSpeaker = createBinding(wp, "default_speaker")()
  const defaultMic = createBinding(wp, "default_microphone")()
  const speakerVolume = createBinding(defaultSpeaker, "volume")
  const speakerMute = createBinding(defaultSpeaker, "mute")
  const micVolume = createBinding(defaultMic, "volume")
  const micMute = createBinding(defaultMic, "mute")

  const [speakers, setSpeakers] = createState<any[]>([])
  const [mics, setMics] = createState<any[]>([])
  let wpReady = false
  let syncingSpeakerScale = false
  let syncingMicScale = false

  const refreshEndpoints = () => {
    if (!wpReady) return
    setSpeakers([...(audio.get_speakers?.() || audio.speakers || [])])
    setMics([...(audio.get_microphones?.() || audio.microphones || [])])
  }

  wp.connect("ready", () => {
    wpReady = true
    refreshEndpoints()
  })

  createEffect(() => {
    const v = speakerVolume()
    if (speakerScale && !syncingSpeakerScale) {
      const pct = Math.round(v * 100)
      if (Math.abs(speakerScale.get_value() - pct) >= 1) {
        syncingSpeakerScale = true
        speakerScale.set_value(pct)
        syncingSpeakerScale = false
      }
    }
  })

  createEffect(() => {
    const v = micVolume()
    if (micScale && !syncingMicScale) {
      const pct = Math.round(v * 100)
      if (Math.abs(micScale.get_value() - pct) >= 1) {
        syncingMicScale = true
        micScale.set_value(pct)
        syncingMicScale = false
      }
    }
  })

  const onKey = (_e: Gtk.EventControllerKey, keyval: number) => {
    if (keyval === Gdk.KEY_Escape) {
      win.visible = false
      return true
    }
  }

  const launchApp = (cmd: string) => {
    execAsync(["setsid", "-f", "sh", "-c", `exec ${cmd} >/dev/null 2>&1`]).catch(console.error)
    win.visible = false
  }

  return (
    <window
      $={(ref) => (win = ref)}
      name="misc-panel"
      class="misc-panel-window"
      namespace="misc-panel"
      anchor={windowAnchorForPanel("bottom-right")}
      exclusivity={Astal.Exclusivity.IGNORE}
      layer={Astal.Layer.OVERLAY}
      keymode={Astal.Keymode.ON_DEMAND}
      onNotifyVisible={({ visible }) => {
        if (visible) {
          startPolling()
          refreshEndpoints()
        } else {
          stopPolling()
        }
      }}
    >
      <Gtk.EventControllerKey onKeyPressed={onKey} />
      <AttachedPanel
        anchor="bottom-right"
        className="misc-panel-card"
        spacing={12}
        margins={{ bottom: gaps.bottom, right: gaps.right }}
        halign={Gtk.Align.END}
        valign={Gtk.Align.END}
      >
        {/* DISPLAY SECTION */}
        <label label="DISPLAY" class="misc-section-title" xalign={0} />
        <label
          label="wl-gammarelay-rs not running"
          class="misc-hint"
          xalign={0}
          visible={createComputed(() => !gammaAvailable())}
        />
        <box
          orientation={Gtk.Orientation.HORIZONTAL}
          spacing={8}
          sensitive={gammaAvailable}
        >
          <Gtk.Switch
            active={createComputed(() => temperature() < WARM_THRESHOLD)}
            valign={Gtk.Align.CENTER}
            onNotifyActive={({ active }) => {
              const isWarm = temperature.peek() < WARM_THRESHOLD
              if (active !== isWarm) {
                setGammaTemp(active ? WARM_TEMP : NORMAL_TEMP)
              }
            }}
          />
          <Gtk.Scale
            $={(ref) => (tempScale = ref)}
            hexpand
            adjustment={new Gtk.Adjustment({ lower: 2000, upper: 10000, stepIncrement: 50, value: NORMAL_TEMP })}
            onValueChanged={(self) => {
              if (updatingTempFromPoll) return
              setGammaTemp(self.get_value())
            }}
          />
          <label
            label={createComputed(() => `${temperature()} K`)}
            class="misc-temp-value"
            xalign={1}
          />
        </box>

        <Gtk.Separator />

        {/* AUDIO SECTION */}
        <label label="AUDIO" class="misc-section-title" xalign={0} />

        {/* Output */}
        <label label="Output" class="misc-hint" xalign={0} />
        <Gtk.DropDown
          model={createComputed(() =>
            Gtk.StringList.new(speakers().map(s => s.description || `Speaker ${s.id}`))
          )}
          selected={createComputed(() => {
            const list = speakers()
            const idx = list.findIndex(s => s.is_default)
            return idx >= 0 ? idx : 0
          })}
          onNotifySelected={({ selected }) => {
            const list = speakers.peek()
            const ep = list[selected]
            if (ep && !ep.is_default) {
              // Fallback shell command if needed: `wpctl set-default <id>`
              ep.is_default = true
            }
          }}
        />
        <box orientation={Gtk.Orientation.HORIZONTAL} spacing={8}>
          <label label="Mute" class="misc-hint" xalign={0} />
          <Gtk.Switch
            active={speakerMute}
            valign={Gtk.Align.CENTER}
            onNotifyActive={({ active }) => {
              if (defaultSpeaker.mute !== active) {
                defaultSpeaker.mute = active
              }
            }}
          />
          <Gtk.Scale
            $={(ref) => (speakerScale = ref)}
            hexpand
            adjustment={new Gtk.Adjustment({ lower: 0, upper: 100, stepIncrement: 1, value: Math.round(speakerVolume.peek() * 100) })}
            onValueChanged={(self) => {
              if (syncingSpeakerScale) return
              defaultSpeaker.volume = Math.max(0, Math.min(1, self.get_value() / 100))
            }}
          />
          <label
            label={createComputed(() => `${Math.round(speakerVolume() * 100)}%`)}
            class="misc-temp-value"
            xalign={1}
          />
        </box>

        {/* Input */}
        <label label="Input" class="misc-hint" xalign={0} />
        <Gtk.DropDown
          model={createComputed(() =>
            Gtk.StringList.new(mics().map(m => m.description || `Microphone ${m.id}`))
          )}
          selected={createComputed(() => {
            const list = mics()
            const idx = list.findIndex(m => m.is_default)
            return idx >= 0 ? idx : 0
          })}
          onNotifySelected={({ selected }) => {
            const list = mics.peek()
            const ep = list[selected]
            if (ep && !ep.is_default) {
              // Fallback shell command if needed: `wpctl set-default <id>`
              ep.is_default = true
            }
          }}
        />
        <box orientation={Gtk.Orientation.HORIZONTAL} spacing={8}>
          <label label="Mute" class="misc-hint" xalign={0} />
          <Gtk.Switch
            active={micMute}
            valign={Gtk.Align.CENTER}
            onNotifyActive={({ active }) => {
              if (defaultMic.mute !== active) {
                defaultMic.mute = active
              }
            }}
          />
          <Gtk.Scale
            $={(ref) => (micScale = ref)}
            hexpand
            adjustment={new Gtk.Adjustment({ lower: 0, upper: 100, stepIncrement: 1, value: Math.round(micVolume.peek() * 100) })}
            onValueChanged={(self) => {
              if (syncingMicScale) return
              defaultMic.volume = Math.max(0, Math.min(1, self.get_value() / 100))
            }}
          />
          <label
            label={createComputed(() => `${Math.round(micVolume() * 100)}%`)}
            class="misc-temp-value"
            xalign={1}
          />
        </box>

        <Gtk.Separator />

        {/* MORE SECTION */}
        <label label="MORE" class="misc-section-title" xalign={0} />
        <box orientation={Gtk.Orientation.HORIZONTAL} spacing={8} homogeneous>
          <Gtk.Button
            class="misc-action-btn"
            hexpand
            label="PavuControl"
            onClicked={() => launchApp("pavucontrol")}
          />
          <Gtk.Button
            class="misc-action-btn"
            hexpand
            label="Bluetooth"
            onClicked={() => launchApp("blueman-manager")}
          />
        </box>
      </AttachedPanel>
    </window>
  )
}
