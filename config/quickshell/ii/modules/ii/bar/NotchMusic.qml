pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Widgets

// Player page: cover, sound wave and controls, with the lyrics under them when the song has any
Column {
    id: root
    readonly property MprisPlayer player: MprisController.activePlayer
    readonly property bool playing: player?.isPlaying ?? false
    readonly property bool hasLength: (player?.lengthSupported ?? false) && player.length > 0
    readonly property bool ownVolume: MprisController.hasOwnVolume(player)
    readonly property color soft: "#B0FFFFFF"
    topPadding: 8
    bottomPadding: 10
    spacing: 14

    StyledText {
        visible: root.player === null
        width: parent.width
        height: 70
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        color: root.soft
        text: Translation.tr("Nothing is playing")
    }

    Item {
        visible: root.player !== null
        width: parent.width
        height: 172

        Item { // Cover: sinks back while paused
            id: cover
            x: 8
            width: 172
            height: 172
            scale: root.playing ? 1 : 0.9
            Behavior on scale {
                NumberAnimation {
                    duration: 450
                    easing.type: Easing.OutBack
                }
            }
            RectangularShadow { // Glows in the colour of the album
                anchors.fill: art
                radius: art.radius
                blur: 44
                color: AlbumColor.accent
                opacity: root.playing ? 0.4 : 0.12
                Behavior on opacity {
                    NumberAnimation { duration: 450 }
                }
            }
            ClippingRectangle {
                id: art
                anchors.fill: parent
                radius: 20
                color: Appearance.colors.colLayer2
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "music_note"
                    fill: 1
                    iconSize: 60
                    color: root.soft
                }
                StyledImage {
                    anchors.fill: parent
                    source: AlbumColor.cover
                    fillMode: Image.PreserveAspectCrop
                }
            }
        }

        ColumnLayout {
            anchors {
                left: cover.right
                leftMargin: 24
                right: parent.right
                rightMargin: 10
                top: parent.top
                bottom: parent.bottom
            }
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: StringUtils.cleanMusicTitle(root.player?.trackTitle) ?? ""
                    font.pixelSize: 25
                    font.weight: Font.Bold
                    color: "white"
                }
                SourceButton { // Where it plays: click to go there
                    source: root.player
                    caption: MprisController.sourceName(root.player)
                    enabled: root.player?.canRaise ?? false
                    opacity: 1
                    onClicked: root.player.raise()
                }
                Repeater { // The other open players
                    model: ScriptModel {
                        values: MprisController.distinct(MprisController.players).filter(p => p !== root.player).slice(0, 3)
                    }
                    SourceButton {
                        required property MprisPlayer modelData
                        source: modelData
                        Accessible.name: Translation.tr("Switch to %1").arg(MprisController.sourceName(modelData))
                        onClicked: MprisController.trackedPlayer = modelData
                    }
                }
            }
            StyledText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: root.player?.trackArtist || root.player?.trackAlbum || ""
                font.pixelSize: Appearance.font.pixelSize.normal
                color: AlbumColor.accent
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.hasLength
                spacing: 12
                Time {
                    text: StringUtils.friendlyTimeForSeconds(wave.shown * (root.player?.length ?? 0))
                }
                NotchWave {
                    id: wave
                    Layout.fillWidth: true
                    enabled: root.player?.canSeek ?? false
                    playing: root.playing
                    value: root.hasLength ? root.player.position / root.player.length : 0
                    onMoved: value => Lyrics.seek(value * root.player.length)
                }
                Time {
                    text: `-${StringUtils.friendlyTimeForSeconds((1 - wave.shown) * (root.player?.length ?? 0))}`
                }
            }
            Item {
                visible: !root.hasLength
                Layout.fillHeight: true
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 4
                RoundButton {
                    symbol: "shuffle"
                    visible: root.player?.shuffleSupported ?? false
                    active: MprisController.hasShuffle
                    Accessible.name: Translation.tr("Shuffle")
                    onClicked: MprisController.setShuffle(!MprisController.hasShuffle)
                }
                RoundButton {
                    symbol: "skip_previous"
                    iconSize: 28
                    enabled: root.player?.canGoPrevious ?? false
                    Accessible.name: Translation.tr("Previous")
                    onClicked: MprisController.previous()
                }
                RoundButton {
                    symbol: root.playing ? "pause" : "play_arrow"
                    size: 52
                    iconSize: 32
                    solid: true
                    enabled: root.player?.canTogglePlaying ?? false
                    Accessible.name: root.playing ? Translation.tr("Pause") : Translation.tr("Play")
                    onClicked: MprisController.toggle(root.player)
                }
                RoundButton {
                    symbol: "skip_next"
                    iconSize: 28
                    enabled: root.player?.canGoNext ?? false
                    Accessible.name: Translation.tr("Next")
                    onClicked: MprisController.next()
                }
                RoundButton {
                    readonly property var modes: [MprisLoopState.None, MprisLoopState.Playlist, MprisLoopState.Track]
                    symbol: MprisController.loopState === MprisLoopState.Track ? "repeat_one" : "repeat"
                    visible: root.player?.loopSupported ?? false
                    active: MprisController.loopState !== MprisLoopState.None
                    Accessible.name: Translation.tr("Repeat")
                    onClicked: MprisController.setLoopState(modes[(modes.indexOf(MprisController.loopState) + 1) % 3])
                }
                Item {
                    Layout.fillWidth: true
                }
                RoundButton { // Where the sound goes: each tap moves to the next output (both, earbuds, wired…)
                    id: output
                    readonly property var outputs: Audio.outputDevices.filter(node => !/HDMI/.test(node.name ?? ""))
                    readonly property string sinkName: Audio.sink?.name ?? ""
                    symbol: sinkName === "both_earphones" ? "devices" : sinkName.startsWith("bluez") ? "bluetooth" : /Headphones/.test(sinkName) ? "headphones" : "speaker"
                    visible: outputs.length > 1
                    Accessible.name: Translation.tr("Sound output: %1").arg(Audio.sink ? Audio.friendlyDeviceName(Audio.sink) : "")
                    onClicked: Audio.setDefaultSink(outputs[(outputs.indexOf(Audio.sink) + 1) % outputs.length])
                    StyledToolTip {
                        text: output.Accessible.name
                    }
                }
                RoundButton {
                    symbol: "lyrics"
                    active: Config.options.media.lyrics
                    enabled: !Lyrics.missing
                    Accessible.name: Translation.tr("Lyrics")
                    onClicked: Config.options.media.lyrics = !Config.options.media.lyrics
                }
                ClippingRectangle { // Volume
                    id: volume
                    readonly property real level: root.ownVolume ? root.player.volume : (Audio.sink?.audio?.volume ?? 0)
                    function set(x) {
                        const value = Math.max(0, Math.min(1, x / width));
                        if (root.ownVolume) root.player.volume = value;
                        else if (Audio.sink?.audio) Audio.sink.audio.volume = value;
                    }
                    implicitWidth: 112
                    implicitHeight: 34
                    radius: 17
                    color: "#26FFFFFF"
                    Rectangle {
                        width: parent.width * Math.min(1, volume.level)
                        height: parent.height
                        color: "#E6FFFFFF"
                    }
                    MaterialSymbol {
                        x: 9
                        anchors.verticalCenter: parent.verticalCenter
                        text: volume.level === 0 ? "volume_off" : volume.level < 0.5 ? "volume_down" : "volume_up"
                        fill: 1
                        iconSize: 19
                        color: volume.level > 0.18 ? "#202020" : "white"
                    }
                    MouseArea {
                        anchors.fill: parent
                        preventStealing: true
                        cursorShape: Qt.PointingHandCursor
                        onPressed: mouse => volume.set(mouse.x)
                        onPositionChanged: mouse => volume.set(mouse.x)
                        onWheel: wheel => volume.set(volume.width * (volume.level + (wheel.angleDelta.y > 0 ? 0.05 : -0.05)))
                    }
                }
            }
        }
    }

    Loader {
        active: Lyrics.available
        visible: active
        x: 12
        width: parent.width - 24
        height: 132
        sourceComponent: Item {
            NotchLyrics {
                anchors.fill: parent
            }
        }
    }

    component Time: StyledText {
        font.pixelSize: Appearance.font.pixelSize.smaller
        font.features: ({ "tnum": 1 })
        color: root.soft
    }
    component RoundButton: RippleButton {
        id: roundButton
        property string symbol
        property real size: 38
        property real iconSize: 21
        property bool active: false
        property bool solid: false
        implicitWidth: size
        implicitHeight: size
        buttonRadius: size / 2
        colBackground: solid ? AlbumColor.accent : "transparent"
        colBackgroundHover: solid ? Qt.lighter(AlbumColor.accent, 1.12) : "#26FFFFFF"
        colRipple: "#40FFFFFF"
        scale: down ? 0.9 : 1
        Behavior on scale {
            NumberAnimation { duration: 120 }
        }
        contentItem: Item {
            MaterialSymbol {
                anchors.centerIn: parent
                text: roundButton.symbol
                fill: 1
                iconSize: roundButton.iconSize
                color: roundButton.solid ? "#101010" : roundButton.active ? AlbumColor.accent : "white"
            }
        }
    }
    component SourceButton: RippleButton {
        id: sourceButton
        property MprisPlayer source
        property string caption
        implicitHeight: 28
        implicitWidth: sourceRow.implicitWidth + (caption ? 18 : 12)
        buttonRadius: 14
        colBackground: "#20FFFFFF"
        colBackgroundHover: "#38FFFFFF"
        colRipple: "#40FFFFFF"
        contentItem: Item {
            Row {
                id: sourceRow
                anchors.centerIn: parent
                spacing: 5
                IconImage {
                    anchors.verticalCenter: parent.verticalCenter
                    implicitSize: 16
                    source: MprisController.sourceIcon(sourceButton.source)
                }
                StyledText {
                    visible: text !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    text: sourceButton.caption
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.weight: Font.Medium
                    color: "white"
                }
            }
        }
    }
}
