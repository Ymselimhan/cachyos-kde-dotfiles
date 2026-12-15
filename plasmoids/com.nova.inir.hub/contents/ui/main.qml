import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.taskmanager as TaskManager

PlasmoidItem {
    id: root
    preferredRepresentation: compactRepresentation

    TaskManager.VirtualDesktopInfo {
        id: virtualDesktopInfo
    }

    TaskManager.TasksModel {
        id: tasksModel
        sortMode: TaskManager.TasksModel.SortVirtualDesktop
        groupMode: TaskManager.TasksModel.GroupDisabled
        filterByVirtualDesktop: false
        filterByScreen: false
        filterByActivity: true
    }

    function moveWindowToDesktop(rowIndex, targetDesktopNum) {
        var ids = virtualDesktopInfo.desktopIds
        if (!ids || targetDesktopNum < 1 || targetDesktopNum > ids.length) return
        var modelIdx = tasksModel.index(rowIndex, 0)
        tasksModel.requestVirtualDesktops(modelIdx, [ids[targetDesktopNum - 1]])
    }

    function desktopNumForWindow(vds) {
        if (!vds || vds.length === 0) return 0
        var ids = virtualDesktopInfo.desktopIds
        for (var i = 0; i < ids.length; i++) {
            if (vds.indexOf(ids[i]) >= 0) return i + 1
        }
        return 0
    }

    readonly property int desktopCount: Math.max(1, virtualDesktopInfo.desktopIds.length || 4)
    readonly property var romanNums: ["I", "II", "III", "IV", "V", "VI", "VII", "VIII"]

    readonly property int currentDesktopNum: {
        var idx = virtualDesktopInfo.desktopIds.indexOf(virtualDesktopInfo.currentDesktop)
        return idx >= 0 ? (idx + 1) : (root.sys.desktop || 1)
    }

    property var media: ({ playing: false, title: "", artist: "", artUrl: "", position: 0, length: 0 })
    property var lyrics: ({ activeLine: "" })
    property var weather: ({ temp: "--", desc: "", icon: "☁", humidity: 0, wind: 0, city: "Istanbul", hourly: [], daily: [] })
    property var sys: ({ cpu: 0, gpu: 0, ram: 0, ramUsedGb: 0, ramTotalGb: 0, bat: 100, temp: 0, desktop: 1, powerProfile: "Performance", wallPaused: false, gameMode: false, topProcs: [] })
    property var eco: ({ watchConnected: false, watchRssi: 0, watchBat: -1, phoneConnected: false, phoneBat: -1, phoneCharging: false, phoneId: "", phoneName: "S21 FE", tabletConnected: false, tabletBat: -1, tabletCharging: false, tabletId: "", tabletName: "Galaxy Tab", piTemp: "--", piOnline: false, syncing: false, clipboard: [] })
    property var calendarEvents: []
    property var batteries: []
    property string scratchpadText: ""
    property var vizBars: [0.1, 0.2, 0.35, 0.25, 0.4, 0.3, 0.2, 0.45, 0.3, 0.2, 0.35, 0.25, 0.15, 0.3, 0.2, 0.1]
    property int calMonthOffset: 0
    property string calSelectedDate: ""
    property bool calAddOpen: false
    property var now: new Date()
    property int activeTab: 0 // 0: Takvim, 1: Sistem Kaynakları, 2: Sayaç, 3: Hızlı Kontrol, 4: Ekosistem & Pano, 5: Sanal Masaüstleri, 6: Pil & Güç
    property bool mediaFocused: false
    property bool weatherFocused: false
    property string _pendingFocusMode: ""
    property int _pendingTab: -1

    Timer {
        id: barHoverDelayTimer
        interval: 140
        repeat: false
        onTriggered: {
            if (root._pendingFocusMode === "media") {
                root.mediaFocused = true
                root.weatherFocused = false
            } else if (root._pendingFocusMode === "weather") {
                root.weatherFocused = true
                root.mediaFocused = false
            } else if (root._pendingFocusMode === "normal" && root._pendingTab >= 0) {
                root.showNormalTab(root._pendingTab)
            }
        }
    }

    function scheduleFocusMode(mode, tabIdx) {
        root._pendingFocusMode = mode
        root._pendingTab = (tabIdx === undefined) ? -1 : tabIdx
        barHoverDelayTimer.restart()
    }

    function cancelScheduledFocus() {
        barHoverDelayTimer.stop()
    }

    onActiveTabChanged: {
        root.mediaFocused = false
        root.weatherFocused = false
    }
    readonly property var tabOrder: [1, 6, 5, 0, 2, 3, 4] // Üst bar sırası: Kaynaklar -> Pil -> Masaüstleri -> Takvim -> Sayaç -> Hızlı Kontrol -> Cihazlar
    function showNormalTab(tabIdx) {
        barHoverDelayTimer.stop()
        root._pendingFocusMode = ""
        root.mediaFocused = false
        root.weatherFocused = false
        root.activeTab = tabIdx
    }
    function stepTab(delta) {
        var pos = root.tabOrder.indexOf(root.activeTab)
        if (pos < 0) pos = 0
        var n = root.tabOrder.length
        root.showNormalTab(root.tabOrder[(pos + delta + n) % n])
    }
    property int wsFilterDesktop: 0 // 0: Tümü, 1..4: Masaüstü filtresi
    property bool _hoveringCompact: false
    property bool _hoveringPopup: false

    // Samsung Now Bar: Canlı Zamanlayıcı / Pomodoro durumu
    property int timerSeconds: 0
    property int timerTotal: 0
    property bool timerRunning: false

    function startTimerMinutes(mins) {
        root.timerTotal = mins * 60
        root.timerSeconds = mins * 60
        root.timerRunning = true
    }

    function formatTimer(sec) {
        var m = Math.floor(sec / 60)
        var s = sec % 60
        return String(m).padStart(2, "0") + ":" + String(s).padStart(2, "0")
    }

    Timer {
        interval: 1000
        running: root.timerRunning
        repeat: true
        onTriggered: {
            if (root.timerSeconds > 0) {
                root.timerSeconds -= 1
            }
            if (root.timerSeconds <= 0) {
                root.timerRunning = false
                var xhr = new XMLHttpRequest()
                xhr.open("POST", "http://127.0.0.1:8799/api/timer/done")
                xhr.send()
            }
        }
    }

    onExpandedChanged: {
        if (!expanded) root._hoveringPopup = false
    }

    Timer {
        id: hoverOpenTimer
        interval: 140
        onTriggered: {
            if (root._hoveringCompact && !root.expanded)
                root.expanded = true
        }
    }

    Timer {
        id: hoverCloseTimer
        interval: 400
        onTriggered: {
            if (!root._hoveringCompact && !root._hoveringPopup && root.expanded)
                root.expanded = false
        }
    }

    readonly property var daysTrShort: ["Paz", "Pzt", "Sal", "Çar", "Per", "Cum", "Cmt"]
    readonly property var daysTrFull: ["Pazar", "Pazartesi", "Salı", "Çarşamba", "Perşembe", "Cuma", "Cumartesi"]
    readonly property var monthsTr: [
        "Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran",
        "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık"
    ]

    function calDisplayDate() {
        var d = root.now
        return new Date(d.getFullYear(), d.getMonth() + root.calMonthOffset, 1)
    }

    function todayDateKey() {
        var d = root.now
        return d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0")
    }

    function buildCalendarDays(d) {
        var disp = new Date(d.getFullYear(), d.getMonth() + root.calMonthOffset, 1)
        var year = disp.getFullYear()
        var month = disp.getMonth()
        var startOffset = (disp.getDay() + 6) % 7 // Pazartesi = 0
        var daysInMonth = new Date(year, month + 1, 0).getDate()
        var daysInPrev = new Date(year, month, 0).getDate()
        var todayKey = root.todayDateKey()
        var cells = []
        for (var i = 0; i < 42; i++) {
            var num = i - startOffset + 1
            var inMonth = (num >= 1 && num <= daysInMonth)
            var displayNum = num
            if (num < 1) displayNum = daysInPrev + num
            else if (num > daysInMonth) displayNum = num - daysInMonth
            var dateKey = inMonth ? (year + "-" + String(month + 1).padStart(2, "0") + "-" + String(displayNum).padStart(2, "0")) : ""
            cells.push({
                num: displayNum,
                inMonth: inMonth,
                isToday: inMonth && (dateKey === todayKey),
                dateKey: dateKey
            })
        }
        return cells
    }

    function eventsForDate(dateKey) {
        if (!dateKey || !root.calendarEvents) return []
        var list = []
        for (var i = 0; i < root.calendarEvents.length; i++) {
            if (root.calendarEvents[i].date === dateKey) list.push(root.calendarEvents[i])
        }
        return list
    }

    function hasEventOn(dateKey) {
        if (!dateKey || !root.calendarEvents) return false
        for (var i = 0; i < root.calendarEvents.length; i++) {
            if (root.calendarEvents[i].date === dateKey) return true
        }
        return false
    }

    function visibleCalendarEvents() {
        if (!root.calendarEvents || root.calendarEvents.length === 0) return []
        var sel = root.calSelectedDate
        if (sel) {
            var dayList = []
            for (var i = 0; i < root.calendarEvents.length; i++) {
                if (root.calendarEvents[i].date === sel) dayList.push(root.calendarEvents[i])
            }
            if (dayList.length > 0) return dayList.slice(0, 3)
        }
        var todayKey = root.todayDateKey()
        var list = []
        for (var j = 0; j < root.calendarEvents.length; j++) {
            var ev = root.calendarEvents[j]
            if (ev.date >= todayKey) list.push(ev)
        }
        return list.slice(0, 3)
    }

    function saveScratchpad(txt) {
        root.scratchpadText = txt
        var xhr = new XMLHttpRequest()
        xhr.open("POST", "http://127.0.0.1:8799/api/scratchpad")
        xhr.setRequestHeader("Content-Type", "application/json")
        xhr.send(JSON.stringify({ text: txt }))
    }

    Timer {
        interval: 65
        running: root.expanded && root.mediaFocused
        repeat: true
        onTriggered: {
            var xhr = new XMLHttpRequest()
            xhr.open("GET", "http://127.0.0.1:8799/api/bars")
            xhr.onreadystatechange = function() {
                if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                    try {
                        var b = JSON.parse(xhr.responseText)
                        if (b.bars && b.bars.length > 0) {
                            var src = b.bars
                            var out = []
                            var step = Math.max(1, Math.floor(src.length / 16))
                            for (var k = 0; k < 16; k++) {
                                var mx = 0.0
                                for (var j = 0; j < step; j++) {
                                    var idx = Math.min(src.length - 1, k * step + j)
                                    if (src[idx] > mx) mx = src[idx]
                                }
                                out.push(Math.min(1.0, Math.pow(mx, 0.65) * 1.25))
                            }
                            root.vizBars = out
                        }
                    } catch (e) {}
                }
            }
            xhr.send()
        }
    }

    function refreshCalendarNow() {
        var xhr = new XMLHttpRequest()
        xhr.open("POST", "http://127.0.0.1:8799/api/calendar/refresh")
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                try {
                    var res = JSON.parse(xhr.responseText)
                    if (res.calendar) root.calendarEvents = res.calendar
                } catch (e) {}
            }
        }
        xhr.send()
    }

    function addCalendarQuickEvent(timeStr, titleStr) {
        var cleanTitle = (titleStr || "").trim()
        if (!cleanTitle) return
        var targetDate = root.calSelectedDate || root.todayDateKey()
        var xhr = new XMLHttpRequest()
        xhr.open("POST", "http://127.0.0.1:8799/api/calendar/add")
        xhr.setRequestHeader("Content-Type", "application/json")
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                try {
                    var res = JSON.parse(xhr.responseText)
                    if (res.calendar) root.calendarEvents = res.calendar
                    root.calAddOpen = false
                } catch (e) {}
            }
        }
        xhr.send(JSON.stringify({ date: targetDate, time: (timeStr || "").trim(), title: cleanTitle }))
    }

    function toggleCalendarDone(ev) {
        if (!ev) return
        var href = ev.href || ""
        var uid = ev.uid || ""
        var next = []
        for (var i = 0; i < root.calendarEvents.length; i++) {
            var item = Object.assign({}, root.calendarEvents[i])
            if ((href && item.href === href) || (uid && item.uid === uid)) {
                item.done = !item.done
                var t = item.title || ""
                if (item.done && t.indexOf("✅ ") !== 0) item.title = "✅ " + t
                else if (!item.done && t.indexOf("✅ ") === 0) item.title = t.slice(2)
            }
            next.push(item)
        }
        root.calendarEvents = next
        var xhr = new XMLHttpRequest()
        xhr.open("POST", "http://127.0.0.1:8799/api/calendar/toggle")
        xhr.setRequestHeader("Content-Type", "application/json")
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                try {
                    var res = JSON.parse(xhr.responseText)
                    if (res.calendar) root.calendarEvents = res.calendar
                } catch (e) {}
            }
        }
        xhr.send(JSON.stringify({ href: href, uid: uid }))
    }

    function dayOfYear(d) {
        var start = new Date(d.getFullYear(), 0, 0)
        return Math.floor((d - start) / 86400000)
    }

    function fetchState() {
        var xhr = new XMLHttpRequest()
        xhr.open("GET", "http://127.0.0.1:8799/api/state")
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                try {
                    var d = JSON.parse(xhr.responseText)
                    if (d.media) root.media = d.media
                    if (d.lyrics) root.lyrics = d.lyrics
                    if (d.weather) root.weather = d.weather
                    if (d.sys) root.sys = d.sys
                    if (d.eco) root.eco = d.eco
                    if (d.calendar) root.calendarEvents = d.calendar
                    if (d.batteries) root.batteries = d.batteries
                    if (d.scratchpad !== undefined && root.scratchpadText === "") root.scratchpadText = d.scratchpad
                } catch (e) {}
            }
        }
        xhr.send()
    }

    function sendMedia(action) {
        var xhr = new XMLHttpRequest()
        xhr.open("POST", "http://127.0.0.1:8799/api/media/" + action)
        xhr.send()
    }

    function switchDesktop(num) {
        var xhr = new XMLHttpRequest()
        xhr.open("POST", "http://127.0.0.1:8799/api/desktop/" + num)
        xhr.send()
    }

    function sendPost(path) {
        var xhr = new XMLHttpRequest()
        xhr.open("POST", "http://127.0.0.1:8799" + path)
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) root.fetchState()
        }
        xhr.send()
    }

    function formatTimeSec(sec) {
        var s = Math.max(0, Math.floor(sec || 0))
        var m = Math.floor(s / 60)
        var r = s % 60
        return String(m).padStart(2, "0") + ":" + String(r).padStart(2, "0")
    }

    Timer {
        interval: 2500
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            root.now = new Date()
            root.fetchState()
        }
    }

    compactRepresentation: Item {
        id: compactRoot
        property real _wheelAccum: 0
        readonly property bool isHot: root._hoveringCompact || root.expanded
        // Dikey (dar) ekranda GPU göstergelerini gizle, yer açılsın
        readonly property bool wideScreen: Screen.width >= 1600
        readonly property color fgColor: Kirigami.Theme.textColor
        readonly property color accentColor: Kirigami.Theme.highlightColor
        readonly property color chipBg: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.08)
        readonly property color chipBorder: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.14)
        readonly property color accentChipBg: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.18)
        readonly property color accentChipBorder: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.35)

        function metricColor(val) {
            if (val >= 85) return "#FF6B6B"
            if (val >= 70) return "#FFB74D"
            return Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.90)
        }

        function tempColor(val) {
            if (val >= 75) return "#FF6B6B"
            if (val >= 60) return "#FFB74D"
            return Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.90)
        }

        function batDotColor(val) {
            if (val <= 20) return "#FF6B6B"
            if (val <= 40) return "#FFB74D"
            return "#66BB6A"
        }

        Layout.minimumWidth: pillRow.implicitWidth + 20
        Layout.preferredWidth: pillRow.implicitWidth + 20
        Layout.fillHeight: true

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

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: function(event) {
                var dy = event.angleDelta.y
                if (dy === 0) return
                compactRoot._wheelAccum += dy
                if (compactRoot._wheelAccum <= -120) {
                    if (!root.expanded) root.expanded = true
                    root.stepTab(1)
                    compactRoot._wheelAccum = 0
                } else if (compactRoot._wheelAccum >= 120) {
                    if (!root.expanded) root.expanded = true
                    root.stepTab(-1)
                    compactRoot._wheelAccum = 0
                }
            }
        }

        RowLayout {
            id: pillRow
            anchors.centerIn: parent
            spacing: 8

            // Sol: Sistem Kaynakları hapı (CPU · RAM · GPU — yaylanan hover/press)
            Rectangle {
                id: sysChip
                implicitHeight: 24
                implicitWidth: resRow.implicitWidth + 16
                Layout.preferredHeight: 24
                Layout.preferredWidth: resRow.implicitWidth + 16
                radius: 12
                color: chipBg
                border.color: sysHover.hovered ? accentColor : chipBorder
                border.width: 1
                scale: sysMouse.pressed ? 0.94 : (sysHover.hovered ? 1.03 : 1.0)
                Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutBack; easing.overshoot: 1.1 } }
                Behavior on border.color { ColorAnimation { duration: 150 } }

                RowLayout {
                    id: resRow
                    anchors.centerIn: parent
                    spacing: 8

                    RowLayout {
                        spacing: 3
                        Text {
                            text: "CPU"
                            font.pixelSize: 9
                            font.weight: Font.Bold
                            color: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.55)
                        }
                        Text {
                            text: root.sys.cpu + "%"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: metricColor(root.sys.cpu)
                        }
                    }

                    Rectangle {
                        width: 1
                        height: 10
                        color: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.18)
                    }

                    RowLayout {
                        spacing: 3
                        Text {
                            text: "RAM"
                            font.pixelSize: 9
                            font.weight: Font.Bold
                            color: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.55)
                        }
                        Text {
                            text: root.sys.ram + "%"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: metricColor(root.sys.ram)
                        }
                    }

                    Rectangle {
                        visible: compactRoot.wideScreen
                        width: 1
                        height: 10
                        color: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.18)
                    }

                    RowLayout {
                        visible: compactRoot.wideScreen
                        spacing: 3
                        Text {
                            text: "iGPU"
                            font.pixelSize: 9
                            font.weight: Font.Bold
                            color: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.55)
                        }
                        Text {
                            text: (root.sys.igpu || 0) + "%"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: metricColor(root.sys.igpu || 0)
                        }
                    }

                    Rectangle {
                        visible: compactRoot.wideScreen
                        width: 1
                        height: 10
                        color: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.18)
                    }

                    RowLayout {
                        visible: compactRoot.wideScreen
                        spacing: 3
                        Text {
                            text: "nGPU"
                            font.pixelSize: 9
                            font.weight: Font.Bold
                            color: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.55)
                        }
                        Text {
                            readonly property int nv: root.sys.ngpu === undefined ? -1 : root.sys.ngpu
                            text: nv < 0 ? "off" : nv + "%"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: nv < 0 ? Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.40) : metricColor(nv)
                        }
                    }

                    Rectangle {
                        width: 1
                        height: 10
                        color: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.18)
                    }

                    RowLayout {
                        spacing: 3
                        Text {
                            text: "TEMP"
                            font.pixelSize: 9
                            font.weight: Font.Bold
                            color: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.55)
                        }
                        Text {
                            readonly property int tc: root.sys.avgTemp || root.sys.temp || 0
                            text: tc + "°C"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: tempColor(tc)
                        }
                    }
                }

                HoverHandler {
                    id: sysHover
                    onHoveredChanged: hovered ? root.scheduleFocusMode("normal", 1) : root.cancelScheduledFocus()
                }

                MouseArea {
                    id: sysMouse
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.showNormalTab(1)
                        root.expanded = !root.expanded
                    }
                }
            }

            // 🔥 Canlı Sıcaklık Uyarısı Now Bar Kapsülü (>= 80°C)
            Rectangle {
                visible: (root.sys.temp || 0) >= 80
                implicitHeight: 24
                implicitWidth: tempWarnRow.implicitWidth + 14
                Layout.preferredHeight: 24
                Layout.preferredWidth: tempWarnRow.implicitWidth + 14
                radius: 12
                color: "#44FF5252"
                border.color: "#AAFF5252"
                border.width: 1

                SequentialAnimation on opacity {
                    running: (root.sys.temp || 0) >= 80
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.65; duration: 700; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1.0; duration: 700; easing.type: Easing.InOutSine }
                }

                RowLayout {
                    id: tempWarnRow
                    anchors.centerIn: parent
                    spacing: 3
                    Text { text: "🔥"; font.pixelSize: 10 }
                    Text {
                        text: (root.sys.temp || 0) + "°C"
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: "#FF8A80"
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.activeTab = 1
                        root.expanded = true
                    }
                }
            }

            // Pil / Şarj Now Bar hapı (şarj ışık akışı shimmer + yaylanan hover/press)
            Rectangle {
                id: batPill
                property bool isCharging: (root.sys.batStatus || "").toLowerCase().indexOf("charg") !== -1 && (root.sys.batStatus || "").toLowerCase().indexOf("discharg") === -1
                implicitHeight: 24
                implicitWidth: batRow.implicitWidth + 14
                Layout.preferredHeight: 24
                Layout.preferredWidth: batRow.implicitWidth + 14
                radius: 12
                clip: true
                color: isCharging ? "#2866BB6A" : chipBg
                border.color: batHover.hovered ? accentColor : (isCharging ? "#6666BB6A" : chipBorder)
                border.width: 1
                scale: batMouse.pressed ? 0.93 : (batHover.hovered ? 1.04 : 1.0)
                Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutBack; easing.overshoot: 1.1 } }
                Behavior on border.color { ColorAnimation { duration: 150 } }

                // Şarj olurken tam oval (radius: 10) yumuşak yeşil ışık akışı (kare köşe taşması sıfır)
                Rectangle {
                    id: batShimmer
                    visible: batPill.isCharging
                    anchors.verticalCenter: parent.verticalCenter
                    width: 22
                    height: parent.height - 4
                    radius: height / 2
                    opacity: 0.0
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "transparent" }
                        GradientStop { position: 0.5; color: "#a7f3d0" }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                    SequentialAnimation {
                        running: batPill.isCharging
                        loops: Animation.Infinite
                        ParallelAnimation {
                            NumberAnimation {
                                target: batShimmer
                                property: "x"
                                from: 2
                                to: Math.max(2, batPill.width - batShimmer.width - 2)
                                duration: 1200
                                easing.type: Easing.InOutQuad
                            }
                            SequentialAnimation {
                                NumberAnimation { target: batShimmer; property: "opacity"; from: 0.0; to: 0.36; duration: 420; easing.type: Easing.OutQuad }
                                PauseAnimation { duration: 360 }
                                NumberAnimation { target: batShimmer; property: "opacity"; from: 0.36; to: 0.0; duration: 420; easing.type: Easing.InQuad }
                            }
                        }
                        PauseAnimation { duration: 2400 }
                    }
                }

                RowLayout {
                    id: batRow
                    anchors.centerIn: parent
                    spacing: 4
                    Rectangle {
                        Layout.preferredWidth: 6
                        Layout.preferredHeight: 6
                        implicitWidth: 6
                        implicitHeight: 6
                        radius: 3
                        color: batDotColor(root.sys.bat)
                        SequentialAnimation on opacity {
                            running: !batPill.isCharging && root.sys.bat <= 20
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.3; duration: 900; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 1.0; duration: 900; easing.type: Easing.InOutSine }
                        }
                    }
                    Text {
                        text: (batPill.isCharging ? "⚡" : "") + root.sys.bat + "%"
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        color: fgColor
                    }
                }

                HoverHandler {
                    id: batHover
                    onHoveredChanged: if (hovered) root.showNormalTab(6)
                }

                MouseArea {
                    id: batMouse
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.showNormalTab(6)
                        root.expanded = !root.expanded
                    }
                }
            }

            // Samsung Now Bar: Canlı Medya Kapsülü (albüm kapağı + hareketli ekolayzer + hover'da kontroller)
            Rectangle {
                id: mediaNowBar
                visible: (root.media.title || "").length > 0
                opacity: root.media.playing || mediaHovered ? 1.0 : 0.82
                property bool mediaHovered: false
                readonly property bool _rawHovered: mediaHoverHandler.hovered || prevMouse.containsMouse || playPauseMouse.containsMouse || nextMouse.containsMouse
                on_RawHoveredChanged: {
                    if (_rawHovered) {
                        mediaHoverCloseTimer.stop()
                        mediaHovered = true
                        root.scheduleFocusMode("media", -1)
                    } else {
                        root.cancelScheduledFocus()
                        mediaHoverCloseTimer.restart()
                    }
                }
                implicitHeight: 26
                implicitWidth: Layout.preferredWidth
                Layout.preferredHeight: 26
                Layout.preferredWidth: mediaNowRow.implicitWidth + 16
                Layout.minimumWidth: Layout.preferredWidth
                Layout.maximumWidth: Layout.preferredWidth
                radius: 13
                clip: true
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.30) }
                    GradientStop { position: 1.0; color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.14) }
                }
                border.color: mediaHovered ? accentColor : accentChipBorder
                border.width: 1
                scale: mediaHovered ? 1.03 : 1.0

                Behavior on Layout.preferredWidth { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on border.color { ColorAnimation { duration: 150 } }
                Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutBack; easing.overshoot: 1.0 } }

                // Çalarken hafif sabit parıltı katmanı (144 FPS repaint engellendi)
                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: accentColor
                    visible: root.media.playing
                    opacity: 0.10
                }

                Timer {
                    id: mediaHoverCloseTimer
                    interval: 280
                    onTriggered: {
                        if (!mediaNowBar._rawHovered)
                            mediaNowBar.mediaHovered = false
                    }
                }

                HoverHandler { id: mediaHoverHandler }

                RowLayout {
                    id: mediaNowRow
                    anchors.centerIn: parent
                    spacing: 6

                    // Mini yuvarlak albüm kapağı
                    Rectangle {
                        Layout.preferredWidth: 18
                        Layout.preferredHeight: 18
                        implicitWidth: 18
                        implicitHeight: 18
                        radius: 9
                        color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.45)
                        clip: true

                        Image {
                            anchors.fill: parent
                            source: root.media.artUrl || ""
                            fillMode: Image.PreserveAspectCrop
                            visible: (root.media.artUrl || "").length > 0
                        }
                        Text {
                            anchors.centerIn: parent
                            text: "♫"
                            font.pixelSize: 10
                            color: fgColor
                            visible: !(root.media.artUrl || "").length
                        }
                    }

                    // 3 çubuklu canlı Samsung Now Bar ekolayzeri (hafif 5 FPS timer, 144 FPS repaint yok)
                    Item {
                        id: miniEqItem
                        Layout.alignment: Qt.AlignVCenter
                        Layout.preferredWidth: 12
                        Layout.preferredHeight: 14
                        implicitWidth: 12
                        implicitHeight: 14

                        property int eqStep: 0
                        Timer {
                            interval: 220
                            running: root.media.playing
                            repeat: true
                            onTriggered: miniEqItem.eqStep = (miniEqItem.eqStep + 1) % 6
                        }

                        Row {
                            anchors.centerIn: parent
                            spacing: 2
                            Repeater {
                                model: [
                                    [4, 11, 7, 12, 5, 9],
                                    [10, 6, 14, 8, 13, 6],
                                    [5, 9, 4, 10, 7, 3]
                                ]
                                delegate: Rectangle {
                                    width: 2.2
                                    height: root.media.playing ? modelData[miniEqItem.eqStep] : 4
                                    radius: 1.1
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: accentColor
                                }
                            }
                        }
                    }

                    Text {
                        text: root.media.title.length > 18 ? root.media.title.slice(0, 18) + "…" : root.media.title
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        color: fgColor

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.sendMedia("playpause")
                        }
                    }

                    // Hover'da açılan mini Now Bar kontrolleri
                    RowLayout {
                        visible: mediaNowBar.mediaHovered
                        Layout.leftMargin: 2
                        spacing: 3

                        Rectangle {
                            id: prevBtn
                            Layout.preferredWidth: 18
                            Layout.preferredHeight: 18
                            implicitWidth: 18
                            implicitHeight: 18
                            radius: 9
                            color: prevMouse.containsMouse ? Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.18) : Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.08)
                            Behavior on color { ColorAnimation { duration: 120 } }

                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: 11
                                height: 11
                                source: "media-skip-backward"
                                color: fgColor
                                isMask: true
                            }
                            MouseArea {
                                id: prevMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.sendMedia("prev")
                            }
                        }

                        Rectangle {
                            id: playPauseBtn
                            Layout.preferredWidth: 22
                            Layout.preferredHeight: 18
                            implicitWidth: 22
                            implicitHeight: 18
                            radius: 9
                            color: playPauseMouse.containsMouse ? Qt.lighter(accentColor, 1.12) : accentColor
                            Behavior on color { ColorAnimation { duration: 120 } }

                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: 11
                                height: 11
                                source: root.media.playing ? "media-playback-pause" : "media-playback-start"
                                color: "#111318"
                                isMask: true
                            }
                            MouseArea {
                                id: playPauseMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.sendMedia("playpause")
                            }
                        }

                        Rectangle {
                            id: nextBtn
                            Layout.preferredWidth: 18
                            Layout.preferredHeight: 18
                            implicitWidth: 18
                            implicitHeight: 18
                            radius: 9
                            color: nextMouse.containsMouse ? Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.18) : Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.08)
                            Behavior on color { ColorAnimation { duration: 120 } }

                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: 11
                                height: 11
                                source: "media-skip-forward"
                                color: fgColor
                                isMask: true
                            }
                            MouseArea {
                                id: nextMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.sendMedia("next")
                            }
                        }
                    }
                }
            }

            // Samsung Now Bar: Canlı Zamanlayıcı / Pomodoro Kapsülü
            Rectangle {
                visible: root.timerRunning || root.timerSeconds > 0
                implicitHeight: 26
                implicitWidth: timerNowRow.implicitWidth + 16
                Layout.preferredHeight: 26
                Layout.preferredWidth: timerNowRow.implicitWidth + 16
                radius: 13
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: root.timerSeconds <= 10 && root.timerRunning ? "#66FF5252" : Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.28) }
                    GradientStop { position: 1.0; color: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.10) }
                }
                border.color: root.timerRunning ? accentColor : chipBorder
                border.width: 1

                RowLayout {
                    id: timerNowRow
                    anchors.centerIn: parent
                    spacing: 5

                    Rectangle {
                        Layout.preferredWidth: 7
                        Layout.preferredHeight: 7
                        implicitWidth: 7
                        implicitHeight: 7
                        radius: 3.5
                        color: root.timerRunning ? accentColor : "#FFB74D"
                        SequentialAnimation on opacity {
                            running: root.timerRunning
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.25; duration: 650; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 1.0; duration: 650; easing.type: Easing.InOutSine }
                        }
                    }

                    Text {
                        text: root.formatTimer(root.timerSeconds)
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: fgColor
                    }
                }

                HoverHandler {
                    onHoveredChanged: if (hovered) root.showNormalTab(2)
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: function(mouse) {
                        if (mouse.button === Qt.RightButton) {
                            root.timerRunning = false
                            root.timerSeconds = 0
                            root.timerTotal = 0
                        } else if (root.timerSeconds > 0) {
                            root.timerRunning = !root.timerRunning
                        }
                    }
                }
            }

            // Tam Orta: Romen Rakamlı Masaüstü Kapsülü (I · II · III · IV) — tekerlekle masaüstü geçişi
            Rectangle {
                id: wsCapsule
                property real _wsWheel: 0
                implicitHeight: 24
                implicitWidth: wsRow.implicitWidth + 10
                Layout.preferredHeight: 24
                Layout.preferredWidth: wsRow.implicitWidth + 10
                radius: 12
                color: chipBg
                border.color: isHot ? accentChipBorder : chipBorder
                border.width: 1
                Behavior on Layout.preferredWidth { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                Behavior on border.color { ColorAnimation { duration: 180 } }

                HoverHandler {
                    onHoveredChanged: if (hovered) root.showNormalTab(5)
                }

                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: function(event) {
                        var dy = event.angleDelta.y
                        if (dy === 0) return
                        event.accepted = true
                        wsCapsule._wsWheel += dy
                        var cur = root.currentDesktopNum
                        var cnt = root.desktopCount
                        if (wsCapsule._wsWheel <= -120) {
                            root.switchDesktop((cur % cnt) + 1)
                            wsCapsule._wsWheel = 0
                        } else if (wsCapsule._wsWheel >= 120) {
                            root.switchDesktop(((cur - 2 + cnt) % cnt) + 1)
                            wsCapsule._wsWheel = 0
                        }
                    }
                }

                Item {
                    id: wsRow
                    anchors.centerIn: parent
                    readonly property int slotW: 24
                    readonly property int slotGap: 2
                    implicitWidth: root.desktopCount * slotW + Math.max(0, root.desktopCount - 1) * slotGap
                    implicitHeight: 18
                    width: implicitWidth
                    height: implicitHeight

                    // Kayan sıvı kapsül göstergesi (I -> II -> III -> IV ...)
                    Rectangle {
                        id: wsActivePill
                        y: 0
                        width: wsRow.slotW
                        height: 18
                        radius: 9
                        color: accentColor
                        x: Math.max(0, Math.min(root.desktopCount - 1, root.currentDesktopNum - 1)) * (wsRow.slotW + wsRow.slotGap)

                        Behavior on x {
                            NumberAnimation {
                                duration: 280
                                easing.type: Easing.OutBack
                                easing.overshoot: 1.1
                            }
                        }

                        transformOrigin: Item.Center
                        SequentialAnimation {
                            id: pillPulse
                            NumberAnimation { target: wsActivePill; property: "scale"; to: 1.14; duration: 110; easing.type: Easing.OutQuad }
                            NumberAnimation { target: wsActivePill; property: "scale"; to: 1.0; duration: 180; easing.type: Easing.OutBack }
                        }

                        Connections {
                            target: root
                            function onCurrentDesktopNumChanged() {
                                pillPulse.restart()
                            }
                        }
                    }

                    Row {
                        anchors.fill: parent
                        spacing: wsRow.slotGap

                        Repeater {
                            model: root.desktopCount
                            delegate: Rectangle {
                                id: wsPill
                                property bool isActive: root.currentDesktopNum === (index + 1)
                                property bool isHovered: wsMouse.containsMouse
                                width: wsRow.slotW
                                height: 18
                                radius: 9
                                color: (!isActive && isHovered) ? Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.14) : "transparent"
                                Behavior on color { ColorAnimation { duration: 140 } }

                                Text {
                                    anchors.centerIn: parent
                                    text: index < root.romanNums.length ? root.romanNums[index] : String(index + 1)
                                    font.pixelSize: 10
                                    font.weight: isActive ? Font.Bold : Font.Medium
                                    color: isActive ? "#111318" : Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.78)
                                    scale: isActive ? 1.08 : 1.0
                                    Behavior on color { ColorAnimation { duration: 180 } }
                                    Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
                                }

                                MouseArea {
                                    id: wsMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.switchDesktop(index + 1)
                                }
                            }
                        }
                    }
                }
            }

            // Sağ: Saat · Tarih
            Item {
                implicitHeight: 24
                implicitWidth: clockRow.implicitWidth + 4
                Layout.preferredHeight: 24
                Layout.preferredWidth: clockRow.implicitWidth + 4

                RowLayout {
                    id: clockRow
                    anchors.centerIn: parent
                    spacing: 5

                    Row {
                        spacing: 1
                        Text {
                            text: String(root.now.getHours()).padStart(2, "0")
                            font.pixelSize: 12
                            font.weight: Font.Bold
                            color: fgColor
                        }
                        Text {
                            text: ":"
                            font.pixelSize: 12
                            font.weight: Font.Bold
                            color: accentColor
                            SequentialAnimation on opacity {
                                running: clockHover.hovered
                                loops: Animation.Infinite
                                NumberAnimation { to: 0.35; duration: 950; easing.type: Easing.InOutSine }
                                NumberAnimation { to: 1.0; duration: 950; easing.type: Easing.InOutSine }
                            }
                        }
                        Text {
                            text: String(root.now.getMinutes()).padStart(2, "0")
                            font.pixelSize: 12
                            font.weight: Font.Bold
                            color: fgColor
                        }
                    }

                    Text {
                        text: root.daysTrShort[root.now.getDay()] + " " + String(root.now.getDate()).padStart(2, "0") + "/" + String(root.now.getMonth() + 1).padStart(2, "0")
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        color: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.72)
                    }
                }

                HoverHandler {
                    id: clockHover
                    onHoveredChanged: if (hovered) root.showNormalTab(0)
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.showNormalTab(0)
                        root.expanded = !root.expanded
                    }
                }
            }

            // Hava Durumu hapı (mikro-süzülen ikon + yaylanan hover/press)
            Rectangle {
                id: weatherPill
                implicitHeight: 24
                implicitWidth: weatherPillRow.implicitWidth + 16
                Layout.preferredHeight: 24
                Layout.preferredWidth: weatherPillRow.implicitWidth + 16
                radius: 12
                color: root.weatherFocused && root.expanded ? accentColor : accentChipBg
                border.color: (weatherPillHover.hovered || (root.weatherFocused && root.expanded)) ? accentColor : accentChipBorder
                border.width: 1
                scale: weatherPillMouse.pressed ? 0.93 : (weatherPillHover.hovered ? 1.05 : 1.0)
                Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutBack; easing.overshoot: 1.1 } }
                Behavior on border.color { ColorAnimation { duration: 150 } }

                RowLayout {
                    id: weatherPillRow
                    anchors.centerIn: parent
                    spacing: 4
                    Text {
                        id: weatherIcoTxt
                        text: root.weather.icon || "☁"
                        font.pixelSize: 11
                        color: root.weatherFocused && root.expanded ? "#111318" : fgColor
                        scale: weatherPillHover.hovered ? 1.18 : 1.0
                        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
                        SequentialAnimation on y {
                            running: weatherPillHover.hovered
                            loops: Animation.Infinite
                            NumberAnimation { to: -1.2; duration: 1800; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 1.2; duration: 1800; easing.type: Easing.InOutSine }
                        }
                    }
                    Text {
                        text: root.weather.temp + "°"
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        color: root.weatherFocused && root.expanded ? "#111318" : fgColor
                    }
                }

                HoverHandler {
                    id: weatherPillHover
                    onHoveredChanged: hovered ? root.scheduleFocusMode("weather", -1) : root.cancelScheduledFocus()
                }

                MouseArea {
                    id: weatherPillMouse
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.weatherFocused = true
                        root.mediaFocused = false
                        root.expanded = !root.expanded
                    }
                }
            }

            // Hızlı Kontrol & skwd-wall hapı (yaylanan hover/press)
            Rectangle {
                implicitHeight: 24
                implicitWidth: 26
                Layout.preferredHeight: 24
                Layout.preferredWidth: 26
                radius: 12
                color: root.activeTab === 3 && root.expanded ? accentChipBg : chipBg
                border.color: (ctrlPillHover.hovered || (root.activeTab === 3 && root.expanded)) ? accentColor : chipBorder
                border.width: 1
                scale: ctrlPillMouse.pressed ? 0.92 : (ctrlPillHover.hovered ? 1.06 : 1.0)
                Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutBack; easing.overshoot: 1.1 } }
                Behavior on color { ColorAnimation { duration: 150 } }
                Behavior on border.color { ColorAnimation { duration: 150 } }

                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: 14
                    height: 14
                    source: "configure"
                    color: root.activeTab === 3 && root.expanded ? accentColor : fgColor
                    isMask: true
                }

                HoverHandler {
                    id: ctrlPillHover
                    onHoveredChanged: if (hovered) root.showNormalTab(3)
                }

                MouseArea {
                    id: ctrlPillMouse
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.showNormalTab(3)
                        root.expanded = !root.expanded
                    }
                }
            }

            // Cihazlar / Ekosistem hapı (yaylanan hover/press)
            Rectangle {
                property int onlineCount: (root.eco.phoneConnected ? 1 : 0) + (root.eco.tabletConnected ? 1 : 0) + (root.eco.watchConnected ? 1 : 0) + (root.eco.piOnline ? 1 : 0)
                implicitHeight: 24
                implicitWidth: ecoPillRow.implicitWidth + 12
                Layout.preferredHeight: 24
                Layout.preferredWidth: ecoPillRow.implicitWidth + 12
                radius: 12
                color: root.activeTab === 4 && root.expanded ? accentChipBg : chipBg
                border.color: (ecoPillHover.hovered || (root.activeTab === 4 && root.expanded)) ? accentColor : chipBorder
                border.width: 1
                scale: ecoPillMouse.pressed ? 0.92 : (ecoPillHover.hovered ? 1.06 : 1.0)
                Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutBack; easing.overshoot: 1.1 } }
                Behavior on color { ColorAnimation { duration: 150 } }
                Behavior on border.color { ColorAnimation { duration: 150 } }

                RowLayout {
                    id: ecoPillRow
                    anchors.centerIn: parent
                    spacing: 4
                    Kirigami.Icon {
                        Layout.preferredWidth: 13
                        Layout.preferredHeight: 13
                        source: "smartphone"
                        color: root.activeTab === 4 && root.expanded ? accentColor : fgColor
                        isMask: true
                    }
                    Text {
                        text: String(parent.parent.onlineCount)
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        color: fgColor
                    }
                }

                HoverHandler {
                    id: ecoPillHover
                    onHoveredChanged: if (hovered) root.showNormalTab(4)
                }

                MouseArea {
                    id: ecoPillMouse
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.showNormalTab(4)
                        root.expanded = !root.expanded
                    }
                }
            }
        }
    }

    fullRepresentation: Item {
        id: popupRoot
        Layout.minimumWidth: 660
        Layout.minimumHeight: 330
        Layout.preferredWidth: 690
        Layout.preferredHeight: 345
        property real _wheelAccum: 0

        HoverHandler {
            onHoveredChanged: {
                root._hoveringPopup = hovered
                if (hovered) {
                    hoverCloseTimer.stop()
                } else if (root.expanded) {
                    hoverCloseTimer.restart()
                }
            }
        }

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: function(event) {
                var dy = event.angleDelta.y
                if (dy === 0) return
                popupRoot._wheelAccum += dy
                if (popupRoot._wheelAccum <= -120) {
                    root.stepTab(1)
                    popupRoot._wheelAccum = 0
                } else if (popupRoot._wheelAccum >= 120) {
                    root.stepTab(-1)
                    popupRoot._wheelAccum = 0
                }
            }
        }

        Connections {
            target: root
            function onExpandedChanged() {
                if (root.expanded) {
                    popupOpenAnim.restart()
                }
            }
        }

        ParallelAnimation {
            id: popupOpenAnim
            NumberAnimation { target: popupBody; property: "opacity"; from: 0.0; to: 1.0; duration: 240; easing.type: Easing.OutCubic }
            NumberAnimation { target: popupBody; property: "scale"; from: 0.95; to: 1.0; duration: 260; easing.type: Easing.OutBack; easing.overshoot: 0.7 }
            NumberAnimation { target: popupBody; property: "anchors.topMargin"; from: 2; to: 16; duration: 260; easing.type: Easing.OutCubic }
        }

        // Albüm Kapağı Ambient Parıltısı (Medya Merkezi açıkken arka planda yumuşak ışıltı)
        Rectangle {
            anchors.fill: parent
            radius: 16
            clip: true
            z: 0
            opacity: (root.mediaFocused && (root.media.artUrl || "").length > 0) ? 1.0 : 0.0
            visible: opacity > 0.01
            color: "transparent"
            Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

            Image {
                anchors.fill: parent
                source: root.media.artUrl || ""
                fillMode: Image.PreserveAspectCrop
                opacity: 0.18
            }
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Qt.rgba(0.06, 0.08, 0.12, 0.55) }
                    GradientStop { position: 1.0; color: Qt.rgba(0.06, 0.08, 0.12, 0.88) }
                }
            }
        }

        ColumnLayout {
            id: popupBody
            z: 1
            anchors.fill: parent
            anchors.margins: 16
            spacing: 10
            transformOrigin: Item.Top

            // Ana Sahne: Normal Hub | Hava Durumu | Medya Merkezi (üst üste katmanlı, sıfır layout zıplamalı cross-fade + scale!)
            Item {
                id: mainStage
                Layout.fillWidth: true
                Layout.fillHeight: true

                RowLayout {
                    id: normalHubRow
                    anchors.fill: parent
                    spacing: 16
                    readonly property bool isNormal: !root.mediaFocused && !root.weatherFocused
                    opacity: isNormal ? 1.0 : 0.0
                    scale: isNormal ? 1.0 : 0.96
                    visible: opacity > 0.02
                    enabled: isNormal
                    Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                    // SOL SÜTUN: Hava Durumu + Büyük Dikey Saat
                    ColumnLayout {
                        Layout.preferredWidth: 115
                        Layout.fillHeight: true
                        spacing: 14

                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: weatherCol.implicitHeight + (weatherHover.hovered && (root.weather.daily || []).length > 0 ? hourlyBox.implicitHeight + 6 : 0)
                        Behavior on Layout.preferredHeight { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

                        HoverHandler { id: weatherHover }

                        ColumnLayout {
                            id: weatherCol
                            anchors.top: parent.top
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 2
                            RowLayout {
                                Layout.alignment: Qt.AlignHCenter
                                spacing: 6
                                Text {
                                    text: root.weather.icon || "☁"
                                    font.pixelSize: 22
                                    color: Kirigami.Theme.highlightColor
                                }
                                Text {
                                    text: root.weather.temp + "°C"
                                    font.pixelSize: 20
                                    font.weight: Font.Bold
                                    color: Kirigami.Theme.textColor
                                }
                            }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: root.weather.desc || ""
                                font.pixelSize: 10
                                opacity: 0.75
                                color: Kirigami.Theme.textColor
                            }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: (root.weather.city || "Istanbul").split(",")[0]
                                font.pixelSize: 9
                                font.weight: Font.DemiBold
                                color: Kirigami.Theme.highlightColor
                                opacity: 0.85
                            }
                        }

                        // 5 Günlük Hava Takvimi (hover'da açılır)
                        ColumnLayout {
                            id: hourlyBox
                            anchors.top: weatherCol.bottom
                            anchors.topMargin: 6
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 3
                            opacity: weatherHover.hovered && (root.weather.daily || []).length > 0 ? 1.0 : 0.0
                            visible: opacity > 0.01
                            Behavior on opacity { NumberAnimation { duration: 180 } }

                            Repeater {
                                model: (root.weather.daily || []).slice(0, 5)
                                delegate: RowLayout {
                                    Layout.alignment: Qt.AlignHCenter
                                    spacing: 4
                                    Text { text: modelData.day; font.pixelSize: 9; font.weight: Font.DemiBold; opacity: 0.75; color: Kirigami.Theme.textColor; Layout.preferredWidth: 30 }
                                    Text { text: modelData.icon; font.pixelSize: 10; color: Kirigami.Theme.highlightColor }
                                    Text { text: modelData.min + "°/" + modelData.max + "°"; font.pixelSize: 9; font.weight: Font.Bold; color: Kirigami.Theme.textColor }
                                }
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }

                    ColumnLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 0
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: String(root.now.getHours()).padStart(2, "0")
                            font.pixelSize: 34
                            font.weight: Font.Bold
                            color: Kirigami.Theme.textColor
                        }
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: ":"
                            font.pixelSize: 18
                            color: Kirigami.Theme.highlightColor
                        }
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: String(root.now.getMinutes()).padStart(2, "0")
                            font.pixelSize: 34
                            font.weight: Font.Bold
                            color: Kirigami.Theme.textColor
                        }
                    }

                    Item { Layout.fillHeight: true }
                }

                // ORTA SÜTUN: Avatar + Takvim veya Sistem Kaynakları
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 8

                    // Profil başlığı
                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 10

                        Rectangle {
                            width: 40
                            height: 40
                            radius: 20
                            color: Kirigami.Theme.highlightColor
                            Text {
                                anchors.centerIn: parent
                                text: "Y"
                                font.pixelSize: 18
                                font.weight: Font.Bold
                                color: "#111318"
                            }
                        }
                        ColumnLayout {
                            spacing: 1
                            Text {
                                text: "Yms · CachyOS"
                                font.pixelSize: 13
                                font.weight: Font.Bold
                                color: Kirigami.Theme.textColor
                            }
                            Text {
                                text: "CPU " + root.sys.cpu + "% · iGPU " + (root.sys.igpu || 0) + "% · nGPU " + ((root.sys.ngpu === undefined || root.sys.ngpu < 0) ? "off" : root.sys.ngpu + "%") + " · RAM " + root.sys.ram + "%"
                                font.pixelSize: 10
                                color: Kirigami.Theme.highlightColor
                            }
                        }
                    }

                    // Samsung Now Bar Dikey Kart Destesi (Takvim · Kaynaklar · Sayaç)
                    Item {
                        id: nowBarDeck
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true

                        function relPos(idx) {
                            var a = root.tabOrder.indexOf(idx)
                            var b = root.tabOrder.indexOf(root.activeTab)
                            var d = a - b
                            if (d > 3) d -= 7
                            if (d < -3) d += 7
                            return d
                        }

                        // SEKME 6: Pil & Güç (Now Bar kart destesi içinde yağ gibi kayar)
                        Item {
                            id: tabCard6
                            readonly property int pos: nowBarDeck.relPos(6)
                            readonly property bool active: pos === 0
                            width: parent.width
                            height: parent.height
                            y: active ? 0 : (pos > 0 ? 18 : -18)
                            scale: active ? 1.0 : 0.96
                            opacity: active ? 1.0 : 0.0
                            z: active ? 2 : 1
                            enabled: active
                            visible: opacity > 0.01

                            Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                            ColumnLayout {
                                anchors.fill: parent
                                spacing: 6

                                Repeater {
                                    model: (root.batteries || []).slice(0, 3)
                                    delegate: Rectangle {
                                        Layout.fillWidth: true
                                        height: 34
                                        radius: 10
                                        color: "#16ffffff"
                                        border.width: 1
                                        border.color: modelData.charging ? "#664ade80" : "#24ffffff"

                                        ColumnLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 8; anchors.rightMargin: 8
                                            anchors.topMargin: 4; anchors.bottomMargin: 4
                                            spacing: 3

                                            RowLayout {
                                                Layout.fillWidth: true
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: (modelData.kind === "laptop" ? "💻 " : (modelData.kind === "phone" ? "📱 " : (modelData.kind === "watch" ? "⌚ " : "🔋 "))) + modelData.name
                                                    font.pixelSize: 10; font.weight: Font.DemiBold
                                                    color: Kirigami.Theme.textColor
                                                    elide: Text.ElideRight
                                                }
                                                Text {
                                                    text: (modelData.charging ? "⚡" : "") + modelData.pct + "%"
                                                    font.pixelSize: 10; font.weight: Font.Bold
                                                    color: modelData.charging ? "#4ade80" : (modelData.pct <= 20 ? "#f87171" : Kirigami.Theme.highlightColor)
                                                }
                                            }
                                            Rectangle {
                                                Layout.fillWidth: true; height: 4; radius: 2; color: "#24ffffff"
                                                Rectangle {
                                                    width: parent.width * Math.max(0, Math.min(1, (modelData.pct || 0) / 100.0))
                                                    height: parent.height; radius: 2
                                                    color: modelData.charging ? "#4ade80" : (modelData.pct <= 20 ? "#f87171" : Kirigami.Theme.highlightColor)
                                                }
                                            }
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 5
                                    Repeater {
                                        model: [
                                            { id: "Quiet", lbl: "Sessiz" },
                                            { id: "Balanced", lbl: "Dengeli" },
                                            { id: "Performance", lbl: "Perf." }
                                        ]
                                        delegate: Rectangle {
                                            readonly property bool isCur: (root.sys.powerProfile || "").toLowerCase() === modelData.id.toLowerCase()
                                            Layout.fillWidth: true; height: 24; radius: 8
                                            color: isCur ? Kirigami.Theme.highlightColor : "#1cffffff"
                                            border.width: 1; border.color: isCur ? Kirigami.Theme.highlightColor : "#2cffffff"
                                            Text { anchors.centerIn: parent; text: modelData.lbl; font.pixelSize: 9; font.weight: isCur ? Font.Bold : Font.Medium; color: isCur ? "#111318" : Kirigami.Theme.textColor }
                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.sendPost("/api/control/power-set/" + modelData.id) }
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 5
                                    Repeater {
                                        model: ["60", "144"]
                                        delegate: Rectangle {
                                            readonly property bool isCur: Math.abs((root.sys.refreshHz || 0) - parseInt(modelData)) <= 3
                                            Layout.fillWidth: true; height: 22; radius: 8
                                            color: isCur ? Kirigami.Theme.highlightColor : "#1cffffff"
                                            border.width: 1; border.color: isCur ? Kirigami.Theme.highlightColor : "#2cffffff"
                                            Text { anchors.centerIn: parent; text: modelData + " Hz"; font.pixelSize: 9; font.weight: isCur ? Font.Bold : Font.Medium; color: isCur ? "#111318" : Kirigami.Theme.textColor }
                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.sendPost("/api/control/refresh/" + modelData) }
                                        }
                                    }
                                }

                                Item { Layout.fillHeight: true }
                            }
                        }

                        // SEKME 0: Modern Etkileşimli Nextcloud Takvim
                        Item {
                            id: tabCard0
                            readonly property int pos: nowBarDeck.relPos(0)
                            readonly property bool active: pos === 0
                            width: parent.width
                            height: parent.height
                            y: active ? 0 : (pos > 0 ? 18 : -18)
                            scale: active ? 1.0 : 0.96
                            opacity: active ? 1.0 : 0.0
                            z: active ? 2 : 1
                            enabled: active
                            visible: opacity > 0.01

                            Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                            ColumnLayout {
                                anchors.fill: parent
                                spacing: 4

                                // Üst Navigasyon: ‹  Aralık 2026  ›   ↻  + (ortadaki butonlarla birebir uyumlu stil)
                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.topMargin: 2
                                    Layout.bottomMargin: 4
                                    spacing: 5

                                    Rectangle {
                                        width: 24; height: 24; radius: 12
                                        color: prevMa.containsMouse ? Kirigami.Theme.highlightColor : "#22ffffff"
                                        border.width: 1
                                        border.color: prevMa.containsMouse ? Kirigami.Theme.highlightColor : "#33ffffff"
                                        Text { anchors.centerIn: parent; text: "‹"; font.pixelSize: 14; font.weight: Font.Bold; color: prevMa.containsMouse ? "#111318" : Kirigami.Theme.textColor }
                                        MouseArea { id: prevMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.calMonthOffset -= 1 }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        horizontalAlignment: Text.AlignHCenter
                                        property var disp: root.calDisplayDate()
                                        text: root.monthsTr[disp.getMonth()] + " " + disp.getFullYear()
                                        font.pixelSize: 13
                                        font.weight: Font.Bold
                                        color: Kirigami.Theme.textColor
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: { root.calMonthOffset = 0; root.calSelectedDate = "" }
                                        }
                                    }

                                    Rectangle {
                                        width: 24; height: 24; radius: 12
                                        color: nextMa.containsMouse ? Kirigami.Theme.highlightColor : "#22ffffff"
                                        border.width: 1
                                        border.color: nextMa.containsMouse ? Kirigami.Theme.highlightColor : "#33ffffff"
                                        Text { anchors.centerIn: parent; text: "›"; font.pixelSize: 14; font.weight: Font.Bold; color: nextMa.containsMouse ? "#111318" : Kirigami.Theme.textColor }
                                        MouseArea { id: nextMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.calMonthOffset += 1 }
                                    }

                                    Rectangle {
                                        width: 24; height: 24; radius: 12
                                        color: refMa.containsMouse ? Kirigami.Theme.highlightColor : "#22ffffff"
                                        border.width: 1
                                        border.color: refMa.containsMouse ? Kirigami.Theme.highlightColor : "#33ffffff"
                                        Text { anchors.centerIn: parent; text: "↻"; font.pixelSize: 12; font.weight: Font.Bold; color: refMa.containsMouse ? "#111318" : Kirigami.Theme.textColor }
                                        MouseArea { id: refMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.refreshCalendarNow() }
                                    }

                                    Rectangle {
                                        width: 24; height: 24; radius: 12
                                        color: (root.calAddOpen || addMa.containsMouse) ? Kirigami.Theme.highlightColor : "#22ffffff"
                                        border.width: 1
                                        border.color: (root.calAddOpen || addMa.containsMouse) ? Kirigami.Theme.highlightColor : "#33ffffff"
                                        Text { anchors.centerIn: parent; text: root.calAddOpen ? "×" : "+"; font.pixelSize: 14; font.weight: Font.Bold; color: (root.calAddOpen || addMa.containsMouse) ? "#111318" : Kirigami.Theme.textColor }
                                        MouseArea { id: addMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.calAddOpen = !root.calAddOpen }
                                    }
                                }

                                // Hızlı Nextcloud Etkinlik Ekleme Çubuğu
                                Rectangle {
                                    visible: root.calAddOpen
                                    Layout.fillWidth: true
                                    height: 26
                                    radius: 8
                                    color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.08)
                                    border.width: 1
                                    border.color: Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.4)

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 6
                                        anchors.rightMargin: 4
                                        spacing: 4

                                        TextInput {
                                            id: calTimeInput
                                            Layout.preferredWidth: 38
                                            font.pixelSize: 10
                                            color: Kirigami.Theme.highlightColor
                                            clip: true
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                visible: !calTimeInput.text
                                                text: "Saat"
                                                font.pixelSize: 10
                                                color: Kirigami.Theme.textColor
                                                opacity: 0.4
                                            }
                                        }

                                        Rectangle { width: 1; height: 14; color: Kirigami.Theme.textColor; opacity: 0.2 }

                                        TextInput {
                                            id: calTitleInput
                                            Layout.fillWidth: true
                                            font.pixelSize: 10
                                            color: Kirigami.Theme.textColor
                                            clip: true
                                            onAccepted: {
                                                root.addCalendarQuickEvent(calTimeInput.text, calTitleInput.text)
                                                calTimeInput.text = ""
                                                calTitleInput.text = ""
                                            }
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                visible: !calTitleInput.text
                                                text: (root.calSelectedDate ? root.calSelectedDate.slice(8,10) + "." + root.calSelectedDate.slice(5,7) : "Bugün") + " etkinlik..."
                                                font.pixelSize: 10
                                                color: Kirigami.Theme.textColor
                                                opacity: 0.45
                                            }
                                        }

                                        Rectangle {
                                            width: 34; height: 18; radius: 5
                                            color: Kirigami.Theme.highlightColor
                                            Text { anchors.centerIn: parent; text: "Ekle"; font.pixelSize: 10; font.weight: Font.Bold; color: "#111318" }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    root.addCalendarQuickEvent(calTimeInput.text, calTitleInput.text)
                                                    calTimeInput.text = ""
                                                    calTitleInput.text = ""
                                                }
                                            }
                                        }
                                    }
                                }

                                // Takvim Izgarası (tam genişlik + imleç yaklaşınca büyüyen fisheye)
                                GridLayout {
                                    id: calGrid
                                    Layout.fillWidth: true
                                    columns: 7
                                    rowSpacing: 4
                                    columnSpacing: 4
                                    property real hoverX: -999
                                    property real hoverY: -999
                                    property bool hovered: calHoverHandler.hovered
                                    property string hoveredDateKey: ""

                                    HoverHandler {
                                        id: calHoverHandler
                                        onPointChanged: {
                                            calGrid.hoverX = point.position.x
                                            calGrid.hoverY = point.position.y
                                        }
                                        onHoveredChanged: {
                                            if (!hovered) calGrid.hoveredDateKey = ""
                                        }
                                    }

                                    Repeater {
                                        model: ["Pzt", "Sal", "Çar", "Per", "Cum", "Cmt", "Paz"]
                                        delegate: Text {
                                            Layout.fillWidth: true
                                            horizontalAlignment: Text.AlignHCenter
                                            text: modelData
                                            font.pixelSize: 10
                                            font.weight: Font.DemiBold
                                            opacity: 0.6
                                            color: Kirigami.Theme.textColor
                                        }
                                    }

                                    Repeater {
                                        model: root.buildCalendarDays(root.now)
                                        delegate: Rectangle {
                                            id: dayCell
                                            readonly property bool isSelected: modelData.inMonth && modelData.dateKey !== "" && modelData.dateKey === root.calSelectedDate
                                            readonly property bool hasEv: root.hasEventOn(modelData.dateKey)
                                            readonly property real proximityFactor: {
                                                if (!calGrid.hovered || !modelData.inMonth) return 0.0
                                                var cx = x + width * 0.5
                                                var cy = y + height * 0.5
                                                var dx = calGrid.hoverX - cx
                                                var dy = calGrid.hoverY - cy
                                                var dist = Math.sqrt(dx * dx + dy * dy)
                                                var radius = 64.0
                                                if (dist >= radius) return 0.0
                                                var t = 1.0 - (dist / radius)
                                                return t * t * (3.0 - 2.0 * t)
                                            }
                                            Layout.fillWidth: true
                                            height: 24
                                            radius: 12
                                            scale: 1.0 + proximityFactor * 0.40
                                            z: proximityFactor > 0.05 ? Math.round(10 + proximityFactor * 20) : 1
                                            color: modelData.isToday
                                                ? Kirigami.Theme.highlightColor
                                                : (isSelected
                                                    ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.28)
                                                    : (proximityFactor > 0.15
                                                        ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, proximityFactor * 0.24)
                                                        : "transparent"))
                                            border.width: isSelected && !modelData.isToday ? 1 : 0
                                            border.color: Kirigami.Theme.highlightColor

                                            Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }

                                            Text {
                                                anchors.centerIn: parent
                                                text: String(modelData.num)
                                                font.pixelSize: 10
                                                font.weight: (modelData.isToday || isSelected || hasEv || dayCell.proximityFactor > 0.5) ? Font.Bold : Font.Normal
                                                color: modelData.isToday ? "#111318" : Kirigami.Theme.textColor
                                                opacity: modelData.isToday ? 1.0 : (modelData.inMonth ? (0.88 + dayCell.proximityFactor * 0.12) : 0.28)
                                            }

                                            Rectangle {
                                                visible: hasEv
                                                width: 4; height: 4; radius: 2
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                anchors.bottom: parent.bottom
                                                anchors.bottomMargin: 1
                                                color: modelData.isToday ? "#111318" : Kirigami.Theme.highlightColor
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                enabled: modelData.inMonth && modelData.dateKey !== ""
                                                hoverEnabled: true
                                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                                onEntered: {
                                                    calGrid.hoveredDateKey = modelData.dateKey
                                                }
                                                onExited: {
                                                    if (calGrid.hoveredDateKey === modelData.dateKey) {
                                                        calGrid.hoveredDateKey = ""
                                                    }
                                                }
                                                onClicked: {
                                                    root.calSelectedDate = (root.calSelectedDate === modelData.dateKey) ? "" : modelData.dateKey
                                                }
                                            }
                                        }
                                    }
                                }

                                Item { Layout.fillHeight: true }
                            }
                        }

                        // SEKME 1: Sistem Kaynakları Kartları
                        Item {
                            id: tabCard1
                            readonly property int pos: nowBarDeck.relPos(1)
                            readonly property bool active: pos === 0
                            width: parent.width
                            height: parent.height
                            y: active ? 0 : (pos > 0 ? 18 : -18)
                            scale: active ? 1.0 : 0.96
                            opacity: active ? 1.0 : 0.0
                            z: active ? 2 : 1
                            enabled: active
                            visible: opacity > 0.01

                            Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                            ColumnLayout {
                                anchors.fill: parent
                                spacing: 8

                                GridLayout {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    columns: 2
                                    rowSpacing: 8
                                    columnSpacing: 8

                                    Repeater {
                                        model: [
                                            { label: "CPU", val: root.sys.cpu + "%", sub: root.sys.temp + "°C" },
                                            { label: "iGPU", val: (root.sys.igpu || 0) + "%", sub: "Intel UHD · RTX " + ((root.sys.ngpu === undefined || root.sys.ngpu < 0) ? "off" : root.sys.ngpu + "%") },
                                            { label: "RAM", val: root.sys.ram + "%", sub: root.sys.ramUsedGb + " / " + root.sys.ramTotalGb + " GB" },
                                            { label: "BATARYA", val: root.sys.bat + "%", sub: root.sys.batStatus }
                                        ]
                                        delegate: Rectangle {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            radius: 12
                                            color: "#22ffffff"
                                            border.color: "#22ffffff"
                                            ColumnLayout {
                                                anchors.centerIn: parent
                                                spacing: 1
                                                Text { Layout.alignment: Qt.AlignHCenter; text: modelData.val; font.pixelSize: 20; font.weight: Font.Bold; color: Kirigami.Theme.highlightColor }
                                                Text { Layout.alignment: Qt.AlignHCenter; text: modelData.label; font.pixelSize: 10; font.weight: Font.DemiBold; color: Kirigami.Theme.textColor }
                                                Text { Layout.alignment: Qt.AlignHCenter; text: modelData.sub; font.pixelSize: 9; opacity: 0.7; color: Kirigami.Theme.textColor }
                                            }
                                        }
                                    }
                                }

                                // En çok CPU kullanan 3 süreç + tek tık sonlandırma
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 5
                                    visible: (root.sys.topProcs || []).length > 0

                                    Repeater {
                                        model: root.sys.topProcs || []
                                        delegate: Rectangle {
                                            Layout.fillWidth: true
                                            height: 24
                                            radius: 12
                                            color: modelData.cpu >= 60 ? "#33FF5252" : "#18ffffff"
                                            border.color: modelData.cpu >= 60 ? "#88FF5252" : "#22ffffff"

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 7
                                                anchors.rightMargin: 5
                                                spacing: 3

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.name + " " + modelData.cpu + "%"
                                                    font.pixelSize: 9
                                                    font.weight: Font.Medium
                                                    color: Kirigami.Theme.textColor
                                                    elide: Text.ElideRight
                                                }
                                                Text {
                                                    text: "✕"
                                                    font.pixelSize: 9
                                                    font.weight: Font.Bold
                                                    color: "#FF8A80"
                                                    MouseArea {
                                                        anchors.fill: parent
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: root.sendPost("/api/kill/" + modelData.pid)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // SEKME 2: Samsung Now Bar Canlı Sayaç / Pomodoro
                        Item {
                            id: tabCard2
                            readonly property int pos: nowBarDeck.relPos(2)
                            readonly property bool active: pos === 0
                            width: parent.width
                            height: parent.height
                            y: active ? 0 : (pos > 0 ? 18 : -18)
                            scale: active ? 1.0 : 0.96
                            opacity: active ? 1.0 : 0.0
                            z: active ? 2 : 1
                            enabled: active
                            visible: opacity > 0.01

                            Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                            ColumnLayout {
                                anchors.fill: parent
                                spacing: 12

                                Item { Layout.fillHeight: true }

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: root.formatTimer(root.timerSeconds)
                                    font.pixelSize: 40
                                    font.weight: Font.Bold
                                    color: root.timerRunning ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor
                                }

                                RowLayout {
                                    Layout.alignment: Qt.AlignHCenter
                                    spacing: 8
                                    Repeater {
                                        model: [5, 10, 15, 25]
                                        delegate: Rectangle {
                                            width: 48
                                            height: 28
                                            radius: 14
                                            color: "#22ffffff"
                                            border.color: "#33ffffff"
                                            Text {
                                                anchors.centerIn: parent
                                                text: modelData + " dk"
                                                font.pixelSize: 11
                                                font.weight: Font.DemiBold
                                                color: Kirigami.Theme.textColor
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.startTimerMinutes(modelData)
                                            }
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.alignment: Qt.AlignHCenter
                                    spacing: 10

                                    Rectangle {
                                        width: 92
                                        height: 32
                                        radius: 16
                                        color: Kirigami.Theme.highlightColor
                                        Text {
                                            anchors.centerIn: parent
                                            text: root.timerRunning ? "Duraklat" : "Başlat"
                                            font.pixelSize: 12
                                            font.weight: Font.Bold
                                            color: "#111318"
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (root.timerSeconds === 0) root.startTimerMinutes(25)
                                                else root.timerRunning = !root.timerRunning
                                            }
                                        }
                                    }

                                    Rectangle {
                                        width: 72
                                        height: 32
                                        radius: 16
                                        color: "#22ffffff"
                                        border.color: "#33ffffff"
                                        Text {
                                            anchors.centerIn: parent
                                            text: "Sıfırla"
                                            font.pixelSize: 12
                                            color: Kirigami.Theme.textColor
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                root.timerRunning = false
                                                root.timerSeconds = 0
                                                root.timerTotal = 0
                                            }
                                        }
                                    }
                                }

                                Item { Layout.fillHeight: true }
                            }
                        }

                        // SEKME 3: Hızlı Sistem & Duvar Kağıdı (skwd-wall + ASUS Güç)
                        Item {
                            id: tabCard3
                            readonly property int pos: nowBarDeck.relPos(3)
                            readonly property bool active: pos === 0
                            width: parent.width
                            height: parent.height
                            y: active ? 0 : (pos > 0 ? 18 : -18)
                            scale: active ? 1.0 : 0.96
                            opacity: active ? 1.0 : 0.0
                            z: active ? 2 : 1
                            enabled: active
                            visible: opacity > 0.01

                            Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                            GridLayout {
                                anchors.fill: parent
                                columns: 2
                                rowSpacing: 10
                                columnSpacing: 10

                                Repeater {
                                    model: [
                                        { icon: "🎮", title: "Oyun Modu", sub: root.sys.gameMode ? "Açık" : "Kapalı", api: "/api/gamemode/toggle", activeState: !!root.sys.gameMode },
                                        { icon: "⚡", title: "Güç Profili", sub: root.sys.powerProfile || "Performance", api: "/api/control/power", activeState: (root.sys.powerProfile || "") === "Performance" },
                                        { icon: root.sys.wallPaused ? "▶" : "⏸", title: "Canlı Duvar", sub: root.sys.wallPaused ? "Duraklatıldı" : "Oynatılıyor", api: "/api/wall/toggle-pause", activeState: !root.sys.wallPaused },
                                        { icon: "🎲", title: "Rastgele", sub: "skwd-wall", api: "/api/wall/random", activeState: false }
                                    ]
                                    delegate: Rectangle {
                                        id: quickCard
                                        property bool busyFlash: false
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        radius: 14
                                        scale: cardMouse.pressed ? 0.93 : 1.0
                                        color: (modelData.activeState || busyFlash) ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, busyFlash ? 0.36 : 0.22) : "#22ffffff"
                                        border.color: (modelData.activeState || busyFlash) ? Kirigami.Theme.highlightColor : "#28ffffff"
                                        border.width: 1

                                        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                                        Behavior on color { ColorAnimation { duration: 140 } }

                                        Timer {
                                            id: flashTimer
                                            interval: 900
                                            onTriggered: quickCard.busyFlash = false
                                        }

                                        ColumnLayout {
                                            anchors.centerIn: parent
                                            spacing: 3
                                            Text { Layout.alignment: Qt.AlignHCenter; text: modelData.icon; font.pixelSize: 20; color: Kirigami.Theme.highlightColor }
                                            Text { Layout.alignment: Qt.AlignHCenter; text: modelData.title; font.pixelSize: 11; font.weight: Font.Bold; color: Kirigami.Theme.textColor }
                                            Text { Layout.alignment: Qt.AlignHCenter; text: quickCard.busyFlash && modelData.api === "/api/wall/random" ? "Değiştiriliyor..." : modelData.sub; font.pixelSize: 9; opacity: 0.75; color: Kirigami.Theme.textColor }
                                        }

                                        MouseArea {
                                            id: cardMouse
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                quickCard.busyFlash = true
                                                flashTimer.restart()
                                                root.sendPost(modelData.api)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // SEKME 4: Ekosistem (Galaxy Watch 7 · Pi 5 + agy-sync) & Pano
                        Item {
                            id: tabCard4
                            readonly property int pos: nowBarDeck.relPos(4)
                            readonly property bool active: pos === 0
                            width: parent.width
                            height: parent.height
                            y: active ? 0 : (pos > 0 ? 18 : -18)
                            scale: active ? 1.0 : 0.96
                            opacity: active ? 1.0 : 0.0
                            z: active ? 2 : 1
                            enabled: active
                            visible: opacity > 0.01

                            Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                            ColumnLayout {
                                anchors.fill: parent
                                spacing: 6

                                GridLayout {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    columns: 2
                                    rowSpacing: 8
                                    columnSpacing: 8

                                    // Galaxy S21 FE
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        radius: 14
                                        scale: phoneMouse.pressed ? 0.94 : 1.0
                                        color: root.eco.phoneConnected ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.16) : "#1effffff"
                                        border.color: root.eco.phoneConnected ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.55) : "#28ffffff"
                                        border.width: 1
                                        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                                        ColumnLayout {
                                            anchors.fill: parent
                                            anchors.margins: 8
                                            spacing: 5

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 5
                                                Kirigami.Icon {
                                                    Layout.preferredWidth: 14; Layout.preferredHeight: 14
                                                    source: "smartphone"
                                                    color: root.eco.phoneConnected ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor
                                                    isMask: true
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: root.eco.phoneName || "S21 FE"
                                                    font.pixelSize: 10; font.weight: Font.Bold
                                                    color: Kirigami.Theme.textColor
                                                    elide: Text.ElideRight
                                                }
                                                Text {
                                                    text: root.eco.phoneBat >= 0 ? ((root.eco.phoneCharging ? "⚡" : "") + root.eco.phoneBat + "%") : "--"
                                                    font.pixelSize: 10; font.weight: Font.Bold
                                                    color: Kirigami.Theme.highlightColor
                                                }
                                            }

                                            Rectangle {
                                                Layout.fillWidth: true; height: 4; radius: 2
                                                color: "#28ffffff"; clip: true
                                                Rectangle {
                                                    width: parent.width * Math.max(0, Math.min(1, (root.eco.phoneBat || 0) / 100.0))
                                                    height: parent.height; radius: 2
                                                    color: (root.eco.phoneBat || 0) <= 20 ? "#FF6B6B" : Kirigami.Theme.highlightColor
                                                    Behavior on width { NumberAnimation { duration: 300 } }
                                                }
                                            }

                                            Text {
                                                text: root.eco.phoneConnected ? "Tıkla: Telefonu çaldır" : "Çevrimdışı"
                                                font.pixelSize: 9; opacity: 0.65; color: Kirigami.Theme.textColor
                                            }
                                        }

                                        MouseArea {
                                            id: phoneMouse
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: if (root.eco.phoneId) root.sendPost("/api/kdeconnect/ring/" + root.eco.phoneId)
                                        }
                                    }

                                    // Galaxy Tab (SM-X400)
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        radius: 14
                                        scale: tabMouse.pressed ? 0.94 : 1.0
                                        color: root.eco.tabletConnected ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.16) : "#1effffff"
                                        border.color: root.eco.tabletConnected ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.55) : "#28ffffff"
                                        border.width: 1
                                        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                                        ColumnLayout {
                                            anchors.fill: parent
                                            anchors.margins: 8
                                            spacing: 5

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 5
                                                Kirigami.Icon {
                                                    Layout.preferredWidth: 14; Layout.preferredHeight: 14
                                                    source: "tablet"
                                                    color: root.eco.tabletConnected ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor
                                                    isMask: true
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: "Galaxy Tab"
                                                    font.pixelSize: 10; font.weight: Font.Bold
                                                    color: Kirigami.Theme.textColor
                                                    elide: Text.ElideRight
                                                }
                                                Text {
                                                    text: root.eco.tabletBat >= 0 ? ((root.eco.tabletCharging ? "⚡" : "") + root.eco.tabletBat + "%") : "--"
                                                    font.pixelSize: 10; font.weight: Font.Bold
                                                    color: Kirigami.Theme.highlightColor
                                                }
                                            }

                                            Rectangle {
                                                Layout.fillWidth: true; height: 4; radius: 2
                                                color: "#28ffffff"; clip: true
                                                Rectangle {
                                                    width: parent.width * Math.max(0, Math.min(1, (root.eco.tabletBat || 0) / 100.0))
                                                    height: parent.height; radius: 2
                                                    color: (root.eco.tabletBat || 0) <= 20 ? "#FF6B6B" : Kirigami.Theme.highlightColor
                                                    Behavior on width { NumberAnimation { duration: 300 } }
                                                }
                                            }

                                            Text {
                                                text: root.eco.tabletConnected ? "Tıkla: Tableti çaldır" : "Çevrimdışı"
                                                font.pixelSize: 9; opacity: 0.65; color: Kirigami.Theme.textColor
                                            }
                                        }

                                        MouseArea {
                                            id: tabMouse
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: if (root.eco.tabletId) root.sendPost("/api/kdeconnect/ring/" + root.eco.tabletId)
                                        }
                                    }

                                    // Galaxy Watch 7
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        radius: 14
                                        color: root.eco.watchConnected ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.16) : "#1effffff"
                                        border.color: root.eco.watchConnected ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.55) : "#28ffffff"
                                        border.width: 1

                                        ColumnLayout {
                                            anchors.fill: parent
                                            anchors.margins: 8
                                            spacing: 5

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 5
                                                Kirigami.Icon {
                                                    Layout.preferredWidth: 14; Layout.preferredHeight: 14
                                                    source: "clock"
                                                    color: root.eco.watchConnected ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor
                                                    isMask: true
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: "Watch 7"
                                                    font.pixelSize: 10; font.weight: Font.Bold
                                                    color: Kirigami.Theme.textColor
                                                    elide: Text.ElideRight
                                                }
                                                Text {
                                                    text: root.eco.watchBat >= 0 ? (root.eco.watchBat + "%") : "--"
                                                    font.pixelSize: 10; font.weight: Font.Bold
                                                    color: Kirigami.Theme.highlightColor
                                                }
                                            }

                                            Rectangle {
                                                Layout.fillWidth: true; height: 4; radius: 2
                                                color: "#28ffffff"; clip: true
                                                Rectangle {
                                                    width: parent.width * Math.max(0, Math.min(1, (root.eco.watchBat || 0) / 100.0))
                                                    height: parent.height; radius: 2
                                                    color: (root.eco.watchBat || 0) <= 20 ? "#FF6B6B" : Kirigami.Theme.highlightColor
                                                    Behavior on width { NumberAnimation { duration: 300 } }
                                                }
                                            }

                                            Text {
                                                text: root.eco.watchConnected ? ("Yakın · " + root.eco.watchRssi + " dBm") : "Bağlı değil"
                                                font.pixelSize: 9; opacity: 0.65; color: Kirigami.Theme.textColor
                                            }
                                        }
                                    }

                                    // Raspberry Pi 5 Canlı Mini Panel (4 servis noktası + Sync + Acil Yedek)
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        radius: 14
                                        color: root.eco.syncing
                                            ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.30)
                                            : (root.eco.piOnline ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.16) : "#1effffff")
                                        border.color: root.eco.piOnline ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.55) : "#28ffffff"
                                        border.width: 1

                                        ColumnLayout {
                                            anchors.fill: parent
                                            anchors.margins: 7
                                            spacing: 4

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 4
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: "🖥️ Pi 5"
                                                    font.pixelSize: 10; font.weight: Font.Bold
                                                    color: Kirigami.Theme.textColor
                                                }
                                                Text {
                                                    text: root.eco.piTemp || "--"
                                                    font.pixelSize: 10; font.weight: Font.Bold
                                                    color: Kirigami.Theme.highlightColor
                                                }
                                            }

                                            // 4 Canlı Servis Noktası
                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 5
                                                Repeater {
                                                    model: [
                                                        { k: "adisyon", lbl: "POS" },
                                                        { k: "nextcloud", lbl: "NC" },
                                                        { k: "immich", lbl: "IM" },
                                                        { k: "tunnel", lbl: "CF" }
                                                    ]
                                                    delegate: RowLayout {
                                                        spacing: 2
                                                        Rectangle {
                                                            width: 5; height: 5; radius: 3
                                                            color: (root.eco.piServices && root.eco.piServices[modelData.k]) ? "#4ade80" : "#f87171"
                                                        }
                                                        Text { text: modelData.lbl; font.pixelSize: 8; opacity: 0.8; color: Kirigami.Theme.textColor }
                                                    }
                                                }
                                            }

                                            // Sync + Acil Yedek Butonları
                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 4

                                                Rectangle {
                                                    Layout.fillWidth: true; height: 18; radius: 9
                                                    color: Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.24)
                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: root.eco.syncing ? "..." : "↻ Sync"
                                                        font.pixelSize: 9; font.weight: Font.Bold
                                                        color: Kirigami.Theme.highlightColor
                                                    }
                                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.sendPost("/api/agysync") }
                                                }

                                                Rectangle {
                                                    Layout.fillWidth: true; height: 18; radius: 9
                                                    color: "#22ffffff"
                                                    border.width: 1; border.color: "#33ffffff"
                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: "💾 Yedek"
                                                        font.pixelSize: 9; font.weight: Font.Bold
                                                        color: Kirigami.Theme.textColor
                                                    }
                                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.sendPost("/api/pi5/backup") }
                                                }
                                            }
                                        }
                                    }
                                }

                                // Hızlı Karalama Notu (otomatik kaydeder + tek tık Nextcloud Takvim'e ekler)
                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 26
                                    radius: 9
                                    color: "#18ffffff"
                                    border.width: 1
                                    border.color: "#28ffffff"

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 7
                                        anchors.rightMargin: 4
                                        spacing: 5

                                        TextInput {
                                            id: scratchInput
                                            Layout.fillWidth: true
                                            text: root.scratchpadText
                                            font.pixelSize: 10
                                            color: Kirigami.Theme.textColor
                                            clip: true
                                            onTextEdited: root.saveScratchpad(text)
                                            onAccepted: {
                                                if (text.trim().length > 0) {
                                                    root.addCalendarQuickEvent("", "📝 " + text.trim())
                                                    text = ""
                                                    root.saveScratchpad("")
                                                }
                                            }
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                visible: !scratchInput.text
                                                text: "📝 Hızlı not yaz..."
                                                font.pixelSize: 10
                                                opacity: 0.45
                                                color: Kirigami.Theme.textColor
                                            }
                                        }

                                        Rectangle {
                                            width: 46; height: 18; radius: 6
                                            color: Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.25)
                                            Text { anchors.centerIn: parent; text: "📅 Ekle"; font.pixelSize: 9; font.weight: Font.Bold; color: Kirigami.Theme.highlightColor }
                                            MouseArea {
                                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    if (scratchInput.text.trim().length > 0) {
                                                        root.addCalendarQuickEvent("", "📝 " + scratchInput.text.trim())
                                                        scratchInput.text = ""
                                                        root.saveScratchpad("")
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // Son Pano (Klipper — 2 kompakt şerit)
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 5
                                    visible: (root.eco.clipboard || []).length > 0

                                    Repeater {
                                        model: (root.eco.clipboard || []).slice(0, 2)
                                        delegate: Rectangle {
                                            Layout.fillWidth: true
                                            height: 24
                                            radius: 12
                                            color: "#1cffffff"
                                            border.color: "#22ffffff"

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                anchors.left: parent.left
                                                anchors.right: parent.right
                                                anchors.leftMargin: 7
                                                anchors.rightMargin: 7
                                                text: "📋 " + modelData.label
                                                font.pixelSize: 9
                                                color: Kirigami.Theme.textColor
                                                elide: Text.ElideRight
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.sendPost("/api/clipboard/copy/" + index)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // SEKME 5: 2×2 Görsel Sanal Masaüstü Izgarası (Sürükle-Bırak Pencere Taşıma)
                        Item {
                            id: tabCard5
                            readonly property int pos: nowBarDeck.relPos(5)
                            readonly property bool active: pos === 0
                            property int draggingRow: -1
                            property int draggingFromDesktop: -1
                            width: parent.width
                            height: parent.height
                            y: active ? 0 : (pos > 0 ? 18 : -18)
                            scale: active ? 1.0 : 0.96
                            opacity: active ? 1.0 : 0.0
                            z: active ? 2 : 1
                            enabled: active
                            visible: opacity > 0.01

                            Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                            ColumnLayout {
                                anchors.fill: parent
                                spacing: 6

                                // Üst çubuk: Masaüstü sayısı + Ekle / Sil butonları
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Text {
                                        text: "Masaüstleri (" + root.desktopCount + ")"
                                        font.pixelSize: 11
                                        font.weight: Font.Bold
                                        color: Kirigami.Theme.textColor
                                        opacity: 0.85
                                    }

                                    Item { Layout.fillWidth: true }

                                    Rectangle {
                                        id: rmDeskBtn
                                        visible: root.desktopCount > 1
                                        implicitWidth: 22
                                        implicitHeight: 20
                                        radius: 10
                                        color: rmDeskMa.pressed ? "#70ff5555" : (rmDeskMa.containsMouse ? "#45ff5555" : "#22ffffff")
                                        scale: rmDeskMa.pressed ? 0.84 : (rmDeskMa.containsMouse ? 1.08 : 1.0)
                                        Behavior on color { ColorAnimation { duration: 140 } }
                                        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack; easing.overshoot: 1.5 } }
                                        Text {
                                            anchors.centerIn: parent
                                            text: "−"
                                            font.pixelSize: 12
                                            font.weight: Font.Bold
                                            color: Kirigami.Theme.textColor
                                        }
                                        MouseArea {
                                            id: rmDeskMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                var ids = virtualDesktopInfo.desktopIds
                                                if (ids && ids.length > 1) {
                                                    root.sendPost("/api/desktop/remove/" + ids[ids.length - 1])
                                                }
                                            }
                                        }
                                    }

                                    Rectangle {
                                        id: addDeskBtn
                                        visible: root.desktopCount < 8
                                        implicitWidth: addDeskLbl.implicitWidth + 14
                                        implicitHeight: 20
                                        radius: 10
                                        color: addDeskMa.pressed
                                            ? Kirigami.Theme.highlightColor
                                            : (addDeskMa.containsMouse ? Kirigami.Theme.highlightColor : Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.28))
                                        border.color: Kirigami.Theme.highlightColor
                                        border.width: 1
                                        scale: addDeskMa.pressed ? 0.86 : (addDeskMa.containsMouse ? 1.07 : 1.0)
                                        Behavior on color { ColorAnimation { duration: 140 } }
                                        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack; easing.overshoot: 1.5 } }
                                        Text {
                                            id: addDeskLbl
                                            anchors.centerIn: parent
                                            text: "+ Ekle"
                                            font.pixelSize: 10
                                            font.weight: Font.Bold
                                            color: (addDeskMa.containsMouse || addDeskMa.pressed) ? "#111318" : Kirigami.Theme.textColor
                                            Behavior on color { ColorAnimation { duration: 140 } }
                                        }
                                        MouseArea {
                                            id: addDeskMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.sendPost("/api/desktop/add")
                                        }
                                    }
                                }

                                Flickable {
                                    id: wsFlick
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    clip: true
                                    contentWidth: width
                                    contentHeight: wsGrid.implicitHeight
                                    flickableDirection: Flickable.VerticalFlick
                                    boundsBehavior: Flickable.StopAtBounds

                                    GridLayout {
                                        id: wsGrid
                                        width: wsFlick.width
                                        columns: 2
                                        columnSpacing: 8
                                        rowSpacing: 8

                                        Repeater {
                                            model: root.desktopCount
                                            delegate: Rectangle {
                                                id: desktopCard
                                                readonly property int desktopNum: index + 1
                                                readonly property string desktopRoman: index < root.romanNums.length ? root.romanNums[index] : String(index + 1)
                                                readonly property bool isCurrent: root.currentDesktopNum === desktopNum
                                                readonly property bool isDropTarget: dropZone.containsDrag && tabCard5.draggingRow >= 0 && tabCard5.draggingFromDesktop !== desktopNum
                                                readonly property int rowCount: Math.max(1, Math.ceil(root.desktopCount / 2))
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: rowCount <= 2
                                                    ? Math.max(82, Math.floor((wsFlick.height - (rowCount - 1) * 8) / rowCount))
                                                    : 82
                                                radius: 14
                                                z: tabCard5.draggingFromDesktop === desktopNum ? 20 : 1
                                                color: isDropTarget
                                                    ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.28)
                                                    : (isCurrent ? "#26ffffff" : "#16ffffff")
                                                border.color: (isDropTarget || isCurrent)
                                                    ? Kirigami.Theme.highlightColor
                                                    : "#26ffffff"
                                                border.width: isDropTarget ? 2 : (isCurrent ? 1.5 : 1)

                                                Behavior on color { ColorAnimation { duration: 150 } }
                                                Behavior on border.color { ColorAnimation { duration: 150 } }

                                                opacity: 0
                                                scale: 0.82
                                                Component.onCompleted: cardPopIn.start()
                                                ParallelAnimation {
                                                    id: cardPopIn
                                                    NumberAnimation { target: desktopCard; property: "opacity"; to: 1.0; duration: 200; easing.type: Easing.OutCubic }
                                                    NumberAnimation { target: desktopCard; property: "scale"; to: 1.0; duration: 260; easing.type: Easing.OutBack; easing.overshoot: 1.1 }
                                                }

                                                // Boş alana tıklayınca o masaüstüne geç
                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: root.switchDesktop(desktopNum)
                                                }

                                                DropArea {
                                                    id: dropZone
                                                    anchors.fill: parent
                                                    keys: ["nova-window-move"]
                                                    onDropped: {
                                                        if (tabCard5.draggingRow >= 0) {
                                                            root.moveWindowToDesktop(tabCard5.draggingRow, desktopNum)
                                                        }
                                                    }
                                                }

                                                ColumnLayout {
                                                    anchors.fill: parent
                                                    anchors.margins: 7
                                                    spacing: 4

                                                    // Üst başlık: Masaüstü numarası
                                                    RowLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 5

                                                        Rectangle {
                                                            implicitWidth: 20
                                                            implicitHeight: 16
                                                            radius: 8
                                                            color: isCurrent ? Kirigami.Theme.highlightColor : "#26ffffff"
                                                            Text {
                                                                anchors.centerIn: parent
                                                                text: desktopRoman
                                                                font.pixelSize: 9
                                                                font.weight: Font.Bold
                                                                color: isCurrent ? "#111318" : Kirigami.Theme.textColor
                                                            }
                                                        }

                                                        Text {
                                                            text: isDropTarget ? "Buraya bırak" : ("Masaüstü " + desktopNum)
                                                            font.pixelSize: 10
                                                            font.weight: isCurrent || isDropTarget ? Font.Bold : Font.Medium
                                                            color: isDropTarget ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor
                                                            opacity: isCurrent || isDropTarget ? 0.95 : 0.65
                                                            elide: Text.ElideRight
                                                            Layout.fillWidth: true
                                                        }
                                                    }

                                                    // Masaüstündeki pencereler (mini bloklar, sürükle-bırak destekli)
                                                    Item {
                                                        Layout.fillWidth: true
                                                        Layout.fillHeight: true

                                                        Flow {
                                                            id: winFlow
                                                            anchors.fill: parent
                                                            spacing: 4

                                                            Repeater {
                                                                model: tasksModel
                                                                delegate: Item {
                                                                    id: winSlot
                                                                    readonly property int wDesktop: root.desktopNumForWindow(model.VirtualDesktops)
                                                                    readonly property bool showHere: !model.IsLauncher && model.IsWindow && !model.IsMinimized && wDesktop === desktopNum
                                                                    width: showHere ? Math.min(Math.max(44, Math.floor((winFlow.width - 4) / 2)), winFlow.width) : 0
                                                                    height: showHere ? 24 : 0
                                                                    visible: showHere
                                                                    z: winTile.Drag.active ? 100 : 1

                                                                    Rectangle {
                                                                        id: winTile
                                                                        width: winSlot.width
                                                                        height: winSlot.height
                                                                        radius: 7
                                                                        color: Drag.active
                                                                            ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.42)
                                                                            : (winDragMa.containsMouse ? "#42ffffff" : "#2effffff")
                                                                        border.color: Drag.active
                                                                            ? Kirigami.Theme.highlightColor
                                                                            : (winDragMa.containsMouse ? "#88ffffff" : "#44ffffff")
                                                                        border.width: 1
                                                                        scale: Drag.active ? 1.08 : 1.0

                                                                        Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutBack } }

                                                                        Drag.active: winDragMa.drag.active
                                                                        Drag.keys: ["nova-window-move"]
                                                                        Drag.hotSpot.x: width / 2
                                                                        Drag.hotSpot.y: height / 2

                                                                        RowLayout {
                                                                            anchors.fill: parent
                                                                            anchors.leftMargin: 4
                                                                            anchors.rightMargin: 4
                                                                            spacing: 4

                                                                            Kirigami.Icon {
                                                                                Layout.preferredWidth: 14
                                                                                Layout.preferredHeight: 14
                                                                                source: model.decoration || "application-x-executable"
                                                                                isMask: false
                                                                                smooth: true
                                                                            }

                                                                            Text {
                                                                                Layout.fillWidth: true
                                                                                text: model.AppName || model.display || ""
                                                                                font.pixelSize: 9
                                                                                font.weight: Font.Medium
                                                                                color: Kirigami.Theme.textColor
                                                                                elide: Text.ElideRight
                                                                            }
                                                                        }

                                                                        MouseArea {
                                                                            id: winDragMa
                                                                            anchors.fill: parent
                                                                            hoverEnabled: true
                                                                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                                                                            cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                                                            drag.target: winTile
                                                                            drag.threshold: 4

                                                                            onPressed: function(mouse) {
                                                                                if (mouse.button === Qt.LeftButton) {
                                                                                    tabCard5.draggingRow = index
                                                                                    tabCard5.draggingFromDesktop = desktopNum
                                                                                }
                                                                            }

                                                                            onReleased: {
                                                                                if (winTile.Drag.active) {
                                                                                    winTile.Drag.drop()
                                                                                }
                                                                                winTile.x = 0
                                                                                winTile.y = 0
                                                                                tabCard5.draggingRow = -1
                                                                                tabCard5.draggingFromDesktop = -1
                                                                            }

                                                                            onClicked: function(mouse) {
                                                                                if (mouse.button === Qt.RightButton) {
                                                                                    root.moveWindowToDesktop(index, (desktopNum % root.desktopCount) + 1)
                                                                                } else {
                                                                                    tasksModel.requestActivate(tasksModel.index(index, 0))
                                                                                }
                                                                            }
                                                                        }
                                                                    }
                                                                }
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // ORTA-SAĞ DİKEY BUTON SÜTUNU (iNiR tarzı yuvarlak ikon butonlar)
                // DİKEY SEKME BUTONLARI
                ColumnLayout {
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 6

                    Repeater {
                        model: [
                            { icon: "speedometer", tab: 1, tip: "Kaynaklar" },
                            { icon: "battery-good", tab: 6, tip: "Pil & Güç" },
                            { icon: "virtual-desktops-symbolic", tab: 5, tip: "Masaüstleri" },
                            { icon: "view-calendar", tab: 0, tip: "Takvim" },
                            { icon: "chronometer", tab: 2, tip: "Sayaç" },
                            { icon: "configure", tab: 3, tip: "Hızlı Kontrol" },
                            { icon: "smartphone", tab: 4, tip: "Cihazlar" }
                        ]
                        delegate: Rectangle {
                            readonly property bool isActiveTab: root.activeTab === modelData.tab
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredWidth: 34
                            Layout.preferredHeight: isActiveTab ? 38 : 30
                            radius: 17
                            color: isActiveTab ? Kirigami.Theme.highlightColor : "#22ffffff"
                            border.color: isActiveTab ? Kirigami.Theme.highlightColor : "#33ffffff"

                            Behavior on Layout.preferredHeight { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                            Behavior on color { ColorAnimation { duration: 180 } }

                            Kirigami.Icon {
                                visible: modelData.tab !== 1 && modelData.tab !== 5 && modelData.tab !== 6
                                anchors.centerIn: parent
                                width: 16
                                height: 16
                                source: modelData.icon
                                color: isActiveTab ? "#111318" : Kirigami.Theme.textColor
                                isMask: true
                            }
                            Text {
                                visible: modelData.tab === 6
                                anchors.centerIn: parent
                                text: "⚡"
                                font.pixelSize: 13
                                color: isActiveTab ? "#111318" : Kirigami.Theme.textColor
                            }
                            // Tab 1 (Kaynaklar): net 3 çubuklu grafik ikonu (temadan bağımsız)
                            Row {
                                visible: modelData.tab === 1
                                anchors.centerIn: parent
                                spacing: 2.5
                                Rectangle { width: 3; height: 7; radius: 1.5; anchors.bottom: parent.bottom; color: isActiveTab ? "#111318" : Kirigami.Theme.textColor }
                                Rectangle { width: 3; height: 13; radius: 1.5; anchors.bottom: parent.bottom; color: isActiveTab ? "#111318" : Kirigami.Theme.textColor }
                                Rectangle { width: 3; height: 10; radius: 1.5; anchors.bottom: parent.bottom; color: isActiveTab ? "#111318" : Kirigami.Theme.textColor }
                            }
                            // Tab 5 (Masaüstleri): net 2x2 ızgara ikonu (temadan bağımsız)
                            Grid {
                                visible: modelData.tab === 5
                                anchors.centerIn: parent
                                columns: 2
                                spacing: 2
                                Repeater {
                                    model: 4
                                    Rectangle {
                                        width: 6
                                        height: 6
                                        radius: 1.5
                                        color: isActiveTab ? "#111318" : Kirigami.Theme.textColor
                                    }
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.showNormalTab(modelData).tab
                            }
                        }
                    }
                }

                // SAĞ SÜTUN: Normal Hub Medya Sütunu (normalHubRow içinde)
                ColumnLayout {
                    id: mediaCol
                    Layout.preferredWidth: 185
                    Layout.fillHeight: true
                    spacing: 10

                    Item { Layout.fillHeight: true }

                    Rectangle {
                        id: albumCard
                        property real _volWheel: 0
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 100
                        Layout.preferredHeight: 100
                        width: 100
                        height: 100
                        radius: 18
                        color: "#28ffffff"
                        border.width: 1
                        border.color: "#33ffffff"
                        clip: true

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.mediaFocused = true
                        }

                        WheelHandler {
                            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                            onWheel: function(event) {
                                var dy = event.angleDelta.y
                                if (dy === 0) return
                                event.accepted = true
                                albumCard._volWheel += dy
                                if (albumCard._volWheel >= 120) {
                                    root.sendPost("/api/control/volume-step/up")
                                    albumCard._volWheel = 0
                                } else if (albumCard._volWheel <= -120) {
                                    root.sendPost("/api/control/volume-step/down")
                                    albumCard._volWheel = 0
                                }
                            }
                        }

                        Image {
                            anchors.fill: parent
                            source: root.media.artUrl || ""
                            fillMode: Image.PreserveAspectCrop
                            visible: (root.media.artUrl || "").length > 0
                        }
                        Text {
                            anchors.centerIn: parent
                            text: "♫"
                            font.pixelSize: 36
                            color: Kirigami.Theme.highlightColor
                            visible: !(root.media.artUrl || "").length
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: root.media.title || "Müzik Çalmıyor"
                        font.pixelSize: root.mediaFocused ? 17 : 13
                        font.weight: Font.Bold
                        color: Kirigami.Theme.textColor
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: root.media.artist || "Oynatıcı bekleniyor"
                        font.pixelSize: root.mediaFocused ? 13 : 11
                        opacity: 0.7
                        color: Kirigami.Theme.textColor
                        elide: Text.ElideRight
                    }

                    // Canlı Şarkı Sözü (lrclib.net)
                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        visible: (root.lyrics.activeLine || "").length > 0
                        text: "♪ " + (root.lyrics.activeLine || "")
                        font.pixelSize: 10
                        font.italic: true
                        color: Kirigami.Theme.highlightColor
                        elide: Text.ElideRight
                    }

                    // Tıklanabilir Canlı Medya İlerleme Çubuğu (Seek Bar)
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3
                        visible: (root.media.length || 0) > 0

                        Item {
                            Layout.fillWidth: true
                            height: 12

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width
                                height: 4
                                radius: 2
                                color: "#28ffffff"
                                clip: true

                                Rectangle {
                                    width: Math.max(0, Math.min(parent.width, parent.width * ((root.media.position || 0) / Math.max(1, root.media.length || 1))))
                                    height: parent.height
                                    radius: 2
                                    color: Kirigami.Theme.highlightColor
                                    Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(mouse) {
                                    var ratio = Math.max(0, Math.min(1, mouse.x / Math.max(1, width)))
                                    var targetSec = Math.round(ratio * (root.media.length || 0))
                                    root.sendPost("/api/media/seek/" + targetSec)
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: root.formatTimeSec(root.media.position)
                                font.pixelSize: 9
                                opacity: 0.6
                                color: Kirigami.Theme.textColor
                            }
                            Item { Layout.fillWidth: true }
                            Text {
                                text: root.formatTimeSec(root.media.length)
                                font.pixelSize: 9
                                opacity: 0.6
                                color: Kirigami.Theme.textColor
                            }
                        }
                    }

                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 12

                        Rectangle {
                            width: 32; height: 32; radius: 16; color: "#22ffffff"
                            Text { anchors.centerIn: parent; text: "⏮"; font.pixelSize: 13; color: Kirigami.Theme.textColor }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.sendMedia("prev") }
                        }
                        Rectangle {
                            width: 48; height: 32; radius: 16; color: Kirigami.Theme.highlightColor
                            Text { anchors.centerIn: parent; text: root.media.playing ? "⏸" : "▶"; font.pixelSize: 15; color: "#111318" }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.sendMedia("playpause") }
                        }
                        Rectangle {
                            width: 32; height: 32; radius: 16; color: "#22ffffff"
                            Text { anchors.centerIn: parent; text: "⏭"; font.pixelSize: 13; color: Kirigami.Theme.textColor }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.sendMedia("next") }
                        }
                    }

                    Item { Layout.fillHeight: true }
                }
                }

                // KATMAN 2: GENİŞ HAVA DURUMU ODAK EKRANI (cross-fade + scale, sıfır zıplama)
                ColumnLayout {
                    id: weatherFocusPanel
                    anchors.fill: parent
                    spacing: 14
                    opacity: root.weatherFocused ? 1.0 : 0.0
                    scale: root.weatherFocused ? 1.0 : 0.96
                    visible: opacity > 0.02
                    enabled: root.weatherFocused
                    Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 14

                        Text { text: root.weather.icon || "☁"; font.pixelSize: 48; color: Kirigami.Theme.highlightColor }

                        ColumnLayout {
                            spacing: 2
                            RowLayout {
                                spacing: 8
                                Text { text: root.weather.temp + "°C"; font.pixelSize: 40; font.weight: Font.Bold; color: Kirigami.Theme.textColor }
                                Text { Layout.alignment: Qt.AlignBottom; Layout.bottomMargin: 6; text: root.weather.desc || ""; font.pixelSize: 15; font.weight: Font.Medium; opacity: 0.85; color: Kirigami.Theme.textColor }
                            }
                            Text { text: "📍 " + (root.weather.city || "Istanbul, TR"); font.pixelSize: 12; font.weight: Font.DemiBold; color: Kirigami.Theme.highlightColor }
                        }

                        Item { Layout.fillWidth: true }

                        RowLayout {
                            spacing: 8
                            Rectangle {
                                implicitWidth: 82; implicitHeight: 54; radius: 12
                                color: "#18ffffff"; border.width: 1; border.color: "#28ffffff"
                                ColumnLayout {
                                    anchors.centerIn: parent; spacing: 2
                                    Text { Layout.alignment: Qt.AlignHCenter; text: "💧 Nem"; font.pixelSize: 10; opacity: 0.7; color: Kirigami.Theme.textColor }
                                    Text { Layout.alignment: Qt.AlignHCenter; text: "%" + (root.weather.humidity || 0); font.pixelSize: 16; font.weight: Font.Bold; color: Kirigami.Theme.textColor }
                                }
                            }
                            Rectangle {
                                implicitWidth: 94; implicitHeight: 54; radius: 12
                                color: "#18ffffff"; border.width: 1; border.color: "#28ffffff"
                                ColumnLayout {
                                    anchors.centerIn: parent; spacing: 2
                                    Text { Layout.alignment: Qt.AlignHCenter; text: "💨 Rüzgar"; font.pixelSize: 10; opacity: 0.7; color: Kirigami.Theme.textColor }
                                    Text { Layout.alignment: Qt.AlignHCenter; text: (root.weather.wind || 0) + " km/s"; font.pixelSize: 14; font.weight: Font.Bold; color: Kirigami.Theme.textColor }
                                }
                            }
                            Rectangle {
                                implicitWidth: 32; implicitHeight: 32; radius: 16
                                Layout.alignment: Qt.AlignTop
                                color: "#22ffffff"; border.width: 1; border.color: "#33ffffff"
                                Text { anchors.centerIn: parent; text: "×"; font.pixelSize: 16; font.weight: Font.Bold; color: Kirigami.Theme.textColor }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.weatherFocused = false }
                            }
                        }
                    }

                    RowLayout {
                        visible: (root.weather.hourly || []).length > 0
                        Layout.fillWidth: true
                        spacing: 8
                        Repeater {
                            model: (root.weather.hourly || []).slice(0, 6)
                            delegate: Rectangle {
                                Layout.fillWidth: true; implicitHeight: 56; radius: 12
                                color: "#14ffffff"; border.width: 1; border.color: "#22ffffff"
                                ColumnLayout {
                                    anchors.centerIn: parent; spacing: 2
                                    Text { Layout.alignment: Qt.AlignHCenter; text: modelData.hour || ""; font.pixelSize: 10; opacity: 0.7; color: Kirigami.Theme.textColor }
                                    RowLayout {
                                        Layout.alignment: Qt.AlignHCenter; spacing: 4
                                        Text { text: modelData.icon || "☁"; font.pixelSize: 14; color: Kirigami.Theme.highlightColor }
                                        Text { text: modelData.temp + "°"; font.pixelSize: 13; font.weight: Font.Bold; color: Kirigami.Theme.textColor }
                                    }
                                    Text { visible: (modelData.rain || 0) > 0; Layout.alignment: Qt.AlignHCenter; text: "💧%" + modelData.rain; font.pixelSize: 9; color: Kirigami.Theme.highlightColor }
                                }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true; Layout.fillHeight: true; spacing: 8
                        Repeater {
                            model: (root.weather.daily || []).slice(0, 5)
                            delegate: Rectangle {
                                Layout.fillWidth: true; Layout.fillHeight: true; Layout.minimumHeight: 96; radius: 14
                                color: index === 0
                                    ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.18)
                                    : "#14ffffff"
                                border.width: 1; border.color: index === 0 ? Kirigami.Theme.highlightColor : "#24ffffff"
                                ColumnLayout {
                                    anchors.centerIn: parent; spacing: 6
                                    Text { Layout.alignment: Qt.AlignHCenter; text: modelData.day || ""; font.pixelSize: 12; font.weight: Font.Bold; color: index === 0 ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor }
                                    Text { Layout.alignment: Qt.AlignHCenter; text: modelData.icon || "☁"; font.pixelSize: 24; color: Kirigami.Theme.highlightColor }
                                    RowLayout {
                                        Layout.alignment: Qt.AlignHCenter; spacing: 6
                                        Text { text: modelData.max + "°"; font.pixelSize: 14; font.weight: Font.Bold; color: Kirigami.Theme.textColor }
                                        Text { text: modelData.min + "°"; font.pixelSize: 12; opacity: 0.6; color: Kirigami.Theme.textColor }
                                    }
                                }
                            }
                        }
                    }
                }

                // KATMAN 3: DETAYLI MEDYA MERKEZİ (cross-fade + scale, sıfır zıplama)
                RowLayout {
                    id: mediaFocusPanel
                    anchors.fill: parent
                    spacing: 20
                    opacity: root.mediaFocused ? 1.0 : 0.0
                    scale: root.mediaFocused ? 1.0 : 0.96
                    visible: opacity > 0.02
                    enabled: root.mediaFocused
                    Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                    ColumnLayout {
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 10

                        Rectangle {
                            id: bigAlbumCard
                            property real _volWheel: 0
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredWidth: 174; Layout.preferredHeight: 174
                            radius: 22; color: "#22ffffff"
                            border.width: 2; border.color: root.media.playing ? Kirigami.Theme.highlightColor : "#33ffffff"
                            clip: true

                            WheelHandler {
                                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                                onWheel: function(event) {
                                    var dy = event.angleDelta.y
                                    if (dy === 0) return
                                    event.accepted = true
                                    bigAlbumCard._volWheel += dy
                                    if (bigAlbumCard._volWheel >= 120) {
                                        root.sendPost("/api/control/volume-step/up"); bigAlbumCard._volWheel = 0
                                    } else if (bigAlbumCard._volWheel <= -120) {
                                        root.sendPost("/api/control/volume-step/down"); bigAlbumCard._volWheel = 0
                                    }
                                }
                            }
                            Image { anchors.fill: parent; source: root.media.artUrl || ""; fillMode: Image.PreserveAspectCrop; visible: (root.media.artUrl || "").length > 0 }
                            Text { anchors.centerIn: parent; text: "♫"; font.pixelSize: 48; color: Kirigami.Theme.highlightColor; visible: !(root.media.artUrl || "").length }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.mediaFocused = false }
                        }

                        Item {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredWidth: 156
                            Layout.preferredHeight: 34
                            Layout.topMargin: 8

                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: parent.bottom
                                height: parent.height
                                spacing: 4
                                Repeater {
                                    model: 16
                                    delegate: Rectangle {
                                        readonly property real barVal: (root.vizBars && index < root.vizBars.length) ? root.vizBars[index] : 0.0
                                        width: 6
                                        height: Math.max(5, Math.round(30 * Math.min(1.0, Math.max(0.14, barVal))))
                                        radius: 3
                                        anchors.bottom: parent.bottom
                                        color: Kirigami.Theme.highlightColor
                                        opacity: barVal > 0.05 ? 0.95 : 0.35
                                        Behavior on height { NumberAnimation { duration: 65; easing.type: Easing.OutQuad } }
                                    }
                                }
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true; Layout.fillHeight: true; spacing: 10

                        RowLayout {
                            Layout.fillWidth: true
                            Rectangle {
                                implicitHeight: 22; implicitWidth: statusBadgeRow.implicitWidth + 14; radius: 11
                                color: root.media.playing ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.22) : "#18ffffff"
                                border.width: 1; border.color: root.media.playing ? Kirigami.Theme.highlightColor : "#33ffffff"
                                RowLayout {
                                    id: statusBadgeRow; anchors.centerIn: parent; spacing: 5
                                    Rectangle { width: 6; height: 6; radius: 3; color: root.media.playing ? Kirigami.Theme.highlightColor : "#94a3b8" }
                                    Text { text: root.media.playing ? "ŞİMDİ ÇALIYOR" : "DURAKLATILDI"; font.pixelSize: 9; font.weight: Font.Bold; color: root.media.playing ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor }
                                }
                            }
                            Item { Layout.fillWidth: true }
                            Rectangle {
                                width: 28; height: 28; radius: 14; color: "#22ffffff"; border.width: 1; border.color: "#33ffffff"
                                Text { anchors.centerIn: parent; text: "×"; font.pixelSize: 15; font.weight: Font.Bold; color: Kirigami.Theme.textColor }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.mediaFocused = false }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 3
                            Text { Layout.fillWidth: true; text: root.media.title || "Müzik Çalmıyor"; font.pixelSize: 18; font.weight: Font.Bold; color: Kirigami.Theme.textColor; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight }
                            Text { Layout.fillWidth: true; text: root.media.artist || "Oynatıcı bekleniyor"; font.pixelSize: 12; opacity: 0.72; color: Kirigami.Theme.textColor; elide: Text.ElideRight }
                            Text { Layout.fillWidth: true; visible: (root.lyrics.activeLine || "").length > 0; text: "♪ " + (root.lyrics.activeLine || ""); font.pixelSize: 11; font.italic: true; color: Kirigami.Theme.highlightColor; elide: Text.ElideRight }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 4; visible: (root.media.length || 0) > 0
                            Item {
                                Layout.fillWidth: true; height: 14
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 6; radius: 3; color: "#28ffffff"; clip: true
                                    Rectangle {
                                        width: Math.max(0, Math.min(parent.width, parent.width * ((root.media.position || 0) / Math.max(1, root.media.length || 1))))
                                        height: parent.height; radius: 3; color: Kirigami.Theme.highlightColor
                                        Behavior on width { NumberAnimation { duration: 350; easing.type: Easing.OutCubic } }
                                    }
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: function(mouse) {
                                        var ratio = Math.max(0, Math.min(1, mouse.x / Math.max(1, width)))
                                        root.sendPost("/api/media/seek/" + Math.round(ratio * (root.media.length || 0)))
                                    }
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                Text { text: root.formatTimeSec(root.media.position); font.pixelSize: 10; font.weight: Font.DemiBold; opacity: 0.75; color: Kirigami.Theme.textColor }
                                Item { Layout.fillWidth: true }
                                Text { text: "-" + root.formatTimeSec(Math.max(0, (root.media.length || 0) - (root.media.position || 0))) + "  /  " + root.formatTimeSec(root.media.length); font.pixelSize: 10; opacity: 0.65; color: Kirigami.Theme.textColor }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true; Layout.alignment: Qt.AlignHCenter; spacing: 10
                            Item { Layout.fillWidth: true }
                            Rectangle {
                                width: 38; height: 32; radius: 16; color: "#1cffffff"; border.width: 1; border.color: "#2cffffff"
                                Text { anchors.centerIn: parent; text: "-10s"; font.pixelSize: 10; font.weight: Font.Bold; color: Kirigami.Theme.textColor }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.sendPost("/api/media/seek/" + Math.max(0, Math.round((root.media.position || 0) - 10))) }
                            }
                            Rectangle {
                                width: 38; height: 38; radius: 19; color: "#22ffffff"; border.width: 1; border.color: "#33ffffff"
                                Text { anchors.centerIn: parent; text: "⏮"; font.pixelSize: 14; color: Kirigami.Theme.textColor }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.sendMedia("previous") }
                            }
                            Rectangle {
                                width: 52; height: 42; radius: 21; color: Kirigami.Theme.highlightColor
                                Text { anchors.centerIn: parent; text: root.media.playing ? "⏸" : "▶"; font.pixelSize: 18; font.weight: Font.Bold; color: "#111318" }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.sendMedia("playpause") }
                            }
                            Rectangle {
                                width: 38; height: 38; radius: 19; color: "#22ffffff"; border.width: 1; border.color: "#33ffffff"
                                Text { anchors.centerIn: parent; text: "⏭"; font.pixelSize: 14; color: Kirigami.Theme.textColor }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.sendMedia("next") }
                            }
                            Rectangle {
                                width: 38; height: 32; radius: 16; color: "#1cffffff"; border.width: 1; border.color: "#2cffffff"
                                Text { anchors.centerIn: parent; text: "+10s"; font.pixelSize: 10; font.weight: Font.Bold; color: Kirigami.Theme.textColor }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.sendPost("/api/media/seek/" + Math.min(Math.round(root.media.length || 9999), Math.round((root.media.position || 0) + 10))) }
                            }
                            Item { Layout.fillWidth: true }
                        }

                        RowLayout {
                            Layout.fillWidth: true; spacing: 8
                            Item { Layout.fillWidth: true }
                            Rectangle {
                                width: 30; height: 24; radius: 12; color: "#18ffffff"; border.width: 1; border.color: "#28ffffff"
                                Text { anchors.centerIn: parent; text: "🔉"; font.pixelSize: 12; color: Kirigami.Theme.textColor }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.sendPost("/api/control/volume-step/down") }
                            }
                            Text { text: "Ses (kapak üstünde tekerlek)"; font.pixelSize: 10; opacity: 0.55; color: Kirigami.Theme.textColor }
                            Rectangle {
                                width: 30; height: 24; radius: 12; color: "#18ffffff"; border.width: 1; border.color: "#28ffffff"
                                Text { anchors.centerIn: parent; text: "🔊"; font.pixelSize: 12; color: Kirigami.Theme.textColor }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.sendPost("/api/control/volume-step/up") }
                            }
                            Item { Layout.fillWidth: true }
                        }
                    }
                }
            }

            // Alt Now Bar animasyonlu gösterge + tarih satırı
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 12

                // Samsung Now Bar morphing nokta göstergesi
                Row {
                    spacing: 5
                    Repeater {
                        model: root.tabOrder
                        delegate: Rectangle {
                            readonly property bool isCur: root.activeTab === modelData
                            width: isCur ? 22 : 6
                            height: 6
                            radius: 3
                            color: isCur ? Kirigami.Theme.highlightColor : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.25)

                            Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutBack; easing.overshoot: 0.8 } }
                            Behavior on color { ColorAnimation { duration: 200 } }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.showNormalTab(modelData)
                            }
                        }
                    }
                }

                Text {
                    text: root.daysTrFull[root.now.getDay()] + ", " + root.now.getDate() + " " + root.monthsTr[root.now.getMonth()] + " " + root.now.getFullYear() + "  ·  yılın " + root.dayOfYear(root.now) + ". günü"
                    font.pixelSize: 10
                    opacity: 0.65
                    color: Kirigami.Theme.textColor
                }
            }
        }

        // İmlecin SAĞINDA açılan / güne tıklanınca sabitlenip tıklanabilen Takvim Gün Pop-Up Kartı
        Rectangle {
            id: cursorEventPopup
            readonly property bool pinned: root.activeTab === 0 && root.calSelectedDate !== ""
            readonly property string activeKey: pinned ? root.calSelectedDate : calGrid.hoveredDateKey
            readonly property var popEvents: root.eventsForDate(activeKey)
            readonly property bool showPop: root.activeTab === 0 && (pinned || (calGrid.hovered && calGrid.hoveredDateKey !== ""))
            readonly property point mappedPt: calGrid.mapToItem(popupRoot, calGrid.hoverX, calGrid.hoverY)
            readonly property point pinnedPt: calGrid.mapToItem(popupRoot, calGrid.width + 10, 12)
            visible: opacity > 0.02
            opacity: showPop ? 1.0 : 0.0
            z: 999
            width: 220
            height: popCol2.implicitHeight + 14
            x: pinned
                ? Math.min(popupRoot.width - width - 8, pinnedPt.x)
                : Math.min(popupRoot.width - width - 8, mappedPt.x + 20)
            y: pinned
                ? Math.max(8, Math.min(popupRoot.height - height - 8, pinnedPt.y))
                : Math.max(8, Math.min(popupRoot.height - height - 8, mappedPt.y - height * 0.5))
            radius: 10
            color: Qt.rgba(0.08, 0.10, 0.14, 0.96)
            border.width: 1
            border.color: popEvents.length > 0 ? Kirigami.Theme.highlightColor : Qt.rgba(1, 1, 1, 0.22)

            Behavior on opacity { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
            Behavior on x { NumberAnimation { duration: 70; easing.type: Easing.OutCubic } }
            Behavior on y { NumberAnimation { duration: 70; easing.type: Easing.OutCubic } }

            ColumnLayout {
                id: popCol2
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 7
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text {
                        Layout.fillWidth: true
                        text: cursorEventPopup.activeKey.length >= 10
                            ? ("📅 " + cursorEventPopup.activeKey.slice(8, 10) + " " + root.monthsTr[Math.max(0, parseInt(cursorEventPopup.activeKey.slice(5, 7), 10) - 1)])
                            : ""
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        color: Kirigami.Theme.highlightColor
                    }
                    Rectangle {
                        visible: cursorEventPopup.pinned
                        width: 16; height: 16; radius: 8
                        color: closePopMa.containsMouse ? "#33ffffff" : "#18ffffff"
                        Text { anchors.centerIn: parent; text: "×"; font.pixelSize: 11; font.weight: Font.Bold; color: "#e2e8f0" }
                        MouseArea {
                            id: closePopMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.calSelectedDate = ""
                        }
                    }
                }

                Repeater {
                    model: cursorEventPopup.popEvents
                    delegate: Rectangle {
                        readonly property bool isDone: !!modelData.done
                        readonly property string cleanTitle: (modelData.title || "").indexOf("✅ ") === 0
                            ? (modelData.title || "").slice(2)
                            : (modelData.title || "")
                        Layout.fillWidth: true
                        implicitHeight: popEvRow.implicitHeight + 6
                        radius: 6
                        color: popEvMa.containsMouse ? "#24ffffff" : "#10ffffff"
                        border.width: 1
                        border.color: isDone ? "#444ade80" : "transparent"

                        MouseArea {
                            id: popEvMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleCalendarDone(modelData)
                        }

                        RowLayout {
                            id: popEvRow
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 5
                            anchors.rightMargin: 5
                            spacing: 5

                            Rectangle {
                                width: 15; height: 15; radius: 4
                                color: isDone ? "#4ade80" : (popEvMa.containsMouse ? "#28ffffff" : "#14ffffff")
                                border.width: 1.2
                                border.color: isDone ? "#4ade80" : (popEvMa.containsMouse ? Kirigami.Theme.highlightColor : "#66ffffff")
                                Text {
                                    anchors.centerIn: parent
                                    visible: isDone
                                    text: "✓"
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                    color: "#0b1410"
                                }
                            }
                            Text {
                                text: modelData.time
                                font.pixelSize: 9
                                font.weight: Font.Bold
                                opacity: isDone ? 0.55 : 1.0
                                color: "#e2e8f0"
                            }
                            Text {
                                Layout.fillWidth: true
                                text: cleanTitle
                                font.pixelSize: 10
                                font.strikeout: isDone
                                opacity: isDone ? 0.55 : 1.0
                                color: "#ffffff"
                                wrapMode: Text.WordWrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }
                        }
                    }
                }

                Text {
                    visible: cursorEventPopup.popEvents.length === 0
                    text: "Etkinlik yok"
                    font.pixelSize: 9
                    color: "#cbd5e1"
                    opacity: 0.7
                }

                Text {
                    visible: !cursorEventPopup.pinned && cursorEventPopup.popEvents.length > 0
                    text: "İşaretlemek için güne tıkla"
                    font.pixelSize: 8
                    color: Kirigami.Theme.highlightColor
                    opacity: 0.75
                }
            }
        }
    }
}
