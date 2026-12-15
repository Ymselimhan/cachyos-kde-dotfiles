import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Window
import org.kde.kirigami as Kirigami

Item {
    id: root
    Kirigami.Theme.inherit: false
    Kirigami.Theme.colorSet: Kirigami.Theme.Window

    signal logoutRequested()
    signal haltRequested()
    signal haltUpdateRequested()
    signal suspendRequested(int spdMethod)
    signal rebootRequested()
    signal rebootRequested2(int opt)
    signal rebootUpdateRequested()
    signal cancelRequested()
    signal lockScreenRequested()
    signal cancelSoftwareUpdateRequested()

    function sleepRequested() { root.suspendRequested(2); }
    function hibernateRequested() { root.suspendRequested(4); }

    property real timeout: 30
    property real remainingTime: root.timeout
    readonly property bool countingDown: countDownTimer.running
    readonly property bool showAllOptions: (typeof sdtype === "undefined") || (sdtype === ShutdownType.ShutdownTypeDefault)

    readonly property color bgBase: Kirigami.Theme.backgroundColor
    readonly property color fgColor: Kirigami.Theme.textColor
    readonly property color accentColor: Kirigami.Theme.highlightColor

    readonly property var daysTr: ["Pazar", "Pazartesi", "Salı", "Çarşamba", "Perşembe", "Cuma", "Cumartesi"]
    readonly property var monthsTr: [
        "Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran",
        "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık"
    ]
    property var now: new Date()

    property var currentAction: {
        if (typeof sdtype === "undefined") return () => root.logoutRequested();
        switch (sdtype) {
        case ShutdownType.ShutdownTypeReboot:
            return () => (typeof softwareUpdatePending !== "undefined" && softwareUpdatePending) ? root.rebootUpdateRequested() : root.rebootRequested();
        case ShutdownType.ShutdownTypeHalt:
            return () => (typeof softwareUpdatePending !== "undefined" && softwareUpdatePending) ? root.haltUpdateRequested() : root.haltRequested();
        default:
            return () => root.logoutRequested();
        }
    }

    onRemainingTimeChanged: {
        if (remainingTime <= 0) {
            (currentAction)();
        }
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.now = new Date()
    }

    Timer {
        id: countDownTimer
        running: !root.showAllOptions
        repeat: true
        interval: 1000
        onTriggered: root.remainingTime--
    }

    // Keyboard shortcuts
    QQC2.Action { shortcut: "Escape"; onTriggered: root.cancelRequested() }
    QQC2.Action { shortcut: "U"; onTriggered: root.sleepRequested() }
    QQC2.Action { shortcut: "L"; onTriggered: root.lockScreenRequested() }
    QQC2.Action { shortcut: "O"; onTriggered: root.logoutRequested() }
    QQC2.Action { shortcut: "R"; onTriggered: root.rebootRequested() }
    QQC2.Action { shortcut: "S"; onTriggered: root.haltRequested() }

    // Smooth dark vignette backdrop
    Rectangle {
        id: backdrop
        anchors.fill: parent
        color: "#090B10"
        opacity: 0.0
        Component.onCompleted: opacity = 0.78
        Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.cancelRequested()
    }

    // Center Glass Card
    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.min(parent.width - 48, 660)
        height: cardCol.implicitHeight + 56
        radius: 28
        color: Qt.rgba(bgBase.r, bgBase.g, bgBase.b, 0.82)
        border.color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.38)
        border.width: 1.5

        opacity: 0.0
        scale: 0.92
        Component.onCompleted: {
            opacity = 1.0
            scale = 1.0
        }
        Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }

        // Prevent clicks inside card from cancelling
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: cardCol
            anchors.centerIn: parent
            width: parent.width - 56
            spacing: 22

            // Header: Live Clock + Date + User Pill
            ColumnLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 4

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: String(root.now.getHours()).padStart(2, "0") + ":" + String(root.now.getMinutes()).padStart(2, "0")
                    font.pixelSize: 48
                    font.weight: Font.Bold
                    color: fgColor
                }

                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 8

                    Text {
                        text: root.now.getDate() + " " + root.monthsTr[root.now.getMonth()] + ", " + root.daysTr[root.now.getDay()]
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.72)
                    }

                    Rectangle {
                        height: 20
                        width: userTxt.implicitWidth + 14
                        radius: 10
                        color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.18)
                        border.color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.35)
                        border.width: 1
                        Text {
                            id: userTxt
                            anchors.centerIn: parent
                            text: "Yms · CachyOS"
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            color: accentColor
                        }
                    }
                }
            }

            // Action Buttons Row
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 14

                Repeater {
                    model: [
                        { id: "sleep",  label: "Uyku",           key: "U", icon: "system-suspend",     glow: "#64B5F6", visible: (typeof canSuspend === "undefined") || canSuspend },
                        { id: "lock",   label: "Kilitle",        key: "L", icon: "system-lock-screen", glow: "#4DB6AC", visible: true },
                        { id: "logout", label: "Oturumu Kapat",  key: "O", icon: "system-log-out",     glow: "#FFD54F", visible: (typeof canLogout === "undefined") || canLogout },
                        { id: "reboot", label: "Yeniden Başlat", key: "R", icon: "system-reboot",      glow: "#FFB74D", visible: (typeof canReboot === "undefined") || canReboot },
                        { id: "halt",   label: "Kapat",          key: "S", icon: "system-shutdown",    glow: "#EF5350", visible: (typeof canShutdown === "undefined") || canShutdown }
                    ]

                    delegate: Rectangle {
                        id: tile
                        visible: modelData.visible
                        readonly property bool hot: tileMouse.containsMouse
                        readonly property color glowColor: modelData.glow

                        Layout.preferredWidth: 108
                        Layout.preferredHeight: 112
                        radius: 20
                        color: hot
                            ? Qt.rgba(glowColor.r, glowColor.g, glowColor.b, 0.22)
                            : Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.06)
                        border.color: hot
                            ? glowColor
                            : Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.12)
                        border.width: hot ? 1.5 : 1

                        scale: tileMouse.pressed ? 0.94 : (hot ? 1.05 : 1.0)
                        Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                        Behavior on color { ColorAnimation { duration: 140 } }
                        Behavior on border.color { ColorAnimation { duration: 140 } }

                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: 8

                            Rectangle {
                                Layout.alignment: Qt.AlignHCenter
                                width: 46
                                height: 46
                                radius: 23
                                color: tile.hot
                                    ? Qt.rgba(tile.glowColor.r, tile.glowColor.g, tile.glowColor.b, 0.30)
                                    : Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.08)

                                Kirigami.Icon {
                                    anchors.centerIn: parent
                                    width: 26
                                    height: 26
                                    source: modelData.icon
                                    color: tile.hot ? tile.glowColor : fgColor
                                }
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: modelData.label
                                font.pixelSize: 11
                                font.weight: tile.hot ? Font.Bold : Font.Medium
                                color: tile.hot ? fgColor : Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.85)
                            }
                        }

                        // Subtle shortcut badge
                        Rectangle {
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.margins: 8
                            width: 18
                            height: 18
                            radius: 6
                            color: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, tile.hot ? 0.20 : 0.08)
                            Text {
                                anchors.centerIn: parent
                                text: modelData.key
                                font.pixelSize: 9
                                font.weight: Font.Bold
                                color: tile.hot ? fgColor : Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.55)
                            }
                        }

                        MouseArea {
                            id: tileMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (modelData.id === "sleep") root.sleepRequested()
                                else if (modelData.id === "lock") root.lockScreenRequested()
                                else if (modelData.id === "logout") root.logoutRequested()
                                else if (modelData.id === "reboot") root.rebootRequested()
                                else if (modelData.id === "halt") root.haltRequested()
                            }
                        }
                    }
                }
            }

            // Countdown indicator (if auto-action triggered)
            Text {
                visible: root.countingDown
                Layout.alignment: Qt.AlignHCenter
                text: Math.ceil(root.remainingTime) + " saniye içinde otomatik uygulanacak..."
                font.pixelSize: 12
                font.weight: Font.DemiBold
                color: accentColor
            }

            // Bottom Cancel Pill
            Rectangle {
                id: cancelBtn
                Layout.alignment: Qt.AlignHCenter
                width: cancelTxt.implicitWidth + 36
                height: 36
                radius: 18
                color: cancelMouse.containsMouse
                    ? Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.16)
                    : Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.08)
                border.color: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, cancelMouse.containsMouse ? 0.35 : 0.15)
                border.width: 1

                Text {
                    id: cancelTxt
                    anchors.centerIn: parent
                    text: "İptal  ·  Esc"
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: fgColor
                }

                MouseArea {
                    id: cancelMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.cancelRequested()
                }
            }
        }
    }
}
