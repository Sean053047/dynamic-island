#pragma once

#include <QHash>
#include <QSet>
#include <QObject>
#include <QRegion>
#include <QRectF>
#include <QWindow>
#include <qqmlintegration.h>

class InputRegion : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

public:
    using QObject::QObject;

    // On Qt Wayland, QWindow::setMask sets the surface input region, so clicks
    // outside the visible pill fall through to the panel underneath. extra takes clicks as well.
    Q_INVOKABLE void set(QWindow *window, const QRectF &rect, const QRectF &extra = QRectF());
    // The mask for rect; an empty one becomes 1x1, since an empty mask lets the whole window take clicks.
    static QRect maskRect(const QRectF &rect);
    // Lets the layer-shell surface take keyboard focus when clicked (OnDemand), or never.
    // Exclusive takes it straight away, for the panel opened with the shortcut.
    Q_INVOKABLE void setKeyboard(QWindow *window, bool on, bool exclusive = false);
    // Makes a new window part of the desktop, at the top of the named screen. Call it before it shows.
    Q_INVOKABLE void prepare(QWindow *window, const QString &screenName);
    // How many pixels windows leave free at the top; 0 for none.
    Q_INVOKABLE void setReserved(QWindow *window, int pixels);
    // Overlay sits above full-screen windows; Top, the usual layer, sits below them.
    Q_INVOKABLE void setLayer(QWindow *window, bool overlay);
    // KWin blurs what's behind the island's rounded shape (for the see-through look), or nothing.
    Q_INVOKABLE void setBlur(QWindow *window, const QRectF &rect, qreal radius, qreal topRadius, qreal ear, bool on);
    // The blur region: rect with rounded corners, as KWin takes it.
    static QRegion roundedRegion(const QRectF &rect, qreal radius, qreal topRadius, qreal ear);

private:
    // What KWin was last told for each window. Every call makes KWin a new blur object, and until its
    // region arrives KWin blurs the whole window, so an unchanged blur isn't sent again.
    QHash<QWindow *, QRegion> m_blur;
    // Those whose blur goes out with their next frame. Setting it deletes the one before, and KWin
    // holds a frame back until the graphics card is done with it: deleted meanwhile, that frame came
    // up with no blur at all, a flicker while the panel grew. A window draws again only once its last
    // frame is up, so by then nothing needs the old one.
    QSet<QWindow *> m_waiting;
};
