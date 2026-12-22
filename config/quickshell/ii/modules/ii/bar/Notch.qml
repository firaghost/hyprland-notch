pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import Quickshell.Wayland
import Quickshell.Widgets

// Small black notch that grows into music, notifications, volume, brightness and charging.
// Sizes and timing follow Boring Notch (github.com/TheBoredTeam/boring.notch)
PanelWindow {
    id: root
    required property var barScreen
    readonly property var player: MprisController.activePlayer
    readonly property bool focused: barScreen?.name === Hyprland.focusedMonitor?.name
    // Any fullscreen window on this screen counts, focused or not: players such as VLC focus their own floating controls
    readonly property bool fullscreen: Hyprland.monitorFor(barScreen)?.activeWorkspace?.toplevels.values.some(window => window.wayland?.fullscreen) ?? false
    // Slides up out of the screen, whole, while something is fullscreen, and back down after: 0 in place, 1 gone
    property real tuck: fullscreen && !open ? 1 : 0
    readonly property real tuckedY: -Math.round(tuck * (closedHeight + 14))
    Behavior on tuck {
        NumberAnimation { duration: 480; easing.type: Easing.InOutCubic }
    }

    readonly property real closedHeight: 34
    // One thing fills the closed notch, the rest sits beside it in small bubbles, as on an iPhone
    readonly property string main: Buddy.request ? "buddy" : FocusMode.running ? "focus" : MprisController.isPlaying ? "music" : ScreenTools.recording ? "recording" : FocusMode.started ? "focus" : player && !rested ? "music" : Buddy.active ? "buddy" : ""
    property bool rested: false // Paused for a while
    readonly property var extras: [
        MprisController.isPlaying ? "music" : "",
        FocusMode.started ? "focus" : "",
        ScreenTools.recording ? "recording" : "",
        Privacy.micActive ? "mic" : "" // Claude shows in the pet, not a bubble
    ].filter(activity => activity !== "" && activity !== main)
    readonly property real closedWidth: main === "buddy" ? 400 : main === "focus" ? 300 : main === "recording" ? 210 : main !== "music" ? 185 : musicWidth
    // Sized to the song: snug round a short title, full width once there are lyrics to sing,
    // and it stays that way for the whole song (only a new title or lyrics arriving change it)
    readonly property real musicWidth: Lyrics.available ? Math.min(520, (barScreen?.width ?? 1920) / 4) : Math.max(260, Math.min(520, songTitle.implicitWidth + 160))
    readonly property real maxWidth: 700

    property bool mediaPeek: false // By hovering; a click keeps it open
    readonly property var trayItems: SystemTray.items // Being used here keeps the tray there for apps that start while the notch is closed
    property var trayMenu: null // Keeps the notch open while one of its menus is
    readonly property bool showHud: focused && GlobalStates.osdVolumeOpen
    // Important messages drip out of the notch as a drop; everything else goes quietly to the centre
    readonly property var messages: Notifications.popupList.filter(n => n.urgency === "critical" || n.isChat || n.canReply || /telegram|whatsapp|signal|discord|slack|teams|element|thunderbird|evolution|geary|mail|call/i.test(`${n.appName} ${n.desktopEntry}`))
    property bool notesOpen: false // The drop was clicked: the full messages, with reply
    readonly property int popups: Notifications.popupList.length
    onPopupsChanged: if (popups === 0) notesOpen = false
    readonly property bool dropShown: focused && messages.length > 0 && !open && !fullscreen && !GlobalStates.sidebarRightOpen
    readonly property bool showNotifications: focused && notesOpen && popups > 0 && !GlobalStates.sidebarRightOpen
    readonly property bool showMedia: (Buddy.request !== null && !fullscreen) || focused && (GlobalStates.mediaControlsOpen || mediaPeek || drop.containsDrag || trayMenu !== null)
    readonly property bool open: showMedia || showHud || showNotifications

    Timer {
        id: openDelay
        interval: 300
        onTriggered: {
            if (root.open) return;
            GlobalStates.notchPage = ({ "": root.player ? "music" : "today", "recording": "shelf" })[root.main] ?? root.main;
            root.mediaPeek = true;
        }
    }
    Timer {
        id: closeDelay
        interval: 100
        onTriggered: root.mediaPeek = false
    }
    Timer { // Opened by itself: closes again unless the pointer is there
        id: glance
        onTriggered: if (!hover.hovered) root.mediaPeek = false
        function show(page, time) {
            if (root.fullscreen) return; // Never over a film
            GlobalStates.notchPage = page;
            root.mediaPeek = true;
            interval = time;
            restart();
        }
    }
    Connections {
        target: Buddy
        function onRequestChanged() {
            if (Buddy.request) GlobalStates.notchPage = "buddy";
        }
    }
    Connections {
        target: FocusMode
        function onRoundFinished() {
            if (root.focused) glance.show("focus", 8000);
        }
    }
    HyprlandFocusGrab {
        active: root.trayMenu !== null
        windows: [root, root.trayMenu]
        onCleared: root.trayMenu?.close()
    }

    screen: barScreen ?? null
    visible: tuck < 1
    color: "transparent"
    WlrLayershell.namespace: "quickshell:notch"
    WlrLayershell.layer: WlrLayer.Overlay
    exclusionMode: ExclusionMode.Ignore
    anchors.top: true
    implicitWidth: maxWidth + 40
    implicitHeight: 760 // Never changes: resizing the window in mid-motion shows as a jump
    mask: Region {
        item: shape
        Region {
            item: bubbles
        }
        Region {
            item: droplet
        }
        Region {
            item: pet
        }
    }

    // The keyboard is only taken while a reply is being written
    readonly property bool replying: showNotifications && Notifications.replyingId !== -1
    // Takes the keyboard only for typing, and gives it back while the buddy waits
    WlrLayershell.keyboardFocus: replying || (showMedia && ((GlobalStates.notchPage === "focus" && !FocusMode.running) || (GlobalStates.notchPage === "buddy" && !Buddy.busy && !Buddy.hearing))) ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    readonly property bool dismissable: replying || (focused && GlobalStates.mediaControlsOpen)
    // A click anywhere else closes it. Its own grab, holding only the notch, never changes while it is
    // open: the shared one swaps its windows as keyboard focus moves, and each swap reads as a click outside
    HyprlandFocusGrab {
        windows: [root]
        active: root.dismissable
        onCleared: {
            GlobalStates.mediaControlsOpen = false;
            Notifications.stopReplying();
        }
    }

    Rectangle {
        id: shape
        readonly property real bulge: hover.hovered && !root.open ? 1 : 0 // Swells a little under the pointer
        readonly property real targetWidth: (root.showMedia ? root.maxWidth : root.showNotifications ? 500 : root.showHud ? 420 : root.closedWidth) + bulge * 10
        readonly property real targetHeight: (root.open ? sections.implicitHeight + 18 : root.closedHeight) + bulge * 3
        // The open width, kept while closing so the page does not reflow as it goes
        property real openWidth: root.maxWidth
        onTargetWidthChanged: if (root.open) openWidth = targetWidth
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.tuckedY
        // Apple-style springs (boring.notch's values): a soft settle opening, no bounce closing
        NotchSpring {
            id: wide
            target: shape.targetWidth
            response: root.open ? 0.4 : 0.34
            dampingFraction: root.open ? 0.86 : 1
        }
        NotchSpring {
            id: tall
            target: shape.targetHeight
            response: root.open ? 0.4 : 0.34
            dampingFraction: root.open ? 0.86 : 1
        }
        // Whole pixels: fractional sizes make the edges and the text shimmer as they move
        width: Math.round(wide.value)
        height: Math.round(tall.value)
        clip: true
        color: Appearance.colors.colNotch
        bottomLeftRadius: Math.min(24, 14 + Math.max(0, height - root.closedHeight) / 4)
        bottomRightRadius: bottomLeftRadius


        NotchArt {
            anchors.fill: parent
            bottomLeftRadius: shape.bottomLeftRadius
            bottomRightRadius: shape.bottomLeftRadius
            shown: root.showMedia && GlobalStates.notchPage === "music"
        }

        HoverHandler {
            id: hover
            onHoveredChanged: {
                if (hovered) {
                    closeDelay.stop();
                    openDelay.restart();
                } else {
                    openDelay.stop();
                    closeDelay.restart();
                }
            }
        }
        MouseArea { // Click keeps the player open
            anchors.fill: parent
            enabled: !root.showHud && !root.showNotifications
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
            onClicked: event => {
                if (event.button === Qt.MiddleButton) MprisController.togglePlaying();
                else if (event.button === Qt.RightButton) MprisController.next();
                else if (GlobalStates.mediaControlsOpen) {
                    GlobalStates.mediaControlsOpen = false;
                    root.mediaPeek = false;
                } else GlobalStates.mediaControlsOpen = true;
            }
        }

        DropArea { // Files dragged onto the notch go on the shelf
            id: drop
            anchors.fill: parent
            keys: ["text/uri-list"]
            onEntered: GlobalStates.notchPage = "shelf"
            onDropped: event => {
                const files = event.urls.map(url => `${url}`).filter(url => url.startsWith("file://"));
                const shelf = Persistent.states.shelf;
                shelf.files = [...files, ...shelf.files.filter(f => !files.includes(f))];
                event.accept(Qt.CopyAction);
                glance.show("shelf", 2500);
            }
        }
        Timer { // Runs a screen tool once the notch is out of the picture
            id: afterClose
            property var action
            interval: 450
            onTriggered: action()
        }

        RowLayout { // Closed and focusing: the task and the time left
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                leftMargin: 9
                rightMargin: 15
            }
            height: root.closedHeight
            spacing: 9
            visible: opacity > 0
            opacity: !root.open && root.main === "focus" ? 1 : 0
            Behavior on opacity {
                NumberAnimation { duration: root.open ? 60 : 220 }
            }
            CircularProgress {
                implicitSize: 22
                lineWidth: 3
                enableAnimation: false
                value: FocusMode.left
                colPrimary: FocusMode.accent
                colSecondary: Appearance.colors.colLayer2
            }
            StyledText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: Font.Medium
                color: Appearance.colors.colOnLayer1
                text: FocusMode.paused ? Translation.tr("Paused") : FocusMode.onBreak ? Translation.tr("Break") : FocusMode.task?.content ?? Translation.tr("Deep work")
            }
            StyledText {
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
                color: FocusMode.accent
                text: FocusMode.timeLeft
            }
        }
        Row { // Closed and recording
            anchors.horizontalCenter: parent.horizontalCenter
            y: (root.closedHeight - height) / 2
            spacing: 8
            visible: !root.open && root.main === "recording"
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 10
                height: 10
                radius: 5
                color: "#FF453A"
            }
            StyledText {
                text: Translation.tr("Recording %1").arg(ScreenTools.elapsed)
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: Font.Medium
                font.features: ({ "tnum": 1 })
                color: Appearance.colors.colOnLayer1
            }
        }

        RowLayout { // Closed: cover on the left, music bars on the right
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                leftMargin: 8
                rightMargin: 14
            }
            height: root.closedHeight
            spacing: 8
            visible: opacity > 0
            opacity: !root.open && root.main === "music" ? 1 : 0
            Behavior on opacity {
                NumberAnimation { duration: root.open ? 60 : 220 }
            }
            Cover {}
            Item { // The line being sung, filling as it is sung; between lines, the song
                id: middle
                readonly property bool singing: Lyrics.available && Lyrics.line !== ""
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                opacity: MprisController.isPlaying ? 1 : 0.55

                StyledText { // Between lines, and for songs without lyrics
                    id: songTitle
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, middle.width)
                    text: [StringUtils.cleanMusicTitle(root.player?.trackTitle), root.player?.trackArtist].filter(Boolean).join(" – ")
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: Font.Medium
                    color: Appearance.colors.colOnLayer1
                    opacity: middle.singing ? 0 : 1
                    scale: middle.singing ? 0.9 : 1
                    Behavior on opacity { NumberAnimation { duration: 260 } }
                    Behavior on scale { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
                }

                StyledText { // The line that just ended, on its way out
                    id: ghost
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(implicitWidth, middle.width)
                    y: (middle.height - height) / 2 + lift
                    property real lift: 0
                    elide: Text.ElideRight
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 11
                    font: line.font
                    color: Appearance.colors.colOnLayer1
                    opacity: 0
                }
                StyledText {
                    id: line
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(implicitWidth, middle.width)
                    y: (middle.height - height) / 2 + lift
                    property real lift: 0
                    elide: Text.ElideRight
                    fontSizeMode: Text.HorizontalFit // Long lines shrink a little before they are cut
                    minimumPixelSize: 11
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: Font.DemiBold
                    color: "#66FFFFFF" // Still to sing; the notch is always black
                    opacity: 0
                    Item { // The sung part, brighter and in the album's colour
                        width: line.width * line.sung
                        height: line.height
                        clip: true
                        StyledText {
                            width: line.width
                            text: line.text
                            elide: Text.ElideRight
                            fontSizeMode: Text.HorizontalFit
                            minimumPixelSize: 11
                            font: line.font
                            color: Qt.lighter(AlbumColor.accent, 1.25)
                        }
                    }
                    property real sung: 0
                    onTextChanged: if (line.text === "") sung = 0
                }
                Connections {
                    target: Lyrics
                    function onIndexChanged() { change.restart(); } // Not the text: a line can repeat
                }
                ParallelAnimation {
                    id: change
                    ScriptAction {
                        script: {
                            ghost.text = line.opacity > 0.5 ? line.text : "";
                            line.text = Lyrics.line;
                        }
                    }
                    NumberAnimation { target: ghost; property: "lift"; from: 0; to: -12; duration: 280; easing.type: Easing.InCubic }
                    NumberAnimation { target: ghost; property: "opacity"; from: 0.6; to: 0; duration: 280 }
                    NumberAnimation { target: line; property: "lift"; from: 12; to: 0; duration: 420; easing.type: Easing.OutCubic }
                    NumberAnimation { target: line; property: "opacity"; from: 0; to: Lyrics.line !== "" ? 1 : 0; duration: 380 }
                }
                TextMetrics { // How wide the sung letters are
                    id: sungPart
                    font: line.font
                }
                FrameAnimation { // Follows the player's own clock every frame, so pauses and skips stay in step
                    running: middle.singing && MprisController.isPlaying && !root.open && root.main === "music"
                    onTriggered: {
                        const letters = Lyrics.sung();
                        sungPart.text = line.text.slice(0, Math.round(letters));
                        line.sung = letters >= line.text.length ? 1 : Math.min(1, sungPart.advanceWidth / Math.max(1, line.implicitWidth));
                    }
                }
            }
            MaterialSymbol {
                visible: !MprisController.isPlaying
                text: "pause"
                fill: 1
                iconSize: 17
                color: Appearance.colors.colSubtext
            }
            MusicBars { // The visualiser, album-coloured
                id: bars
                visible: MprisController.isPlaying
                Layout.preferredHeight: 14
                color: AlbumColor.accent
                playing: (root.player?.isPlaying ?? false) && !GlobalStates.screenLocked // Kept running while open: starting it again on every close stalls the animation // Covered while locked: the lock screen has its own
            }
        }

        Timer { // Players do not announce their position
            interval: root.open ? 500 : 1000
            repeat: true
            running: MprisController.isPlaying && root.visible
            onTriggered: root.player.positionChanged()
        }
        Timer {
            interval: 60000
            running: !MprisController.isPlaying
            onRunningChanged: if (!running && MprisController.isPlaying) root.rested = false
            onTriggered: root.rested = true
        }
        NotchIdle {
            width: parent.width
            height: root.closedHeight
            awake: visible
            curious: hover.hovered
            visible: (root.main === "" || root.main === "buddy") && !root.open
        }

        Column {
            id: sections
            anchors.horizontalCenter: parent.horizontalCenter
            y: 8
            width: shape.openWidth - 28
            readonly property bool closing: !root.open
            // Content grows and shrinks with the shape, as one piece: never an empty box, never a pop
            scale: Math.min(1, Math.max(0.6, shape.width / shape.openWidth))
            transformOrigin: Item.Top

            Section {
                shown: root.showHud
                sourceComponent: NotchHud {
                    screen: root.barScreen
                }
            }
            Section {
                shown: root.showMedia
                keep: true
                sourceComponent: Column {
                    spacing: 6
                    Item {
                        width: parent.width
                        height: tabs.height
                        NotchTray { // At hand on every page
                            anchors.right: parent.right
                            anchors.rightMargin: 4
                            onMenuOpened: window => {
                                if (root.trayMenu !== window) root.trayMenu?.close();
                                root.trayMenu = window;
                            }
                            onMenuClosed: root.trayMenu = null
                        }
                        Rectangle { // Pages
                            id: tabs
                            readonly property var pages: [
                                { page: "buddy", symbol: "mood", caption: Translation.tr("Buddy") },
                                { page: "music", symbol: "music_note", caption: Translation.tr("Music") },
                                { page: "focus", symbol: "target", caption: Translation.tr("Focus") },
                                { page: "shelf", symbol: "inventory_2", caption: Translation.tr("Shelf") },
                                { page: "today", symbol: "calendar_month", caption: Translation.tr("Today") },
                                { page: "system", symbol: "speed", caption: Translation.tr("System") }
                            ]
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: pages.length * 44 + 4
                            height: 28
                            radius: 14
                            color: "#1AFFFFFF"
                            Rectangle {
                                x: 2 + 44 * tabs.pages.findIndex(p => p.page === GlobalStates.notchPage)
                                y: 2
                                width: 44
                                height: 24
                                radius: 12
                                color: "#30FFFFFF"
                                Behavior on x {
                                    NumberAnimation {
                                        duration: 350
                                        easing.type: Easing.OutBack
                                        easing.overshoot: 1.2
                                    }
                                }
                            }
                            Row {
                                x: 2
                                y: 2
                                Repeater {
                                    model: tabs.pages
                                    MouseArea {
                                        id: tab
                                        required property var modelData
                                        width: 44
                                        height: 24
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        Accessible.role: Accessible.PageTab
                                        Accessible.name: modelData.caption
                                        onPressed: GlobalStates.notchPage = modelData.page
                                        MaterialSymbol {
                                            anchors.centerIn: parent
                                            text: tab.modelData.symbol
                                            fill: 1
                                            iconSize: 17
                                            color: "white"
                                            opacity: GlobalStates.notchPage === tab.modelData.page ? 1 : tab.containsMouse ? 0.8 : 0.45
                                            Behavior on opacity {
                                                NumberAnimation { duration: 200 }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    Repeater {
                        model: [
                            { page: "buddy", component: buddyPage },
                            { page: "music", component: musicPage },
                            { page: "focus", component: focusPage },
                            { page: "shelf", component: shelfPage },
                            { page: "today", component: todayPage },
                            { page: "system", component: systemPage }
                        ]
                        Loader { // Built ahead, so opening never waits for it
                            id: page
                            required property var modelData
                            readonly property bool current: GlobalStates.notchPage === modelData.page
                            width: parent.width
                            asynchronous: true
                            sourceComponent: modelData.component
                            visible: current
                            opacity: current ? 1 : 0
                            Behavior on opacity {
                                enabled: page.current
                                NumberAnimation { duration: 260 }
                            }
                        }
                    }
                }
            }
            Section {
                shown: root.showNotifications
                sourceComponent: Item {
                    implicitHeight: Math.min(notificationList.contentHeight, 560)
                    NotificationListView {
                        id: notificationList
                        width: parent.width
                        height: 560 // Full size at once, so every card gets built
                        interactive: contentHeight > height
                        popup: true
                    }
                }
            }
        }
    }

    RoundCorner { // Shoulders into the screen edge
        anchors.right: shape.left
        y: shape.y
        implicitSize: shoulder.size
        color: shape.color
        corner: RoundCorner.CornerEnum.TopRight
    }
    RoundCorner {
        id: shoulder
        readonly property int size: Math.min(19, Math.max(0, 6 + (shape.height - root.closedHeight) / 5))
        anchors.left: shape.right
        y: shape.y
        implicitSize: size
        color: shape.color
        corner: RoundCorner.CornerEnum.TopLeft
    }

    Component {
        id: buddyPage
        NotchBuddy {}
    }
    Component {
        id: musicPage
        NotchMusic {}
    }
    Component {
        id: focusPage
        NotchFocus {}
    }
    Component {
        id: todayPage
        Item {
            implicitHeight: today.implicitHeight + 8
            TodayDetails {
                id: today
                anchors.horizontalCenter: parent.horizontalCenter
            }
        }
    }
    Component {
        id: systemPage
        Item {
            implicitHeight: system.implicitHeight + 24
            SystemDetails {
                id: system
                anchors.centerIn: parent
            }
        }
    }
    Component {
        id: shelfPage
        NotchShelf {
            dropping: drop.containsDrag
            onLeave: action => {
                GlobalStates.mediaControlsOpen = false;
                root.mediaPeek = false;
                afterClose.action = action;
                afterClose.restart();
            }
        }
    }

    // The pet: while music plays, the eyes split off the notch like a drop of liquid and vibe beside it
    Item {
        id: pet
        readonly property bool out: (root.main === "music" || (Buddy.active && root.main !== "buddy")) && !root.open && !GlobalStates.screenLocked
        readonly property real snap: 12 // The liquid neck breaks at this gap
        readonly property real rest: 4 // Its gap from the notch once free
        property bool snapped: false // The neck stays broken until it merges back
        // What Claude is doing, shown by the pet while the music plays (a question takes the whole notch)
        readonly property string claude: ["work", "think", "listen", "done", "error", "love"].includes(Buddy.mood) ? Buddy.mood : ""
        property real gap: -width // From the notch's right edge; below 0 it is tucked behind the notch
        x: shape.x + shape.width + gap
        y: shape.y
        z: -1 // Under the notch, so it hides behind it when tucked
        transformOrigin: Item.Left
        width: 90
        height: root.closedHeight
        visible: gap > -width + 1
        // The notch opening: it fades away quickly rather than racing the growing notch; music stopping: it flows back in
        onOutChanged: out ? splitOut.restart() : root.open ? vanish.restart() : mergeIn.restart()
        Component.onCompleted: if (out) splitOut.restart()

        SequentialAnimation {
            id: splitOut
            ScriptAction { script: { mergeIn.stop(); vanish.stop(); pet.snapped = false; pet.opacity = 1; pet.scale = 1; } }
            NumberAnimation { target: pet; property: "gap"; to: pet.snap + 3; duration: 520; easing.type: Easing.InOutCubic } // Pulls the neck thin until it snaps
            PropertyAction { target: pet; property: "snapped"; value: true }
            ParallelAnimation {
                NumberAnimation { target: pet; property: "gap"; to: pet.rest; duration: 420; easing.type: Easing.OutBack; easing.overshoot: 1.5 }
                SequentialAnimation { // Wobbles free
                    NumberAnimation { target: jelly; property: "xScale"; to: 0.9; duration: 90; easing.type: Easing.OutQuad }
                    NumberAnimation { target: jelly; property: "xScale"; to: 1; duration: 600; easing.type: Easing.OutElastic; easing.amplitude: 1; easing.period: 0.5 }
                }
            }
        }
        SequentialAnimation {
            id: mergeIn
            ScriptAction { script: { splitOut.stop(); pet.snapped = false; } }
            NumberAnimation { target: pet; property: "gap"; to: -pet.width; duration: 520; easing.type: Easing.InBack; easing.overshoot: 1.6 }
        }
        SequentialAnimation {
            id: vanish
            ScriptAction { script: splitOut.stop() }
            ParallelAnimation {
                NumberAnimation { target: pet; property: "opacity"; to: 0; duration: 140; easing.type: Easing.InQuad }
                NumberAnimation { target: pet; property: "scale"; to: 0.7; duration: 140; easing.type: Easing.InQuad }
            }
            PropertyAction { target: pet; property: "gap"; value: -pet.width }
            PropertyAction { target: pet; property: "opacity"; value: 1 }
            PropertyAction { target: pet; property: "scale"; value: 1 }
        }
        SequentialAnimation { // Poked: squishes and its eyes sparkle
            id: poked
            ScriptAction { script: petFace.react("drop", 1600) }
            NumberAnimation { target: jelly; property: "xScale"; to: 0.92; duration: 140; easing.type: Easing.OutQuad }
            NumberAnimation { target: jelly; property: "xScale"; to: 1; duration: 320; easing.type: Easing.OutCubic }
        }

        Shape { // The liquid neck to the notch: thins as it stretches, gone once it snaps
            id: neck
            readonly property real thick: root.closedHeight * 0.85
            readonly property real middle: thick * Math.max(0, 1 - pet.gap / pet.snap) // Thickness halfway along
            x: -pet.gap - 12
            width: pet.gap + 24
            height: thick
            visible: !pet.snapped && pet.gap > -8 && pet.gap < pet.snap
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: -1
                fillColor: Appearance.colors.colNotch
                startX: 0; startY: 0
                PathLine { x: neck.width; y: 0 }
                PathLine { x: neck.width; y: neck.thick }
                PathQuad { x: 0; y: neck.thick; controlX: neck.width / 2; controlY: 2 * neck.middle - neck.thick }
            }
        }
        Rectangle {
            id: body
            anchors.fill: parent
            color: Appearance.colors.colNotch
            bottomLeftRadius: height / 2
            bottomRightRadius: height / 2
            transform: Scale {
                id: jelly
                origin.x: 0
                origin.y: 0
                yScale: 1 + (1 - xScale) * 0.5
            }
            NotchIdle {
                id: petFace
                anchors.fill: parent
                anchors.leftMargin: 3
                anchors.rightMargin: 3
                anchors.bottomMargin: 2
                unit: 0.72
                showText: false
                calm: true
                mood: pet.claude || (MprisController.isPlaying ? "vibe" : "idle")
                levels: bars.levels
                albumTint: AlbumColor.accent
                awake: pet.out && root.tuck < 1
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: poked.restart()
            }
        }
    }

    Rectangle { // A message: falls out of the notch as a drop, then spreads into a pill
        id: droplet
        readonly property var latest: root.messages[root.messages.length - 1] ?? null
        readonly property real full: Math.min(400, dropRow.implicitWidth + 26)
        readonly property bool shown: root.dropShown
        readonly property real tucked: root.closedHeight - 30
        anchors.horizontalCenter: shape.horizontalCenter
        width: 30
        height: 30
        radius: height / 2
        y: tucked
        transform: Translate { y: root.tuckedY }
        color: Appearance.colors.colNotch
        opacity: 0
        visible: opacity > 0
        onShownChanged: shown ? fall.restart() : rise.restart()
        onLatestChanged: if (shown && !fall.running && latest) bump.restart()

        SequentialAnimation {
            id: fall
            ScriptAction {
                script: {
                    rise.stop();
                    droplet.width = 30;
                    droplet.height = 30;
                    droplet.y = droplet.tucked;
                    dropRow.opacity = 0;
                    droplet.opacity = 1;
                }
            }
            ParallelAnimation { // Drips: stretches as it falls, then lands with a bounce
                NumberAnimation { target: droplet; property: "y"; to: root.closedHeight + 8; duration: 340; easing.type: Easing.OutBack; easing.overshoot: 2.2 }
                SequentialAnimation {
                    NumberAnimation { target: droplet; property: "height"; to: 40; duration: 150; easing.type: Easing.OutQuad }
                    NumberAnimation { target: droplet; property: "height"; to: 30; duration: 190; easing.type: Easing.OutBack }
                }
            }
            ParallelAnimation {
                NumberAnimation { target: droplet; property: "width"; to: droplet.full; duration: 520; easing.type: Easing.OutBack; easing.overshoot: 1.3 }
                NumberAnimation { target: droplet; property: "height"; to: 48; duration: 420; easing.type: Easing.OutBack }
                NumberAnimation { target: dropRow; property: "opacity"; to: 1; duration: 320 }
            }
        }
        SequentialAnimation {
            id: rise
            ScriptAction { script: fall.stop() }
            NumberAnimation { target: dropRow; property: "opacity"; to: 0; duration: 110 }
            ParallelAnimation {
                NumberAnimation { target: droplet; property: "width"; to: 30; duration: 260; easing.type: Easing.InCubic }
                NumberAnimation { target: droplet; property: "height"; to: 30; duration: 260; easing.type: Easing.InCubic }
            }
            NumberAnimation { target: droplet; property: "y"; to: droplet.tucked; duration: 240; easing.type: Easing.InBack }
            PropertyAction { target: droplet; property: "opacity"; value: 0 }
        }
        ParallelAnimation { // Another message while it is out
            id: bump
            NumberAnimation { target: droplet; property: "width"; to: droplet.full; duration: 400; easing.type: Easing.OutBack }
            SequentialAnimation {
                NumberAnimation { target: droplet; property: "y"; to: root.closedHeight + 14; duration: 120; easing.type: Easing.OutQuad }
                NumberAnimation { target: droplet; property: "y"; to: root.closedHeight + 8; duration: 300; easing.type: Easing.OutBack; easing.overshoot: 3 }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.notesOpen = true
        }
        Row {
            id: dropRow
            anchors.verticalCenter: parent.verticalCenter
            x: 9
            spacing: 10
            opacity: 0
            ClippingRectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 30
                height: 30
                radius: 15
                color: Appearance.colors.colLayer2
                IconImage {
                    anchors.centerIn: parent
                    implicitSize: 20
                    readonly property string name: droplet.latest?.appIcon || droplet.latest?.desktopEntry || ""
                    source: name.startsWith("/") || name.startsWith("file:") ? name : Quickshell.iconPath(name, "mail-message-new")
                }
                StyledImage {
                    anchors.fill: parent
                    visible: status === Image.Ready
                    source: droplet.latest?.image ?? ""
                    fillMode: Image.PreserveAspectCrop
                }
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                StyledText {
                    width: Math.min(implicitWidth, 300)
                    elide: Text.ElideRight
                    text: droplet.latest?.summary || droplet.latest?.appName || ""
                    font.weight: Font.DemiBold
                    color: "white"
                }
                StyledText {
                    text: root.messages.length > 1 ? Translation.tr("%1 new messages · %2").arg(root.messages.length).arg(droplet.latest?.appName ?? "") : Translation.tr("New message · %1").arg(droplet.latest?.appName ?? "")
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }
            }
        }
    }

    Row { // What else is running
        id: bubbles
        anchors.left: shape.right
        anchors.leftMargin: shoulder.size + 4 + Math.max(0, pet.gap + pet.width) // After the pet when it is out
        y: shape.y + 3
        spacing: 5
        opacity: root.open ? 0 : 1
        visible: opacity > 0
        Behavior on opacity {
            NumberAnimation { duration: 180 }
        }
        Repeater {
            model: ScriptModel {
                values: root.extras
            }
            RippleButton {
                id: bubble
                required property string modelData
                implicitWidth: 28
                implicitHeight: 28
                buttonRadius: 14
                colBackground: Appearance.colors.colNotch
                Accessible.name: ({ music: Translation.tr("Music"), focus: Translation.tr("Focus timer"), recording: Translation.tr("Recording"), mic: Translation.tr("Microphone in use"), buddy: Translation.tr("Buddy") })[modelData]
                onClicked: GlobalStates.toggleNotch(({ recording: "shelf", mic: "system" })[modelData] ?? modelData)
                NumberAnimation on scale {
                    from: 0.2
                    to: 1
                    duration: 420
                    easing.type: Easing.OutBack
                }
                contentItem: Item {
                    Cover {
                        visible: bubble.modelData === "music"
                        anchors.centerIn: parent
                        radius: 11
                    }
                    CircularProgress {
                        visible: bubble.modelData === "focus"
                        anchors.centerIn: parent
                        implicitSize: 24
                        lineWidth: 2
                        enableAnimation: false
                        value: FocusMode.left
                        colPrimary: FocusMode.accent
                        colSecondary: Appearance.colors.colLayer2
                        StyledText {
                            visible: !FocusMode.paused
                            anchors.centerIn: parent
                            text: Math.ceil(TimerService.pomodoroSecondsLeft / 60)
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            color: FocusMode.accent
                        }
                        MaterialSymbol {
                            visible: FocusMode.paused
                            anchors.centerIn: parent
                            text: "pause"
                            fill: 1
                            iconSize: 13
                            color: FocusMode.accent
                        }
                    }
                    Rectangle {
                        visible: bubble.modelData === "recording"
                        anchors.centerIn: parent
                        width: 10
                        height: 10
                        radius: 5
                        color: "#FF453A"
                    }
                    Row { // Little buddy eyes
                        visible: bubble.modelData === "buddy"
                        anchors.centerIn: parent
                        spacing: 4
                        Repeater {
                            model: 2
                            Rectangle {
                                width: 4
                                height: Buddy.mood === "work" ? 4 : 8
                                radius: 2
                                color: Buddy.accent
                            }
                        }
                    }
                    MaterialSymbol {
                        visible: bubble.modelData === "mic"
                        anchors.centerIn: parent
                        text: "mic"
                        fill: 1
                        iconSize: 16
                        color: "#FF9F0A"
                    }
                }
            }
        }
    }

    component Cover: Item { // Album cover with the app it comes from in the corner
        property alias radius: art.radius
        implicitWidth: 22
        implicitHeight: 22
        ClippingRectangle {
            id: art
            anchors.fill: parent
            radius: 5
            color: Appearance.colors.colSecondaryContainer
            MaterialSymbol {
                anchors.centerIn: parent
                fill: 1
                text: "music_note"
                iconSize: 15
                color: Appearance.m3colors.m3onSecondaryContainer
            }
            StyledImage {
                anchors.fill: parent
                source: AlbumColor.cover
                fillMode: Image.PreserveAspectCrop
                sourceSize.height: 44
            }
        }
        Rectangle {
            anchors.horizontalCenter: parent.right
            anchors.verticalCenter: parent.bottom
            anchors.horizontalCenterOffset: -3
            anchors.verticalCenterOffset: -3
            width: 14
            height: 14
            radius: 7
            color: Appearance.colors.colNotch
            IconImage {
                anchors.centerIn: parent
                implicitSize: 12
                source: MprisController.sourceIcon(root.player)
            }
        }
    }

    component Section: Item {
        id: section
        property bool shown: false
        property bool keep: false // Stay built while hidden
        property alias sourceComponent: loader.sourceComponent
        width: parent?.width ?? 0
        implicitHeight: shown ? loader.implicitHeight + 4 : 0
        // While the notch closes it keeps its place, so nothing reflows as it fades
        height: shown || ((parent?.closing ?? false) && visible) ? loader.implicitHeight + 4 : 0
        opacity: shown ? 1 : 0
        visible: shown || opacity > 0
        Behavior on opacity {
            NumberAnimation {
                duration: section.shown ? 300 : 200
                easing.type: section.shown ? Easing.OutCubic : Easing.InQuad
            }
        }
        Loader {
            id: loader
            width: parent.width
            active: section.keep || section.visible
        }
    }
}
