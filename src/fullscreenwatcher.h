#pragma once

#include <QDBusServiceWatcher>
#include <QObject>
#include <QString>
#include <QStringList>
#include <qqmlintegration.h>

// What is on each screen that the island makes way for, as reported by a KWin script
// (data/kwin/fullscreen.js) that calls the scriptable slots below over D-Bus. Screens go by name.
class FullScreenWatcher : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "io.github.alnyz.DynamicIsland.FullScreen")
    QML_ELEMENT

    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    // Another island holding the D-Bus name (one left from an earlier login) is asked to quit, and
    // this one takes over. Off for tests, which share the real session bus with a running island.
    Q_PROPERTY(bool takeOver READ takeOver WRITE setTakeOver NOTIFY takeOverChanged)
    // The screens whose front window is full screen.
    Q_PROPERTY(QStringList fullScreens READ fullScreens NOTIFY fullScreensChanged)
    // Those with a window over the island's spot at the top.
    Q_PROPERTY(QStringList covered READ covered NOTIFY coveredChanged)
    // Those with one of Plasma's panels at the top.
    Q_PROPERTY(QStringList panels READ panels NOTIFY panelsChanged)
    // The primary screen, and the one with the window used last. Empty until KWin has answered.
    Q_PROPERTY(QString primary READ primary NOTIFY primaryChanged)
    Q_PROPERTY(QString current READ current NOTIFY currentChanged)
    // KWin's id of that window.
    Q_PROPERTY(QString lastWindow READ lastWindow NOTIFY switched)

public:
    explicit FullScreenWatcher(QObject *parent = nullptr);
    ~FullScreenWatcher() override;

    bool enabled() const { return m_enabled; }
    bool takeOver() const { return m_takeOver; }
    void setTakeOver(bool on);
    void setEnabled(bool on);
    QStringList fullScreens() const { return m_fullScreens; }
    QStringList covered() const { return m_covered; }
    QStringList panels() const { return m_panels; }
    QString primary() const { return m_primary; }
    QString current() const { return m_current; }
    QString lastWindow() const { return m_window; }
    // Whether this instance owns the D-Bus name and its script is loaded into KWin.
    bool loaded() const { return m_loaded; }

public Q_SLOTS:
    // Another window became active. No window, or the island's own surface taking the
    // keyboard, is ignored.
    Q_SCRIPTABLE void reportActivated(const QString &output, const QString &resourceClass, const QString &window);
    // The screen of the active window, which can move to another one while active.
    Q_SCRIPTABLE void reportCurrent(const QString &output);
    // Comma-separated screen names.
    Q_SCRIPTABLE void reportFullScreens(const QString &outputs);
    Q_SCRIPTABLE void reportCovered(const QString &outputs);
    Q_SCRIPTABLE void reportPanels(const QString &outputs);
    Q_SCRIPTABLE void reportPrimary(const QString &output);
    // A newer island taking over asks this one to quit.
    Q_SCRIPTABLE void quit();

Q_SIGNALS:
    void enabledChanged();
    void takeOverChanged();
    void fullScreensChanged();
    void coveredChanged();
    void panelsChanged();
    void primaryChanged();
    void currentChanged();
    // The user switched to another app's window.
    void switched();

private Q_SLOTS:
    // The screen unlocked: KWin's answers from while it was locked may be stale, so start the script anew.
    void onScreenSaverActiveChanged(bool active);

private:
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
    QStringList m_fullScreens, m_covered, m_panels;
    QString m_primary, m_current, m_window;
};
