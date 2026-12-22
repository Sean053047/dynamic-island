#pragma once

#include <QByteArray>
#include <QFileSystemWatcher>
#include <QMap>
#include <QObject>
#include <QTimer>
#include <QVariantList>
#include <qqmlintegration.h>

class QSocketNotifier;

// The mice and keyboards on a Logi Bolt receiver, with their battery. The system doesn't know this
// receiver, so it shows them as plain USB ones without a battery; this asks the receiver itself,
// over the part of it that carries no key presses or movements. Reading it takes a udev rule
// (dyctl logitech): blocked says it's missing.
class LogitechReceiver : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    // There's a receiver, but no permission to read it.
    Q_PROPERTY(bool blocked READ blocked NOTIFY blockedChanged)
    // The ones switched on: [{ id, name, kind ("mouse", "keyboard", ...), battery (-1 unknown), charging,
    // model, dpi, dpis (the ones it can do), buttons: [{ id, to, choices }] }]. The last three come a moment later.
    Q_PROPERTY(QVariantList devices READ devices NOTIFY devicesChanged)
    // What to put back when a device comes on, since it forgets: { model: { "dpi": 1200, "button:83": 86 } }.
    Q_PROPERTY(QVariantMap saved MEMBER m_saved NOTIFY savedChanged)

public:
    explicit LogitechReceiver(QObject *parent = nullptr);
    ~LogitechReceiver() override;

    bool enabled() const { return m_enabled; }
    void setEnabled(bool on);
    bool blocked() const { return m_blocked; }
    QVariantList devices() const { return m_devices; }
    // Asks for the batteries again; they also report changes by themselves.
    Q_INVOKABLE void refresh();
    // Changes "dpi" or "button:<id>" on the device with this id.
    Q_INVOKABLE void set(const QString &id, const QString &key, int value);

    // Whether a hidraw device is the receiver's part to talk to, from its uevent text and report descriptor.
    static bool isReceiver(const QByteArray &uevent, const QByteArray &descriptor);
    // Talks over an open file; it's closed at the end.
    void attach(int fd);

Q_SIGNALS:
    void enabledChanged();
    void blockedChanged();
    void devicesChanged();
    void savedChanged();

private:
    struct Button {
        quint16 id = 0, to = 0;
        quint8 flags = 0, group = 0, groups = 0;
    };
    struct Device {
        QString name;
        int kind = 0;
        quint16 model = 0;
        bool online = false;
        int battery = -1;
        bool charging = false;
        // The battery feature being looked up or in use, and its number on this device (0 none yet).
        quint16 feature = 0;
        quint8 index = 0;
        // The pointer speed and buttons: their feature numbers, and what was read so far.
        bool detailsAsked = false;
        quint8 dpiIndex = 0, buttonsIndex = 0;
        int dpi = 0;
        QVariantList dpis;
        QList<Button> buttons;
        int buttonCount = 0;
        bool buttonsRead = false;
        // Just switched on: the saved settings go back on it.
        bool restoreDpi = false, restoreButtons = false;
    };
    static QString modelName(const Device &d);
    static QVariantList choices(const Device &d, const Button &b);
    void askDetails(quint8 slot);
    void takeDpi(quint8 slot, const QByteArray &m);
    void takeButtons(quint8 slot, const QByteArray &m);
    void sendDpi(quint8 slot, int dpi);
    void sendButton(quint8 slot, quint16 id, quint16 to);
    void scan();
    void detach();
    void readAll();
    void take(const QByteArray &m);
    void send(const QByteArray &m);
    void ask(quint8 slot);
    void findFeature(quint8 slot, quint16 feature);
    void readBattery(quint8 slot, const QByteArray &data);
    void publish();
    void setBlocked(bool on);

    bool m_enabled = false;
    bool m_blocked = false;
    int m_fd = -1;
    QSocketNotifier *m_reader = nullptr;
    QMap<quint8, Device> m_slots;
    QVariantList m_devices;
    QVariantMap m_saved;
    // Notices the receiver plugged in, or the permission given.
    QFileSystemWatcher m_dev;
    QTimer m_rescan;
};
