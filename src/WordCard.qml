import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "Typography.js" as Typography

Rectangle {
    id: card
    required property var entry
    required property var wordsBySentence
    required property var linkTargets
    required property string linkSignature
    property var highlightText: null
    property color deleteColor: "#ff777e"
    signal lookupRequested(string word)
    signal deleteRequested(string word)
    signal wordLinkActivated(string word)

    color: "#17171b"
    border.color: frequencyBadge.visible ? frequencyBadge.tagColor : "#2a2a33"
    border.width: frequencyBadge.visible ? 2 : 1
    radius: Math.min(8, theme.radius)

    function dateLabel(timestamp, format) {
        if (!timestamp)
            return ""
        const date = new Date(timestamp)
        return isNaN(date.getTime()) ? "" : format.arg(date.toLocaleDateString(Qt.locale(), Locale.ShortFormat))
    }

    ScrollView {
        id: cardScroll
        anchors.fill: parent
        anchors.margins: 14
        clip: true
        contentWidth: availableWidth
        contentHeight: entryContent.implicitHeight + 2 * entryContent.contentInset
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        ScrollBar.vertical.policy: ScrollBar.AsNeeded
        readonly property string displayedWord: card.entry?.word ?? ""
        onDisplayedWordChanged: {
            if (contentItem)
                contentItem.contentY = 0
        }

        Column {
            id: entryContent
            readonly property int contentInset: 6
            width: Math.max(0, cardScroll.availableWidth - 2 * contentInset)
            x: contentInset
            y: contentInset
            spacing: 6

            RowLayout {
                width: parent.width
                visible: frequencyBadge.visible || encounteredDate.text.length > 0
                spacing: 8

                FrequencyBadge {
                    id: frequencyBadge
                    word: card.visible && card.entry ? card.entry.word : ""
                }

                Label {
                    id: encounteredDate
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: card.entry ? card.dateLabel(card.entry.created, qsTr("Encountered %1")) : ""
                    horizontalAlignment: Text.AlignRight
                    wrapMode: Text.Wrap
                    opacity: 0.72
                    font.pixelSize: Typography.scaled(12, backend.fontSizePercent, Window.window)

                    HoverHandler { id: encounteredHover }
                    HoverTip {
                        text: card.entry ? card.dateLabel(card.entry.updated, qsTr("Updated %1")) : ""
                        visible: encounteredHover.hovered && text.length > 0
                    }
                }
            }

            Label {
                width: parent.width
                text: card.entry ? card.entry.word : ""
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                font.pixelSize: Typography.scaled(39, backend.fontSizePercent, Window.window)
                font.weight: Font.DemiBold
            }

            Component {
                id: wordActions

                Flow {
                    spacing: 4

                    ToolButton {
                        ClickCursor {}
                        text: qsTr("Look up")
                        font.pixelSize: Typography.scaled(12, backend.fontSizePercent, Window.window)
                        horizontalPadding: 7
                        onClicked: card.lookupRequested(card.entry.word)
                    }

                    ToolButton {
                        ClickCursor {}
                        Material.foreground: card.deleteColor
                        text: qsTr("Delete")
                        font.pixelSize: Typography.scaled(12, backend.fontSizePercent, Window.window)
                        horizontalPadding: 7
                        onClicked: card.deleteRequested(card.entry.word)
                    }
                }
            }

            Loader {
                width: parent.width
                active: !!card.entry && !(card.entry.senses || []).length
                visible: active
                sourceComponent: wordActions
            }

            Repeater {
                model: card.entry ? card.entry.senses : []
                delegate: ColumnLayout {
                    id: meaning
                    required property var modelData
                    required property int index
                    width: parent.width
                    spacing: 6

                    Rectangle {
                        visible: meaning.index > 0
                        Layout.fillWidth: true
                        Layout.topMargin: 4
                        Layout.bottomMargin: 4
                        implicitHeight: 1
                        color: "#34343c"
                    }

                    Label {
                        Layout.fillWidth: true
                        visible: text.length > 0
                        text: meaning.modelData.contextualDefinition ? qsTr("AI definition in context")
                        : meaning.modelData.partOfSpeech
                        textFormat: Text.PlainText
                        color: theme.accent
                    }

                    SentenceNotes {
                        id: savedSenseNotes
                        Layout.fillWidth: true
                        word: card.entry ? card.entry.word : ""
                        definition: meaning.modelData.originalDefinition ?? meaning.modelData.definition
                        partOfSpeech: meaning.modelData.partOfSpeech
                        sentences: meaning.modelData.sentences
                        wordsBySentence: card.wordsBySentence
                        linkTargets: card.linkTargets
                        linkSignature: card.linkSignature
                        highlightText: card.highlightText
                        onWordLinkActivated: (word) => card.wordLinkActivated(word)

                        definitionActionAlwaysVisible: !!meaning.modelData.originalDefinition
                        definitionAction: definitionActionAlwaysVisible ? restoreAction : null
                        property bool restoreFailed: false

                        Component {
                            id: restoreAction

                            ToolButton {
                                flat: true
                                padding: 6
                                icon.source: "qrc:/icons/undo.svg"
                                icon.width: 20
                                icon.height: 20
                                icon.color: hovered ? theme.tintedGray("#e9e9ec", theme.accent) : theme.tintedGray("#9898a2", theme.accent)
                                Accessible.name: qsTr("Restore original definition")
                                ClickCursor {}
                                HoverTip {
                                    text: parent.Accessible.name
                                    visible: parent.hovered
                                }
                                onClicked: savedSenseNotes.restoreFailed = !backend.restoreDefinition(
                                    savedSenseNotes.word, savedSenseNotes.partOfSpeech, savedSenseNotes.definition)
                            }
                        }

                        definitionContent: Label {
                            text: savedSenseNotes.linkedDefinition(meaning.modelData.definition)
                            textFormat: Text.StyledText
                            linkColor: theme.accent
                            wrapMode: Text.Wrap
                            font.pixelSize: Typography.scaled(17, backend.fontSizePercent, Window.window)
                            onLinkActivated: (link) => card.wordLinkActivated(decodeURIComponent(link))
                            WordLinkPreview {
                                link: parent.hoveredLink
                                hoverPosition: wordLinkHover.point.position
                            }
                            HoverHandler {
                                id: wordLinkHover
                                cursorShape: parent.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor
                            }
                        }

                        afterDefinition: Column {
                            spacing: 4

                            Label {
                                width: parent.width
                                visible: savedSenseNotes.restoreFailed
                                text: qsTr("Could not restore the original definition. Try again.")
                                color: "#ff9ba0"
                                wrapMode: Text.Wrap
                            }

                            Loader {
                                width: parent.width
                                active: meaning.index === 0
                                visible: active
                                sourceComponent: wordActions
                            }

                            Rectangle {
                                width: parent.width
                                height: 1
                                color: "#34343c"
                            }
                        }
                    }
                }
            }
        }
    }
}
