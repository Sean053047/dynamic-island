#include "wifinetworks.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusReply>
#include <QMap>
#include <QProcess>
#include <QTimer>
#include <algorithm>

using NMSettings = QMap<QString, QVariantMap>;
Q_DECLARE_METATYPE(NMSettings)

namespace
{
const QString kNM = QStringLiteral("org.freedesktop.NetworkManager");
const QString kNMPath = QStringLiteral("/org/freedesktop/NetworkManager");
}

WifiNetworks::WifiNetworks(QObject *parent)
    : QObject(parent)
{
    qDBusRegisterMetaType<NMSettings>();
    m_joinTimeout.setSingleShot(true);
    m_joinTimeout.setInterval(45000);
    connect(&m_joinTimeout, &QTimer::timeout, this, [this] { endJoin(false); });
    refresh();
}

void WifiNetworks::run(const QStringList &args, std::function<void(int, const QString &, const QString &)> done)
{
    auto *proc = new QProcess(this);
    connect(proc, &QProcess::finished, this, [proc, done](int code) {
        done(code, QString::fromUtf8(proc->readAllStandardOutput()), QString::fromUtf8(proc->readAllStandardError()).trimmed());
        proc->deleteLater();
    });
    connect(proc, &QProcess::errorOccurred, this, [proc, done](QProcess::ProcessError e) {
        if (e == QProcess::FailedToStart) {
            done(-1, QString(), QStringLiteral("nmcli isn't installed"));
            proc->deleteLater();
        }
    });
    proc->start(QStringLiteral("nmcli"), args);
}

QStringList WifiNetworks::splitTerse(const QString &line)
{
    QStringList fields{QString()};
    for (int i = 0; i < line.size(); ++i) {
        const QChar c = line.at(i);
        if (c == QLatin1Char('\\') && i + 1 < line.size()) {
            fields.last() += line.at(++i);
        } else if (c == QLatin1Char(':')) {
            fields.append(QString());
        } else {
            fields.last() += c;
        }
    }
    return fields;
}

QVariantList WifiNetworks::parseList(const QString &text)
{
    QMap<QString, QVariantMap> byName;
    for (const QString &line : text.split(QLatin1Char('\n'), Qt::SkipEmptyParts)) {
        const QStringList f = splitTerse(line);
        if (f.size() < 4 || f.at(1).isEmpty())
            continue;
        const QString ssid = f.at(1);
        const QString security = f.at(3).trimmed();
        const bool active = f.at(0).trimmed() == QLatin1String("*");
        const int signal = f.at(2).toInt();
        QVariantMap n = byName.value(ssid);
        if (n.isEmpty() || signal > n.value(QStringLiteral("signal")).toInt()) {
            n.insert(QStringLiteral("ssid"), ssid);
            n.insert(QStringLiteral("signal"), signal);
            n.insert(QStringLiteral("security"), security);
            n.insert(QStringLiteral("secure"), !security.isEmpty() && security != QLatin1String("--"));
        }
        n.insert(QStringLiteral("active"), n.value(QStringLiteral("active")).toBool() || active);
        byName.insert(ssid, n);
    }
    QVariantList out;
    for (const QVariantMap &n : byName)
        out.append(n);
    return out;
}

QVariantList WifiNetworks::merge(const QVariantList &inRange, const QStringList &savedSsids)
{
    QList<QVariantMap> list;
    for (const QVariant &v : inRange) {
        QVariantMap n = v.toMap();
        n.insert(QStringLiteral("saved"), savedSsids.contains(n.value(QStringLiteral("ssid")).toString()));
        list.append(n);
    }
    std::sort(list.begin(), list.end(), [](const QVariantMap &a, const QVariantMap &b) {
        const auto rank = [](const QVariantMap &n) {
            return n.value(QStringLiteral("active")).toBool() ? 0 : n.value(QStringLiteral("saved")).toBool() ? 1 : 2;
        };
        if (rank(a) != rank(b))
            return rank(a) < rank(b);
        return a.value(QStringLiteral("signal")).toInt() > b.value(QStringLiteral("signal")).toInt();
    });
    QVariantList out;
    for (const QVariantMap &n : list)
        out.append(n);
    return out;
}

QString WifiNetworks::keyMgmt(const QString &security)
{
    const QString s = security.trimmed();
    if (s.isEmpty() || s == QLatin1String("--"))
        return QStringLiteral("none");
    if (s.contains(QLatin1String("802.1X")) || s.contains(QLatin1String("WEP")))
        return QString();
    if (s.contains(QLatin1String("WPA1")) || s.contains(QLatin1String("WPA2")))
        return QStringLiteral("wpa-psk");
    if (s.contains(QLatin1String("WPA3")))
        return QStringLiteral("sae");
    return QString();
}

bool WifiNetworks::canJoin(const QString &security)
{
    return !keyMgmt(security).isEmpty();
}

void WifiNetworks::refresh()
{
    run({QStringLiteral("-t"), QStringLiteral("-f"), QStringLiteral("IN-USE,SSID,SIGNAL,SECURITY"), QStringLiteral("device"), QStringLiteral("wifi"),
         QStringLiteral("list"), QStringLiteral("--rescan"), QStringLiteral("no")},
        [this](int, const QString &list, const QString &) {
            const QVariantList inRange = parseList(list);
            run({QStringLiteral("-t"), QStringLiteral("-f"), QStringLiteral("UUID,TYPE"), QStringLiteral("connection"), QStringLiteral("show")},
                [this, inRange](int, const QString &out, const QString &) {
                    QStringList uuids;
                    for (const QString &line : out.split(QLatin1Char('\n'), Qt::SkipEmptyParts)) {
                        const QStringList f = splitTerse(line);
                        if (f.size() >= 2 && f.at(1) == QLatin1String("802-11-wireless"))
                            uuids << f.at(0);
                    }
                    m_savedUuids.clear();
                    readSaved(uuids, {}, [this, inRange](const QStringList &ssids) {
                        const QVariantList merged = merge(inRange, ssids);
                        if (merged != m_networks) {
                            m_networks = merged;
                            Q_EMIT networksChanged();
                        }
                    });
                });
        });
}

// One profile at a time: nmcli prints each profile's fields on their own lines.
void WifiNetworks::readSaved(const QStringList &uuids, QStringList ssids, std::function<void(const QStringList &)> done)
{
    if (uuids.isEmpty()) {
        done(ssids);
        return;
    }
    const QString uuid = uuids.first();
    run({QStringLiteral("-g"), QStringLiteral("802-11-wireless.ssid"), QStringLiteral("connection"), QStringLiteral("show"), QStringLiteral("uuid"), uuid},
        [this, uuids, ssids, done, uuid](int, const QString &out, const QString &) mutable {
            const QString ssid = out.trimmed();
            if (!ssid.isEmpty()) {
                ssids << ssid;
                m_savedUuids.insert(ssid, uuid);
            }
            readSaved(uuids.mid(1), ssids, done);
        });
}

void WifiNetworks::rescan()
{
    // Refused when the card scanned a moment ago; the list then is fresh anyway.
    run({QStringLiteral("device"), QStringLiteral("wifi"), QStringLiteral("rescan")}, [this](int, const QString &, const QString &) {
        QTimer::singleShot(2500, this, &WifiNetworks::refresh);
    });
}

// Activated (2) is done; deactivated (4) is a failure, most often a wrong password, and the new
// profile goes so it isn't offered as saved.
void WifiNetworks::onActiveStateChanged(uint state, uint)
{
    if (state == 2)
        endJoin(true);
    else if (state == 4)
        endJoin(false);
}

void WifiNetworks::endJoin(bool ok)
{
    if (m_active.isEmpty())
        return;
    QDBusConnection::systemBus().disconnect(kNM, m_active, QStringLiteral("org.freedesktop.NetworkManager.Connection.Active"),
                                            QStringLiteral("StateChanged"), this, SLOT(onActiveStateChanged(uint, uint)));
    m_joinTimeout.stop();
    if (!ok)
        QDBusConnection::systemBus().asyncCall(
            QDBusMessage::createMethodCall(kNM, m_profile, QStringLiteral("org.freedesktop.NetworkManager.Settings.Connection"), QStringLiteral("Delete")));
    m_active.clear();
    m_profile.clear();
    finish(ok, ok ? QString() : QStringLiteral("Couldn't connect: wrong password?"));
}

void WifiNetworks::finish(bool ok, const QString &message)
{
    m_busy.clear();
    Q_EMIT busyChanged();
    Q_EMIT finished(ok, message);
    refresh();
}

void WifiNetworks::connectTo(const QString &ssid, const QString &password)
{
    if (!m_busy.isEmpty() || ssid.isEmpty())
        return;
    QString security;
    for (const QVariant &v : std::as_const(m_networks))
        if (v.toMap().value(QStringLiteral("ssid")).toString() == ssid)
            security = v.toMap().value(QStringLiteral("security")).toString();
    m_busy = ssid;
    Q_EMIT busyChanged();
    const auto done = [this](int code, const QString &, const QString &err) {
        finish(code == 0, code == 0 ? QString() : (err.isEmpty() ? QStringLiteral("Couldn't connect") : err.section(QLatin1Char('\n'), -1)));
    };
    if (m_savedUuids.contains(ssid)) {
        run({QStringLiteral("connection"), QStringLiteral("up"), QStringLiteral("uuid"), m_savedUuids.value(ssid).toString()}, done);
    } else if (keyMgmt(security) == QLatin1String("none")) {
        run({QStringLiteral("device"), QStringLiteral("wifi"), QStringLiteral("connect"), ssid}, done);
    } else if (canJoin(security) && !password.isEmpty()) {
        joinNew(ssid, password, security);
    } else {
        finish(false, password.isEmpty() ? QStringLiteral("This network needs a password") : QStringLiteral("Join this network from System Settings"));
    }
}

void WifiNetworks::joinNew(const QString &ssid, const QString &password, const QString &security)
{
    // The Wi-Fi card: the first device of type 2 (wifi).
    run({QStringLiteral("-t"), QStringLiteral("-f"), QStringLiteral("DEVICE,TYPE"), QStringLiteral("device")}, [=, this](int, const QString &out, const QString &) {
        QString iface;
        for (const QString &line : out.split(QLatin1Char('\n'), Qt::SkipEmptyParts)) {
            const QStringList f = splitTerse(line);
            if (f.size() >= 2 && f.at(1) == QLatin1String("wifi")) {
                iface = f.at(0);
                break;
            }
        }
        auto bus = QDBusConnection::systemBus();
        auto get = QDBusMessage::createMethodCall(kNM, kNMPath, kNM, QStringLiteral("GetDeviceByIpIface"));
        get << iface;
        const QDBusReply<QDBusObjectPath> device = bus.call(get);
        if (iface.isEmpty() || !device.isValid()) {
            finish(false, QStringLiteral("No Wi-Fi card found"));
            return;
        }
        NMSettings settings;
        settings[QStringLiteral("connection")] = {{QStringLiteral("id"), ssid}, {QStringLiteral("type"), QStringLiteral("802-11-wireless")}};
        settings[QStringLiteral("802-11-wireless")] = {{QStringLiteral("ssid"), ssid.toUtf8()}, {QStringLiteral("mode"), QStringLiteral("infrastructure")}};
        settings[QStringLiteral("802-11-wireless-security")] = {{QStringLiteral("key-mgmt"), keyMgmt(security)}, {QStringLiteral("psk"), password}};
        auto add = QDBusMessage::createMethodCall(kNM, kNMPath, kNM, QStringLiteral("AddAndActivateConnection"));
        add << QVariant::fromValue(settings) << QVariant::fromValue(device.value()) << QVariant::fromValue(QDBusObjectPath(QStringLiteral("/")));
        auto *pending = new QDBusPendingCallWatcher(bus.asyncCall(add), this);
        connect(pending, &QDBusPendingCallWatcher::finished, this, [this, pending] {
            pending->deleteLater();
            const QDBusPendingReply<QDBusObjectPath, QDBusObjectPath> reply = *pending;
            if (reply.isError()) {
                finish(false, reply.error().message());
                return;
            }
            m_profile = reply.argumentAt<0>().path();
            m_active = reply.argumentAt<1>().path();
            QDBusConnection::systemBus().connect(kNM, m_active, QStringLiteral("org.freedesktop.NetworkManager.Connection.Active"),
                                                 QStringLiteral("StateChanged"), this, SLOT(onActiveStateChanged(uint, uint)));
            m_joinTimeout.start();
            // It may have finished before the subscription took.
            auto get = QDBusMessage::createMethodCall(kNM, m_active, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Get"));
            get << QStringLiteral("org.freedesktop.NetworkManager.Connection.Active") << QStringLiteral("State");
            const QDBusReply<QVariant> state = QDBusConnection::systemBus().call(get);
            if (state.isValid())
                onActiveStateChanged(state.value().toUInt(), 0);
        });
    });
}
