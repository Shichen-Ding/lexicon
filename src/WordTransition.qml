import QtQuick

ParallelAnimation {
    id: transition
    required property Item surface
    required property string word
    readonly property bool enabled: backend.animationsEnabled && surface.visible
        && (Application.styleHints.accessibility?.motionPreference ?? 0) !== (Qt.MotionPreference?.ReducedMotion ?? 1)
    property string previousWord: ""

    onWordChanged: {
        if (!word.length || word === previousWord)
            return
        if (previousWord.length && enabled)
            restart()
        previousWord = word
    }

    onEnabledChanged: if (!enabled && running) {
        stop()
        surface.opacity = 1
        surface.scale = 1
    }

    NumberAnimation {
        target: transition.surface
        property: "opacity"
        from: 0.55
        to: 1
        duration: 175
        easing.type: Easing.OutCubic
    }

    NumberAnimation {
        target: transition.surface
        property: "scale"
        from: 0.99
        to: 1
        duration: 175
        easing.type: Easing.OutCubic
    }
}
