#pragma once

#include <QDBusServiceWatcher>
#include <QObject>
#include <QString>
#include <QStringList>
#include <qqmlintegration.h>

// Whether a full-screen window covers the island's screen, as reported by a KWin script
// (data/kwin/fullscreen.js) that calls the scriptable slots below over D-Bus.
class FullScreenWatcher : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "io.github.alnyz.DynamicIsland.FullScreen")
    QML_ELEMENT

    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    Q_PROPERTY(QString screenName READ screenName WRITE setScreenName NOTIFY screenNameChanged)
    // Another island holding the D-Bus name (one left from an earlier login) is asked to quit, and
    // this one takes over. Off for tests, which share the real session bus with a running island.
    Q_PROPERTY(bool takeOver READ takeOver WRITE setTakeOver NOTIFY takeOverChanged)
    Q_PROPERTY(bool active READ active NOTIFY activeChanged)
    // A window overlaps the island's spot at the top of its screen.
    Q_PROPERTY(bool windowUnder READ windowUnder NOTIFY windowUnderChanged)

public:
    explicit FullScreenWatcher(QObject *parent = nullptr);
    ~FullScreenWatcher() override;

    bool enabled() const { return m_enabled; }
    bool takeOver() const { return m_takeOver; }
    void setTakeOver(bool on);
    void setEnabled(bool on);
    QString screenName() const { return m_screen; }
    void setScreenName(const QString &name);
    bool active() const { return m_active; }
    bool windowUnder() const { return m_windowUnder; }
    // Whether this instance owns the D-Bus name and its script is loaded into KWin.
    bool loaded() const { return m_loaded; }

public Q_SLOTS:
    // Another window became active. No window, or the island's own surface taking the
    // keyboard, is ignored so the open panel neither closes nor drops behind a game.
    Q_SCRIPTABLE void reportActivated(const QString &output, bool fullScreen, const QString &resourceClass);
    // The active window entered or left full screen, or moved to another screen.
    Q_SCRIPTABLE void reportFullScreen(const QString &output, bool fullScreen);
    // The screens (comma-separated names) that have a window under the island's spot.
    Q_SCRIPTABLE void reportCovered(const QString &outputs);
    // A newer island taking over asks this one to quit.
    Q_SCRIPTABLE void quit();

Q_SIGNALS:
    void enabledChanged();
    void takeOverChanged();
    void screenNameChanged();
    void activeChanged();
    void windowUnderChanged();
    // The user switched to another app's window.
    void switched();

private Q_SLOTS:
    // The screen unlocked: KWin's answers from while it was locked may be stale, so start the script anew.
    void onScreenSaverActiveChanged(bool active);

private:
    void update();
    void loadScript();
    // Copies the script out and has KWin run it; again whenever KWin starts anew.
    void installScript();
    // Gets the name from the island holding it; true once it's ours.
    bool takeOverName();
    void unloadScript();

    bool m_enabled = false;
    bool m_takeOver = false;
    QDBusServiceWatcher *m_kwin = nullptr;
    bool m_loaded = false;
    QString m_screen;
    QString m_output;
    bool m_fullScreen = false;
    bool m_active = false;
    QStringList m_covered;
    bool m_windowUnder = false;
};
