// engine.cpp — lahat ng patakaran ng Hulalisys, para sa isang coin
#include "engine.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QTimer>
#include <QTimeZone>
#include <QUrl>
#include <QVariantList>
#include <algorithm>
#include <cmath>

namespace {

const QStringList kIntervals = {"D", "720", "360", "60", "15"};

qint64 intervalMs(const QString &iv)
{
    if (iv == "D") return 86400000LL;
    return iv.toLongLong() * 60000LL;
}

int limitFor(const QString &iv) { return iv == "D" ? 300 : 200; }   // 300 araw kasi may 200-day MA

const QLocale en(QLocale::English);

QString fmtPrice(double x) { return fmt::price(x); }

QString minus(QString s) { return s.replace('-', QChar(0x2212)); }   // totoong minus sign, hindi gitling

QString fmtPct(double p, int d = 1)
{
    return minus((p >= 0 ? "+" : "") + QString::number(p, 'f', d) + "%");
}

QString fmtScore(int s) { return minus(s > 0 ? "+" + QString::number(s) : QString::number(s)); }

QString wordOf(const QString &c)
{
    return c == "green" ? "Bullish" : (c == "red" ? "Bearish" : "Sideways");
}

QString localTime(const QDateTime &utc)
{
    return en.toString(utc.toLocalTime().time(), "h:mm AP");
}

QVector<Candle> lastN(const QVector<Candle> &v, int n)
{
    return v.size() <= n ? v : v.mid(v.size() - n);
}

// Isang row para sa QML. QVariant ang balik para hindi madurog kapag in-append sa ibang listahan
// (ang QList::append(QList) ay isa-isang idinadagdag ang laman imbes na isang item).
QVariant row(const QVariant &a, const QVariant &b, const QVariant &c = QVariant())
{
    QVariantList l{a, b};
    if (c.isValid()) l.append(c);
    return QVariant(l);
}

} // namespace

namespace fmt {
QString price(double x)
{
    int d;
    if (x >= 1000) d = 2;
    else if (x >= 1) d = 3;
    else if (x > 0) d = std::max(5, int(std::ceil(-std::log10(x))) + 3);   // PEPE at mga kauri
    else d = 2;
    return en.toString(x, 'f', d);
}
} // namespace fmt

CoinEngine::CoinEngine(const QString &symbol, QNetworkAccessManager *net, const QString &restBase, QObject *parent)
    : QObject(parent), m_symbol(symbol), m_restBase(restBase), m_net(net)
{
}

QString CoinEngine::base() const
{
    return m_symbol.endsWith("USDT") ? m_symbol.left(m_symbol.size() - 4) : m_symbol;
}

void CoinEngine::refresh()
{
    if (m_pending > 0) return;           // may kinukuha pa, hintayin muna
    m_hadError = false;
    for (const QString &iv : kIntervals) fetchKlines(iv, limitFor(iv));
}

void CoinEngine::fetchKlines(const QString &interval, int limit)
{
    QUrl url(m_restBase + "/v5/market/kline");
    url.setQuery(QString("category=spot&symbol=%1&interval=%2&limit=%3").arg(m_symbol, interval).arg(limit));
    QNetworkRequest req(url);
    req.setTransferTimeout(15000);
    QNetworkReply *reply = m_net->get(req);
    ++m_pending;
    if (m_pending == 1) emit busyChanged();

    connect(reply, &QNetworkReply::finished, this, [this, reply, interval] {
        reply->deleteLater();
        if (reply->error() != QNetworkReply::NoError) {
            m_hadError = true;
            setError("Network error: " + reply->errorString());
        } else {
            onKlines(interval, reply->readAll());
        }
        if (--m_pending == 0) {
            emit busyChanged();
            if (!m_hadError) {
                setError(QString());
            } else if (!m_retryQueued) {
                // pumalya, subukan ulit pagkalipas ng 30s (isang beses lang naka-pila)
                m_retryQueued = true;
                QTimer::singleShot(30000, this, [this] { m_retryQueued = false; refresh(); });
            }
            recompute();
        }
    });
}

void CoinEngine::onKlines(const QString &interval, const QByteArray &body)
{
    const QJsonObject root = QJsonDocument::fromJson(body).object();
    if (root.value("retCode").toInt(-1) != 0) {
        m_hadError = true;
        setError("Bybit error: " + root.value("retMsg").toString());
        return;
    }
    const QJsonArray list = root.value("result").toObject().value("list").toArray();
    QVector<Candle> candles;
    candles.reserve(list.size());
    for (int i = list.size() - 1; i >= 0; --i) {         // bago -> luma ang bigay ng Bybit kaya binabaligtad
        const QJsonArray r = list[i].toArray();
        Candle c;
        c.start = r[0].toString().toLongLong();
        c.open = r[1].toString().toDouble();
        c.high = r[2].toString().toDouble();
        c.low = r[3].toString().toDouble();
        c.close = r[4].toString().toDouble();
        c.volume = r[5].toString().toDouble();
        candles.append(c);
    }
    m_candles.insert(interval, candles);

    // wala pang presyo galing sa socket? gamitin muna ang huling close ng 15m
    if (interval == "15" && m_price == 0 && !candles.isEmpty()) {
        m_price = candles.last().close;
        emit priceChanged();
    }
}

void CoinEngine::onTicker(double lastPrice)
{
    if (lastPrice <= 0) return;
    m_latestPrice = lastPrice;
    if (m_price == 0) { m_price = lastPrice; emit priceChanged(); }   // unang presyo, ipakita agad
}

void CoinEngine::flushPrice()
{
    if (m_latestPrice > 0 && m_latestPrice != m_price) {
        m_price = m_latestPrice;
        emit priceChanged();
    }
}

void CoinEngine::onTrade(qint64 timeMs, double volume, bool isBuy)
{
    if (m_tradeSessionOpen == 0 || timeMs < m_tradeSessionOpen) return;
    if (m_collectStart == 0) m_collectStart = timeMs;
    if (isBuy) m_buyVol += volume;
    else m_sellVol += volume;
}

void CoinEngine::setError(const QString &e)
{
    if (m_error == e) return;
    m_error = e;
    emit errorChanged();
}

QVector<Candle> CoinEngine::closedOf(const QString &iv) const
{
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    const qint64 len = intervalMs(iv);
    QVector<Candle> out;
    for (const Candle &c : m_candles.value(iv))
        if (c.start + len <= now) out.append(c);
    return out;
}

Candle CoinEngine::formingOf(const QString &iv) const
{
    const QVector<Candle> &all = m_candles.value(iv);
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    if (!all.isEmpty() && all.last().start + intervalMs(iv) > now) return all.last();
    return Candle{};
}

// ======================= Pagsusuri =======================

void CoinEngine::recompute()
{
    // kulang pa ang data. Bagong listing na coin? Hanggang 20 candle bawat timeframe lang ang hinihingi.
    for (const QString &iv : kIntervals) {
        if (!m_candles.contains(iv)) return;
        if (m_candles.value(iv).size() < 20) {
            setError("Not enough history for " + base() + " yet");
            return;
        }
    }

    const QDateTime nowUtc = QDateTime::currentDateTimeUtc();
    const qint64 nowMs = nowUtc.toMSecsSinceEpoch();

    const QVector<Candle> dAll = closedOf("D");
    const TimeframeResult d1 = ind::analyze(lastN(dAll, 199));
    const TimeframeResult h12 = ind::analyze(lastN(closedOf("720"), 199));
    const TimeframeResult h6 = ind::analyze(lastN(closedOf("360"), 199));
    const QVector<Candle> h1Closed = closedOf("60");
    const TimeframeResult h1 = ind::analyze(lastN(h1Closed, 199));
    const QVector<Candle> m15Closed = closedOf("15");
    const TimeframeResult m15 = ind::analyze(lastN(m15Closed, 199));

    double price = m_price;
    if (price <= 0) {
        const Candle f = formingOf("15");
        price = f.start ? f.close : m15Closed.last().close;
    }

    // ----------------- SESSION -----------------
    const SessionInfo si = sessions::at(nowUtc);
    const qint64 sOpen = si.current.open.toMSecsSinceEpoch();
    const qint64 sClose = si.current.close.toMSecsSinceEpoch();

    // Trade stream: magsimulang mag-ipon kapag nagbago ang session
    if (m_tradeSessionOpen != sOpen) {
        m_tradeSessionOpen = sOpen;
        m_collectStart = 0;
        m_buyVol = m_sellVol = 0;
    }

    QVector<Candle> sessC, prevC;
    for (const Candle &c : m_candles.value("15")) {
        if (c.start >= sOpen && c.start < sClose) sessC.append(c);
        else if (si.previous.isValid() && c.start >= si.previous.open.toMSecsSinceEpoch()
                 && c.start < si.previous.close.toMSecsSinceEpoch()) prevC.append(c);
    }
    const double sessOpenPrice = sessC.isEmpty() ? price : sessC.first().open;
    double pv = 0, vol = 0, sHigh = price, sLow = price;
    for (const Candle &c : sessC) {
        pv += (c.high + c.low + c.close) / 3.0 * c.volume;
        vol += c.volume;
        sHigh = std::max(sHigh, c.high);
        sLow = std::min(sLow, c.low);
    }
    const double vwap = vol > 0 ? pv / vol : sessOpenPrice;

    double avgV = 0;
    for (const Candle &c : lastN(m15Closed, 200)) avgV += c.volume;
    avgV /= std::max<qsizetype>(1, std::min<qsizetype>(200, m15Closed.size()));
    const double relVol = (sessC.isEmpty() || avgV <= 0) ? 1.0 : (vol / sessC.size()) / avgV;

    // Session B/S mula sa trade stream
    const double coverMin = m_collectStart > 0 ? (nowMs - m_collectStart) / 60000.0 : 0;
    static const double bsMinMinutes = qEnvironmentVariable("HULALISYS_BS_MINUTES", "15").toDouble();  // para sa testing
    const bool bsPending = coverMin < bsMinMinutes;
    const double sessBS = m_sellVol > 0 ? m_buyVol / m_sellVol : (m_buyVol > 0 ? 9.99 : 1.0);

    struct SCheck { int ok; QString label, value, color, waitText, failText; };   // ok: 1, 0, -1 = pending
    QVector<SCheck> sc;
    {
        const bool ok = price > sessOpenPrice;
        sc.append({ok ? 1 : 0, "vs session open", (ok ? "Above · " : "Below · ") + fmtPrice(sessOpenPrice),
                   ok ? "green" : "red", "price to go above the session open",
                   "Price is below the session open (" + fmtPct((price / sessOpenPrice - 1) * 100) + ")"});
    }
    {
        const bool ok = price > vwap;
        sc.append({ok ? 1 : 0, "vs session VWAP", (ok ? "Above · " : "Below · ") + fmtPrice(vwap),
                   ok ? "green" : "red", "price to go above the session VWAP", "Price is below the session VWAP"});
    }
    sc.append({h1.verdict != "red" ? 1 : 0, "1H trend", wordOf(h1.verdict) + " " + fmtScore(h1.score), h1.verdict,
               "1H to stop being bearish", "1H trend is bearish"});
    sc.append({m15.verdict == "green" ? 1 : 0, "15m trend", wordOf(m15.verdict) + " " + fmtScore(m15.score),
               m15.verdict, "15m to turn bullish", "15m trend is not bullish"});
    if (bsPending) {
        sc.append({-1, "Session B/S", QString("collecting… %1 / %2 min").arg(int(coverMin)).arg(int(bsMinMinutes)), "muted", "", ""});
    } else {
        const QString word = sessBS > 1.2 ? "more buyers" : (sessBS < 0.8 ? "more sellers" : "balanced");
        sc.append({sessBS >= 0.8 ? 1 : 0, "Session B/S",
                   QString::number(sessBS, 'f', 2) + " · " + word + QString(" (%1 min)").arg(int(coverMin)),
                   ind::bsColor(sessBS), "", "More sellers this session (B/S " + QString::number(sessBS, 'f', 2) + ")"});
    }

    int counted = 0, passed = 0;
    QVector<int> failed;
    for (int i = 0; i < sc.size(); ++i) {
        if (sc[i].ok < 0) continue;
        ++counted;
        if (sc[i].ok == 1) ++passed; else failed.append(i);
    }
    const bool bsVeto = !bsPending && sc[4].ok == 0;
    QString sKind, sNote;
    if (bsVeto) { sKind = "no"; sNote = sc[4].failText; }
    else if (failed.isEmpty()) {
        sKind = "buy";
        sNote = QString("%1 of %2 session checks passed").arg(passed).arg(counted) + (bsPending ? " · B/S collecting" : "");
    } else if (failed.size() == 1) {
        sKind = "wait";
        sNote = QString("%1 of %2 passed · waiting for %3").arg(passed).arg(counted).arg(sc[failed.first()].waitText);
    } else { sKind = "no"; sNote = sc[failed.first()].failText; }

    QVariantList sChecks;
    for (const SCheck &c : sc) sChecks.append(QVariant(QVariantList{c.ok, c.label, c.value, c.color}));

    QVariantList sInfos;
    const QString volWord = relVol > 1.3 ? "Strong" : (relVol < 0.8 ? "Quiet" : "Normal");
    sInfos.append(row("Session volume", volWord + " · " + QString::number(relVol, 'f', 1) + "x vs usual", ""));
    sInfos.append(row("Session high / low", fmtPrice(sHigh) + " / " + fmtPrice(sLow), ""));
    if (!prevC.isEmpty()) {
        double pH = prevC.first().high, pL = prevC.first().low;
        for (const Candle &c : prevC) { pH = std::max(pH, c.high); pL = std::min(pL, c.low); }
        const QString pn = si.previous.shortName;
        sInfos.append(row("Prev. (" + pn + ") high / low", fmtPrice(pH) + " / " + fmtPrice(pL), ""));
        if (price > pH) sInfos.append(row("vs prev. session range", "Above " + pn + " high", "green"));
        else if (price < pL) sInfos.append(row("vs prev. session range", "Below " + pn + " low", "red"));
        else sInfos.append(row("vs prev. session range", "Inside " + pn + " range", "amber"));
    }
    if (si.next.isValid())
        sInfos.append(row("Next session", si.next.shortName + " at " + localTime(si.next.open), ""));

    const bool sessionClosed = nowUtc >= si.current.close;
    const QString sessionHead = si.current.name + " · since " + localTime(si.current.open) + (sessionClosed ? " (closed)" : "");

    // ----------------- SWING -----------------
    QVector<double> dCloses;
    for (const Candle &c : dAll) dCloses.append(c.close);
    const double sma200 = ind::sma(dCloses, 200);
    const double sma50 = ind::sma(dCloses, 50);

    const bool normal = d1.verdict != "red" && h12.verdict != "red" && h6.verdict == "green";
    const bool strict = d1.verdict == "green" && h12.verdict == "green" && h6.verdict == "green";
    const bool loose = d1.verdict != "red" && h6.verdict == "green";
    const bool conservative = normal && sma200 > 0 && price > sma200;
    const int yes = int(normal) + int(strict) + int(loose) + int(conservative);

    QString wKind, wNote;
    if (normal) {
        wKind = "buy";
        wNote = yes == 4 ? "4 of 4 say Can buy" : QString("Mixed: %1 Can buy, %2 Don't buy").arg(yes).arg(4 - yes);
    } else if (d1.verdict != "red" && h12.verdict != "red" && h6.verdict == "amber") {
        wKind = "wait";
        wNote = "24H and 12H okay · 6H still sideways";
    } else {
        wKind = "no";
        if (d1.verdict == "red" && h12.verdict == "red") wNote = "24H and 12H are bearish";
        else if (d1.verdict == "red") wNote = "24H is bearish";
        else if (h12.verdict == "red") wNote = "12H is bearish";
        else wNote = "6H is bearish";
    }

    QVariantList tf{
        row("24H · Trend", d1.verdict, fmtScore(d1.score)),
        row("12H · Confirmation", h12.verdict, fmtScore(h12.score)),
        row("6H · Timing", h6.verdict, fmtScore(h6.score)),
    };
    QVariant market;
    if (sma200 > 0) {
        const double diff = (price / sma200 - 1) * 100;
        market = row(diff > 0 ? "green" : "red", QString(diff > 0 ? "Bull " : "Bear ") + fmtPct(diff));
    } else {
        market = row("amber", "Not enough data");
    }

    auto cell = [](const QString &v, const QString &c) { return QVariant(QVariantList{v, c}); };
    auto structColor = [](int s) { return s > 0 ? QString("green") : (s < 0 ? QString("red") : QString("amber")); };
    auto rsiColor = [](double r) { return r > 55 ? QString("green") : (r < 45 ? QString("red") : QString("amber")); };
    const TimeframeResult *T[3] = {&d1, &h12, &h6};
    QVariantList details;
    {
        QVariantList s, p, e, r;
        for (const TimeframeResult *t : T) {
            s.append(cell(t->structureLabel, structColor(t->structureScore)));
            p.append(cell(t->priceAboveEma50 ? "Above" : "Below", t->priceAboveEma50 ? "green" : "red"));
            e.append(cell(t->emaUp ? "Up" : "Down", t->emaUp ? "green" : "red"));
            r.append(cell(QString::number(t->rsi, 'f', 1), rsiColor(t->rsi)));
        }
        details = {row("Structure", s), row("Price / EMA50", p), row("EMA20 / EMA50", e), row("RSI", r)};
    }

    QVariantList keyprices{
        row("Resist.", d1.lastSwingHigh > 0 ? fmtPrice(d1.lastSwingHigh) : "—", ""),
        row("Support", d1.lastSwingLow > 0 ? fmtPrice(d1.lastSwingLow) : "—", ""),
        row("200-day", sma200 > 0 ? fmtPrice(sma200) : "—", ""),
        row("50/200", sma50 > sma200 ? "Golden" : "Death", sma50 > sma200 ? "green" : "red"),
    };

    QVariantList pvb;
    auto back = [&](const QVector<Candle> &v, int n) { return v.size() >= n ? v[v.size() - n].close : 0.0; };
    const double c6 = back(h1Closed, 6), c24 = back(h1Closed, 24), c7d = back(dAll, 7), c30d = back(dAll, 30);
    if (c6 > 0) pvb.append(row("6h", fmtPct((price / c6 - 1) * 100, 2)));
    if (c24 > 0) pvb.append(row("24h", fmtPct((price / c24 - 1) * 100, 2)));
    if (c7d > 0) pvb.append(row("7d", fmtPct((price / c7d - 1) * 100, 2)));
    if (c30d > 0) pvb.append(row("30d", fmtPct((price / c30d - 1) * 100, 2)));

    // ----------------- DIP at PEAK METER -----------------
    QVector<Candle> dWithToday = dAll;
    const Candle today = formingOf("D");
    if (today.start) dWithToday.append(today);
    auto hiLo = [&](int days, double &hi, double &lo) {
        const QVector<Candle> w = lastN(dWithToday, days);
        hi = price; lo = price;
        for (const Candle &c : w) { hi = std::max(hi, c.high); lo = std::min(lo, c.low); }
    };
    double hi7, lo7, hi30, lo30;
    hiLo(7, hi7, lo7);
    hiLo(30, hi30, lo30);

    const bool oversold = h1.rsi < 30 || h6.rsi < 30 || d1.rsi < 30;
    const bool overbought = h1.rsi > 70 || h6.rsi > 70 || d1.rsi > 70;
    auto nearAbove = [&](double lvl) { return lvl > 0 && price >= lvl && (price - lvl) / lvl <= 0.02; };
    auto nearBelow = [&](double lvl) { return lvl > 0 && price <= lvl && (lvl - price) / lvl <= 0.02; };

    const int dipScore = int((hi7 - price) / hi7 >= 0.05) + int((hi30 - price) / hi30 >= 0.15) + int(oversold)
                       + int(nearAbove(d1.lastSwingLow) || nearAbove(sLow)) + int((vwap - price) / vwap > 0.015);
    const int peakScore = int((price - lo7) / lo7 >= 0.05) + int((price - lo30) / lo30 >= 0.15) + int(overbought)
                        + int(nearBelow(d1.lastSwingHigh) || nearBelow(sHigh)) + int((price - vwap) / vwap > 0.015);
    auto level = [](int s) { return s <= 1 ? 0 : (s <= 3 ? 1 : 2); };

    double adr = 0;
    const QVector<Candle> last14 = lastN(dAll, 14);
    for (const Candle &c : last14) adr += c.high - c.low;
    adr /= std::max<qsizetype>(1, last14.size());
    const double tHigh = today.start ? std::max(today.high, price) : price;
    const double tLow = today.start ? std::min(today.low, price) : price;
    const double possLow = tHigh - adr;
    const double possHigh = tLow + adr;

    const QStringList dipWords{"No dip", "Mild dip", "Deep dip"};
    const QStringList peakWords{"No peak", "Mild peak", "High peak"};
    const QVariantList dip{dipWords[level(dipScore)], dipScore, "~" + fmtPrice(possLow),
                           fmtPct((possLow / price - 1) * 100) + " from now · today high " + fmtPrice(tHigh)
                               + " minus avg daily range " + fmtPrice(adr),
                           level(dipScore)};
    const QVariantList peak{peakWords[level(peakScore)], peakScore, "~" + fmtPrice(possHigh),
                            fmtPct((possHigh / price - 1) * 100) + " from now · today low " + fmtPrice(tLow)
                                + " plus avg daily range " + fmtPrice(adr),
                            level(peakScore)};

    // ----------------- Resulta para sa QML -----------------
    QVariantMap r;
    r["dip"] = dip;
    r["peak"] = peak;
    r["session_name"] = sessionHead;
    r["session_verdict"] = QVariantList{sKind, sNote};
    r["checks"] = sChecks;
    r["infos"] = sInfos;
    r["swing_verdict"] = QVariantList{wKind, wNote};
    r["tf"] = tf;
    r["market"] = market;
    r["methods"] = QVariantList{normal, strict, loose, conservative};
    r["details"] = details;
    r["keyprices"] = keyprices;
    r["pvb"] = pvb;

    m_result = r;
    m_updated = en.toString(QDateTime::currentDateTime().time(), "h:mm AP");
    emit resultChanged();
}
