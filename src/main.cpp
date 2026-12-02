#include <QCoreApplication>
#include <QDir>
#include <QFont>
#include <QGuiApplication>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QSGRendererInterface>
#include <QStandardPaths>
#include <QUrl>

#include <clocale>

#include "mpvobject.h"

int main(int argc, char *argv[])
{
    // libmpv renders through its own OpenGL renderer, so Qt Quick must use
    // the OpenGL backend (not Vulkan/Metal/D3D) for the scene graph.
    QQuickWindow::setGraphicsApi(QSGRendererInterface::OpenGL);

    QGuiApplication app(argc, argv);
    QCoreApplication::setApplicationName("lumaplay");
    QCoreApplication::setOrganizationName("lumaplay");
    QGuiApplication::setDesktopFileName(
        QStringLiteral("org.lumaplay.Lumaplay"));
    QGuiApplication::setWindowIcon(
        QIcon(QStringLiteral(":/qt/qml/Lumaplay/icons/org.lumaplay.Lumaplay.svg")));

    // The custom UI uses fixed pixel sizes (Theme.fontSize).  Keep Qt's
    // default control font at the same size so dialogs, menus and standard
    // controls do not grow or shrink with the host desktop's font setting.
    QFont uiFont = QGuiApplication::font();
    uiFont.setPixelSize(13);
    QGuiApplication::setFont(uiFont);

    // mpv requires the numeric locale to be "C".
    std::setlocale(LC_NUMERIC, "C");

    QQmlApplicationEngine engine;

    // The same state file the player uses for resume positions, so the QML
    // preferences (reduced motion, rendering preset, over-amplification,
    // volume) survive restarts even though the container HOME is ephemeral.
    const QByteArray stateFileEnv = qgetenv("LUMAPLAY_STATE_FILE");
    const QString stateFile = stateFileEnv.isEmpty()
        ? QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation)
              + "/lumaplay.ini"
        : QString::fromUtf8(stateFileEnv);
    engine.rootContext()->setContextProperty("APP_STATE_FILE", stateFile);
    engine.rootContext()->setContextProperty("APP_STATE_URL",
                                             QUrl::fromLocalFile(stateFile));

    QObject::connect(
        &engine, &QQmlApplicationEngine::objectCreationFailed, &app,
        [] { QCoreApplication::exit(-1); }, Qt::QueuedConnection);
    engine.loadFromModule("Lumaplay", "Main");

    // `lumaplay <file-or-url>` opens the file immediately.
    const QStringList args = app.arguments();
    if (!engine.rootObjects().isEmpty()) {
        if (auto *mpv = engine.rootObjects().constFirst()->findChild<MpvObject *>()) {
            if (args.size() > 1) {
                mpv->loadFile(QUrl::fromUserInput(args.at(1), QDir::currentPath(),
                                                  QUrl::AssumeLocalFile));
            }
            // With no file argument the window stays blank; pressing Play
            // loads the last file (QML handles that through play()).
        }
    }

    return app.exec();
}
