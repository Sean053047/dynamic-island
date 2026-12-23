#pragma once

#include <QObject>
#include <QQuickWindow>
#include <qqmlintegration.h>

// Hands memory back that a closed panel or settings window leaves behind.
class Memory : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

public:
    using QObject::QObject;

    // Drops what was only kept in case it's needed again (unused pictures, components and script
    // objects), then gives the freed memory back to the system: the C library holds on to it otherwise.
    // Takes a moment, so call it while nothing moves.
    Q_INVOKABLE void release(const QList<QQuickWindow *> &windows);
};
