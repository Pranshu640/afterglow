#pragma once
#include <QString>
#include <QStringList>
#include <QVector>

// Lyrics are measured in characters as people see them, not in code units, so
// a Hindi vowel sign or an emoji counts the same way here as on the Mac.
namespace Text {
QVector<int> breaks(const QString& s);        // offsets of every character, plus the end
int count(const QString& s);
// Lowercase without accents, letters and digits only.
QString fold(const QString& s);
QString key(const QString& s);                // for comparing words
QString normalized(const QString& s);         // for comparing titles
struct Token { QString text; int start; };    // start is in characters
QVector<Token> tokens(const QString& s);
}
