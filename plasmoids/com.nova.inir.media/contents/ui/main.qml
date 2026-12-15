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

    property var media: ({ playing: false, title: "", artist: "", artUrl: "", position: 0, length: 0 })
    property var weather: ({ temp: "--", desc: "Yükleniyor", icon: "☁", city: "" })

    function fetchState() {
        var xhr = new XMLHttpRequest()
        xhr.open("GET", "http://127.0.0.1:8799/api/state")
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                try {
                    var d = JSON.parse(xhr.responseText)
                    if (d.media) root.media = d.media
                    if (d.weather) root.weather = d.weather
                } catch (e) {}
            }
        }
        xhr.send()
    }

    function sendMediaAction(action) {
        var xhr = new XMLHttpRequest()
        xhr.open("POST", "http://127.0.0.1:8799/api/media/" + action)
        xhr.send()
    }

    Timer {
        interval: 2500
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.fetchState()
    }

    fullRepresentation: Item {
        Layout.minimumWidth: 310
        Layout.minimumHeight: 165
        implicitWidth: 340
        implicitHeight: 185

        ColumnLayout {
            anchors.fill: parent
            spacing: 12

            // Cam Müzik Kartı
            Rectangle {
                Layout.fillWidth: true
                height: 98
                radius: 16
                color: "#7a14161e"
                border.color: "#33ffffff"
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 12

                    Rectangle {
                        width: 74
                        height: 74
                        radius: 12
                        color: "#33ffffff"
                        clip: true

                        Image {
                            anchors.fill: parent
                            source: root.media.artUrl || ""
                            fillMode: Image.PreserveAspectCrop
                            visible: (root.media.artUrl || "").length > 0
                        }

                        Text {
                            anchors.centerIn: parent
                            text: "♫"
                            font.pixelSize: 28
                            color: Kirigami.Theme.highlightColor
                            visible: !(root.media.artUrl || "").length
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            Layout.fillWidth: true
                            text: root.media.title ? root.media.title : "Müzik Çalmıyor"
                            font.pixelSize: 14
                            font.weight: Font.Bold
                            color: "#FFFFFF"
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root.media.artist ? root.media.artist : "Medya bekleniyor..."
                            font.pixelSize: 11
                            color: "#BBFFFFFF"
                            elide: Text.ElideRight
                        }

                        // İlerleme çubuğu
                        Rectangle {
                            Layout.fillWidth: true
                            height: 3
                            radius: 1.5
                            color: "#28ffffff"

                            Rectangle {
                                width: root.media.length > 0
                                    ? Math.min(parent.width, parent.width * (root.media.position / root.media.length))
                                    : (root.media.playing ? parent.width * 0.35 : 0)
                                height: parent.height
                                radius: 1.5
                                color: Kirigami.Theme.highlightColor
                            }
                        }

                        // Kontroller
                        RowLayout {
                            spacing: 14
                            Layout.topMargin: 2

                            Text {
                                text: "⏮"
                                font.pixelSize: 15
                                color: "#DDFFFFFF"
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.sendMediaAction("prev")
                                }
                            }
                            Text {
                                text: root.media.playing ? "⏸" : "▶"
                                font.pixelSize: 17
                                color: Kirigami.Theme.highlightColor
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.sendMediaAction("playpause")
                                }
                            }
                            Text {
                                text: "⏭"
                                font.pixelSize: 15
                                color: "#DDFFFFFF"
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.sendMediaAction("next")
                                }
                            }
                        }
                    }
                }
            }

            // Alt Hava Durumu Satırı
            RowLayout {
                spacing: 10
                Layout.leftMargin: 4

                Text {
                    text: root.weather.temp + "°"
                    font.pixelSize: 36
                    font.weight: Font.Bold
                    color: "#FFFFFF"
                    style: Text.Outline
                    styleColor: "#77000000"
                }

                ColumnLayout {
                    spacing: 1
                    Text {
                        text: (root.weather.icon || "☁") + "  " + (root.weather.desc || "")
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        color: Kirigami.Theme.highlightColor
                        style: Text.Outline
                        styleColor: "#77000000"
                    }
                    Text {
                        text: (root.weather.city || "Türkiye") + " · Nem %" + (root.weather.humidity || 0) + " · Rüzgar " + (root.weather.wind || 0) + " km/s"
                        font.pixelSize: 10
                        color: "#CCFFFFFF"
                        style: Text.Outline
                        styleColor: "#77000000"
                    }
                }
            }
        }
    }
}
