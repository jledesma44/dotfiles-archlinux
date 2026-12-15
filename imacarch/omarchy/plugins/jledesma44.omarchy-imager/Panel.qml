import QtQuick
import Quickshell
import Quickshell.Io
import qs.Ui
import qs.Commons

// Omarchy Imager: a bar panel for writing an ISO/IMG to a USB drive or
// external SSD. All the actual work happens in three backend scripts that
// ship inside this plugin folder (bin/imager-list-devices, -list-dir,
// -write), driven via Quickshell.Io.Process — this file is purely
// presentation + wiring. Bundling the backends keeps the plugin a
// self-contained unit that works on any machine the folder is copied to.
//
// The privileged write runs via `pkexec omarchy-imager-write`, which
// re-validates the target itself (not the boot disk, removable/USB only)
// since it is the thing actually holding root — this panel only ever lists
// safe targets, but is not the security boundary.
Panel {
  id: root
  moduleName: "jledesma44.omarchy-imager"
  ipcTarget: "jledesma44.omarchy-imager"

  // The bar slot sizes itself from this root item's implicit size, but the
  // root only gets its actual size from the slot (via the bar icon's
  // anchors.fill below) -- so the implicit size has to come from the icon
  // button's own natural size instead, or the two stay stuck at 0x0.
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  readonly property string icon: "󰋊"
  readonly property string defaultBrowseDir: (Quickshell.env("HOME") || "/home") + "/Downloads"
  readonly property string binDir: (Quickshell.env("HOME") || "") + "/.config/omarchy/plugins/jledesma44.omarchy-imager/bin"

  property string isoPath: ""
  readonly property string isoName: isoPath !== "" ? isoPath.substring(isoPath.lastIndexOf("/") + 1) : ""

  property bool browsingIso: false
  property string browseDir: ""
  property var browseEntries: []

  property var devices: []
  property string selectedDevice: ""

  property bool confirmArmed: false
  property bool writing: false
  property int writePct: 0
  property string writeStatus: ""
  property string writeError: ""
  property string stderrText: ""
  property bool doneOk: false

  readonly property string heroMeta: {
    if (writing) return "WRITING " + writePct + "%"
    if (doneOk) return "DONE"
    if (writeError !== "") return "ERROR"
    return "READY"
  }

  function parentDir(path) {
    if (path === "/" || path === "") return "/"
    var idx = path.lastIndexOf("/")
    return idx <= 0 ? "/" : path.substring(0, idx)
  }

  function openBrowser(dir) {
    browsingIso = true
    dirProc.pending = []
    dirProc.pendingPath = ""
    dirProc.command = ["bash", root.binDir + "/imager-list-dir", dir]
    dirProc.running = true
  }

  function refreshDevices() {
    if (!devicesProc.running) devicesProc.running = true
  }

  function selectDevice(dev) {
    selectedDevice = dev
    confirmArmed = false
  }

  function startWrite() {
    if (isoPath === "" || selectedDevice === "") return
    if (writing || writeProc.running) return
    writing = true
    doneOk = false
    writeError = ""
    stderrText = ""
    writePct = 0
    writeStatus = "starting"
    confirmArmed = false
    writeProc.command = ["pkexec", root.binDir + "/imager-write", isoPath, selectedDevice]
    writeProc.running = true
  }

  function cancelWrite() {
    if (writeProc.running) writeProc.running = false
    writing = false
    writeStatus = ""
  }

  function handleWriteLine(line) {
    if (line.indexOf("status:") === 0) { writeStatus = line.slice(7); return }
    if (line.indexOf("progress:") === 0) { writePct = parseInt(line.slice(9)) || writePct; return }
    if (line.indexOf("ERROR:") === 0) { writeError = line.slice(6); return }
  }

  property bool ejecting: false
  property string ejectError: ""

  function ejectSelected() {
    if (selectedDevice === "" || ejecting) return
    ejecting = true
    ejectError = ""
    ejectProc.triedFallback = false
    ejectProc.errText = ""
    ejectProc.command = ["udisksctl", "power-off", "-b", selectedDevice]
    ejectProc.running = true
  }

  function resetAll() {
    isoPath = ""
    selectedDevice = ""
    confirmArmed = false
    writing = false
    doneOk = false
    writeError = ""
    stderrText = ""
    writePct = 0
    writeStatus = ""
    ejecting = false
    ejectError = ""
  }

  onOpenedChanged: if (opened) refreshDevices()

  // --- backend processes -----------------------------------------------

  Process {
    id: devicesProc
    command: ["bash", root.binDir + "/imager-list-devices"]
    property var pending: []
    stdout: SplitParser {
      onRead: function(line) {
        var parts = String(line).split("\t")
        if (parts.length < 5) return
        devicesProc.pending.push({
          dev: parts[0], size: parts[1], model: parts[2],
          tran: parts[3], mounted: parts[4] === "1"
        })
      }
    }
    onRunningChanged: if (running) pending = []
    onExited: function(exitCode) {
      root.devices = pending
      var stillThere = false
      for (var i = 0; i < root.devices.length; i++)
        if (root.devices[i].dev === root.selectedDevice) stillThere = true
      if (!stillThere) root.selectedDevice = ""
    }
  }

  Timer {
    interval: 2000
    repeat: true
    running: root.opened && !root.browsingIso
    onTriggered: root.refreshDevices()
  }

  Process {
    id: dirProc
    property var pending: []
    property string pendingPath: ""
    command: ["true"]
    stdout: SplitParser {
      onRead: function(line) {
        var s = String(line)
        if (s.indexOf("path:") === 0) { dirProc.pendingPath = s.slice(5); return }
        var parts = s.split("\t")
        if (parts.length < 2) return
        dirProc.pending.push({ type: parts[0], name: parts[1] })
      }
    }
    onExited: function(exitCode) {
      root.browseDir = dirProc.pendingPath
      root.browseEntries = dirProc.pending
    }
  }

  Process {
    id: writeProc
    command: ["true"]
    stdout: SplitParser { onRead: function(line) { root.handleWriteLine(String(line)) } }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.stderrText = String(text || "").trim()
        if (root.writeError !== "" && root.stderrText !== "") root.writeError = root.stderrText
      }
    }
    onExited: function(exitCode) {
      root.writing = false
      if (exitCode === 0) { root.doneOk = true; root.writeStatus = "done"; return }
      root.doneOk = false
      if (root.writeError === "") root.writeError = root.stderrText || ("Write failed (exit code " + exitCode + ")")
    }
  }

  // udisksctl power-off first (works without root for user-owned removable
  // media); eject as a fallback if that fails -- mirrors the two-step
  // fallback the original TUI used. Neither call is fire-and-forget: both
  // outcomes are tracked so the button can report whether it actually
  // worked instead of just assuming success.
  Process {
    id: ejectProc
    command: ["true"]
    property bool triedFallback: false
    property string errText: ""
    stderr: StdioCollector { waitForEnd: true; onStreamFinished: { ejectProc.errText = String(text || "").trim() } }
    onExited: function(exitCode) {
      if (exitCode === 0) {
        root.ejecting = false
        root.resetAll()
        return
      }
      if (!ejectProc.triedFallback) {
        ejectProc.triedFallback = true
        ejectProc.errText = ""
        Qt.callLater(function() {
          ejectProc.command = ["eject", root.selectedDevice]
          ejectProc.running = true
        })
        return
      }
      root.ejecting = false
      root.ejectError = ejectProc.errText || "Could not eject automatically — it's safe to unplug once activity has stopped."
    }
  }

  // --- bar icon + panel ---------------------------------------------------

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.icon
    onPressed: function(b) { root.toggle() }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(380))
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
          title: "Omarchy Imager"
          meta: root.heroMeta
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

        // ---------- ISO file ----------
        Column {
          width: parent.width
          spacing: Style.space(10)
          visible: !root.browsingIso

          PanelSectionHeader { text: "ISO FILE"; foreground: root.bar.foreground; fontFamily: root.bar.fontFamily }

          PickRow {
            width: parent.width
            iconText: root.icon
            label: root.isoPath !== "" ? root.isoName : "Choose ISO file…"
            meta: root.isoPath
            foreground: root.bar.foreground
            enabled: !root.writing
            onActivated: root.openBrowser(root.browseDir !== "" ? root.browseDir : root.defaultBrowseDir)
          }
        }

        // ---------- inline file browser (replaces the ISO row while active) ----------
        Column {
          width: parent.width
          spacing: Style.space(8)
          visible: root.browsingIso

          Text {
            width: parent.width
            text: root.browseDir
            elide: Text.ElideMiddle
            color: Qt.darker(root.bar.foreground, 1.4)
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.caption
          }

          Column {
            width: parent.width
            spacing: Style.space(6)

            PickRow {
              width: parent.width
              visible: root.browseDir !== "/" && root.browseDir !== ""
              iconText: "󰁍"
              label: ".."
              foreground: root.bar.foreground
              onActivated: root.openBrowser(root.parentDir(root.browseDir))
            }

            Repeater {
              model: root.browseEntries
              PickRow {
                required property var modelData
                width: parent.width
                iconText: modelData.type === "d" ? "󰉋" : root.icon
                label: modelData.name
                foreground: root.bar.foreground
                onActivated: {
                  if (modelData.type === "d") root.openBrowser(root.browseDir + "/" + modelData.name)
                  else { root.isoPath = root.browseDir + "/" + modelData.name; root.browsingIso = false }
                }
              }
            }

            Text {
              visible: root.browseEntries.length === 0
              text: "No disk images here"
              color: Qt.darker(root.bar.foreground, 1.5)
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
          }

          Button {
            width: parent.width
            text: "Cancel"
            bordered: true
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
            onClicked: root.browsingIso = false
          }
        }

        PanelSeparator { foreground: root.bar.foreground; visible: !root.browsingIso }

        // ---------- target drive ----------
        Column {
          width: parent.width
          spacing: Style.space(10)
          visible: !root.browsingIso

          PanelSectionHeader { text: "TARGET DRIVE"; foreground: root.bar.foreground; fontFamily: root.bar.fontFamily }

          Repeater {
            model: root.devices
            PickRow {
              required property var modelData
              width: parent.width
              iconText: modelData.tran === "usb" ? "" : "󰋊"
              label: modelData.dev + "  " + modelData.size
              meta: (modelData.model || "Unknown drive") + " · " + (modelData.tran || "removable") + (modelData.mounted ? " · mounted" : "")
              selected: modelData.dev === root.selectedDevice
              foreground: root.bar.foreground
              enabled: !root.writing
              onActivated: root.selectDevice(modelData.dev)
            }
          }

          Text {
            visible: root.devices.length === 0
            width: parent.width
            wrapMode: Text.WordWrap
            text: "No removable/USB drives found"
            color: Qt.darker(root.bar.foreground, 1.5)
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
          }
        }

        PanelSeparator { foreground: root.bar.foreground; visible: !root.browsingIso }

        // ---------- action ----------
        Column {
          width: parent.width
          spacing: Style.space(10)
          visible: !root.browsingIso

          Button {
            width: parent.width
            visible: !root.writing && !root.doneOk && root.writeError === "" && !root.confirmArmed
            enabled: root.isoPath !== "" && root.selectedDevice !== ""
            text: "Erase & Flash"
            bordered: true
            foreground: root.bar.foreground
            accent: root.bar.urgent
            fontFamily: root.bar.fontFamily
            onClicked: root.confirmArmed = true
          }

          Column {
            width: parent.width
            spacing: Style.space(8)
            visible: root.confirmArmed && !root.writing

            Text {
              width: parent.width
              wrapMode: Text.WordWrap
              text: "This will permanently erase " + root.selectedDevice + ". This cannot be undone."
              color: root.bar.urgent
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
              font.bold: true
            }

            Row {
              width: parent.width
              spacing: Style.space(8)
              Button {
                width: (parent.width - Style.space(8)) / 2
                text: "Cancel"
                bordered: true
                foreground: root.bar.foreground
                fontFamily: root.bar.fontFamily
                onClicked: root.confirmArmed = false
              }
              Button {
                width: (parent.width - Style.space(8)) / 2
                text: "Confirm"
                bordered: true
                foreground: root.bar.foreground
                accent: root.bar.urgent
                fontFamily: root.bar.fontFamily
                onClicked: root.startWrite()
              }
            }
          }

          Column {
            width: parent.width
            spacing: Style.space(8)
            visible: root.writing

            Text {
              text: root.writeStatus === "unmounting" ? "Unmounting…"
                  : root.writeStatus === "writing" ? "Writing " + root.writePct + "%"
                  : root.writeStatus === "syncing" ? "Finishing…"
                  : "Starting…"
              color: root.bar.foreground
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.body
            }

            Rectangle {
              width: parent.width
              height: Style.space(6)
              radius: height / 2
              color: Qt.rgba(root.bar.foreground.r, root.bar.foreground.g, root.bar.foreground.b, 0.15)

              Rectangle {
                width: parent.width * (root.writePct / 100)
                height: parent.height
                radius: height / 2
                color: Color.accent
                Behavior on width { NumberAnimation { duration: 150 } }
              }
            }

            Button {
              width: parent.width
              text: "Cancel"
              bordered: true
              foreground: root.bar.foreground
              fontFamily: root.bar.fontFamily
              onClicked: root.cancelWrite()
            }
          }

          Column {
            width: parent.width
            spacing: Style.space(8)
            visible: root.doneOk

            Text {
              text: "✓ Write complete."
              color: root.bar.foreground
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.body
              font.bold: true
            }

            Text {
              visible: root.ejecting
              text: "Ejecting…"
              color: Qt.darker(root.bar.foreground, 1.4)
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            Text {
              visible: root.ejectError !== ""
              width: parent.width
              wrapMode: Text.WordWrap
              text: root.ejectError
              color: root.bar.urgent
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            Row {
              width: parent.width
              spacing: Style.space(8)
              Button {
                width: (parent.width - Style.space(8)) / 2
                text: root.ejectError !== "" ? "Try Eject Again" : "Eject"
                bordered: true
                enabled: !root.ejecting
                foreground: root.bar.foreground
                fontFamily: root.bar.fontFamily
                onClicked: root.ejectSelected()
              }
              Button {
                width: (parent.width - Style.space(8)) / 2
                text: "Flash Another"
                bordered: true
                foreground: root.bar.foreground
                fontFamily: root.bar.fontFamily
                onClicked: root.resetAll()
              }
            }
          }

          Column {
            width: parent.width
            spacing: Style.space(8)
            visible: root.writeError !== "" && !root.writing && !root.doneOk

            Text {
              width: parent.width
              wrapMode: Text.WordWrap
              text: root.writeError
              color: root.bar.urgent
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            Button {
              width: parent.width
              text: "Try Again"
              bordered: true
              foreground: root.bar.foreground
              fontFamily: root.bar.fontFamily
              onClicked: { root.writeError = ""; root.writePct = 0 }
            }
          }
        }
      }
    }
  }

  // Generic clickable panel row: icon + label + optional muted meta line.
  // Used for both the file browser (folders/ISOs) and the drive list.
  component PickRow: CursorSurface {
    id: prow
    property string iconText: ""
    property string label: ""
    property string meta: ""
    property bool selected: false

    current: selected
    hasCursor: mouseArea.containsMouse && enabled
    opacity: enabled ? 1.0 : 0.5
    implicitHeight: content.implicitHeight + Style.spacing.rowPaddingX

    signal activated()

    MouseArea {
      id: mouseArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: prow.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
      onClicked: prow.activated()
    }

    Item {
      id: content
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(10)
      implicitHeight: Math.max(rowIcon.implicitHeight, info.implicitHeight)

      Text {
        id: rowIcon
        text: prow.iconText
        visible: text !== ""
        color: prow.foreground
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.heading
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
      }

      Column {
        id: info
        spacing: Style.space(1)
        anchors.left: rowIcon.visible ? rowIcon.right : parent.left
        anchors.leftMargin: rowIcon.visible ? Style.space(10) : 0
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter

        Text {
          text: prow.label
          color: prow.foreground
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.body
          elide: Text.ElideRight
          width: parent.width
        }
        Text {
          visible: prow.meta !== ""
          text: prow.meta
          color: Qt.darker(prow.foreground, 1.4)
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
          width: parent.width
        }
      }
    }
  }
}
