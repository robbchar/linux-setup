import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "robbchar.news"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  property var stories: []
  property var following: []
  property var trends: []
  property var failed: []
  property bool loaded: false
  property bool broken: false
  property real seenAt: 0
  // Stories newer than this keep their dot while the card is open.
  property real dotsAfter: 0
  property real now: Date.now() / 1000
  property bool popupOpen: false

  readonly property string script: decodeURIComponent(String(Qt.resolvedUrl("news.py")).replace("file://", ""))
  readonly property int refreshMinutes: Math.max(0, Number(setting("refreshMinutes", 15)) || 0)
  readonly property int newCount: stories.concat(following).filter(story => story.time > seenAt).length

  function close() { popupOpen = false }

  function toggle() {
    if (popupOpen) {
      close()
      return
    }
    now = Date.now() / 1000
    dotsAfter = seenAt
    popupOpen = true
    Quickshell.execDetached(["python3", script, "--seen"])
    broadcast("markSeen")
    refresh(false)
  }

  function markSeen() { seenAt = Date.now() / 1000 }

  function refresh(force) {
    if (fetcher.running) return
    fetcher.command = ["python3", script].concat(force ? ["--force"] : [])
    fetcher.running = true
  }

  function apply(text) {
    var news
    try {
      news = JSON.parse(text)
    } catch (error) {
      broken = true
      return
    }
    broken = false
    loaded = true
    now = Date.now() / 1000
    stories = news.stories
    following = news.following || []
    trends = news.trends
    failed = news.failed
    // A fetch that started before the card opened still has the older time.
    seenAt = Math.max(seenAt, news.seenAt)
  }

  function openLink(url) {
    close()
    Quickshell.execDetached(["omarchy-launch-browser", url])
  }

  function age(time) {
    var minutes = Math.max(0, Math.floor((now - time) / 60))
    if (minutes < 1) return strings.t("age.now")
    if (minutes < 60) return strings.t("age.minutes").arg(Commons.I18n.formatNumber(minutes))
    var hours = Math.floor(minutes / 60)
    if (hours < 24) return strings.t("age.hours").arg(Commons.I18n.formatNumber(hours))
    return strings.t("age.days").arg(Commons.I18n.formatNumber(Math.floor(hours / 24)))
  }

  Component.onCompleted: refresh(false)

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Process {
    id: fetcher
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.apply(text)
    }
  }

  Timer {
    interval: Math.max(1, root.refreshMinutes) * 60000
    running: root.refreshMinutes > 0
    repeat: true
    onTriggered: root.refresh(false)
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰎕"
    labelText: root.newCount > 0 && !root.vertical ? Commons.I18n.formatNumber(root.newCount) : ""
    tooltipText: root.newCount > 0
      ? strings.tn("tooltip.new", root.newCount).arg(Commons.I18n.formatNumber(root.newCount))
      : strings.t("tooltip.none")
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.LeftButton) root.toggle()
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(420))
    contentHeight: popup.fittedContentHeight(header.height + Style.space(8) + list.contentHeight, Style.space(640))

    Item {
      anchors.fill: parent

      Item {
        id: header
        width: parent.width
        height: refreshButton.height

        Text {
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: strings.t("title")
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.subtitle
          font.bold: true
        }

        PanelActionButton {
          id: refreshButton
          anchors.right: parent.right
          iconText: "󰑐"
          tooltipText: strings.t("refresh")
          foreground: Commons.Color.popups.text
          enabled: !fetcher.running
          onClicked: root.refresh(true)
        }
      }

      Flickable {
        id: list
        anchors.top: header.bottom
        anchors.topMargin: Style.space(8)
        anchors.bottom: parent.bottom
        width: parent.width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        WheelScroll { flickable: list }

        Column {
          id: column
          width: list.width
          spacing: Style.space(2)

          PanelSectionHeader {
            visible: root.following.length > 0
            foreground: Commons.Color.popups.text
            text: strings.t("following")
            bottomPadding: Style.space(4)
          }

          Repeater {
            model: root.following
            StoryRow {
              required property var modelData
              title: modelData.title
              detail: modelData.source + " · " + modelData.person + " · " + root.age(modelData.time)
              isNew: modelData.time > root.dotsAfter
              onClicked: root.openLink(modelData.url)
            }
          }

          PanelSectionHeader {
            visible: root.following.length > 0 && root.stories.length > 0
            foreground: Commons.Color.popups.text
            text: strings.t("latest")
            topPadding: Style.space(10)
            bottomPadding: Style.space(4)
          }

          PanelSectionHeader {
            visible: root.stories.length === 0
            foreground: Commons.Color.popups.text
            text: root.broken ? strings.t("error") : strings.t(root.loaded ? "empty" : "loading")
          }

          Repeater {
            model: root.stories
            StoryRow {
              required property var modelData
              title: modelData.title
              detail: modelData.source + " · " + root.age(modelData.time)
              isNew: modelData.time > root.dotsAfter
              onClicked: root.openLink(modelData.url)
            }
          }

          PanelSectionHeader {
            visible: root.trends.length > 0
            foreground: Commons.Color.popups.text
            text: strings.t("trending")
            topPadding: Style.space(10)
            bottomPadding: Style.space(4)
          }

          Repeater {
            model: root.trends
            StoryRow {
              required property var modelData
              title: modelData.title
              onClicked: root.openLink(modelData.url)
            }
          }

          PanelSectionHeader {
            visible: root.failed.length > 0
            width: parent.width
            foreground: Commons.Color.popups.text
            text: strings.t("failed").arg(root.failed.join(", "))
            topPadding: Style.space(8)
            wrapMode: Text.Wrap
          }
        }
      }
    }
  }
}
