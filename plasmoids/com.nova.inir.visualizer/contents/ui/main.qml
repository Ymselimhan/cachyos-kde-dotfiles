import QtQuick
import QtQuick.Window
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
    property bool _reqInFlight: false

    function barSize(idx, count, maxLen, isAct, barArr) {
        if (isAct && barArr && barArr.length > 0) {
            var srcIdx = Math.floor(idx * barArr.length / count)
            var v = barArr[Math.min(srcIdx, barArr.length - 1)]
            return Math.max(5, Math.min(1.0, v) * (maxLen - 6))
        }
        return 5
    }

    Timer {
        interval: root.active ? 90 : 1500
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (root._reqInFlight) return
            root._reqInFlight = true
            var xhr = new XMLHttpRequest()
            xhr.open("GET", "http://127.0.0.1:8799/api/bars")
            xhr.onreadystatechange = function() {
                if (xhr.readyState === XMLHttpRequest.DONE) {
                    root._reqInFlight = false
                    if (xhr.status === 200) {
                        try {
                            var d = JSON.parse(xhr.responseText)
                            var isAct = !!d.active
                            if (isAct !== root.active) {
                                root.active = isAct
                                if (!isAct) root.bars = []
                            }
                            if (isAct && d.bars) {
                                var prev = root.bars
                                var next = new Array(d.bars.length)
                                var changed = (prev.length !== d.bars.length)
                                for (var i = 0; i < d.bars.length; i++) {
                                    var target = d.bars[i]
                                    var p = (i < prev.length) ? prev[i] : 0
                                    var v = p * 0.4 + target * 0.6
                                    if (v < 0.004) v = 0
                                    if (!changed && Math.abs(v - p) > 0.008) changed = true
                                    next[i] = v
                                }
                                if (changed) root.bars = next
                            }
                        } catch (e) {}
                    }
                }
            }
            xhr.send()
        }
    }

    fullRepresentation: Item {
        id: fullRep
        Layout.minimumWidth: 600
        Layout.minimumHeight: 40
        implicitWidth: 1920
        implicitHeight: 130
        clip: true

        // Alt kenar ses dalgası (aşağıdan yukarı doğru)
        Row {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: parent.height
            spacing: 4
            opacity: root.active ? 0.92 : 0.22
            Behavior on opacity { NumberAnimation { duration: 300 } }

            Repeater {
                model: 72
                delegate: Rectangle {
                    anchors.bottom: parent.bottom
                    width: Math.max(4, (parent.width - 4 * 71) / 72)
                    height: root.barSize(index, 72, parent.height, root.active, root.bars)
                    radius: 3
                    color: Kirigami.Theme.highlightColor
                }
            }
        }
    }
}
