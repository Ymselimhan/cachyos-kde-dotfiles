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

    property var batteries: []
    property bool loaded: false

    function fetchBatteries() {
        var xhr = new XMLHttpRequest()
        xhr.open("GET", "http://127.0.0.1:8799/api/batteries")
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                try {
                    var d = JSON.parse(xhr.responseText)
                    if (d.batteries) {
                        root.batteries = d.batteries
                        root.loaded = true
                    }
                } catch (e) {}
            }
        }
        xhr.send()
    }

    function kindIcon(kind) {
        switch (kind) {
            case "laptop":   return "💻"
            case "gamepad":  return "🎮"
            case "phone":    return "📱"
            case "watch":    return "⌚"
            case "tablet":   return "📲"
            case "audio":    return "🎧"
            case "mouse":    return "🖱"
            case "keyboard": return "⌨"
            default:         return "🔋"
        }
    }

    function pctColor(pct, charging) {
        if (charging) return "#38bdf8"
        if (pct <= 20) return "#f87171"
        if (pct <= 45) return "#fbbf24"
        return "#4ade80"
    }

    Timer {
        interval: 4000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.fetchBatteries()
    }

    fullRepresentation: Item {
        Layout.minimumWidth: 270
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

            Behavior on height {
                NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
            }

            ColumnLayout {
                id: cardCol
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 10
                spacing: 6

                // Başlık
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        width: 8
                        height: 8
                        radius: 4
                        color: Kirigami.Theme.highlightColor
                    }

                    Text {
                        text: "CİHAZ PİLLERİ"
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        font.letterSpacing: 1.1
                        color: "#CCFFFFFF"
                        Layout.fillWidth: true
                    }

                    Rectangle {
                        radius: 8
                        color: "#24ffffff"
                        implicitWidth: countLabel.implicitWidth + 12
                        implicitHeight: 18

                        Text {
                            id: countLabel
                            anchors.centerIn: parent
                            text: root.batteries.length + " cihaz"
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            color: "#DDFFFFFF"
                        }
                    }
                }

                // Ayırıcı çizgi
                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: "#1effffff"
                }

                // Kaydırmasız, cihaz eklendikçe otomatik genişleyen liste
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 5

                    Repeater {
                        model: root.batteries

                        delegate: Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            radius: 9
                            color: "#22ffffff"
                            border.color: modelData.kind === "gamepad" ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.45) : "#14ffffff"
                            border.width: 1

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 7
                                anchors.rightMargin: 9
                                spacing: 7

                                // Cihaz simgesi
                                Rectangle {
                                    width: 22
                                    height: 22
                                    radius: 6
                                    color: "#26ffffff"

                                    Text {
                                        anchors.centerIn: parent
                                        text: root.kindIcon(modelData.kind)
                                        font.pixelSize: 12
                                    }
                                }

                                // Ad + ilerleme çubuğu
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 3

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 4

                                        Text {
                                            text: modelData.name || "Cihaz"
                                            font.pixelSize: 11
                                            font.weight: Font.DemiBold
                                            color: "#FFFFFF"
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }

                                        Text {
                                            visible: !!modelData.charging
                                            text: "⚡"
                                            font.pixelSize: 10
                                            color: "#38bdf8"
                                        }
                                    }

                                    // Pil çubuğu
                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 3
                                        radius: 1.5
                                        color: "#26ffffff"
                                        clip: true

                                        Rectangle {
                                            height: parent.height
                                            width: (modelData.pct >= 0)
                                                   ? Math.max(4, parent.width * (Math.max(0, Math.min(100, modelData.pct)) / 100.0))
                                                   : parent.width
                                            radius: 1.5
                                            opacity: (modelData.pct >= 0) ? 1.0 : 0.45
                                            color: (modelData.pct >= 0)
                                                   ? root.pctColor(modelData.pct, !!modelData.charging)
                                                   : Kirigami.Theme.highlightColor

                                            Behavior on width {
                                                NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
                                            }
                                            Behavior on color {
                                                ColorAnimation { duration: 250 }
                                            }
                                        }
                                    }
                                }

                                // Yüzde değeri (veya pil raporlamıyorsa "Bağlı")
                                Text {
                                    text: (modelData.pct !== undefined && modelData.pct >= 0) ? (modelData.pct + "%") : "Bağlı"
                                    font.pixelSize: (modelData.pct !== undefined && modelData.pct >= 0) ? 12 : 10
                                    font.weight: Font.Bold
                                    color: (modelData.pct !== undefined && modelData.pct >= 0)
                                           ? root.pctColor(modelData.pct, !!modelData.charging)
                                           : "#BBFFFFFF"
                                    Layout.minimumWidth: 36
                                    horizontalAlignment: Text.AlignRight
                                }
                            }
                        }
                    }
                }

                Text {
                    visible: root.loaded && root.batteries.length === 0
                    text: "Pil bilgisi olan cihaz bulunamadı"
                    font.pixelSize: 11
                    color: "#99FFFFFF"
                    Layout.alignment: Qt.AlignHCenter
                }
            }
        }
    }
}
