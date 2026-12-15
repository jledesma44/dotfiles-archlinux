import QtQuick
import Quickshell
import Quickshell.Io
import qs.Ui
import qs.Commons

// CPU Monitor: replaces the old "cpu-temp" command widget with a real bar
// panel. The bar icon keeps showing the live package CPU temperature (same
// reading btop/htop show as "the" CPU temp); the expanded panel adds
// per-core temperatures, a memory breakdown, and the top 5 CPU-hungry
// processes (clicking that section launches btop, same as the old widget's
// onClick did).
//
// All data comes from one backend script, cpu-status.sh, which ships inside
// this plugin folder so the whole thing travels as a unit. It is polled on a
// Timer via Quickshell.Io.Process -- same split as the imager plugin's
// backends. avgtemp is the mean of the per-core CPU sensors.
Panel {
  id: root
  moduleName: "jledesma44.cpu-monitor"
  ipcTarget: "jledesma44.cpu-monitor"

  // See jledesma44.omarchy-imager/Panel.qml for why this is needed: the bar
  // slot sizes itself from this root item's implicit size, but the root
  // only gets its actual size from the slot (via the bar icon's
  // anchors.fill below) -- so the implicit size has to come from the icon
  // button's own natural size instead, or the two stay stuck at 0x0.
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  readonly property string icon: "󰔏"

  readonly property string backend: (Quickshell.env("HOME") || "") + "/.config/omarchy/plugins/jledesma44.cpu-monitor/cpu-status.sh"

  property string avgTemp: ""
  // Last 30 seconds of core-average readings (6 samples at 5s). The bar
  // shows their mean, because instant core temps jump by 10C+ in seconds.
  property var tempHistory: []
  readonly property int tempWindow: 6
  property var coreTemps: []
  property var memory: ({ total: 0, used: 0, available: 0, cached: 0, free: 0 })
  property var topProcs: []

  readonly property string tempLabel: avgTemp !== "" ? Math.round(parseFloat(avgTemp)) + "°C" : "—"

  function formatBytes(bytes) {
    var units = ["B", "KiB", "MiB", "GiB", "TiB"]
    var v = Number(bytes) || 0
    var i = 0
    while (v >= 1024 && i < units.length - 1) { v /= 1024; i++ }
    return v.toFixed(1) + " " + units[i]
  }

  function launchBtop() {
    // Prefer the user's floating-btop helper if it's installed; otherwise
    // fall back to Omarchy's themed TUI launcher so this works on a fresh
    // machine with nothing but the plugin folder copied over.
    var home = Quickshell.env("HOME") || ""
    Quickshell.execDetached(["bash", "-c",
      "if [ -x \"" + home + "/.local/bin/floating-btop.zsh\" ]; then " +
      "exec \"" + home + "/.local/bin/floating-btop.zsh\"; " +
      "else exec omarchy-launch-tui btop; fi"])
    root.close()
  }

  // --- backend polling -----------------------------------------------------

  Process {
    id: statusProc
    command: ["bash", root.backend]
    property string pendingAvg: ""
    property var pendingCores: []
    property var pendingMem: ({ total: 0, used: 0, available: 0, cached: 0, free: 0 })
    property var pendingProcs: []

    stdout: SplitParser {
      onRead: function(line) {
        var s = String(line)
        if (s.indexOf("avgtemp:") === 0) { statusProc.pendingAvg = s.slice(8); return }
        if (s.indexOf("core:") === 0) {
          var cp = s.slice(5).split("\t")
          if (cp.length === 2) statusProc.pendingCores.push({ label: cp[0], temp: cp[1] })
          return
        }
        if (s.indexOf("mem:") === 0) {
          var mp = s.slice(4).split("\t")
          if (mp.length === 2) statusProc.pendingMem[mp[0]] = parseFloat(mp[1]) || 0
          return
        }
        if (s.indexOf("proc:") === 0) {
          var pp = s.slice(5).split("\t")
          if (pp.length === 2) statusProc.pendingProcs.push({ cpu: pp[0], name: pp[1] })
          return
        }
      }
    }

    onRunningChanged: if (running) {
      pendingAvg = ""
      pendingCores = []
      pendingMem = { total: 0, used: 0, available: 0, cached: 0, free: 0 }
      pendingProcs = []
    }

    onExited: function(exitCode) {
      var reading = parseFloat(pendingAvg)
      if (!isNaN(reading)) {
        var history = root.tempHistory.concat([reading])
        if (history.length > root.tempWindow) history = history.slice(history.length - root.tempWindow)
        root.tempHistory = history
        var sum = 0
        for (var i = 0; i < history.length; i++) sum += history[i]
        root.avgTemp = (sum / history.length).toFixed(1)
      }
      root.coreTemps = pendingCores
      root.memory = pendingMem
      root.topProcs = pendingProcs
    }
  }

  // The bar icon shows live temperature whether or not the panel is open,
  // so this polls continuously -- same 5s cadence the old widget used.
  Timer {
    interval: 5000
    repeat: true
    running: true
    triggeredOnStart: true
    onTriggered: if (!statusProc.running) statusProc.running = true
  }

  // --- bar button + panel ----------------------------------------------------

  // Hand-rolled rather than BarIconButton or WidgetButton:
  // - BarIconButton renders through OpticalGlyph, which optically centers
  //   and tightly bounds a single icon glyph -- for a multi-character
  //   string like "52°C" it clips both ends (confirmed by screenshot: the
  //   trailing "C" and a leading icon both vanished).
  // - WidgetButton's own implicit-width math would have been fine, but a
  //   fixedWidth override (Style.bar.statusSlot, 21px) forced the "53°C"
  //   label into a slot narrower than the text itself, so it overflowed
  //   into the neighboring icons with no reserved margin -- that's what
  //   read as "squished" spacing. This sizes itself to the text plus a
  //   proper margin instead, matching the ~8.5px side margin every other
  //   bar control reserves, and adds the font weight bump requested.
  Item {
    id: button
    anchors.fill: parent
    implicitWidth: label.implicitWidth + Style.space(16)
    implicitHeight: root.bar ? root.bar.barSize : Style.bar.sizeHorizontal

    Text {
      id: label
      anchors.centerIn: parent
      text: root.tempLabel
      color: root.bar ? root.bar.barForeground : Color.foreground
      font.family: root.bar ? root.bar.fontFamily : Style.font.family
      font.pixelSize: Style.font.body
      font.weight: Font.DemiBold
      renderType: Text.NativeRendering
    }

    // No tooltip here: PanelToolTip is a Qt Quick Controls Popup, and every
    // other use of it in the shell lives inside a panel's flyout content,
    // which sits in a different window context than the bar row itself.
    // Used directly in the bar it rendered as a bare bordered box with no
    // text (no Overlay for the popup to attach to) -- and the info would be
    // redundant here anyway, since the temperature is already always
    // visible in the bar text.
    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(340))
    contentHeight: panel.fittedContentHeight(column.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Column {
        id: column
        anchors.fill: parent
        spacing: Style.space(14)

        PanelHero {
          width: parent.width
          title: "CPU Monitor"
          meta: root.avgTemp !== "" ? root.tempLabel + " 30S AVG" : "READING…"
          foreground: root.bar.foreground
          fontFamily: root.bar.fontFamily
          iconComponent: Component {
            Text {
              text: root.icon
              color: root.bar.foreground
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.display
            }
          }
        }

        PanelSeparator { foreground: root.bar.foreground }

        // ---------- temperature ----------
        Column {
          width: parent.width
          spacing: Style.space(8)

          SectionTitle { text: "TEMPERATURE" }

          StatRow {
            width: parent.width
            label: "Core average"
            value: root.tempLabel
            valueColor: "white"
            valueSize: Style.font.heading
          }

          Repeater {
            model: root.coreTemps
            StatRow {
              required property var modelData
              width: parent.width
              label: modelData.label
              value: Math.round(parseFloat(modelData.temp)) + "°C"
            }
          }

          Text {
            visible: root.coreTemps.length === 0
            text: "No per-core sensors found"
            color: Qt.darker(root.bar.foreground, 1.5)
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
          }
        }

        PanelSeparator { foreground: root.bar.foreground }

        // ---------- memory ----------
        Column {
          width: parent.width
          spacing: Style.space(8)

          SectionTitle { text: "MEMORY" }

          StatRow { width: parent.width; label: "Total"; value: root.formatBytes(root.memory.total); valueColor: "white"; valueSize: Style.font.heading }
          StatRow { width: parent.width; label: "Used"; value: root.formatBytes(root.memory.used) }
          StatRow { width: parent.width; label: "Available"; value: root.formatBytes(root.memory.available) }
          StatRow { width: parent.width; label: "Cached"; value: root.formatBytes(root.memory.cached) }
          StatRow { width: parent.width; label: "Free"; value: root.formatBytes(root.memory.free) }
        }

        PanelSeparator { foreground: root.bar.foreground }

        // ---------- top processes (click to open btop) ----------
        CursorSurface {
          id: procSection
          width: parent.width
          foreground: root.bar.foreground
          hasCursor: procMouse.containsMouse
          radius: Style.cornerRadius
          implicitHeight: procColumn.implicitHeight + Style.space(16)

          MouseArea {
            id: procMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.launchBtop()
          }

          Column {
            id: procColumn
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: Style.space(8)
            spacing: Style.space(8)

            SectionTitle { text: "TOP PROCESSES" }

            Repeater {
              model: root.topProcs
              StatRow {
                required property var modelData
                width: parent.width
                label: modelData.name
                value: modelData.cpu + "%"
              }
            }

            Text {
              visible: root.topProcs.length === 0
              text: "Gathering process data…"
              color: Qt.darker(root.bar.foreground, 1.5)
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            Text {
              text: "Click to open btop"
              color: Qt.darker(root.bar.foreground, 1.4)
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.caption
            }
          }
        }
      }
    }
  }

  // Section title, bigger/bolder/white so it reads clearly above its rows
  // -- PanelSectionHeader (shared, un-editable) is a small muted caption,
  // too quiet for what was being asked for here.
  component SectionTitle: Text {
    text: ""
    color: "white"
    font.family: root.bar.fontFamily
    font.pixelSize: Style.font.subtitle
    font.bold: true
    font.letterSpacing: 1.2
  }

  // Label/value line used throughout every section, with a dotted leader
  // filling the gap between them (table-of-contents style).
  component StatRow: Item {
    id: row
    property string label: ""
    property string value: ""
    property color valueColor: root.bar.foreground
    property real valueSize: Style.font.body

    implicitHeight: Math.max(labelText.implicitHeight, valueText.implicitHeight)

    Text {
      id: labelText
      text: row.label
      color: root.bar.foreground
      font.family: root.bar.fontFamily
      font.pixelSize: Style.font.body
      elide: Text.ElideRight
      width: Math.min(implicitWidth, row.width * 0.5)
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
    }

    Text {
      id: leaderText
      text: "· · · · · · · · · · · · · · · · · · · · · · · · · · · · · · · · · · · · · · · · · · · · · · · · · · · · · · · ·"
      color: Qt.darker(root.bar.foreground, 2.2)
      font.family: root.bar.fontFamily
      font.pixelSize: Style.font.caption
      elide: Text.ElideNone
      clip: true
      anchors.left: labelText.right
      anchors.right: valueText.left
      anchors.leftMargin: Style.space(6)
      anchors.rightMargin: Style.space(6)
      anchors.verticalCenter: parent.verticalCenter
    }

    Text {
      id: valueText
      text: row.value
      color: row.valueColor
      font.family: root.bar.fontFamily
      font.pixelSize: row.valueSize
      font.bold: true
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
    }
  }
}
