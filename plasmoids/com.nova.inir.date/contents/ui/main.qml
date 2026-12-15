import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation

    property var now: new Date()
    readonly property var monthsTr: [
        "OCAK", "ŞUBAT", "MART", "NİSAN", "MAYIS", "HAZİRAN",
        "TEMMUZ", "AĞUSTOS", "EYLÜL", "EKİM", "KASIM", "ARALIK"
    ]
    readonly property var daysTr: [
        "PAZAR", "PAZARTESİ", "SALI", "ÇARŞAMBA", "PERŞEMBE", "CUMA", "CUMARTESİ"
    ]

    function dayOfYear(d) {
        var start = new Date(d.getFullYear(), 0, 0)
        return Math.floor((d - start) / 86400000)
    }

    Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: root.now = new Date()
    }

    fullRepresentation: Item {
        Layout.minimumWidth: 290
        Layout.minimumHeight: 115
        implicitWidth: 330
        implicitHeight: 125

        // Sol üst köşe çerçeve ┌
        Rectangle { x: 4; y: 6; width: 14; height: 2; color: "#AAFFFFFF" }
        Rectangle { x: 4; y: 6; width: 2; height: 14; color: "#AAFFFFFF" }
        // Sağ alt köşe çerçeve ┘
        Rectangle { anchors.right: parent.right; anchors.rightMargin: 4; anchors.bottom: parent.bottom; anchors.bottomMargin: 22; width: 14; height: 2; color: "#AAFFFFFF" }
        Rectangle { anchors.right: parent.right; anchors.rightMargin: 4; anchors.bottom: parent.bottom; anchors.bottomMargin: 22; width: 2; height: 14; color: "#AAFFFFFF" }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 2

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: root.daysTr[root.now.getDay()]
                font.pixelSize: 10
                font.letterSpacing: 3
                color: "#BBFFFFFF"
                style: Text.Outline
                styleColor: "#66000000"
            }

            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 14

                Text {
                    text: String(root.now.getDate()).padStart(2, "0")
                    font.pixelSize: 54
                    font.weight: Font.Bold
                    color: "#FFFFFF"
                    style: Text.Outline
                    styleColor: "#77000000"
                }

                ColumnLayout {
                    spacing: 4
                    Layout.alignment: Qt.AlignVCenter

                    Text {
                        text: root.monthsTr[root.now.getMonth()]
                        font.pixelSize: 19
                        font.weight: Font.Medium
                        font.letterSpacing: 3
                        color: "#EEFFFFFF"
                        style: Text.Outline
                        styleColor: "#77000000"
                    }

                    Rectangle {
                        width: 115
                        height: 2
                        color: Kirigami.Theme.highlightColor
                        opacity: 0.85
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2

                Text {
                    text: String(root.now.getFullYear())
                    font.pixelSize: 10
                    font.letterSpacing: 2
                    color: "#AAFFFFFF"
                    style: Text.Outline
                    styleColor: "#66000000"
                }

                Item { Layout.fillWidth: true }

                Text {
                    text: "GÜN " + root.dayOfYear(root.now) + " / 365"
                    font.pixelSize: 10
                    font.letterSpacing: 1.5
                    color: Kirigami.Theme.highlightColor
                    style: Text.Outline
                    styleColor: "#66000000"
                }
            }
        }
    }
}
