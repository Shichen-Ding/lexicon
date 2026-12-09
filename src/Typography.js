.pragma library

var sectionLabelSize = 16
var minimumWindowScale = 0.8

function windowFontScale(width, height) {
    const widthScale = 1 - 0.2 * Math.max(0, 820 - width) / (820 - 340)
    const heightScale = 1 - 0.1 * Math.max(0, 480 - height) / (480 - 300)
    return Math.max(minimumWindowScale, Math.min(widthScale, heightScale))
}

function emphasizedNumber(family, value) {
    const escaped = String(value).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
    return escaped.replace(/[0-9]+/g, digits => '<font face="' + family + '">' + digits + '</font>')
}

function scaled(size, percent, window) {
    const preferredSize = Math.round(size * percent / 100)
    const scale = window?.responsiveFontScale ?? 1
    return Math.max(Math.ceil(preferredSize * minimumWindowScale), Math.round(preferredSize * scale))
}
