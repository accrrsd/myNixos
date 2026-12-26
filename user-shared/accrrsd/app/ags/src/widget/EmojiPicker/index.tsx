import { createState, createComputed, For } from "ags"
import { Astal, Gtk, Gdk } from "ags/gtk4"
import GLib from "gi://GLib"
import Gio from "gi://Gio"
import { execAsync } from "ags/process"
import style from "./style.scss"
import AttachedPanel from "../../attachedPanel"
import {
  applyStyle,
} from "../../settingsParser"

interface EmojiItem {
  emoji: string
  name: string
}

const MAX_RENDERED = 500
const EMOJI_FILE = `${GLib.get_home_dir()}/.config/ags/data/emoji-list.txt`

function loadEmojis(): EmojiItem[] {
  try {
    const file = Gio.File.new_for_path(EMOJI_FILE)
    if (!file.query_exists(null)) return []
    const [ok, bytes] = file.load_contents(null)
    if (!ok || !bytes) return []
    const text = new TextDecoder().decode(bytes)
    const items: EmojiItem[] = []
    for (const line of text.split("\n")) {
      const idx = line.indexOf("\t")
      if (idx === -1) continue
      const emoji = line.slice(0, idx).trim()
      const name = line.slice(idx + 1).trim()
      if (emoji) {
        items.push({ emoji, name })
      }
    }
    return items
  } catch (e) {
    console.error("[EmojiPicker] Failed to load emoji list:", e)
    return []
  }
}

export default function EmojiPicker() {
  applyStyle(style)

  let win: Astal.Window
  let searchEntry: Gtk.Entry

  const allEmojis = loadEmojis()
  const [query, setQuery] = createState("")

  const matched = createComputed(() => {
    const q = query().toLowerCase().trim()
    if (!q) return allEmojis
    return allEmojis.filter(
      e => e.name.toLowerCase().includes(q) || e.emoji.includes(q)
    )
  })

  const visibleEmojis = createComputed(() => matched().slice(0, MAX_RENDERED))
  const isTruncated = createComputed(() => matched().length > MAX_RENDERED)

  const pickEmoji = (emoji: string) => {
    execAsync(["bash", "-c", `printf '%s' '${emoji}' | wl-copy`])
      .catch((e) => console.error("[EmojiPicker] Failed to copy emoji:", e))
    win.visible = false
  }

  const onKey = (_e: Gtk.EventControllerKey, keyval: number) => {
    if (keyval === Gdk.KEY_Escape) {
      win.visible = false
      return true
    }
  }

  return (
    <window
      $={(ref) => (win = ref)}
      name="emoji-picker"
      class="emoji-picker-window"
      namespace="emoji-picker"
      exclusivity={Astal.Exclusivity.IGNORE}
      layer={Astal.Layer.OVERLAY}
      keymode={Astal.Keymode.ON_DEMAND}
      onNotifyVisible={({ visible }) => {
        if (visible) {
          setQuery("")
          searchEntry.set_text("")
          searchEntry.grab_focus()
        }
      }}
    >
      <Gtk.EventControllerKey onKeyPressed={onKey} />
      <AttachedPanel
        anchor="none"
        className="emoji-picker-card"
        spacing={10}
        bordered
      >
        <entry
          $={(ref) => (searchEntry = ref)}
          placeholderText="Search emojis..."
          onNotifyText={({ text }) => setQuery(text)}
        />
        <label
          label={createComputed(() => `Showing first ${MAX_RENDERED} of ${matched().length} matches — narrow your search`)}
          class="emoji-hint"
          xalign={0}
          visible={isTruncated}
        />
        <label
          label={allEmojis.length === 0 ? "Emoji list not found" : "No matching emojis"}
          class="emoji-hint"
          visible={createComputed(() => matched().length === 0)}
        />
        <Gtk.ScrolledWindow
          vexpand
          hexpand
          visible={createComputed(() => matched().length > 0)}
        >
          <Gtk.FlowBox
            homogeneous
            selectionMode={Gtk.SelectionMode.NONE}
            columnSpacing={4}
            rowSpacing={4}
            maxChildrenPerLine={10}
          >
            <For each={visibleEmojis} id={(item) => item.name}>
              {(item) => (
                <button
                  class="emoji-btn"
                  tooltipText={item.name}
                  onClicked={() => pickEmoji(item.emoji)}
                >
                  <label label={item.emoji} />
                </button>
              )}
            </For>
          </Gtk.FlowBox>
        </Gtk.ScrolledWindow>
      </AttachedPanel>
    </window>
  )
}
