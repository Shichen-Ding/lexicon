import QtQuick
import QtQuick.Controls

Item {
    id: settingsScrollHint
    required property ScrollView scrollView
    required property color backgroundColor
    parent: scrollView
    z: 2
    anchors.left: parent.left
    anchors.leftMargin: scrollView.leftPadding
    anchors.bottom: parent.bottom
    anchors.bottomMargin: scrollView.bottomPadding
    width: scrollView.availableWidth
    height: Math.min(34, scrollView.availableHeight)

    readonly property Flickable viewport: scrollView.contentItem
    readonly property real bottomY: viewport
        ? viewport.originY + Math.max(0, viewport.contentHeight - viewport.height) : 0
    readonly property bool canScrollDown: !!viewport && bottomY - viewport.contentY > 1
    onBottomYChanged: {
        if (settingsScrollStep.running && settingsScrollStep.to > bottomY) {
            settingsScrollStep.stop()
            viewport.returnToBounds()
        }
    }
    opacity: canScrollDown ? 1 : 0
    visible: opacity > 0

    function stop() { settingsScrollStep.stop() }

    Behavior on opacity {
        NumberAnimation { duration: 150 }
    }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop {
                position: 0
                color: Qt.rgba(settingsScrollHint.backgroundColor.r,
                    settingsScrollHint.backgroundColor.g, settingsScrollHint.backgroundColor.b, 0)
            }
            GradientStop { position: 1; color: settingsScrollHint.backgroundColor }
        }
    }

    ToolButton {
        objectName: "settingsScrollDown"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        width: 28
        height: 23
        padding: 0
        background: null
        display: AbstractButton.IconOnly
        icon.source: "qrc:/icons/chevron-down.svg"
        icon.width: 14
        icon.height: 14
        icon.color: "#b8b8c4"
        enabled: settingsScrollHint.canScrollDown
        Accessible.name: qsTr("Scroll down")
        ClickCursor {}
        onClicked: {
            settingsScrollStep.stop()
            const viewport = settingsScrollHint.viewport
            settingsScrollStep.to = Math.min(settingsScrollHint.bottomY,
                viewport.contentY + viewport.height * 0.7)
            settingsScrollStep.start()
        }
    }

    NumberAnimation {
        id: settingsScrollStep
        target: settingsScrollHint.viewport
        property: "contentY"
        duration: 220
        easing.type: Easing.OutCubic
    }

    Connections {
        target: settingsScrollHint.viewport
        function onMovementStarted() { settingsScrollStep.stop() }
    }
}
