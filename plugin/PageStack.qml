import QtQuick
import qs.Commons

// A main page and, one level deep, a drill-in page. `push(component)` slides the drill-in in (24 px and a fade, over 160 ms,
// through Style.duration: 0 means no motion); `pop()` slides it out. The main page stays alive underneath, so what it holds
// (scroll position, a typed value) is still there when the drill-in closes.
// What goes inside the PageStack is the main page.
Item {
  id: root

  default property alias main: mainHost.data
  property Component drillIn: null            // the drill-in page; it stays loaded for the slide out
  property bool drilled: false                // true from push() to pop()
  property real mainImplicitHeight: 0         // the height the main page wants
  readonly property Item drillPage: drillLoader.item   // the page drilled into, once loaded
  readonly property real drillImplicitHeight: drillLoader.item ? drillLoader.item.implicitHeight : 0
  readonly property real slide: Style.spacing.huge + Style.spacing.md   // 24 at the default scale
  // 0 shows the main page, 1 the drill-in page
  property real progress: drilled ? 1 : 0

  implicitHeight: mainImplicitHeight * (1 - progress) + drillImplicitHeight * progress

  function push(component) { drillIn = component; drilled = true }
  function pop() { drilled = false }

  Behavior on progress {
    NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic }
  }

  Item {
    id: mainHost
    width: parent.width
    height: parent.height
    x: -root.slide * root.progress
    opacity: 1 - root.progress
    visible: opacity > 0
    enabled: !root.drilled
  }

  Loader {
    id: drillLoader
    width: parent.width
    height: parent.height
    x: root.slide * (1 - root.progress)
    opacity: root.progress
    visible: opacity > 0
    // kept for the length of the slide out
    active: root.drilled || root.progress > 0
    sourceComponent: root.drillIn
  }
}
