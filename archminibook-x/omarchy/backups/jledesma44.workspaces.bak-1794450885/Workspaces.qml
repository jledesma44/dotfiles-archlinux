import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import qs.Commons
import qs.Ui

// Workspace indicators that show the icon of the app running in each
// workspace instead of a bare number. Empty workspaces keep their number.
// The focused workspace gets an accent underline. Cloned from
// omarchy.workspaces.
BarWidget {
  id: root
  moduleName: "omarchy.workspaces"

  // settings (this widget's shell.json layout entry):
  //   "showIcons": false  -> stock number-only rendering
  //   "iconScale": 0.62   -> icon size as a fraction of the bar thickness
  readonly property bool showIcons: root.setting("showIcons", true)
  readonly property real iconScale: root.setting("iconScale", 0.62)

  // Referenced by the icon bindings so they re-evaluate when focus moves
  // between windows inside the same workspace.
  readonly property var activeToplevel: Hyprland.activeToplevel

  readonly property var appLibrary: (root.bar && root.bar.shell) ? root.bar.shell.appLibrary : null

  function workspaceById(id) {
    var values = Hyprland.workspaces.values
    for (var i = 0; i < values.length; i++) {
      if (values[i].id === id) return values[i]
    }

    return null
  }

  function workspaceIds() {
    var ids = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]
    var values = Hyprland.workspaces.values

    for (var i = 0; i < values.length; i++) {
      var id = values[i].id
      if (id > 0 && id <= 10 && ids.indexOf(id) === -1) ids.push(id)
    }

    ids.sort(function(left, right) { return left - right })
    return ids
  }

  function focusWorkspace(id) {
    if (!root.bar) return
    root.bar.run("hyprctl dispatch " + Util.shellQuote("hl.dsp.focus({ workspace = \"" + id + "\" })"))
  }

  // The window that best represents a workspace: its activated window if it
  // has one, otherwise the most recently opened.
  function primaryToplevel(workspace) {
    if (!workspace) return null
    var values = workspace.toplevels ? workspace.toplevels.values : []
    if (!values || values.length === 0) return null
    for (var i = 0; i < values.length; i++) {
      if (values[i] && values[i].activated) return values[i]
    }
    return values[values.length - 1]
  }

  function classOf(toplevel) {
    if (!toplevel) return ""
    var ipc = toplevel.lastIpcObject
    if (ipc && (ipc.class || ipc.initialClass)) return String(ipc.class || ipc.initialClass)
    if (toplevel.wayland && toplevel.wayland.appId) return String(toplevel.wayland.appId)
    return ""
  }

  function titleOf(toplevel) {
    if (!toplevel) return ""
    if (toplevel.title) return String(toplevel.title)
    var ipc = toplevel.lastIpcObject
    return ipc && ipc.title ? String(ipc.title) : ""
  }

  // Window class -> icon file URL. Try the desktop-entry heuristic match
  // first (handles StartupWMClass quirks), then hand the name to the shell's
  // icon resolver, which also catches icons installed after the shell started.
  function iconForClass(cls) {
    if (!cls) return ""
    var iconName = cls
    try {
      var entry = DesktopEntries.heuristicLookup(cls)
      if (entry && entry.icon) iconName = entry.icon
    } catch (e) {}
    if (root.appLibrary && typeof root.appLibrary.iconSource === "function")
      return root.appLibrary.iconSource(iconName)
    var themed = Quickshell.iconPath(iconName, true)
    return themed && themed.length > 0 ? themed : Quickshell.iconPath("application-x-executable", true)
  }

  readonly property real trailingGap: root.vertical ? 0 : Style.spaceReal(1.5)

  implicitWidth: grid.implicitWidth + trailingGap
  implicitHeight: grid.implicitHeight

  GridLayout {
    id: grid
    anchors.fill: parent
    anchors.rightMargin: root.trailingGap
    columns: root.vertical ? 1 : root.workspaceIds().length
    columnSpacing: root.vertical ? 0 : Style.space(1)
    rowSpacing: root.vertical ? Style.space(2) : 0

    Repeater {
      model: root.workspaceIds()

      WidgetButton {
        id: wsButton
        required property int modelData

        readonly property var workspace: root.workspaceById(modelData)
        readonly property var toplevels: workspace && workspace.toplevels ? workspace.toplevels.values : []
        readonly property int windowCount: toplevels ? toplevels.length : 0
        readonly property bool occupied: windowCount > 0
        readonly property bool focused: Hyprland.focusedWorkspace !== null && Hyprland.focusedWorkspace.id === modelData

        // Reference activeToplevel so within-workspace focus changes refresh
        // the icon.
        readonly property var primary: (root.activeToplevel, root.primaryToplevel(workspace))
        readonly property string primaryClass: root.classOf(primary)
        readonly property string appIcon: root.showIcons && occupied ? root.iconForClass(primaryClass) : ""
        readonly property bool showIcon: appIcon.length > 0 && wsIcon.status !== Image.Error

        bar: root.bar
        // Keep the number as the underlying label (fallback + accessibility),
        // hidden whenever an icon is drawn. Focused-but-empty keeps the dot.
        text: focused ? "\uDB85\uDCFB" : (modelData === 10 ? "0" : String(modelData))
        labelVisible: !showIcon
        opacity: occupied || focused ? 1 : 0.5
        horizontalMargin: 6
        verticalPadding: 6
        fixedWidth: root.vertical ? root.barSize : (showIcon ? root.barSize : Style.space(20))
        fixedHeight: root.barSize
        tooltipText: occupied
          ? ("Workspace " + modelData + " — " + (root.titleOf(primary) || primaryClass
             || (windowCount + " window" + (windowCount === 1 ? "" : "s"))))
          : ("Workspace " + modelData)
        onPressed: function() { root.focusWorkspace(modelData) }

        Image {
          id: wsIcon
          z: -1
          anchors.centerIn: parent
          visible: wsButton.showIcon
          width: Math.round(root.barSize * root.iconScale)
          height: width
          fillMode: Image.PreserveAspectFit
          // Decode at physical pixels so PNG icons stay crisp on HiDPI.
          sourceSize.width: width * Screen.devicePixelRatio
          sourceSize.height: height * Screen.devicePixelRatio
          source: wsButton.appIcon
          asynchronous: true
          opacity: wsButton.focused ? 1 : 0.8
        }

        // Dot marker when a workspace holds more than one window.
        Rectangle {
          z: -1
          visible: wsButton.showIcon && wsButton.windowCount > 1
          width: Math.round(root.barSize * 0.12)
          height: width
          radius: width / 2
          color: root.bar ? root.bar.foreground : "white"
          anchors.right: wsIcon.right
          anchors.bottom: wsIcon.bottom
          anchors.rightMargin: -width / 3
          anchors.bottomMargin: -width / 3
        }

        // Accent underline for the focused workspace.
        Rectangle {
          z: -1
          visible: wsButton.focused && !root.vertical
          width: Math.round(root.barSize * 0.5)
          height: Math.max(2, Math.round(root.barSize * 0.06))
          radius: height / 2
          color: Color.accent
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.bottom: parent.bottom
          anchors.bottomMargin: Math.round(root.barSize * 0.08)
        }
      }
    }
  }
}
