import QtQuick
import QtQuick.Controls
import "Frequency.js" as Frequency
import "Typography.js" as Typography

AbstractButton {
    ClickCursor {}
    id: badge
    required property string word
    readonly property string term: word.trim().replace(/\s+/g, " ")
    readonly property bool phrase: Frequency.isPhrase(term)
    property int frequencyRevision: 0
    readonly property real share: {
        frequencyRevision
        return term.length && !phrase ? backend.wordFrequency(term) : 0
    }

    visible: phrase || share > 0
    hoverEnabled: true
    font.pixelSize: Typography.scaled(12, backend.fontSizePercent, Window.window)
    font.weight: Font.DemiBold
    horizontalPadding: 8
    verticalPadding: 4
    implicitWidth: contentItem.implicitWidth + leftPadding + rightPadding
    implicitHeight: contentItem.implicitHeight + topPadding + bottomPadding

    readonly property int tier: Frequency.tier(term, share)
    text: Frequency.label(tier)
    readonly property color tagColor: Frequency.color(tier)

    onTermChanged: lookup.restart()

    Timer {
        id: lookup
        interval: 200
        onTriggered: {
            if (badge.term.length && !badge.phrase && badge.share === 0)
                backend.requestWordFrequency(badge.term)
        }
    }

    Connections {
        target: backend
        function onWordFrequencyChanged(word) {
            if (!badge.phrase && word === badge.term.toLowerCase())
                badge.frequencyRevision++
        }
    }

    contentItem: Text {
        text: badge.text
        textFormat: Text.PlainText
        font: badge.font
        color: badge.tagColor
    }

    background: Rectangle {
        radius: 5
        color: Qt.rgba(badge.tagColor.r, badge.tagColor.g, badge.tagColor.b, badge.hovered ? 0.22 : 0.12)
        border.color: badge.tagColor
        border.width: badge.visualFocus ? 2 : 1
    }

    HoverTip {
        visible: badge.visible && (badge.hovered || badge.visualFocus)
        text: {
            if (phrase)
                return qsTr("Open in Google Books Ngram Viewer")
            if (share <= 0)
                return ""
            const percent = share * 100
            const decimals = Math.max(0, 2 - Math.floor(Math.log10(percent)))
            return qsTr("%1% in %2 · Google Books (English)")
                .arg(percent.toLocaleString(Qt.locale(), "f", decimals)).arg(backend.frequencyYear)
        }
    }
    Accessible.name: text
    onClicked: Qt.openUrlExternally(backend.frequencyPage(term))
}
