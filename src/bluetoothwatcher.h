#pragma once

#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QMap>
#include <QObject>
#include <QVariantList>
#include <QVariantMap>
#include <qqmlintegration.h>

// BlueZ's GetManagedObjects reply: object path -> interface -> properties.
using BluezInterfaces = QMap<QString, QVariantMap>;
using BluezObjects = QMap<QDBusObjectPath, BluezInterfaces>;

// Reports BlueZ devices connecting and disconnecting, with their battery when they share it,
// and keeps the list of connected devices for the panel and the idle pill.
class BluetoothWatcher : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // Connected devices: [{path, name, icon, battery (-1 when unknown), pods}], by name. pods is the
    // Bluetooth address of AirPods (see PodsLink), empty for anything else.
    Q_PROPERTY(QVariantList devices READ devices NOTIFY devicesChanged)
    // Paired devices, connected or not: [{path, name, icon, connected, battery}], connected first.
    Q_PROPERTY(QVariantList paired READ paired NOTIFY devicesChanged)
    // The device being connected or disconnected, by path; empty when none.
    Q_PROPERTY(QString busy READ busy NOTIFY busyChanged)

public:
    explicit BluetoothWatcher(QObject *parent = nullptr);

    // {name, icon, connected, battery (-1 when unknown)} from org.bluez.Device1 and Battery1 properties.
    static QVariantMap describe(const QVariantMap &device, const QVariantMap &battery, bool connected);
    // The connected devices among BlueZ's objects.
    static QVariantList connectedDevices(const BluezObjects &objects);
    // The paired devices among BlueZ's objects, connected ones first, then by name.
    static QVariantList pairedDevices(const BluezObjects &objects);

    QVariantList devices() const { return m_devices; }
    QVariantList paired() const { return m_paired; }
    QString busy() const { return m_busy; }
    Q_INVOKABLE void refresh();
    // Connects or disconnects a paired device (its path); actionFailed says why when it can't.
    Q_INVOKABLE void connectDevice(const QString &path);
    Q_INVOKABLE void disconnectDevice(const QString &path);

Q_SIGNALS:
    void deviceChanged(const QVariantMap &device);
    void devicesChanged();
    void busyChanged();
    void actionFailed(const QString &message);

private Q_SLOTS:
    void onPropertiesChanged(const QString &interface, const QVariantMap &changed, const QStringList &invalidated, const QDBusMessage &message);

    void onObjectsChanged();

private:
    void report(const QString &path, bool connected);
    void call(const QString &path, const QString &method);
    QVariantList m_devices;
    QVariantList m_paired;
    QString m_busy;
};
