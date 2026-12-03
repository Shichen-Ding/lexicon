import QtQuick
import QtQuick.Controls

HoverTip {
    id: preview
    required property string link
    visible: text.length > 0
    width: Math.min(300, implicitWidth)

    text: {
        if (!link)
            return ""
        const word = decodeURIComponent(link).toLowerCase()
        const entry = backend.notebook.find(item => item.word.toLowerCase() === word)
        const definition = entry?.senses?.[0]?.definition
        if (!definition)
            return ""
        const summary = definition.replace(/\s+/g, " ").trim()
        if (summary.length <= 150)
            return summary
        const space = summary.lastIndexOf(" ", 149)
        return summary.slice(0, space > 100 ? space : 149) + "…"
    }

    contentItem: Label {
        text: preview.text
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        font: preview.font
    }
}
