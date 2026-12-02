import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Mpris
import Quickshell.Services.Notifications
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray

ShellRoot {
    id: shell
    property var shellRoot: shell
    readonly property var trayTracker: SystemTray.items
    property string home: Quickshell.env("HOME") || ""

    property var rawTheme: ({
        bg: "#121316", surface: "#232426", hover: "#2d2e31",
        text: "#efedf1", muted: "#c4c6cf", accent: "#afc7f4",
        on_accent: "#062448", border: "#6a6c74", error: "#ffb4ab"
    })
    property var prefs: ({
        language: "ru", workspaces: 2, clock_date: true,
        panel_size: "medium", widget_size: "medium", position: "top",
        show_desktop_player: true,
        groups: {
            left: ["niri/workspaces", "cpu", "memory"],
            center: ["custom/clock-center", "custom/recording", "custom/media-toggle", "custom/media"],
            right: ["tray", "custom/language", "custom/bluetooth", "pulseaudio", "custom/power"]
        },
        shortcuts: []
    })

    property var iconMap: ({})

    property Theme theme: Theme {
        raw: shell.rawTheme
        prefs: shell.prefs
        icons: shell.iconMap
    }

    property var data: ({
        cpu: 0, temp: null, mem: 0, mem_gb: "0.0 GB",
        net: "0 B/s", down: "0", up: "0",
        disk: "0 B/s", read: "0", write: "0",
        uptime: "0m", recording: false,
        network: { kind: "off", signal: 0, iface: "" },
        backlight: null,
        hist: { cpu: [], mem: [], net: [], disk: [] }
    })

    property var rawWorkspaces: []
    property var workspaces: {
        let res = [];
        for (let i = 0; i < rawWorkspaces.length; i++) {
            let ws = rawWorkspaces[i];
            if (ws && ws.name) {
                res.push({
                    name: String(ws.name),
                    active: Boolean(ws.is_active),
                    occupied: ws.active_window_id !== null && ws.active_window_id !== undefined
                });
            }
        }
        return res;
    }
    property var layoutNames: ["English (US)", "Russian"]
    property int layoutIdx: 0
    property string layout: {
        let current = layoutNames[layoutIdx] || "";
        if (current.toLowerCase().includes("rus")) return "RU";
        if (current.toLowerCase().includes("ukr")) return "UA";
        return "EN";
    }
    property bool inOverview: false
    property bool recording: Boolean(data.recording)
    property bool dnd: false
    property bool showNotices: false
    property bool showControls: false
    property bool showMedia: false
    readonly property bool anyPopupOpen: showNotices || showControls || showMedia
    property var activeToasts: []
    readonly property int unreadCount: notices.trackedNotifications.values.length

    property var player: {
        let list = Mpris.players.values;
        for (let i = 0; i < list.length; i++) {
            if (list[i].playbackState === MprisPlaybackState.Playing)
                return list[i];
        }
        return list.length > 0 ? list[0] : null;
    }

    property int calMonthOffset: 0
    property string clock: clockText()

    function parseFile(view, fallback) {
        try {
            let txt = view.text();
            return txt ? JSON.parse(txt) : fallback;
        } catch (err) {
            return fallback;
        }
    }

    function clockText() {
        let loc = Qt.locale(prefs.language === "en" ? "en_US" : "ru_RU");
        return loc.toString(new Date(), prefs.clock_date ? "ddd, d MMM · hh:mm" : "hh:mm");
    }

    function closePopups() {
        showNotices = false;
        showControls = false;
        showMedia = false;
    }

    function togglePopup(kind) {
        let next = (kind === "notices" && !showNotices) ||
                   (kind === "controls" && !showControls) ||
                   (kind === "media" && !showMedia);
        closePopups();
        if (next) {
            if (kind === "notices") {
                calMonthOffset = 0;
                showNotices = true;
            } else if (kind === "controls") {
                showControls = true;
            } else if (kind === "media") {
                showMedia = true;
            }
        }
    }

    function removeToast(notif) {
        let filtered = [];
        for (let i = 0; i < activeToasts.length; i++) {
            if (activeToasts[i] !== notif)
                filtered.push(activeToasts[i]);
        }
        activeToasts = filtered;
        if (notif && notif.transient)
            notif.dismiss();
    }

    function calendarCells(offset) {
        let now = new Date();
        let view = new Date(now.getFullYear(), now.getMonth() + offset, 1);
        let year = view.getFullYear();
        let month = view.getMonth();
        let firstWeekday = (view.getDay() + 6) % 7;
        let daysInMonth = new Date(year, month + 1, 0).getDate();
        let cells = [];
        for (let i = 0; i < firstWeekday; i++)
            cells.push({ day: "", today: false });
        for (let d = 1; d <= daysInMonth; d++) {
            let isToday = (year === now.getFullYear() && month === now.getMonth() && d === now.getDate());
            cells.push({ day: String(d), today: isToday });
        }
        return cells;
    }

    function calendarHeader(offset) {
        let now = new Date();
        let view = new Date(now.getFullYear(), now.getMonth() + offset, 1);
        let loc = Qt.locale(prefs.language === "en" ? "en_US" : "ru_RU");
        let title = loc.standaloneMonthName(view.getMonth()) + " " + view.getFullYear();
        return title.charAt(0).toUpperCase() + title.slice(1);
    }

    PwObjectTracker {
        objects: {
            let arr = [];
            if (Pipewire.defaultAudioSink) arr.push(Pipewire.defaultAudioSink);
            if (Pipewire.defaultAudioSource) arr.push(Pipewire.defaultAudioSource);
            return arr;
        }
    }

    FileView {
        id: themeFile
        path: shell.home + "/.config/sweet-dots/theme.json"
        blockLoading: true
        watchChanges: true
        Component.onCompleted: shell.rawTheme = shell.parseFile(themeFile, shell.rawTheme)
        onLoaded: shell.rawTheme = shell.parseFile(themeFile, shell.rawTheme)
        onFileChanged: reload()
    }

    FileView {
        id: iconFile
        path: shell.home + "/.local/share/sweet-dots/icons.json"
        blockLoading: true
        watchChanges: true
        Component.onCompleted: shell.iconMap = shell.parseFile(iconFile, shell.iconMap)
        onLoaded: shell.iconMap = shell.parseFile(iconFile, shell.iconMap)
        onFileChanged: reload()
    }

    FileView {
        id: settingsFile
        path: shell.home + "/.config/sweet-dots/settings.json"
        blockLoading: true
        watchChanges: true
        Component.onCompleted: shell.prefs = shell.parseFile(settingsFile, shell.prefs)
        onLoaded: {
            shell.prefs = shell.parseFile(settingsFile, shell.prefs);
            shell.clock = shell.clockText();
        }
        onFileChanged: reload()
    }

    Process {
        id: feed
        command: ["python3", shell.home + "/.config/niri/scripts/shell-data.py"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                try { shell.data = JSON.parse(line); } catch (e) {}
            }
        }
        onRunningChanged: if (!running) feedRetry.start()
    }

    Timer {
        id: feedRetry
        interval: 2000
        onTriggered: feed.running = true
    }

    Process {
        id: niriStream
        command: ["niri", "msg", "--json", "event-stream"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                try {
                    let ev = JSON.parse(line);
                    if (ev.WorkspacesChanged) {
                        shell.rawWorkspaces = ev.WorkspacesChanged.workspaces || [];
                    } else if (ev.WorkspaceActivated) {
                        let id = ev.WorkspaceActivated.id;
                        let focused = ev.WorkspaceActivated.focused;
                        let copy = shell.rawWorkspaces.slice();
                        let target = null;
                        for (let i = 0; i < copy.length; i++) {
                            if (copy[i].id === id) target = copy[i];
                        }
                        for (let i = 0; i < copy.length; i++) {
                            let item = Object.assign({}, copy[i]);
                            if (target && item.output === target.output)
                                item.is_active = (item.id === id);
                            if (focused)
                                item.is_focused = (item.id === id);
                            copy[i] = item;
                        }
                        shell.rawWorkspaces = copy;
                    } else if (ev.WorkspaceActiveWindowChanged) {
                        let wid = ev.WorkspaceActiveWindowChanged.workspace_id;
                        let act = ev.WorkspaceActiveWindowChanged.active_window_id;
                        let copy = shell.rawWorkspaces.slice();
                        for (let i = 0; i < copy.length; i++) {
                            if (copy[i].id === wid) {
                                let item = Object.assign({}, copy[i]);
                                item.active_window_id = act;
                                copy[i] = item;
                            }
                        }
                        shell.rawWorkspaces = copy;
                    } else if (ev.KeyboardLayoutsChanged) {
                        let kl = ev.KeyboardLayoutsChanged.keyboard_layouts;
                        shell.layoutNames = kl.names || ["EN"];
                        shell.layoutIdx = kl.current_idx || 0;
                    } else if (ev.KeyboardLayoutSwitched) {
                        shell.layoutIdx = ev.KeyboardLayoutSwitched.idx || 0;
                    } else if (ev.OverviewOpenedOrClosed) {
                        shell.inOverview = Boolean(ev.OverviewOpenedOrClosed.is_open);
                        if (shell.inOverview) shell.closePopups();
                    }
                } catch (e) {}
            }
        }
        onRunningChanged: if (!running) niriRetry.start()
    }

    Timer {
        id: niriRetry
        interval: 2000
        onTriggered: niriStream.running = true
    }

    Timer {
        interval: 1000
        repeat: true
        running: true
        onTriggered: shell.clock = shell.clockText()
    }

    NotificationServer {
        id: notices
        actionsSupported: true
        bodySupported: true
        bodyMarkupSupported: false
        imageSupported: true
        keepOnReload: true
        onNotification: notification => {
            notification.tracked = true;
            notification.closed.connect(() => shell.removeToast(notification));
            if (!shell.dnd && !shell.showNotices && !notification.lastGeneration) {
                let next = [notification];
                for (let i = 0; i < shell.activeToasts.length && next.length < 3; i++)
                    next.push(shell.activeToasts[i]);
                shell.activeToasts = next;
            }
        }
    }

    IpcHandler {
        target: "notifications"
        function toggle(): bool {
            shell.togglePopup("notices");
            return shell.showNotices;
        }
        function clear(): int {
            let items = notices.trackedNotifications.values.slice();
            for (let i = 0; i < items.length; i++)
                items[i].dismiss();
            return items.length;
        }
    }

    IpcHandler {
        target: "controls"
        function toggle(): bool {
            shell.togglePopup("controls");
            return shell.showControls;
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: bar
            required property var modelData
            screen: modelData
            anchors {
                top: shellRoot.prefs.position !== "bottom"
                bottom: shellRoot.prefs.position === "bottom"
                left: true
                right: true
            }
            implicitHeight: shellRoot.theme.barWindowHeight
            exclusiveZone: shellRoot.theme.barWindowHeight
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "sweet-dots-bar"

            ChromeBox {
                id: barStrip
                theme: shellRoot.theme
                cornerRadius: shellRoot.theme.barRadius
                topColor: shellRoot.theme.barTop
                bottomColor: shellRoot.theme.barBottom
                strokeColor: shellRoot.theme.subtleBorder
                anchors {
                    fill: parent
                    leftMargin: shellRoot.theme.barMarginX
                    rightMargin: shellRoot.theme.barMarginX
                    topMargin: shellRoot.theme.barMarginY
                    bottomMargin: shellRoot.theme.barMarginY
                }

                BarGroup {
                    shell: shellRoot
                    barWindow: bar
                    modules: (shellRoot.prefs.groups && shellRoot.prefs.groups.left) ? shellRoot.prefs.groups.left : []
                    anchors {
                        left: parent.left
                        leftMargin: shellRoot.theme.barPad
                        verticalCenter: parent.verticalCenter
                    }
                }

                BarGroup {
                    shell: shellRoot
                    barWindow: bar
                    modules: (shellRoot.prefs.groups && shellRoot.prefs.groups.center) ? shellRoot.prefs.groups.center : []
                    anchors.centerIn: parent
                }

                BarGroup {
                    shell: shellRoot
                    barWindow: bar
                    modules: (shellRoot.prefs.groups && shellRoot.prefs.groups.right) ? shellRoot.prefs.groups.right : []
                    anchors {
                        right: parent.right
                        rightMargin: shellRoot.theme.barPad
                        verticalCenter: parent.verticalCenter
                    }
                }
            }
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            required property var modelData
            screen: modelData
            anchors { right: true; bottom: true }
            margins {
                right: 16
                bottom: shellRoot.prefs.position === "bottom" ? shellRoot.theme.barWindowHeight + 12 : 16
            }
            implicitWidth: desktopStack.width
            implicitHeight: desktopStack.implicitHeight
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.namespace: "sweet-dots-desktop"

            DesktopWidgets {
                id: desktopStack
                shell: shellRoot
            }
        }
    }

    PanelWindow {
        visible: shell.anyPopupOpen
        anchors { top: true; bottom: true; left: true; right: true }
        margins {
            top: shell.prefs.position !== "bottom" ? shell.theme.barWindowHeight : 0
            bottom: shell.prefs.position === "bottom" ? shell.theme.barWindowHeight : 0
        }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        focusable: true
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: shell.anyPopupOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        WlrLayershell.namespace: "sweet-dots-backdrop"

        Item {
            anchors.fill: parent
            focus: shell.anyPopupOpen
            Keys.onEscapePressed: shell.closePopups()

            MouseArea {
                anchors.fill: parent
                onClicked: shell.closePopups()
            }
        }
    }

    PopupPanel {
        id: noticesPopup
        shell: shell.shellRoot
        open: shell.showNotices
        side: "center"
        namespace: "sweet-dots-notifications"
        implicitWidth: noticesBox.width
        implicitHeight: noticesBox.height

        ChromeBox {
            id: noticesBox
            theme: shell.theme
            width: 460
            implicitHeight: noticesCol.implicitHeight + shell.theme.pad * 2
            height: Math.min(660, implicitHeight)

            Column {
                id: noticesCol
                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    margins: shell.theme.pad
                }
                spacing: 12

                CardHeader {
                    width: parent.width
                    theme: shell.theme
                    icon: "calendar"
                    title: shell.calendarHeader(shell.calMonthOffset)

                    Repeater {
                        model: [{ icon: "chevron-left", step: -1 }, { icon: "chevron-right", step: 1 }]

                        Rectangle {
                            id: navBtn
                            required property var modelData
                            width: 28
                            height: 26
                            radius: Math.max(4, shell.theme.tileRadius - 4)
                            color: navHover.containsMouse ? shell.theme.chipHover : shell.theme.chipBg

                            Behavior on color { ColorAnimation { duration: shell.theme.hoverMs } }

                            Icon {
                                anchors.centerIn: parent
                                theme: shell.theme
                                name: navBtn.modelData.icon
                                size: 15
                                color: shell.theme.muted
                            }

                            MouseArea {
                                id: navHover
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: shell.calMonthOffset += navBtn.modelData.step
                            }
                        }
                    }
                }

                Rectangle {
                    width: parent.width
                    implicitHeight: calGrid.implicitHeight + 20
                    height: implicitHeight
                    radius: shell.theme.tileRadius
                    color: shell.theme.tileBg
                    border.width: 1
                    border.color: shell.theme.subtleBorder

                    Grid {
                        id: calGrid
                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parent.top
                            margins: 10
                        }
                        columns: 7
                        rowSpacing: 4

                        Repeater {
                            model: shell.prefs.language === "en"
                                   ? ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
                                   : ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"]

                            Text {
                                required property string modelData
                                width: calGrid.width / 7
                                horizontalAlignment: Text.AlignHCenter
                                text: modelData
                                color: shell.theme.muted
                                opacity: 0.75
                                font { family: shell.theme.fontUi; pixelSize: 11; weight: Font.DemiBold }
                            }
                        }

                        Repeater {
                            model: shell.calendarCells(shell.calMonthOffset)

                            Item {
                                required property var modelData
                                width: calGrid.width / 7
                                height: 28

                                Rectangle {
                                    width: 26
                                    height: 24
                                    radius: Math.max(4, shell.theme.tileRadius - 4)
                                    anchors.centerIn: parent
                                    color: modelData.today ? shell.theme.accent : "transparent"

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.day
                                        color: modelData.today ? shell.theme.on_accent : shell.theme.text
                                        font {
                                            family: shell.theme.fontUi
                                            pixelSize: 12
                                            weight: modelData.today ? Font.Bold : Font.Normal
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                CardHeader {
                    width: parent.width
                    theme: shell.theme
                    icon: shell.dnd ? "bell-off" : "bell"
                    title: shell.prefs.language === "en" ? "Notifications" : "Уведомления"

                    Rectangle {
                        id: dndBtn
                        width: dndLabel.implicitWidth + 20
                        height: 26
                        radius: Math.max(4, shell.theme.tileRadius - 4)
                        color: shell.dnd ? shell.theme.accent : (dndHover.containsMouse ? shell.theme.chipHover : shell.theme.chipBg)

                        Behavior on color { ColorAnimation { duration: shell.theme.hoverMs } }

                        Text {
                            id: dndLabel
                            anchors.centerIn: parent
                            text: shell.prefs.language === "en" ? "Silent" : "Тихо"
                            color: shell.dnd ? shell.theme.on_accent : shell.theme.text
                            font { family: shell.theme.fontUi; pixelSize: 11; weight: Font.DemiBold }
                        }

                        MouseArea {
                            id: dndHover
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: shell.dnd = !shell.dnd
                        }
                    }

                    Rectangle {
                        id: clearBtn
                        width: clearLabel.implicitWidth + 20
                        height: 26
                        radius: Math.max(4, shell.theme.tileRadius - 4)
                        opacity: shell.unreadCount > 0 ? 1.0 : 0.45
                        color: clearHover.containsMouse && shell.unreadCount > 0 ? shell.theme.accent : shell.theme.chipBg

                        Behavior on color { ColorAnimation { duration: shell.theme.hoverMs } }

                        Text {
                            id: clearLabel
                            anchors.centerIn: parent
                            text: shell.prefs.language === "en" ? "Clear" : "Очистить"
                            color: clearHover.containsMouse && shell.unreadCount > 0 ? shell.theme.on_accent : shell.theme.text
                            font { family: shell.theme.fontUi; pixelSize: 11; weight: Font.DemiBold }
                        }

                        MouseArea {
                            id: clearHover
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: shell.unreadCount > 0
                            onClicked: {
                                let items = notices.trackedNotifications.values.slice();
                                for (let i = 0; i < items.length; i++)
                                    items[i].dismiss();
                            }
                        }
                    }
                }

                Flickable {
                    width: parent.width
                    height: Math.min(330, Math.max(54, notifList.implicitHeight))
                    contentHeight: notifList.implicitHeight
                    clip: true

                    Column {
                        id: notifList
                        width: parent.width
                        spacing: 8

                        Rectangle {
                            visible: shell.unreadCount === 0
                            width: parent.width
                            height: 54
                            radius: shell.theme.tileRadius
                            color: shell.theme.tileBg

                            Text {
                                anchors.centerIn: parent
                                text: shell.prefs.language === "en" ? "No new notifications" : "Новых уведомлений нет"
                                color: shell.theme.muted
                                font { family: shell.theme.fontUi; pixelSize: 12 }
                            }
                        }

                        Repeater {
                            model: notices.trackedNotifications

                            NotificationCard {
                                required property var modelData
                                width: notifList.width
                                theme: shell.theme
                                notification: modelData
                                isToast: false
                            }
                        }
                    }
                }
            }
        }
    }

    PopupPanel {
        shell: shell.shellRoot
        open: shell.showControls
        side: "right"
        namespace: "sweet-dots-controls"
        implicitWidth: controlPanel.width
        implicitHeight: controlPanel.implicitHeight

        ControlCenter {
            id: controlPanel
            theme: shell.theme
            shell: shell.shellRoot
        }
    }

    PopupPanel {
        shell: shell.shellRoot
        open: shell.showMedia && shell.player !== null
        side: "center"
        namespace: "sweet-dots-media"
        implicitWidth: popupPlayer.width
        implicitHeight: popupPlayer.implicitHeight

        PlayerCard {
            id: popupPlayer
            theme: shell.theme
            player: shell.player
            shellPrefsLanguage: shell.prefs.language || "ru"
        }
    }

    PanelWindow {
        visible: shell.activeToasts.length > 0 && !shell.anyPopupOpen && !shell.dnd
        anchors {
            top: shell.prefs.position !== "bottom"
            bottom: shell.prefs.position === "bottom"
            right: true
        }
        margins {
            top: shell.prefs.position !== "bottom" ? shell.theme.barWindowHeight + 6 : 0
            bottom: shell.prefs.position === "bottom" ? shell.theme.barWindowHeight + 6 : 0
            right: 12
        }
        exclusionMode: ExclusionMode.Ignore
        implicitWidth: 380
        implicitHeight: Math.max(1, toastColumn.implicitHeight)
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "sweet-dots-toast"

        Column {
            id: toastColumn
            width: 380
            spacing: 8

            Repeater {
                model: shell.activeToasts

                Item {
                    id: toastSlot
                    required property var modelData
                    property bool ready: false
                    property bool leaving: false
                    property real appear: leaving ? 0 : (ready ? 1 : 0)
                    width: 380
                    implicitHeight: toastCard.implicitHeight
                    height: implicitHeight

                    Behavior on appear {
                        NumberAnimation {
                            duration: toastSlot.leaving ? shell.theme.closeMs : shell.theme.openMs
                            easing.type: toastSlot.leaving ? Easing.InCubic : Easing.OutCubic
                        }
                    }

                    function leave() {
                        if (leaving) return;
                        leaving = true;
                        exitTimer.start();
                    }

                    Component.onCompleted: ready = true

                    Timer {
                        interval: (toastSlot.modelData && toastSlot.modelData.expireTimeout > 0)
                                  ? Math.min(15000, toastSlot.modelData.expireTimeout * 1000)
                                  : shell.theme.toastSeconds * 1000
                        running: true
                        onTriggered: toastSlot.leave()
                    }

                    Timer {
                        id: exitTimer
                        interval: shell.theme.closeMs + 30
                        onTriggered: shell.removeToast(toastSlot.modelData)
                    }

                    NotificationCard {
                        id: toastCard
                        width: parent.width
                        theme: shell.theme
                        notification: toastSlot.modelData
                        isToast: true
                        opacity: toastSlot.appear
                        scale: 0.94 + 0.06 * toastSlot.appear
                        transformOrigin: Item.TopRight
                        transform: Translate { x: (1 - toastSlot.appear) * 46 }
                        onClosed: toastSlot.leave()
                    }
                }
            }
        }
    }
}
