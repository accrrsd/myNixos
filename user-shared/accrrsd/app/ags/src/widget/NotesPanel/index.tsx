import { createState, createComputed, For } from "ags"
import { Astal, Gtk, Gdk } from "ags/gtk4"
import GLib from "gi://GLib"
import Gio from "gi://Gio"
import style from "./style.scss"
import AttachedPanel, { windowAnchorForPanel } from "../../attachedPanel"
import { gaps, applyStyle } from "../../settingsParser"

const NOTES_DIR = `${GLib.get_home_dir()}/.local/share/ags-notes`
const NOTES_FILE = `${NOTES_DIR}/notes.md`

interface NoteTask {
  lineIndex: number
  marker: string
  numbered: boolean
  number: number
  done: boolean
  text: string
  raw: string
}

const TASK_RE = /^(\s*)(-|(\d+)\.)\s+\[([ xX])\]\s+(.*)$/

function ensureNotesFile(): void {
  try {
    GLib.mkdir_with_parents(NOTES_DIR, 0o755)
    const file = Gio.File.new_for_path(NOTES_FILE)
    if (!file.query_exists(null)) {
      GLib.file_set_contents(NOTES_FILE, "")
    }
  } catch (e) {
    console.error("[NotesPanel] Failed to ensure notes file:", e)
  }
}

function parseLines(content: string): { lines: string[]; tasks: NoteTask[] } {
  const lines = content.length === 0 ? [] : content.split("\n")
  const tasks: NoteTask[] = []
  for (let i = 0; i < lines.length; i++) {
    const raw = lines[i]
    const m = raw.match(TASK_RE)
    if (!m) continue
    const num = m[3] ? parseInt(m[3], 10) : 0
    tasks.push({
      lineIndex: i,
      marker: m[2],
      numbered: Boolean(m[3]),
      number: num,
      done: m[4].toLowerCase() === "x",
      text: m[5],
      raw,
    })
  }
  return { lines, tasks }
}

export default function NotesPanel() {
  applyStyle(style)

  let win: Astal.Window
  let inputEntry: Gtk.Entry | null = null
  let allLines: string[] = []

  const [tasks, setTasks] = createState<NoteTask[]>([])

  const loadTasks = () => {
    ensureNotesFile()
    try {
      const [, bytes] = GLib.file_get_contents(NOTES_FILE)
      const content = new TextDecoder().decode(bytes)
      const parsed = parseLines(content)
      allLines = parsed.lines
      setTasks(parsed.tasks)
    } catch (e) {
      console.error("[NotesPanel] Failed to read notes:", e)
      allLines = []
      setTasks([])
    }
  }

  const saveLines = (lines: string[]) => {
    ensureNotesFile()
    try {
      GLib.file_set_contents(NOTES_FILE, lines.join("\n"))
    } catch (e) {
      console.error("[NotesPanel] Failed to write notes:", e)
    }
  }

  const addTask = (text: string, numbered = false) => {
    const trimmed = text.trim()
    if (!trimmed) return
    loadTasks()
    let line: string
    if (numbered) {
      const maxNum = tasks.peek().reduce((acc, t) => (t.numbered && t.number > acc ? t.number : acc), 0)
      line = `${maxNum + 1}. [ ] ${trimmed}`
    } else {
      line = `- [ ] ${trimmed}`
    }
    const next = allLines.length === 1 && allLines[0] === "" ? [line] : [...allLines, line]
    saveLines(next)
    loadTasks()
  }

  const toggleTask = (task: NoteTask) => {
    const nextDone = !task.done
    const updated = task.raw.replace(/\[[ xX]\]/, nextDone ? "[x]" : "[ ]")
    const next = [...allLines]
    next[task.lineIndex] = updated
    saveLines(next)
    loadTasks()
  }

  const deleteTask = (task: NoteTask) => {
    const next = allLines.filter((_, i) => i !== task.lineIndex)
    saveLines(next)
    loadTasks()
  }

  const copyAll = () => {
    const text = tasks.peek().map((t) => t.raw).join("\n")
    if (!text) return
    try {
      const display = Gdk.Display.get_default()
      const clipboard = display?.get_clipboard?.()
      if (clipboard && typeof clipboard.set_text === "function") {
        clipboard.set_text(text, -1)
      }
    } catch (e) {
      console.error("[NotesPanel] Failed to copy notes:", e)
    }
  }

  const onKey = (_e: Gtk.EventControllerKey, keyval: number) => {
    if (keyval === Gdk.KEY_Escape) {
      win.visible = false
      return true
    }
  }

  return (
    <window
      $={(ref) => {
        win = ref
        ;(win as any).addTask = (text: string) => {
          addTask(text, false)
          win.visible = true
        }
      }}
      name="notes-panel"
      class="notes-panel-window"
      namespace="notes-panel"
      anchor={windowAnchorForPanel("right")}
      exclusivity={Astal.Exclusivity.IGNORE}
      layer={Astal.Layer.OVERLAY}
      keymode={Astal.Keymode.ON_DEMAND}
      onNotifyVisible={({ visible }) => {
        if (visible) {
          loadTasks()
          inputEntry?.grab_focus()
        }
      }}
    >
      <Gtk.EventControllerKey onKeyPressed={onKey} />
      {/* Vertical margins keep the right-edge panel away from screen corners */}
      <AttachedPanel
        anchor="right"
        className="notes-panel-card"
        spacing={10}
        margins={{
          top: Math.max(gaps.top, 48),
          bottom: Math.max(gaps.bottom, 48),
          right: gaps.right,
        }}
        halign={Gtk.Align.END}
        valign={Gtk.Align.CENTER}
      >
        <label label="NOTES" class="notes-section-title" xalign={0} />

        <box orientation={Gtk.Orientation.HORIZONTAL} spacing={6}>
          <entry
            $={(ref) => (inputEntry = ref)}
            hexpand
            placeholderText="Добавить..."
            onActivate={(self) => {
              const val = self.get_text()
              if (val.trim()) {
                addTask(val, false)
                self.set_text("")
              }
            }}
          />
          <button
            class="notes-btn"
            tooltipText="Add bullet task (- [ ])"
            onClicked={() => {
              const val = inputEntry?.get_text() || ""
              if (val.trim()) {
                addTask(val, false)
                inputEntry?.set_text("")
              }
            }}
          >
            <label label="•" />
          </button>
          <button
            class="notes-btn"
            tooltipText="Add numbered task (N. [ ])"
            onClicked={() => {
              const val = inputEntry?.get_text() || ""
              if (val.trim()) {
                addTask(val, true)
                inputEntry?.set_text("")
              }
            }}
          >
            <label label="1." />
          </button>
        </box>

        <Gtk.Separator />

        <label
          label="Нет задач"
          class="notes-empty"
          xalign={0}
          visible={createComputed(() => tasks().length === 0)}
        />

        <Gtk.ScrolledWindow
          vexpand
          hexpand
          minContentHeight={160}
          visible={createComputed(() => tasks().length > 0)}
        >
          <box orientation={Gtk.Orientation.VERTICAL} spacing={6}>
            <For each={tasks} id={(t) => `${t.lineIndex}:${t.raw}`}>
              {(task) => (
                <box orientation={Gtk.Orientation.HORIZONTAL} spacing={8} class="notes-task-row">
                  <button
                    class={`notes-check-btn${task.done ? " done" : ""}`}
                    onClicked={() => toggleTask(task)}
                  >
                    <label label={task.done ? "☑" : "☐"} />
                  </button>
                  <label
                    label={task.numbered ? `${task.number}. ${task.text}` : task.text}
                    class={`notes-task-label${task.done ? " done" : ""}`}
                    xalign={0}
                    hexpand
                    wrap
                  />
                  <button
                    class="notes-del-btn"
                    tooltipText="Delete task"
                    onClicked={() => deleteTask(task)}
                  >
                    <label label="✕" />
                  </button>
                </box>
              )}
            </For>
          </box>
        </Gtk.ScrolledWindow>

        <button class="notes-btn notes-copy-btn" onClicked={copyAll}>
          <label label="Копировать все" />
        </button>
      </AttachedPanel>
    </window>
  )
}
