.pragma library

function isPhrase(word) {
    return /\S\s+\S/.test(word.trim())
}

function tier(word, share) {
    if (isPhrase(word))
        return 5
    if (share >= 0.0001)
        return 4
    if (share >= 0.00001)
        return 3
    if (share >= 0.000001)
        return 2
    if (share >= 0.0000001)
        return 1
    return share > 0 ? 0 : 6
}

function label(tier) {
    switch (tier) {
    case 0: return qsTr("Legendary")
    case 1: return qsTr("Epic")
    case 2: return qsTr("Rare")
    case 3: return qsTr("Uncommon")
    case 4: return qsTr("Common")
    case 5: return qsTr("Phrase")
    default: return qsTr("No frequency data")
    }
}

function color(tier) {
    return ["#ff6666", "#ffc093", "#f4dd83", "#a6cdff", "#a1dea6", "#d0d0d7", "#9898a2"][tier]
}
