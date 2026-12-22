import qs.modules.common
import qs.services
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
pragma Singleton
pragma ComponentBehavior: Bound

Singleton {
    id: root
    property bool barOpen: true
    property bool crosshairOpen: false
    property bool sidebarLeftOpen: false
    property bool sidebarRightOpen: false
    property bool mediaControlsOpen: false
    property bool osdBrightnessOpen: false
    property bool osdVolumeOpen: false
    property string osdIndicator: "volume"
    property string osdMessage: ""
    // Popups unfold from the notch, which only the laptop's own screen has (as on a MacBook); on a TV or monitor they show the plain way
    readonly property bool notch: barOpen && !Config.options.bar.vertical && !Config.options.bar.bottom && isBuiltIn(Hyprland.focusedMonitor?.name)
    function isBuiltIn(screenName: string): bool {
        return /^(eDP|LVDS|DSI)/.test(screenName);
    }
    property string notchPage: "music" // music, focus, shelf, today or system
    function toggleNotch(page: string) {
        mediaControlsOpen = !(mediaControlsOpen && notchPage === page);
        notchPage = page;
    }
    property bool oskOpen: false
    property bool overlayOpen: false
    property bool overviewOpen: false
    property bool regionSelectorOpen: false
    property bool searchOpen: false
    property bool screenLocked: false
    property bool screenLockContainsCharacters: false
    property bool screenUnlockFailed: false
    property bool screenTranslatorOpen: false
    property bool sessionOpen: false
    property bool superDown: false
    property bool superReleaseMightTrigger: true
    property bool wallpaperSelectorOpen: false
    property bool workspaceShowNumbers: false

    onSidebarRightOpenChanged: {
        if (GlobalStates.sidebarRightOpen) {
            Notifications.timeoutAll();
            Notifications.markAllRead();
        }
    }

    GlobalShortcut {
        name: "workspaceNumber"
        description: "Hold to show workspace numbers, release to show icons"

        onPressed: {
            root.superDown = true
        }
        onReleased: {
            root.superDown = false
        }
    }
}