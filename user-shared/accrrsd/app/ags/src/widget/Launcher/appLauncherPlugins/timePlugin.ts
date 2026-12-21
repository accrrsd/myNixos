import { LauncherItem } from "../index"
import { CommandConfig } from "../../../settingsParser"
import { AppLauncherPlugin, AppLauncherPluginContext } from "./types"
import { showTimeOsd } from "../../../events"
import { formatDaysInMonth, getWeekOfMonth } from "../../../dateUtils"
import GLib from "gi://GLib"

export const TimeLauncherPlugin: AppLauncherPlugin = {
  type: "time",
  execute(args: string, cmd: CommandConfig, ctx: AppLauncherPluginContext): LauncherItem[] {
    const now = GLib.DateTime.new_now_local()
    const time = now.format("%H:%M") || ""
    const weekday = now.format("%A") || ""
    const date = now.format("%d.%m.%y") || ""
    const week = getWeekOfMonth(now)
    const formatted = `${time} - ${weekday}, ${date}, неделя ${week}, ${formatDaysInMonth(now)}`

    return [{
      id: `time-${cmd.name || "time"}-${formatted}`,
      name: formatted,
      iconName: cmd.icon || "preferences-system-time",
      action: () => {
        showTimeOsd()
        ctx.win.visible = false
      }
    }]
  }
}
