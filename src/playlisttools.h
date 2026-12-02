#pragma once

#include <QObject>
#include <QUrl>
#include <QVariantList>
#include <QtQml/qqmlregistration.h>

// File helpers for the playlist tabs. Both functions return a list of
// { url: string, title: string } maps, ready to be appended to a ListModel.
class PlaylistTools : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

public:
    explicit PlaylistTools(QObject *parent = nullptr);

    // Reads an .m3u/.m3u8/.pls file. Relative entries are resolved against
    // the playlist's own directory.
    Q_INVOKABLE QVariantList readPlaylist(const QUrl &url) const;

    // Lists the media files directly inside a local folder, sorted by name.
    Q_INVOKABLE QVariantList listFolder(const QUrl &url) const;

    // Normalises a user-typed path or URL.
    Q_INVOKABLE QUrl toUrl(const QString &text) const;
};
