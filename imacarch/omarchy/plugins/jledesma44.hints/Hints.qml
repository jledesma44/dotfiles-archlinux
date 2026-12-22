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

  readonly property string helperPath: Qt.resolvedUrl("bin/hints-helper").toString().replace(/^file:\/\//, "")
  readonly property int originX: panel.screen ? panel.screen.x : 0
  readonly property int originY: panel.screen ? panel.screen.y : 0

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function open(payloadJson) {
    root.typed = ""
    root.pressed = false
    root.items = []
    root.status = ""
    root.loaded = false
    root.showLoading = false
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
      root.shell.hide((root.manifest && root.manifest.id) || "jledesma44.hints")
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
    root.status = result.error || ""
    if (root.status) statusClose.restart()
  }

  function matches(label) {
    return label.indexOf(root.typed) === 0
  }

  function type(ch) {
    if (!root.loaded || root.items.length === 0) return
    var next = root.typed + ch
    var hit = null
    var any = false
    for (var i = 0; i < root.items.length; i++) {
      var label = root.items[i].label
      if (label.indexOf(next) !== 0) continue
      any = true
      if (label === next) hit = root.items[i]
    }
    if (!any) return
    root.typed = next
    if (hit) root.activate(hit)
  }

  function activate(item) {
    root.opened = false
    root.pressed = true
    root.send("press " + item.index)
    pressTimeout.restart()
  }

  function release() {
    pressTimeout.stop()
    if (root.shell && typeof root.shell.hide === "function")
      root.shell.hide((root.manifest && root.manifest.id) || "jledesma44.hints")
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
    WlrLayershell.namespace: "jledesma44-hints"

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
        if (event.key === Qt.Key_Escape) {
          root.dismiss()
        } else if (event.key === Qt.Key_Backspace) {
          if (root.typed.length > 0) root.typed = root.typed.slice(0, -1)
          else root.dismiss()
        } else if (event.text && event.text.length === 1) {
          var ch = event.text.toLowerCase()
          if (ch >= "a" && ch <= "z") root.type(ch)
        }
        event.accepted = true
      }

      Repeater {
        model: root.items

        delegate: Rectangle {
          id: tag
          required property var modelData

          readonly property bool live: root.matches(modelData.label)
          readonly property real localX: modelData.x - root.originX
          readonly property real localY: modelData.y - root.originY

          visible: live && localX + modelData.w > 0 && localY + modelData.h > 0
            && localX < panel.width && localY < panel.height
          x: Math.max(0, Math.min(panel.width - width, localX + Math.min(Style.space(2), modelData.w / 4)))
          y: Math.max(0, Math.min(panel.height - height, localY + (modelData.h - height) / 2))
          width: labelText.implicitWidth + Style.space(10)
          height: labelText.implicitHeight + Style.space(4)
          radius: Style.space(4)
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
              font.pixelSize: Style.font.subtitle
              font.bold: true
              opacity: 0.5
              visible: root.typed.length > 0
            }

            Text {
              textFormat: Text.PlainText
              text: tag.modelData.label.slice(root.typed.length).toUpperCase()
              color: Commons.Color.menu.background
              font.family: Style.font.menuFamily
              font.pixelSize: Style.font.subtitle
              font.bold: true
            }
          }
        }
      }

      Rectangle {
        visible: root.showLoading || root.status !== ""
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
          text: root.status ? strings.t("status." + root.status) : strings.t("status.loading")
          color: Commons.Color.menu.text
          font.family: Style.font.menuFamily
          font.pixelSize: Style.font.body
        }
      }
    }
  }
}
