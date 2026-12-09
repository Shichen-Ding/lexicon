import QtQuick
import QtQuick.Controls

Rectangle {
    id: indicator
    required property Item selectedItem
    property bool ready: false
    readonly property bool motionEnabled: backend.animationsEnabled
        && (Application.styleHints.accessibility?.motionPreference ?? 0) !== (Qt.MotionPreference?.ReducedMotion ?? 1)

    visible: !!selectedItem
    x: selectedItem ? selectedItem.x : 0
    y: selectedItem ? selectedItem.y : 0
    width: selectedItem ? selectedItem.width : 0
    height: selectedItem ? selectedItem.height : 0

    function coverage(item) {
        if (!motionEnabled)
            return item === selectedItem ? 1 : 0
        const overlapWidth = Math.max(0, Math.min(x + width, item.x + item.width) - Math.max(x, item.x))
        const overlapHeight = Math.max(0, Math.min(y + height, item.y + item.height) - Math.max(y, item.y))
        const itemArea = Math.max(1, item.width * item.height)
        return Math.min(1, overlapWidth * overlapHeight / itemArea)
    }

    function foreground(item, idle, active) {
        const amount = coverage(item)
        return Qt.rgba(idle.r + (active.r - idle.r) * amount,
                       idle.g + (active.g - idle.g) * amount,
                       idle.b + (active.b - idle.b) * amount,
                       idle.a + (active.a - idle.a) * amount)
    }

    component Glide: NumberAnimation {
        duration: indicator.motionEnabled ? 250 : 0
        easing.type: Easing.InOutCubic
    }

    Component.onCompleted: Qt.callLater(() => ready = true)

    onMotionEnabledChanged: if (!motionEnabled) {
        slideX.complete()
        slideY.complete()
        resizeWidth.complete()
        resizeHeight.complete()
    }

    Behavior on x {
        enabled: indicator.ready && indicator.visible && indicator.motionEnabled
        Glide { id: slideX }
    }
    Behavior on y {
        enabled: indicator.ready && indicator.visible && indicator.motionEnabled
        Glide { id: slideY }
    }
    Behavior on width {
        enabled: indicator.ready && indicator.visible && indicator.motionEnabled
        Glide { id: resizeWidth }
    }
    Behavior on height {
        enabled: indicator.ready && indicator.visible && indicator.motionEnabled
        Glide { id: resizeHeight }
    }
}
