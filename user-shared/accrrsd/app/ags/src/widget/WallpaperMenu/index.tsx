import { createState, createComputed, createEffect, For } from "ags"
import { Astal, Gtk, Gdk } from "ags/gtk4"
import { monitorFile } from "ags/file"
import GLib from "gi://GLib"
import Gio from "gi://Gio"
import app from "ags/gtk4/app"
import { execAsync, subprocess } from "ags/process"
import style from "./style.scss"
import AttachedPanel from "../../attachedPanel"
import {
  applyStyle,
} from "../../settingsParser"
import SearchBar from "../../ui/SearchBar"

const SCHEMES = [
  "tonal-spot",
  "fidelity",
  "content",
  "expressive",
  "fruit-salad",
  "rainbow",
  "neutral",
  "monochrome",
] as const

const WE_SCREEN_MODES = ["all", "span", "manual"] as const
type WeScreenMode = (typeof WE_SCREEN_MODES)[number]

const WE_SCALING_MODES = ["default", "fill", "fit", "stretch"] as const
type WeScalingMode = (typeof WE_SCALING_MODES)[number]

const WE_CLAMP_MODES = ["default", "border", "clamp", "repeat"] as const
type WeClampMode = (typeof WE_CLAMP_MODES)[number]

const WE_DIR = `${GLib.get_home_dir()}/.local/share/Steam/steamapps/workshop/content/431960`
const STATIC_DIRS = [
  GLib.getenv("WALLPAPER_DIR") || `${GLib.get_user_data_dir()}/ags-data/predefined-wallpaper`,
  `${GLib.get_home_dir()}/Pictures/Wallpapers`,
]
const STATIC_EXTS = [".jpg", ".jpeg", ".png", ".webp"]
const CONFIG_DIR = `${GLib.get_home_dir()}/.config/wallpaper-menu`
const CONFIG_FILE = `${CONFIG_DIR}/config.json`
const WE_PID_FILE = `${CONFIG_DIR}/we.pid`
const WE_LOG_FILE = `${CONFIG_DIR}/we.log`
const THUMB_DIR = `${GLib.get_home_dir()}/.cache/wallpaper-menu/thumbs`
const THUMB_HEIGHT = 180
const DEFAULT_ASPECT = 16 / 9
// Fixed 16:9 card width so all WE and static cards render at a uniform size (320px at THUMB_HEIGHT=180).
const CARD_WIDTH = Math.round(THUMB_HEIGHT * 16 / 9)

const STAR_FILLED_PATH = `${GLib.get_home_dir()}/.config/ags/src/assets/star.svg`
const STAR_OUTLINE_PATH = `${GLib.get_home_dir()}/.config/ags/src/assets/star-outline.svg`
const MATUGEN_GTK4_CSS = `${GLib.get_home_dir()}/.cache/matugen/colors-gtk4.css`

let cachedWeItems: WallpaperItem[] | null = null
let cachedStaticItems: WallpaperItem[] | null = null
let matugenWatcherStarted = false
let matugenCssProvider: Gtk.CssProvider | null = null

export function startMatugenCssWatcher() {
  if (matugenWatcherStarted) return
  matugenWatcherStarted = true
  try {
    const display = Gdk.Display.get_default()
    if (!display) return
    matugenCssProvider = new Gtk.CssProvider()
    // Register above USER priority (800): ~/.config/gtk-4.0/gtk.css is loaded once
    // per GTK4 process at USER priority and @imports colors-gtk4.css. At APPLICATION
    // (600) those stale imported colors permanently shadow every reload because the
    // cascade resolves named colors highest-priority-first.
    Gtk.StyleContext.add_provider_for_display(
      display,
      matugenCssProvider,
      Gtk.STYLE_PROVIDER_PRIORITY_USER + 1
    )
    const reload = () => {
      try {
        if (matugenCssProvider && Gio.File.new_for_path(MATUGEN_GTK4_CSS).query_exists(null)) {
          matugenCssProvider.load_from_path(MATUGEN_GTK4_CSS)
        }
      } catch (e) {
        console.error("[WallpaperMenu] Failed to reload matugen CSS:", e)
      }
    }
    reload()
    if (Gio.File.new_for_path(MATUGEN_GTK4_CSS).query_exists(null)) {
      monitorFile(MATUGEN_GTK4_CSS, reload)
    } else {
      // File not generated yet (fresh install): create an empty placeholder so the
      // watcher attaches; the first matugen run will overwrite it and trigger reload.
      GLib.file_set_contents(MATUGEN_GTK4_CSS, "")
      monitorFile(MATUGEN_GTK4_CSS, reload)
    }
  } catch (e) {
    console.error("[WallpaperMenu] Failed to start matugen CSS watcher:", e)
  }
}

interface GlobalWallpaperConfig {
  apply_matugen: boolean
  color_scheme: string
  sound_volume: number
  sound_muted: boolean
  we_screens: WeScreenMode
  we_manual_outputs: string[]
  we_scaling: WeScalingMode
  we_clamp: WeClampMode
  we_noautomute: boolean
  we_fps: number
}

interface LocalWallpaperOverride {
  color_scheme: string | null
  sound_volume: number | null
  sound_muted: boolean | null
  custom_matugen_json: string | null
}

interface WallpaperMenuConfig {
  global: GlobalWallpaperConfig
  favorites: string[]
  wallpapers: Record<string, LocalWallpaperOverride>
  current: string | null
  active_tab: "we" | "static"
}

interface WallpaperItem {
  key: string
  title: string
  previewPath: string
  kind: "we" | "static"
  dirPath?: string
}

const DEFAULT_WP_CONFIG: WallpaperMenuConfig = {
  global: {
    apply_matugen: true,
    color_scheme: "content",
    sound_volume: 50,
    sound_muted: false,
    we_screens: "all",
    we_manual_outputs: [],
    we_scaling: "default",
    we_clamp: "default",
    we_noautomute: false,
    we_fps: 30,
  },
  favorites: [],
  wallpapers: {},
  current: null,
  active_tab: "we",
}

function loadWpConfig(): WallpaperMenuConfig {
  const fallback = (): WallpaperMenuConfig => ({
    ...DEFAULT_WP_CONFIG,
    global: { ...DEFAULT_WP_CONFIG.global, we_manual_outputs: [] },
    favorites: [],
    wallpapers: {},
  })
  try {
    const file = Gio.File.new_for_path(CONFIG_FILE)
    if (!file.query_exists(null)) return fallback()
    const [ok, bytes] = file.load_contents(null)
    if (!ok || !bytes) return fallback()
    const text = new TextDecoder().decode(bytes)
    const parsed = JSON.parse(text)
    const g = parsed.global || {}
    return {
      global: {
        apply_matugen: typeof g.apply_matugen === "boolean" ? g.apply_matugen : DEFAULT_WP_CONFIG.global.apply_matugen,
        color_scheme: typeof g.color_scheme === "string" && (SCHEMES as readonly string[]).includes(g.color_scheme)
          ? g.color_scheme
          : DEFAULT_WP_CONFIG.global.color_scheme,
        sound_volume: typeof g.sound_volume === "number"
          ? Math.max(0, Math.min(100, Math.round(g.sound_volume)))
          : DEFAULT_WP_CONFIG.global.sound_volume,
        sound_muted: typeof g.sound_muted === "boolean" ? g.sound_muted : DEFAULT_WP_CONFIG.global.sound_muted,
        we_screens: typeof g.we_screens === "string" && (WE_SCREEN_MODES as readonly string[]).includes(g.we_screens)
          ? (g.we_screens as WeScreenMode)
          : DEFAULT_WP_CONFIG.global.we_screens,
        we_manual_outputs: Array.isArray(g.we_manual_outputs)
          ? g.we_manual_outputs.filter((x: unknown) => typeof x === "string")
          : [],
        we_scaling: typeof g.we_scaling === "string" && (WE_SCALING_MODES as readonly string[]).includes(g.we_scaling)
          ? (g.we_scaling as WeScalingMode)
          : DEFAULT_WP_CONFIG.global.we_scaling,
        we_clamp: typeof g.we_clamp === "string" && (WE_CLAMP_MODES as readonly string[]).includes(g.we_clamp)
          ? (g.we_clamp as WeClampMode)
          : DEFAULT_WP_CONFIG.global.we_clamp,
        we_noautomute: typeof g.we_noautomute === "boolean" ? g.we_noautomute : DEFAULT_WP_CONFIG.global.we_noautomute,
        we_fps: typeof g.we_fps === "number"
          ? Math.max(0, Math.min(240, Math.round(g.we_fps)))
          : DEFAULT_WP_CONFIG.global.we_fps,
      },
      favorites: Array.isArray(parsed.favorites) ? parsed.favorites.filter((x: unknown) => typeof x === "string") : [],
      wallpapers: parsed.wallpapers && typeof parsed.wallpapers === "object" ? parsed.wallpapers : {},
      current: typeof parsed.current === "string" ? parsed.current : null,
      active_tab: parsed.active_tab === "static" ? "static" : "we",
    }
  } catch (e) {
    console.error("[WallpaperMenu] Failed to load config:", e)
    return fallback()
  }
}

function saveWpConfig(cfg: WallpaperMenuConfig) {
  try {
    GLib.mkdir_with_parents(CONFIG_DIR, 0o755)
    const file = Gio.File.new_for_path(CONFIG_FILE)
    const data = JSON.stringify(cfg, null, 2)
    file.replace_contents(
      new TextEncoder().encode(data),
      null,
      false,
      Gio.FileCreateFlags.REPLACE_DESTINATION,
      null
    )
  } catch (e) {
    console.error("[WallpaperMenu] Failed to save config:", e)
  }
}

function getThumbPath(fullPath: string): string | null {
  const hash = GLib.compute_checksum_for_string(GLib.ChecksumType.SHA256, fullPath, -1)
  if (!hash) return null
  return `${THUMB_DIR}/${hash.slice(0, 12)}.png`
}

function enumerateWeItems(): WallpaperItem[] {
  const items: WallpaperItem[] = []
  try {
    const dir = Gio.File.new_for_path(WE_DIR)
    if (!dir.query_exists(null)) return items
    const enumerator = dir.enumerate_children("standard::name,standard::type", Gio.FileQueryInfoFlags.NONE, null)
    let info: Gio.FileInfo | null
    while ((info = enumerator.next_file(null)) !== null) {
      if (info.get_file_type() !== Gio.FileType.DIRECTORY) continue
      const id = info.get_name()
      const itemDir = `${WE_DIR}/${id}`
      const previewPath = `${itemDir}/preview.jpg`
      if (!Gio.File.new_for_path(previewPath).query_exists(null)) continue
      let title = id
      try {
        const projFile = Gio.File.new_for_path(`${itemDir}/project.json`)
        if (projFile.query_exists(null)) {
          const [ok, bytes] = projFile.load_contents(null)
          if (ok && bytes) {
            const proj = JSON.parse(new TextDecoder().decode(bytes))
            if (typeof proj.title === "string" && proj.title.trim()) {
              title = proj.title.trim()
            }
          }
        }
      } catch (_e) {
        // ignore invalid project.json
      }
      items.push({ key: id, title, previewPath, kind: "we", dirPath: itemDir })
    }
    enumerator.close(null)
  } catch (e) {
    console.error("[WallpaperMenu] Failed to enumerate WE items:", e)
  }
  return items
}

function enumerateStaticItems(): WallpaperItem[] {
  const items: WallpaperItem[] = []
  for (const dirPath of STATIC_DIRS) {
    try {
      const dir = Gio.File.new_for_path(dirPath)
      if (!dir.query_exists(null)) continue
      const enumerator = dir.enumerate_children("standard::name,standard::type", Gio.FileQueryInfoFlags.NONE, null)
      let info: Gio.FileInfo | null
      while ((info = enumerator.next_file(null)) !== null) {
        if (info.get_file_type() !== Gio.FileType.REGULAR) continue
        const name = info.get_name()
        const lower = name.toLowerCase()
        if (!STATIC_EXTS.some(ext => lower.endsWith(ext))) continue
        const fullPath = `${dirPath}/${name}`
        items.push({ key: fullPath, title: name, previewPath: fullPath, kind: "static" })
      }
      enumerator.close(null)
    } catch (e) {
      console.error(`[WallpaperMenu] Failed to enumerate ${dirPath}:`, e)
    }
  }
  return items
}

function getAvailableOutputs(): string[] {
  const result: string[] = []
  try {
    const monitors = app.get_monitors()
    for (const mon of monitors) {
      const conn = (mon as any).get_connector?.() || mon.get_description?.()
      if (typeof conn === "string" && /^[A-Za-z0-9_-]+$/.test(conn) && !result.includes(conn)) {
        result.push(conn)
      }
    }
  } catch (_e) {
    // ignore
  }
  return result
}

function getStarIconPath(isFav: boolean): string {
  const preferred = isFav ? STAR_FILLED_PATH : STAR_OUTLINE_PATH
  if (Gio.File.new_for_path(preferred).query_exists(null)) return preferred
  const alt = `${GLib.get_home_dir()}/.config/ags/assets/${isFav ? "star.svg" : "star-outline.svg"}`
  if (Gio.File.new_for_path(alt).query_exists(null)) return alt
  return preferred
}

// Detached WE launcher:
// 1) Stops previous instance tracked in pidfile (SIGTERM -> wait 3s -> SIGKILL)
// 2) Fallback: stops any remaining WE instance EXCEPT this wrapper itself
//    (the wrapper's own cmdline contains the binary name as an argument, so a
//    bare `pkill -f` would SIGTERM the wrapper before it can exec WE)
// 3) Writes its own PID to pidfile and execs linux-wallpaperengine, redirecting
//    stdout/stderr to logfile for diagnostics
const WE_WRAPPER_SCRIPT = `
pidfile="$1"
logfile="$2"
shift 2
mkdir -p "$(dirname "$pidfile")"
# 1) Stop previous tracked instance via pidfile (SIGTERM -> wait -> SIGKILL)
if [ -f "$pidfile" ]; then
  old_pid="$(cat "$pidfile" 2>/dev/null || true)"
  if [ -n "$old_pid" ] && kill -0 "$old_pid" 2>/dev/null; then
    kill -TERM "$old_pid" 2>/dev/null || true
    i=0
    while kill -0 "$old_pid" 2>/dev/null && [ $i -lt 30 ]; do
      sleep 0.1
      i=$((i+1))
    done
    if kill -0 "$old_pid" 2>/dev/null; then
      kill -KILL "$old_pid" 2>/dev/null || true
    fi
  fi
fi
# 2) Fallback: stop any remaining WE instance EXCEPT this script itself.
#    NOTE: the wrapper's own cmdline contains the binary name as an argument,
#    so a bare \`pkill -f\` would SIGTERM the wrapper before it can exec WE.
pids=""
for p in $(pgrep -f '[l]inux-wallpaperengine' 2>/dev/null); do
  [ "$p" = "$$" ] && continue
  pids="$pids $p"
done
if [ -n "$pids" ]; then
  kill -TERM $pids 2>/dev/null || true
  i=0
  still=""
  while [ $i -lt 20 ]; do
    still=""
    for p in $pids; do
      kill -0 "$p" 2>/dev/null && still="$still $p"
    done
    [ -z "$still" ] && break
    sleep 0.1
    i=$((i+1))
  done
  if [ -n "$still" ]; then
    kill -KILL $still 2>/dev/null || true
  fi
fi
echo $$ > "$pidfile"
exec nohup "$@" </dev/null >"$logfile" 2>&1
`.trim()

// Pidfile-based WE stopper for switching back to static wallpapers.
const WE_KILL_SCRIPT = `
pidfile="$1"
[ -f "$pidfile" ] || exit 0
old_pid="$(cat "$pidfile" 2>/dev/null || true)"
[ -n "$old_pid" ] || exit 0
if kill -0 "$old_pid" 2>/dev/null; then
  kill -TERM "$old_pid" 2>/dev/null || true
  i=0
  while kill -0 "$old_pid" 2>/dev/null && [ $i -lt 30 ]; do
    sleep 0.1
    i=$((i+1))
  done
  kill -0 "$old_pid" 2>/dev/null && kill -KILL "$old_pid" 2>/dev/null || true
fi
rm -f "$pidfile"
`.trim()

// Async thumbnail generator (non-blocking). Crops every source to a uniform
// CARD_WIDTH x THUMB_HEIGHT box (center gravity) so all cards look identical.
// Existing thumbs are kept only when their dimensions already match the target;
// stale ones are regenerated. Outputs lines: "<key>\t<thumb_path>\t<w>\t<h>"
const THUMB_BATCH_SCRIPT = `
thumb_dir="$1"
thumb_w="$2"
thumb_h="$3"
shift 3
command -v magick >/dev/null 2>&1 || exit 0
mkdir -p "$thumb_dir"
while [ "$#" -ge 2 ]; do
  key="$1"
  src="$2"
  shift 2
  [ -f "$src" ] || continue
  hash="$(printf '%s' "$src" | sha256sum | cut -c1-12)"
  dst="$thumb_dir/$hash.png"
  need=1
  if [ -f "$dst" ]; then
    dims="$(magick identify -format '%w %h' "$dst" 2>/dev/null || true)"
    w="\${dims%% *}"
    h="\${dims##* }"
    if [ "$w" = "$thumb_w" ] && [ "$h" = "$thumb_h" ]; then
      need=0
    fi
  fi
  if [ "$need" -eq 1 ]; then
    magick "$src" -strip -resize "\${thumb_w}x\${thumb_h}^" -gravity center -extent "\${thumb_w}x\${thumb_h}" "$dst" 2>/dev/null || continue
  fi
  printf '%s\\t%s\\t%s\\t%s\\n' "$key" "$dst" "$thumb_w" "$thumb_h"
done
`.trim()

export default function WallpaperMenu() {
  applyStyle(style)
  startMatugenCssWatcher()

  let win: Astal.Window
  let searchEntry: Gtk.Entry
  let customJsonEntry: Gtk.Entry | null = null
  let weFlowBox: Gtk.FlowBox | null = null
  let staticFlowBox: Gtk.FlowBox | null = null
  const itemByWidget = new WeakMap<Gtk.Widget, WallpaperItem>()
  let sessionMode = "dark"
  let sessionScheme: string | null = null
  let thumbJobRunning = false

  // Slider adjustments are created once and kept in sync with the config via
  // the effects below (a freshly-created Adjustment would otherwise show a
  // stale value after a config reload or when switching the selected item).
  const globalVolAdj = new Gtk.Adjustment({ lower: 0, upper: 100, stepIncrement: 1, value: 50 })
  const localVolAdj = new Gtk.Adjustment({ lower: 0, upper: 100, stepIncrement: 1, value: 50 })
  const weFpsAdj = new Gtk.Adjustment({ lower: 0, upper: 240, stepIncrement: 5, value: 30 })

  const initialCfg = loadWpConfig()
  const [wpConfig, setWpConfig] = createState<WallpaperMenuConfig>(initialCfg)
  const [activeTab, setActiveTab] = createState<"we" | "static">(initialCfg.active_tab)
  const [settingsTab, setSettingsTab] = createState<"global" | "local">("global")
  const [globalSettingsTab, setGlobalSettingsTab] = createState<"we" | "awww">("we")
  const [showSettings, setShowSettings] = createState<boolean>(false)
  const [weItems, setWeItems] = createState<WallpaperItem[]>(cachedWeItems ?? [])
  const [staticItems, setStaticItems] = createState<WallpaperItem[]>(cachedStaticItems ?? [])
  const [selectedKey, setSelectedKey] = createState<string | null>(initialCfg.current)
  const [searchQuery, setSearchQuery] = createState<string>("")
  const [thumbPaths, setThumbPaths] = createState<Record<string, string>>({})
  const [itemAspects, setItemAspects] = createState<Record<string, number>>({})
  const [availableOutputs, setAvailableOutputs] = createState<string[]>(getAvailableOutputs())

  // Keep sliders in sync with config
  createEffect(() => {
    const v = wpConfig().global.sound_volume
    if (Math.abs(globalVolAdj.get_value() - v) >= 1) globalVolAdj.set_value(v)
  })
  createEffect(() => {
    const v = wpConfig().global.we_fps
    if (Math.abs(weFpsAdj.get_value() - v) >= 1) weFpsAdj.set_value(v)
  })
  createEffect(() => {
    const key = selectedKey() ?? wpConfig().current
    const ov = key ? wpConfig().wallpapers[key] : undefined
    const eff = ov?.sound_volume ?? wpConfig().global.sound_volume
    if (Math.abs(localVolAdj.get_value() - eff) >= 1) localVolAdj.set_value(eff)
  })
  createEffect(() => {
    const key = selectedKey() ?? wpConfig().current
    const ov = key ? wpConfig().wallpapers[key] : undefined
    const path = ov?.custom_matugen_json ?? ""
    if (customJsonEntry && customJsonEntry.get_text() !== path) {
      customJsonEntry.set_text(path)
    }
  })

  const updateConfig = (updater: (prev: WallpaperMenuConfig) => WallpaperMenuConfig) => {
    const next = updater(wpConfig.peek())
    setWpConfig(next)
    saveWpConfig(next)
  }

  const switchTab = (tab: "we" | "static") => {
    setActiveTab(tab)
    if (wpConfig.peek().active_tab !== tab) {
      updateConfig(prev => ({ ...prev, active_tab: tab }))
    }
  }

  const generateThumbnailsAsync = (items: WallpaperItem[]) => {
    if (thumbJobRunning || items.length === 0) return

    // Immediately register any thumbnails that already exist on disk
    const existing: Record<string, string> = { ...thumbPaths.peek() }
    let existingChanged = false
    for (const item of items) {
      if (existing[item.key]) continue
      const tp = getThumbPath(item.previewPath)
      if (tp && Gio.File.new_for_path(tp).query_exists(null)) {
        existing[item.key] = tp
        existingChanged = true
      }
    }
    if (existingChanged) setThumbPaths(existing)

    // Pass all items so missing thumbs are generated and real dimensions are read
    const args: string[] = []
    for (const item of items) {
      args.push(item.key, item.previewPath)
    }

    thumbJobRunning = true
    execAsync(["bash", "-c", THUMB_BATCH_SCRIPT, "--", THUMB_DIR, String(CARD_WIDTH), String(THUMB_HEIGHT), ...args])
      .then((stdout) => {
        const nextThumbs: Record<string, string> = { ...thumbPaths.peek() }
        const nextAspects: Record<string, number> = { ...itemAspects.peek() }
        let changed = false
        for (const line of stdout.split("\n")) {
          if (!line.trim()) continue
          const parts = line.split("\t")
          if (parts.length < 4) continue
          const [key, dst, wStr, hStr] = parts
          if (dst && nextThumbs[key] !== dst) {
            nextThumbs[key] = dst
            changed = true
          }
          const w = Number(wStr)
          const h = Number(hStr)
          if (Number.isFinite(w) && Number.isFinite(h) && w > 0 && h > 0) {
            const aspect = Math.max(0.5, Math.min(3.5, w / h))
            if (nextAspects[key] !== aspect) {
              nextAspects[key] = aspect
              changed = true
            }
          }
        }
        if (changed) {
          setThumbPaths(nextThumbs)
          setItemAspects(nextAspects)
        }
      })
      .catch(e => console.error("[WallpaperMenu] Thumbnail generation failed:", e))
      .finally(() => {
        thumbJobRunning = false
      })
  }

  const refreshLists = (force = false) => {
    if (force || cachedWeItems === null) {
      cachedWeItems = enumerateWeItems()
      setWeItems(cachedWeItems)
    }
    if (force || cachedStaticItems === null) {
      cachedStaticItems = enumerateStaticItems()
      setStaticItems(cachedStaticItems)
    }
    generateThumbnailsAsync([...(cachedWeItems ?? []), ...(cachedStaticItems ?? [])])
  }

  // Preload both wallpaper lists on idle so the first open & tab switch are instant.
  GLib.idle_add(GLib.PRIORITY_DEFAULT_IDLE, () => {
    refreshLists(false)
    return GLib.SOURCE_REMOVE
  })

  const applyWallpaper = (item: WallpaperItem) => {
    const cfg = wpConfig.peek()
    const ov = cfg.wallpapers[item.key] || {
      color_scheme: null,
      sound_volume: null,
      sound_muted: null,
      custom_matugen_json: null,
    }
    const effectiveScheme = ov.color_scheme ?? sessionScheme ?? cfg.global.color_scheme
    const effectiveVolume = ov.sound_volume ?? cfg.global.sound_volume
    const effectiveMuted = ov.sound_muted ?? cfg.global.sound_muted

    updateConfig(prev => ({ ...prev, current: item.key, active_tab: item.kind }))

    if (item.kind === "we" && item.dirPath) {
      const outputs = getAvailableOutputs()
      const weArgs = ["linux-wallpaperengine"]
      const mode = cfg.global.we_screens

      // --scaling and --clamp are per-output flags applying to the preceding
      // --screen-root / --screen-span, so append them right after each --bg.
      const pushOutputFlags = () => {
        if (cfg.global.we_scaling !== "default") {
          weArgs.push("--scaling", cfg.global.we_scaling)
        }
        if (cfg.global.we_clamp !== "default") {
          weArgs.push("--clamp", cfg.global.we_clamp)
        }
      }

      if (mode === "span" && outputs.length > 0) {
        weArgs.push("--screen-span", outputs.join(","), "--bg", item.dirPath)
        pushOutputFlags()
      } else if (mode === "manual") {
        const selected = cfg.global.we_manual_outputs.filter(o => outputs.includes(o))
        const targets = selected.length > 0 ? selected : (outputs.length > 0 ? [outputs[0]] : [])
        if (targets.length > 0) {
          for (const out of targets) {
            weArgs.push("--screen-root", out, "--bg", item.dirPath)
            pushOutputFlags()
          }
        } else {
          weArgs.push("--bg", item.dirPath)
          pushOutputFlags()
        }
      } else {
        // default: "all"
        if (outputs.length > 0) {
          for (const out of outputs) {
            weArgs.push("--screen-root", out, "--bg", item.dirPath)
            pushOutputFlags()
          }
        } else {
          weArgs.push("--bg", item.dirPath)
          pushOutputFlags()
        }
      }

      if (effectiveMuted) {
        weArgs.push("--silent")
      } else {
        weArgs.push("--volume", String(Math.round(effectiveVolume)))
      }
      if (cfg.global.we_noautomute) {
        weArgs.push("--noautomute")
      }
      if (cfg.global.we_fps > 0) {
        weArgs.push("--fps", String(Math.round(cfg.global.we_fps)))
      }

      // Clear awww outputs to black without killing the daemon (otherwise
      // `awww img` fails until next login, since awww-daemon only starts via
      // Hyprland exec-once).
      execAsync(["awww", "clear", "000000ff"]).catch(() => {
        // awww-daemon may not be running
      })

      // Run detached via setsid so linux-wallpaperengine survives AGS and
      // reliably terminate the previous instance via pidfile + self-excluding pgrep fallback.
      subprocess([
        "setsid",
        "bash",
        "-c",
        WE_WRAPPER_SCRIPT,
        "--",
        WE_PID_FILE,
        WE_LOG_FILE,
        ...weArgs,
      ])
    } else {
      // Stop running WE instance so its layer surface does not cover the updated awww wallpaper.
      subprocess(["bash", "-c", WE_KILL_SCRIPT, "--", WE_PID_FILE])
      execAsync(["awww", "img", item.key, "--transition-step", "10", "--transition-fps", "30", "--transition-type", "any"])
        .catch(e => console.error("[WallpaperMenu] awww failed:", e))
    }

    if (cfg.global.apply_matugen) {
      const runMatugenImage = () =>
        execAsync([
          "matugen",
          "image",
          item.previewPath,
          "-m",
          sessionMode,
          "--source-color-index",
          "0",
          "-t",
          `scheme-${effectiveScheme}`,
        ]).catch(e => console.error("[WallpaperMenu] matugen failed:", e))

      const customJsonPath = ov.custom_matugen_json?.trim() || null
      if (customJsonPath) {
        if (Gio.File.new_for_path(customJsonPath).query_exists(null)) {
          execAsync([
            "matugen",
            "json",
            customJsonPath,
            "-m",
            sessionMode,
            "-t",
            `scheme-${effectiveScheme}`,
          ]).catch(e => console.error("[WallpaperMenu] matugen json failed:", e))
        } else {
          console.warn(`[WallpaperMenu] Custom matugen JSON not found: ${customJsonPath}; falling back to matugen image`)
          runMatugenImage()
        }
      } else {
        runMatugenImage()
      }
    }
  }

  const sortFlowBox = (childA: Gtk.FlowBoxChild, childB: Gtk.FlowBoxChild): number => {
    const wA = childA.get_child()
    const wB = childB.get_child()
    const a = wA ? itemByWidget.get(wA) : undefined
    const b = wB ? itemByWidget.get(wB) : undefined
    if (!a && !b) return 0
    if (!a) return 1
    if (!b) return -1
    const favs = new Set(wpConfig.peek().favorites)
    const fa = favs.has(a.key) ? 0 : 1
    const fb = favs.has(b.key) ? 0 : 1
    if (fa !== fb) return fa - fb
    return a.title.localeCompare(b.title)
  }

  const filterFlowBox = (child: Gtk.FlowBoxChild): boolean => {
    const q = searchQuery.peek().trim().toLowerCase()
    if (!q) return true
    const w = child.get_child()
    const item = w ? itemByWidget.get(w) : undefined
    return item ? item.title.toLowerCase().includes(q) : false
  }

  const invalidateFlowBoxesSort = () => {
    weFlowBox?.invalidate_sort()
    staticFlowBox?.invalidate_sort()
  }

  const invalidateFlowBoxesFilter = () => {
    weFlowBox?.invalidate_filter()
    staticFlowBox?.invalidate_filter()
  }

  // Keep native FlowBox sorting/filtering in sync without reordering <For> children
  createEffect(() => {
    wpConfig().favorites
    invalidateFlowBoxesSort()
  })
  createEffect(() => {
    searchQuery()
    invalidateFlowBoxesFilter()
  })

  const selectedItem = createComputed(() => {
    const key = selectedKey() ?? wpConfig().current
    if (!key) return null
    return weItems().find(i => i.key === key) ?? staticItems().find(i => i.key === key) ?? null
  })

  const toggleFavorite = (key: string) => {
    updateConfig(prev => {
      const exists = prev.favorites.includes(key)
      const favorites = exists ? prev.favorites.filter(k => k !== key) : [...prev.favorites, key]
      return { ...prev, favorites }
    })
  }

  const toggleManualOutput = (out: string, checked: boolean) => {
    updateConfig(prev => {
      const cur = prev.global.we_manual_outputs
      const next = checked
        ? (cur.includes(out) ? cur : [...cur, out])
        : cur.filter(x => x !== out)
      return { ...prev, global: { ...prev.global, we_manual_outputs: next } }
    })
  }

  const onKey = (_e: Gtk.EventControllerKey, keyval: number) => {
    if (keyval === Gdk.KEY_Escape) {
      if (searchQuery.peek().trim().length > 0) {
        searchEntry.set_text("")
        return true
      }
      win.visible = false
      return true
    }
  }

  const geom = app.get_monitors()[0]?.get_geometry()
  const winWidth = geom ? Math.round(geom.width * 0.72) : 1280
  const winHeight = geom ? Math.round(geom.height * 0.72) : 720

  const localSchemeOptions = ["Auto (inherit global)", ...SCHEMES]

  const renderGridItem = (item: WallpaperItem) => {
    const isSelected = createComputed(() => wpConfig().current === item.key || selectedKey() === item.key)
    const isFav = createComputed(() => wpConfig().favorites.includes(item.key))
    const displayFile = createComputed(() => {
      const path = thumbPaths()[item.key]
      // No thumb yet -> null (Gtk.Picture renders an empty box of the requested
      // size) instead of the full-size original, which would break card uniformity.
      return path ? Gio.File.new_for_path(path) : null
    })

    return (
      <box
        $={(ref) => itemByWidget.set(ref, item)}
        orientation={Gtk.Orientation.VERTICAL}
        class={createComputed(() => `wallpaper-item ${isSelected() ? "selected" : ""}`)}
        halign={Gtk.Align.START}
        valign={Gtk.Align.START}
        hexpand={false}
        vexpand={false}
        widthRequest={CARD_WIDTH + 8}
      >
        <Gtk.Overlay>
          <button
            class="wallpaper-preview-btn"
            onClicked={() => {
              setSelectedKey(item.key)
              applyWallpaper(item)
            }}
          >
            <Gtk.Picture
              file={displayFile}
              contentFit={Gtk.ContentFit.COVER}
              canShrink
              widthRequest={CARD_WIDTH}
              heightRequest={THUMB_HEIGHT}
              class="wallpaper-preview"
            />
          </button>
          <button
            $type="overlay"
            class="wallpaper-star-btn"
            halign={Gtk.Align.END}
            valign={Gtk.Align.START}
            onClicked={() => toggleFavorite(item.key)}
          >
            <image
              file={createComputed(() => getStarIconPath(isFav()))}
              pixelSize={16}
            />
          </button>
        </Gtk.Overlay>
        <label
          label={item.title}
          class="wallpaper-title"
          maxWidthChars={Math.max(12, Math.floor((THUMB_HEIGHT * DEFAULT_ASPECT) / 9))}
          ellipsize={3}
          halign={Gtk.Align.START}
        />
      </box>
    )
  }

  return (
    <window
      $={(ref) => {
        win = ref
        ;(ref as any).openWith = (scheme?: string, mode?: string) => {
          if (scheme && (SCHEMES as readonly string[]).includes(scheme)) {
            sessionScheme = scheme
          }
          if (mode === "dark" || mode === "light") {
            sessionMode = mode
          }
        }
      }}
      name="wallpaper-menu"
      class="wallpaper-menu-window"
      namespace="wallpaper-menu"
      exclusivity={Astal.Exclusivity.IGNORE}
      layer={Astal.Layer.OVERLAY}
      keymode={Astal.Keymode.ON_DEMAND}
      onNotifyVisible={({ visible }) => {
        if (visible) {
          const cfg = loadWpConfig()
          setWpConfig(cfg)
          setActiveTab(cfg.active_tab)
          setSelectedKey(cfg.current)
          setAvailableOutputs(getAvailableOutputs())
          refreshLists(false)
        } else {
          searchEntry?.set_text("")
        }
      }}
    >
      <Gtk.EventControllerKey onKeyPressed={onKey} />
      <AttachedPanel
        anchor="none"
        className="wallpaper-menu-card"
        bordered
        widthRequest={winWidth}
        heightRequest={winHeight}
      >
        {/* Top Navigation Tabs + Search */}
        <box orientation={Gtk.Orientation.HORIZONTAL} spacing={8} class="wallpaper-tabs">
          <button
            class={createComputed(() => `wallpaper-tab ${activeTab() === "we" ? "active" : ""}`)}
            onClicked={() => switchTab("we")}
          >
            <label label="Wallpaper Engine" />
          </button>
          <button
            class={createComputed(() => `wallpaper-tab ${activeTab() === "static" ? "active" : ""}`)}
            onClicked={() => switchTab("static")}
          >
            <label label="Static (awww)" />
          </button>
          <SearchBar
            className="wallpaper-search"
            placeholderText="Search..."
            onRef={(ref) => (searchEntry = ref)}
            onTextChanged={(text) => setSearchQuery(text)}
          />
          <box hexpand />
          <button
            class={createComputed(() => `wallpaper-tab wallpaper-settings-toggle ${showSettings() ? "active" : ""}`)}
            onClicked={() => setShowSettings(!showSettings.peek())}
          >
            <label label={createComputed(() => (showSettings() ? "Hide settings" : "Show settings"))} />
          </button>
          <button onClicked={() => (win.visible = false)}>
            <image iconName="window-close-symbolic" />
          </button>
        </box>

        {/* Main Content: Cached Grids + Collapsible Settings Sidebar */}
        <box orientation={Gtk.Orientation.HORIZONTAL} spacing={16} vexpand hexpand>
          <box orientation={Gtk.Orientation.VERTICAL} vexpand hexpand>
            <Gtk.ScrolledWindow
              vexpand
              hexpand
              visible={createComputed(() => activeTab() === "we")}
            >
              <Gtk.FlowBox
                $={(ref) => {
                  weFlowBox = ref
                  ref.set_sort_func(sortFlowBox)
                  ref.set_filter_func(filterFlowBox)
                }}
                class="wallpaper-grid"
                selectionMode={Gtk.SelectionMode.NONE}
                columnSpacing={10}
                rowSpacing={10}
                minChildrenPerLine={1}
                maxChildrenPerLine={12}
              >
                <For each={weItems} id={(item) => item.key}>
                  {renderGridItem}
                </For>
              </Gtk.FlowBox>
            </Gtk.ScrolledWindow>

            <Gtk.ScrolledWindow
              vexpand
              hexpand
              visible={createComputed(() => activeTab() === "static")}
            >
              <Gtk.FlowBox
                $={(ref) => {
                  staticFlowBox = ref
                  ref.set_sort_func(sortFlowBox)
                  ref.set_filter_func(filterFlowBox)
                }}
                class="wallpaper-grid"
                selectionMode={Gtk.SelectionMode.NONE}
                columnSpacing={10}
                rowSpacing={10}
                minChildrenPerLine={1}
                maxChildrenPerLine={12}
              >
                <For each={staticItems} id={(item) => item.key}>
                  {renderGridItem}
                </For>
              </Gtk.FlowBox>
            </Gtk.ScrolledWindow>
          </box>

          {/* Right Settings Panel (collapsed by default) */}
          <box
            orientation={Gtk.Orientation.VERTICAL}
            spacing={10}
            class="wallpaper-settings-panel"
            visible={showSettings}
          >
            <box orientation={Gtk.Orientation.HORIZONTAL} spacing={6}>
              <button
                class={createComputed(() => `wallpaper-tab ${settingsTab() === "global" ? "active" : ""}`)}
                hexpand
                onClicked={() => setSettingsTab("global")}
              >
                <label label="Global" />
              </button>
              <button
                class={createComputed(() => `wallpaper-tab ${settingsTab() === "local" ? "active" : ""}`)}
                hexpand
                onClicked={() => setSettingsTab("local")}
              >
                <label label="Local" />
              </button>
            </box>

            {/* GLOBAL TAB */}
            <box
              orientation={Gtk.Orientation.VERTICAL}
              spacing={10}
              visible={createComputed(() => settingsTab() === "global")}
            >
              <box orientation={Gtk.Orientation.HORIZONTAL} spacing={6}>
                <button
                  class={createComputed(() => `wallpaper-tab ${globalSettingsTab() === "we" ? "active" : ""}`)}
                  hexpand
                  onClicked={() => setGlobalSettingsTab("we")}
                >
                  <label label="WE settings" />
                </button>
                <button
                  class={createComputed(() => `wallpaper-tab ${globalSettingsTab() === "awww" ? "active" : ""}`)}
                  hexpand
                  onClicked={() => setGlobalSettingsTab("awww")}
                >
                  <label label="Awww settings" />
                </button>
              </box>

              {/* Shared global settings (shown in both WE & Awww subtabs) */}
              <box orientation={Gtk.Orientation.HORIZONTAL} spacing={8}>
                <label label="Apply matugen" hexpand xalign={0} />
                <Gtk.Switch
                  active={createComputed(() => wpConfig().global.apply_matugen)}
                  onNotifyActive={({ active }) => {
                    if (active !== wpConfig.peek().global.apply_matugen) {
                      updateConfig(prev => ({
                        ...prev,
                        global: { ...prev.global, apply_matugen: active },
                      }))
                    }
                  }}
                />
              </box>

              <label label="Color scheme" class="wallpaper-section-title" xalign={0} />
              <Gtk.DropDown
                model={Gtk.StringList.new([...SCHEMES])}
                selected={createComputed(() => Math.max(0, SCHEMES.indexOf(wpConfig().global.color_scheme as any)))}
                onNotifySelected={({ selected }) => {
                  const scheme = SCHEMES[selected]
                  if (scheme && scheme !== wpConfig.peek().global.color_scheme) {
                    updateConfig(prev => ({
                      ...prev,
                      global: { ...prev.global, color_scheme: scheme },
                    }))
                  }
                }}
              />

              {/* WE-only global settings */}
              <box
                orientation={Gtk.Orientation.VERTICAL}
                spacing={10}
                visible={createComputed(() => globalSettingsTab() === "we")}
              >
                <label label="WE Monitors" class="wallpaper-section-title" xalign={0} />
                <Gtk.DropDown
                  model={Gtk.StringList.new([...WE_SCREEN_MODES])}
                  selected={createComputed(() => Math.max(0, WE_SCREEN_MODES.indexOf(wpConfig().global.we_screens)))}
                  onNotifySelected={({ selected }) => {
                    const mode = WE_SCREEN_MODES[selected]
                    if (mode && mode !== wpConfig.peek().global.we_screens) {
                      updateConfig(prev => ({
                        ...prev,
                        global: { ...prev.global, we_screens: mode },
                      }))
                    }
                  }}
                />
                <box
                  orientation={Gtk.Orientation.VERTICAL}
                  spacing={4}
                  visible={createComputed(() => wpConfig().global.we_screens === "manual")}
                >
                  <For each={availableOutputs} id={(out) => out}>
                    {(out) => (
                      <Gtk.CheckButton
                        label={out}
                        active={createComputed(() => wpConfig().global.we_manual_outputs.includes(out))}
                        onToggled={(self) => toggleManualOutput(out, self.get_active())}
                      />
                    )}
                  </For>
                </box>

                <label label="WE scaling" class="wallpaper-section-title" xalign={0} />
                <Gtk.DropDown
                  model={Gtk.StringList.new([...WE_SCALING_MODES])}
                  selected={createComputed(() => Math.max(0, WE_SCALING_MODES.indexOf(wpConfig().global.we_scaling)))}
                  onNotifySelected={({ selected }) => {
                    const mode = WE_SCALING_MODES[selected]
                    if (mode && mode !== wpConfig.peek().global.we_scaling) {
                      updateConfig(prev => ({
                        ...prev,
                        global: { ...prev.global, we_scaling: mode },
                      }))
                    }
                  }}
                />

                <label label="WE clamp" class="wallpaper-section-title" xalign={0} />
                <Gtk.DropDown
                  model={Gtk.StringList.new([...WE_CLAMP_MODES])}
                  selected={createComputed(() => Math.max(0, WE_CLAMP_MODES.indexOf(wpConfig().global.we_clamp)))}
                  onNotifySelected={({ selected }) => {
                    const mode = WE_CLAMP_MODES[selected]
                    if (mode && mode !== wpConfig.peek().global.we_clamp) {
                      updateConfig(prev => ({
                        ...prev,
                        global: { ...prev.global, we_clamp: mode },
                      }))
                    }
                  }}
                />

                <label label="WE Sound volume" class="wallpaper-section-title" xalign={0} />
                <Gtk.Scale
                  hexpand
                  drawValue
                  valuePos={Gtk.PositionType.RIGHT}
                  adjustment={globalVolAdj}
                  onValueChanged={(self) => {
                    const val = Math.round(self.get_value())
                    if (val !== wpConfig.peek().global.sound_volume) {
                      updateConfig(prev => ({
                        ...prev,
                        global: { ...prev.global, sound_volume: val },
                      }))
                    }
                  }}
                />

                <box orientation={Gtk.Orientation.HORIZONTAL} spacing={8}>
                  <label label="WE Muted" hexpand xalign={0} />
                  <Gtk.Switch
                    active={createComputed(() => wpConfig().global.sound_muted)}
                    onNotifyActive={({ active }) => {
                      if (active !== wpConfig.peek().global.sound_muted) {
                        updateConfig(prev => ({
                          ...prev,
                          global: { ...prev.global, sound_muted: active },
                        }))
                      }
                    }}
                  />
                </box>

                <box orientation={Gtk.Orientation.HORIZONTAL} spacing={8}>
                  <label label="WE No automute" hexpand xalign={0} />
                  <Gtk.Switch
                    active={createComputed(() => wpConfig().global.we_noautomute)}
                    onNotifyActive={({ active }) => {
                      if (active !== wpConfig.peek().global.we_noautomute) {
                        updateConfig(prev => ({
                          ...prev,
                          global: { ...prev.global, we_noautomute: active },
                        }))
                      }
                    }}
                  />
                </box>

                <label label="WE FPS (0 = default)" class="wallpaper-section-title" xalign={0} />
                <Gtk.Scale
                  hexpand
                  drawValue
                  valuePos={Gtk.PositionType.RIGHT}
                  adjustment={weFpsAdj}
                  onValueChanged={(self) => {
                    const val = Math.round(self.get_value())
                    if (val !== wpConfig.peek().global.we_fps) {
                      updateConfig(prev => ({
                        ...prev,
                        global: { ...prev.global, we_fps: val },
                      }))
                    }
                  }}
                />
              </box>

              {/* Awww-only note */}
              <box
                orientation={Gtk.Orientation.VERTICAL}
                spacing={6}
                visible={createComputed(() => globalSettingsTab() === "awww")}
              >
                <label
                  label="Static wallpapers use awww with matugen theming above."
                  class="wallpaper-hint"
                  xalign={0}
                  wrap
                />
              </box>
            </box>

            {/* LOCAL TAB */}
            <box
              orientation={Gtk.Orientation.VERTICAL}
              spacing={10}
              visible={createComputed(() => settingsTab() === "local")}
            >
              <label
                label={createComputed(() => selectedItem()?.title ?? "No wallpaper selected")}
                class="wallpaper-section-title"
                xalign={0}
                wrap
              />
              <label
                label={createComputed(() => selectedItem()?.key ?? "")}
                class="wallpaper-hint"
                xalign={0}
                wrap
              />

              <label
                label="Color scheme override"
                class="wallpaper-section-title"
                xalign={0}
                visible={createComputed(() => selectedItem() !== null)}
              />
              <Gtk.DropDown
                visible={createComputed(() => selectedItem() !== null)}
                model={Gtk.StringList.new(localSchemeOptions)}
                selected={createComputed(() => {
                  const key = selectedKey() ?? wpConfig().current
                  const ov = key ? wpConfig().wallpapers[key] : undefined
                  if (!ov || ov.color_scheme === null) return 0
                  const idx = SCHEMES.indexOf(ov.color_scheme as any)
                  return idx >= 0 ? idx + 1 : 0
                })}
                onNotifySelected={({ selected }) => {
                  const key = selectedKey() ?? wpConfig.peek().current
                  if (!key) return
                  const nextScheme = selected === 0 ? null : (SCHEMES[selected - 1] ?? null)
                  updateConfig(prev => {
                    const existing = prev.wallpapers[key] || { color_scheme: null, sound_volume: null, sound_muted: null, custom_matugen_json: null }
                    if (existing.color_scheme === nextScheme) return prev
                    return {
                      ...prev,
                      wallpapers: {
                        ...prev.wallpapers,
                        [key]: { ...existing, color_scheme: nextScheme },
                      },
                    }
                  })
                }}
              />

              <label
                label="Custom matugen JSON"
                class="wallpaper-section-title"
                xalign={0}
                visible={createComputed(() => selectedItem() !== null)}
              />
              <Gtk.Entry
                $={(ref) => {
                  customJsonEntry = ref
                  const key = selectedKey() ?? wpConfig.peek().current
                  const ov = key ? wpConfig.peek().wallpapers[key] : undefined
                  ref.set_text(ov?.custom_matugen_json ?? "")
                }}
                visible={createComputed(() => selectedItem() !== null)}
                hexpand
                placeholderText="Custom matugen JSON path (optional)"
                onNotifyText={(self) => {
                  const key = selectedKey() ?? wpConfig.peek().current
                  if (!key) return
                  const raw = self.get_text().trim()
                  const nextPath = raw.length > 0 ? raw : null
                  updateConfig(prev => {
                    const existing = prev.wallpapers[key] || {
                      color_scheme: null,
                      sound_volume: null,
                      sound_muted: null,
                      custom_matugen_json: null,
                    }
                    if ((existing.custom_matugen_json ?? null) === nextPath) return prev
                    return {
                      ...prev,
                      wallpapers: {
                        ...prev.wallpapers,
                        [key]: { ...existing, custom_matugen_json: nextPath },
                      },
                    }
                  })
                }}
              />

              {/* WE-only local overrides */}
              <box
                orientation={Gtk.Orientation.VERTICAL}
                spacing={10}
                visible={createComputed(() => selectedItem()?.kind === "we")}
              >
                <label label="WE Sound volume override" class="wallpaper-section-title" xalign={0} />
                <Gtk.Scale
                  hexpand
                  drawValue
                  valuePos={Gtk.PositionType.RIGHT}
                  adjustment={localVolAdj}
                  onValueChanged={(self) => {
                    const key = selectedKey() ?? wpConfig.peek().current
                    if (!key) return
                    const val = Math.round(self.get_value())
                    updateConfig(prev => {
                      const existing = prev.wallpapers[key] || { color_scheme: null, sound_volume: null, sound_muted: null, custom_matugen_json: null }
                      return {
                        ...prev,
                        wallpapers: {
                          ...prev.wallpapers,
                          [key]: { ...existing, sound_volume: val },
                        },
                      }
                    })
                  }}
                />

                <box orientation={Gtk.Orientation.HORIZONTAL} spacing={8}>
                  <label label="WE Muted override" hexpand xalign={0} />
                  <Gtk.Switch
                    active={createComputed(() => {
                      const key = selectedKey() ?? wpConfig().current
                      const ov = key ? wpConfig().wallpapers[key] : undefined
                      return ov?.sound_muted ?? wpConfig().global.sound_muted
                    })}
                    onNotifyActive={({ active }) => {
                      const key = selectedKey() ?? wpConfig.peek().current
                      if (!key) return
                      updateConfig(prev => {
                        const existing = prev.wallpapers[key] || { color_scheme: null, sound_volume: null, sound_muted: null, custom_matugen_json: null }
                        if (existing.sound_muted === active) return prev
                        return {
                          ...prev,
                          wallpapers: {
                            ...prev.wallpapers,
                            [key]: { ...existing, sound_muted: active },
                          },
                        }
                      })
                    }}
                  />
                </box>
              </box>

              <label
                label="Static wallpaper (awww) — no audio overrides."
                class="wallpaper-hint"
                xalign={0}
                wrap
                visible={createComputed(() => selectedItem()?.kind === "static")}
              />
            </box>
          </box>
        </box>
      </AttachedPanel>
    </window>
  )
}
