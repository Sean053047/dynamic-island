#include "memory.h"

#include <QPixmapCache>
#include <QQmlEngine>
#include <QTimer>

#include <cstdlib>
#ifdef __GLIBC__
#include <malloc.h>
#endif

void Memory::release(const QList<QQuickWindow *> &windows)
{
    for (QQuickWindow *window : windows)
        if (window)
            window->releaseResources();
    if (QQmlEngine *engine = qmlEngine(this)) {
        engine->collectGarbage();
        engine->trimComponentCache();
    }
    QPixmapCache::clear();
    // Objects let go above are deleted by the event loop first.
    QTimer::singleShot(500, this, [] {
#ifdef __GLIBC__
        malloc_trim(0);
#endif
    });
}
