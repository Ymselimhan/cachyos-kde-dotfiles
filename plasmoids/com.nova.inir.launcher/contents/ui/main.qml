import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import org.kde.plasma.plasmoid
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root
    preferredRepresentation: compactRepresentation

    property var allApps: []
    property var filteredApps: []
    property string query: ""
    property bool _hoveringCompact: false
    property bool _hoveringPopup: false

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

    readonly property var pinnedIds: [
        "brave-browser.desktop",
        "org.kde.dolphin.desktop",
        "org.kde.konsole.desktop",
        "steam.desktop",
        "com.heroicgameslauncher.hgl.desktop",
        "systemsettings.desktop"
    ]

    function fetchApps() {
        var x = new XMLHttpRequest()
        x.open("GET", "http://127.0.0.1:8799/api/apps")
        x.onreadystatechange = function() {
            if (x.readyState === XMLHttpRequest.DONE && x.status === 200) {
                try {
                    var d = JSON.parse(x.responseText)
                    if (d.apps) {
                        root.allApps = d.apps
                        root.updateFilter()
                    }
                } catch (e) {}
            }
        }
        x.send()
    }

    function updateFilter() {
        var q = (root.query || "").trim().toLowerCase()
        if (!q) {
            // Show pinned apps first, then alphabetical
            var pinned = []
            var rest = []
            for (var i = 0; i < root.allApps.length; i++) {
                var a = root.allApps[i]
                if (root.pinnedIds.indexOf(a.id) >= 0) pinned.push(a)
                else rest.push(a)
            }
            root.filteredApps = pinned.concat(rest)
            return
        }
        var res = []
        for (var j = 0; j < root.allApps.length; j++) {
            var item = root.allApps[j]
            if (item.name.toLowerCase().indexOf(q) >= 0 || item.id.toLowerCase().indexOf(q) >= 0) {
                res.push(item)
            }
        }
        root.filteredApps = res
    }

    function launchApp(appId) {
        var x = new XMLHttpRequest()
        x.open("POST", "http://127.0.0.1:8799/api/launch/" + encodeURIComponent(appId))
        x.send()
        root.expanded = false
    }

    onExpandedChanged: {
        if (expanded) {
            root.query = ""
            root.fetchApps()
        }
    }

    Connections {
        target: Plasmoid
        function onActivated() {
            hoverCloseTimer.stop()
        }
    }

    Component.onCompleted: root.fetchApps()

    compactRepresentation: Item {
        readonly property bool isHot: mouse.containsMouse || root.expanded
        Layout.minimumWidth: isHot ? 44 : 32
        Layout.preferredWidth: isHot ? 44 : 32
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

        Rectangle {
            anchors.centerIn: parent
            width: isHot ? 36 : 28
            height: 28
            radius: 14
            scale: isHot ? 1.12 : 1.0
            color: isHot
                ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.28)
                : "transparent"

            Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
            Behavior on color { ColorAnimation { duration: 150 } }

            Kirigami.Icon {
                anchors.centerIn: parent
                source: "distributor-logo-cachyos"
                fallback: "start-here-kde-symbolic"
                isMask: true
                color: isHot ? Kirigami.Theme.highlightColor : "#EEFFFFFF"
                implicitWidth: 20
                implicitHeight: 20
                Behavior on color { ColorAnimation { duration: 150 } }
            }
        }

        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.expanded = !root.expanded
        }
    }

    fullRepresentation: Item {
        Layout.minimumWidth: 420
        Layout.minimumHeight: 460
        Layout.preferredWidth: 440
        Layout.preferredHeight: 480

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

            // iNiR tarzı üst arama çubuğu
            Rectangle {
                Layout.fillWidth: true
                height: 40
                radius: 14
                color: "#26000000"
                border.color: searchInput.activeFocus ? Kirigami.Theme.highlightColor : "#33ffffff"
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 10
                    spacing: 8

                    Kirigami.Icon {
                        source: "search"
                        implicitWidth: 16
                        implicitHeight: 16
                        opacity: 0.75
                    }

                    TextField {
                        id: searchInput
                        Layout.fillWidth: true
                        placeholderText: "Uygulama ara..."
                        text: root.query
                        background: Item {}
                        color: Kirigami.Theme.textColor
                        font.pixelSize: 13
                        onTextChanged: {
                            root.query = text
                            root.updateFilter()
                        }
                        Keys.onReturnPressed: {
                            if (root.filteredApps.length > 0)
                                root.launchApp(root.filteredApps[0].id)
                        }
                        Keys.onEscapePressed: root.expanded = false

                        Connections {
                            target: root
                            function onExpandedChanged() {
                                if (root.expanded) {
                                    searchInput.text = ""
                                    searchInput.forceActiveFocus()
                                }
                            }
                        }
                    }
                }
            }

            // Uygulama Izgarası (4 sütun, iNiR Overview tarzı)
            GridView {
                id: appGrid
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                cellWidth: Math.floor(width / 4)
                cellHeight: 88
                model: root.filteredApps

                delegate: Item {
                    width: appGrid.cellWidth
                    height: appGrid.cellHeight

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 4
                        radius: 12
                        color: cardMouse.containsMouse
                            ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.22)
                            : "#14ffffff"
                        border.color: cardMouse.containsMouse ? Kirigami.Theme.highlightColor : "#18ffffff"
                        border.width: 1

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 6
                            spacing: 5

                            Kirigami.Icon {
                                Layout.alignment: Qt.AlignHCenter
                                source: modelData.icon || "application-x-executable"
                                implicitWidth: 34
                                implicitHeight: 34
                            }

                            Text {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                maximumLineCount: 2
                                wrapMode: Text.Wrap
                                font.pixelSize: 10
                                color: Kirigami.Theme.textColor
                                text: modelData.name
                            }
                        }

                        MouseArea {
                            id: cardMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.launchApp(modelData.id)
                        }
                    }
                }
            }
        }
    }
}
