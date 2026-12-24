import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Keys.js" as KeyNames

Panel {
  id: root
  moduleName: "jledesma44.mighty-mouse"
  ipcTarget: "jledesma44.mighty-mouse.settings"
  manageIpc: false

  property string tab: "general"
  property int cursorRow: 0
  property bool cursorActive: false
  property bool launchAtLogin: true
  property bool accessibilityLive: false
  property string keybind: "SUPER + SEMICOLON"
  property bool clickAuto: true
  property string scrollKeybind: "SUPER + APOSTROPHE"
  property string scrollSpeed: "normal"
  property string searchKeybind: "SUPER + PERIOD"
  property string pointerKeybind: "SUPER + P"
  property bool recording: false
  property string recordingField: ""
  property string keybindError: ""
  property string errorField: ""
  property string takenBy: ""
  property bool busy: false
  property var queue: []

  readonly property string settingsPath: Qt.resolvedUrl("bin/settings").toString().replace(/^file:\/\//, "")
  readonly property var tabs: ["general", "clicking", "scrolling", "search", "pointer"]
  readonly property int rowCount: tab === "general" ? 3 : tab === "scrolling" ? 2 : 1

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  function open() {
    root.cursorActive = false
    root.cursorRow = 0
    root.keybindError = ""
    root.runSettings(["get"])
    root.controller.show()
  }

  function close() {
    if (root.recording) root.stopRecording(true)
    root.controller.hide()
  }

  function toggle() {
    if (root.opened) root.close()
    else root.open()
  }

  function runSettings(args) {
    if (settingsProc.running) {
      root.queue = root.queue.concat([args])
      return
    }
    root.busy = true
    settingsProc.command = [root.settingsPath].concat(args)
    settingsProc.running = true
  }

  function applyState(line) {
    var data
    try { data = JSON.parse(line) } catch (e) { return }
    if (!data || typeof data !== "object") return
    if (typeof data.launch_at_login === "boolean") root.launchAtLogin = data.launch_at_login
    if (typeof data.accessibility_live === "boolean") root.accessibilityLive = data.accessibility_live
    if (typeof data.keybind === "string" && data.keybind.length <= 64) root.keybind = data.keybind
    if (data.click_mode === "auto" || data.click_mode === "focus") root.clickAuto = data.click_mode === "auto"
    if (typeof data.scroll_keybind === "string" && data.scroll_keybind.length <= 64) root.scrollKeybind = data.scroll_keybind
    if (["slow", "normal", "fast"].indexOf(data.scroll_speed) >= 0) root.scrollSpeed = data.scroll_speed
    if (typeof data.search_keybind === "string" && data.search_keybind.length <= 64) root.searchKeybind = data.search_keybind
    if (typeof data.pointer_keybind === "string" && data.pointer_keybind.length <= 64) root.pointerKeybind = data.pointer_keybind
    root.errorField = ["scroll_keybind", "search_keybind", "pointer_keybind"].indexOf(data.field) >= 0 ? data.field : "keybind"
    if (data.error === "taken") {
      root.keybindError = "taken"
      root.takenBy = typeof data.taken_by === "string" ? data.taken_by.slice(0, 80) : ""
    } else if (data.error === "invalid") {
      root.keybindError = "invalid"
    }
  }

  function activate(row) {
    root.cursorRow = row
    if (root.tab === "clicking") {
      if (row === 0) root.runSettings(["set", "click_mode", root.clickAuto ? "focus" : "auto"])
      return
    }
    if (root.tab === "search") {
      if (row === 0) root.startRecording("search_keybind")
      return
    }
    if (root.tab === "pointer") {
      if (row === 0) root.startRecording("pointer_keybind")
      return
    }
    if (root.tab === "scrolling") {
      if (row === 0) root.startRecording("scroll_keybind")
      else if (row === 1) {
        var speeds = ["slow", "normal", "fast"]
        root.runSettings(["set", "scroll_speed", speeds[(speeds.indexOf(root.scrollSpeed) + 1) % speeds.length]])
      }
      return
    }
    if (row === 0) root.runSettings(["set", "launch_at_login", root.launchAtLogin ? "false" : "true"])
    else if (row === 1) root.runSettings(["set", "accessibility", root.accessibilityLive ? "false" : "true"])
    else if (row === 2) root.startRecording("keybind")
  }

  function startRecording(field) {
    if (root.recording) return
    root.keybindError = ""
    root.recordingField = field
    root.errorField = field
    root.recording = true
    root.runSettings(["suspend"])
  }

  function stopRecording(cancelled, combo) {
    if (!root.recording) return
    root.recording = false
    if (cancelled || !combo) root.runSettings(["resume"])
    else root.runSettings(["set", root.recordingField, combo])
  }

  function switchTab(dx) {
    var i = root.tabs.indexOf(root.tab) + dx
    if (i < 0 || i >= root.tabs.length) return
    root.tab = root.tabs[i]
    root.cursorRow = 0
  }

  function moveCursor(dy) {
    if (!root.cursorActive) {
      root.cursorActive = true
      return
    }
    root.cursorRow = Math.max(0, Math.min(root.rowCount - 1, root.cursorRow + dy))
  }

  Process {
    id: settingsProc
    stdout: SplitParser {
      onRead: function(line) { root.applyState(line) }
    }
    onExited: {
      root.busy = false
      if (root.queue.length > 0) {
        var next = root.queue[0]
        root.queue = root.queue.slice(1)
        root.runSettings(next)
      }
    }
  }

  ShellIpc {
    target: "jledesma44.mighty-mouse.settings"

    function open(): void { root.open() }
    function close(): void { root.close() }
    function toggle(): void { root.toggle() }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰍽"
    tooltipText: strings.t("bar.tooltip")
    onPressed: function(b) {
      if (b === Qt.RightButton) Quickshell.execDetached(["omarchy-shell", "shell", "toggle", "jledesma44.mighty-mouse"])
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(460))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      implicitHeight: column.implicitHeight
      blocked: root.recording
      onMoveRequested: function(dx, dy) {
        if (dx !== 0) root.switchTab(dx)
        else if (dy !== 0) root.moveCursor(dy)
      }
      onActivateRequested: if (root.cursorActive) root.activate(root.cursorRow)
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Connections {
        target: root
        function onRecordingChanged() {
          if (root.recording) recorder.forceActiveFocus()
          else keyCatcher.forceActiveFocus()
        }
      }

      Item {
        id: recorder
        width: 0
        height: 0
        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function(event) {
          event.accepted = true
          if (!root.recording) return
          if (event.key === Qt.Key_Escape && !(event.modifiers & (Qt.MetaModifier | Qt.ControlModifier | Qt.AltModifier))) {
            root.stopRecording(true)
            return
          }
          var combo = KeyNames.combo(event.key, event.modifiers)
          if (combo === null) return
          if (combo === "") {
            root.keybindError = "needsModifier"
            return
          }
          root.stopRecording(false, combo)
        }
      }

      Column {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Style.space(12)

        Row {
          spacing: Style.space(10)

          Text {
            textFormat: Text.PlainText
            text: "󰍽"
            color: root.bar ? root.bar.foreground : Commons.Color.foreground
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            font.pixelSize: Style.font.title
            anchors.verticalCenter: parent.verticalCenter
          }

          Text {
            textFormat: Text.PlainText
            text: strings.t("panel.title")
            color: root.bar ? root.bar.foreground : Commons.Color.foreground
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            font.pixelSize: Style.font.title
            font.bold: true
            anchors.verticalCenter: parent.verticalCenter
          }
        }

        ButtonGroup {
          options: [
            { value: "general", label: strings.t("tab.general") },
            { value: "clicking", label: strings.t("tab.clicking") },
            { value: "scrolling", label: strings.t("tab.scrolling") },
            { value: "search", label: strings.t("tab.search") },
            { value: "pointer", label: strings.t("tab.pointer") }
          ]
          value: root.tab
          focusable: false
          onChanged: function(value) {
            root.tab = value
            root.cursorRow = 0
          }
        }

        Column {
          visible: root.tab === "clicking"
          width: parent.width
          spacing: Style.space(8)

          Toggle {
            width: parent.width
            label: strings.t("clicking.auto")
            description: root.clickAuto ? strings.t("clicking.autoOn") : strings.t("clicking.autoOff")
            checked: root.clickAuto
            hasCursor: root.cursorActive && root.tab === "clicking" && root.cursorRow === 0
            onClicked: root.activate(0)
          }
        }

        Column {
          visible: root.tab === "search"
          width: parent.width
          spacing: Style.space(8)

          KeyRow {
            width: parent.width
            tabName: "search"
            rowIndex: 0
            field: "search_keybind"
            title: strings.t("search.keybind")
            hint: strings.t("search.keybindHint")
            cap: KeyNames.pretty(root.searchKeybind)
          }
        }

        Column {
          visible: root.tab === "pointer"
          width: parent.width
          spacing: Style.space(8)

          KeyRow {
            width: parent.width
            tabName: "pointer"
            rowIndex: 0
            field: "pointer_keybind"
            title: strings.t("pointer.keybind")
            hint: strings.t("pointer.keybindHint")
            cap: KeyNames.pretty(root.pointerKeybind)
          }
        }

        Column {
          visible: root.tab === "scrolling"
          width: parent.width
          spacing: Style.space(8)

          KeyRow {
            width: parent.width
            tabName: "scrolling"
            rowIndex: 0
            field: "scroll_keybind"
            title: strings.t("scrolling.keybind")
            hint: strings.t("scrolling.keybindHint")
            cap: KeyNames.pretty(root.scrollKeybind)
          }

          KeyRow {
            width: parent.width
            tabName: "scrolling"
            rowIndex: 1
            title: strings.t("scrolling.speed")
            hint: strings.t("scrolling.speedHint")
            cap: strings.t("scrolling.speed." + root.scrollSpeed)
          }
        }

        Column {
          visible: root.tab === "general"
          width: parent.width
          spacing: Style.space(8)

          Toggle {
            width: parent.width
            label: strings.t("general.launch")
            description: strings.t("general.launchHint").arg(KeyNames.pretty(root.keybind))
            checked: root.launchAtLogin
            hasCursor: root.cursorActive && root.tab === "general" && root.cursorRow === 0
            onClicked: root.activate(0)
          }

          Toggle {
            width: parent.width
            label: strings.t("general.accessibility")
            description: root.accessibilityLive ? strings.t("general.accessibilityOn") : strings.t("general.accessibilityOff")
            checked: root.accessibilityLive
            hasCursor: root.cursorActive && root.tab === "general" && root.cursorRow === 1
            onClicked: root.activate(1)
          }

          KeyRow {
            width: parent.width
            tabName: "general"
            rowIndex: 2
            field: "keybind"
            title: strings.t("general.keybind")
            hint: strings.t("general.keybindHint")
            cap: KeyNames.pretty(root.keybind)
          }
        }
      }
    }
  }

  component KeyRow: BorderSurface {
    id: keyRow
    property string tabName: ""
    property int rowIndex: 0
    property string field: ""
    property string title: ""
    property string hint: ""
    property string cap: ""
    readonly property bool live: field !== "" && root.recording && root.recordingField === field
    readonly property bool failed: field !== "" && root.keybindError !== "" && root.errorField === field && !root.recording
    readonly property bool hot: (root.cursorActive && root.tab === tabName && root.cursorRow === rowIndex) || keyMouse.containsMouse || live
    readonly property color fg: root.bar ? root.bar.foreground : Commons.Color.foreground
    implicitHeight: Math.max(54, keyContent.implicitHeight + Style.spacing.huge)
    radius: Style.cornerRadius
    color: Style.controlFill(false, hot, fg, Commons.Color.accent)
    borderSpec: Border.controlSpec(live ? "focus" : (hot ? "hover-cursor" : "normal"), fg, Commons.Color.accent)

    Row {
      id: keyContent
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: keyRow.borderLeft + Style.spacing.rowPaddingX
      anchors.rightMargin: keyRow.borderRight + Style.spacing.rowPaddingX
      spacing: Style.spacing.rowPaddingX

      Column {
        width: parent.width - keycap.width - parent.spacing
        spacing: Style.spacing.xs
        anchors.verticalCenter: parent.verticalCenter

        Text {
          textFormat: Text.PlainText
          text: keyRow.title
          color: keyRow.fg
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.subtitle
          font.bold: true
          width: parent.width
          elide: Text.ElideRight
        }

        Text {
          textFormat: Text.PlainText
          text: keyRow.live ? strings.t("general.keybindRecording")
            : keyRow.failed && root.keybindError === "taken" ? strings.t("general.keybindTaken").arg(root.takenBy)
            : keyRow.failed && root.keybindError === "invalid" ? strings.t("general.keybindInvalid")
            : keyRow.failed && root.keybindError === "needsModifier" ? strings.t("general.keybindNeedsModifier")
            : keyRow.hint
          color: keyRow.failed ? Commons.Color.accent : Qt.darker(keyRow.fg, 1.5)
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
          width: parent.width
        }
      }

      Rectangle {
        id: keycap
        anchors.verticalCenter: parent.verticalCenter
        width: keycapText.implicitWidth + Style.space(16)
        height: keycapText.implicitHeight + Style.space(8)
        radius: Style.cornerRadius > 0 ? Style.space(4) : 0
        color: keyRow.live ? Commons.Color.accent : Qt.alpha(keyRow.fg, 0.08)
        border.width: 1
        border.color: Qt.alpha(keyRow.fg, 0.25)

        Text {
          id: keycapText
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: keyRow.live ? strings.t("general.keybindPress") : keyRow.cap
          color: keyRow.live ? Commons.Color.menu.background : keyRow.fg
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.body
          font.bold: true
        }
      }
    }

    MouseArea {
      id: keyMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: {
        root.tab = keyRow.tabName
        root.activate(keyRow.rowIndex)
      }
    }
  }
}
