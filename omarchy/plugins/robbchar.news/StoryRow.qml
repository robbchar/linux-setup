import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// One clickable headline, with an optional line under it and a dot when new.
CursorSurface {
  id: root

  property string title: ""
  property string detail: ""
  property bool isNew: false

  signal clicked()

  width: parent ? parent.width : 0
  implicitHeight: content.implicitHeight + Style.space(12)
  foreground: Commons.Color.popups.text
  hasCursor: mouse.containsMouse

  Rectangle {
    visible: root.isNew
    width: Style.space(6)
    height: width
    radius: width / 2
    color: Commons.Color.accent
    anchors.left: parent.left
    anchors.leftMargin: Style.space(6)
    y: content.y + Style.space(6)
  }

  Column {
    id: content
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.leftMargin: Style.space(20)
    anchors.rightMargin: Style.space(10)
    anchors.verticalCenter: parent.verticalCenter
    spacing: Style.space(2)

    Text {
      width: parent.width
      textFormat: Text.PlainText
      text: root.title
      color: root.foreground
      font.family: Style.font.family
      font.pixelSize: Style.font.body
      wrapMode: Text.Wrap
      maximumLineCount: 3
      elide: Text.ElideRight
    }

    Text {
      width: parent.width
      visible: root.detail !== ""
      textFormat: Text.PlainText
      text: root.detail
      color: Qt.darker(root.foreground, 1.4)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      elide: Text.ElideRight
    }
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: root.clicked()
  }
}
