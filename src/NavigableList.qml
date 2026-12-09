import QtQuick
import QtQuick.Controls

ListView {
    id: list
    readonly property alias reveal: selectionReveal
    keyNavigationEnabled: false
    highlightFollowsCurrentItem: false

    ScrollBar.vertical: ScrollBar {
        onPressedChanged: if (pressed) selectionReveal.cancel()
    }

    WheelHandler {
        target: null
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        blocking: false
        onWheel: (event) => {
            selectionReveal.cancel()
            event.accepted = false
        }
    }

    ListReveal {
        id: selectionReveal
        view: list
        item: list.currentItem
    }
}
