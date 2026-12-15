import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation

    property string prevLine: ""
    property string activeLine: ""
    property string nextLine: ""
    property bool playing: false

    Timer {
        interval: 1500
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            var xhr = new XMLHttpRequest()
            xhr.open("GET", "http://127.0.0.1:8799/api/state")
            xhr.onreadystatechange = function() {
                if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                    try {
                        var d = JSON.parse(xhr.responseText)
                        root.playing = !!(d.media && d.media.playing)
                        if (d.lyrics) {
                            root.prevLine = d.lyrics.prevLine || ""
                            root.activeLine = d.lyrics.activeLine || ""
                            root.nextLine = d.lyrics.nextLine || ""
                        }
                    } catch (e) {}
                }
            }
            xhr.send()
        }
    }

    fullRepresentation: Item {
        Layout.minimumWidth: 360
        Layout.minimumHeight: 110
        implicitWidth: 440
        implicitHeight: 130

        ColumnLayout {
            anchors.right: parent.right
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            visible: root.activeLine.length > 0

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignRight
                text: root.prevLine
                font.pixelSize: 13
                font.italic: true
                color: "#88FFFFFF"
                wrapMode: Text.WordWrap
                style: Text.Outline
                styleColor: "#77000000"
                visible: text.length > 0
            }

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignRight
                text: root.activeLine
                font.pixelSize: 18
                font.weight: Font.Bold
                color: Kirigami.Theme.highlightColor
                wrapMode: Text.WordWrap
                style: Text.Outline
                styleColor: "#99000000"
            }

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignRight
                text: root.nextLine
                font.pixelSize: 13
                font.italic: true
                color: "#AAFFFFFF"
                wrapMode: Text.WordWrap
                style: Text.Outline
                styleColor: "#77000000"
                visible: text.length > 0
            }
        }
    }
}
