#pragma once

#include <QDBusPendingCallWatcher>
#include <QObject>
#include <QUrl>
#include <QtQml/qqmlregistration.h>

// Thin wrapper around the freedesktop.org file chooser portal. Using the
// portal gives a real native GTK/KDE file dialog even though the binary runs
// in a container with Qt's own platform theme.
class PortalFileDialog : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

public:
    enum class Mode { Files, Folder, Playlist, Subtitles };
    Q_ENUM(Mode)

    explicit PortalFileDialog(QObject *parent = nullptr);

    Q_INVOKABLE void openFiles(QObject *window, const QString &title = QString());
    Q_INVOKABLE void openFolder(QObject *window, const QString &title = QString());
    Q_INVOKABLE void openPlaylistFile(QObject *window, const QString &title = QString());
    Q_INVOKABLE void openSubtitles(QObject *window, const QString &title = QString());

signals:
    void filesSelected(const QList<QUrl> &urls);
    void folderSelected(const QUrl &url);
    void failed(const QString &message);

private slots:
    void onCallFinished(QDBusPendingCallWatcher *watcher);
    void onResponse(uint result, const QVariantMap &results);

private:
    void open(Mode mode, QObject *window, const QString &title);
    void connectResponse(const QString &path);
    QString parentWindow(QObject *window) const;

    Mode m_mode = Mode::Files;
    QString m_requestPath;
    bool m_responded = false;
};
