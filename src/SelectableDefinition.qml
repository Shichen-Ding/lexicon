import QtQuick

TextEdit {
    id: definition
    required property string markup
    property color linkColor: theme.accent
    property int lineSpacingPercent: 100

    text: '<p style="margin: 0; line-height: ' + lineSpacingPercent + '%;">'
        + markup.replace(/<a /g, '<a style="color: ' + linkColor.toString() + ';" ') + '</p>'
    textFormat: TextEdit.RichText
    color: "#e9e9ec"
    readOnly: true
    selectByMouse: true
    wrapMode: TextEdit.Wrap
    selectionColor: theme.accent
    selectedTextColor: theme.accentForeground

    WordLinkPreview {
        link: definition.hoveredLink
        hoverPosition: linkHover.point.position
    }

    HoverHandler {
        id: linkHover
        cursorShape: definition.hoveredLink ? Qt.PointingHandCursor : Qt.IBeamCursor
    }
}
