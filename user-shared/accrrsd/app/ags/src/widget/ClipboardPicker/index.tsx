import { createState, createComputed, createEffect, For } from "ags"
import { Astal, Gtk, Gdk } from "ags/gtk4"
import app from "ags/gtk4/app"
import { execAsync } from "ags/process"
import GLib from "gi://GLib"
import Gio from "gi://Gio"
import style from "./style.scss"
import AttachedPanel from "../../attachedPanel"
import {
  applyStyle,
  getEffectiveOpacity,
} from "../../settingsParser"

const PREVIEW_DIR = `${GLib.get_tmp_dir()}/ags-clipboard-picker`
const PREVIEW_WIDTH = 220
const PREVIEW_HEIGHT = 180
const previewCache = new Map<string, string | null>()
const pendingDecodes = new Set<string>()

interface ClipEntry {
  id: string
  preview: string
  isBinary: boolean
}

function parseCliphistOutput(output: string): ClipEntry[] {
  const entries: ClipEntry[] = []
  for (const rawLine of output.split("\n")) {
    const line = rawLine.trim()
    if (!line) continue
    const match = line.match(/^(\d+)\s+([\s\S]*)$/)
    if (!match) continue
    const id = match[1]
    const collapsed = match[2].replace(/\s+/g, " ").trim()
    const isBinary =
      collapsed.length === 0 ||
      /^\[\[\s*binary data\b/i.test(collapsed)
    const preview = collapsed.length === 0
      ? "[empty / binary]"
      : collapsed.length > 80
        ? collapsed.slice(0, 80) + "..."
        : collapsed
    entries.push({ id, preview, isBinary })
  }
  return entries
}

export default function ClipboardPicker() {
  applyStyle(style)

  let win: Astal.Window
  let searchEntry: Gtk.Entry
  let previewPopover: Gtk.Popover
  let scrolledWin: Gtk.ScrolledWindow
  // id -> row widget, so keyboard navigation can scroll the active row into
  // the visible part of the ScrolledWindow (GTK4 only auto-scrolls for focus,
  // and focus stays on the search entry so typing keeps filtering).
  const entryWidgets = new Map<string, Gtk.Widget>()

  const [entries, setEntries] = createState<ClipEntry[]>([])
  const [query, setQuery] = createState("")
  const [activeEntry, setActiveEntry] = createState<ClipEntry | null>(null)
  const [activePreviewPath, setActivePreviewPath] = createState<string | null>(null)
  const [previewSide, setPreviewSide] = createState<Gtk.PositionType>(Gtk.PositionType.RIGHT)

  const filteredEntries = createComputed(() => {
    const q = query().toLowerCase().trim()
    if (!q) return entries()
    return entries().filter(e => e.preview.toLowerCase().includes(q))
  })

  const updatePreviewSide = () => {
    try {
      const geom = app.get_monitors()[0]?.get_geometry()
      if (geom && geom.width < 480 + PREVIEW_WIDTH + 64) {
        setPreviewSide(Gtk.PositionType.LEFT)
        return
      }
    } catch (_e) {
      // ignore
    }
    setPreviewSide(Gtk.PositionType.RIGHT)
  }

  const shouldShowPreview = createComputed(
    () => activeEntry()?.isBinary === true && activePreviewPath() !== null
  )

  const previewPopoverCss = createComputed(() => {
    const op = getEffectiveOpacity()
    return `popover.clipboard-preview-popover > contents { background: alpha(@window_bg_color, ${op}); }`
  })

  createEffect(() => {
    const show = shouldShowPreview()
    if (!previewPopover) return
    if (show && win?.visible) {
      previewPopover.set_position(previewSide.peek())
      if (!previewPopover.get_visible()) {
        previewPopover.popup()
      }
    } else if (previewPopover.get_visible()) {
      previewPopover.popdown()
    }
  })

  const ensurePreview = (entry: ClipEntry) => {
    if (!entry.isBinary) {
      setActivePreviewPath(null)
      return
    }
    if (previewCache.has(entry.id)) {
      setActivePreviewPath(previewCache.get(entry.id) ?? null)
      return
    }
    setActivePreviewPath(null)
    if (pendingDecodes.has(entry.id)) return
    pendingDecodes.add(entry.id)

    try {
      GLib.mkdir_with_parents(PREVIEW_DIR, 0o700)
    } catch (_e) {
      // ignore if already exists
    }
    const outPath = `${PREVIEW_DIR}/${entry.id}`

    execAsync(["bash", "-c", 'cliphist decode "$1" > "$2"', "--", entry.id, outPath])
      .then(() => {
        const file = Gio.File.new_for_path(outPath)
        const info = file.query_exists(null)
          ? file.query_info("standard::size", Gio.FileQueryInfoFlags.NONE, null)
          : null
        const size = info ? info.get_size() : 0
        const resolved = size > 0 ? outPath : null
        previewCache.set(entry.id, resolved)
        if (activeEntry.peek()?.id === entry.id) {
          setActivePreviewPath(resolved)
        }
      })
      .catch((e) => {
        console.error("[ClipboardPicker] Failed to decode preview:", e)
        previewCache.set(entry.id, null)
        if (activeEntry.peek()?.id === entry.id) {
          setActivePreviewPath(null)
        }
      })
      .finally(() => {
        pendingDecodes.delete(entry.id)
      })
  }

  const activateEntry = (entry: ClipEntry | null) => {
    setActiveEntry(entry)
    if (entry) {
      ensurePreview(entry)
    } else {
      setActivePreviewPath(null)
    }
  }

  // Without this, moving the highlight past the visible part leaves the
  // active row off-screen and pure-keyboard navigation is unusable. Scrolls
  // by the minimum amount that brings the row fully into view (plus a small
  // margin); wraps around to the top/bottom edge naturally via the clamp.
  const scrollActiveIntoView = () => {
    const active = activeEntry.peek()
    if (!active || !scrolledWin) return
    const widget = entryWidgets.get(active.id)
    const adjustment = scrolledWin.get_vadjustment()
    if (!widget || !adjustment) return
    const pageSize = adjustment.get_page_size()
    if (pageSize <= 0) return // not laid out yet
    const [, y, , height] = widget.get_allocation()
    const value = adjustment.get_value()
    const margin = 8
    let target: number | null = null
    if (y < value + margin) {
      target = y - margin
    } else if (y + height > value + pageSize - margin) {
      target = y + height - pageSize + margin
    }
    if (target === null) return // already fully visible
    const maxValue = Math.max(0, adjustment.get_upper() - pageSize)
    adjustment.set_value(Math.min(Math.max(target, 0), maxValue))
  }

  const moveActive = (delta: number) => {
    const list = filteredEntries.peek()
    if (list.length === 0) return
    const current = activeEntry.peek()
    const currentIndex = current ? list.findIndex(e => e.id === current.id) : -1
    const nextIndex = currentIndex === -1
      ? (delta > 0 ? 0 : list.length - 1)
      : (currentIndex + delta + list.length) % list.length
    activateEntry(list[nextIndex])
    scrollActiveIntoView()
  }

  const loadHistory = () => {
    execAsync(["cliphist", "list"])
      .then((out) => setEntries(parseCliphistOutput(out)))
      .catch((e) => {
        console.error("[ClipboardPicker] Failed to load cliphist:", e)
        setEntries([])
      })
  }

  const pickEntry = (entry: ClipEntry) => {
    if (previewPopover?.get_visible()) previewPopover.popdown()
    execAsync(["bash", "-c", `cliphist decode ${entry.id} | wl-copy`])
      .catch((e) => console.error("[ClipboardPicker] Failed to copy entry:", e))
    win.visible = false
  }

  const onKey = (_e: Gtk.EventControllerKey, keyval: number) => {
    if (keyval === Gdk.KEY_Escape) {
      if (previewPopover?.get_visible()) previewPopover.popdown()
      win.visible = false
      return true
    }
    if (keyval === Gdk.KEY_Down) {
      moveActive(1)
      return true
    }
    if (keyval === Gdk.KEY_Up) {
      moveActive(-1)
      return true
    }
    if (keyval === Gdk.KEY_Return || keyval === Gdk.KEY_KP_Enter) {
      const target = activeEntry.peek() ?? filteredEntries.peek()[0]
      if (target) {
        pickEntry(target)
        return true
      }
    }
  }

  return (
    <window
      $={(ref) => (win = ref)}
      name="clipboard-picker"
      class="clipboard-picker-window"
      namespace="clipboard-picker"
      exclusivity={Astal.Exclusivity.IGNORE}
      layer={Astal.Layer.OVERLAY}
      keymode={Astal.Keymode.ON_DEMAND}
      onNotifyVisible={({ visible }) => {
        if (visible) {
          updatePreviewSide()
          setQuery("")
          activateEntry(null)
          searchEntry.set_text("")
          loadHistory()
          searchEntry.grab_focus()
        } else {
          if (previewPopover?.get_visible()) previewPopover.popdown()
          activateEntry(null)
        }
      }}
    >
      <Gtk.EventControllerKey onKeyPressed={onKey} />
      <box orientation={Gtk.Orientation.VERTICAL}>
        <AttachedPanel
          anchor="none"
          className="clipboard-picker-card"
          spacing={10}
          bordered
        >
          <entry
            $={(ref) => (searchEntry = ref)}
            placeholderText="Search clipboard history..."
            onNotifyText={({ text }) => {
              setQuery(text)
              const current = activeEntry.peek()
              if (current) {
                const list = filteredEntries.peek()
                if (!list.some(e => e.id === current.id)) {
                  activateEntry(null)
                }
              }
            }}
            onActivate={() => {
              const target = activeEntry.peek() ?? filteredEntries.peek()[0]
              if (target) pickEntry(target)
            }}
          />
          <Gtk.Separator />
          <label
            label="Clipboard history is empty"
            class="clipboard-empty"
            visible={createComputed(() => filteredEntries().length === 0)}
          />
          <Gtk.ScrolledWindow
            $={(ref) => (scrolledWin = ref)}
            vexpand
            hexpand
            visible={createComputed(() => filteredEntries().length > 0)}
          >
            <box orientation={Gtk.Orientation.VERTICAL} spacing={4}>
              <For each={filteredEntries} id={(entry) => entry.id}>
                {(entry) => (
                  <button
                    $={(ref) => entryWidgets.set(entry.id, ref)}
                    class={createComputed(() =>
                      `clipboard-entry-btn${activeEntry()?.id === entry.id ? " active" : ""}`
                    )}
                    onClicked={() => pickEntry(entry)}
                  >
                    <Gtk.EventControllerMotion
                      onEnter={() => {
                        activateEntry(entry)
                      }}
                      onLeave={() => {
                        if (activeEntry.peek()?.id === entry.id) {
                          activateEntry(null)
                        }
                      }}
                    />
                    <label
                      label={entry.preview}
                      xalign={0}
                      hexpand
                      ellipsize={3}
                    />
                  </button>
                )}
              </For>
            </box>
          </Gtk.ScrolledWindow>
        </AttachedPanel>
        <Gtk.Popover
          $={(ref) => (previewPopover = ref)}
          autohide={false}
          hasArrow={false}
          canFocus={false}
          canTarget={false}
          position={previewSide}
          class="clipboard-preview-popover"
          css={previewPopoverCss}
        >
          <Gtk.Picture
            file={createComputed(() => {
              const path = activePreviewPath()
              return path ? Gio.File.new_for_path(path) : null
            })}
            contentFit={Gtk.ContentFit.CONTAIN}
            canShrink
            widthRequest={PREVIEW_WIDTH}
            heightRequest={PREVIEW_HEIGHT}
            class="clipboard-preview-image"
          />
        </Gtk.Popover>
      </box>
    </window>
  )
}
