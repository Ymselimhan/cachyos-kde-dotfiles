/*
    Nova Glass SDDM Login Theme (Qt6)
    Matches Nova Glass Lock Screen & Logout Screen Material You frosted glass design.
*/

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import Qt5Compat.GraphicalEffects
import SddmComponents 2.0

Rectangle {
    id: root
    width: 1920
    height: 1080
    color: "#090B10"

    readonly property color bgBase: config.bgBase || "#111917"
    readonly property color fgColor: config.fgColor || "#EAF2F0"
    readonly property color accentColor: config.accentColor || "#9CD1C6"
    readonly property string hostLabel: config.hostLabel || "CachyOS"
    readonly property int blurRadius: parseInt(config.blurRadius || "44")

    readonly property var daysTr: ["Pazar", "Pazartesi", "Salı", "Çarşamba", "Perşembe", "Cuma", "Cumartesi"]
    readonly property var monthsTr: [
        "Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran",
        "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık"
    ]
    property var now: new Date()
    property int currentUserIndex: userModel.lastIndex >= 0 ? userModel.lastIndex : 0
    property int currentSessionIndex: sessionModel.lastIndex >= 0 ? sessionModel.lastIndex : 0
    property string errorMessage: ""
    property bool _syncing: false

    Window.onActiveChanged: {
        if (Window.active) {
            passwordInput.forceActiveFocus();
        }
    }

    onCurrentUserIndexChanged: {
        if (!root._syncing && config.syncUserIndex !== undefined) {
            root._syncing = true;
            config.syncUserIndex = String(currentUserIndex);
            root._syncing = false;
        }
    }

    onCurrentSessionIndexChanged: {
        if (!root._syncing && config.syncSessionIndex !== undefined) {
            root._syncing = true;
            config.syncSessionIndex = String(currentSessionIndex);
            root._syncing = false;
        }
    }

    function currentUserName() {
        if (userModel.count <= 0) return "";
        const idx = userModel.index(currentUserIndex, 0);
        return userModel.data(idx, Qt.UserRole + 1) || userModel.lastUser || "";
    }

    function currentUserRealName() {
        if (userModel.count <= 0) return "";
        const idx = userModel.index(currentUserIndex, 0);
        const realName = userModel.data(idx, Qt.UserRole + 2);
        return (realName && realName.length > 0) ? realName : currentUserName();
    }

    function currentUserIcon() {
        if (userModel.count <= 0) return "";
        const idx = userModel.index(currentUserIndex, 0);
        return userModel.data(idx, Qt.UserRole + 4) || "";
    }

    function currentSessionName() {
        if (sessionModel.count <= 0) return "Plasma";
        const idx = sessionModel.index(currentSessionIndex, 0);
        return sessionModel.data(idx, Qt.UserRole + 4) || sessionModel.data(idx, Qt.DisplayRole) || "Plasma";
    }

    function doLogin() {
        const user = currentUserName();
        if (!user) return;
        root.errorMessage = "";
        sddm.login(user, passwordInput.text, currentSessionIndex);
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.now = new Date()
    }

    Timer {
        id: errorClearTimer
        interval: 4000
        onTriggered: root.errorMessage = ""
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            root.errorMessage = "Giriş başarısız — şifre hatalı";
            root._syncing = true;
            passwordInput.text = "";
            if (config.syncPassword !== undefined) config.syncPassword = "";
            root._syncing = false;
            passwordInput.forceActiveFocus();
            errorClearTimer.restart();
            shakeAnim.start();
        }
        function onLoginSucceeded() {
            root.errorMessage = "";
            root._syncing = true;
            if (config.syncPassword !== undefined) config.syncPassword = "";
            root._syncing = false;
        }
    }

    // Multi-monitor sync via shared SDDM ThemeConfig (QQmlPropertyMap)
    Connections {
        target: config
        function onValueChanged(key, value) {
            if (root._syncing) return;
            root._syncing = true;
            if (key === "syncPassword") {
                const s = (value === undefined || value === null) ? "" : String(value);
                if (passwordInput.text !== s) {
                    passwordInput.text = s;
                    passwordInput.cursorPosition = s.length;
                }
            } else if (key === "syncShowPassword") {
                const show = (value === true || value === "true");
                passwordInput.echoMode = show ? TextInput.Normal : TextInput.Password;
            } else if (key === "syncUserIndex") {
                const idx = parseInt(value);
                if (!isNaN(idx) && idx >= 0 && idx < userModel.count && root.currentUserIndex !== idx) {
                    root.currentUserIndex = idx;
                }
            } else if (key === "syncSessionIndex") {
                const idx = parseInt(value);
                if (!isNaN(idx) && idx >= 0 && idx < sessionModel.count && root.currentSessionIndex !== idx) {
                    root.currentSessionIndex = idx;
                }
            }
            root._syncing = false;
        }
    }

    // Background Wallpaper
    Image {
        id: bgImage
        anchors.fill: parent
        source: config.background || ""
        fillMode: Image.PreserveAspectCrop
        smooth: true
        visible: false
    }

    // Blurred Wallpaper Backdrop
    FastBlur {
        anchors.fill: parent
        source: bgImage
        radius: root.blurRadius
        visible: bgImage.status === Image.Ready
    }

    // Smooth Dark Vignette Overlay
    Rectangle {
        anchors.fill: parent
        color: "#090B10"
        opacity: 0.56
    }

    // Center Frosted Glass Login Card
    Rectangle {
        id: loginCard
        anchors.centerIn: parent
        width: Math.min(parent.width - 48, 460)
        height: cardCol.implicitHeight + 56
        radius: 28
        color: Qt.rgba(bgBase.r, bgBase.g, bgBase.b, 0.82)
        border.color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.40)
        border.width: 1.5

        opacity: 0.0
        scale: 0.93
        Component.onCompleted: {
            opacity = 1.0;
            scale = 1.0;
            passwordInput.forceActiveFocus();
        }
        Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutBack } }

        // Shake on wrong password
        SequentialAnimation {
            id: shakeAnim
            NumberAnimation { target: loginCard; property: "anchors.horizontalCenterOffset"; to: -14; duration: 45; easing.type: Easing.OutQuad }
            NumberAnimation { target: loginCard; property: "anchors.horizontalCenterOffset"; to: 14; duration: 75; easing.type: Easing.InOutQuad }
            NumberAnimation { target: loginCard; property: "anchors.horizontalCenterOffset"; to: -10; duration: 65; easing.type: Easing.InOutQuad }
            NumberAnimation { target: loginCard; property: "anchors.horizontalCenterOffset"; to: 10; duration: 55; easing.type: Easing.InOutQuad }
            NumberAnimation { target: loginCard; property: "anchors.horizontalCenterOffset"; to: 0; duration: 45; easing.type: Easing.OutQuad }
        }

        ColumnLayout {
            id: cardCol
            anchors.centerIn: parent
            width: parent.width - 52
            spacing: 18

            // Clock + Date Header
            ColumnLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 2

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: String(root.now.getHours()).padStart(2, "0") + ":" + String(root.now.getMinutes()).padStart(2, "0")
                    font.pixelSize: 44
                    font.weight: Font.Bold
                    color: fgColor
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: root.now.getDate() + " " + root.monthsTr[root.now.getMonth()] + ", " + root.daysTr[root.now.getDay()]
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    color: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.72)
                }
            }

            // User Avatar + Switcher + Host Badge
            ColumnLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 8

                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 14

                    // Prev user arrow (only if multiple users)
                    Rectangle {
                        visible: userModel.count > 1
                        width: 28; height: 28; radius: 14
                        color: prevUserMouse.containsMouse ? Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.16) : Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.06)
                        Text { anchors.centerIn: parent; text: "‹"; font.pixelSize: 18; color: fgColor }
                        MouseArea {
                            id: prevUserMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.currentUserIndex = (root.currentUserIndex - 1 + userModel.count) % userModel.count
                        }
                    }

                    // Circular Avatar
                    Rectangle {
                        width: 78
                        height: 78
                        radius: 39
                        color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.16)
                        border.color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.68)
                        border.width: 2

                        Image {
                            id: userAvatar
                            anchors.fill: parent
                            anchors.margins: 3
                            visible: false
                            fillMode: Image.PreserveAspectCrop
                            source: root.currentUserIcon()
                        }

                        OpacityMask {
                            anchors.fill: userAvatar
                            source: userAvatar
                            visible: userAvatar.status === Image.Ready
                            maskSource: Rectangle {
                                width: userAvatar.width
                                height: userAvatar.height
                                radius: width / 2
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: userAvatar.status !== Image.Ready
                            text: (root.currentUserRealName() || "Y").charAt(0).toUpperCase()
                            font.pixelSize: 30
                            font.weight: Font.Bold
                            color: accentColor
                        }
                    }

                    // Next user arrow (only if multiple users)
                    Rectangle {
                        visible: userModel.count > 1
                        width: 28; height: 28; radius: 14
                        color: nextUserMouse.containsMouse ? Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.16) : Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.06)
                        Text { anchors.centerIn: parent; text: "›"; font.pixelSize: 18; color: fgColor }
                        MouseArea {
                            id: nextUserMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.currentUserIndex = (root.currentUserIndex + 1) % userModel.count
                        }
                    }
                }

                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 8

                    Text {
                        text: root.currentUserRealName()
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        color: fgColor
                    }

                    Rectangle {
                        height: 20
                        width: hostTxt.implicitWidth + 14
                        radius: 10
                        color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.18)
                        border.color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.35)
                        border.width: 1
                        Text {
                            id: hostTxt
                            anchors.centerIn: parent
                            text: root.hostLabel
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            color: accentColor
                        }
                    }
                }
            }

            // Glass Password Field
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 46
                radius: 16
                color: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.08)
                border.color: passwordInput.activeFocus
                    ? accentColor
                    : Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.16)
                border.width: passwordInput.activeFocus ? 1.5 : 1
                Behavior on border.color { ColorAnimation { duration: 150 } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 6
                    spacing: 8

                    Text {
                        text: "●"
                        font.pixelSize: 11
                        color: passwordInput.activeFocus ? accentColor : Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.45)
                    }

                    TextInput {
                        id: passwordInput
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        verticalAlignment: TextInput.AlignVCenter
                        echoMode: TextInput.Password
                        passwordCharacter: "•"
                        color: fgColor
                        selectionColor: accentColor
                        selectedTextColor: "#090B10"
                        font.pixelSize: 14
                        focus: true
                        clip: true

                        onAccepted: root.doLogin()

                        onTextChanged: {
                            if (!root._syncing && config.syncPassword !== undefined && String(config.syncPassword) !== text) {
                                root._syncing = true;
                                config.syncPassword = text;
                                root._syncing = false;
                            }
                        }

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            text: "Şifre"
                            font.pixelSize: 14
                            color: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.42)
                            visible: passwordInput.text.length === 0
                        }
                    }

                    // Show / Hide toggle
                    Rectangle {
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        radius: 15
                        visible: passwordInput.text.length > 0
                        color: eyeMouse.containsMouse ? Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.14) : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: passwordInput.echoMode === TextInput.Password ? "◉" : "◎"
                            font.pixelSize: 14
                            color: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.72)
                        }

                        MouseArea {
                            id: eyeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const show = (passwordInput.echoMode === TextInput.Password);
                                passwordInput.echoMode = show ? TextInput.Normal : TextInput.Password;
                                if (!root._syncing && config.syncShowPassword !== undefined) {
                                    root._syncing = true;
                                    config.syncShowPassword = show ? "true" : "false";
                                    root._syncing = false;
                                }
                                passwordInput.forceActiveFocus();
                            }
                        }
                    }

                    // Login Submit Button
                    Rectangle {
                        Layout.preferredWidth: 34
                        Layout.preferredHeight: 34
                        radius: 12
                        color: submitMouse.containsMouse
                            ? accentColor
                            : Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.85)
                        scale: submitMouse.pressed ? 0.92 : 1.0
                        Behavior on scale { NumberAnimation { duration: 120 } }

                        Text {
                            anchors.centerIn: parent
                            text: "→"
                            font.pixelSize: 17
                            font.weight: Font.Bold
                            color: "#090B10"
                        }

                        MouseArea {
                            id: submitMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.doLogin()
                        }
                    }
                }
            }

            // Caps Lock / Error Badge
            Rectangle {
                readonly property string statusText: {
                    const parts = [];
                    if (keyboard.capsLock) parts.push("Caps Lock açık");
                    if (root.errorMessage) parts.push(root.errorMessage);
                    return parts.join("  ·  ");
                }
                visible: statusText.length > 0
                Layout.alignment: Qt.AlignHCenter
                height: statusTxt.implicitHeight + 12
                width: Math.min(parent.width, statusTxt.implicitWidth + 24)
                radius: 12
                color: root.errorMessage.length > 0
                    ? Qt.rgba(0.94, 0.33, 0.31, 0.20)
                    : Qt.rgba(1.0, 0.72, 0.30, 0.18)
                border.color: root.errorMessage.length > 0
                    ? Qt.rgba(0.94, 0.33, 0.31, 0.55)
                    : Qt.rgba(1.0, 0.72, 0.30, 0.45)
                border.width: 1

                Text {
                    id: statusTxt
                    anchors.centerIn: parent
                    text: parent.statusText
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    color: root.errorMessage.length > 0 ? "#EF9A9A" : "#FFD54F"
                }
            }

            // Session Selector Pill
            Rectangle {
                visible: sessionModel.count > 0
                Layout.alignment: Qt.AlignHCenter
                height: 30
                width: sessionRow.implicitWidth + 24
                radius: 15
                color: sessionMouse.containsMouse
                    ? Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.14)
                    : Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.06)
                border.color: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, sessionMouse.containsMouse ? 0.28 : 0.12)
                border.width: 1

                RowLayout {
                    id: sessionRow
                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        text: "Oturum:"
                        font.pixelSize: 11
                        color: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.58)
                    }
                    Text {
                        text: root.currentSessionName()
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        color: accentColor
                    }
                    Text {
                        visible: sessionModel.count > 1
                        text: "▾"
                        font.pixelSize: 10
                        color: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.6)
                    }
                }

                MouseArea {
                    id: sessionMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (sessionModel.count > 1) {
                            root.currentSessionIndex = (root.currentSessionIndex + 1) % sessionModel.count;
                        }
                    }
                }
            }

            // Power Action Pills (Sleep, Reboot, Shutdown)
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 12

                Repeater {
                    model: [
                        { id: "sleep",  label: "Uyku",           symbol: "☾", glow: "#64B5F6", visible: sddm.canSuspend },
                        { id: "reboot", label: "Yeniden Başlat", symbol: "↻", glow: "#FFB74D", visible: sddm.canReboot },
                        { id: "halt",   label: "Kapat",          symbol: "⏻", glow: "#EF5350", visible: sddm.canPowerOff }
                    ]

                    delegate: Rectangle {
                        id: pTile
                        required property var modelData
                        visible: modelData.visible
                        readonly property bool hot: pMouse.containsMouse
                        readonly property color glowColor: modelData.glow

                        Layout.preferredWidth: 116
                        Layout.preferredHeight: 40
                        radius: 14
                        color: hot
                            ? Qt.rgba(glowColor.r, glowColor.g, glowColor.b, 0.22)
                            : Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.06)
                        border.color: hot
                            ? glowColor
                            : Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.12)
                        border.width: hot ? 1.5 : 1

                        scale: pMouse.pressed ? 0.95 : (hot ? 1.03 : 1.0)
                        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                        Behavior on color { ColorAnimation { duration: 140 } }

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                text: pTile.modelData.symbol
                                font.pixelSize: 14
                                color: pTile.hot ? pTile.glowColor : fgColor
                            }
                            Text {
                                text: pTile.modelData.label
                                font.pixelSize: 11
                                font.weight: pTile.hot ? Font.Bold : Font.Medium
                                color: pTile.hot ? fgColor : Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.85)
                            }
                        }

                        MouseArea {
                            id: pMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (pTile.modelData.id === "sleep") sddm.suspend();
                                else if (pTile.modelData.id === "reboot") sddm.reboot();
                                else if (pTile.modelData.id === "halt") sddm.powerOff();
                            }
                        }
                    }
                }
            }
        }
    }

    // Bottom Bar: Keyboard Layout Switcher
    Rectangle {
        visible: keyboard.layouts.length > 1
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.margins: 18
        height: 32
        width: kbTxt.implicitWidth + 24
        radius: 16
        color: kbMouse.containsMouse ? Qt.rgba(bgBase.r, bgBase.g, bgBase.b, 0.88) : Qt.rgba(bgBase.r, bgBase.g, bgBase.b, 0.65)
        border.color: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.18)
        border.width: 1

        Text {
            id: kbTxt
            anchors.centerIn: parent
            text: keyboard.layouts.length > 0 ? keyboard.layouts[keyboard.currentLayout].shortName.toUpperCase() : "TR"
            font.pixelSize: 11
            font.weight: Font.Bold
            color: fgColor
        }

        MouseArea {
            id: kbMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: keyboard.currentLayout = (keyboard.currentLayout + 1) % keyboard.layouts.length
        }
    }
}
