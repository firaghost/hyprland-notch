pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.models.quickToggles
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets

// Quick panel laid out like a Samsung phone's: pills, a grid of round switches, upright sliders and a media card
AbstractQuickPanel {
    id: root
    property bool editMode: false
    readonly property real gap: 10
    readonly property real round: 60 // Pills, big circles and sliders share this size
    readonly property color colOn: Appearance.colors.colPrimary
    readonly property real columnWidth: (width - gap * 3) / 4
    readonly property color colOff: ColorUtils.transparentize(Appearance.colors.colOnLayer1, 0.86)
    readonly property color colOffHover: ColorUtils.transparentize(Appearance.colors.colOnLayer1, 0.78)
    readonly property var brightnessMonitor: Brightness.getMonitorForScreen(root.QsWindow.window?.screen)

    Layout.fillWidth: true
    implicitHeight: content.implicitHeight
    color: "transparent"

    // Round buttons the grid can show, in order
    readonly property var gridModels: ({
        "nightLight": nightLightModel,
        "darkMode": darkModeModel,
        "powerProfile": powerProfileModel,
        "cloudflareWarp": warpModel,
        "screenSnip": screenSnipModel,
        "colorPicker": colorPickerModel,
        "musicRecognition": musicModel,
        "gameMode": gameModeModel,
        "onScreenKeyboard": keyboardModel,
        "easyEffects": easyEffectsModel,
        "antiFlashbang": antiFlashbangModel
    })
    readonly property list<string> gridShown: Config.options.sidebar.quickToggles.phone.grid

    function toggleInGrid(type) {
        const shown = root.gridShown.includes(type);
        Config.options.sidebar.quickToggles.phone.grid = Object.keys(root.gridModels).filter(t => t === type ? !shown : root.gridShown.includes(t));
    }

    NetworkToggle { id: networkModel }
    HotspotToggle { id: hotspotModel }
    BluetoothToggle { id: bluetoothModel }
    MicToggle { id: micModel }
    IdleInhibitorToggle { id: idleModel }
    NotificationToggle { id: notificationModel }
    AudioToggle { id: audioModel }
    NightLightToggle { id: nightLightModel }
    DarkModeToggle { id: darkModeModel }
    PowerProfilesToggle { id: powerProfileModel }
    CloudflareWarpToggle { id: warpModel }
    ScreenSnipToggle { id: screenSnipModel }
    ColorPickerToggle { id: colorPickerModel }
    MusicRecognitionToggle { id: musicModel }
    GameModeToggle { id: gameModeModel }
    OnScreenKeyboardToggle { id: keyboardModel }
    EasyEffectsToggle { id: easyEffectsModel }
    AntiFlashbangToggle { id: antiFlashbangModel }

    component Card: SmoothCard {
        color: Appearance.colors.colLayer1
        borderColor: ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.92)
    }

    component RoundSwitch: RippleButton {
        id: roundSwitch
        property QuickToggleModel model
        property real size: 44
        property bool on: model?.toggled ?? false
        property string symbol: model?.icon ?? ""
        signal openMenu()

        implicitWidth: size
        implicitHeight: size
        buttonRadius: size / 2
        toggled: on
        enabled: model?.available ?? true
        colBackgroundToggled: root.colOn
        colBackgroundToggledHover: root.colOn
        colRippleToggled: ColorUtils.transparentize(Appearance.colors.colOnPrimary, 0.85)
        scale: down ? 0.92 : 1
        Behavior on scale {
            NumberAnimation {
                duration: 250
                easing.type: Easing.OutBack
            }
        }
        colBackground: root.colOff
        colBackgroundHover: root.colOffHover
        colRipple: root.colOffHover
        onClicked: model.mainAction()
        altAction: model?.hasMenu ? () => openMenu() : (model?.altAction ?? null)
        Accessible.name: model?.name ?? ""

        contentItem: Item {
            MaterialSymbol {
                anchors.centerIn: parent
                text: roundSwitch.symbol
                fill: roundSwitch.on ? 1 : 0
                iconSize: roundSwitch.size * 0.44
                color: roundSwitch.on ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                Behavior on color {
                    animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                }
            }
        }
        StyledToolTip {
            text: roundSwitch.model?.hasStatusText && roundSwitch.model.statusText ? `${roundSwitch.model.name} • ${roundSwitch.model.statusText}` : roundSwitch.model?.name ?? ""
        }
    }

    // The circle switches it on and off, the rest of the pill opens its list
    component Pill: Rectangle {
        id: pill
        color: Appearance.colors.colLayer1
        border.width: 1
        border.color: ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.92)
        required property QuickToggleModel model
        signal openMenu()
        implicitHeight: root.round
        radius: height / 2

        RippleButton {
            anchors.fill: parent
            anchors.margins: 1
            enabled: pill.model.available
            buttonRadius: height / 2
            onClicked: pill.model.hasMenu ? pill.openMenu() : pill.model.mainAction()
            altAction: () => { if (pill.model.hasMenu) pill.openMenu() }
            Accessible.name: pill.model.name
        }
        RoundSwitch {
            id: pillSwitch
            x: (parent.height - height) / 2
            anchors.verticalCenter: parent.verticalCenter
            model: pill.model
            onOpenMenu: pill.openMenu()
        }
        Column {
            anchors {
                left: pillSwitch.right
                leftMargin: 10
                right: parent.right
                rightMargin: 14
                verticalCenter: parent.verticalCenter
            }
            opacity: pill.model.available ? 1 : 0.4
            StyledText {
                width: parent.width
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer1
                text: pill.model.name
            }
            StyledText {
                width: parent.width
                visible: text !== ""
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
                text: pill.model.statusText
            }
        }
    }

    component UprightSlider: Item {
        id: upright
        property real value: 0
        required property string symbol
        signal moved(real newValue)
        readonly property real level: Math.max(0, Math.min(1, value))
        implicitWidth: root.round

        Accessible.role: Accessible.Slider

        ClippingRectangle {
            anchors.fill: parent
            radius: width / 2
            color: root.colOff
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: parent.height * upright.level
                topLeftRadius: 18
                topRightRadius: 18
                color: root.colOn
                Behavior on height {
                    SmoothedAnimation {
                        velocity: -1
                        duration: 140
                    }
                }
            }
        }
        MaterialSymbol {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 12
            text: upright.symbol
            fill: 1
            iconSize: 22
            color: upright.level * upright.height > 30 ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
        }
        MouseArea {
            id: sliderArea
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.PointingHandCursor
            function apply(y) {
                upright.moved(Math.max(0, Math.min(1, 1 - y / height)));
            }
            onPressed: mouse => apply(mouse.y)
            onPositionChanged: mouse => { if (pressed) apply(mouse.y) }
            onWheel: wheel => upright.moved(Math.max(0, Math.min(1, upright.level + (wheel.angleDelta.y > 0 ? 0.05 : -0.05))))
            StyledToolTip {
                extraVisibleCondition: sliderArea.containsMouse || sliderArea.pressed
                text: `${Math.round(upright.value * 100)}%`
            }
        }
    }

    ColumnLayout {
        id: content
        width: parent.width
        spacing: root.gap

        RowLayout {
            spacing: root.gap
            Pill {
                Layout.preferredWidth: root.columnWidth * 2 + root.gap
                model: networkModel
                onOpenMenu: root.openWifiDialog()
            }
            Pill {
                Layout.preferredWidth: root.columnWidth * 2 + root.gap
                model: hotspotModel
            }
        }

        RowLayout {
            spacing: root.gap
            Pill {
                Layout.preferredWidth: root.columnWidth * 2 + root.gap
                model: bluetoothModel
                onOpenMenu: root.openBluetoothDialog()
            }
            Item {
                Layout.preferredWidth: root.columnWidth
                implicitHeight: root.round
                RoundSwitch {
                    anchors.centerIn: parent
                    size: root.round
                    model: micModel
                    onOpenMenu: root.openAudioInputDialog()
                }
            }
            Item {
                Layout.preferredWidth: root.columnWidth
                implicitHeight: root.round
                RoundSwitch {
                    anchors.centerIn: parent
                    size: root.round
                    model: idleModel
                }
            }
        }

        Card {
            Layout.fillWidth: true
            implicitHeight: grid.implicitHeight + 28
            radius: 28

            Grid {
                id: grid
                anchors.centerIn: parent
                columns: 4
                rowSpacing: 12
                Repeater {
                    model: root.editMode ? Object.keys(root.gridModels) : root.gridShown
                    delegate: Item {
                        id: gridCell
                        required property string modelData
                        readonly property bool chosen: root.gridShown.includes(modelData)
                        implicitWidth: (content.width - 24) / 4
                        implicitHeight: 44
                        RoundSwitch {
                            anchors.centerIn: parent
                            model: root.gridModels[gridCell.modelData] ?? null
                            opacity: root.editMode && !gridCell.chosen ? 0.3 : enabled ? 1 : 0.4
                            onOpenMenu: root.openNightLightDialog()
                        }
                        MouseArea { // Editing: a click adds or removes the button instead of using it
                            anchors.fill: parent
                            visible: root.editMode
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleInGrid(gridCell.modelData)
                            MaterialSymbol {
                                x: parent.width / 2 + 8
                                text: gridCell.chosen ? "do_not_disturb_on" : "add_circle"
                                fill: 1
                                iconSize: 20
                                color: Appearance.colors.colOnLayer1
                            }
                        }
                    }
                }
            }
        }

        RowLayout {
            spacing: root.gap

            ColumnLayout {
                Layout.preferredWidth: root.columnWidth
                spacing: root.gap
                UprightSlider {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredHeight: 124
                    symbol: "light_mode"
                    value: root.brightnessMonitor?.brightness ?? 0
                    onMoved: newValue => {
                        root.brightnessMonitor?.setBrightness(Math.max(newValue, 0.01));
                        if (Hyprsunset.gamma !== 100) Hyprsunset.setGamma(100); // Leave the keyboard's extra-dim mode
                    }
                }
                RoundSwitch { // Do not disturb
                    Layout.alignment: Qt.AlignHCenter
                    size: root.round
                    model: notificationModel
                    on: !notificationModel.toggled
                    symbol: on ? "notifications_off" : "notifications"
                }
            }
            ColumnLayout {
                Layout.preferredWidth: root.columnWidth
                spacing: root.gap
                RowLayout { // Playing on both pairs of earphones: a slider for each
                    visible: Audio.earphones.length > 0
                    Layout.preferredWidth: root.columnWidth
                    spacing: 6
                    Repeater {
                        model: Audio.earphones
                        UprightSlider {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: 124
                            symbol: modelData.name.startsWith("bluez") ? "bluetooth" : "headphones"
                            Accessible.name: Audio.friendlyDeviceName(modelData)
                            value: modelData.audio?.volume ?? 0
                            onMoved: newValue => { if (modelData.audio) modelData.audio.volume = newValue }
                        }
                    }
                }
                UprightSlider {
                    visible: Audio.earphones.length === 0
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredHeight: 124
                    symbol: "music_note"
                    value: Audio.sink?.audio?.volume ?? 0
                    onMoved: newValue => { if (Audio.sink?.audio) Audio.sink.audio.volume = newValue }
                }
                RoundSwitch { // Mute
                    Layout.alignment: Qt.AlignHCenter
                    size: root.round
                    model: audioModel
                    on: !audioModel.toggled
                    onOpenMenu: root.openAudioOutputDialog()
                }
            }

            MediaCard {
                Layout.preferredWidth: root.columnWidth * 2 + root.gap
                Layout.fillHeight: true
                player: MprisController.activePlayer
                showOutputButton: true
                onOpenOutput: root.openAudioOutputDialog()
            }
        }
    }
}
