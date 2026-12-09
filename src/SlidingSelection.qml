import QtQuick
import QtQuick.Controls

Rectangle {
    id: indicator
    required property Item selectedItem
    property var boundsFor: (item) => Qt.rect(item.x, item.y, item.width, item.height)
    readonly property rect selectedBounds: selectedItem ? boundsFor(selectedItem) : Qt.rect(0, 0, 0, 0)
    property bool ready: false
    readonly property bool motionEnabled: backend.animationsEnabled
        && (Application.styleHints.accessibility?.motionPreference ?? 0) !== (Qt.MotionPreference?.ReducedMotion ?? 1)

    visible: !!selectedItem
    x: selectedBounds.x
    y: selectedBounds.y
    width: selectedBounds.width
    height: selectedBounds.height

    function coverage(item) {
        if (!motionEnabled)
            return item === selectedItem ? 1 : 0
        const bounds = boundsFor(item)
        const overlapWidth = Math.max(0, Math.min(x + width, bounds.x + bounds.width) - Math.max(x, bounds.x))
        const overlapHeight = Math.max(0, Math.min(y + height, bounds.y + bounds.height) - Math.max(y, bounds.y))
        const itemArea = Math.max(1, bounds.width * bounds.height)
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
