// app.cpp
#include "app.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QSettings>
#include <algorithm>

HulaApp::HulaApp(QObject *parent) : QObject(parent)
{
    // pwedeng ituro sa pekeng server kapag nagte-test
    m_restBase = qEnvironmentVariable("HULALISYS_REST", "https://api.bybit.com");
    m_wsUrl = qEnvironmentVariable("HULALISYS_WS", "wss://stream.bybit.com/v5/public/spot");

    m_pingTimer.setInterval(20000);              // gusto ng Bybit may ping bawat 20s
    connect(&m_pingTimer, &QTimer::timeout, this, [this] {
        if (m_ws && m_ws->state() == QAbstractSocket::ConnectedState) m_ws->sendTextMessage(R"({"op":"ping"})");
    });

    m_reconnectTimer.setInterval(3000);
    m_reconnectTimer.setSingleShot(true);
    connect(&m_reconnectTimer, &QTimer::timeout, this, &HulaApp::connectSocket);

    // isang timer lang para sa lahat ng coin, hindi tig-iisa
    m_priceTimer.setInterval(1000);
    connect(&m_priceTimer, &QTimer::timeout, this, [this] {
        for (CoinEngine *e : std::as_const(m_engines)) e->flushPrice();
    });
    m_priceTimer.start();

    m_recomputeTimer.setInterval(30000);         // session checks lang, walang network
    connect(&m_recomputeTimer, &QTimer::timeout, this, [this] {
        for (CoinEngine *e : std::as_const(m_engines)) e->recompute();
    });
    m_recomputeTimer.start();

    m_refreshTimer.setInterval(5 * 60000);       // candles bawat 5 minuto
    connect(&m_refreshTimer, &QTimer::timeout, this, &HulaApp::refreshAll);
    m_refreshTimer.start();

    QStringList saved = QSettings().value("coins").toStringList();
    if (saved.isEmpty()) saved = {"BTCUSDT"};
    setSymbols(saved);
    connectSocket();
}

QList<QObject *> HulaApp::coins() const
{
    QList<QObject *> out;
    for (const QString &s : m_symbols) out.append(m_engines.value(s));
    return out;
}

void HulaApp::setSymbols(const QStringList &list)
{
    QStringList next;
    for (const QString &raw : list) {
        const QString s = raw.trimmed().toUpper();
        if (!s.isEmpty() && !next.contains(s)) next.append(s);
        if (next.size() == MaxCoins) break;
    }
    if (next == m_symbols) return;

    QStringList added, removed;
    for (const QString &s : next)
        if (!m_engines.contains(s)) added.append(s);
    for (const QString &s : std::as_const(m_symbols))
        if (!next.contains(s)) removed.append(s);

    for (const QString &s : removed) m_engines.take(s)->deleteLater();
    for (const QString &s : added) m_engines.insert(s, new CoinEngine(s, &m_net, m_restBase, this));
    m_symbols = next;
    save();
    emit coinsChanged();

    if (m_live) {
        sendTopics("unsubscribe", removed);
        sendTopics("subscribe", added);
    }
    // huwag sabay-sabay, may pagitan para hindi bumugso ang request
    for (int i = 0; i < added.size(); ++i)
        QTimer::singleShot(i * 400, m_engines.value(added[i]), &CoinEngine::refresh);
}

void HulaApp::refreshAll()
{
    for (int i = 0; i < m_symbols.size(); ++i)
        QTimer::singleShot(i * 400, m_engines.value(m_symbols[i]), &CoinEngine::refresh);
}

void HulaApp::save() const
{
    QSettings().setValue("coins", m_symbols);
}

// ---------- WebSocket ----------

void HulaApp::connectSocket()
{
    // laging bagong socket, mas safe kapag biglang naputol ang koneksyon
    if (m_ws) {
        m_ws->disconnect(this);
        m_ws->abort();
        m_ws->deleteLater();
    }
    m_ws = new QWebSocket(QString(), QWebSocketProtocol::VersionLatest, this);

    connect(m_ws, &QWebSocket::connected, this, [this] {
        sendTopics("subscribe", m_symbols);
        m_pingTimer.start();
        setLive(true);
    });
    connect(m_ws, &QWebSocket::disconnected, this, [this] {
        m_pingTimer.stop();
        setLive(false);
        if (!m_reconnectTimer.isActive()) m_reconnectTimer.start();
    });
    connect(m_ws, &QWebSocket::textMessageReceived, this, &HulaApp::onSocketMessage);
    m_ws->open(QUrl(m_wsUrl));
}

void HulaApp::sendTopics(const QString &op, const QStringList &symbols)
{
    if (!m_ws || m_ws->state() != QAbstractSocket::ConnectedState || symbols.isEmpty()) return;
    QStringList topics;
    for (const QString &s : symbols) topics << "tickers." + s << "publicTrade." + s;
    // hanggang 10 topic lang bawat request sa spot, kaya hinahati
    for (int i = 0; i < topics.size(); i += 10) {
        QJsonArray args;
        for (const QString &t : topics.mid(i, 10)) args.append(t);
        const QJsonObject msg{{"op", op}, {"args", args}};
        m_ws->sendTextMessage(QString::fromUtf8(QJsonDocument(msg).toJson(QJsonDocument::Compact)));
    }
}

void HulaApp::onSocketMessage(const QString &msg)
{
    const QJsonObject o = QJsonDocument::fromJson(msg.toUtf8()).object();
    const QString topic = o.value("topic").toString();
    const int dot = topic.indexOf('.');
    if (dot < 0) return;
    CoinEngine *e = m_engines.value(topic.mid(dot + 1));
    if (!e) return;                              // tinanggal na yung coin

    if (topic.startsWith("tickers.")) {
        e->onTicker(o.value("data").toObject().value("lastPrice").toString().toDouble());
    } else if (topic.startsWith("publicTrade.")) {
        // S = "Buy" kung taker ang bumili, "Sell" kung taker ang nagbenta. v = dami
        for (const QJsonValue &v : o.value("data").toArray()) {
            const QJsonObject t = v.toObject();
            e->onTrade(t.value("T").toVariant().toLongLong(), t.value("v").toString().toDouble(),
                       t.value("S").toString() == "Buy");
        }
    }
}

void HulaApp::setLive(bool on)
{
    if (m_live == on) return;
    m_live = on;
    emit liveChanged();
}

// ---------- listahan ng coin para sa picker ----------

void HulaApp::loadMarkets()
{
    if (m_marketsBusy) return;
    m_marketsBusy = true;
    m_marketsError.clear();
    emit marketsChanged();

    QUrl url(m_restBase + "/v5/market/tickers");
    url.setQuery("category=spot");
    QNetworkRequest req(url);
    req.setTransferTimeout(15000);
    QNetworkReply *reply = m_net.get(req);
    connect(reply, &QNetworkReply::finished, this, [this, reply] {
        reply->deleteLater();
        m_marketsBusy = false;
        if (reply->error() != QNetworkReply::NoError) {
            m_marketsError = "Network error: " + reply->errorString();
            emit marketsChanged();
            return;
        }
        const QJsonObject root = QJsonDocument::fromJson(reply->readAll()).object();
        if (root.value("retCode").toInt(-1) != 0) {
            m_marketsError = "Bybit error: " + root.value("retMsg").toString();
            emit marketsChanged();
            return;
        }
        struct M { QString symbol; double price; double turnover; };
        QVector<M> list;
        for (const QJsonValue &v : root.value("result").toObject().value("list").toArray()) {
            const QJsonObject t = v.toObject();
            const QString s = t.value("symbol").toString();
            if (!s.endsWith("USDT") || s.size() <= 4) continue;
            list.append({s, t.value("lastPrice").toString().toDouble(), t.value("turnover24h").toString().toDouble()});
        }
        // pinakamaraming galaw sa unahan, para nasa taas agad ang mga kilalang coin
        std::sort(list.begin(), list.end(), [](const M &a, const M &b) { return a.turnover > b.turnover; });
        m_markets.clear();
        for (const M &m : list)
            m_markets.append(QVariantMap{{"symbol", m.symbol}, {"base", m.symbol.left(m.symbol.size() - 4)},
                                         {"price", m.price > 0 ? fmt::price(m.price) : QStringLiteral("—")}});
        emit marketsChanged();
    });
}
