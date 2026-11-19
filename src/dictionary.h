#pragma once

#include <QByteArray>
#include <QList>
#include <QString>
#include <QVariantList>

// One switchable dictionary source: where to ask and where to send people who
// want to know where the words come from.
struct DictionarySource {
    QString id;
    QString name;
    QString page;
};

namespace Dictionary {
QList<DictionarySource> sources();
QString sourceName(const QString &id);

// The request that answers one word in one source.
QString url(const QString &source, const QString &word);

// Reads a source's answer into the shape the window draws: one entry per part
// of speech, each with numbered senses, examples, and synonyms. Empty when the
// word isn't listed; a malformed answer also reads as empty, so the caller
// reports "no definitions" rather than guessing.
QVariantList parse(const QString &source, const QString &word, const QByteArray &body);
}
