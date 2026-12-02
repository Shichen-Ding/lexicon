.pragma library

function orderedGroups(groups) {
    return groups.sort((a, b) => a.term.localeCompare(b.term))
}

function families(entries) {
    const suffixes = ["able", "al", "ed", "er", "ers", "ful", "ible", "ing", "ion", "ions", "ist",
                      "ive", "ively", "ivity", "less", "ly", "ment", "ments", "ness", "or", "ors", "s"]
    const words = new Map(entries.map(entry => [entry.word.toLowerCase(), entry.word]))
    const groups = []
    for (const [base, original] of words) {
        if (!/^[a-z]{4,}$/.test(base))
            continue
        const relatives = new Set()
        for (const suffix of suffixes) {
            const stems = [base]
            if (/^[aeiou]/.test(suffix) && base.endsWith("e"))
                stems.push(base.slice(0, -1))
            if (/[^aeiou]y$/.test(base) && suffix !== "ing")
                stems.push(base.slice(0, -1) + "i")
            for (const stem of stems) {
                const relative = words.get(stem + suffix)
                if (relative)
                    relatives.add(relative)
            }
        }
        if (relatives.size)
            groups.push({ term: original, words: Array.from(relatives).sort((a, b) => a.localeCompare(b)) })
    }
    return orderedGroups(groups)
}

function synonyms(entries, linkTargets) {
    const modifiers = new Set(("a an the to any quite rather very somewhat fairly slightly extremely "
        + "especially particularly unusually exceedingly intensely highly more less most too really").split(" "))
    const byGloss = new Map()
    const headwords = new Map(entries.map(entry => [entry.word.toLowerCase(), entry]))
    for (const entry of entries) {
        for (const sense of entry.senses || []) {
            const definition = sense.definition.toLowerCase()
            const part = (sense.partOfSpeech || "").toLowerCase()
            const tags = definition.match(/^(?:\s*\([^)]*\))+/)?.[0] || ""
            const weather = /\b(weather|meteorology)\b/.test(tags)
            const gloss = definition.slice(tags.length).split(/[;.!?]|\bor\b/, 1)[0]
            const tokens = (gloss.match(/[a-z][a-z'-]*/g) || []).filter(token => !modifiers.has(token))
            if (tokens.length !== 1 || tokens[0].length < 3)
                continue
            const term = (linkTargets.get(tokens[0]) || tokens[0]).toLowerCase()
            const key = part + "/" + term
            if (!byGloss.has(key))
                byGloss.set(key, { term, part, weather: false, words: new Set() })
            const group = byGloss.get(key)
            group.weather = group.weather || weather
            group.words.add(entry.word)
        }
    }

    const result = []
    for (const group of byGloss.values()) {
        const headword = headwords.get(group.term)
        if (headword && (headword.senses || []).some(sense => (sense.partOfSpeech || "").toLowerCase() === group.part))
            group.words.add(headword.word)
        if (group.words.size > 1) {
            result.push({
                term: group.weather ? qsTr("%1 (weather)").arg(group.term) : group.term,
                words: Array.from(group.words).sort((a, b) => a.localeCompare(b))
            })
        }
    }
    return orderedGroups(result)
}
