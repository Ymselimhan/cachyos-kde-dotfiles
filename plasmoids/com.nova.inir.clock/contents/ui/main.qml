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
    readonly property var daysTr: ["Paz", "Pzt", "Sal", "Çar", "Per", "Cum", "Cmt"]

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.now = new Date()
    }

    fullRepresentation: Item {
        Layout.minimumWidth: 230
        Layout.minimumHeight: 90
        implicitWidth: 250
        implicitHeight: 96

        Connections {
            target: root
            function onNowChanged() { dialCanvas.requestPaint() }
        }

        RowLayout {
            anchors.fill: parent
            spacing: 14

            // Sol noktalı dairesel kadran
            Item {
                width: 82
                height: 82
                Layout.alignment: Qt.AlignVCenter

                Canvas {
                    id: dialCanvas
                    anchors.fill: parent
                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        var cx = width / 2
                        var cy = height / 2
                        var r = width / 2 - 6
                        var secs = root.now.getSeconds()
                        var dots = 24
                        var activeDot = Math.floor((secs / 60.0) * dots)

                        for (var i = 0; i < dots; i++) {
                            var a = -Math.PI / 2 + (i / dots) * 2 * Math.PI
                            var x = cx + Math.cos(a) * r
                            var y = cy + Math.sin(a) * r
                            ctx.beginPath()
                            ctx.arc(x, y, i === activeDot ? 2.6 : 1.4, 0, 2 * Math.PI)
                            ctx.fillStyle = i <= activeDot
                                ? Kirigami.Theme.highlightColor
                                : "rgba(255,255,255,0.28)"
                            ctx.fill()
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    text: root.now.getHours() >= 6 && root.now.getHours() < 19 ? "☀" : "☾"
                    font.pixelSize: 20
                    color: Kirigami.Theme.highlightColor
                }
            }

            // Sağ saat ve tarih
            ColumnLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: 2

                Text {
                    text: String(root.now.getHours()).padStart(2, "0") + ":" + String(root.now.getMinutes()).padStart(2, "0")
                    font.pixelSize: 38
                    font.weight: Font.Light
                    color: "#FFFFFF"
                    style: Text.Outline
                    styleColor: "#77000000"
                }

                Text {
                    text: root.daysTr[root.now.getDay()] + ", " + String(root.now.getDate()).padStart(2, "0") + "/" + String(root.now.getMonth() + 1).padStart(2, "0")
                    font.pixelSize: 12
                    font.letterSpacing: 1
                    color: "#CCFFFFFF"
                    style: Text.Outline
                    styleColor: "#77000000"
                }
            }
        }
    }
}
