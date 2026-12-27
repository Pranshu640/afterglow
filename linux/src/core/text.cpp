#include "text.h"
#include <QTextBoundaryFinder>

namespace Text {
QVector<int> breaks(const QString& s) {
    QVector<int> out{0};
    if (s.isEmpty()) return out;
    QTextBoundaryFinder f(QTextBoundaryFinder::Grapheme, s);
    int at;
    while ((at = f.toNextBoundary()) != -1) out.append(at);
    return out;
}
int count(const QString& s) { return breaks(s).size() - 1; }

QString fold(const QString& s) {
    const QString d = s.normalized(QString::NormalizationForm_KD).toCaseFolded();
    QString out;
    out.reserve(d.size());
    bool accents = false;
    for (int i = 0; i < d.size(); ++i) {
        uint c = d[i].unicode();
        if (d[i].isHighSurrogate() && i + 1 < d.size()) c = QChar::surrogateToUcs4(d[i], d[++i]);
        const auto script = QChar::script(c);
        const bool mark = QChar::category(c) == QChar::Mark_NonSpacing;
        // Accents go from alphabets that use them as accents. In Hindi or Arabic
        // the same kind of mark is a vowel and has to stay.
        if (mark && accents) continue;
        if (!mark) accents = script == QChar::Script_Latin || script == QChar::Script_Greek || script == QChar::Script_Cyrillic;
        out += QString::fromUcs4(reinterpret_cast<const char32_t*>(&c), 1);
    }
    return out;
}
static QString keep(const QString& s, bool marks) {
    QString out;
    for (int i = 0; i < s.size(); ++i) {
        uint c = s[i].unicode();
        if (s[i].isHighSurrogate() && i + 1 < s.size()) c = QChar::surrogateToUcs4(s[i], s[++i]);
        if (QChar::isLetterOrNumber(c) || (marks && QChar::isMark(c))) out += QString::fromUcs4(reinterpret_cast<const char32_t*>(&c), 1);
    }
    return out.normalized(QString::NormalizationForm_C);
}
QString key(const QString& s) { return keep(fold(s), true); }
QString normalized(const QString& s) { return keep(fold(s), true); }

QVector<Token> tokens(const QString& s) {
    QVector<Token> out;
    const auto at = breaks(s);
    int first = -1;
    for (int i = 0; i + 1 < at.size(); ++i) {
        const bool space = s[at[i]].isSpace();
        if (!space && first < 0) first = i;
        if (space && first >= 0) { out.append({s.mid(at[first], at[i] - at[first]), first}); first = -1; }
    }
    if (first >= 0) out.append({s.mid(at[first]), first});
    return out;
}
}
