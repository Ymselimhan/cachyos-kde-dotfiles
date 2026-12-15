import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation

    property real netDown: 0
    property real netUp: 0
    property real netRxTotal: 0
    property real netTxTotal: 0
    property string netIface: "Wi-Fi"

    // Yumuşak geçişli değerler
    property real smoothDown: netDown
    property real smoothUp: netUp

    Behavior on smoothDown { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
    Behavior on smoothUp { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }

    function fetchNet() {
        var xhr = new XMLHttpRequest()
        xhr.open("GET", "http://127.0.0.1:8799/api/state")
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                try {
                    var d = JSON.parse(xhr.responseText)
                    if (d.sys) {
                        if (d.sys.netDown !== undefined) root.netDown = d.sys.netDown
                        if (d.sys.netUp !== undefined) root.netUp = d.sys.netUp
                        if (d.sys.netRxTotal !== undefined) root.netRxTotal = d.sys.netRxTotal
                        if (d.sys.netTxTotal !== undefined) root.netTxTotal = d.sys.netTxTotal
                        if (d.sys.netIface) root.netIface = d.sys.netIface
                    }
                } catch (e) {}
            }
        }
        xhr.send()
    }

    function fmtSpeed(bps) {
        if (!bps || bps < 1) return "0 KB/s"
        if (bps < 1024) return Math.round(bps) + " B/s"
        var kb = bps / 1024.0
        if (kb < 100) return kb.toFixed(1) + " KB/s"
        if (kb < 1024) return Math.round(kb) + " KB/s"
        var mb = kb / 1024.0
        return (mb < 10 ? mb.toFixed(2) : mb.toFixed(1)) + " MB/s"
    }

    function fmtBytes(b) {
        if (!b || b < 1024) return "0 MB"
        var mb = b / (1024.0 * 1024.0)
        if (mb < 1024) return Math.round(mb) + " MB"
        var gb = mb / 1024.0
        return (gb < 10 ? gb.toFixed(2) : gb.toFixed(1)) + " GB"
    }

    // Logaritmik çubuk ölçeği: hem KB/s hem MB/s akıcı görünür
    function speedRatio(bps) {
        if (!bps || bps <= 512) return 0.0
        var ratio = Math.log(1 + bps / 12288.0) / Math.log(1 + 2200.0)
        return Math.max(0.03, Math.min(1.0, ratio))
    }

    Timer {
        interval: 2000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.fetchNet()
    }

    fullRepresentation: Item {
        Layout.minimumWidth: 260
        Layout.minimumHeight: cardRect.height
        implicitWidth: 320
        implicitHeight: Math.max(120, cardCol.implicitHeight + 20)

        Rectangle {
            id: cardRect
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: cardCol.implicitHeight + 20
            radius: 16
            color: "#7a14161e"
            border.color: "#33ffffff"
            border.width: 1

            ColumnLayout {
                id: cardCol
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 10
                spacing: 7

                // Başlık + Arayüz Rozeti
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        width: 6; height: 6; radius: 3
                        color: (root.netDown + root.netUp) > 4096 ? "#4ade80" : Kirigami.Theme.highlightColor
                        Behavior on color { ColorAnimation { duration: 400 } }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: "AĞ TRAFİĞİ"
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        font.letterSpacing: 1.0
                        color: "#e2e8f0"
                    }
                    Rectangle {
                        implicitHeight: 19
                        implicitWidth: ifaceTxt.implicitWidth + 12
                        radius: 9
                        color: Qt.rgba(0, 0, 0, 0.28)
                        border.width: 1
                        border.color: "#33ffffff"
                        Text {
                            id: ifaceTxt
                            anchors.centerIn: parent
                            text: root.netIface
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            color: Kirigami.Theme.highlightColor
                        }
                    }
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: "#22ffffff" }

                // İndirme (Download)
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: "↓ İndirme"
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            color: "#e2e8f0"
                        }
                        Text {
                            text: root.fmtSpeed(root.smoothDown)
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            color: Kirigami.Theme.highlightColor
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 5
                        radius: 3
                        color: "#22ffffff"
                        Rectangle {
                            width: parent.width * root.speedRatio(root.smoothDown)
                            height: parent.height
                            radius: 3
                            color: Kirigami.Theme.highlightColor
                        }
                    }
                }

                // Yükleme (Upload)
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: "↑ Yükleme"
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            color: "#e2e8f0"
                        }
                        Text {
                            text: root.fmtSpeed(root.smoothUp)
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            color: "#4ade80"
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 5
                        radius: 3
                        color: "#22ffffff"
                        Rectangle {
                            width: parent.width * root.speedRatio(root.smoothUp)
                            height: parent.height
                            radius: 3
                            color: "#4ade80"
                        }
                    }
                }

                // Oturum Toplamı
                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 1

                    Text {
                        Layout.fillWidth: true
                        text: "Oturum"
                        font.pixelSize: 9
                        color: "#94a3b8"
                    }
                    Text {
                        text: "↓ " + root.fmtBytes(root.netRxTotal) + "  ·  ↑ " + root.fmtBytes(root.netTxTotal)
                        font.pixelSize: 9
                        font.weight: Font.Medium
                        color: "#cbd5e1"
                    }
                }
            }
        }
    }
}
