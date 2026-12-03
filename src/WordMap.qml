import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "WordGroups.js" as WordGroups
import "Typography.js" as Typography

Column {
    id: map
    required property var entries
    required property var linkTargets
    signal wordRequested(string word)
    spacing: 12

    readonly property bool showingFamilies: categories.currentIndex === 0
    readonly property var topics: showingFamilies
        ? WordGroups.families(entries) : WordGroups.synonyms(entries, linkTargets)

    readonly property var matches: {
        const query = filter.text.trim().toLowerCase()
        return query ? topics.filter(group => group.term.includes(query)
            || group.words.some(word => word.toLowerCase().includes(query))) : topics
    }
    readonly property var selectedTopic: matches[picker.currentIndex]

    PageHeading {
        width: parent.width
        page: "wordbook"
        title: qsTr("Wordbook - Map")
    }

    TabBar {
        id: categories
        width: parent.width
        onCurrentIndexChanged: {
            if (picker)
                picker.currentIndex = map.matches.length ? 0 : -1
        }

        TabButton {
            text: qsTr("Immediate family")
            ClickCursor {}
        }

        TabButton {
            text: qsTr("Synonyms")
            ClickCursor {}
        }
    }

    Label {
        width: parent.width
        text: map.showingFamilies
            ? qsTr("A saved base word and its related forms.")
            : qsTr("Possible synonyms suggested by short saved definitions.")
        wrapMode: Text.Wrap
        opacity: 0.78
    }

    Flow {
        width: parent.width
        spacing: 8
        visible: map.topics.length > 0

        TextField {
            id: filter
            width: Math.min(220, map.width)
            placeholderText: qsTr("Find a group or word")
            Accessible.name: placeholderText
            selectByMouse: true
            onTextEdited: picker.currentIndex = map.matches.length ? 0 : -1
        }

        ComboBox {
            id: picker
            width: Math.min(220, map.width)
            model: map.matches
            textRole: "term"
            enabled: count > 0
            Accessible.name: qsTr("Related word group")
            ClickCursor {}
        }
    }

    Label {
        width: parent.width
        visible: !map.selectedTopic
        text: map.topics.length ? qsTr("No matching groups.")
            : map.showingFamilies ? qsTr("No saved word families yet.") : qsTr("No suggested synonym groups yet.")
        wrapMode: Text.Wrap
        opacity: 0.78
    }

    Item {
        id: chart
        width: map.width
        height: branches.y + branches.height
        visible: !!map.selectedTopic

        Canvas {
            id: connections
            anchors.fill: parent
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                if (!map.selectedTopic)
                    return
                ctx.strokeStyle = theme.tintedGray("#585864", theme.accent)
                ctx.lineWidth = 1
                const middle = width / 2
                for (let i = 0; i < wordButtons.count; ++i) {
                    const button = wordButtons.itemAt(i)
                    if (!button)
                        continue
                    const end = button.mapToItem(chart, button.width / 2, 0)
                    ctx.beginPath()
                    ctx.moveTo(middle, topicNode.height)
                    ctx.lineTo(middle, end.y - 8)
                    ctx.lineTo(end.x, end.y - 8)
                    ctx.lineTo(end.x, end.y)
                    ctx.stroke()
                }
            }
        }

        Rectangle {
            id: topicNode
            width: Math.min(chart.width, topicLabel.implicitWidth + 36)
            height: topicLabel.implicitHeight + 18
            anchors.horizontalCenter: parent.horizontalCenter
            color: theme.tintedGray("#22222a", theme.accent)
            border.color: theme.accent
            radius: 8

            Label {
                id: topicLabel
                anchors.fill: parent
                anchors.margins: 8
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: map.selectedTopic?.term || ""
                textFormat: Text.PlainText
                font.pixelSize: Typography.scaled(19, backend.fontSizePercent, Window.window)
                font.weight: Font.DemiBold
                wrapMode: Text.Wrap
            }
        }

        Grid {
            id: branches
            width: parent.width
            y: topicNode.height + 24
            columns: Math.max(1, Math.min(4, Math.floor(width / 115), wordButtons.count))
            columnSpacing: 8
            rowSpacing: 14
            onPositioningComplete: connections.requestPaint()

            Repeater {
                id: wordButtons
                model: map.selectedTopic?.words || []

                Button {
                    required property string modelData
                    width: (branches.width - (branches.columns - 1) * branches.columnSpacing) / branches.columns
                    text: modelData
                    ClickCursor {}
                    contentItem: Label {
                        text: parent.text
                        textFormat: Text.PlainText
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        wrapMode: Text.Wrap
                    }
                    onClicked: map.wordRequested(modelData)
                }
            }
        }
    }
}
