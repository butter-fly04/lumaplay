#include "playlisttools.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QRegularExpression>
#include <QTextStream>
#include <QVariantMap>

namespace {

const QStringList &mediaFilters()
{
    static const QStringList filters = {
        QStringLiteral("*.mp4"), QStringLiteral("*.mkv"), QStringLiteral("*.webm"),
        QStringLiteral("*.avi"), QStringLiteral("*.mov"), QStringLiteral("*.m4v"),
        QStringLiteral("*.wmv"), QStringLiteral("*.flv"), QStringLiteral("*.ts"),
        QStringLiteral("*.m2ts"), QStringLiteral("*.mpg"), QStringLiteral("*.mpeg"),
        QStringLiteral("*.3gp"), QStringLiteral("*.mp3"), QStringLiteral("*.flac"),
        QStringLiteral("*.wav"), QStringLiteral("*.m4a"), QStringLiteral("*.ogg"),
        QStringLiteral("*.opus"), QStringLiteral("*.aac"), QStringLiteral("*.wma"),
        QStringLiteral("*.aiff"),
    };
    return filters;
}

QVariantMap entry(const QUrl &url, const QString &title)
{
    QVariantMap map;
    map.insert(QStringLiteral("url"), url.toString());
    map.insert(QStringLiteral("title"), title.isEmpty() ? url.fileName() : title);
    return map;
}

// Resolves one playlist line. Lines may be absolute paths, file URLs, remote
// URLs or paths relative to the playlist file.
QUrl resolveEntry(const QString &line, const QUrl &base, const QString &baseDir)
{
    if (line.contains(QStringLiteral("://")))
        return QUrl(line);
    if (line.startsWith(QLatin1Char('/')))
        return QUrl::fromLocalFile(line);
    if (!baseDir.isEmpty())
        return QUrl::fromLocalFile(QDir(baseDir).absoluteFilePath(line));
    return base.resolved(QUrl(line));
}

QVariantList parseM3u(const QString &text, const QUrl &base)
{
    QVariantList out;
    const QString baseDir = base.isLocalFile()
        ? QFileInfo(base.toLocalFile()).absolutePath() : QString();

    QString pendingTitle;
    const QStringList lines = text.split(QRegularExpression(QStringLiteral("[\r\n]")),
                                         Qt::SkipEmptyParts);
    for (const QString &raw : lines) {
        const QString line = raw.trimmed();
        if (line.isEmpty())
            continue;
        if (line.startsWith(QLatin1Char('#'))) {
            if (line.startsWith(QStringLiteral("#EXTINF"), Qt::CaseInsensitive)) {
                const int comma = line.indexOf(QLatin1Char(','));
                if (comma >= 0)
                    pendingTitle = line.mid(comma + 1).trimmed();
            }
            continue;
        }
        out.append(entry(resolveEntry(line, base, baseDir), pendingTitle));
        pendingTitle.clear();
    }
    return out;
}

QVariantList parsePls(const QString &text, const QUrl &base)
{
    QVariantList out;
    const QString baseDir = base.isLocalFile()
        ? QFileInfo(base.toLocalFile()).absolutePath() : QString();

    static const QRegularExpression re(
        QStringLiteral("^(file|title)(\\d+)\\s*=\\s*(.*)$"),
        QRegularExpression::CaseInsensitiveOption);

    QMap<int, QString> files;
    QMap<int, QString> titles;
    const QStringList lines = text.split(QRegularExpression(QStringLiteral("[\r\n]")),
                                         Qt::SkipEmptyParts);
    for (const QString &raw : lines) {
        const QString line = raw.trimmed();
        const QRegularExpressionMatch match = re.match(line);
        if (!match.hasMatch())
            continue;
        const int index = match.captured(2).toInt();
        const QString value = match.captured(3).trimmed();
        if (match.captured(1).compare(QStringLiteral("file"), Qt::CaseInsensitive) == 0)
            files.insert(index, value);
        else
            titles.insert(index, value);
    }

    for (auto it = files.cbegin(); it != files.cend(); ++it) {
        if (it.value().isEmpty())
            continue;
        out.append(entry(resolveEntry(it.value(), base, baseDir), titles.value(it.key())));
    }
    return out;
}

}  // namespace

PlaylistTools::PlaylistTools(QObject *parent) : QObject(parent) {}

QVariantList PlaylistTools::readPlaylist(const QUrl &url) const
{
    QVariantList out;
    if (url.isEmpty())
        return out;

    QFile file(url.isLocalFile() ? url.toLocalFile() : QString());
    if (!file.open(QIODevice::ReadOnly | QIODevice::Text))
        return out;

    QTextStream stream(&file);
    stream.setEncoding(QStringConverter::Utf8);
    const QString text = stream.readAll();
    file.close();

    const bool pls = url.fileName().endsWith(QStringLiteral(".pls"), Qt::CaseInsensitive)
        || text.contains(QStringLiteral("[playlist]"), Qt::CaseInsensitive);
    return pls ? parsePls(text, url) : parseM3u(text, url);
}

QVariantList PlaylistTools::listFolder(const QUrl &url) const
{
    QVariantList out;
    if (!url.isLocalFile())
        return out;

    QDir dir(url.toLocalFile());
    if (!dir.exists())
        return out;

    const QFileInfoList files = dir.entryInfoList(mediaFilters(), QDir::Files,
                                                  QDir::Name | QDir::IgnoreCase);
    for (const QFileInfo &info : files)
        out.append(entry(QUrl::fromLocalFile(info.absoluteFilePath()), info.fileName()));
    return out;
}

QUrl PlaylistTools::toUrl(const QString &text) const
{
    const QString value = text.trimmed();
    if (value.isEmpty())
        return QUrl();
    return QUrl::fromUserInput(value);
}
