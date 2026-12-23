#include "panelshortcut.h"

#include <KGlobalAccel>
#include <QAction>

PanelShortcut::PanelShortcut(QObject *parent)
    : QObject(parent)
    , m_peek(new QAction(this))
    , m_action(new QAction(this))
    , m_second(new QAction(this))
    , m_clipboard(new QAction(this))
{
    // New action names, so a Meta+N a user saved for the old "toggle-panel" doesn't keep opening the panel.
    m_peek->setObjectName(QStringLiteral("peek-island"));
    m_peek->setText(QStringLiteral("Show the island for a moment"));
    const QList<QKeySequence> peekKeys{QKeySequence(Qt::META | Qt::Key_N)};
    KGlobalAccel::self()->setDefaultShortcut(m_peek, peekKeys);
    // Autoloading keeps a key the user picked in System Settings instead of resetting it.
    KGlobalAccel::self()->setShortcut(m_peek, peekKeys, KGlobalAccel::Autoloading);
    connect(m_peek, &QAction::triggered, this, &PanelShortcut::peekActivated);

    m_action->setObjectName(QStringLiteral("open-panel"));
    m_action->setText(QStringLiteral("Open or close the panel"));
    const QList<QKeySequence> keys{QKeySequence(Qt::META | Qt::CTRL | Qt::Key_N)};
    KGlobalAccel::self()->setDefaultShortcut(m_action, keys);
    KGlobalAccel::self()->setShortcut(m_action, keys, KGlobalAccel::Autoloading);
    connect(m_action, &QAction::triggered, this, &PanelShortcut::activated);

    // An action of its own: a second key on the one above wouldn't reach those who have its first saved.
    m_second->setObjectName(QStringLiteral("open-panel-2"));
    m_second->setText(QStringLiteral("Open or close the panel (second shortcut)"));
    const QList<QKeySequence> secondKeys{QKeySequence(Qt::META | Qt::SHIFT | Qt::Key_N)};
    KGlobalAccel::self()->setDefaultShortcut(m_second, secondKeys);
    KGlobalAccel::self()->setShortcut(m_second, secondKeys, KGlobalAccel::Autoloading);
    connect(m_second, &QAction::triggered, this, &PanelShortcut::activated);

    m_clipboard->setObjectName(QStringLiteral("show-clipboard"));
    m_clipboard->setText(QStringLiteral("Open clipboard history"));
    const QList<QKeySequence> clipKeys{QKeySequence(Qt::META | Qt::CTRL | Qt::Key_V)};
    KGlobalAccel::self()->setDefaultShortcut(m_clipboard, clipKeys);
    KGlobalAccel::self()->setShortcut(m_clipboard, clipKeys, KGlobalAccel::Autoloading);
    connect(m_clipboard, &QAction::triggered, this, &PanelShortcut::clipboardActivated);
}
