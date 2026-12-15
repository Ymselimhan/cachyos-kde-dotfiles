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

    property var events: []
    property var now: new Date()
    property string rangeMode: "week" // "today" | "week"

    function formatDateKey(d) {
        return d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0")
    }

    function todayKey() {
        return root.formatDateKey(root.now)
    }

    function endKey() {
        var d = new Date(root.now.getFullYear(), root.now.getMonth(), root.now.getDate() + (root.rangeMode === "today" ? 0 : 6))
        return root.formatDateKey(d)
    }

    function upcoming() {
        var tk = root.todayKey()
        var ek = root.endKey()
        var out = []
        for (var i = 0; i < root.events.length; i++) {
            var dt = root.events[i].date
            if (dt >= tk && dt <= ek) out.push(root.events[i])
        }
        return out.slice(0, 5)
    }

    function fetchAgenda() {
        root.now = new Date()
        var xhr = new XMLHttpRequest()
        xhr.open("GET", "http://127.0.0.1:8799/api/state")
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                try {
                    var d = JSON.parse(xhr.responseText)
                    if (d.calendar) root.events = d.calendar
                } catch (e) {}
            }
        }
        xhr.send()
    }

    function forceRefresh() {
        var xhr = new XMLHttpRequest()
        xhr.open("POST", "http://127.0.0.1:8799/api/calendar/refresh")
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                try {
                    var d = JSON.parse(xhr.responseText)
                    if (d.calendar) root.events = d.calendar
                } catch (e) {}
            }
        }
        xhr.send()
    }

    function toggleDone(ev) {
        if (!ev) return
        var href = ev.href || ""
        var uid = ev.uid || ""
        var next = []
        for (var i = 0; i < root.events.length; i++) {
            var item = Object.assign({}, root.events[i])
            if ((href && item.href === href) || (uid && item.uid === uid)) {
                item.done = !item.done
                var t = item.title || ""
                if (item.done && t.indexOf("✅ ") !== 0) item.title = "✅ " + t
                else if (!item.done && t.indexOf("✅ ") === 0) item.title = t.slice(2)
            }
            next.push(item)
        }
        root.events = next
        var xhr = new XMLHttpRequest()
        xhr.open("POST", "http://127.0.0.1:8799/api/calendar/toggle")
        xhr.setRequestHeader("Content-Type", "application/json")
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                try {
                    var d = JSON.parse(xhr.responseText)
                    if (d.calendar) root.events = d.calendar
                } catch (e) {}
            }
        }
        xhr.send(JSON.stringify({ href: href, uid: uid }))
    }

    Timer {
        interval: 10000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.fetchAgenda()
    }

    fullRepresentation: Item {
        Layout.minimumWidth: 270
        Layout.minimumHeight: cardRect.height
        implicitWidth: 336
        implicitHeight: Math.max(110, cardCol.implicitHeight + 20)

        Rectangle {
            id: cardRect
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: cardCol.implicitHeight + 20
            radius: 16
            color: "#7a14161e"
            border.color: "#33ffffff"
            border.width: 1

            Behavior on height { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

            ColumnLayout {
                id: cardCol
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 10
                spacing: 6

                // Başlık
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        width: 6; height: 6; radius: 3
                        color: Kirigami.Theme.highlightColor
                    }
                    Text {
                        Layout.fillWidth: true
                        text: "AJANDA & GÖREVLER"
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        font.letterSpacing: 1.0
                        color: "#e2e8f0"
                    }
                    Rectangle {
                        implicitHeight: 18
                        implicitWidth: modeRow.implicitWidth + 4
                        radius: 9
                        color: "#1effffff"
                        RowLayout {
                            id: modeRow
                            anchors.centerIn: parent
                            spacing: 2
                            Rectangle {
                                implicitHeight: 14
                                implicitWidth: todayLbl.implicitWidth + 8
                                radius: 7
                                color: root.rangeMode === "today" ? Kirigami.Theme.highlightColor : "transparent"
                                Text {
                                    id: todayLbl
                                    anchors.centerIn: parent
                                    text: "Bugün"
                                    font.pixelSize: 9
                                    font.weight: root.rangeMode === "today" ? Font.Bold : Font.Normal
                                    color: root.rangeMode === "today" ? "#111318" : "#cbd5e1"
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.rangeMode = "today"
                                }
                            }
                            Rectangle {
                                implicitHeight: 14
                                implicitWidth: weekLbl.implicitWidth + 8
                                radius: 7
                                color: root.rangeMode === "week" ? Kirigami.Theme.highlightColor : "transparent"
                                Text {
                                    id: weekLbl
                                    anchors.centerIn: parent
                                    text: "Hafta"
                                    font.pixelSize: 9
                                    font.weight: root.rangeMode === "week" ? Font.Bold : Font.Normal
                                    color: root.rangeMode === "week" ? "#111318" : "#cbd5e1"
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.rangeMode = "week"
                                }
                            }
                        }
                    }
                    Rectangle {
                        width: 18; height: 18; radius: 9
                        color: refMa.containsMouse ? Kirigami.Theme.highlightColor : "#22ffffff"
                        Text {
                            anchors.centerIn: parent
                            text: "↻"
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            color: refMa.containsMouse ? "#111318" : "#e2e8f0"
                        }
                        MouseArea {
                            id: refMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.forceRefresh()
                        }
                    }
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: "#22ffffff" }

                Repeater {
                    model: root.upcoming()
                    delegate: Rectangle {
                        readonly property bool isTodayEv: modelData.date === root.todayKey()
                        readonly property bool isDone: !!modelData.done
                        readonly property string cleanTitle: (modelData.title || "").indexOf("✅ ") === 0
                            ? (modelData.title || "").slice(2)
                            : (modelData.title || "")
                        Layout.fillWidth: true
                        implicitHeight: evRow.implicitHeight + 10
                        radius: 10
                        color: isDone
                            ? "#12ffffff"
                            : (isTodayEv
                                ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.18)
                                : (evMa.containsMouse ? "#28ffffff" : "#1cffffff"))
                        border.width: 1
                        border.color: isDone
                            ? "#334ade80"
                            : (isTodayEv ? Kirigami.Theme.highlightColor : (evMa.containsMouse ? "#44ffffff" : "#20ffffff"))

                        MouseArea {
                            id: evMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleDone(modelData)
                        }

                        RowLayout {
                            id: evRow
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 8

                            Rectangle {
                                implicitWidth: 52
                                implicitHeight: 28
                                radius: 7
                                opacity: isDone ? 0.55 : 1.0
                                color: isTodayEv ? Kirigami.Theme.highlightColor : "#24ffffff"
                                ColumnLayout {
                                    anchors.centerIn: parent
                                    spacing: 0
                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: isTodayEv ? "BUGÜN" : (modelData.date.slice(8, 10) + "." + modelData.date.slice(5, 7))
                                        font.pixelSize: 9
                                        font.weight: Font.Bold
                                        color: isTodayEv ? "#111318" : Kirigami.Theme.highlightColor
                                    }
                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: modelData.time
                                        font.pixelSize: 8
                                        color: isTodayEv ? "#111318" : "#cbd5e1"
                                    }
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: cleanTitle
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                font.strikeout: isDone
                                opacity: isDone ? 0.52 : 1.0
                                color: "#f8fafc"
                                wrapMode: Text.WordWrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }

                            Rectangle {
                                width: 20
                                height: 20
                                radius: 6
                                color: isDone ? "#4ade80" : (evMa.containsMouse ? "#28ffffff" : "#14ffffff")
                                border.width: 1.5
                                border.color: isDone ? "#4ade80" : (evMa.containsMouse ? Kirigami.Theme.highlightColor : "#55ffffff")
                                Text {
                                    anchors.centerIn: parent
                                    visible: isDone
                                    text: "✓"
                                    font.pixelSize: 12
                                    font.weight: Font.Bold
                                    color: "#0b1410"
                                }
                            }
                        }
                    }
                }

                Text {
                    visible: root.upcoming().length === 0
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 4
                    Layout.bottomMargin: 4
                    text: root.rangeMode === "today"
                        ? "Bugün için etkinlik veya görev yok"
                        : "Bu hafta için etkinlik veya görev yok"
                    font.pixelSize: 10
                    color: "#94a3b8"
                }
            }
        }
    }
}
