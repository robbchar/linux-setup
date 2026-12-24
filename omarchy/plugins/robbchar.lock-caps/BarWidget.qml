import QtQuick
import Quickshell
import qs.Ui

// Draws nothing. It's a bar widget because Omarchy only tells those, and
// whole bars, when the session locks. Each monitor's bar runs one.
BarWidget {
  id: root
  moduleName: "robbchar.lock-caps"
  visible: false
  implicitWidth: 0
  implicitHeight: 0

  readonly property string script: decodeURIComponent(String(Qt.resolvedUrl("keymap.sh")).replace("file://", ""))
  readonly property bool locked: bar ? bar.sessionLocked : false

  function apply() { Quickshell.execDetached(["bash", script, locked ? "lock" : "unlock"]) }

  onLockedChanged: apply()
  // Puts the usual keymap back if the shell restarted while locked.
  Component.onCompleted: apply()
}
