#pragma once

#include <QObject>
#include <QString>
#include <QStringList>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>
#include <functional>
#include <qqmlintegration.h>

// The Wi-Fi networks in range, for the Wi-Fi quick button's list: pick one to connect.
// Lists through nmcli. A saved or open network connects through nmcli too; a new one with a
// password is handed to NetworkManager over D-Bus, so the password never shows in a command line,
// and its profile is removed again if the connection fails (a wrong password isn't kept).
class WifiNetworks : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // [{ssid, signal (0-100), security, secure, active, saved}]: the connected one first, then saved
    // ones, then by signal.
    Q_PROPERTY(QVariantList networks READ networks NOTIFY networksChanged)
    // The network being connected to; empty when none.
    Q_PROPERTY(QString busy READ busy NOTIFY busyChanged)

public:
    explicit WifiNetworks(QObject *parent = nullptr);

    QVariantList networks() const { return m_networks; }
    QString busy() const { return m_busy; }

    // Reads the list again; rescan first asks the card to look around (it takes a few seconds).
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void rescan();
    // A saved or open network needs no password.
    Q_INVOKABLE void connectTo(const QString &ssid, const QString &password = QString());
    // Whether connectTo can do it here; 802.1X (work or school logins) and WEP go to System Settings.
    Q_INVOKABLE static bool canJoin(const QString &security);

    // nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY device wifi list -> networks, one per name (the
    // strongest), hidden ones left out.
    static QVariantList parseList(const QString &text);
    // Splits one line of nmcli's terse output, where a field's ':' is written "\:".
    static QStringList splitTerse(const QString &line);
    // The key management NetworkManager wants for a security string: "sae" for WPA3 only,
    // "wpa-psk" for WPA/WPA2, "none" for open, "" for what this can't join.
    static QString keyMgmt(const QString &security);
    // Saved names, then the networks in range, merged and sorted.
    static QVariantList merge(const QVariantList &inRange, const QStringList &savedSsids);

Q_SIGNALS:
    void networksChanged();
    void busyChanged();
    // After connectTo: ok, or why not.
    void finished(bool ok, const QString &message);

private Q_SLOTS:
    void onActiveStateChanged(uint state, uint reason);

private:
    void endJoin(bool ok);
    void run(const QStringList &args, std::function<void(int, const QString &, const QString &)> done);
    void readSaved(const QStringList &uuids, QStringList ssids, std::function<void(const QStringList &)> done);
    void joinNew(const QString &ssid, const QString &password, const QString &security);
    void finish(bool ok, const QString &message);

    QVariantList m_networks;
    // Saved profile uuid by network name, for connecting to it.
    QVariantMap m_savedUuids;
    QString m_busy;
    // The network being joined for the first time: its new profile and its activation.
    QString m_profile;
    QString m_active;
    QTimer m_joinTimeout;
};
