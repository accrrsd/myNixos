import { monitorFile, readFile } from "ags/file"
import { subprocess } from "ags/process"
import GLib from "gi://GLib"
import Gio from "gi://Gio"

const signalPath = `${GLib.get_home_dir()}/.cache/rebuild-signal/signal.json`

// Guard against double-trigger (e.g. rapid successive writes to the signal file)
let restarting = false

interface RebuildSignal {
  time: string
  source: string
  host: string
  status: string
  exit_code: number
}

function handleSignal(): void {
  try {
    console.log("[rebuildSignal] Signal file changed, reading...")
    const contents = readFile(signalPath)
    const signal = JSON.parse(contents) as RebuildSignal
    console.log(`[rebuildSignal] Received signal: source=${signal.source} host=${signal.host} status=${signal.status} exit_code=${signal.exit_code}`)

    if (signal.exit_code !== 0) {
      // The rebuild script itself sends the user-facing notification on failure;
      // AGS owns org.freedesktop.Notifications, so AGS notifying itself would be
      // circular and lost during restart.
      console.log(`[rebuildSignal] Rebuild failed (${signal.status}), not restarting. source=${signal.source} host=${signal.host} status=${signal.status}`)
      return
    }

    if (restarting) {
      console.log("[rebuildSignal] Restart already in progress, ignoring signal")
      return
    }
    restarting = true
    console.log("[rebuildSignal] Rebuild succeeded, restarting AGS...")

    // setsid bash -c fully detaches the restart so it survives after AGS quits.
    // Wait on this exact AGS PID (from /proc/self/stat) rather than `pgrep -x gjs`
    // so unrelated gjs processes cannot delay or hijack the restart.
    let selfPid = 0
    try {
      selfPid = parseInt(readFile("/proc/self/stat").split(" ")[0], 10) || 0
    } catch {
      selfPid = 0
    }
    const waitCmd = selfPid > 0
      ? `ags quit; i=0; while kill -0 ${selfPid} 2>/dev/null && [ $i -lt 40 ]; do sleep 0.25; i=$((i+1)); done; ags run`
      : `ags quit; sleep 1; ags run`
    subprocess(["setsid", "bash", "-c", waitCmd])
  } catch (e) {
    console.error("[rebuildSignal] Error handling signal file:", e)
  }
}

function startMonitor(): void {
  monitorFile(signalPath, handleSignal)
}

export function initRebuildSignal(): void {
  try {
    const file = Gio.File.new_for_path(signalPath)
    if (file.query_exists(null)) {
      startMonitor()
    } else {
      // Check periodically/setup monitor if created later
      GLib.timeout_add(GLib.PRIORITY_DEFAULT, 5000, () => {
        if (Gio.File.new_for_path(signalPath).query_exists(null)) {
          // The file did not exist at startup, so anything on disk now is a fresh
          // signal from a rebuild that just ran — process it before watching.
          handleSignal()
          startMonitor()
          return GLib.SOURCE_REMOVE
        }
        return GLib.SOURCE_CONTINUE
      })
    }
  } catch (e) {
    console.error("[rebuildSignal] Failed to monitor signal file:", e)
  }
}