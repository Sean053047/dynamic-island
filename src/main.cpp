#include <QApplication>
#include <QQmlApplicationEngine>
#include <QSocketNotifier>

#include <csignal>
#include <sys/socket.h>
#include <unistd.h>

namespace
{
int quitPipe[2] = {-1, -1};

// Only writes a byte: the event loop below does the quitting, outside the signal handler.
void onQuitSignal(int)
{
    const char b = 1;
    [[maybe_unused]] const auto n = ::write(quitPipe[1], &b, 1);
}

// SIGTERM ("dynamic-island off") and Ctrl+C quit cleanly, so the KWin script is unloaded.
void quitOnSignals(QApplication &app)
{
    if (::socketpair(AF_UNIX, SOCK_STREAM, 0, quitPipe) != 0)
        return;
    auto *notifier = new QSocketNotifier(quitPipe[0], QSocketNotifier::Read, &app);
    QObject::connect(notifier, &QSocketNotifier::activated, &app, [] { QCoreApplication::quit(); });
    struct sigaction sa = {};
    sa.sa_handler = onQuitSignal;
    sigemptyset(&sa.sa_mask);
    sa.sa_flags = SA_RESTART;
    ::sigaction(SIGTERM, &sa, nullptr);
    ::sigaction(SIGINT, &sa, nullptr);
}
}

int main(int argc, char *argv[])
{
    // Render on the main thread. With the threaded loop a frame can reach KWin between the requests
    // that make a new blur object and give it its region, and KWin then blurs the whole window for
    // that frame: a panel-sized frosted box flashes while the pill folds and unfolds.
    if (!qEnvironmentVariableIsSet("QSG_RENDER_LOOP"))
        qputenv("QSG_RENDER_LOOP", "basic");
    // QApplication, not QGuiApplication: the settings window uses the desktop style, which needs QtWidgets.
    QApplication app(argc, argv);
    // KGlobalAccel files the shortcut under this app in System Settings → Shortcuts.
    app.setDesktopFileName(QStringLiteral("dynamic-island"));
    app.setApplicationDisplayName(QStringLiteral("Dynamic Island"));

    // Closing the settings window must not quit the island.
    app.setQuitOnLastWindowClosed(false);
    quitOnSignals(app);

    QQmlApplicationEngine engine;
    engine.loadFromModule("Island", "Main");
    if (engine.rootObjects().isEmpty())
        return 1;

    return app.exec();
}
