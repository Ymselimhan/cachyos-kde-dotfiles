import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation

    property var bars: []
    property bool active: false

    Timer {
        interval: root.active ? 60 : 800
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            var xhr = new XMLHttpRequest()
            xhr.open("GET", "http://127.0.0.1:8799/api/bars")
            xhr.onreadystatechange = function() {
                if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                    try {
                        var d = JSON.parse(xhr.responseText)
                        var isAct = !!d.active
                        if (isAct !== root.active) {
                            root.active = isAct
                            if (!isAct) root.bars = []
                        }
                        if (isAct && d.bars) {
                            root.bars = d.bars
                        }
                    } catch (e) {}
                }
            }
            xhr.send()
        }
    }

    fullRepresentation: Item {
        Layout.minimumWidth: 600
        Layout.minimumHeight: 40
        Layout.preferredWidth: 2560
        Layout.preferredHeight: 64
        implicitWidth: 2560
        implicitHeight: 64

        Row {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: parent.height
            spacing: 4
            opacity: root.active ? 0.85 : 0.16
            Behavior on opacity { NumberAnimation { duration: 280 } }

            Repeater {
                model: 72
                delegate: Rectangle {
                    anchors.top: parent.top
                    width: Math.max(4, (parent.width - 4 * 71) / 72)
                    height: {
                        var v = 0.0
                        if (root.active && root.bars && root.bars.length > 0) {
                            var srcIdx = Math.floor(index * root.bars.length / 72)
                            v = root.bars[Math.min(srcIdx, root.bars.length - 1)]
                        }
                        return Math.max(4, Math.min(1.0, v) * (parent.height - 6))
                    }
                    radius: 3
                    color: Kirigami.Theme.highlightColor
                    Behavior on height { NumberAnimation { duration: 60 } }
                }
            }
        }
    }
}
