#include "portalfiledialog.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QGuiApplication>
#include <QQuickWindow>
#include <QStringList>
#include <QUuid>
#include <QVariantMap>

namespace {
constexpr char kPortalService[] = "org.freedesktop.portal.Desktop";
constexpr char kPortalPath[] = "/org/freedesktop/portal/desktop";
constexpr char kFileChooserIface[] = "org.freedesktop.portal.FileChooser";
constexpr char kRequestIface[] = "org.freedesktop.portal.Request";

// The portal's `filters` option is a(sa(us)): an array of (name, rules), each
// rule being (type, pattern) where 0 means a glob and 1 a MIME type.
struct FilterRule
{
    uint type = 0;
    QString pattern;
};

struct Filter
{
    QString name;
    QList<FilterRule> rules;
};

QDBusArgument &operator<<(QDBusArgument &arg, const FilterRule &rule)
{
    arg.beginStructure();
    arg << rule.type << rule.pattern;
    arg.endStructure();
    return arg;
}

const QDBusArgument &operator>>(const QDBusArgument &arg, FilterRule &rule)
{
    arg.beginStructure();
    arg >> rule.type >> rule.pattern;
    arg.endStructure();
    return arg;
}

QDBusArgument &operator<<(QDBusArgument &arg, const Filter &filter)
{
    arg.beginStructure();
    arg << filter.name << filter.rules;
    arg.endStructure();
    return arg;
}

const QDBusArgument &operator>>(const QDBusArgument &arg, Filter &filter)
{
    arg.beginStructure();
    arg >> filter.name >> filter.rules;
    arg.endStructure();
    return arg;
}

void registerPortalTypes()
{
    static const bool done = [] {
        qDBusRegisterMetaType<FilterRule>();
        qDBusRegisterMetaType<QList<FilterRule>>();
        qDBusRegisterMetaType<Filter>();
        qDBusRegisterMetaType<QList<Filter>>();
        return true;
    }();
    Q_UNUSED(done);
}
}  // namespace

Q_DECLARE_METATYPE(FilterRule)
Q_DECLARE_METATYPE(QList<FilterRule>)
Q_DECLARE_METATYPE(Filter)
Q_DECLARE_METATYPE(QList<Filter>)

PortalFileDialog::PortalFileDialog(QObject *parent) : QObject(parent)
{
    registerPortalTypes();
}

void PortalFileDialog::openFiles(QObject *window, const QString &title)
{
    open(Mode::Files, window, title);
}

void PortalFileDialog::openFolder(QObject *window, const QString &title)
{
    open(Mode::Folder, window, title);
}

void PortalFileDialog::openPlaylistFile(QObject *window, const QString &title)
{
    open(Mode::Playlist, window, title);
}

void PortalFileDialog::openSubtitles(QObject *window, const QString &title)
{
    open(Mode::Subtitles, window, title);
}

QString PortalFileDialog::parentWindow(QObject *window) const
{
    auto *quickWindow = qobject_cast<QQuickWindow *>(window);
    if (!quickWindow || QGuiApplication::platformName() != QStringLiteral("xcb"))
        return QString();
    return QStringLiteral("x11:0x%1")
        .arg(QString::number(quickWindow->winId(), 16));
}

void PortalFileDialog::open(Mode mode, QObject *window, const QString &title)
{
    if (!QDBusConnection::sessionBus().isConnected()) {
        emit failed(QStringLiteral("session bus is unavailable"));
        return;
    }

    QDBusInterface portal(QString::fromLatin1(kPortalService),
                          QString::fromLatin1(kPortalPath),
                          QString::fromLatin1(kFileChooserIface),
                          QDBusConnection::sessionBus());
    if (!portal.isValid()) {
        emit failed(QStringLiteral("desktop file chooser portal is unavailable"));
        return;
    }

    m_mode = mode;
    m_responded = false;
    const QString heading = title.isEmpty()
        ? (mode == Mode::Folder ? QStringLiteral("Open folder")
           : mode == Mode::Playlist ? QStringLiteral("Open playlist")
           : mode == Mode::Subtitles ? QStringLiteral("Load subtitle")
                                     : QStringLiteral("Open media"))
        : title;

    // The token becomes part of the request's D-Bus object path, where only
    // [A-Za-z0-9_] are allowed, so a hyphenated UUID cannot be used directly.
    const QString token = QStringLiteral("lumaplay_")
        + QUuid::createUuid().toString(QUuid::WithoutBraces).remove(QLatin1Char('-'));

    QVariantMap options;
    options.insert(QStringLiteral("modal"), true);
    options.insert(QStringLiteral("handle_token"), token);

    if (mode == Mode::Folder) {
        // The portal has no OpenFolder method; folder selection is OpenFile
        // with the `directory` option set.
        options.insert(QStringLiteral("directory"), true);
        options.insert(QStringLiteral("multiple"), false);
    } else if (mode == Mode::Playlist) {
        options.insert(QStringLiteral("multiple"), false);

        Filter lists;
        lists.name = QStringLiteral("Playlist files");
        const char *listPatterns[] = {"*.m3u", "*.m3u8", "*.pls"};
        for (const char *pattern : listPatterns)
            lists.rules.append({0, QString::fromLatin1(pattern)});

        Filter all;
        all.name = QStringLiteral("All files");
        all.rules.append({0, QStringLiteral("*")});

        options.insert(QStringLiteral("filters"),
                       QVariant::fromValue(QList<Filter>{lists, all}));
    } else if (mode == Mode::Subtitles) {
        options.insert(QStringLiteral("multiple"), true);

        Filter subtitles;
        subtitles.name = QStringLiteral("Subtitle files");
        const char *patterns[] = {
            "*.srt", "*.ass", "*.ssa", "*.sub", "*.idx", "*.vtt", "*.sup",
            "*.smi", "*.sami", "*.mpl", "*.txt",
        };
        for (const char *pattern : patterns)
            subtitles.rules.append({0, QString::fromLatin1(pattern)});

        Filter all;
        all.name = QStringLiteral("All files");
        all.rules.append({0, QStringLiteral("*")});

        options.insert(QStringLiteral("filters"),
                       QVariant::fromValue(QList<Filter>{subtitles, all}));
    } else {
        options.insert(QStringLiteral("multiple"), true);

        Filter media;
        media.name = QStringLiteral("Media files");
        const char *patterns[] = {
            "*.mp4", "*.mkv", "*.webm", "*.avi", "*.mov", "*.m4v", "*.wmv",
            "*.flv", "*.ts", "*.m2ts", "*.mpg", "*.mpeg", "*.mp3", "*.flac",
            "*.wav", "*.m4a", "*.ogg", "*.opus", "*.aac", "*.wma", "*.aiff",
        };
        for (const char *pattern : patterns)
            media.rules.append({0, QString::fromLatin1(pattern)});

        Filter all;
        all.name = QStringLiteral("All files");
        all.rules.append({0, QStringLiteral("*")});

        options.insert(QStringLiteral("filters"),
                       QVariant::fromValue(QList<Filter>{media, all}));
    }

    const QString method = QStringLiteral("OpenFile");

    // Subscribe to the expected request path *before* making the call, so a
    // quick response cannot be missed. The path is our unique bus name with
    // the leading ':' stripped and dots replaced, plus the handle token.
    QString sender = QDBusConnection::sessionBus().baseService();
    if (sender.startsWith(QLatin1Char(':')))
        sender.remove(0, 1);
    sender.replace(QLatin1Char('.'), QLatin1Char('_'));
    m_requestPath = QStringLiteral("/org/freedesktop/portal/desktop/request/%1/%2")
                        .arg(sender, token);
    connectResponse(m_requestPath);

    QDBusPendingCall call = portal.asyncCall(method, parentWindow(window), heading, options);
    auto *watcher = new QDBusPendingCallWatcher(call, this);
    connect(watcher, &QDBusPendingCallWatcher::finished,
            this, &PortalFileDialog::onCallFinished);
}

void PortalFileDialog::connectResponse(const QString &path)
{
    if (!QDBusConnection::sessionBus().connect(
            QString(), path, QString::fromLatin1(kRequestIface),
            QStringLiteral("Response"), this, SLOT(onResponse(uint,QVariantMap)))) {
        emit failed(QStringLiteral("could not listen for the dialog response"));
    }
}

void PortalFileDialog::onCallFinished(QDBusPendingCallWatcher *watcher)
{
    QDBusPendingReply<QDBusObjectPath> reply = *watcher;
    watcher->deleteLater();
    if (reply.isError()) {
        emit failed(reply.error().message());
        return;
    }

    const QString requestPath = reply.value().path();
    // The service normally honours the requested token, but subscribe to the
    // returned handle too in case it picked a different path.
    if (requestPath != m_requestPath) {
        m_requestPath = requestPath;
        connectResponse(requestPath);
    }
}

void PortalFileDialog::onResponse(uint result, const QVariantMap &results)
{
    if (m_responded)
        return;
    m_responded = true;
    if (result != 0)
        return;  // user cancelled

    const QStringList uris = results.value(QStringLiteral("uris")).toStringList();
    if (m_mode == Mode::Folder) {
        if (!uris.isEmpty())
            emit folderSelected(QUrl(uris.first()));
        return;
    }

    QList<QUrl> urls;
    urls.reserve(uris.size());
    for (const QString &uri : uris)
        urls.append(QUrl(uri));
    emit filesSelected(urls);
}
