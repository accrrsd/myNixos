import { createState, createEffect } from "ags"
import { readFile, monitorFile } from "ags/file"
import { exec } from "ags/process"
import { Gdk, Gtk } from "ags/gtk4"
import Cairo from "cairo"
import GLib from "gi://GLib"
import Gio from "gi://Gio"
import app from "ags/gtk4/app"

try {
  const display = Gdk.Display.get_default()
  if (display) {
    const theme = Gtk.IconTheme.get_for_display(display)
    theme.add_search_path(`${GLib.get_home_dir()}/.config/ags/assets`)
    theme.add_search_path(`${GLib.get_home_dir()}/.config/ags/src/assets`)
  }
} catch (e) {
  console.error("[settingsParser] Failed to add icon search path:", e)
}

export interface GapsOut {
  top: number
  right: number
  bottom: number
  left: number
}

export interface CommandConfig {
  type: "calc" | "time" | "launch"
  exec?: string
  icon?: string
  name?: string
}

export interface FancySettings {
  speed: number
  fold_type: "sequential" | "simultaneous" | "simultaneous-debounce"
  transition_duration?: number | null
}

export interface LauncherConfig {
  gaps_proportion: number
  "launcher.font": string
  "launcher.icon_size_multiplayer": number
  height_mode: "fancy" | "full"
  fancy_settings: FancySettings
  commands: Record<string, CommandConfig>
}

export interface NotificationsConfig {
  corner: "top-left" | "top-right" | "bottom-left" | "bottom-right"
  mode: "monolithic" | "single"
  timeout: number
  collapsed_by_default: boolean
  summary_max_length: number
  monolithic_spacing: number
  icon_size: number
  dismiss_policy: "all" | "one" | "none"
  expand_on_hover: boolean
  sound_enabled: boolean
  sound_file: string
  sound_volume: number
}

export interface TimeOsdConfig {
  auto_hide_timeout: number
  above_windows: boolean
}

export interface AppearanceConfig {
  opacity: number
  border_opacity: number
  follow_system: boolean
}

export interface AppConfig {
  app_launcher: LauncherConfig
  notifications: NotificationsConfig
  time_osd: TimeOsdConfig
  appearance: AppearanceConfig
}

const configPath = `${GLib.get_home_dir()}/.config/ags-settings.json`

export const DEFAULT_CONFIG: AppConfig = {
  app_launcher: {
    gaps_proportion: 0.33,
    "launcher.font": "14pt Hack Nerd Font, sans-serif",
    "launcher.icon_size_multiplayer": 1.25,
    height_mode: "full",
    fancy_settings: {
      speed: 0.05,
      fold_type: "simultaneous-debounce",
      transition_duration: null
    },
    commands: {
      calc: {
        type: "calc",
        name: "Calculator",
        icon: "accessories-calculator"
      },
      c: {
        type: "launch",
        exec: "ags request clipboard",
        name: "Clipboard",
        icon: "edit-paste"
      },
      e: {
        type: "launch",
        exec: "ags request emoji",
        name: "Emoji",
        icon: "face-smile"
      },
      ym: {
        type: "launch",
        exec: "xdg-open https://music.yandex.ru",
        name: "Yandex Music",
        icon: "applications-internet"
      },
      w: {
        type: "launch",
        exec: "select-wallpaper",
        name: "Wallpaper Selector",
        icon: "background"
      },
      misc: {
        type: "launch",
        exec: "ags request misc",
        name: "Display & Sound",
        icon: "preferences-desktop-display"
      },
      tray: {
        type: "launch",
        exec: "ags request tray",
        name: "Tray",
        icon: "preferences-system"
      },
      m: {
        type: "launch",
        exec: "ags request music {urlargs}",
        name: "Music Player",
        icon: "applications-multimedia"
      },
      n: {
        type: "launch",
        exec: "ags request notes {urlargs}",
        name: "Notes",
        icon: "document-edit"
      }
    }
  },
  notifications: {
    corner: "top-right",
    mode: "single",
    timeout: 10000,
    collapsed_by_default: true,
    summary_max_length: 50,
    monolithic_spacing: 6,
    icon_size: 44,
    dismiss_policy: "all",
    expand_on_hover: true,
    sound_enabled: true,
    sound_file: "",
    sound_volume: 1.0
  },
  time_osd: {
    auto_hide_timeout: 0,
    above_windows: false
  },
  appearance: {
    opacity: 0.92,
    border_opacity: 0.8,
    follow_system: true
  }
}

function loadConfig(): AppConfig {
  try {
    const file = Gio.File.new_for_path(configPath)
    if (file.query_exists(null)) {
      const content = readFile(file)
      const parsed = JSON.parse(content)
      const parsedLauncher = parsed.app_launcher || {}
      const parsedFancy = parsedLauncher.fancy_settings || {}
      const fancy_settings: FancySettings = {
        speed: typeof parsedFancy.speed === "number" ? parsedFancy.speed : DEFAULT_CONFIG.app_launcher.fancy_settings.speed,
        fold_type: typeof parsedFancy.fold_type === "string" && ["sequential", "simultaneous", "simultaneous-debounce"].includes(parsedFancy.fold_type)
          ? parsedFancy.fold_type as any
          : DEFAULT_CONFIG.app_launcher.fancy_settings.fold_type,
        transition_duration: typeof parsedFancy.transition_duration === "number" ? parsedFancy.transition_duration : null
      }

      const parsedNotifs = parsed.notifications || {}
      const notifications: NotificationsConfig = {
        corner: typeof parsedNotifs.corner === "string" && ["top-left", "top-right", "bottom-left", "bottom-right"].includes(parsedNotifs.corner)
          ? parsedNotifs.corner as any
          : DEFAULT_CONFIG.notifications.corner,
        mode: typeof parsedNotifs.mode === "string" && ["monolithic", "single"].includes(parsedNotifs.mode)
          ? parsedNotifs.mode as any
          : DEFAULT_CONFIG.notifications.mode,
        timeout: typeof parsedNotifs.timeout === "number" ? parsedNotifs.timeout : DEFAULT_CONFIG.notifications.timeout,
        collapsed_by_default: typeof parsedNotifs.collapsed_by_default === "boolean"
          ? parsedNotifs.collapsed_by_default
          : DEFAULT_CONFIG.notifications.collapsed_by_default,
        summary_max_length: typeof parsedNotifs.summary_max_length === "number"
          ? parsedNotifs.summary_max_length
          : DEFAULT_CONFIG.notifications.summary_max_length,
        monolithic_spacing: typeof parsedNotifs.monolithic_spacing === "number"
          ? parsedNotifs.monolithic_spacing
          : DEFAULT_CONFIG.notifications.monolithic_spacing,
        icon_size: typeof parsedNotifs.icon_size === "number"
          ? parsedNotifs.icon_size
          : DEFAULT_CONFIG.notifications.icon_size,
        dismiss_policy: typeof parsedNotifs.dismiss_policy === "string" && ["all", "one", "none"].includes(parsedNotifs.dismiss_policy)
          ? parsedNotifs.dismiss_policy as any
          : DEFAULT_CONFIG.notifications.dismiss_policy,
        expand_on_hover: typeof parsedNotifs.expand_on_hover === "boolean"
          ? parsedNotifs.expand_on_hover
          : DEFAULT_CONFIG.notifications.expand_on_hover,
        sound_enabled: typeof parsedNotifs.sound_enabled === "boolean"
          ? parsedNotifs.sound_enabled
          : DEFAULT_CONFIG.notifications.sound_enabled,
        sound_file: typeof parsedNotifs.sound_file === "string"
          ? parsedNotifs.sound_file
          : DEFAULT_CONFIG.notifications.sound_file,
        sound_volume: typeof parsedNotifs.sound_volume === "number"
          ? Math.max(0, Math.min(1, parsedNotifs.sound_volume))
          : DEFAULT_CONFIG.notifications.sound_volume
      }

      const parsedTimeOsd = parsed.time_osd || {}
      const timeOsd: TimeOsdConfig = {
        auto_hide_timeout: typeof parsedTimeOsd.auto_hide_timeout === "number" && parsedTimeOsd.auto_hide_timeout >= 0
          ? Math.floor(parsedTimeOsd.auto_hide_timeout)
          : DEFAULT_CONFIG.time_osd.auto_hide_timeout,
        above_windows: typeof parsedTimeOsd.above_windows === "boolean"
          ? parsedTimeOsd.above_windows
          : DEFAULT_CONFIG.time_osd.above_windows
      }

      const parsedAppearance = parsed.appearance || {}
      const appearance: AppearanceConfig = {
        opacity: typeof parsedAppearance.opacity === "number"
          ? Math.max(0.1, Math.min(1.0, parsedAppearance.opacity))
          : DEFAULT_CONFIG.appearance.opacity,
        border_opacity: typeof parsedAppearance.border_opacity === "number"
          ? Math.max(0.1, Math.min(1.0, parsedAppearance.border_opacity))
          : DEFAULT_CONFIG.appearance.border_opacity,
        follow_system: typeof parsedAppearance.follow_system === "boolean"
          ? parsedAppearance.follow_system
          : DEFAULT_CONFIG.appearance.follow_system
      }

      return {
        app_launcher: {
          gaps_proportion: typeof parsedLauncher.gaps_proportion === "number" ? parsedLauncher.gaps_proportion : DEFAULT_CONFIG.app_launcher.gaps_proportion,
          "launcher.font": typeof parsedLauncher["launcher.font"] === "string" ? parsedLauncher["launcher.font"] : DEFAULT_CONFIG.app_launcher["launcher.font"],
          "launcher.icon_size_multiplayer": typeof parsedLauncher["launcher.icon_size_multiplayer"] === "number" ? parsedLauncher["launcher.icon_size_multiplayer"] : DEFAULT_CONFIG.app_launcher["launcher.icon_size_multiplayer"],
          height_mode: typeof parsedLauncher.height_mode === "string" && (parsedLauncher.height_mode === "fancy" || parsedLauncher.height_mode === "full") ? parsedLauncher.height_mode : DEFAULT_CONFIG.app_launcher.height_mode,
          fancy_settings,
          commands: {
            ...DEFAULT_CONFIG.app_launcher.commands,
            ...(parsedLauncher.commands && typeof parsedLauncher.commands === "object" ? parsedLauncher.commands : {})
          }
        },
        notifications,
        time_osd: timeOsd,
        appearance
      }
    }
  } catch (e) {
    console.error("[settingsParser] Error loading config:", e)
  }
  return DEFAULT_CONFIG
}

const [config, setConfig] = createState(loadConfig())
export const configState = config

// Monitor configuration file for updates
try {
  const file = Gio.File.new_for_path(configPath)
  if (file.query_exists(null)) {
    monitorFile(configPath, () => {
      console.log("[settingsParser] Config file changed, reloading...")
      const newConfig = loadConfig()
      setConfig(newConfig)
    })
  } else {
    // Check periodically/setup monitor if created later
    GLib.timeout_add(GLib.PRIORITY_DEFAULT, 5000, () => {
      if (Gio.File.new_for_path(configPath).query_exists(null)) {
        monitorFile(configPath, () => {
          console.log("[settingsParser] Config file changed, reloading...")
          const newConfig = loadConfig()
          setConfig(newConfig)
        })
        return GLib.SOURCE_REMOVE
      }
      return GLib.SOURCE_CONTINUE
    })
  }
} catch (e) {
  console.error("[settingsParser] Failed to monitor config file:", e)
}

export function getHyprOption(option: string, defaultValue: number): number {
  try {
    const output = exec(`hyprctl getoption ${option} -j`)
    const configVal = JSON.parse(output)
    return configVal.int !== undefined ? configVal.int : defaultValue
  } catch (e) {
    return defaultValue
  }
}

export function getHyprFloatOption(option: string, defaultValue: number): number {
  try {
    const output = exec(`hyprctl getoption ${option} -j`)
    const configVal = JSON.parse(output)
    return typeof configVal.float === "number" ? configVal.float : defaultValue
  } catch (e) {
    return defaultValue
  }
}

export const hyprActiveOpacity = getHyprFloatOption("decoration:active_opacity", DEFAULT_CONFIG.appearance.opacity)

/** Effective surface opacity, following Hyprland `decoration:active_opacity` when `appearance.follow_system` is enabled. */
export function getEffectiveOpacity(): number {
  const appearance = configState().appearance
  return appearance.follow_system ? hyprActiveOpacity : appearance.opacity
}

/** Effective screen border opacity, following Hyprland `decoration:active_opacity` when `appearance.follow_system` is enabled. */
export function getEffectiveBorderOpacity(): number {
  const appearance = configState().appearance
  return appearance.follow_system ? hyprActiveOpacity : appearance.border_opacity
}

export function getHyprGapsOut(): GapsOut {
  const defaultGaps = { top: 16, right: 16, bottom: 16, left: 16 }
  try {
    const output = exec("hyprctl getoption general:gaps_out -j")
    const configVal = JSON.parse(output)

    const gapsString = configVal.custom || configVal.str || configVal.css || ""
    const matches = gapsString.match(/\d+/g)

    if (!matches) return defaultGaps

    if (matches.length === 1) {
      const val = parseInt(matches[0])
      return { top: val, right: val, bottom: val, left: val }
    }

    if (matches.length >= 4) {
      return {
        top: parseInt(matches[0]),
        right: parseInt(matches[1]),
        bottom: parseInt(matches[2]),
        left: parseInt(matches[3]),
      }
    }

    return defaultGaps
  } catch (e) {
    console.error("gaps parse error:", e)
    return defaultGaps
  }
}

export const hyprRounding = getHyprOption("decoration:rounding", 10)
export const hyprBorder = getHyprOption("general:border_size", 2)
export const rawGaps = getHyprGapsOut()
export const eraserRadius = hyprRounding + hyprBorder

const activeConfig = configState.peek().app_launcher
export const GAPS_PROPORTION = activeConfig.gaps_proportion
export const launcherFont = activeConfig["launcher.font"]
export const launcherIconSizeMultiplayer = activeConfig["launcher.icon_size_multiplayer"]

export function computeIconSize(font: string, multiplayer: number): number {
  const match = font.match(/(\d+)(pt|px)/)
  if (match) {
    const val = parseInt(match[1])
    const unit = match[2]
    const px = unit === "pt" ? val * 1.333 : val
    return Math.round(px * 1.5 * multiplayer)
  }
  return 24
}

export const launcherIconSize = computeIconSize(launcherFont, launcherIconSizeMultiplayer)
export const heightMode = activeConfig.height_mode
export const fancySpeed = activeConfig.fancy_settings.speed
export const fancySettings = activeConfig.fancy_settings

export function computeGaps(proportion: number): GapsOut {
  return {
    top: Math.round(rawGaps.top * proportion),
    right: Math.round(rawGaps.right * proportion),
    bottom: Math.round(rawGaps.bottom * proportion),
    left: Math.round(rawGaps.left * proportion),
  }
}

export const gaps = computeGaps(GAPS_PROPORTION)

export function createCornerWidget(
  width: number,
  height: number,
  cx: number,
  cy: number,
  radius: number,
  className: string,
  valign?: Gtk.Align,
  alpha: number | (() => number) = 1
): Gtk.DrawingArea {
  const da = new Gtk.DrawingArea()
  da.set_content_width(width)
  da.set_content_height(height)
  da.add_css_class(className)
  if (valign !== undefined) {
    da.valign = valign
  }

  // Redraw when the appearance config changes so a border-opacity-bound
  // corner follows live edits to ags-settings.json (no ags restart needed)
  createEffect(() => {
    configState()
    da.queue_draw()
  })

  da.set_draw_func((_self, cr, w, h) => {
    const context = _self.get_style_context()
    const gdkColor = context.get_color()
    const effectiveAlpha = typeof alpha === "function" ? alpha() : alpha

    cr.setSourceRGBA(gdkColor.red, gdkColor.green, gdkColor.blue, gdkColor.alpha * effectiveAlpha)
    cr.rectangle(0, 0, w, h)
    cr.fill()

    cr.setOperator(Cairo.Operator.CLEAR)
    cr.newSubPath()
    cr.arc(cx, cy, radius, 0, 2 * Math.PI)
    cr.fill()
  })

  // Redraw on first show (picks up CSS if already applied)
  da.connect("realize", () => {
    GLib.idle_add(GLib.PRIORITY_DEFAULT, () => {
      da.queue_draw()
      return GLib.SOURCE_REMOVE
    })
    // Second pass after a short delay — ensures the color is correct even when
    // app.apply_css() is called after realize (GTK4 has no style-change signal)
    GLib.timeout_add(GLib.PRIORITY_DEFAULT, 50, () => {
      da.queue_draw()
      return GLib.SOURCE_REMOVE
    })
  })


  return da
}

export function applyStyle(styleCss: string) {
  app.apply_css(styleCss)
}
