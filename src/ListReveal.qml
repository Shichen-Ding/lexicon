import QtQuick

QtObject {
    id: reveal
    required property Flickable view
    property Item item: null
    readonly property bool running: scroll.running
    readonly property bool motionEnabled: backend.animationsEnabled
        && (Application.styleHints.accessibility?.motionPreference ?? 0) !== (Qt.MotionPreference?.ReducedMotion ?? 1)

    function showItem() {
        if (!item || !view.visible || view.height <= 0)
            return
        const top = item.mapToItem(view.contentItem, 0, 0).y
        const bottom = top + Math.min(item.height, view.height)
        const position = view.contentY
        const margin = Math.min(6, Math.max(0, (view.height - item.height) / 2))
        const destination = Math.max(view.originY, Math.min(
            view.originY + Math.max(0, view.contentHeight - view.height),
            top < position + margin ? top - margin
                : bottom > position + view.height - margin ? bottom + margin - view.height : position))

        if (scroll.running && Math.abs(scroll.to - destination) < 0.5)
            return
        scroll.stop()
        if (Math.abs(destination - position) < 0.5)
            return
        if (view.flicking)
            view.cancelFlick()
        if (!motionEnabled) {
            view.contentY = destination
            return
        }
        const longMove = Math.abs(destination - position) > view.height / 2
        scroll.from = position
        scroll.to = destination
        scroll.duration = longMove ? 240 : 155
        scroll.easing.type = longMove ? Easing.InOutCubic : Easing.OutCubic
        scroll.start()
    }

    function cancel() { scroll.stop() }

    onMotionEnabledChanged: if (!motionEnabled && scroll.running) {
        scroll.stop()
        view.contentY = scroll.to
    }

    property NumberAnimation scroll: NumberAnimation {
        target: reveal.view
        property: "contentY"
    }

    property Connections viewChanges: Connections {
        target: reveal.view
        function onMovementStarted() { reveal.cancel() }
        function onVisibleChanged() { if (!reveal.view.visible) reveal.cancel() }
    }
}
