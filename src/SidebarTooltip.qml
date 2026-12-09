import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import "Typography.js" as Typography

Rectangle {
    id: tip
    required property Item rail
    property Item pendingItem: null
    property string pendingText: ""
    property Item anchorItem: null
    property real progress: 0
    readonly property int gap: 8
    readonly property bool motionEnabled: backend.animationsEnabled
        && (Application.styleHints.accessibility?.motionPreference ?? 0) !== (Qt.MotionPreference?.ReducedMotion ?? 1)

    objectName: "sidebarTooltip"
    visible: progress > 0
    opacity: progress
    z: 100
    width: caption.implicitWidth + 16
    height: caption.implicitHeight + 10
    radius: Math.min(5, theme.radius)
    color: rail.Material.dialogColor
    border.color: "#2a2a33"

    readonly property real rightEdge: rail.parent.mapToItem(parent, rail.x + rail.width, 0).x
    readonly property bool opensRight: rightEdge + gap + width <= parent.width
    x: opensRight ? rightEdge + gap : rightEdge - rail.width - gap - width
    y: {
        if (!anchorItem)
            return 0
        const center = anchorItem.parent.mapToItem(parent, 0, anchorItem.y + anchorItem.height / 2).y
        return Math.max(4, Math.min(parent.height - height - 4, center - height / 2))
    }
    transform: Translate { x: (tip.opensRight ? -4 : 4) * (1 - tip.progress) }

    function begin(item, text) {
        pendingItem = item
        pendingText = text
        delay.restart()
    }

    function leave(item) {
        if (pendingItem === item) {
            delay.stop()
            pendingItem = null
        }
        if (anchorItem === item)
            fadeTo(0)
    }

    function suppress() {
        delay.stop()
        pendingItem = null
        fade.stop()
        progress = 0
    }

    function fadeTo(value) {
        fade.stop()
        if (!motionEnabled || progress === value) {
            progress = value
            return
        }
        fade.to = value
        fade.duration = value ? 150 : 90
        fade.start()
    }

    onMotionEnabledChanged: if (!motionEnabled && fade.running)
        fade.complete()

    Label {
        id: caption
        anchors.centerIn: parent
        color: rail.Material.foreground
        font.pixelSize: Typography.scaled(13, backend.fontSizePercent, Window.window)
        textFormat: Text.PlainText
    }

    Timer {
        id: delay
        interval: 500
        onTriggered: {
            tip.anchorItem = tip.pendingItem
            caption.text = tip.pendingText
            tip.fadeTo(1)
        }
    }

    NumberAnimation {
        id: fade
        target: tip
        property: "progress"
        easing.type: Easing.OutCubic
    }
}
