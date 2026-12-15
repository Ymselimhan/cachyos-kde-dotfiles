/*
    Nova Glass Lock Screen UI for KDE Plasma 6.8+
    Matches com.nova.glass.logout Material You frosted glass aesthetic.
*/

pragma ComponentBehavior: Bound

import QtQml
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects

import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.private.accessibility
import org.kde.plasma.workspace.components as PW
import org.kde.plasma.workspace.keyboardlayout as Keyboards
import org.kde.plasma.private.keyboardindicator as KeyboardIndicator
import org.kde.kirigami as Kirigami
import org.kde.kscreenlocker as ScreenLocker
import org.kde.ki18n

import org.kde.plasma.private.sessions
import org.kde.breeze.components

Item {
    id: lockScreenUi

    readonly property bool softwareRendering: GraphicsInfo.api === GraphicsInfo.Software
    property string pendingPassword: ""

    Kirigami.Theme.inherit: false
    Kirigami.Theme.colorSet: Kirigami.Theme.Window

    readonly property color bgBase: Kirigami.Theme.backgroundColor
    readonly property color fgColor: Kirigami.Theme.textColor
    readonly property color accentColor: Kirigami.Theme.highlightColor

    readonly property var daysTr: ["Pazar", "Pazartesi", "Salı", "Çarşamba", "Perşembe", "Cuma", "Cumartesi"]
    readonly property var monthsTr: [
        "Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran",
        "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık"
    ]
    property var now: new Date()
    property bool isErrorNotification: false

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: lockScreenUi.now = new Date()
    }

    function handleMessage(msg, isError) {
        if (!msg) return;
        lockScreenUi.isErrorNotification = !!isError;
        if (!root.notification) {
            root.notification = msg;
        } else if (root.notification.includes(msg)) {
            root.notificationRepeated();
        } else {
            root.notification += "\n" + msg;
        }
        lockScreenRoot.uiVisible = true;
    }

    function submitPassword() {
        const pwd = passwordInput.text;
        if (authenticator.pamTimeout) {
            lockScreenUi.pendingPassword = pwd;
            passwordInput.enabled = false;
        } else {
            authenticator.respond(pwd);
        }
    }

    Connections {
        target: authenticator
        ignoreUnknownSignals: true
        function onFailed(kind) {
            if (kind !== 0) return;
            lockScreenUi.handleMessage("Kilit açılamadı — şifre hatalı", true);
            root.clearPassword();
            authenticator.startAuthenticating();
            notificationRemoveTimer.restart();
            shakeAnim.start();
        }

        function onSucceeded() {
            authenticator.stopAuthenticating();
            Qt.quit();
        }

        function onInfoMessageChanged() {
            lockScreenUi.handleMessage(authenticator.infoMessage, false);
        }

        function onErrorMessageChanged() {
            lockScreenUi.handleMessage(authenticator.errorMessage, true);
        }

        function onPromptChanged() {
            lockScreenUi.handleMessage(authenticator.prompt, false);
        }

        function onPromptForSecretChanged() {
            passwordInput.echoMode = TextInput.Password;
            passwordInput.forceActiveFocus();
        }

        function onPamTimeoutChanged() {
            if (!authenticator.pamTimeout && lockScreenUi.pendingPassword.length > 0) {
                authenticator.respond(lockScreenUi.pendingPassword);
                lockScreenUi.pendingPassword = "";
                passwordInput.enabled = true;
            }
        }
    }

    SessionManagement {
        id: sessionManagement
    }

    AccessibilityStatus {
        id: accessibilityStatus
    }

    KeyboardIndicator.KeyState {
        id: capsLockState
        key: Qt.Key_CapsLock
    }

    Connections {
        target: sessionManagement
        function onAboutToSuspend() {
            root.clearPassword();
        }
    }

    Connections {
        target: root
        function onClearPassword() {
            passwordInput.text = "";
            passwordInput.text = Qt.binding(() => PasswordSync.password);
            if (lockScreenRoot.uiVisible) {
                passwordInput.forceActiveFocus();
            }
        }
    }

    MouseArea {
        id: lockScreenRoot
        anchors.fill: parent

        property bool uiVisible: false
        property bool seenPositionChange: false
        property bool blockUI: passwordInput.text.length > 0 || Keyboards.KWinVirtualKeyboard.visible

        hoverEnabled: true
        cursorShape: uiVisible ? Qt.ArrowCursor : Qt.BlankCursor
        drag.filterChildren: true

        onPressed: {
            uiVisible = true;
            passwordInput.forceActiveFocus();
        }
        onPositionChanged: {
            if (seenPositionChange) {
                uiVisible = true;
            }
            seenPositionChange = true;
        }
        onUiVisibleChanged: {
            if (uiVisible) {
                if (Window.window) Window.window.requestActivate();
                passwordInput.forceActiveFocus();
            }
            if (blockUI) {
                fadeoutTimer.running = false;
            } else if (uiVisible) {
                fadeoutTimer.restart();
            }
            authenticator.startAuthenticating();
        }
        onBlockUIChanged: {
            if (blockUI) {
                fadeoutTimer.running = false;
                uiVisible = true;
            } else {
                fadeoutTimer.restart();
            }
        }

        Timer {
            interval: 1000
            running: !authenticator.unlocked && lockScreenRoot.uiVisible
            repeat: true
            onTriggered: authenticator.startAuthenticating()
        }

        ScreenLocker.ActiveScreenMonitor {
            id: activeScreenMonitor
            lockscreenState: ScreenLocker.LockscreenState
            window: lockScreenRoot.Window.window
            onActiveChanged: {
                if (!active) {
                    lockScreenRoot.uiVisible = false;
                }
            }
        }

        Keys.onEscapePressed: {
            if (uiVisible) {
                uiVisible = false;
                if (Keyboards.KWinVirtualKeyboard.visible) {
                    Keyboards.KWinVirtualKeyboard.active = false;
                }
                root.clearPassword();
            }
        }

        Keys.onPressed: event => {
            if (!uiVisible && event.key !== Qt.Key_Escape) {
                uiVisible = true;
                passwordInput.forceActiveFocus();
                const isControlKey = event.key === Qt.Key_Return
                    || event.key === Qt.Key_Enter
                    || event.key === Qt.Key_Tab
                    || event.key === Qt.Key_Backtab
                    || event.key === Qt.Key_Backspace
                    || event.key === Qt.Key_Delete;
                const hasPrintableText = event.text && event.text.length > 0 && !/^[\x00-\x1F\x7F]+$/.test(event.text);
                if (!isControlKey && hasPrintableText && !(event.modifiers & Qt.ControlModifier) && !(event.modifiers & Qt.AltModifier)) {
                    passwordInput.insert(passwordInput.length, event.text);
                    event.accepted = true;
                    return;
                }
                if (isControlKey) {
                    event.accepted = true;
                    return;
                }
            }
            event.accepted = false;
        }

        Timer {
            id: fadeoutTimer
            interval: 12000
            onTriggered: {
                if (!lockScreenRoot.blockUI) {
                    passwordInput.echoMode = TextInput.Password;
                    lockScreenRoot.uiVisible = false;
                }
            }
        }

        Timer {
            id: notificationRemoveTimer
            interval: 3500
            onTriggered: {
                root.notification = "";
                lockScreenUi.isErrorNotification = false;
            }
        }

        // Smooth launch fade-in
        opacity: 0
        Component.onCompleted: opacity = 1
        Behavior on opacity { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

        // Blurred Wallpaper Backdrop
        FastBlur {
            id: wallpaperBlur
            anchors.fill: parent
            source: (typeof wallpaper !== "undefined" && wallpaper !== null) ? wallpaper : null
            visible: source !== null && !lockScreenUi.softwareRendering
            radius: lockScreenRoot.uiVisible ? 52 : 0
            Behavior on radius { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        }

        // Dark vignette overlay
        Rectangle {
            anchors.fill: parent
            color: "#090B10"
            opacity: lockScreenRoot.uiVisible ? 0.62 : 0.24
            Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        }

        // ============================================================
        // IDLE CLOCK (Screensaver / Sleep-wake view when !uiVisible)
        // ============================================================
        Item {
            id: idleClockContainer
            anchors.fill: parent
            opacity: lockScreenRoot.uiVisible ? 0.0 : 1.0
            visible: opacity > 0.01 && config.alwaysShowClock && !config.hideClockWhenIdle
            scale: lockScreenRoot.uiVisible ? 0.94 : 1.0

            Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

            Rectangle {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -parent.height * 0.08
                width: Math.max(idleCol.implicitWidth + 72, 320)
                height: idleCol.implicitHeight + 48
                radius: 32
                color: Qt.rgba(bgBase.r, bgBase.g, bgBase.b, 0.45)
                border.color: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.16)
                border.width: 1

                ColumnLayout {
                    id: idleCol
                    anchors.centerIn: parent
                    spacing: 8

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: String(lockScreenUi.now.getHours()).padStart(2, "0") + ":" + String(lockScreenUi.now.getMinutes()).padStart(2, "0")
                        font.pixelSize: 76
                        font.weight: Font.Bold
                        color: "#FFFFFF"
                    }

                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 10

                        Text {
                            text: lockScreenUi.now.getDate() + " " + lockScreenUi.monthsTr[lockScreenUi.now.getMonth()] + ", " + lockScreenUi.daysTr[lockScreenUi.now.getDay()]
                            font.pixelSize: 15
                            font.weight: Font.Medium
                            color: Qt.rgba(1, 1, 1, 0.85)
                        }

                        Rectangle {
                            height: 22
                            width: idleUserTxt.implicitWidth + 16
                            radius: 11
                            color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.25)
                            border.color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.5)
                            border.width: 1
                            Text {
                                id: idleUserTxt
                                anchors.centerIn: parent
                                text: "Yms · CachyOS"
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                color: "#FFFFFF"
                            }
                        }
                    }
                }
            }

            // Bottom subtle wake hint
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 44
                height: 32
                width: hintTxt.implicitWidth + 28
                radius: 16
                color: Qt.rgba(0, 0, 0, 0.35)
                border.color: Qt.rgba(1, 1, 1, 0.14)
                border.width: 1

                Text {
                    id: hintTxt
                    anchors.centerIn: parent
                    text: "Kilidi açmak için bir tuşa basın veya tıklayın"
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: Qt.rgba(1, 1, 1, 0.78)
                }
            }
        }

        // ============================================================
        // ACTIVE UNLOCK GLASS CARD (matches Nova Glass Logout)
        // ============================================================
        Rectangle {
            id: unlockCard
            anchors.centerIn: parent
            width: Math.min(parent.width - 48, 460)
            height: cardCol.implicitHeight + 52
            radius: 28
            color: Qt.rgba(bgBase.r, bgBase.g, bgBase.b, 0.82)
            border.color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.40)
            border.width: 1.5

            opacity: lockScreenRoot.uiVisible ? 1.0 : 0.0
            visible: opacity > 0.01
            scale: lockScreenRoot.uiVisible ? 1.0 : 0.92

            Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }

            // Horizontal shake animation on wrong password
            SequentialAnimation {
                id: shakeAnim
                NumberAnimation { target: unlockCard; property: "anchors.horizontalCenterOffset"; to: -14; duration: 45; easing.type: Easing.OutQuad }
                NumberAnimation { target: unlockCard; property: "anchors.horizontalCenterOffset"; to: 14; duration: 75; easing.type: Easing.InOutQuad }
                NumberAnimation { target: unlockCard; property: "anchors.horizontalCenterOffset"; to: -10; duration: 65; easing.type: Easing.InOutQuad }
                NumberAnimation { target: unlockCard; property: "anchors.horizontalCenterOffset"; to: 10; duration: 55; easing.type: Easing.InOutQuad }
                NumberAnimation { target: unlockCard; property: "anchors.horizontalCenterOffset"; to: 0; duration: 45; easing.type: Easing.OutQuad }
            }

            // Prevent clicks inside card from bubbling
            MouseArea { anchors.fill: parent }

            ColumnLayout {
                id: cardCol
                anchors.centerIn: parent
                width: parent.width - 52
                spacing: 18

                // Live Clock + Date
                ColumnLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 2

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: String(lockScreenUi.now.getHours()).padStart(2, "0") + ":" + String(lockScreenUi.now.getMinutes()).padStart(2, "0")
                        font.pixelSize: 40
                        font.weight: Font.Bold
                        color: fgColor
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: lockScreenUi.now.getDate() + " " + lockScreenUi.monthsTr[lockScreenUi.now.getMonth()] + ", " + lockScreenUi.daysTr[lockScreenUi.now.getDay()]
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.72)
                    }
                }

                // User Avatar + Name Pill
                ColumnLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 8

                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        width: 74
                        height: 74
                        radius: 37
                        color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.18)
                        border.color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.65)
                        border.width: 2

                        Image {
                            id: avatarImg
                            anchors.fill: parent
                            anchors.margins: 3
                            visible: false
                            fillMode: Image.PreserveAspectCrop
                            source: (typeof kscreenlocker_userImage !== "undefined" && kscreenlocker_userImage !== "")
                                ? "file://" + kscreenlocker_userImage.split("/").map(encodeURIComponent).join("/")
                                : ""
                        }

                        OpacityMask {
                            anchors.fill: avatarImg
                            source: avatarImg
                            visible: avatarImg.status === Image.Ready
                            maskSource: Rectangle {
                                width: avatarImg.width
                                height: avatarImg.height
                                radius: width / 2
                            }
                        }

                        Kirigami.Icon {
                            anchors.centerIn: parent
                            width: 36
                            height: 36
                            visible: avatarImg.status !== Image.Ready
                            source: "user-identity"
                            color: accentColor
                        }
                    }

                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 8

                        Text {
                            text: (typeof kscreenlocker_userName !== "undefined" && kscreenlocker_userName !== "")
                                ? kscreenlocker_userName
                                : "Yms"
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                            color: fgColor
                        }

                        Rectangle {
                            height: 20
                            width: hostBadgeTxt.implicitWidth + 14
                            radius: 10
                            color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.18)
                            border.color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.35)
                            border.width: 1
                            Text {
                                id: hostBadgeTxt
                                anchors.centerIn: parent
                                text: "CachyOS"
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                color: accentColor
                            }
                        }
                    }
                }

                // Glass Password Input Row
                Rectangle {
                    id: passwordShell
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

                        Kirigami.Icon {
                            Layout.preferredWidth: 18
                            Layout.preferredHeight: 18
                            source: "object-locked"
                            color: passwordInput.activeFocus ? accentColor : Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.55)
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
                            selectedTextColor: "#FFFFFF"
                            font.pixelSize: 14
                            focus: true
                            clip: true
                            text: PasswordSync.password
                            cursorVisible: lockScreenRoot.uiVisible && activeFocus

                            onAccepted: {
                                if (lockScreenRoot.uiVisible) {
                                    lockScreenUi.submitPassword();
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

                        Binding {
                            target: PasswordSync
                            property: "password"
                            value: passwordInput.text
                        }

                        // Toggle show/hide password
                        Rectangle {
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 30
                            radius: 15
                            visible: passwordInput.text.length > 0
                            color: eyeMouse.containsMouse ? Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.14) : "transparent"

                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: 16
                                height: 16
                                source: passwordInput.echoMode === TextInput.Password ? "password-show-on" : "password-show-off"
                                color: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.72)
                            }

                            MouseArea {
                                id: eyeMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    passwordInput.echoMode = (passwordInput.echoMode === TextInput.Password)
                                        ? TextInput.Normal
                                        : TextInput.Password;
                                    passwordInput.forceActiveFocus();
                                }
                            }
                        }

                        // Submit / Unlock Button
                        Rectangle {
                            id: unlockBtn
                            Layout.preferredWidth: 34
                            Layout.preferredHeight: 34
                            radius: 12
                            color: unlockMouse.containsMouse
                                ? accentColor
                                : Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.85)
                            scale: unlockMouse.pressed ? 0.92 : 1.0
                            Behavior on scale { NumberAnimation { duration: 120 } }

                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: 18
                                height: 18
                                source: "go-next"
                                color: "#FFFFFF"
                            }

                            MouseArea {
                                id: unlockMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: lockScreenUi.submitPassword()
                            }
                        }
                    }
                }

                // Notification / Caps Lock Badge
                Rectangle {
                    readonly property string statusText: {
                        const parts = [];
                        if (capsLockState.locked) parts.push("Caps Lock açık");
                        if (accessibilityStatus.slowKeysEnabled) parts.push("Yavaş Tuşlar etkin");
                        if (root.notification) parts.push(root.notification);
                        return parts.join("  ·  ");
                    }
                    visible: statusText.length > 0
                    Layout.alignment: Qt.AlignHCenter
                    height: statusTxt.implicitHeight + 12
                    width: Math.min(parent.width, statusTxt.implicitWidth + 24)
                    radius: 12
                    color: lockScreenUi.isErrorNotification
                        ? Qt.rgba(0.94, 0.33, 0.31, 0.20)
                        : Qt.rgba(1.0, 0.72, 0.30, 0.18)
                    border.color: lockScreenUi.isErrorNotification
                        ? Qt.rgba(0.94, 0.33, 0.31, 0.55)
                        : Qt.rgba(1.0, 0.72, 0.30, 0.45)
                    border.width: 1

                    Text {
                        id: statusTxt
                        anchors.centerIn: parent
                        text: parent.statusText
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        color: lockScreenUi.isErrorNotification ? "#EF9A9A" : "#FFD54F"
                        elide: Text.ElideRight
                    }
                }

                // Embedded Media Controls (when media is playing)
                Loader {
                    Layout.fillWidth: true
                    Layout.preferredHeight: item ? item.implicitHeight : 0
                    visible: status === Loader.Ready && Layout.preferredHeight > 0
                    active: config.showMediaControls
                    source: "MediaControls.qml"
                }

                // Quick Sleep / Power Action Tiles
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 12

                    Repeater {
                        model: [
                            { id: "sleep",     label: "Uyku",               icon: "system-suspend",           glow: "#64B5F6", visible: sessionManagement.canSuspend },
                            { id: "hibernate", label: "Hazırda Beklet",     icon: "system-suspend-hibernate", glow: "#9575CD", visible: sessionManagement.canHibernate },
                            { id: "switch",    label: "Kullanıcı Değiştir", icon: "system-switch-user",       glow: "#4DB6AC", visible: sessionManagement.canSwitchUser }
                        ]

                        delegate: Rectangle {
                            id: actTile
                            required property var modelData
                            visible: modelData.visible
                            readonly property bool hot: actMouse.containsMouse
                            readonly property color glowColor: modelData.glow

                            Layout.preferredWidth: 118
                            Layout.preferredHeight: 42
                            radius: 14
                            color: hot
                                ? Qt.rgba(glowColor.r, glowColor.g, glowColor.b, 0.22)
                                : Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.06)
                            border.color: hot
                                ? glowColor
                                : Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.12)
                            border.width: hot ? 1.5 : 1

                            scale: actMouse.pressed ? 0.95 : (hot ? 1.03 : 1.0)
                            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                            Behavior on color { ColorAnimation { duration: 140 } }

                            RowLayout {
                                anchors.centerIn: parent
                                spacing: 7

                                Kirigami.Icon {
                                    Layout.preferredWidth: 18
                                    Layout.preferredHeight: 18
                                    source: actTile.modelData.icon
                                    color: actTile.hot ? actTile.glowColor : fgColor
                                }

                                Text {
                                    text: actTile.modelData.label
                                    font.pixelSize: 11
                                    font.weight: actTile.hot ? Font.Bold : Font.Medium
                                    color: actTile.hot ? fgColor : Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.85)
                                }
                            }

                            MouseArea {
                                id: actMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (actTile.modelData.id === "sleep") sessionManagement.suspend();
                                    else if (actTile.modelData.id === "hibernate") sessionManagement.hibernate();
                                    else if (actTile.modelData.id === "switch") sessionManagement.switchUser();
                                }
                            }
                        }
                    }
                }
            }
        }

        // Volume / Brightness OSD on lock screen
        Loader {
            z: 2
            active: root.viewVisible
            source: "LockOsd.qml"
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: Kirigami.Units.gridUnit * 3
            }
        }

        // Bottom Floating Bar (Virtual Keyboard, Layout, Battery)
        RowLayout {
            id: footer
            opacity: lockScreenRoot.uiVisible ? 1.0 : 0.0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 220 } }
            anchors {
                bottom: parent.bottom
                left: parent.left
                right: parent.right
                margins: 14
            }
            spacing: 8

            PlasmaComponents3.ToolButton {
                id: virtualKeyboardButton
                focusPolicy: Qt.TabFocus
                text: "Sanal Klavye"
                icon.name: Keyboards.KWinVirtualKeyboard.visible ? "input-keyboard-virtual-on" : "input-keyboard-virtual-off"
                onClicked: {
                    if (Keyboards.KWinVirtualKeyboard.visible) {
                        Keyboards.KWinVirtualKeyboard.active = false;
                    } else {
                        passwordInput.forceActiveFocus();
                        Keyboards.KWinVirtualKeyboard.forceActivate();
                    }
                }
            }

            PlasmaComponents3.ToolButton {
                id: keyboardButton
                focusPolicy: Qt.TabFocus
                icon.name: "input-keyboard"

                PW.KeyboardLayoutSwitcher {
                    id: keyboardLayoutSwitcher
                    anchors.fill: parent
                    acceptedButtons: Qt.NoButton
                }

                text: keyboardLayoutSwitcher.layoutNames.longName
                onClicked: keyboardLayoutSwitcher.keyboardLayout.switchToNextLayout()
                visible: keyboardLayoutSwitcher.hasMultipleKeyboardLayouts
            }

            Item { Layout.fillWidth: true }

            Battery {}
        }
    }
}
