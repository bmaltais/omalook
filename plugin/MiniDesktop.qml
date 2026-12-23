import QtQuick

// A small drawing of a desktop: a wallpaper, a window or two and a bar, in one of three layouts, painted from four colours of
// a scheme ({ background, surface, foreground, accent }). With no scheme (a look that is not installed, so it has not told
// its colours) it paints fallback colours of its own, so the picture is never empty. It is a picture only: no input, no text.
Item {
  id: root

  property string layout: "windows"   // "windows", "macos" or "omarchy"
  property var scheme: null          // { background, surface, foreground, accent } or null

  // What it paints when `scheme` is missing, per layout.
  readonly property var fallbacks: ({
    windows: { background: "#2b3f6e", surface: "#24282f", foreground: "#f3f3f3", accent: "#4cc2ff" },
    macos: { background: "#8a5a9a", surface: "#c9a0b8", foreground: "#ffffff", accent: "#ffffff" },
    omarchy: { background: "#1a1b26", surface: "#24283b", foreground: "#c0caf5", accent: "#7aa2f7" }
  })
  readonly property var colours: scheme && scheme.background ? scheme : (fallbacks[layout] || fallbacks.windows)
  readonly property color bg: colours.background
  readonly property color surface: colours.surface
  readonly property color fg: colours.foreground
  readonly property color accent: colours.accent

  // One unit: the drawing is laid out for a card 156 wide and scales with it.
  readonly property real u: width / 156

  function mix(a, b, t) { return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1) }
  function alpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }

  implicitWidth: 156
  implicitHeight: 94
  clip: true

  Rectangle {
    id: wall
    anchors.fill: parent
    gradient: Gradient {
      orientation: Gradient.Vertical
      GradientStop { position: 0; color: root.layout === "omarchy" ? root.bg : root.mix(root.bg, root.accent, root.layout === "macos" ? 0.55 : 0.15) }
      GradientStop { position: 1; color: root.layout === "omarchy" ? root.bg : root.mix(root.bg, root.accent, root.layout === "macos" ? 0.15 : 0.38) }
    }
  }

  // ---- windows: a window, a full-width taskbar
  Item {
    visible: root.layout === "windows"
    anchors.fill: parent
    Rectangle {
      x: 12 * root.u; y: 12 * root.u; width: 74 * root.u; height: 42 * root.u
      radius: 4 * root.u
      color: root.surface
      border.width: 1
      border.color: root.alpha(root.fg, 0.22)
      Rectangle {
        width: parent.width - 2; height: 9 * root.u; x: 1; y: 1
        radius: 3 * root.u
        color: root.mix(root.surface, root.fg, 0.1)
      }
    }
    // The taskbar: full width, flush with the bottom edge, square, icons centred, a clock on the right
    Rectangle {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      height: 14 * root.u
      color: root.mix(root.bg, "#000000", 0.55)
      Row {
        anchors.centerIn: parent
        spacing: 5 * root.u
        Repeater {
          model: 4
          Rectangle {
            required property int index
            width: 8 * root.u; height: width; radius: 2 * root.u
            color: index === 0 ? root.accent : root.alpha(root.fg, 0.4)
          }
        }
      }
      Column {
        anchors.right: parent.right
        anchors.rightMargin: 6 * root.u
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1.5 * root.u
        Rectangle { width: 14 * root.u; height: 2 * root.u; radius: root.u; color: root.alpha(root.fg, 0.5) }
        Rectangle { width: 10 * root.u; height: 2 * root.u; radius: root.u; color: root.alpha(root.fg, 0.35); anchors.right: parent.right }
      }
    }
  }

  // ---- macos: a menu bar, a glass window, a dock
  Item {
    visible: root.layout === "macos"
    anchors.fill: parent
    Rectangle { width: parent.width; height: 8 * root.u; color: root.alpha(root.fg, 0.28) }
    Rectangle {
      x: 14 * root.u; y: 20 * root.u; width: 76 * root.u; height: 40 * root.u
      radius: 8 * root.u
      color: root.alpha(root.fg, 0.22)
      border.width: 1
      border.color: root.alpha(root.fg, 0.38)
    }
    Rectangle {
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.bottom: parent.bottom
      anchors.bottomMargin: 5 * root.u
      width: 62 * root.u; height: 15 * root.u
      radius: 8 * root.u
      color: root.alpha(root.fg, 0.3)
      Row {
        anchors.centerIn: parent
        spacing: 5 * root.u
        Repeater {
          model: 3
          Rectangle { width: 8 * root.u; height: width; radius: 3 * root.u; color: root.fg }
        }
      }
    }
  }

  // ---- omarchy: a thin bar on top, tiled windows
  Item {
    visible: root.layout === "omarchy"
    anchors.fill: parent
    Rectangle { width: parent.width; height: 7 * root.u; color: root.mix(root.bg, "#000000", 0.35) }
    Rectangle {
      x: 7 * root.u; y: 14 * root.u; width: 68 * root.u; height: parent.height - 21 * root.u
      color: root.surface
      border.width: Math.max(1, Math.round(1.5 * root.u))
      border.color: root.accent
    }
    Rectangle {
      x: 81 * root.u; y: 14 * root.u; width: parent.width - 88 * root.u; height: 34 * root.u
      color: root.surface
      border.width: 1
      border.color: root.alpha(root.fg, 0.25)
    }
    Rectangle {
      x: 81 * root.u; y: 53 * root.u; width: parent.width - 88 * root.u; height: parent.height - 60 * root.u
      color: root.surface
      border.width: 1
      border.color: root.alpha(root.fg, 0.25)
    }
  }
}
