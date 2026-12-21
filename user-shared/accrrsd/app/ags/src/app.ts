import app from "ags/gtk4/app"
import ScreenBorder from "./widget/ScreenBorder"
import Applauncher from "./widget/Launcher"
import Notifications from "./widget/Notifications"
import VolumeOsd from "./widget/VolumeOsd"
import TimeOsd from "./widget/TimeOsd"
import { Gtk } from "ags/gtk4"

let appLauncher: Gtk.Window

app.start({
  requestHandler(request, res) {    
    if (!request || request.length === 0) return res("no arguments provided")

    switch (request[0]) {
      case "toggle":
        const text = request.slice(1).join(" ")
        if (text) {
          if ((appLauncher as any).openWithText) {
            (appLauncher as any).openWithText(text)
          } else {
            appLauncher.visible = true
          }
        } else {
          appLauncher.visible = !appLauncher.visible
        }
        return res("ok")
      default:
        return res("unknown command")
    }
  },
  main() {
    appLauncher = Applauncher() as Gtk.Window
    app.add_window(appLauncher) 
    appLauncher.visible = false 

    const notifications = Notifications() as Gtk.Window
    app.add_window(notifications)

    const volumeOsd = VolumeOsd() as Gtk.Window
    app.add_window(volumeOsd)

    const timeOsd = TimeOsd() as Gtk.Window
    app.add_window(timeOsd)

    app.get_monitors().map(monitor => {
      ScreenBorder(monitor)
    })
  },
})