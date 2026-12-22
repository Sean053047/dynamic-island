#include "podslink.h"

#include <QLoggingCategory>
#include <QSocketNotifier>
#include <QTime>
#include <QtEndian>

#include <cerrno>
#include <sys/socket.h>
#include <unistd.h>

// Off unless asked for: QT_LOGGING_RULES="island.pods.debug=true". Only what says where they are and
// their batteries; the other reports carry serial numbers.
Q_LOGGING_CATEGORY(lcPods, "island.pods", QtWarningMsg)

namespace
{
// From the kernel's Bluetooth headers, which would otherwise need the BlueZ development package.
constexpr int kBluetooth = 31; // AF_BLUETOOTH
constexpr int kL2cap = 0; // BTPROTO_L2CAP
struct L2capAddress {
    sa_family_t family;
    quint16 psm; // little endian
    quint8 address[6]; // last byte first
    quint16 cid;
    quint8 addressType;
};
constexpr quint16 kApplePsm = 0x1001;

const QByteArray kHello = QByteArray::fromHex("00000400010002000000000000000000");
// All of the reports they send by themselves.
const QByteArray kAskReports = QByteArray::fromHex("040004000f00ffffffff");
const QByteArray kBattery = QByteArray::fromHex("040004000400");
const QByteArray kSetting = QByteArray::fromHex("040004000900");
// Says this side knows the newer listening modes; without it some are refused.
const QByteArray kFeatures = QByteArray::fromHex("040004004d00d700000000000000");
const QByteArray kEars = QByteArray::fromHex("040004000600");

struct Setting {
    const char *key;
    quint8 id;
    int least, most;
};
// Switches are 1 on, 2 off.
constexpr Setting kSettings[] = {
    {"noise", 0x0d, 1, 4}, // off, cancelling, transparency, adaptive
    {"adaptive", 0x2e, 0, 100},
    {"talk", 0x28, 1, 2},
    {"autoVolume", 0x26, 1, 2},
    {"oneBud", 0x1b, 1, 2},
    {"sleep", 0x35, 1, 2},
    {"tone", 0x1f, 0, 100},
    {"pressSpeed", 0x17, 0, 2},
    {"holdTime", 0x18, 0, 2},
};

QString place(int byte)
{
    switch (byte) {
    case 0: return QStringLiteral("ear");
    case 1: return QStringLiteral("out");
    case 2: return QStringLiteral("case");
    default: return {};
    }
}

QVariantMap partMap(const PodsLink::Part &p)
{
    return {{QStringLiteral("level"), p.level}, {QStringLiteral("charging"), p.charging}, {QStringLiteral("live"), p.live}};
}
}

bool PodsLink::take(const QByteArray &packet, State &state)
{
    const auto at = [&packet](qsizetype i) { return int(quint8(packet.at(i))); };
    if (packet.startsWith(kBattery)) {
        if (packet.size() < 7)
            return false;
        const int count = at(6);
        // Each: which part, 1, level, status, 1.
        if (count == 0 || packet.size() < 7 + 5 * count)
            return false;
        State next = state;
        bool sideSeen = false;
        for (int i = 0; i < count; ++i) {
            const qsizetype o = 7 + 5 * i;
            const int which = at(o), level = at(o + 2), status = at(o + 3);
            Part *part = which == 0x04 ? &next.left : which == 0x02 ? &next.right : which == 0x08 ? &next.box : which == 0x01 ? &next.single : nullptr;
            if (!part)
                continue;
            if ((which == 0x04 || which == 0x02) && !sideSeen) {
                sideSeen = true;
                next.leftFirst = which == 0x04;
            }
            // 4: not connected. Its last level stays, as an old one.
            const bool live = status != 4 && level <= 100;
            // Only the case charges them: one that goes quiet while charging had the lid shut on it.
            if (which == 0x04)
                next.leftShut = !live && (state.leftShut || part->charging || state.leftAt == QLatin1String("case"));
            else if (which == 0x02)
                next.rightShut = !live && (state.rightShut || part->charging || state.rightAt == QLatin1String("case"));
            part->live = live;
            part->charging = part->live && status == 1;
            if (part->live)
                part->level = level;
        }
        next.known = true;
        state = next;
    } else if (packet.startsWith(kEars)) {
        if (packet.size() < 8)
            return false;
        // First is the one that leads. When it's taken out the other one takes over, and both places
        // come swapped, a moment before the battery report says so.
        if (at(6) != at(7) && at(6) == state.secondEar && at(7) == state.firstEar)
            state.leftFirst = !state.leftFirst;
        state.firstEar = at(6);
        state.secondEar = at(7);
    } else {
        return false;
    }

    const QString inCase = QStringLiteral("case");
    const QString leftWas = state.leftAt, rightWas = state.rightAt;
    // The ear report says first and second, not left and right.
    const QString first = place(state.firstEar), second = place(state.secondEar);
    state.leftAt = state.leftFirst ? first : second;
    state.rightAt = state.leftFirst ? second : first;
    // With the lid shut the one in the case can't be reached any more: it's still in there.
    if (state.leftAt.isEmpty() && (state.leftShut || leftWas == inCase))
        state.leftAt = inCase;
    if (state.rightAt.isEmpty() && (state.rightShut || rightWas == inCase))
        state.rightAt = inCase;
    // Only the case charges them: when just one is in there, it's the one charging.
    if ((state.leftAt == inCase) != (state.rightAt == inCase) && state.left.charging != state.right.charging
        && state.left.charging != (state.leftAt == inCase))
        std::swap(state.leftAt, state.rightAt);
    return true;
}

bool PodsLink::takeSetting(const QByteArray &packet, QMap<QString, QByteArray> &settings)
{
    if (!packet.startsWith(kSetting) || packet.size() < 11)
        return false;
    for (const Setting &s : kSettings) {
        if (s.id != quint8(packet.at(6)))
            continue;
        settings.insert(QString::fromLatin1(s.key), QByteArray(packet.constData() + 7, 4));
        return true;
    }
    return false;
}

QByteArray PodsLink::settingPacket(const QString &key, int value, const QMap<QString, QByteArray> &settings)
{
    const auto now = settings.constFind(key);
    if (now == settings.cend())
        return {};
    for (const Setting &s : kSettings) {
        if (key != QLatin1String(s.key))
            continue;
        if (value < s.least || value > s.most)
            return {};
        QByteArray bytes = *now;
        bytes[0] = char(value);
        return kSetting + char(s.id) + bytes;
    }
    return {};
}

QVariantMap PodsLink::settings() const
{
    QVariantMap map;
    for (auto it = m_settings.cbegin(); it != m_settings.cend(); ++it)
        map.insert(it.key(), int(quint8(it->at(0))));
    return map;
}

void PodsLink::set(const QString &key, int value)
{
    const QByteArray packet = settingPacket(key, value, m_settings);
    if (packet.isEmpty() || m_fd < 0)
        return;
    if (!m_featuresAsked) {
        m_featuresAsked = true;
        send(kFeatures);
    }
    send(packet);
    // Shown right away; what they report back has the last word.
    takeSetting(packet, m_settings);
    Q_EMIT settingsChanged();
}

QVariantMap PodsLink::toMap(const State &s)
{
    if (!s.known)
        return {};
    return {{QStringLiteral("left"), partMap(s.left)},
            {QStringLiteral("right"), partMap(s.right)},
            {QStringLiteral("box"), partMap(s.box)},
            {QStringLiteral("single"), partMap(s.single)},
            {QStringLiteral("leftAt"), s.leftAt},
            {QStringLiteral("rightAt"), s.rightAt}};
}

PodsLink::PodsLink(QObject *parent)
    : QObject(parent)
{
    m_retry.setSingleShot(true);
    connect(&m_retry, &QTimer::timeout, this, &PodsLink::open);
}

PodsLink::~PodsLink()
{
    close();
}

void PodsLink::setAddress(const QString &address)
{
    if (address == m_address)
        return;
    m_address = address;
    close();
    m_retry.stop();
    m_failures = 0;
    if (!(m_state == State())) {
        m_state = State();
        Q_EMIT stateChanged();
    }
    if (!m_settings.isEmpty()) {
        m_settings.clear();
        Q_EMIT settingsChanged();
    }
    Q_EMIT addressChanged();
    // A moment for the sound connection to settle first.
    if (!m_address.isEmpty())
        m_retry.start(1500);
}

void PodsLink::open()
{
    close();
    L2capAddress to = {};
    const QStringList bytes = m_address.split(QLatin1Char(':'));
    if (bytes.size() != 6)
        return;
    for (int i = 0; i < 6; ++i)
        to.address[5 - i] = quint8(bytes[i].toUInt(nullptr, 16));
    to.family = kBluetooth;
    to.psm = qToLittleEndian(kApplePsm);
    m_fd = ::socket(kBluetooth, SOCK_SEQPACKET | SOCK_NONBLOCK | SOCK_CLOEXEC, kL2cap);
    if (m_fd < 0) {
        fail();
        return;
    }
    if (::connect(m_fd, reinterpret_cast<sockaddr *>(&to), sizeof to) == 0) {
        connected();
        return;
    }
    if (errno != EINPROGRESS) {
        fail();
        return;
    }
    m_writer = new QSocketNotifier(m_fd, QSocketNotifier::Write, this);
    connect(m_writer, &QSocketNotifier::activated, this, [this] {
        int error = 0;
        socklen_t size = sizeof error;
        if (::getsockopt(m_fd, SOL_SOCKET, SO_ERROR, &error, &size) != 0 || error != 0) {
            fail();
            return;
        }
        m_writer->setEnabled(false);
        m_writer->deleteLater();
        m_writer = nullptr;
        connected();
    });
}

void PodsLink::connected()
{
    m_asked = false;
    m_featuresAsked = false;
    m_reader = new QSocketNotifier(m_fd, QSocketNotifier::Read, this);
    connect(m_reader, &QSocketNotifier::activated, this, &PodsLink::readAll);
    send(kHello);
}

void PodsLink::readAll()
{
    char buffer[2048];
    while (m_fd >= 0) {
        const ssize_t n = ::read(m_fd, buffer, sizeof buffer);
        if (n < 0 && (errno == EAGAIN || errno == EINTR))
            return;
        if (n <= 0) {
            fail();
            return;
        }
        // Their first answer: they're listening now.
        if (!m_asked) {
            m_asked = true;
            send(kAskReports);
        }
        QMap<QString, QByteArray> settings = m_settings;
        if (takeSetting(QByteArray::fromRawData(buffer, n), settings) && settings != m_settings) {
            m_settings = settings;
            Q_EMIT settingsChanged();
        }
        if (lcPods().isDebugEnabled() && n > 6 && n < 32 && buffer[5] == 0 && (buffer[4] == 4 || buffer[4] == 6 || buffer[4] == 8 || buffer[4] == 9))
            qCDebug(lcPods).noquote() << QTime::currentTime().toString(QStringLiteral("HH:mm:ss.zzz")) << QByteArray(buffer + 4, n - 4).toHex(' ');
        State next = m_state;
        if (take(QByteArray::fromRawData(buffer, n), next)) {
            m_failures = 0;
            if (!(next == m_state)) {
                m_state = next;
                Q_EMIT stateChanged();
            }
        }
    }
}

void PodsLink::send(const QByteArray &packet)
{
    if (m_fd >= 0)
        (void)!::write(m_fd, packet.constData(), size_t(packet.size()));
}

void PodsLink::close()
{
    for (QSocketNotifier **n : {&m_reader, &m_writer}) {
        if (!*n)
            continue;
        (*n)->setEnabled(false);
        (*n)->deleteLater();
        *n = nullptr;
    }
    if (m_fd >= 0)
        ::close(m_fd);
    m_fd = -1;
}

// Tries again later and later, up to 5 minutes, while they stay connected.
void PodsLink::fail()
{
    close();
    if (!m_address.isEmpty())
        m_retry.start(qMin(300000, 5000 << qMin(m_failures++, 6)));
}
