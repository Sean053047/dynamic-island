#include "fullscreenwatcher.h"

#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusReply>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QStandardPaths>
#include <QThread>
#include <QTimer>

#include <csignal>

namespace
{
const QString kService = QStringLiteral("io.github.alnyz.DynamicIsland");
const QString kPath = QStringLiteral("/FullScreen");
const QString kScriptName = QStringLiteral("dynamic-island-fullscreen");

QDBusMessage scripting(const QString &method)
{
    return QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/Scripting"), QStringLiteral("org.kde.kwin.Scripting"), method);
}
}

FullScreenWatcher::FullScreenWatcher(QObject *parent)
    : QObject(parent)
{
}

FullScreenWatcher::~FullScreenWatcher()
{
    unloadScript();
}

void FullScreenWatcher::setEnabled(bool on)
{
    if (on == m_enabled)
        return;
    m_enabled = on;
    // Loaded once the event loop runs, so properties set alongside (takeOver) are in place.
    if (on)
        QTimer::singleShot(0, this, [this] {
            if (m_enabled && !m_loaded)
                loadScript();
        });
    else
        unloadScript();
    Q_EMIT enabledChanged();
}

void FullScreenWatcher::setScreenName(const QString &name)
{
    if (name == m_screen)
        return;
    m_screen = name;
    Q_EMIT screenNameChanged();
    update();
}

void FullScreenWatcher::reportActivated(const QString &output, bool fullScreen, const QString &resourceClass)
{
    if (resourceClass.isEmpty() || resourceClass == QLatin1String("dynamic-island"))
        return;
    m_output = output;
    m_fullScreen = fullScreen;
    update();
    Q_EMIT switched();
}

void FullScreenWatcher::reportFullScreen(const QString &output, bool fullScreen)
{
    m_output = output;
    m_fullScreen = fullScreen;
    update();
}

void FullScreenWatcher::reportCovered(const QString &outputs)
{
    m_covered = outputs.split(QLatin1Char(','), Qt::SkipEmptyParts);
    update();
}

void FullScreenWatcher::update()
{
    const bool under = m_screen.isEmpty() ? !m_covered.isEmpty() : m_covered.contains(m_screen);
    if (under != m_windowUnder) {
        m_windowUnder = under;
        Q_EMIT windowUnderChanged();
    }
    const bool on = m_fullScreen && (m_screen.isEmpty() || m_output == m_screen);
    if (on == m_active)
        return;
    m_active = on;
    Q_EMIT activeChanged();
}

void FullScreenWatcher::setTakeOver(bool on)
{
    if (on == m_takeOver)
        return;
    m_takeOver = on;
    Q_EMIT takeOverChanged();
}

void FullScreenWatcher::quit()
{
    QCoreApplication::quit();
}

bool FullScreenWatcher::takeOverName()
{
    auto bus = QDBusConnection::sessionBus();
    const QDBusReply<uint> owner = bus.interface()->servicePid(kService);
    bus.call(QDBusMessage::createMethodCall(kService, kPath, QStringLiteral("io.github.alnyz.DynamicIsland.FullScreen"), QStringLiteral("quit")),
             QDBus::Block, 2000);
    const auto waitForName = [&bus](int tenths) {
        for (int i = 0; i < tenths; ++i) {
            if (bus.registerService(kService))
                return true;
            QThread::msleep(100);
        }
        return false;
    };
    if (waitForName(30))
        return true;
    // One that doesn't quit (its compositor went away under it) is stopped, if it is an island.
    if (owner.isValid() && owner.value() > 1) {
        const pid_t pid = pid_t(owner.value());
        if (QFileInfo(QStringLiteral("/proc/%1/exe").arg(pid)).symLinkTarget().endsWith(QLatin1String("/dynamic-island"))) {
            qWarning("FullScreenWatcher: the other island (pid %d) didn't quit; stopping it", int(pid));
            ::kill(pid, SIGKILL);
            return waitForName(30);
        }
    }
    return false;
}

void FullScreenWatcher::loadScript()
{
    auto bus = QDBusConnection::sessionBus();
    // Another running island owns the name; its script must stay loaded, unless we take over.
    if (!bus.registerService(kService) && !(m_takeOver && takeOverName())) {
        qWarning("FullScreenWatcher: could not take %s on the session bus", qPrintable(kService));
        return;
    }
    if (!bus.registerObject(kPath, this, QDBusConnection::ExportScriptableSlots)) {
        bus.unregisterService(kService);
        return;
    }
    m_loaded = true;
    // A KWin that starts anew (a new login, or after a crash) has none of our script.
    if (!m_kwin) {
        m_kwin = new QDBusServiceWatcher(QStringLiteral("org.kde.KWin"), bus, QDBusServiceWatcher::WatchForRegistration, this);
        connect(m_kwin, &QDBusServiceWatcher::serviceRegistered, this, [this] {
            if (m_loaded)
                installScript();
        });
        bus.connect(QStringLiteral("org.freedesktop.ScreenSaver"), QString(), QStringLiteral("org.freedesktop.ScreenSaver"), QStringLiteral("ActiveChanged"), this,
                    SLOT(onScreenSaverActiveChanged(bool)));
    }
    installScript();
}

void FullScreenWatcher::onScreenSaverActiveChanged(bool active)
{
    if (!active && m_loaded)
        installScript();
}

void FullScreenWatcher::installScript()
{
    auto bus = QDBusConnection::sessionBus();
    // KWin loads scripts from a file, so the bundled one is copied out first.
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::CacheLocation);
    QDir().mkpath(dir);
    const QString path = dir + QStringLiteral("/fullscreen.js");
    QFile::remove(path);
    if (!QFile::copy(QStringLiteral(":/data/kwin/fullscreen.js"), path)) {
        qWarning("FullScreenWatcher: could not write %s", qPrintable(path));
        return;
    }
    // A script left over from a crash would still call the old instance.
    bus.call(scripting(QStringLiteral("unloadScript")) << kScriptName);
    const QDBusReply<int> id = bus.call(scripting(QStringLiteral("loadScript")) << path << kScriptName);
    if (!id.isValid() || id.value() < 0) {
        qWarning("FullScreenWatcher: KWin did not load the script");
        return;
    }
    // Scripting.start runs every loaded script not yet running, ours included. Not Script<id>.run:
    // KWin numbers a new script by how many are loaded, so after an unload the number can belong to
    // another script still there, which then gets the call while ours never starts.
    bus.call(scripting(QStringLiteral("start")));
}

void FullScreenWatcher::unloadScript()
{
    if (!m_loaded)
        return;
    m_loaded = false;
    auto bus = QDBusConnection::sessionBus();
    bus.call(scripting(QStringLiteral("unloadScript")) << kScriptName);
    bus.unregisterObject(kPath);
    bus.unregisterService(kService);
}
