#include "mpvobject.h"

#include <QByteArray>
#include <QCryptographicHash>
#include <QCoreApplication>
#include <QDateTime>
#include <QDebug>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QOpenGLContext>
#include <QOpenGLFramebufferObject>
#include <QQuickOpenGLUtils>
#include <QStandardPaths>
#include <QVariantMap>
#include <QTimer>
#include <QtGui/qguiapplication_platform.h>

#include <vector>

#if defined(__GLIBC__)
#include <malloc.h>
#endif

namespace {

// 0 means "use mpv's built-in cache limits" (150 MiB forward, 50 MiB back).
int normalizeCacheMiB(int mib)
{
    if (mib <= 0)
        return 0;
    return qBound(8, mib, 512);
}

void *getProcAddress(void *ctx, const char *name)
{
    auto *glctx = static_cast<QOpenGLContext *>(ctx);
    return glctx ? reinterpret_cast<void *>(glctx->getProcAddress(QByteArray(name))) : nullptr;
}

void onMpvWakeup(void *ctx)
{
    emit static_cast<MpvObject *>(ctx)->mpvEvents();
}

void onMpvRedraw(void *ctx)
{
    // Called from an mpv thread when a new frame is ready.
    QMetaObject::invokeMethod(static_cast<MpvObject *>(ctx), &QQuickItem::update,
                              Qt::QueuedConnection);
}

// Destroying the preview handle frees a lot of small allocations (mpv's core,
// decoder, demuxer and frame buffers). glibc keeps those pages in its arenas,
// so RSS stays high even though the memory is reusable. Returning the free
// pages to the OS makes disabling the preview visibly release memory.
void trimHeap()
{
#if defined(__GLIBC__)
    malloc_trim(0);
#endif
}

QString mpvString(mpv_handle *mpv, const char *name)
{
    char *value = mpv_get_property_string(mpv, name);
    const QString result = value ? QString::fromUtf8(value) : QString();
    mpv_free(value);
    return result;
}

// Small helpers for reading the mpv_node tree returned by track-list.
QString nodeString(const mpv_node &node)
{
    if (node.format == MPV_FORMAT_STRING && node.u.string)
        return QString::fromUtf8(node.u.string);
    return QString();
}

qint64 nodeInt(const mpv_node &node, qint64 fallback = 0)
{
    return node.format == MPV_FORMAT_INT64 ? node.u.int64 : fallback;
}

bool nodeFlag(const mpv_node &node)
{
    return node.format == MPV_FORMAT_FLAG && node.u.flag != 0;
}

// mpv reads mpv.conf (including the [profiles] we ship) from this directory.
// Override with LUMAPLAY_MPV_CONFIG_DIR while tuning, e.g. point it at ./mpv.
QString prepareConfigDir()
{
    const QString override = qEnvironmentVariable("LUMAPLAY_MPV_CONFIG_DIR");
    if (!override.isEmpty())
        return QDir(override).absolutePath();

    QDir dir(QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation) + "/mpv");
    dir.mkpath(".");
    const QString dst = dir.filePath("mpv.conf");
    if (!QFile::exists(dst)) {
        const QStringList candidates = {
            QStringLiteral(LUMAPLAY_DATA_DIR "/mpv/mpv.conf"),
            QStringLiteral(LUMAPLAY_SOURCE_DIR "/mpv/mpv.conf"),
        };
        for (const QString &src : candidates) {
            if (QFile::copy(src, dst))
                break;
        }
    }
    return dir.absolutePath();
}

} // namespace

// ---------------------------------------------------------------------------
// Renderer (lives on the Qt Quick render thread)
// ---------------------------------------------------------------------------
class MpvRenderer : public QQuickFramebufferObject::Renderer
{
public:
    explicit MpvRenderer(MpvObject *obj) : m_obj(obj) {}

    QOpenGLFramebufferObject *createFramebufferObject(const QSize &size) override
    {
        // The GL context is current here, which is what mpv needs to init.
        if (!m_obj->m_renderCtx)
            m_obj->initRenderContext();
        return QQuickFramebufferObject::Renderer::createFramebufferObject(size);
    }

    void render() override { m_obj->renderFrame(framebufferObject()); }

private:
    MpvObject *m_obj;
};

// ---------------------------------------------------------------------------
// MpvObject
// ---------------------------------------------------------------------------
MpvObject::MpvObject(QQuickItem *parent) : QQuickFramebufferObject(parent)
{
    // Per-file resume positions and the last session live in a settings file.
    // The container launcher points this at a bind-mounted path so it survives
    // restarts; without it, Qt's normal per-user config location is used.
    const QByteArray stateFile = qgetenv("LUMAPLAY_STATE_FILE");
    m_settings = new QSettings(
        stateFile.isEmpty()
            ? QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation)
                  + "/lumaplay.ini"
            : QString::fromUtf8(stateFile),
        QSettings::IniFormat, this);

    m_mpv = mpv_create();
    if (!m_mpv)
        qFatal("could not create mpv context");

    // Show mpv's warnings (bad config options etc.) in our own console.
    // LUMAPLAY_MPV_LOG=info (or v/ debug) raises the level while diagnosing.
    const QByteArray logLevel = qgetenv("LUMAPLAY_MPV_LOG");
    mpv_request_log_messages(m_mpv, logLevel.isEmpty() ? "warn" : logLevel.constData());

    const QByteArray cfgDir = prepareConfigDir().toUtf8();
    mpv_set_option_string(m_mpv, "config-dir", cfgDir.constData());
    mpv_set_option_string(m_mpv, "config", "yes");
    mpv_set_option_string(m_mpv, "vo", "libmpv");
    // Allow the UI's over-amplification range (100–200 %).
    mpv_set_option_string(m_mpv, "volume-max", "200");

    if (mpv_initialize(m_mpv) < 0)
        qFatal("could not initialize mpv");

    mpv_observe_property(m_mpv, 0, "time-pos", MPV_FORMAT_DOUBLE);
    mpv_observe_property(m_mpv, 0, "duration", MPV_FORMAT_DOUBLE);
    mpv_observe_property(m_mpv, 0, "pause", MPV_FORMAT_FLAG);
    mpv_observe_property(m_mpv, 0, "volume", MPV_FORMAT_DOUBLE);
    mpv_observe_property(m_mpv, 0, "mute", MPV_FORMAT_FLAG);
    mpv_observe_property(m_mpv, 0, "speed", MPV_FORMAT_DOUBLE);
    mpv_observe_property(m_mpv, 0, "eof-reached", MPV_FORMAT_FLAG);
    mpv_observe_property(m_mpv, 0, "media-title", MPV_FORMAT_STRING);
    mpv_observe_property(m_mpv, 0, "track-list", MPV_FORMAT_NODE);
    mpv_observe_property(m_mpv, 0, "video-params/aspect", MPV_FORMAT_DOUBLE);

    connect(this, &MpvObject::mpvEvents, this, &MpvObject::handleMpvEvents,
            Qt::QueuedConnection);
    // The render context is created on the render thread once the item is
    // exposed. Only then may playback start; flush any file queued meanwhile.
    connect(this, &MpvObject::renderContextReady, this, [this] {
        m_renderReady = true;
        if (!m_pendingFile.isEmpty()) {
            const QUrl url = m_pendingFile;
            m_pendingFile.clear();
            loadFileNow(url);
        }
    }, Qt::QueuedConnection);
    mpv_set_wakeup_callback(m_mpv, onMpvWakeup, this);
}

MpvObject::~MpvObject()
{
    savePosition();
    if (m_settings)
        m_settings->sync();
    mpv_set_wakeup_callback(m_mpv, nullptr, nullptr);
    // The render context must be freed before the core is destroyed.
    if (m_renderCtx) {
        mpv_render_context_free(m_renderCtx);
        m_renderCtx = nullptr;
    }
    mpv_terminate_destroy(m_mpv);

    if (m_previewMode) {
        trimHeap();
        // The scene graph may still hold the item's framebuffer until it next
        // syncs, and the GL driver frees its own structures shortly after the
        // context work drains. Trim again once that has settled.
        if (QCoreApplication *app = QCoreApplication::instance()) {
            QTimer::singleShot(1000, app, [] { trimHeap(); });
        }
    }
}

QQuickFramebufferObject::Renderer *MpvObject::createRenderer() const
{
    return new MpvRenderer(const_cast<MpvObject *>(this));
}

void MpvObject::initRenderContext()
{
    mpv_opengl_init_params glInit{};
    glInit.get_proc_address = &getProcAddress;
    glInit.get_proc_address_ctx = QOpenGLContext::currentContext();

    std::vector<mpv_render_param> params;
    params.push_back({MPV_RENDER_PARAM_API_TYPE, const_cast<char *>(MPV_RENDER_API_TYPE_OPENGL)});
    params.push_back({MPV_RENDER_PARAM_OPENGL_INIT_PARAMS, &glInit});

#ifdef Q_OS_LINUX
    // Required for VA-API zero-copy hardware decoding through the render API.
    if (auto *x11 = qGuiApp->nativeInterface<QNativeInterface::QX11Application>())
        params.push_back({MPV_RENDER_PARAM_X11_DISPLAY, x11->display()});
    if (auto *wl = qGuiApp->nativeInterface<QNativeInterface::QWaylandApplication>())
        params.push_back({MPV_RENDER_PARAM_WL_DISPLAY, wl->display()});
#endif
    params.push_back({MPV_RENDER_PARAM_INVALID, nullptr});

    if (mpv_render_context_create(&m_renderCtx, m_mpv, params.data()) < 0)
        qFatal("could not create mpv render context");
    mpv_render_context_set_update_callback(m_renderCtx, onMpvRedraw, this);
    qInfo() << "mpv render context created (OpenGL)";
    emit renderContextReady();
}

void MpvObject::renderFrame(QOpenGLFramebufferObject *fbo)
{
    if (!m_renderCtx)
        return;

    mpv_opengl_fbo mpFbo{static_cast<int>(fbo->handle()), fbo->width(), fbo->height(), 0};
    int flipY = 0;  // if the picture shows up upside down, set this to 1
    mpv_render_param params[] = {
        {MPV_RENDER_PARAM_OPENGL_FBO, &mpFbo},
        {MPV_RENDER_PARAM_FLIP_Y, &flipY},
        {MPV_RENDER_PARAM_INVALID, nullptr},
    };
    const int rc = mpv_render_context_render(m_renderCtx, params);
    static bool loggedFirstFrame = false;
    if (!loggedFirstFrame) {
        loggedFirstFrame = true;
        qInfo() << "first mpv render call: fbo" << mpFbo.fbo << mpFbo.w << "x" << mpFbo.h
                << "rc" << rc;
    }
    QQuickOpenGLUtils::resetOpenGLState();
}

// -- commands ---------------------------------------------------------------
void MpvObject::command(const QStringList &args)
{
    std::vector<QByteArray> bytes;
    bytes.reserve(args.size());
    for (const QString &a : args)
        bytes.push_back(a.toUtf8());

    std::vector<const char *> argv;
    argv.reserve(bytes.size() + 1);
    for (const QByteArray &b : bytes)
        argv.push_back(b.constData());
    argv.push_back(nullptr);

    mpv_command_async(m_mpv, 0, argv.data());
}

void MpvObject::loadFile(const QUrl &url)
{
    if (!m_renderReady) {
        // Keep the request until initRenderContext() has run; starting a VO
        // earlier makes mpv reject video with "No render context set".
        m_pendingFile = url;
        return;
    }
    loadFileNow(url);
}

QUrl MpvObject::lastFile() const
{
    if (!m_settings)
        return QUrl();
    const QString value = m_settings->value(QStringLiteral("playback/lastFile")).toString();
    // Guard against a stale/broken entry from an older build.
    if (value.isEmpty() || value == QStringLiteral("undefined"))
        return QUrl();
    return QUrl(value);
}

QByteArray MpvObject::positionKey(const QUrl &url) const
{
    const QString value = url.isLocalFile() ? url.toLocalFile() : url.toString();
    return QCryptographicHash::hash(value.toUtf8(), QCryptographicHash::Sha1).toHex();
}

void MpvObject::savePosition()
{
    if (m_previewMode)
        return;
    if (!m_settings || m_currentFile.isEmpty() || !m_hasMedia)
        return;
    if (!m_resumePlayback) {
        m_lastSavedPosition = m_position;
        return;
    }

    const QString key = QStringLiteral("positions/")
                        + QString::fromLatin1(positionKey(m_currentFile));
    if (m_duration > 0 && m_position >= m_duration - 2) {
        // Reached the end: start from the beginning next time.
        m_settings->remove(key);
    } else if (m_position > 1.0) {
        m_settings->setValue(key, m_position);
    }
    m_lastSavedPosition = m_position;
}

void MpvObject::applyCachePolicy(const QUrl &url)
{
    if (!m_mpv)
        return;

    // Preview handles use their own cache policy, independent of the main
    // player's settings.
    if (m_previewMode) {
        applyPreviewCachePolicy();
        return;
    }

    // Local files and network streams have independent settings. The switch
    // turns the cache fully off; when it is on, the selected size bounds it.
    const bool local = url.isLocalFile() || url.scheme().isEmpty();
    const bool enabled = local ? m_localCacheEnabled : m_networkCacheEnabled;
    if (!enabled) {
        mpv_set_property_string(m_mpv, "cache", "no");
        return;
    }

    int mib = normalizeCacheMiB(local ? m_localCacheMiB : m_networkCacheMiB);
    if (mib == 0) {
        // Keep caching on but fall back to mpv's built-in limits.
        mpv_set_property_string(m_mpv, "cache", "yes");
        mpv_set_property_string(m_mpv, "demuxer-max-bytes", "150MiB");
        mpv_set_property_string(m_mpv, "demuxer-max-back-bytes", "50MiB");
        return;
    }

    const QByteArray maxBytes = QStringLiteral("%1MiB").arg(mib).toUtf8();
    const QByteArray backBytes =
        QStringLiteral("%1MiB").arg(qMax(2, mib / 4)).toUtf8();

    mpv_set_property_string(m_mpv, "cache", "yes");
    mpv_set_property_string(m_mpv, "demuxer-max-bytes", maxBytes.constData());
    mpv_set_property_string(m_mpv, "demuxer-max-back-bytes", backBytes.constData());
}

void MpvObject::loadFileNow(const QUrl &url)
{
    if (!m_previewMode) {
        savePosition();  // remember where we were in the previous file
        m_currentFile = url;
        emit currentFileChanged();
        if (m_settings) {
            m_settings->setValue(QStringLiteral("playback/lastFile"), url.toString());
            m_settings->sync();
        }
        emit lastFileChanged();
    } else {
        m_currentFile = url;
        emit currentFileChanged();
    }

    applyCachePolicy(url);
    // keep-open pauses at EOF, and mpv carries that pause into the next
    // loadfile. Opening or advancing to a file should start playing it, but a
    // preview handle stays paused.
    mpv_set_property_string(m_mpv, "pause", m_previewMode ? "yes" : "no");
    const QString target = url.isLocalFile() ? url.toLocalFile() : url.toString();
    command({QStringLiteral("loadfile"), target});
}

void MpvObject::togglePause() { command({"cycle", "pause"}); }

void MpvObject::toggleMute() { command({"cycle", "mute"}); }

void MpvObject::stop()
{
    savePosition();
    command({"stop"});
}

void MpvObject::seek(double seconds)
{
    command({"seek", QString::number(seconds, 'f', 3), "absolute"});
}

void MpvObject::seekRelative(double seconds)
{
    command({"seek", QString::number(seconds, 'f', 3), "relative"});
}

void MpvObject::applyProfile(const QString &name) { command({"apply-profile", name}); }

void MpvObject::setOption(const QString &name, const QString &value)
{
    mpv_set_property_string(m_mpv, name.toUtf8().constData(), value.toUtf8().constData());
}

QString MpvObject::getPropertyString(const QString &name) const
{
    if (!m_mpv)
        return QString();
    const QByteArray key = name.toUtf8();
    return mpvString(m_mpv, key.constData());
}

void MpvObject::updateTracks(const mpv_node *node)
{
    QVariantList audioTracks;
    QVariantList subtitleTracks;
    if (node && node->format == MPV_FORMAT_NODE_ARRAY && node->u.list) {
        const mpv_node_list *entries = node->u.list;
        for (int i = 0; i < entries->num; ++i) {
            const mpv_node &entry = entries->values[i];
            if (entry.format != MPV_FORMAT_NODE_MAP || !entry.u.list)
                continue;

            QString type;
            QString title;
            QString lang;
            QString codec;
            QString filename;
            qint64 id = 0;
            qint64 channels = 0;
            qint64 samplerate = 0;
            bool external = false;
            bool selected = false;
            bool forced = false;
            bool def = false;

            const mpv_node_list *map = entry.u.list;
            for (int k = 0; k < map->num; ++k) {
                const QString key = QString::fromUtf8(map->keys[k]);
                const mpv_node &value = map->values[k];
                if (key == QStringLiteral("type"))
                    type = nodeString(value);
                else if (key == QStringLiteral("id"))
                    id = nodeInt(value);
                else if (key == QStringLiteral("title"))
                    title = nodeString(value);
                else if (key == QStringLiteral("lang"))
                    lang = nodeString(value);
                else if (key == QStringLiteral("codec"))
                    codec = nodeString(value);
                else if (key == QStringLiteral("external-filename"))
                    filename = nodeString(value);
                else if (key == QStringLiteral("demux-channel-count"))
                    channels = nodeInt(value);
                else if (key == QStringLiteral("demux-samplerate"))
                    samplerate = nodeInt(value);
                else if (key == QStringLiteral("external"))
                    external = nodeFlag(value);
                else if (key == QStringLiteral("selected"))
                    selected = nodeFlag(value);
                else if (key == QStringLiteral("forced"))
                    forced = nodeFlag(value);
                else if (key == QStringLiteral("default"))
                    def = nodeFlag(value);
            }

            QVariantMap track;
            track.insert(QStringLiteral("id"), id);
            track.insert(QStringLiteral("title"), title);
            track.insert(QStringLiteral("lang"), lang);
            track.insert(QStringLiteral("codec"), codec);
            track.insert(QStringLiteral("selected"), selected);
            track.insert(QStringLiteral("default"), def);

            if (type == QStringLiteral("audio")) {
                track.insert(QStringLiteral("channels"), channels);
                track.insert(QStringLiteral("samplerate"), samplerate);
                audioTracks.append(track);
            } else if (type == QStringLiteral("sub")) {
                track.insert(QStringLiteral("filename"), filename);
                track.insert(QStringLiteral("external"), external);
                track.insert(QStringLiteral("forced"), forced);
                subtitleTracks.append(track);
            }
        }
    }

    if (audioTracks != m_audioTracks) {
        m_audioTracks = audioTracks;
        emit audioTracksChanged();
    }
    if (subtitleTracks != m_subtitleTracks) {
        m_subtitleTracks = subtitleTracks;
        emit subtitleTracksChanged();
    }
}

void MpvObject::addSubtitleFile(const QUrl &url)
{
    if (url.isEmpty())
        return;
    const QString target = url.isLocalFile() ? url.toLocalFile() : url.toString();
    if (target.isEmpty())
        return;
    command({QStringLiteral("sub-add"), target, QStringLiteral("select")});
    mpv_set_property_string(m_mpv, "sub-visibility", "yes");
}

void MpvObject::reloadSubtitles() { command({QStringLiteral("sub-reload")}); }

void MpvObject::selectAudioTrack(int id)
{
    if (id < 0) {
        mpv_set_property_string(m_mpv, "aid", "no");
        return;
    }
    const QByteArray value = QByteArray::number(id);
    mpv_set_property_string(m_mpv, "aid", value.constData());
}

void MpvObject::selectSubtitleTrack(int id)
{
    if (id < 0) {
        mpv_set_property_string(m_mpv, "sid", "no");
        return;
    }
    const QByteArray value = QByteArray::number(id);
    mpv_set_property_string(m_mpv, "sid", value.constData());
    mpv_set_property_string(m_mpv, "sub-visibility", "yes");
}

void MpvObject::cycleSubtitleTrack()
{
    command({QStringLiteral("cycle"), QStringLiteral("sub")});
    mpv_set_property_string(m_mpv, "sub-visibility", "yes");
}

QString MpvObject::saveScreenshot(const QString &directory)
{
    QString dir = directory.trimmed();
    if (dir.isEmpty()) {
        // Default to Pictures/Lumaplay, like the reference player's captures.
        dir = QStandardPaths::writableLocation(QStandardPaths::PicturesLocation);
        if (dir.isEmpty())
            dir = QDir::tempPath();
        dir = QDir(dir).filePath(QStringLiteral("Lumaplay"));
    }

    QDir target(dir);
    if (!target.exists() && !target.mkpath(QStringLiteral(".")))
        return QString();
    if (!QFileInfo(target.absolutePath()).isWritable())
        return QString();

    const QString base = QStringLiteral("Lumaplay_")
        + QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd_HHmmss"));
    QString path = target.filePath(base + QStringLiteral(".png"));
    for (int i = 2; QFileInfo::exists(path); ++i)
        path = target.filePath(base + QLatin1Char('_') + QString::number(i)
                               + QStringLiteral(".png"));

    command({QStringLiteral("screenshot-to-file"), path, QStringLiteral("video")});
    return path;
}

void MpvObject::setVolume(double v)
{
    v = qBound(0.0, v, 200.0);
    mpv_set_property(m_mpv, "volume", MPV_FORMAT_DOUBLE, &v);
}

void MpvObject::setSpeed(double v)
{
    v = qBound(0.1, v, 4.0);
    mpv_set_property(m_mpv, "speed", MPV_FORMAT_DOUBLE, &v);
}

void MpvObject::setResumePlayback(bool enabled)
{
    if (m_resumePlayback == enabled)
        return;
    m_resumePlayback = enabled;
    if (!enabled && m_settings) {
        // Forget the saved positions so re-enabling starts from a clean slate.
        m_settings->beginGroup(QStringLiteral("positions"));
        const QStringList keys = m_settings->childKeys();
        for (const QString &key : keys)
            m_settings->remove(key);
        m_settings->endGroup();
        m_settings->sync();
    }
    emit resumePlaybackChanged();
}

void MpvObject::setLocalCacheEnabled(bool enabled)
{
    if (m_localCacheEnabled == enabled)
        return;
    m_localCacheEnabled = enabled;
    emit localCacheEnabledChanged();
    if (!m_currentFile.isEmpty())
        applyCachePolicy(m_currentFile);
}

void MpvObject::setLocalCacheMiB(int mib)
{
    mib = normalizeCacheMiB(mib);
    if (m_localCacheMiB == mib)
        return;
    m_localCacheMiB = mib;
    emit localCacheMiBChanged();
    if (!m_currentFile.isEmpty())
        applyCachePolicy(m_currentFile);
}

void MpvObject::setNetworkCacheEnabled(bool enabled)
{
    if (m_networkCacheEnabled == enabled)
        return;
    m_networkCacheEnabled = enabled;
    emit networkCacheEnabledChanged();
    if (!m_currentFile.isEmpty())
        applyCachePolicy(m_currentFile);
}

void MpvObject::setNetworkCacheMiB(int mib)
{
    mib = normalizeCacheMiB(mib);
    if (m_networkCacheMiB == mib)
        return;
    m_networkCacheMiB = mib;
    emit networkCacheMiBChanged();
    if (!m_currentFile.isEmpty())
        applyCachePolicy(m_currentFile);
}

void MpvObject::setPreviewMode(bool enabled)
{
    if (m_previewMode == enabled)
        return;
    m_previewMode = enabled;
    if (m_mpv && enabled) {
        // A preview handle only decodes frames at the hovered position. It
        // must not play audio, show subtitles, resume a saved position or
        // build a cache, and fast (non-exact) seeks keep hovering responsive.
        mpv_set_property_string(m_mpv, "audio", "no");
        mpv_set_property_string(m_mpv, "ao", "null");
        mpv_set_property_string(m_mpv, "sub-visibility", "no");
        mpv_set_property_string(m_mpv, "hr-seek", "no");
        // mpc-qt's preview instance uses software decoding. Inheriting the
        // main player's hwdec=auto-safe gave the preview handle its own set of
        // hardware surfaces, costing roughly 50 MiB and slowing seeks.
        mpv_set_property_string(m_mpv, "hwdec", "no");
        applyPreviewCachePolicy();
        mpv_set_property_string(m_mpv, "keep-open", "yes");
        mpv_set_property_string(m_mpv, "pause", "yes");
        // Resolve network URLs to a small video-only stream for previews.
        mpv_set_property_string(m_mpv, "ytdl-format", "worstvideo/worst");
    }
    emit previewModeChanged();
}

void MpvObject::setPreviewCacheEnabled(bool enabled)
{
    if (m_previewCacheEnabled == enabled)
        return;
    m_previewCacheEnabled = enabled;
    applyPreviewCachePolicy();
    emit previewCacheEnabledChanged();
}

void MpvObject::applyPreviewCachePolicy()
{
    if (!m_mpv || !m_previewMode)
        return;
    // Off: preview seeks never build a cache. On: keep mpv's default demuxer
    // limits (150 MiB forward / 50 MiB back), which makes repeats much faster
    // at the cost of memory.
    mpv_set_property_string(m_mpv, "cache", m_previewCacheEnabled ? "yes" : "no");
}

// -- events -------------------------------------------------------------------
void MpvObject::handleMpvEvents()
{
    while (m_mpv) {
        mpv_event *ev = mpv_wait_event(m_mpv, 0);
        if (ev->event_id == MPV_EVENT_NONE)
            break;

        switch (ev->event_id) {
        case MPV_EVENT_PROPERTY_CHANGE:
            handlePropertyChange(static_cast<mpv_event_property *>(ev->data));
            break;
        case MPV_EVENT_FILE_LOADED: {
            m_hasMedia = true;
            m_eofReached = false;
            // keep-open pauses at the end of the previous file; a file that is
            // starting now must not inherit that pause. Preview handles stay
            // paused so they only render the frame at the requested position.
            mpv_set_property_string(m_mpv, "pause", m_previewMode ? "yes" : "no");
            // mpv does not necessarily emit a property-change event when a
            // file starts, so the transport state must be read back here.
            int pausedFlag = 0;
            if (mpv_get_property(m_mpv, "pause", MPV_FORMAT_FLAG, &pausedFlag) >= 0) {
                m_paused = pausedFlag != 0;
                emit pausedChanged();
            }
            qInfo().noquote() << "file loaded:" << mpvString(m_mpv, "media-title")
                              << "video" << mpvString(m_mpv, "video-params/w") + "x"
                                     + mpvString(m_mpv, "video-params/h")
                              << "codec" << mpvString(m_mpv, "video-codec")
                              << "hwdec" << mpvString(m_mpv, "hwdec-current");
            // Restore this file's saved position (unless it was finished).
            // Preview handles never resume.
            m_resumePosition = 0.0;
            if (!m_previewMode && m_resumePlayback && m_settings && !m_currentFile.isEmpty()) {
                const QString key = QStringLiteral("positions/")
                                    + QString::fromLatin1(positionKey(m_currentFile));
                if (m_settings->contains(key)) {
                    m_resumePosition = m_settings->value(key).toDouble();
                    if (m_resumePosition > 1.0) {
                        command({QStringLiteral("seek"),
                                 QString::number(m_resumePosition, 'f', 3),
                                 QStringLiteral("absolute")});
                        qInfo() << "resuming at" << m_resumePosition << "s";
                    }
                }
            }
            m_lastSavedPosition = m_resumePosition;
            emit hasMediaChanged();
            emit fileLoaded(m_currentFile);
            break;
        }
        case MPV_EVENT_VIDEO_RECONFIG:
            qInfo().noquote() << "video reconfig:" << mpvString(m_mpv, "video-params/w") + "x"
                                     + mpvString(m_mpv, "video-params/h");
            break;
        case MPV_EVENT_END_FILE: {
            auto *end = static_cast<mpv_event_end_file *>(ev->data);
            savePosition();
            m_hasMedia = false;
            // The transport must go back to "Play" after the file ends.
            m_paused = true;
            emit pausedChanged();
            if (end->reason == MPV_END_FILE_REASON_ERROR) {
                const QString message = QString::fromUtf8(mpv_error_string(end->error));
                qWarning().noquote() << "playback error:" << message;
                emit errorOccurred(message);
            } else {
                qInfo() << "end file, reason" << end->reason;
            }
            emit hasMediaChanged();
            break;
        }
        case MPV_EVENT_LOG_MESSAGE: {
            auto *msg = static_cast<mpv_event_log_message *>(ev->data);
            qInfo().noquote() << QStringLiteral("[mpv/%1]").arg(msg->prefix)
                              << QString::fromUtf8(msg->text).trimmed();
            break;
        }
        default:
            break;
        }
    }
}

void MpvObject::handlePropertyChange(const mpv_event_property *prop)
{
    const QByteArray name(prop->name);
    if (prop->format == MPV_FORMAT_NONE)
        return;  // property became unavailable

    if (name == "time-pos" && prop->format == MPV_FORMAT_DOUBLE) {
        m_position = *static_cast<double *>(prop->data);
        emit positionChanged();
        // Checkpoint every five seconds so a crash does not lose much.
        if (qAbs(m_position - m_lastSavedPosition) >= 5.0)
            savePosition();
    } else if (name == "duration" && prop->format == MPV_FORMAT_DOUBLE) {
        m_duration = *static_cast<double *>(prop->data);
        emit durationChanged();
    } else if (name == "pause" && prop->format == MPV_FORMAT_FLAG) {
        const bool paused = *static_cast<int *>(prop->data) != 0;
        // With no media loaded mpv reports its default (unpaused) state; that
        // must not make the transport show "playing" on the blank window.
        if (m_hasMedia || paused) {
            m_paused = paused;
            emit pausedChanged();
        }
    } else if (name == "volume" && prop->format == MPV_FORMAT_DOUBLE) {
        m_volume = *static_cast<double *>(prop->data);
        emit volumeChanged();
    } else if (name == "mute" && prop->format == MPV_FORMAT_FLAG) {
        m_muted = *static_cast<int *>(prop->data) != 0;
        emit mutedChanged();
    } else if (name == "speed" && prop->format == MPV_FORMAT_DOUBLE) {
        m_speed = *static_cast<double *>(prop->data);
        emit speedChanged();
    } else if (name == "eof-reached" && prop->format == MPV_FORMAT_FLAG) {
        // keep-open=yes pauses at the last frame, so END_FILE is not emitted;
        // this property is the reliable natural-end marker.
        const bool reached = *static_cast<int *>(prop->data) != 0;
        if (reached && !m_eofReached)
            emit fileEnded(0);
        m_eofReached = reached;
    } else if (name == "media-title" && prop->format == MPV_FORMAT_STRING) {
        m_mediaTitle = QString::fromUtf8(*static_cast<char **>(prop->data));
        emit mediaTitleChanged();
    } else if (name == "track-list" && prop->format == MPV_FORMAT_NODE) {
        updateTracks(static_cast<const mpv_node *>(prop->data));
    } else if (name == "video-params/aspect" && prop->format == MPV_FORMAT_DOUBLE) {
        const double aspect = *static_cast<double *>(prop->data);
        if (aspect > 0.0 && aspect != m_videoAspect) {
            m_videoAspect = aspect;
            emit videoAspectChanged();
        }
    }
}
