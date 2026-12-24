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
  property var selected: null
  property var selectedSub: null
  property string clickMode: "auto"
  property var areas: []
  property int areaIndex: -1
  property int scrollStep: 30
  property bool rescanning: false
  property string query: ""
  property var searchHits: []
  property int matchIndex: 0
  property string scrollAddress: ""
  property bool holdD: false
  property bool holdS: false
  property bool holdF: false
  property bool holdC: false
  property bool holdH: false
  property bool holdJ: false
  property bool holdK: false
  property bool holdL: false
  property string pointerFlash: ""
  property bool pointerRestart: false

  readonly property string helperPath: Qt.resolvedUrl("bin/scan").toString().replace(/^file:\/\//, "")
  readonly property string clickPath: Qt.resolvedUrl("bin/click").toString().replace(/^file:\/\//, "")
  readonly property string scrollPath: Qt.resolvedUrl("bin/scroll").toString().replace(/^file:\/\//, "")
  readonly property string pointerPath: Qt.resolvedUrl("bin/pointer").toString().replace(/^file:\/\//, "")
  readonly property bool pointerDirs: holdH || holdJ || holdK || holdL
  readonly property int originX: panel.screen ? panel.screen.x : 0
  readonly property int originY: panel.screen ? panel.screen.y : 0
  readonly property var screenRect: panel.screen
    ? { x: panel.screen.x, y: panel.screen.y, w: panel.screen.width, h: panel.screen.height }
    : null

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  FileView {
    id: settingsFile
    path: Quickshell.env("HOME") + "/.config/omarchy/mighty-mouse.json"
    printErrors: false
    onLoaded: {
      var data = null
      try { data = JSON.parse(settingsFile.text()) } catch (e) {}
      root.clickMode = data && data.click_mode === "focus" ? "focus" : "auto"
      var steps = { slow: 15, normal: 30, fast: 60 }
      root.scrollStep = data && steps[data.scroll_speed] ? steps[data.scroll_speed] : 30
    }
    onLoadFailed: {
      root.clickMode = "auto"
      root.scrollStep = 30
    }
  }

  function open(payloadJson) {
    var payload = {}
    try { payload = JSON.parse(payloadJson || "{}") || {} } catch (e) {}
    root.typed = ""
    root.pressed = false
    root.items = []
    root.status = ""
    root.loaded = false
    root.showLoading = false
    root.mode = ["scroll", "search", "pointer"].indexOf(payload.mode) >= 0 ? payload.mode : "labels"
    root.query = ""
    root.searchHits = []
    root.matchIndex = 0
    root.areas = []
    root.areaIndex = -1
    root.rescanning = false
    root.scrollAddress = ""
    rescanTimer.stop()
    if (root.mode === "scroll") Quickshell.execDetached([root.scrollPath, "save"])
    root.win = null
    root.cells = []
    root.cell = null
    root.subs = []
    root.selected = null
    root.selectedSub = null
    settingsFile.reload()
    root.releaseHolds()
    root.pointerFlash = ""
    root.opened = true
    if (root.mode === "pointer") {
      root.loaded = true
      if (pointer.running) {
        root.pointerRestart = true
        pointer.running = false
      } else {
        root.startPointer()
      }
      Qt.callLater(function() { keyCatcher.forceActiveFocus() })
      return
    }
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
    if (root.opened && root.mode === "scroll") Quickshell.execDetached([root.scrollPath, "restore"])
    root.releaseHolds()
    if (pointer.running && pointer.stdinEnabled) {
      pointer.write("quit\n")
      pointer.stdinEnabled = false
    }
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

  function send(line, keepOpen) {
    if (!helper.running || !helper.stdinEnabled) return
    helper.write(line + "\n")
    if (!keepOpen) helper.stdinEnabled = false
  }

  function received(line) {
    if (root.loaded) return
    root.loaded = true
    loadingDelay.stop()
    root.showLoading = false
    if (root.mode === "scroll") {
      var found = Labels.parseAreas(line)
      if (root.rescanning) {
        root.rescanning = false
        if (found.error) return
        var old = root.areas[root.areaIndex]
        var keep = found.areas.length === root.areas.length ? root.areaIndex : -1
        if (keep < 0 && old) {
          var c = Labels.center(old)
          keep = 0
          for (var n = 0; n < found.areas.length; n++) {
            var b = found.areas[n]
            if (c.x >= b.x && c.x < b.x + b.w && c.y >= b.y && c.y < b.y + b.h) keep = n
          }
        }
        root.areas = found.areas
        root.areaIndex = Math.max(0, Math.min(keep, found.areas.length - 1))
        return
      }
      root.areas = found.areas
      root.areaIndex = found.selected
      root.scrollAddress = found.address
      if (found.error) {
        root.status = found.error
        statusClose.restart()
      }
      return
    }
    var result = Labels.parse(line)
    root.items = result.items || []
    root.win = result.window
    if (root.mode === "search") {
      if (result.error) {
        root.status = result.error === "noWindow" ? "noWindow" : "nothingToSearch"
        statusClose.restart()
      }
      return
    }
    if (!result.error) return
    if (result.error === "noWindow" || root.win) {
      root.enterGrid()
    } else {
      root.status = result.error
      statusClose.restart()
    }
  }

  function enterGrid() {
    root.selected = null
    root.selectedSub = null
    root.typed = ""
    root.cell = null
    root.subs = []
    root.cells = Labels.grid(root.win || root.screenRect)
    root.mode = root.cells.length ? "grid" : "labels"
  }

  function leaveGrid() {
    if (root.items.length === 0) return
    root.selectedSub = null
    root.typed = ""
    root.cell = null
    root.subs = []
    root.mode = "labels"
  }

  function matches(label) {
    return label.indexOf(root.typed) === 0
  }

  function type(ch, button) {
    if (!root.loaded) return
    var list = root.mode === "grid" ? root.cells : root.items
    if (list.length === 0) return
    if (root.selected) {
      root.selected = null
      root.typed = ""
    }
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
    } else if (button === "middle") {
      root.clickAt(hit, "middle")
    } else if (root.clickMode === "focus") {
      root.selected = hit
      root.send("focus " + hit.index, true)
    } else {
      root.activate(hit)
    }
  }

  function setQuery(q) {
    root.query = q.slice(0, 60)
    root.searchHits = Labels.search(root.items, root.query)
    root.matchIndex = 0
  }

  function searchKey(event, button) {
    if (event.key === Qt.Key_Escape) {
      root.dismiss()
    } else if (event.key === Qt.Key_Backspace) {
      if (root.query.length > 0) root.setQuery(root.query.slice(0, -1))
      else if (root.items.length > 0) root.mode = "labels"
      else root.dismiss()
    } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Down) {
      if (root.searchHits.length) root.matchIndex = (root.matchIndex + 1) % root.searchHits.length
    } else if (event.key === Qt.Key_Backtab || event.key === Qt.Key_Up) {
      if (root.searchHits.length) root.matchIndex = (root.matchIndex + root.searchHits.length - 1) % root.searchHits.length
    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
      var hit = root.searchHits[root.matchIndex]
      if (!hit) return
      if (button === "left") root.activate(hit)
      else root.clickAt(hit, button)
    } else if (!(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
               && event.text && event.text.length === 1 && event.text >= " ") {
      root.setQuery(root.query + event.text)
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
    if (i < 0 || !root.subs[i]) return
    if (root.clickMode !== "focus") {
      root.clickAt(root.subs[i], button)
      return
    }
    root.selectedSub = root.subs[i]
    var p = Labels.center(root.subs[i])
    Quickshell.execDetached([root.clickPath, String(p.x), String(p.y), "move"])
  }

  function confirm(button) {
    if (root.mode === "labels" && root.selected) {
      if (button === "middle") root.clickAt(root.selected, "middle")
      else root.activate(root.selected)
    }
    else if (root.mode === "sub") root.clickAt(root.selectedSub || root.cell, button)
  }

  function scrollBy(dy, dx) {
    var a = root.areas[root.areaIndex]
    if (!a) return
    if (a.axis === "vertical") dx = 0
    if (a.axis === "horizontal" && dx === 0) {
      dx = dy
      dy = 0
    }
    var p = Labels.center(a)
    Quickshell.execDetached([root.scrollPath, String(p.x), String(p.y), String(Math.round(dy)), String(Math.round(dx))])
    rescanTimer.restart()
  }

  function releaseHolds() {
    root.holdD = false
    root.holdS = false
    root.holdF = false
    root.holdC = false
    root.holdH = false
    root.holdJ = false
    root.holdK = false
    root.holdL = false
  }

  function startPointer() {
    pointer.stdinEnabled = true
    pointer.running = true
  }

  function pointerSend(line) {
    if (pointer.running && pointer.stdinEnabled) pointer.write(line + "\n")
  }

  function pointerKey(event, down) {
    if (event.isAutoRepeat) return
    var k = event.key
    if (k === Qt.Key_D) root.holdD = down
    else if (k === Qt.Key_S) root.holdS = down
    else if (k === Qt.Key_F) root.holdF = down
    else if (k === Qt.Key_C) root.holdC = down
    else if (k === Qt.Key_H) root.holdH = down
    else if (k === Qt.Key_J) root.holdJ = down
    else if (k === Qt.Key_K) root.holdK = down
    else if (k === Qt.Key_L) root.holdL = down
    if (!down) return
    if (k === Qt.Key_Escape || k === Qt.Key_Return || k === Qt.Key_Enter) {
      root.dismiss()
    } else if (root.holdD && (k === Qt.Key_V || k === Qt.Key_N)) {
      var button = k === Qt.Key_N ? "right" : (event.modifiers & Qt.ControlModifier) ? "middle" : "left"
      root.pointerSend("click " + button)
      root.pointerFlash = button
      flashTimer.restart()
    }
  }

  function scrollKey(event) {
    var step = root.scrollStep
    var t = event.text
    if (event.key === Qt.Key_Escape || event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
      root.dismiss()
    } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
      if (root.areas.length === 0) return
      var back = event.key === Qt.Key_Backtab || (event.modifiers & Qt.ShiftModifier)
      root.areaIndex = (root.areaIndex + (back ? root.areas.length - 1 : 1)) % root.areas.length
    } else if (t >= "1" && t <= "9") {
      var i = Number(t) - 1
      if (i < root.areas.length) root.areaIndex = i
    } else if (t === "j" || event.key === Qt.Key_Down) {
      root.scrollBy(step, 0)
    } else if (t === "k" || event.key === Qt.Key_Up) {
      root.scrollBy(-step, 0)
    } else if (t === "l" || event.key === Qt.Key_Right) {
      root.scrollBy(0, step)
    } else if (t === "h" || event.key === Qt.Key_Left) {
      root.scrollBy(0, -step)
    } else if (t === "d" || event.key === Qt.Key_PageDown) {
      root.scrollBy(step * 6, 0)
    } else if (t === "u" || event.key === Qt.Key_PageUp) {
      root.scrollBy(-step * 6, 0)
    } else if (t === "G" || event.key === Qt.Key_End) {
      root.scrollBy(step * 300, 0)
    } else if (t === "g" || event.key === Qt.Key_Home) {
      root.scrollBy(-step * 300, 0)
    }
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
    id: rescanTimer
    interval: 450
    onTriggered: {
      if (!root.opened || root.mode !== "scroll") return
      if (helper.running) {
        restart()
        return
      }
      root.rescanning = true
      root.startHelper()
    }
  }

  Timer {
    id: statusClose
    interval: 1600
    onTriggered: root.dismiss()
  }

  Timer {
    id: moveTimer
    interval: 16
    repeat: true
    triggeredOnStart: true
    running: root.opened && root.mode === "pointer" && root.holdD && !root.holdC && root.pointerDirs
    onTriggered: {
      var dx = (root.holdL ? 1 : 0) - (root.holdH ? 1 : 0)
      var dy = (root.holdJ ? 1 : 0) - (root.holdK ? 1 : 0)
      if (dx === 0 && dy === 0) return
      var speed = root.holdS ? 1.5 : root.holdF ? 24 : 7
      if (dx !== 0 && dy !== 0) speed *= 0.7071
      root.pointerSend("move " + (dx * speed).toFixed(2) + " " + (dy * speed).toFixed(2))
    }
  }

  Timer {
    id: wheelTimer
    interval: 50
    repeat: true
    triggeredOnStart: true
    running: root.opened && root.mode === "pointer" && root.holdD && root.holdC && root.pointerDirs
    onTriggered: {
      var dx = (root.holdL ? 1 : 0) - (root.holdH ? 1 : 0)
      var dy = (root.holdJ ? 1 : 0) - (root.holdK ? 1 : 0)
      if (dx === 0 && dy === 0) return
      var step = Math.max(1, Math.round(root.scrollStep / 2 * (root.holdS ? 0.5 : root.holdF ? 2 : 1)))
      root.pointerSend("scroll " + (dy * step) + " " + (dx * step))
    }
  }

  Timer {
    id: focusLostTimer
    interval: 150
    onTriggered: {
      if (root.opened && root.mode === "pointer" && !keyCatcher.activeFocus) root.dismiss()
    }
  }

  Timer {
    id: flashTimer
    interval: 700
    onTriggered: root.pointerFlash = ""
  }

  Process {
    id: pointer
    command: [root.pointerPath]
    onExited: {
      if (!root.pointerRestart) return
      root.pointerRestart = false
      if (root.opened && root.mode === "pointer") root.startPointer()
    }
  }

  Process {
    id: helper
    command: root.mode !== "scroll" ? [root.helperPath]
      : root.scrollAddress ? [root.helperPath, "--scroll", "--address", root.scrollAddress]
      : [root.helperPath, "--scroll"]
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
    mask: root.mode === "scroll" || root.mode === "pointer" ? passThrough : null

    Region { id: passThrough }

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
        var ctrl = (event.modifiers & Qt.ControlModifier) !== 0
        var button = ctrl ? "middle" : shift ? "right" : "left"
        if (root.mode === "pointer") {
          root.pointerKey(event, true)
          event.accepted = true
          return
        }
        if (root.mode === "scroll") {
          root.scrollKey(event)
          event.accepted = true
          return
        }
        if (root.mode === "search") {
          root.searchKey(event, button)
          event.accepted = true
          return
        }
        if (event.key === Qt.Key_Slash && root.mode === "labels" && root.loaded && root.items.length > 0) {
          root.selected = null
          root.typed = ""
          root.mode = "search"
          root.setQuery("")
          event.accepted = true
          return
        }
        if (event.key === Qt.Key_Escape) {
          root.dismiss()
        } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
          if (root.loaded) {
            if (root.mode === "labels") root.enterGrid()
            else root.leaveGrid()
          }
        } else if (event.key === Qt.Key_Backspace) {
          if (root.selected) {
            root.selected = null
            root.typed = root.typed.slice(0, -1)
          } else if (root.selectedSub) {
            root.selectedSub = null
          } else if (root.mode === "sub") {
            root.mode = "grid"
            root.cell = null
            root.subs = []
          } else if (root.typed.length > 0) {
            root.typed = root.typed.slice(0, -1)
          } else {
            root.dismiss()
          }
        } else if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
          root.confirm(button)
        } else if (ctrl && event.key >= Qt.Key_A && event.key <= Qt.Key_Z) {
          var key = String.fromCharCode(event.key).toLowerCase()
          if (root.mode === "sub") root.subKey(key, button)
          else root.type(key, button)
        } else if (event.text && event.text.length === 1) {
          var ch = event.text.toLowerCase()
          if (ch >= "a" && ch <= "z") {
            if (root.mode === "sub") root.subKey(ch, button)
            else root.type(ch, button)
          }
        }
        event.accepted = true
      }

      onActiveFocusChanged: {
        if (activeFocus || root.mode !== "pointer") return
        root.releaseHolds()
        if (root.opened) focusLostTimer.restart()
      }

      Keys.onReleased: function(event) {
        if (root.mode !== "pointer") return
        root.pointerKey(event, false)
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
        model: root.mode === "scroll" ? root.areas : []

        delegate: Item {
          id: area
          required property var modelData
          required property int index
          readonly property bool chosen: index === root.areaIndex

          x: modelData.x - root.originX
          y: modelData.y - root.originY
          width: modelData.w
          height: modelData.h

          Rectangle {
            anchors.fill: parent
            color: area.chosen ? Qt.alpha(Commons.Color.accent, 0.06) : "transparent"
            border.width: area.chosen ? 3 : 1
            border.color: Qt.alpha(Commons.Color.accent, area.chosen ? 1 : 0.5)
            radius: Style.space(4)
          }

          Rectangle {
            x: Style.space(6)
            y: Style.space(6)
            width: areaText.implicitWidth + Style.space(12)
            height: areaText.implicitHeight + Style.space(4)
            radius: Style.space(3)
            color: area.chosen ? Commons.Color.accent : Commons.Color.menu.background
            border.width: 1
            border.color: Commons.Color.accent

            Text {
              id: areaText
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: area.modelData.label
              color: area.chosen ? Commons.Color.menu.background : Commons.Color.accent
              font.family: Style.font.menuFamily
              font.pixelSize: Style.font.body
              font.bold: true
            }
          }
        }
      }

      Repeater {
        model: root.mode === "search" ? root.searchHits : []

        delegate: Rectangle {
          required property var modelData
          required property int index
          readonly property bool chosen: index === root.matchIndex
          x: modelData.x - root.originX - Style.space(2)
          y: modelData.y - root.originY - Style.space(2)
          width: modelData.w + Style.space(4)
          height: modelData.h + Style.space(4)
          radius: Style.space(4)
          color: chosen ? Qt.alpha(Commons.Color.accent, 0.18) : "transparent"
          border.width: chosen ? 3 : 1
          border.color: Qt.alpha(Commons.Color.accent, chosen ? 1 : 0.6)
        }
      }

      Rectangle {
        visible: root.mode === "labels" && root.selected !== null
        x: root.selected ? root.selected.x - root.originX - Style.space(2) : 0
        y: root.selected ? root.selected.y - root.originY - Style.space(2) : 0
        width: root.selected ? root.selected.w + Style.space(4) : 0
        height: root.selected ? root.selected.h + Style.space(4) : 0
        radius: Style.space(4)
        color: Qt.alpha(Commons.Color.accent, 0.12)
        border.width: 2
        border.color: Commons.Color.accent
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
              readonly property bool chosen: root.selectedSub !== null && root.selectedSub.label === subCell.modelData.label
              color: chosen ? Qt.alpha(Commons.Color.accent, 0.3) : "transparent"
              border.width: chosen ? 2 : 1
              border.color: Qt.alpha(Commons.Color.accent, chosen ? 1 : 0.35)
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
        visible: root.showLoading || root.status !== "" || root.mode !== "labels" || root.selected !== null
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
            : root.mode === "search" ? (!root.loaded ? strings.t("status.loading")
              : root.query === "" ? strings.t("search.prompt")
              : root.searchHits.length === 0 ? strings.t("search.none").arg(root.query)
              : root.searchHits.length === 1 ? strings.t("search.one").arg(root.query)
              : strings.t("search.many").arg(root.query).arg(root.matchIndex + 1).arg(root.searchHits.length))
            : root.mode === "pointer" ? (root.pointerFlash ? strings.t("pointer.clicked." + root.pointerFlash)
              : !root.holdD ? strings.t("pointer.hint")
              : root.holdC ? strings.t("pointer.scrolling")
              : root.holdS ? strings.t("pointer.slow")
              : root.holdF ? strings.t("pointer.fast")
              : strings.t("pointer.moving"))
            : root.mode === "scroll" ? (root.loaded ? strings.t(root.areas.length > 1 ? "hint.scrollMany" : "hint.scroll") : strings.t("status.loadingAreas"))
            : root.selected || root.selectedSub ? strings.t("hint.selected")
            : root.mode === "grid" ? strings.t("hint.grid")
            : root.mode === "sub" ? strings.t(root.clickMode === "focus" ? "hint.subFocus" : "hint.sub")
            : strings.t("status.loading")
          color: Commons.Color.menu.text
          font.family: Style.font.menuFamily
          font.pixelSize: Style.font.body
        }
      }
    }
  }
}
