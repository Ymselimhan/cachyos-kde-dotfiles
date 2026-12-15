import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation

    fullRepresentation: Item {
        Layout.minimumWidth: 80
        Layout.minimumHeight: 240
        implicitWidth: 120
        implicitHeight: 340

        Row {
            anchors.left: parent.left
            anchors.top: parent.top
            spacing: 12

            // Ana dikey Japonca başlık: 夏の記憶 (Yazın Anıları)
            Column {
                spacing: 4
                Repeater {
                    model: ["夏", "の", "記", "憶"]
                    delegate: Text {
                        text: modelData
                        font.pixelSize: 44
                        font.weight: Font.Light
                        color: "#DDFFFFFF"
                        style: Text.Outline
                        styleColor: "#44000000"
                    }
                }
            }

            // İnce dikey vurgu çizgisi + alt yazı
            Column {
                spacing: 6
                topPadding: 8

                Rectangle {
                    width: 20
                    height: 38
                    radius: 4
                    color: "transparent"
                    border.color: Kirigami.Theme.highlightColor
                    border.width: 1
                    opacity: 0.85

                    Column {
                        anchors.centerIn: parent
                        spacing: 1
                        Text { text: "映"; font.pixelSize: 11; color: Kirigami.Theme.highlightColor; anchors.horizontalCenter: parent.horizontalCenter }
                        Text { text: "像"; font.pixelSize: 11; color: Kirigami.Theme.highlightColor; anchors.horizontalCenter: parent.horizontalCenter }
                    }
                }

                Column {
                    spacing: 2
                    Repeater {
                        model: ["あ", "の", "夏", "の", "静", "か", "な", "風"]
                        delegate: Text {
                            text: modelData
                            font.pixelSize: 12
                            color: "#88FFFFFF"
                            anchors.horizontalCenter: parent.horizontalCenter
                        }
                    }
                }
            }
        }
    }
}
