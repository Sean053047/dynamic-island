#pragma once

#include <QByteArray>
#include <QMap>
#include <QObject>
#include <QTimer>
#include <QVariantMap>
#include <qqmlintegration.h>

class QSocketNotifier;

// The battery of each AirPod and the case, and where each one is (in the ear, out, in the case).
// Bluetooth itself only carries one battery number, and AirPods don't even send that to Linux, so
// this talks to them over Apple's own channel. They report changes by themselves: nothing is polled.
class PodsLink : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // Bluetooth address of the connected AirPods; empty closes the link.
    Q_PROPERTY(QString address READ address WRITE setAddress NOTIFY addressChanged)
    // Empty until they first report, then { left, right, box, single, leftAt, rightAt }:
    // the first four { level (-1 never seen), charging, live (false: the last known level) },
    // single for headphones in one piece; the last two "ear", "out", "case" or "" (unknown).
    Q_PROPERTY(QVariantMap state READ state NOTIFY stateChanged)
    // The settings these AirPods told they have, by key (kSettings in the source), as numbers.
    Q_PROPERTY(QVariantMap settings READ settings NOTIFY settingsChanged)

public:
    struct Part {
        int level = -1;
        bool charging = false;
        bool live = false;
        bool operator==(const Part &o) const { return level == o.level && charging == o.charging && live == o.live; }
    };
    struct State {
        Part left, right, box, single;
        QString leftAt, rightAt;
        // The side the battery report names first is the one the ear report names first.
        bool leftFirst = true;
        bool known = false;
        // Went quiet inside the case.
        bool leftShut = false, rightShut = false;
        // As last reported, first and second.
        int firstEar = -1, secondEar = -1;
        bool operator==(const State &o) const
        {
            return left == o.left && right == o.right && box == o.box && single == o.single && leftAt == o.leftAt && rightAt == o.rightAt
                && leftFirst == o.leftFirst && known == o.known && leftShut == o.leftShut && rightShut == o.rightShut && firstEar == o.firstEar && secondEar == o.secondEar;
        }
    };
    // Takes in one packet; false when it isn't about battery or ears, or is damaged.
    static bool take(const QByteArray &packet, State &state);
    static QVariantMap toMap(const State &state);
    // The same for a report of a setting: "noise" and so on, with the four bytes it came with.
    static bool takeSetting(const QByteArray &packet, QMap<QString, QByteArray> &settings);
    // What changes one, keeping the bytes that aren't its value; empty when it isn't known or allowed.
    static QByteArray settingPacket(const QString &key, int value, const QMap<QString, QByteArray> &settings);

    explicit PodsLink(QObject *parent = nullptr);
    ~PodsLink() override;

    QString address() const { return m_address; }
    void setAddress(const QString &address);
    QVariantMap state() const { return toMap(m_state); }
    QVariantMap settings() const;
    // Changes one of the settings; they keep it themselves.
    Q_INVOKABLE void set(const QString &key, int value);

Q_SIGNALS:
    void addressChanged();
    void stateChanged();
    void settingsChanged();

private:
    void open();
    void close();
    void fail();
    void connected();
    void readAll();
    void send(const QByteArray &packet);

    QString m_address;
    State m_state;
    QMap<QString, QByteArray> m_settings;
    bool m_featuresAsked = false;
    int m_fd = -1;
    QSocketNotifier *m_reader = nullptr;
    QSocketNotifier *m_writer = nullptr;
    QTimer m_retry;
    int m_failures = 0;
    bool m_asked = false;
};
