#include "dictionary.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonValue>
#include <QSet>
#include <QStringList>
#include <QUrl>
#include <algorithm>

namespace {

QStringList strings(const QJsonValue &value)
{
    QStringList out;
    for (const QJsonValue &item : value.toArray()) {
        const QString text = item.toString().trimmed();
        if (!text.isEmpty())
            out << text;
    }
    out.removeDuplicates();
    return out;
}

QStringList wordsOf(const QJsonValue &value, const QString &field = QStringLiteral("word"))
{
    QStringList out;
    for (const QJsonValue &item : value.toArray()) {
        const QString text = item.toObject().value(field).toString().trimmed();
        if (!text.isEmpty())
            out << text;
    }
    out.removeDuplicates();
    return out;
}

QVariantMap senseRow(const QJsonObject &sense)
{
    QVariantMap row;
    row["definition"] = sense.value("definition").toString().trimmed();
    row["examples"] = strings(sense.value("examples"));
    row["tags"] = strings(sense.value("tags"));
    row["synonyms"] = strings(sense.value("synonyms"));
    row["antonyms"] = strings(sense.value("antonyms"));
    return row;
}

// Wiktionary nests a sense's refinements under subsenses, so unfold them into
// the same numbered list instead of hiding them.
void appendSenses(const QJsonArray &array, QVariantList *senses)
{
    for (const QJsonValue &value : array) {
        const QJsonObject sense = value.toObject();
        const QVariantMap row = senseRow(sense);
        if (!row.value("definition").toString().isEmpty())
            senses->append(row);
        appendSenses(sense.value("subsenses").toArray(), senses);
    }
}

QStringList pronunciations(const QJsonObject &entry)
{
    QStringList out;
    for (const QJsonValue &value : entry.value("pronunciations").toArray()) {
        const QJsonObject pronunciation = value.toObject();
        if (pronunciation.value("type").toString() != "ipa")
            continue;
        // Wiktionary sometimes stores the same IPA with different Unicode
        // composition; normalize so it isn't shown twice.
        const QString text = pronunciation.value("text").toString().trimmed().normalized(QString::NormalizationForm_C);
        // A trailing dash marks a prefix ("/hə-/"), which reads like a typo.
        if (!text.isEmpty() && !text.endsWith('-'))
            out << text;
    }
    out.removeDuplicates();
    return out;
}

QVariantList parseWiktionary(const QByteArray &body)
{
    const QJsonObject root = QJsonDocument::fromJson(body).object();
    QVariantList entries;
    for (const QJsonValue &value : root.value("entries").toArray()) {
        const QJsonObject entry = value.toObject();
        // The endpoint can mix languages; this app defines English words.
        if (entry.value("language").toObject().value("code").toString() != "en")
            continue;

        QVariantList senses;
        appendSenses(entry.value("senses").toArray(), &senses);
        if (senses.isEmpty())
            continue;

        QVariantMap out;
        out["partOfSpeech"] = entry.value("partOfSpeech").toString();
        out["pronunciations"] = pronunciations(entry);
        out["forms"] = wordsOf(entry.value("forms"));
        out["senses"] = senses;
        out["synonyms"] = strings(entry.value("synonyms"));
        out["antonyms"] = strings(entry.value("antonyms"));
        entries << out;
    }
    return entries;
}

QVariantList parseFreeDictionary(const QByteArray &body)
{
    const QJsonArray root = QJsonDocument::fromJson(body).array();
    QVariantList entries;
    for (const QJsonValue &value : root) {
        const QJsonObject item = value.toObject();

        QStringList pronunciations;
        const QString phonetic = item.value("phonetic").toString().trimmed();
        if (!phonetic.isEmpty())
            pronunciations << phonetic;
        for (const QJsonValue &p : item.value("phonetics").toArray()) {
            const QString text = p.toObject().value("text").toString().trimmed();
            if (!text.isEmpty())
                pronunciations << text;
        }
        pronunciations.removeDuplicates();

        for (const QJsonValue &meaningValue : item.value("meanings").toArray()) {
            const QJsonObject meaning = meaningValue.toObject();
            QVariantList senses;
            QStringList synonyms = strings(meaning.value("synonyms"));
            QStringList antonyms = strings(meaning.value("antonyms"));
            for (const QJsonValue &definitionValue : meaning.value("definitions").toArray()) {
                const QJsonObject definition = definitionValue.toObject();
                QVariantMap row;
                row["definition"] = definition.value("definition").toString().trimmed();
                const QString example = definition.value("example").toString().trimmed();
                row["examples"] = example.isEmpty() ? QStringList{} : QStringList{example};
                row["tags"] = QStringList{};
                synonyms << strings(definition.value("synonyms"));
                antonyms << strings(definition.value("antonyms"));
                if (!row.value("definition").toString().isEmpty())
                    senses << row;
            }
            if (senses.isEmpty())
                continue;
            synonyms.removeDuplicates();
            antonyms.removeDuplicates();

            QVariantMap out;
            out["partOfSpeech"] = meaning.value("partOfSpeech").toString();
            out["pronunciations"] = pronunciations;
            out["forms"] = QStringList{};
            out["senses"] = senses;
            out["synonyms"] = synonyms;
            out["antonyms"] = antonyms;
            entries << out;
        }
    }
    return entries;
}

QString cambridgeSlug(const QString &word)
{
    return word.simplified().toLower().replace(' ', '-');
}

QVariantList parseCambridge(const QString &word, const QByteArray &body)
{
    const auto root = QJsonDocument::fromJson(body).object();
    const QString headword = cambridgeSlug(root.value("word").toString());
    if (headword.isEmpty() || headword != cambridgeSlug(word))
        return {};

    QStringList parts;
    QHash<QString, QVariantList> senses;
    for (const auto &value : root.value("definition").toArray()) {
        const auto sense = value.toObject();
        const QString definition = sense.value("text").toString().trimmed();
        if (definition.isEmpty())
            continue;
        const QString part = sense.value("pos").toString().trimmed();
        if (!senses.contains(part))
            parts << part;
        auto &rows = senses[part];
        const auto existing = std::find_if(rows.begin(), rows.end(), [&definition](const auto &row) {
            return row.toMap().value("definition") == definition;
        });
        const auto examples = wordsOf(sense.value("example"), "text");
        if (existing == rows.end()) {
            rows << QVariantMap{{"definition", definition}, {"examples", examples}};
        } else {
            auto row = existing->toMap();
            auto merged = row.value("examples").toStringList() + examples;
            merged.removeDuplicates();
            row["examples"] = merged;
            *existing = row;
        }
    }

    const auto pronunciation = root.value("pronunciation").toArray();
    const auto forms = wordsOf(root.value("verbs"), "text");
    QVariantList entries;
    for (const auto &part : parts) {
        QStringList ipa;
        for (const auto &value : pronunciation) {
            const auto sound = value.toObject();
            const auto labels = sound.value("pos").toString().split(',');
            if (std::none_of(labels.cbegin(), labels.cend(), [&part](const QString &label) {
                    return label.trimmed() == part;
                }))
                continue;
            const auto text = sound.value("pron").toString().trimmed();
            if (!text.isEmpty())
                ipa << text;
        }
        ipa.removeDuplicates();
        entries << QVariantMap{{"partOfSpeech", part}, {"pronunciations", ipa},
                               {"forms", part == parts.constFirst() ? forms : QStringList{}},
                               {"senses", senses.value(part)}, {"synonyms", QStringList{}},
                               {"antonyms", QStringList{}}};
    }
    return entries;
}

QString partOfSpeechName(const QString &code)
{
    if (code == "n")
        return "noun";
    if (code == "v")
        return "verb";
    if (code == "adj")
        return "adjective";
    if (code == "adv")
        return "adverb";
    return code;
}

// Datamuse answers with neighbours too, so keep only the word that was asked
// for, and regroup its WordNet definitions by part of speech.
QVariantList parseDatamuse(const QString &word, const QByteArray &body)
{
    const QJsonArray root = QJsonDocument::fromJson(body).array();
    QJsonObject match;
    for (const QJsonValue &value : root) {
        const QJsonObject item = value.toObject();
        if (item.value("word").toString().compare(word, Qt::CaseInsensitive) == 0) {
            match = item;
            break;
        }
    }
    if (match.isEmpty())
        return {};

    QStringList order;
    QHash<QString, QVariantList> senses;
    for (const QJsonValue &value : match.value("defs").toArray()) {
        const QString line = value.toString();
        const int tab = line.indexOf('\t');
        const QString code = tab > 0 ? line.left(tab).trimmed() : QString();
        const QString definition = (tab > 0 ? line.mid(tab + 1) : line).trimmed();
        if (definition.isEmpty())
            continue;
        const QString part = partOfSpeechName(code);
        if (!senses.contains(part))
            order << part;
        QVariantMap row;
        row["definition"] = definition;
        row["examples"] = QStringList{};
        row["tags"] = QStringList{};
        row["synonyms"] = QStringList{};
        row["antonyms"] = QStringList{};
        senses[part] << row;
    }

    QVariantList entries;
    for (const QString &part : order) {
        QVariantMap out;
        out["partOfSpeech"] = part;
        out["pronunciations"] = QStringList{};
        out["forms"] = QStringList{};
        out["senses"] = senses.value(part);
        out["synonyms"] = QStringList{};
        out["antonyms"] = QStringList{};
        entries << out;
    }
    return entries;
}

} // namespace

namespace Dictionary {

QList<DictionarySource> sources()
{
    return {
        {QStringLiteral("wiktionary"), QStringLiteral("Wiktionary"),
         QStringLiteral("https://en.wiktionary.org/")},
        {QStringLiteral("freedictionary"), QStringLiteral("Free Dictionary"),
         QStringLiteral("https://dictionaryapi.dev/")},
        {QStringLiteral("wordnet"), QStringLiteral("WordNet"),
         QStringLiteral("https://www.datamuse.com/api/")},
        {QStringLiteral("cambridge"), QStringLiteral("Cambridge"),
         QStringLiteral("https://dictionary.cambridge.org/")},
    };
}

QString sourceName(const QString &id)
{
    for (const auto &source : sources())
        if (source.id == id)
            return source.name;
    return id;
}

QString url(const QString &source, const QString &word)
{
    if (source == "cambridge") {
        const QString slug = cambridgeSlug(word);
        return "https://dictionary-api.eliaschen.dev/api/dictionary/en/"
            + QString::fromLatin1(QUrl::toPercentEncoding(slug));
    }
    const QString encoded = QString::fromLatin1(QUrl::toPercentEncoding(word.trimmed()));
    if (source == "freedictionary")
        return "https://api.dictionaryapi.dev/api/v2/entries/en/" + encoded;
    if (source == "wordnet")
        return "https://api.datamuse.com/words?sp=" + encoded + "&md=dpf&max=1";
    return "https://freedictionaryapi.com/api/v1/entries/en/" + encoded;
}

QVariantList parse(const QString &source, const QString &word, const QByteArray &body)
{
    if (source == "freedictionary")
        return parseFreeDictionary(body);
    if (source == "wordnet")
        return parseDatamuse(word, body);
    if (source == "cambridge")
        return parseCambridge(word, body);
    return parseWiktionary(body);
}

} // namespace Dictionary
