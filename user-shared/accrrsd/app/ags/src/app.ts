import app from "ags/gtk4/app"
import { createRoot } from "gnim"
import ScreenBorder from "./widget/ScreenBorder"
import Applauncher from "./widget/Launcher"
import Notifications from "./widget/Notifications"
import VolumeOsd from "./widget/VolumeOsd"
import TimeOsd from "./widget/TimeOsd"
import WallpaperMenu, { startMatugenCssWatcher } from "./widget/WallpaperMenu"
import ClipboardPicker from "./widget/ClipboardPicker"
import EmojiPicker from "./widget/EmojiPicker"
import MiscPanel from "./widget/MiscPanel"
import TrayPanel from "./widget/TrayPanel"
import NotesPanel from "./widget/NotesPanel"
import { initRebuildSignal } from "./rebuildSignal"
import { Gtk } from "ags/gtk4"

let appLauncher: Gtk.Window
let wallpaperMenu: Gtk.Window
let clipboardPickerWin: Gtk.Window
let emojiPickerWin: Gtk.Window
let miscPanel: Gtk.Window
let trayPanel: Gtk.Window
let notesPanel: Gtk.Window

// Lazy loading: request-driven panels are created on first use instead of at
// startup. Widget $-ref callbacks (openWith/openWithText/addTask) run
// synchronously during construction, so they are ready right after ensure*().

function ensureLauncher(): Gtk.Window {
  if (!appLauncher) {
    appLauncher = createRoot(() => {
      const win = Applauncher() as Gtk.Window
      app.add_window(win)
      win.visible = false
      return win
    })
  }
  return appLauncher
}

function ensureWallpaperMenu(): Gtk.Window {
  if (!wallpaperMenu) {
    wallpaperMenu = createRoot(() => {
      const win = WallpaperMenu() as Gtk.Window
      app.add_window(win)
      win.visible = false
      return win
    })
  }
  return wallpaperMenu
}

function ensureClipboardPicker(): Gtk.Window {
  if (!clipboardPickerWin) {
    clipboardPickerWin = createRoot(() => {
      const win = ClipboardPicker() as Gtk.Window
      app.add_window(win)
      win.visible = false
      return win
    })
  }
  return clipboardPickerWin
}

function ensureEmojiPicker(): Gtk.Window {
  if (!emojiPickerWin) {
    emojiPickerWin = createRoot(() => {
      const win = EmojiPicker() as Gtk.Window
      app.add_window(win)
      win.visible = false
      return win
    })
  }
  return emojiPickerWin
}

function ensureMiscPanel(): Gtk.Window {
  if (!miscPanel) {
    miscPanel = createRoot(() => {
      const win = MiscPanel() as Gtk.Window
      app.add_window(win)
      win.visible = false
      return win
    })
  }
  return miscPanel
}

function ensureNotesPanel(): Gtk.Window {
  if (!notesPanel) {
    notesPanel = createRoot(() => {
      const win = NotesPanel() as Gtk.Window
      app.add_window(win)
      win.visible = false
      return win
    })
  }
  return notesPanel
}

app.start({
  requestHandler(request, res) {
    if (!request || request.length === 0) return res("no arguments provided")

    switch (request[0]) {
      case "toggle": {
        const launcher = ensureLauncher()
        const text = request.slice(1).join(" ")
        if (text) {
          if ((launcher as any).openWithText) {
            (launcher as any).openWithText(text)
          } else {
            launcher.visible = true
          }
        } else {
          launcher.visible = !launcher.visible
        }
        return res("ok")
      }
      case "wallpaper": {
        const menu = ensureWallpaperMenu()
        if (request[1]) {
          (menu as any).openWith?.(request[1], request[2])
        }
        menu.visible = !menu.visible
        return res("ok")
      }
      case "clipboard": {
        const picker = ensureClipboardPicker()
        picker.visible = !picker.visible
        return res("ok")
      }
      case "emoji": {
        const picker = ensureEmojiPicker()
        picker.visible = !picker.visible
        return res("ok")
      }
      case "misc": {
        const panel = ensureMiscPanel()
        panel.visible = !panel.visible
        return res("ok")
      }
      case "tray":
        trayPanel.visible = !trayPanel.visible
        return res("ok")
      case "notes": {
        const panel = ensureNotesPanel()
        const rawText = request.slice(1).join(" ")
        let text = rawText
        try {
          text = decodeURIComponent(rawText)
        } catch {
          // Keep raw text when input contains an unescaped '%' sequence.
        }
        if (text) {
          ;(panel as any).addTask?.(text)
          panel.visible = true
        } else {
          panel.visible = !panel.visible
        }
        return res("ok")
      }
      default:
        return res("unknown command")
    }
  },
  main() {
    // Live-reload matugen colors from app start, not only after the first
    // WallpaperMenu open. Idempotent; GTK4 already loads ~/.config/gtk-4.0/gtk.css.
    startMatugenCssWatcher()

    trayPanel = TrayPanel() as Gtk.Window
    app.add_window(trayPanel)
    trayPanel.visible = false

    const notifications = Notifications() as Gtk.Window
    app.add_window(notifications)

    const volumeOsd = VolumeOsd() as Gtk.Window
    app.add_window(volumeOsd)

    const timeOsd = TimeOsd() as Gtk.Window
    app.add_window(timeOsd)

    app.get_monitors().map(monitor => {
      ScreenBorder(monitor)
    })

    initRebuildSignal()
  },
})
