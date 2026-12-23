#include "inputregion.h"

#include <KWindowEffects>
#include <LayerShellQt/Window>
#include <QGuiApplication>
#include <QScreen>
#include <QPainterPath>
#include <QQuickWindow>
#include <QRegion>

#include <cmath>

QRect InputRegion::maskRect(const QRectF &rect)
{
    const QRect r = rect.toAlignedRect();
    return r.isEmpty() ? QRect(r.topLeft(), QSize(1, 1)) : r;
}

void InputRegion::set(QWindow *window, const QRectF &rect, const QRectF &extra)
{
    if (window)
        window->setMask(QRegion(maskRect(rect)) + extra.toAlignedRect());
}

void InputRegion::setKeyboard(QWindow *window, bool on, bool exclusive)
{
    if (window)
        LayerShellQt::Window::get(window)->setKeyboardInteractivity(!on      ? LayerShellQt::Window::KeyboardInteractivityNone
                                                                     : exclusive ? LayerShellQt::Window::KeyboardInteractivityExclusive
                                                                                 : LayerShellQt::Window::KeyboardInteractivityOnDemand);
}

void InputRegion::prepare(QWindow *window, const QString &screenName)
{
    if (!window)
        return;
    auto *layer = LayerShellQt::Window::get(window);
    // KWin maps unknown scopes to a normal window, which Show Desktop hides.
    layer->setScope(QStringLiteral("dock"));
    layer->setLayer(LayerShellQt::Window::LayerTop);
    layer->setAnchors(LayerShellQt::Window::AnchorTop);
    // -1 ignores other docks' reserved space, so a top panel doesn't push the island below it.
    layer->setExclusiveZone(-1);
    layer->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityNone);
    layer->setMargins({0, 0, 0, 0});
    for (QScreen *screen : QGuiApplication::screens()) {
        if (screen->name() != screenName)
            continue;
        // Without a position there, Qt goes back to the screen at 0,0 when it creates the window.
        window->setScreen(screen);
        window->setPosition(screen->geometry().topLeft());
        layer->setScreen(screen);
    }
    // A later window can get the same address.
    connect(window, &QObject::destroyed, this, [this, window] {
        m_blur.remove(window);
        m_waiting.remove(window);
    });
}

void InputRegion::setReserved(QWindow *window, int pixels)
{
    // -1 also ignores the room other panels ask for (see prepare).
    if (window)
        LayerShellQt::Window::get(window)->setExclusiveZone(pixels > 0 ? pixels : -1);
}

void InputRegion::setLayer(QWindow *window, bool overlay)
{
    if (window)
        LayerShellQt::Window::get(window)->setLayer(overlay ? LayerShellQt::Window::LayerOverlay : LayerShellQt::Window::LayerTop);
}

QRegion InputRegion::roundedRegion(const QRectF &rect, qreal radius, qreal topRadius, qreal ear)
{
    if (rect.isEmpty())
        return {};
    const auto corner = [&rect](qreal r) { return qBound(0.0, r, qMin(rect.width(), rect.height()) / 2); };
    const qreal low = corner(radius), top = corner(topRadius);
    QPainterPath path;
    path.moveTo(rect.left() + top, rect.top());
    path.lineTo(rect.right() - top, rect.top());
    path.arcTo(rect.right() - 2 * top, rect.top(), 2 * top, 2 * top, 90, -90);
    path.lineTo(rect.right(), rect.bottom() - low);
    path.arcTo(rect.right() - 2 * low, rect.bottom() - 2 * low, 2 * low, 2 * low, 0, -90);
    path.lineTo(rect.left() + low, rect.bottom());
    path.arcTo(rect.left(), rect.bottom() - 2 * low, 2 * low, 2 * low, 270, -90);
    path.lineTo(rect.left(), rect.top() + top);
    path.arcTo(rect.left(), rect.top(), 2 * top, 2 * top, 180, -90);
    QRegion region(path.toFillPolygon().toPolygon());
    // The notch's curves out to the screen edge, row by row.
    for (int y = 0; y < ear && y < rect.height(); ++y) {
        const qreal up = ear - y - 0.5, out = ear - std::sqrt(qMax(0.0, ear * ear - up * up));
        // Curves away from the notch: widest at the very edge.
        region += QRect(QPoint(qRound(rect.left() - out), int(rect.top()) + y), QPoint(qRound(rect.right() + out) - 1, int(rect.top()) + y));
    }
    return region;
}

void InputRegion::setBlur(QWindow *window, const QRectF &rect, qreal radius, qreal topRadius, qreal ear, bool on)
{
    if (!window)
        return;
    QRegion region;
    if (on)
        region = roundedRegion(rect, radius, topRadius, ear);
    // KWin halves the blurred area up to four times and gives up, blurring nothing, when no pixel is
    // left of it: a pill coming out of the edge showed the text behind it sharp at first. A pixel
    // further down keeps the area large enough.
    constexpr int least = 16;
    const QRect box = region.boundingRect();
    if (!region.isEmpty() && (box.height() < least || box.width() < least))
        region += QRect(box.left() + qMax(box.width(), least) - 1, box.top() + qMax(box.height(), least) - 1, 1, 1);
    // An empty region stands for "no blur" here (KWin would take it as the whole window).
    const auto last = m_blur.constFind(window);
    if (last != m_blur.cend() ? *last == region : region.isEmpty())
        return;
    m_blur.insert(window, region);
    auto *quick = qobject_cast<QQuickWindow *>(window);
    // One that isn't up has no frame to wait for.
    if (!quick || !quick->isExposed()) {
        KWindowEffects::enableBlurBehind(window, !region.isEmpty(), region);
        return;
    }
    if (!m_waiting.contains(window)) {
        m_waiting.insert(window);
        connect(quick, &QQuickWindow::beforeSynchronizing, this, [this, window] {
            m_waiting.remove(window);
            const QRegion now = m_blur.value(window);
            KWindowEffects::enableBlurBehind(window, !now.isEmpty(), now);
        }, Qt::ConnectionType(Qt::DirectConnection | Qt::SingleShotConnection));
    }
    quick->update();
}
