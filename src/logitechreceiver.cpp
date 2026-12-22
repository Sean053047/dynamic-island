#include "logitechreceiver.h"

#include <QDir>
#include <QFile>
#include <QSocketNotifier>

#include <cerrno>
#include <fcntl.h>
#include <unistd.h>

// HID++: 7 byte (0x10) or 20 byte (0x11) messages: report, slot (0xff the receiver), then
// a register command (the receiver) or feature number and function | software id (devices).
namespace
{
constexpr char kReceiver = char(0xff);
// Marks answers to this program; reports the devices send by themselves have 0.
constexpr quint8 kUs = 0x0a;
constexpr quint16 kUnifiedBattery = 0x1004;
constexpr quint16 kOldBattery = 0x1000;
constexpr quint16 kDpi = 0x2201;
constexpr quint16 kButtons = 0x1b04;
// Their own marks, to tell the answers apart.
constexpr quint8 kUsDpi = 0x0c;
constexpr quint8 kUsButtons = 0x0d;
constexpr quint8 kCanRemap = 0x10;

QByteArray shortMessage(quint8 slot, quint8 a, quint8 b, quint8 p0 = 0, quint8 p1 = 0, quint8 p2 = 0)
{
    const char m[7] = {0x10, char(slot), char(a), char(b), char(p0), char(p1), char(p2)};
    return QByteArray(m, sizeof m);
}

QByteArray longMessage(quint8 slot, quint8 index, quint8 how, const QByteArray &data)
{
    return (QByteArray(1, 0x11) + char(slot) + char(index) + char(how) + data).leftJustified(20, 0);
}

QByteArray two(int n)
{
    return QByteArray(1, char(n >> 8)) + char(n & 0xff);
}

QString kindName(int kind)
{
    switch (kind) {
    case 1:
    case 3: return QStringLiteral("keyboard");
    case 2: return QStringLiteral("mouse");
    case 8: return QStringLiteral("trackball");
    case 9: return QStringLiteral("touchpad");
    default: return QStringLiteral("device");
    }
}
}

LogitechReceiver::LogitechReceiver(QObject *parent)
    : QObject(parent)
{
    m_rescan.setSingleShot(true);
    m_rescan.setInterval(1000);
    connect(&m_rescan, &QTimer::timeout, this, &LogitechReceiver::scan);
    connect(&m_dev, &QFileSystemWatcher::directoryChanged, this, [this] {
        if (m_fd < 0 && !m_rescan.isActive())
            m_rescan.start();
    });
}

LogitechReceiver::~LogitechReceiver()
{
    detach();
}

void LogitechReceiver::setEnabled(bool on)
{
    if (on == m_enabled)
        return;
    m_enabled = on;
    if (on) {
        m_dev.addPath(QStringLiteral("/dev"));
        scan();
    } else {
        m_dev.removePath(QStringLiteral("/dev"));
        m_rescan.stop();
        detach();
        setBlocked(false);
    }
    Q_EMIT enabledChanged();
}

void LogitechReceiver::setBlocked(bool on)
{
    if (on == m_blocked)
        return;
    m_blocked = on;
    Q_EMIT blockedChanged();
}

bool LogitechReceiver::isReceiver(const QByteArray &uevent, const QByteArray &descriptor)
{
    // Its other parts are the keyboard and mouse themselves; the vendor page (0xff00) is the one to ask.
    return uevent.contains("HID_ID=0003:0000046D:0000C548") && descriptor.startsWith(QByteArray::fromHex("0600ff"));
}

void LogitechReceiver::scan()
{
    if (!m_enabled || m_fd >= 0)
        return;
    const auto read = [](const QString &path) {
        QFile f(path);
        return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
    };
    const QString root = QStringLiteral("/sys/class/hidraw/");
    bool refused = false;
    for (const QString &name : QDir(root).entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        const QString dir = root + name + QStringLiteral("/device/");
        if (!isReceiver(read(dir + QStringLiteral("uevent")), read(dir + QStringLiteral("report_descriptor"))))
            continue;
        const int fd = ::open(QFile::encodeName(QStringLiteral("/dev/") + name).constData(), O_RDWR | O_NONBLOCK | O_CLOEXEC);
        if (fd >= 0) {
            attach(fd);
            break;
        }
        refused = refused || errno == EACCES;
    }
    setBlocked(m_fd < 0 && refused);
}

void LogitechReceiver::attach(int fd)
{
    detach();
    m_fd = fd;
    m_reader = new QSocketNotifier(fd, QSocketNotifier::Read, this);
    connect(m_reader, &QSocketNotifier::activated, this, &LogitechReceiver::readAll);
    // Tell when a device switches on or off, then say which are on now.
    send(shortMessage(0xff, 0x80, 0x00, 0x00, 0x01, 0x00));
    send(shortMessage(0xff, 0x80, 0x02, 0x02));
}

void LogitechReceiver::detach()
{
    if (m_reader) {
        m_reader->setEnabled(false);
        m_reader->deleteLater();
        m_reader = nullptr;
    }
    if (m_fd >= 0)
        ::close(m_fd);
    m_fd = -1;
    m_slots.clear();
    publish();
}

void LogitechReceiver::refresh()
{
    if (m_fd < 0) {
        scan();
        return;
    }
    for (auto it = m_slots.cbegin(); it != m_slots.cend(); ++it)
        if (it->online)
            ask(it.key());
    for (const quint8 slot : m_slots.keys()) {
        const Device &d = m_slots[slot];
        // Its own button may have changed the speed.
        if (d.online && d.detailsAsked)
            askDetails(slot);
    }
}

void LogitechReceiver::send(const QByteArray &m)
{
    if (m_fd >= 0)
        (void)!::write(m_fd, m.constData(), size_t(m.size()));
}

void LogitechReceiver::readAll()
{
    char buffer[64];
    while (m_fd >= 0) {
        const ssize_t n = ::read(m_fd, buffer, sizeof buffer);
        if (n < 0 && (errno == EAGAIN || errno == EINTR))
            return;
        if (n <= 0) {
            // Unplugged.
            detach();
            m_rescan.start();
            return;
        }
        take(QByteArray(buffer, n));
    }
}

void LogitechReceiver::take(const QByteArray &m)
{
    if (m.size() < 7 || (m[0] != 0x10 && m[0] != 0x11))
        return;
    const auto at = [&m](qsizetype i) { return quint8(m.at(i)); };
    const quint8 slot = at(1), what = at(2), how = at(3);

    // The answer with a device's name: slot, 1, length, name.
    if (m[1] == kReceiver) {
        if (what == 0x83 && how == 0xb5 && (at(4) & 0xf0) == 0x60) {
            const auto it = m_slots.find(at(4) & 0x0f);
            if (it != m_slots.end()) {
                it->name = QString::fromUtf8(m.mid(7, qMin<int>(at(6), 13))).remove(QChar(0)).trimmed();
                publish();
            }
        }
        return;
    }
    if (slot < 1 || slot > 6)
        return;

    // On or off: protocol, flags | kind, model.
    if (what == 0x41) {
        Device &d = m_slots[slot];
        const quint16 model = quint16(at(5) | at(6) << 8);
        if (d.model != model)
            d = Device();
        d.model = model;
        d.kind = at(4) & 0x0f;
        const bool on = !(at(4) & 0x40);
        if (on && !d.online) {
            d.restoreDpi = d.restoreButtons = true;
            d.detailsAsked = false;
        }
        d.online = on;
        if (d.online) {
            if (d.name.isEmpty())
                send(shortMessage(0xff, 0x83, 0xb5, quint8(0x60 + slot), 0x01));
            ask(slot);
        }
        publish();
        return;
    }
    // Unpaired.
    if (what == 0x40) {
        m_slots.remove(slot);
        publish();
        return;
    }
    // An error: asleep, or it has no such thing. The next report or refresh tries again.
    if (what == 0x8f || what == 0xff)
        return;

    const auto it = m_slots.find(slot);
    if (it == m_slots.end())
        return;
    if ((how & 0x0f) == kUsDpi) {
        takeDpi(slot, m);
        return;
    }
    if ((how & 0x0f) == kUsButtons) {
        takeButtons(slot, m);
        return;
    }
    // Where the feature asked for is on this device; 0 when it has none.
    if (what == 0x00 && how == kUs) {
        if (it->index != 0)
            return;
        if (at(4) != 0) {
            it->index = at(4);
            ask(slot);
        } else if (it->feature == kUnifiedBattery) {
            findFeature(slot, kOldBattery);
        }
        return;
    }
    const quint8 reading = it->feature == kUnifiedBattery ? 0x10 : 0x00;
    // The level asked for, or a report of a change.
    if (it->index != 0 && what == it->index && (how == (reading | kUs) || how == 0x00))
        readBattery(slot, m.mid(4));
}

void LogitechReceiver::ask(quint8 slot)
{
    const Device &d = m_slots[slot];
    if (d.index == 0)
        findFeature(slot, kUnifiedBattery);
    else
        send(shortMessage(slot, d.index, (d.feature == kUnifiedBattery ? 0x10 : 0x00) | kUs));
}

void LogitechReceiver::findFeature(quint8 slot, quint16 feature)
{
    m_slots[slot].feature = feature;
    send(shortMessage(slot, 0x00, kUs, quint8(feature >> 8), quint8(feature & 0xff)));
}

// Unified: percent, a level (8 full, 4 good, 2 low, 1 critical), status. Older: percent, next, status.
void LogitechReceiver::readBattery(quint8 slot, const QByteArray &data)
{
    Device &d = m_slots[slot];
    const int percent = quint8(data[0]), level = quint8(data[1]), status = quint8(data[2]);
    if (percent > 0 && percent <= 100)
        d.battery = percent;
    else if (d.feature == kUnifiedBattery)
        // Some only know the level.
        d.battery = level & 8 ? 90 : level & 4 ? 50 : level & 2 ? 20 : level & 1 ? 5 : d.battery;
    d.charging = status >= 1 && status <= 4;
    publish();
    // It's awake and answers: now the rest.
    if (!d.detailsAsked) {
        d.detailsAsked = true;
        askDetails(slot);
    }
}

void LogitechReceiver::askDetails(quint8 slot)
{
    const Device &d = m_slots[slot];
    if (d.dpiIndex == 0)
        send(shortMessage(slot, 0x00, kUsDpi, kDpi >> 8, kDpi & 0xff));
    else
        send(shortMessage(slot, d.dpiIndex, (d.dpis.isEmpty() ? 0x10 : 0x20) | kUsDpi));
    if (d.buttonsIndex == 0)
        send(shortMessage(slot, 0x00, kUsButtons, kButtons >> 8, kButtons & 0xff));
    else if (!d.buttonsRead)
        send(shortMessage(slot, d.buttonsIndex, kUsButtons));
    else if (d.restoreButtons)
        send(shortMessage(slot, d.buttonsIndex, 0x20 | kUsButtons, d.buttons.at(0).id >> 8, d.buttons.at(0).id & 0xff));
}

// Pointer speed: 0x1 the ones it can do, 0x2 the one now, 0x3 change it. All for its first sensor.
void LogitechReceiver::takeDpi(quint8 slot, const QByteArray &m)
{
    if (m.size() < 20)
        return;
    Device &d = m_slots[slot];
    const auto word = [&m](qsizetype i) { return quint8(m.at(i)) << 8 | quint8(m.at(i + 1)); };
    if (m[2] == 0) {
        d.dpiIndex = quint8(m[4]);
        if (d.dpiIndex != 0)
            send(shortMessage(slot, d.dpiIndex, 0x10 | kUsDpi));
        return;
    }
    if (quint8(m[2]) != d.dpiIndex)
        return;
    switch (quint8(m[3]) >> 4) {
    case 1: {
        // Speeds one by one, or first, 0xe000 + step, last; 0 ends it.
        QVariantList all;
        int step = 0;
        for (qsizetype i = 5; i + 1 < m.size() && all.size() < 1000; i += 2) {
            const int n = word(i);
            if (n == 0)
                break;
            if (n >= 0xe000) {
                step = n - 0xe000;
                continue;
            }
            if (step > 0 && !all.isEmpty())
                for (int v = all.last().toInt() + step; v < n; v += step)
                    all.append(v);
            step = 0;
            all.append(n);
        }
        d.dpis = all;
        send(shortMessage(slot, d.dpiIndex, 0x20 | kUsDpi));
        break;
    }
    case 2: {
        d.dpi = word(5);
        const int saved = m_saved.value(modelName(d)).toMap().value(QStringLiteral("dpi")).toInt();
        if (d.restoreDpi && saved != d.dpi && d.dpis.contains(saved))
            sendDpi(slot, saved);
        d.restoreDpi = false;
        publish();
        break;
    }
    case 3:
        send(shortMessage(slot, d.dpiIndex, 0x20 | kUsDpi));
        break;
    }
}

// Buttons: 0x0 how many, 0x1 what each is, 0x2 what it does now, 0x3 change that. One question at a
// time: a burst of them is refused.
void LogitechReceiver::takeButtons(quint8 slot, const QByteArray &m)
{
    if (m.size() < 20)
        return;
    Device &d = m_slots[slot];
    const auto at = [&m](qsizetype i) { return quint8(m.at(i)); };
    const auto askNow = [&](const Button &b) { send(shortMessage(slot, d.buttonsIndex, 0x20 | kUsButtons, b.id >> 8, b.id & 0xff)); };
    if (at(2) == 0) {
        d.buttonsIndex = at(4);
        if (d.buttonsIndex != 0)
            send(shortMessage(slot, d.buttonsIndex, kUsButtons));
        return;
    }
    if (at(2) != d.buttonsIndex)
        return;
    const quint16 id = quint16(at(4) << 8 | at(5));
    switch (at(3) >> 4) {
    case 0:
        d.buttons.clear();
        d.buttonCount = at(4);
        if (d.buttonCount > 0)
            send(shortMessage(slot, d.buttonsIndex, 0x10 | kUsButtons, 0));
        break;
    case 1: {
        if (d.buttonsRead || d.buttons.size() >= d.buttonCount)
            break;
        Button b;
        b.id = b.to = id;
        b.flags = at(8);
        b.group = at(10);
        b.groups = at(11);
        d.buttons.append(b);
        if (d.buttons.size() < d.buttonCount) {
            send(shortMessage(slot, d.buttonsIndex, 0x10 | kUsButtons, quint8(d.buttons.size())));
        } else {
            d.buttonsRead = true;
            askNow(d.buttons.at(0));
        }
        break;
    }
    case 2: {
        for (int i = 0; i < d.buttons.size(); ++i) {
            Button &b = d.buttons[i];
            if (b.id != id)
                continue;
            const quint16 to = quint16(at(7) << 8 | at(8));
            b.to = to != 0 ? to : id;
            const int saved = m_saved.value(modelName(d)).toMap().value(QStringLiteral("button:%1").arg(id)).toInt();
            if (d.restoreButtons && saved != b.to && choices(d, b).contains(saved)) {
                b.to = quint16(saved);
                sendButton(slot, id, b.to);
            }
            if (i + 1 < d.buttons.size()) {
                askNow(d.buttons.at(i + 1));
            } else {
                d.restoreButtons = false;
                publish();
            }
            break;
        }
        break;
    }
    }
}

void LogitechReceiver::sendDpi(quint8 slot, int dpi)
{
    send(longMessage(slot, m_slots[slot].dpiIndex, 0x30 | kUsDpi, QByteArray(1, 0) + two(dpi)));
}

void LogitechReceiver::sendButton(quint8 slot, quint16 id, quint16 to)
{
    // The 0 leaves its other options as they are.
    send(longMessage(slot, m_slots[slot].buttonsIndex, 0x30 | kUsButtons, two(id) + char(0) + two(to)));
}

void LogitechReceiver::set(const QString &id, const QString &key, int value)
{
    for (auto it = m_slots.begin(); it != m_slots.end(); ++it) {
        if (!it->online || id != QStringLiteral("bolt:%1:%2").arg(modelName(*it)).arg(it.key()))
            continue;
        if (key == QLatin1String("dpi") && it->dpiIndex != 0 && it->dpis.contains(value)) {
            sendDpi(it.key(), value);
            it->dpi = value;
        }
        for (Button &b : it->buttons) {
            if (key == QStringLiteral("button:%1").arg(b.id) && choices(*it, b).contains(value)) {
                b.to = quint16(value);
                sendButton(it.key(), b.id, b.to);
            }
        }
        publish();
        return;
    }
}

QString LogitechReceiver::modelName(const Device &d)
{
    return QStringLiteral("%1").arg(d.model, 4, 16, QLatin1Char('0'));
}

// The buttons whose work this one can do: those in the groups it accepts, and its own.
QVariantList LogitechReceiver::choices(const Device &d, const Button &b)
{
    QVariantList all;
    if (!(b.flags & kCanRemap) || b.groups == 0)
        return all;
    for (const Button &o : d.buttons)
        if (o.id == b.id || (o.group > 0 && o.group <= 8 && b.groups & (1 << (o.group - 1))))
            all.append(int(o.id));
    return all;
}

void LogitechReceiver::publish()
{
    QVariantList list;
    for (auto it = m_slots.cbegin(); it != m_slots.cend(); ++it) {
        if (!it->online)
            continue;
        const QString kind = kindName(it->kind);
        QVariantList buttons;
        if (it->buttonsRead) {
            for (const Button &b : it->buttons) {
                const QVariantList can = choices(*it, b);
                if (can.size() > 1)
                    buttons.append(QVariantMap{{QStringLiteral("id"), int(b.id)}, {QStringLiteral("to"), int(b.to)}, {QStringLiteral("choices"), can}});
            }
        }
        list.append(QVariantMap{{QStringLiteral("id"), QStringLiteral("bolt:%1:%2").arg(it->model, 4, 16, QLatin1Char('0')).arg(it.key())},
                                {QStringLiteral("name"), it->name.isEmpty() ? QStringLiteral("Logitech ") + kind : it->name},
                                {QStringLiteral("kind"), kind},
                                {QStringLiteral("battery"), it->battery},
                                {QStringLiteral("charging"), it->charging},
                                {QStringLiteral("model"), modelName(*it)},
                                {QStringLiteral("dpi"), it->dpi},
                                {QStringLiteral("dpis"), it->dpis},
                                {QStringLiteral("buttons"), buttons}});
    }
    if (list == m_devices)
        return;
    m_devices = list;
    Q_EMIT devicesChanged();
}
