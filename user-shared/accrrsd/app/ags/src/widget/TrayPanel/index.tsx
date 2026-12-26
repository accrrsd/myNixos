import { createState, createComputed, For } from "ags"
import { Astal, Gtk, Gdk } from "ags/gtk4"
import Tray from "gi://AstalTray"
import style from "./style.scss"
import AttachedPanel, { windowAnchorForPanel } from "../../attachedPanel"
import { gaps, applyStyle } from "../../settingsParser"

export default function TrayPanel() {
  applyStyle(style)

  let win: Astal.Window
  const tray = Tray.get_default()

  const readItems = (): any[] => {
    try {
      const list = tray.get_items ? tray.get_items() : tray.items
      return Array.isArray(list) ? [...list] : []
    } catch (_e) {
      return []
    }
  }

  const [items, setItems] = createState<any[]>(readItems())

  const refreshItems = () => {
    setItems(readItems())
  }

  try {
    tray.connect("item-added", refreshItems)
    tray.connect("item-removed", refreshItems)
  } catch (e) {
    console.error("[TrayPanel] Failed to connect tray signals:", e)
  }

  const onKey = (_e: Gtk.EventControllerKey, keyval: number) => {
    if (keyval === Gdk.KEY_Escape) {
      win.visible = false
      return true
    }
  }

  const renderItemImage = (item: any) => {
    try {
      if (item.gicon) {
        return <image gicon={item.gicon} pixelSize={22} />
      }
      const iconName = item.iconName || item.icon_name
      if (typeof iconName === "string" && iconName.length > 0) {
        if (iconName.startsWith("/")) {
          return <image file={iconName} pixelSize={22} />
        }
        return <image iconName={iconName} pixelSize={22} />
      }
    } catch (_e) {
      // fall through to default icon
    }
    return <image iconName="image-missing" pixelSize={22} />
  }

  return (
    <window
      $={(ref) => (win = ref)}
      name="tray-panel"
      class="tray-panel-window"
      namespace="tray-panel"
      anchor={windowAnchorForPanel("left")}
      exclusivity={Astal.Exclusivity.IGNORE}
      layer={Astal.Layer.OVERLAY}
      keymode={Astal.Keymode.ON_DEMAND}
      onNotifyVisible={({ visible }) => {
        if (visible) refreshItems()
      }}
    >
      <Gtk.EventControllerKey onKeyPressed={onKey} />
      {/* Vertical margins keep the left-edge panel away from screen corners */}
      <AttachedPanel
        anchor="left"
        className="tray-panel-card"
        spacing={8}
        margins={{
          top: Math.max(gaps.top, 48),
          bottom: Math.max(gaps.bottom, 48),
          left: gaps.left,
        }}
        halign={Gtk.Align.START}
        valign={Gtk.Align.CENTER}
      >
        <label
          label="No tray items"
          class="tray-empty"
          xalign={0}
          visible={createComputed(() => items().length === 0)}
        />
        <box
          orientation={Gtk.Orientation.VERTICAL}
          spacing={6}
          visible={createComputed(() => items().length > 0)}
        >
          <For each={items} id={(item) => item.itemId || item.id || String(item)}>
            {(item) => (
              <Gtk.MenuButton
                class="tray-item-btn"
                tooltipText={item.title || item.id || ""}
                menuModel={item.menuModel ?? null}
                $={(self) => {
                  try {
                    if (item.actionGroup) {
                      self.insert_action_group("dbusmenu", item.actionGroup)
                    }
                  } catch (_e) {
                    // ignore missing action group
                  }
                }}
                onActivate={() => {
                  try {
                    item.activate?.(0, 0)
                  } catch (_e) {
                    // ignore activate error
                  }
                }}
              >
                {renderItemImage(item)}
              </Gtk.MenuButton>
            )}
          </For>
        </box>
      </AttachedPanel>
    </window>
  )
}
