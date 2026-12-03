#pragma once

#include <QByteArray>
#include <QSettings>
#include <QString>
#include <QStringList>
#include <QUrl>
#include <QVariantList>
#include <QtQml/qqmlregistration.h>
#include <QtQuick/QQuickFramebufferObject>

#include <mpv/client.h>
#include <mpv/render_gl.h>

class QOpenGLFramebufferObject;

// A QML item that shows mpv's video output (libmpv render API, OpenGL) and
// exposes the handful of properties/commands the UI needs.
class MpvObject : public QQuickFramebufferObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(double position READ position NOTIFY positionChanged)
    Q_PROPERTY(double duration READ duration NOTIFY durationChanged)
    Q_PROPERTY(bool paused READ paused NOTIFY pausedChanged)
    Q_PROPERTY(double volume READ volume WRITE setVolume NOTIFY volumeChanged)
    Q_PROPERTY(bool muted READ muted NOTIFY mutedChanged)
    Q_PROPERTY(double speed READ speed WRITE setSpeed NOTIFY speedChanged)
    Q_PROPERTY(QString mediaTitle READ mediaTitle NOTIFY mediaTitleChanged)
    Q_PROPERTY(bool hasMedia READ hasMedia NOTIFY hasMediaChanged)
    Q_PROPERTY(QUrl currentFile READ currentFile NOTIFY currentFileChanged)
    Q_PROPERTY(QUrl lastFile READ lastFile NOTIFY lastFileChanged)
    Q_PROPERTY(bool resumePlayback READ resumePlayback WRITE setResumePlayback
               NOTIFY resumePlaybackChanged)
    Q_PROPERTY(bool localCacheEnabled READ localCacheEnabled
               WRITE setLocalCacheEnabled NOTIFY localCacheEnabledChanged)
    Q_PROPERTY(int localCacheMiB READ localCacheMiB
               WRITE setLocalCacheMiB NOTIFY localCacheMiBChanged)
    Q_PROPERTY(bool networkCacheEnabled READ networkCacheEnabled
               WRITE setNetworkCacheEnabled NOTIFY networkCacheEnabledChanged)
    Q_PROPERTY(int networkCacheMiB READ networkCacheMiB
               WRITE setNetworkCacheMiB NOTIFY networkCacheMiBChanged)
    // Preview instances disable audio, subtitles, resume positions and the
    // cache so they can seek freely without disturbing the main player.
    Q_PROPERTY(bool previewMode READ previewMode WRITE setPreviewMode
               NOTIFY previewModeChanged)
    Q_PROPERTY(bool previewCacheEnabled READ previewCacheEnabled
               WRITE setPreviewCacheEnabled NOTIFY previewCacheEnabledChanged)
    Q_PROPERTY(double videoAspect READ videoAspect NOTIFY videoAspectChanged)
    // Audio and subtitle tracks reported by mpv's track-list property.
    Q_PROPERTY(QVariantList audioTracks READ audioTracks
               NOTIFY audioTracksChanged)
    Q_PROPERTY(QVariantList subtitleTracks READ subtitleTracks
               NOTIFY subtitleTracksChanged)

public:
    explicit MpvObject(QQuickItem *parent = nullptr);
    ~MpvObject() override;

    Renderer *createRenderer() const override;

    double position() const { return m_position; }
    double duration() const { return m_duration; }
    bool paused() const { return m_paused; }
    double volume() const { return m_volume; }
    bool muted() const { return m_muted; }
    double speed() const { return m_speed; }
    QString mediaTitle() const { return m_mediaTitle; }
    bool hasMedia() const { return m_hasMedia; }
    QUrl currentFile() const { return m_currentFile; }
    QUrl lastFile() const;
    bool resumePlayback() const { return m_resumePlayback; }
    bool localCacheEnabled() const { return m_localCacheEnabled; }
    int localCacheMiB() const { return m_localCacheMiB; }
    bool networkCacheEnabled() const { return m_networkCacheEnabled; }
    int networkCacheMiB() const { return m_networkCacheMiB; }
    bool previewMode() const { return m_previewMode; }
    bool previewCacheEnabled() const { return m_previewCacheEnabled; }
    double videoAspect() const { return m_videoAspect; }
    QVariantList audioTracks() const { return m_audioTracks; }
    QVariantList subtitleTracks() const { return m_subtitleTracks; }

    void setVolume(double v);
    void setSpeed(double v);
    void setResumePlayback(bool enabled);
    void setLocalCacheEnabled(bool enabled);
    void setLocalCacheMiB(int mib);
    void setNetworkCacheEnabled(bool enabled);
    void setNetworkCacheMiB(int mib);
    void setPreviewMode(bool enabled);
    void setPreviewCacheEnabled(bool enabled);

    Q_INVOKABLE void loadFile(const QUrl &url);
    Q_INVOKABLE void togglePause();
    Q_INVOKABLE void toggleMute();
    Q_INVOKABLE void stop();
    Q_INVOKABLE void seek(double seconds);          // absolute position
    Q_INVOKABLE void seekRelative(double seconds);  // +/- offset
    // Apply a [profile] section from mpv.conf at runtime, e.g. "potlike".
    Q_INVOKABLE void applyProfile(const QString &name);
    // Set any mpv property/option by name, e.g. setOption("scale", "lanczos").
    Q_INVOKABLE void setOption(const QString &name, const QString &value);
    // Read an mpv property as a string (empty if unavailable).
    Q_INVOKABLE QString getPropertyString(const QString &name) const;
    // Save a screenshot into `directory` (or Pictures/Lumaplay when empty).
    // Creates the directory, checks that it is writable and returns the target
    // path, or an empty string when the screenshot cannot be written there.
    Q_INVOKABLE QString saveScreenshot(const QString &directory);
    // Add an external subtitle file and select it. Empty/invalid URLs are ignored.
    Q_INVOKABLE void addSubtitleFile(const QUrl &url);
    // Reload external subtitle files (mpv's sub-reload command).
    Q_INVOKABLE void reloadSubtitles();
    // Select an audio track by mpv track id; -1 turns audio off.
    Q_INVOKABLE void selectAudioTrack(int id);
    // Select a subtitle track by mpv track id; -1 turns subtitles off.
    Q_INVOKABLE void selectSubtitleTrack(int id);
    Q_INVOKABLE void cycleSubtitleTrack();
    Q_INVOKABLE void command(const QStringList &args);

signals:
    void positionChanged();
    void durationChanged();
    void pausedChanged();
    void volumeChanged();
    void mutedChanged();
    void speedChanged();
    void mediaTitleChanged();
    void hasMediaChanged();
    void currentFileChanged();
    void lastFileChanged();
    void resumePlaybackChanged();
    void localCacheEnabledChanged();
    void localCacheMiBChanged();
    void networkCacheEnabledChanged();
    void networkCacheMiBChanged();
    void previewModeChanged();
    void previewCacheEnabledChanged();
    void videoAspectChanged();
    void audioTracksChanged();
    void subtitleTracksChanged();
    void fileLoaded(const QUrl &url);
    void fileEnded(int reason);
    void errorOccurred(const QString &message);
    void mpvEvents();  // internal: emitted from mpv's wakeup callback
    void renderContextReady();  // internal: emitted from the render thread

public slots:
    void handleMpvEvents();  // internal: drains the mpv event queue

private:
    friend class MpvRenderer;
    void initRenderContext();                       // render thread, GL context current
    void renderFrame(QOpenGLFramebufferObject *fbo);  // render thread
    void handlePropertyChange(const mpv_event_property *prop);
    void updateTracks(const mpv_node *node);
    void loadFileNow(const QUrl &url);              // GUI thread
    void applyCachePolicy(const QUrl &url);
    void applyPreviewCachePolicy();
    void savePosition();
    QByteArray positionKey(const QUrl &url) const;

    QSettings *m_settings = nullptr;
    mpv_handle *m_mpv = nullptr;
    mpv_render_context *m_renderCtx = nullptr;

    // Playback must not start before the render context exists, or mpv's
    // libmpv video output fails with "No render context set".
    QUrl m_pendingFile;
    bool m_renderReady = false;

    double m_position = 0.0;
    double m_duration = 0.0;
    // The window starts blank and paused, so the transport shows "Play"
    // until the user starts a file.
    bool m_paused = true;
    QUrl m_currentFile;
    double m_resumePosition = 0.0;
    double m_lastSavedPosition = 0.0;
    double m_volume = 100.0;
    bool m_muted = false;
    double m_speed = 1.0;
    QString m_mediaTitle;
    bool m_hasMedia = false;
    bool m_eofReached = false;
    bool m_resumePlayback = true;
    bool m_localCacheEnabled = true;
    int m_localCacheMiB = 32;
    bool m_networkCacheEnabled = true;
    int m_networkCacheMiB = 32;
    bool m_previewMode = false;
    bool m_previewCacheEnabled = false;
    double m_videoAspect = 16.0 / 9.0;
    QVariantList m_audioTracks;
    QVariantList m_subtitleTracks;
};
