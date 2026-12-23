import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Labels.js" as Labels

Item {
  id: root

  property var shell: null
  property var manifest: null

  property bool opened: false
  property bool loaded: false
  property string status: ""
  property string typed: ""
  property var items: []
  property bool showLoading: false
  property bool pressed: false
  property bool restarting: false

  property string mode: "labels"
  property var win: null
  property var cells: []
  property var cell: null
  property var subs: []

  readonly property string helperPath: Qt.resolvedUrl("bin/scan").toString().replace(/^file:\/\//, "")
  readonly property string clickPath: Qt.resolvedUrl("bin/click").toString().replace(/^file:\/\//, "")
  readonly property int originX: panel.screen ? panel.screen.x : 0
  readonly property int originY: panel.screen ? panel.screen.y : 0
  readonly property var screenRect: panel.screen
    ? { x: panel.screen.x, y: panel.screen.y, w: panel.screen.width, h: panel.screen.height }
    : null

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function open(payloadJson) {
    root.typed = ""
    root.pressed = false
    root.items = []
    root.status = ""
    root.loaded = false
    root.showLoading = false
    root.mode = "labels"
    root.win = null
    root.cells = []
    root.cell = null
    root.subs = []
    root.opened = true
    loadingDelay.restart()
    pressTimeout.stop()
    if (helper.running) {
      root.restarting = true
      helper.running = false
    } else {
      root.startHelper()
    }
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function startHelper() {
    helper.stdinEnabled = true
    helper.running = true
  }

  function close() {
    root.opened = false
    loadingDelay.stop()
    statusClose.stop()
    if (helper.running && !root.pressed) root.send("cancel")
  }

  function dismiss() {
    root.close()
    if (root.shell && typeof root.shell.hide === "function")
      root.shell.hide((root.manifest && root.manifest.id) || "jledesma44.mighty-mouse")
  }

  function send(line) {
    if (!helper.running || !helper.stdinEnabled) return
    helper.write(line + "\n")
    helper.stdinEnabled = false
  }

  function received(line) {
    if (root.loaded) return
    root.loaded = true
    loadingDelay.stop()
    root.showLoading = false
    var result = Labels.parse(line)
    root.items = result.items || []
    root.win = result.window
    if (!result.error) return
    if (result.error === "noWindow" || root.win) {
      root.enterGrid()
    } else {
      root.status = result.error
      statusClose.restart()
    }
  }

  function enterGrid() {
    root.typed = ""
    root.cell = null
    root.subs = []
    root.cells = Labels.grid(root.win || root.screenRect)
    root.mode = root.cells.length ? "grid" : "labels"
  }

  function leaveGrid() {
    if (root.items.length === 0) return
    root.typed = ""
    root.cell = null
    root.subs = []
    root.mode = "labels"
  }

  function matches(label) {
    return label.indexOf(root.typed) === 0
  }

  function type(ch) {
    if (!root.loaded) return
    var list = root.mode === "grid" ? root.cells : root.items
    if (list.length === 0) return
    var next = root.typed + ch
    var hit = null
    var any = false
    for (var i = 0; i < list.length; i++) {
      var label = list[i].label
      if (label.indexOf(next) !== 0) continue
      any = true
      if (label === next) hit = list[i]
    }
    if (!any) return
    root.typed = next
    if (!hit) return
    if (root.mode === "grid") {
      root.cell = hit
      root.subs = Labels.subCells(hit)
      root.typed = ""
      root.mode = "sub"
    } else {
      root.activate(hit)
    }
  }

  function activate(item) {
    root.opened = false
    root.pressed = true
    root.send("press " + item.index)
    pressTimeout.restart()
  }

  function clickAt(r, button) {
    var p = Labels.center(r)
    root.dismiss()
    Quickshell.execDetached([root.clickPath, String(p.x), String(p.y), button])
  }

  function subKey(ch, button) {
    var i = Labels.SUB_KEYS.indexOf(ch)
    if (i >= 0 && root.subs[i]) root.clickAt(root.subs[i], button)
  }

  function release() {
    pressTimeout.stop()
    if (root.shell && typeof root.shell.hide === "function")
      root.shell.hide((root.manifest && root.manifest.id) || "jledesma44.mighty-mouse")
  }

  Timer {
    id: loadingDelay
    interval: 350
    onTriggered: if (!root.loaded) root.showLoading = true
  }

  Timer {
    id: pressTimeout
    interval: 5000
    onTriggered: {
      if (helper.running) helper.running = false
      root.pressed = false
      root.release()
    }
  }

  Timer {
    id: statusClose
    interval: 1600
    onTriggered: root.dismiss()
  }

  Process {
    id: helper
    command: [root.helperPath]
    stdout: SplitParser {
      onRead: function(line) { root.received(line) }
    }
    onExited: function(code) {
      if (root.restarting) {
        root.restarting = false
        if (root.opened) root.startHelper()
        return
      }
      if (!root.loaded && root.opened) root.received("{\"error\":\"failed\"}")
      else if (root.pressed && code !== 0)
        Quickshell.execDetached(["omarchy-notification-send", "-g", "󰍽", strings.t("notify.title"), strings.t("notify.failed")])
      if (root.pressed) {
        root.pressed = false
        root.release()
      }
    }
  }

  Timer {
    interval: 65000
    running: helper.running
    onTriggered: helper.running = false
  }

  OverlayWindow {
    id: panel
    shown: root.opened
    WlrLayershell.namespace: "jledesma44-mighty-mouse"

    MouseArea {
      anchors.fill: parent
      onClicked: root.dismiss()
    }

    Item {
      id: keyCatcher
      anchors.fill: parent
      focus: true
      LayoutMirroring.enabled: false
      LayoutMirroring.childrenInherit: true

      Keys.priority: Keys.BeforeItem
      Keys.onPressed: function(event) {
        var shift = (event.modifiers & Qt.ShiftModifier) !== 0
        if (event.key === Qt.Key_Escape) {
          root.dismiss()
        } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
          if (root.loaded) {
            if (root.mode === "labels") root.enterGrid()
            else root.leaveGrid()
          }
        } else if (event.key === Qt.Key_Backspace) {
          if (root.mode === "sub") {
            root.mode = "grid"
            root.cell = null
            root.subs = []
          } else if (root.typed.length > 0) {
            root.typed = root.typed.slice(0, -1)
          } else {
            root.dismiss()
          }
        } else if (root.mode === "sub" && (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
          root.clickAt(root.cell, shift ? "right" : "left")
        } else if (event.text && event.text.length === 1) {
          var ch = event.text.toLowerCase()
          if (ch >= "a" && ch <= "z") {
            if (root.mode === "sub") root.subKey(ch, shift ? "right" : "left")
            else root.type(ch)
          }
        }
        event.accepted = true
      }

      Repeater {
        model: root.mode === "labels" ? root.items : []

        delegate: Rectangle {
          id: tag
          required property var modelData

          readonly property bool live: root.matches(modelData.label)
          readonly property real localX: modelData.x - root.originX
          readonly property real localY: modelData.y - root.originY

          visible: live && localX + modelData.w > 0 && localY + modelData.h > 0
            && localX < panel.width && localY < panel.height
          readonly property real below: localY + modelData.h - height / 2
          readonly property real above: localY - height / 2

          x: Math.max(0, Math.min(panel.width - width, localX + (modelData.w - width) / 2))
          y: Math.max(0, below + height <= panel.height ? below : above)
          width: labelText.implicitWidth + Style.space(6)
          height: labelText.implicitHeight + Style.space(2)
          radius: Style.space(3)
          color: Commons.Color.accent
          border.width: 1
          border.color: Commons.Color.menu.background

          Row {
            id: labelText
            anchors.centerIn: parent

            Text {
              textFormat: Text.PlainText
              text: root.typed.toUpperCase()
              color: Commons.Color.menu.background
              font.family: Style.font.menuFamily
              font.pixelSize: Style.font.body
              font.bold: true
              opacity: 0.5
              visible: root.typed.length > 0
            }

            Text {
              textFormat: Text.PlainText
              text: tag.modelData.label.slice(root.typed.length).toUpperCase()
              color: Commons.Color.menu.background
              font.family: Style.font.menuFamily
              font.pixelSize: Style.font.body
              font.bold: true
            }
          }
        }
      }

      Repeater {
        model: root.mode === "grid" ? root.cells : []

        delegate: Item {
          id: gridCell
          required property var modelData

          readonly property bool live: root.matches(modelData.label)

          x: modelData.x - root.originX
          y: modelData.y - root.originY
          width: modelData.w
          height: modelData.h

          Rectangle {
            anchors.fill: parent
            color: gridCell.live && root.typed.length > 0 ? Qt.alpha(Commons.Color.accent, 0.12) : "transparent"
            border.width: 1
            border.color: Qt.alpha(Commons.Color.accent, gridCell.live ? 0.55 : 0.15)
          }

          Rectangle {
            visible: gridCell.live
            anchors.centerIn: parent
            width: gridText.implicitWidth + Style.space(8)
            height: gridText.implicitHeight + Style.space(2)
            radius: Style.space(3)
            color: Qt.alpha(Commons.Color.menu.background, 0.85)

            Text {
              id: gridText
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: gridCell.modelData.label.slice(root.typed.length).toUpperCase()
              color: Commons.Color.accent
              font.family: Style.font.menuFamily
              font.pixelSize: Style.font.body
              font.bold: true
            }
          }
        }
      }

      Item {
        visible: root.mode === "sub" && root.cell !== null
        x: root.cell ? root.cell.x - root.originX : 0
        y: root.cell ? root.cell.y - root.originY : 0
        width: root.cell ? root.cell.w : 0
        height: root.cell ? root.cell.h : 0

        Rectangle {
          anchors.fill: parent
          color: Qt.alpha(Commons.Color.menu.background, 0.55)
          border.width: 2
          border.color: Commons.Color.accent
        }

        Repeater {
          model: root.mode === "sub" ? root.subs : []

          delegate: Item {
            id: subCell
            required property var modelData

            x: modelData.x - (root.cell ? root.cell.x : 0)
            y: modelData.y - (root.cell ? root.cell.y : 0)
            width: modelData.w
            height: modelData.h

            Rectangle {
              anchors.fill: parent
              color: "transparent"
              border.width: 1
              border.color: Qt.alpha(Commons.Color.accent, 0.35)
            }

            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: subCell.modelData.label.toUpperCase()
              color: Commons.Color.accent
              font.family: Style.font.menuFamily
              font.pixelSize: Math.max(8, Math.min(Style.font.body, subCell.height - 2))
              font.bold: true
            }
          }
        }
      }

      Rectangle {
        visible: root.showLoading || root.status !== "" || root.mode !== "labels"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Style.space(48)
        width: statusText.implicitWidth + Style.space(28)
        height: statusText.implicitHeight + Style.space(14)
        radius: Style.cornerRadius
        color: Commons.Color.menu.background
        border.width: 1
        border.color: Commons.Color.menu.border

        Text {
          id: statusText
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: root.status ? strings.t("status." + root.status)
            : root.mode === "grid" ? strings.t("hint.grid")
            : root.mode === "sub" ? strings.t("hint.sub")
            : strings.t("status.loading")
          color: Commons.Color.menu.text
          font.family: Style.font.menuFamily
          font.pixelSize: Style.font.body
        }
      }
    }
  }
}
