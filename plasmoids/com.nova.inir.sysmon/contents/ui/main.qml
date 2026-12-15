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

    property var sys: ({ cpu: 0, ram: 0, ramUsedGb: 0, ramTotalGb: 32, igpu: 0, ngpu: -1, temp: 0 })

    // Yumuşak sayı ve çubuk geçişleri (asla dank diye zıplamaz)
    property real smoothCpu: sys.cpu || 0
    property real smoothRam: sys.ram || 0
    property real smoothIgpu: sys.igpu || 0
    property real smoothNgpu: (sys.ngpu !== undefined && sys.ngpu >= 0) ? sys.ngpu : 0
    property real smoothTemp: sys.temp || 0

    Behavior on smoothCpu { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
    Behavior on smoothRam { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
    Behavior on smoothIgpu { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
    Behavior on smoothNgpu { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
    Behavior on smoothTemp { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }

    function fetchSys() {
        var xhr = new XMLHttpRequest()
        xhr.open("GET", "http://127.0.0.1:8799/api/state")
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                try {
                    var d = JSON.parse(xhr.responseText)
                    if (d.sys) root.sys = d.sys
                } catch (e) {}
            }
        }
        xhr.send()
    }

    function barColor(pct) {
        if (pct >= 85) return "#f87171"
        if (pct >= 65) return "#fbbf24"
        return Kirigami.Theme.highlightColor
    }

    function tempColor(t) {
        if (t >= 80) return "#f87171"
        if (t >= 68) return "#fbbf24"
        return "#4ade80"
    }

    Timer {
        interval: 3000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.fetchSys()
    }

    fullRepresentation: Item {
        Layout.minimumWidth: 270
        Layout.minimumHeight: cardRect.height
        implicitWidth: 336
        implicitHeight: Math.max(140, cardCol.implicitHeight + 20)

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

                // Başlık + Sıcaklık Rozeti
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        width: 6; height: 6; radius: 3
                        color: root.tempColor(root.smoothTemp)
                        Behavior on color { ColorAnimation { duration: 400 } }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: "SİSTEM & SICAKLIK"
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        font.letterSpacing: 1.0
                        color: "#e2e8f0"
                    }
                    Rectangle {
                        implicitHeight: 19
                        implicitWidth: tmpTxt.implicitWidth + 12
                        radius: 9
                        color: Qt.rgba(0, 0, 0, 0.28)
                        border.width: 1
                        border.color: root.tempColor(root.smoothTemp)
                        Behavior on border.color { ColorAnimation { duration: 400 } }
                        Text {
                            id: tmpTxt
                            anchors.centerIn: parent
                            text: (root.smoothTemp >= 80 ? "🔥 " : "🌡 ") + Math.round(root.smoothTemp) + "°C"
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            color: root.tempColor(root.smoothTemp)
                            Behavior on color { ColorAnimation { duration: 400 } }
                        }
                    }
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: "#22ffffff" }

                Repeater {
                    model: 4
                    delegate: ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3

                        readonly property bool isSleep: index === 3 && (root.sys.ngpu === undefined || root.sys.ngpu < 0)
                        readonly property string rowLabel: index === 0 ? "CPU" : (index === 1 ? "RAM" : (index === 2 ? "iGPU (UHD)" : "RTX 3050"))
                        readonly property real rowPct: index === 0 ? root.smoothCpu : (index === 1 ? root.smoothRam : (index === 2 ? root.smoothIgpu : root.smoothNgpu))
                        readonly property string rowSub: index === 0 ? (Math.round(root.smoothCpu) + "%")
                            : (index === 1 ? ((root.sys.ramUsedGb || 0) + " / " + (root.sys.ramTotalGb || 32) + " GB")
                            : (index === 2 ? (Math.round(root.smoothIgpu) + "%")
                            : (isSleep ? "Uykuda" : (Math.round(root.smoothNgpu) + "%"))))

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                Layout.fillWidth: true
                                text: rowLabel
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                color: "#e2e8f0"
                            }
                            Text {
                                text: rowSub
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                color: isSleep ? "#94a3b8" : root.barColor(rowPct)
                                Behavior on color { ColorAnimation { duration: 400 } }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: 5
                            radius: 3
                            color: "#22ffffff"
                            Rectangle {
                                width: parent.width * Math.max(0, Math.min(1, rowPct / 100.0))
                                height: parent.height
                                radius: 3
                                color: isSleep ? "#475569" : root.barColor(rowPct)
                                Behavior on color { ColorAnimation { duration: 400 } }
                            }
                        }
                    }
                }
            }
        }
    }
}
