#pragma once

#include <QObject>
#include <qqmlintegration.h>

class QAction;

// The global shortcuts, registered with Plasma so they can be changed in System Settings →
// Shortcuts: show the island for a moment (Meta+N), open or close the panel (Meta+Ctrl+N or Meta+Shift+N), and
// open clipboard history (Meta+Ctrl+V; Meta+V is Plasma's own clipboard popup unless the user
// moves it).
class PanelShortcut : public QObject
{
    Q_OBJECT
    QML_ELEMENT

public:
    explicit PanelShortcut(QObject *parent = nullptr);

Q_SIGNALS:
    void peekActivated();
    void activated();
    void clipboardActivated();

private:
    QAction *m_peek;
    QAction *m_action;
    QAction *m_second;
    QAction *m_clipboard;
};
