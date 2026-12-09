import QtQuick

Rectangle {
    id: fill
    required property bool motionEnabled
    required property bool pressed
    required property bool hoverActive
    required property color ink
    property color selectionInk: "transparent"
    property bool selected: false
    property real selectionOpacity: selected ? 1 : 0
    property real interactionOpacity: pressed ? 1 : hoverActive ? 0.75 : 0

    radius: height / 2
    transformOrigin: Item.Center
    color: Qt.tint(
        Qt.rgba(selectionInk.r, selectionInk.g, selectionInk.b, selectionInk.a * selectionOpacity),
        Qt.rgba(ink.r, ink.g, ink.b, ink.a * interactionOpacity))

    onSelectedChanged: if (selected && motionEnabled) {
        if (selectionOpacity === 0)
            scale = 0.94
        grow.start()
    }

    onMotionEnabledChanged: if (!motionEnabled) {
        grow.stop()
        scale = 1
        selectionFade.complete()
        hoverFade.complete()
    }

    Behavior on selectionOpacity {
        enabled: fill.motionEnabled
        NumberAnimation { id: selectionFade; duration: 165; easing.type: Easing.OutCubic }
    }

    Behavior on interactionOpacity {
        enabled: fill.motionEnabled
        NumberAnimation { id: hoverFade; duration: 120; easing.type: Easing.OutCubic }
    }

    NumberAnimation on scale {
        id: grow
        running: false
        to: 1
        duration: 165
        easing.type: Easing.OutCubic
    }
}
