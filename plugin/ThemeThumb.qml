import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Validate.js" as Validate

// The small picture of one theme in the Themes lists. `kind` is what it was given to draw, in this order:
//   preview  a checked picture file (omalook's `preview`: an absolute png, jpg or webp path inside `roots`), cropped to fill. The palette tile
//            (or the plain one) is drawn under it, so it shows while the picture loads and stays if the picture fails.
//   palette  the theme's colours (omalook's `palette`): its background, the accent as a larger dot, the six colours as dots.
//   plain    neither: a neutral tile.
// It is a picture only: no input, no text. The picture is decoded at the size it is drawn (SizedImage), and only when there is one.
Item {
  id: root

  property var preview: null              // omalook's `preview`: an absolute path or null
  property var colourSet: null             // omalook's `palette`: { background, surface, foreground, accent, colors[] } or null
  property var roots: []                   // the folders a theme's picture may be in (Model.themeRoots); a picture elsewhere is not loaded

  readonly property string path: Validate.themePreviewPath(preview, roots)
  readonly property var colours: Validate.palette(colourSet)
  readonly property string kind: path !== "" ? "preview" : (colours !== null ? "palette" : "plain")
  readonly property bool imageShown: pictureLoader.item !== null && pictureLoader.item.status === Image.Ready
  readonly property alias imageLoader: pictureLoader

  readonly property real u: width / 72
  readonly property color line: Qt.rgba(Commons.Color.foreground.r, Commons.Color.foreground.g, Commons.Color.foreground.b, 0.3)

  implicitWidth: Style.space(72)
  implicitHeight: Math.round(implicitWidth * 0.625)
  width: implicitWidth
  height: implicitHeight
  clip: true

  Rectangle {
    anchors.fill: parent
    color: root.colours ? root.colours.background : Qt.rgba(Commons.Color.foreground.r, Commons.Color.foreground.g, Commons.Color.foreground.b, 0.12)
  }

  // the accent, then the six colours of the palette
  Item {
    anchors.fill: parent
    visible: root.colours !== null
    Rectangle {
      x: 6 * root.u; y: 6 * root.u
      width: 14 * root.u; height: width; radius: width / 2
      color: root.colours ? root.colours.accent : "transparent"
    }
    Row {
      x: 6 * root.u
      y: parent.height - 6 * root.u - 7 * root.u
      spacing: 2 * root.u
      Repeater {
        model: root.colours ? root.colours.colors : []
        delegate: Rectangle {
          required property string modelData
          width: 7 * root.u; height: width; radius: width / 2
          color: modelData
        }
      }
    }
  }

  // a real picture, over the tile once it has loaded; made only when there is a path to load
  Loader {
    id: pictureLoader
    anchors.fill: parent
    active: root.path !== ""
    sourceComponent: SizedImage {
      url: Util.fileUrl(root.path)
      crop: true
      asynchronous: true
      visible: status === Image.Ready
    }
  }

  Rectangle {
    anchors.fill: parent
    color: "transparent"
    border.width: 1
    border.color: root.line
  }
}
