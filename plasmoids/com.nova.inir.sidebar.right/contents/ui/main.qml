import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import org.kde.plasma.plasmoid
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root
    preferredRepresentation: compactRepresentation

    property var ctrl: ({ volume: 50, muted: false, brightness: 80, wifi: true, bluetooth: false, powerProfile: "Performance", user: "user" })
    property var media: ({ playing: false, title: "", artist: "" })
    property bool _hoveringCompact: false
    property bool _hoveringPopup: false

    onExpandedChanged: {
        if (expanded) root.fetchAll()
        else root._hoveringPopup = false
    }

    Timer {
        id: hoverOpenTimer
        interval: 160
        onTriggered: if (root._hoveringCompact && !root.expanded) root.expanded = true
    }

    Timer {
        id: hoverCloseTimer
        interval: 420
        onTriggered: if (!root._hoveringCompact && !root._hoveringPopup && root.expanded) root.expanded = false
    }

    function fetchAll() {
        var x1 = new XMLHttpRequest()
        x1.open("GET", "http://127.0.0.1:8799/api/controls")
        x1.onreadystatechange = function() {
            if (x1.readyState === XMLHttpRequest.DONE && x1.status === 200) {
                try { root.ctrl = JSON.parse(x1.responseText) } catch (e) {}
            }
        }
        x1.send()

        var x2 = new XMLHttpRequest()
        x2.open("GET", "http://127.0.0.1:8799/api/state")
        x2.onreadystatechange = function() {
            if (x2.readyState === XMLHttpRequest.DONE && x2.status === 200) {
                try {
                    var d = JSON.parse(x2.responseText)
                    if (d.media) root.media = d.media
                } catch (e) {}
            }
        }
        x2.send()
    }

    function postCtrl(path) {
        var x = new XMLHttpRequest()
        x.open("POST", "http://127.0.0.1:8799/api/control/" + path)
        x.onreadystatechange = function() {
            if (x.readyState === XMLHttpRequest.DONE) {
                refreshSoon.restart()
            }
        }
        x.send()
    }

    function postMedia(action) {
        var x = new XMLHttpRequest()
        x.open("POST", "http://127.0.0.1:8799/api/media/" + action)
        x.send()
        refreshSoon.restart()
    }

    Timer {
        id: refreshSoon
        interval: 350
        onTriggered: root.fetchAll()
    }

    Timer {
        interval: 4000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.fetchAll()
    }

    compactRepresentation: Item {
        readonly property bool isHot: root._hoveringCompact || root.expanded
        Layout.minimumWidth: compactRow.implicitWidth + (isHot ? 28 : 14)
        Layout.preferredWidth: compactRow.implicitWidth + (isHot ? 28 : 14)
        Layout.fillHeight: true

        Behavior on Layout.preferredWidth { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        HoverHandler {
            onHoveredChanged: {
                root._hoveringCompact = hovered
                if (hovered) {
                    hoverCloseTimer.stop()
                    if (!root.expanded) hoverOpenTimer.restart()
                } else {
                    hoverOpenTimer.stop()
                    if (root.expanded) hoverCloseTimer.restart()
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.expanded = !root.expanded
        }

        RowLayout {
            id: compactRow
            anchors.centerIn: parent
            spacing: isHot ? 11 : 7
            scale: isHot ? 1.12 : 1.0
            Behavior on spacing { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }

            Kirigami.Icon {
                source: root.ctrl.wifi ? "network-wireless-symbolic" : "network-wireless-disconnected-symbolic"
                implicitWidth: 15
                implicitHeight: 15
            }
            Kirigami.Icon {
                source: root.ctrl.muted ? "audio-volume-muted-symbolic" : "audio-volume-high-symbolic"
                implicitWidth: 15
                implicitHeight: 15
            }
            Kirigami.Icon {
                source: "system-shutdown-symbolic"
                implicitWidth: 15
                implicitHeight: 15
            }
        }
    }

    fullRepresentation: Item {
        Layout.minimumWidth: 330
        Layout.minimumHeight: 330
        Layout.preferredWidth: 345
        Layout.preferredHeight: 345

        HoverHandler {
            onHoveredChanged: {
                root._hoveringPopup = hovered
                if (hovered) hoverCloseTimer.stop()
                else if (root.expanded) hoverCloseTimer.restart()
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 12

            // Üst başlık: Kullanıcı + Hızlı Sistem Düğmeleri
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    width: 30; height: 30; radius: 15
                    color: Kirigami.Theme.highlightColor
                    Text {
                        anchors.centerIn: parent
                        text: (root.ctrl.user || "Y").slice(0, 1).toUpperCase()
                        font.bold: true
                        font.pixelSize: 13
                        color: "#111318"
                    }
                }

                ColumnLayout {
                    spacing: 0
                    Layout.fillWidth: true
                    Text {
                        text: root.ctrl.user || "user"
                        font.bold: true
                        font.pixelSize: 13
                        color: Kirigami.Theme.textColor
                    }
                    Text {
                        text: "iNiR Kontrol Merkezi"
                        font.pixelSize: 10
                        opacity: 0.65
                        color: Kirigami.Theme.textColor
                    }
                }

                ToolButton {
                    icon.name: "configure"
                    ToolTip.text: "Sistem Ayarları"
                    ToolTip.visible: hovered
                    onClicked: root.postCtrl("settings")
                }
                ToolButton {
                    icon.name: "system-lock-screen"
                    ToolTip.text: "Kilitle"
                    ToolTip.visible: hovered
                    onClicked: root.postCtrl("lock")
                }
                ToolButton {
                    icon.name: "system-shutdown"
                    ToolTip.text: "Güç Menüsü"
                    ToolTip.visible: hovered
                    onClicked: root.postCtrl("logout")
                }
            }

            // 2x2 iNiR Hızlı Geçiş Kartları
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                rowSpacing: 8
                columnSpacing: 8

                // Wi-Fi
                Rectangle {
                    Layout.fillWidth: true
                    height: 46
                    radius: 12
                    color: root.ctrl.wifi ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.25) : "#22ffffff"
                    border.color: root.ctrl.wifi ? Kirigami.Theme.highlightColor : "#22ffffff"
                    border.width: 1
                    RowLayout {
                        anchors.fill: parent; anchors.margins: 10; spacing: 8
                        Kirigami.Icon { source: "network-wireless-symbolic"; implicitWidth: 18; implicitHeight: 18 }
                        ColumnLayout {
                            spacing: 0
                            Text { text: "Wi-Fi"; font.bold: true; font.pixelSize: 12; color: Kirigami.Theme.textColor }
                            Text { text: root.ctrl.wifi ? "Açık" : "Kapalı"; font.pixelSize: 10; opacity: 0.7; color: Kirigami.Theme.textColor }
                        }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.postCtrl("wifi") }
                }

                // Bluetooth
                Rectangle {
                    Layout.fillWidth: true
                    height: 46
                    radius: 12
                    color: root.ctrl.bluetooth ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.25) : "#22ffffff"
                    border.color: root.ctrl.bluetooth ? Kirigami.Theme.highlightColor : "#22ffffff"
                    border.width: 1
                    RowLayout {
                        anchors.fill: parent; anchors.margins: 10; spacing: 8
                        Kirigami.Icon { source: "network-bluetooth-symbolic"; implicitWidth: 18; implicitHeight: 18 }
                        ColumnLayout {
                            spacing: 0
                            Text { text: "Bluetooth"; font.bold: true; font.pixelSize: 12; color: Kirigami.Theme.textColor }
                            Text { text: root.ctrl.bluetooth ? "Açık" : "Kapalı"; font.pixelSize: 10; opacity: 0.7; color: Kirigami.Theme.textColor }
                        }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.postCtrl("bluetooth") }
                }

                // Güç Profili
                Rectangle {
                    Layout.fillWidth: true
                    height: 46
                    radius: 12
                    color: Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.18)
                    border.color: "#33ffffff"
                    border.width: 1
                    RowLayout {
                        anchors.fill: parent; anchors.margins: 10; spacing: 8
                        Kirigami.Icon { source: "speedometer"; implicitWidth: 18; implicitHeight: 18 }
                        ColumnLayout {
                            spacing: 0
                            Text { text: "Güç Profili"; font.bold: true; font.pixelSize: 12; color: Kirigami.Theme.textColor }
                            Text { text: root.ctrl.powerProfile || "Performance"; font.pixelSize: 10; opacity: 0.75; color: Kirigami.Theme.textColor }
                        }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.postCtrl("power") }
                }

                // Ortam Değiştir (Niri <-> Klasik KDE)
                Rectangle {
                    Layout.fillWidth: true
                    height: 46
                    radius: 12
                    color: "#22ffffff"
                    border.color: "#33ffffff"
                    border.width: 1
                    RowLayout {
                        anchors.fill: parent; anchors.margins: 10; spacing: 8
                        Kirigami.Icon { source: "preferences-desktop-theme"; implicitWidth: 18; implicitHeight: 18 }
                        ColumnLayout {
                            spacing: 0
                            Text { text: "Ortam Değiştir"; font.bold: true; font.pixelSize: 12; color: Kirigami.Theme.textColor }
                            Text { text: "Super+Alt+D"; font.pixelSize: 10; opacity: 0.7; color: Kirigami.Theme.textColor }
                        }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.postCtrl("toggle-layout") }
                }
            }

            // Ses & Parlaklık Kaydırıcıları
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    ToolButton {
                        icon.name: root.ctrl.muted ? "audio-volume-muted-symbolic" : "audio-volume-high-symbolic"
                        onClicked: root.postCtrl("mute")
                    }
                    Slider {
                        Layout.fillWidth: true
                        from: 0; to: 100
                        value: root.ctrl.volume
                        onMoved: root.postCtrl("volume/" + Math.round(value))
                    }
                    Text {
                        text: root.ctrl.volume + "%"
                        font.pixelSize: 11
                        Layout.preferredWidth: 32
                        horizontalAlignment: Text.AlignRight
                        color: Kirigami.Theme.textColor
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Kirigami.Icon {
                        source: "brightness-high-symbolic"
                        implicitWidth: 20; implicitHeight: 20
                        Layout.leftMargin: 6; Layout.rightMargin: 6
                    }
                    Slider {
                        Layout.fillWidth: true
                        from: 5; to: 100
                        value: root.ctrl.brightness
                        onMoved: root.postCtrl("brightness/" + Math.round(value))
                    }
                    Text {
                        text: root.ctrl.brightness + "%"
                        font.pixelSize: 11
                        Layout.preferredWidth: 32
                        horizontalAlignment: Text.AlignRight
                        color: Kirigami.Theme.textColor
                    }
                }
            }

            // Alt Kompakt Medya Kartı
            Rectangle {
                Layout.fillWidth: true
                height: 52
                radius: 12
                color: "#22000000"
                border.color: "#22ffffff"
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: root.media.title || "Müzik Çalmıyor"
                            font.bold: true
                            font.pixelSize: 12
                            color: Kirigami.Theme.textColor
                        }
                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: root.media.artist || "Medya bekleniyor"
                            font.pixelSize: 10
                            opacity: 0.7
                            color: Kirigami.Theme.textColor
                        }
                    }

                    ToolButton { icon.name: "media-skip-backward"; onClicked: root.postMedia("prev") }
                    ToolButton { icon.name: root.media.playing ? "media-playback-pause" : "media-playback-start"; onClicked: root.postMedia("playpause") }
                    ToolButton { icon.name: "media-skip-forward"; onClicked: root.postMedia("next") }
                }
            }
        }
    }
}
