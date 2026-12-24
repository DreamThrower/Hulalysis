// engine.h — isang coin lang ang hawak nito: candles, presyo, trades, at resulta para sa QML.
// Ang HulaApp (app.h) ang may-ari ng network at ng WebSocket, siya ang nagpapasa ng data dito.
#pragma once

#include "indicators.h"
#include "sessions.h"

#include <QHash>
#include <QObject>
#include <QVariantMap>

class QNetworkAccessManager;

namespace fmt {
QString price(double x);   // ilang decimal depende sa laki ng presyo (BTC vs PEPE)
}

class CoinEngine : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString symbol READ symbol CONSTANT)
    Q_PROPERTY(QString base READ base CONSTANT)
    Q_PROPERTY(double price READ price NOTIFY priceChanged)
    Q_PROPERTY(QString priceText READ priceText NOTIFY priceChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(QString error READ error NOTIFY errorChanged)
    Q_PROPERTY(QString updated READ updated NOTIFY resultChanged)
    Q_PROPERTY(QVariantMap result READ result NOTIFY resultChanged)

public:
    CoinEngine(const QString &symbol, QNetworkAccessManager *net, const QString &restBase, QObject *parent = nullptr);

    QString symbol() const { return m_symbol; }
    QString base() const;                // "BTCUSDT" -> "BTC"
    double price() const { return m_price; }
    QString priceText() const { return m_price > 0 ? fmt::price(m_price) : QStringLiteral("—"); }
    bool busy() const { return m_pending > 0; }
    QString error() const { return m_error; }
    QString updated() const { return m_updated; }
    QVariantMap result() const { return m_result; }

    Q_INVOKABLE void refresh();          // kunin ulit ang candles tapos suriin

    // galing sa WebSocket (ipinapasa ng HulaApp)
    void onTicker(double lastPrice);
    void onTrade(qint64 timeMs, double volume, bool isBuy);
    void flushPrice();                   // tinatawag bawat segundo para hindi magwala ang screen
    void recompute();

signals:
    void priceChanged();
    void busyChanged();
    void errorChanged();
    void resultChanged();

private:
    void fetchKlines(const QString &interval, int limit);
    void onKlines(const QString &interval, const QByteArray &body);
    void setError(const QString &e);
    QVector<Candle> closedOf(const QString &interval) const;
    Candle formingOf(const QString &interval) const;

    QString m_symbol;
    QString m_restBase;
    QNetworkAccessManager *m_net;

    QHash<QString, QVector<Candle>> m_candles;   // interval -> candles (luma papuntang bago)
    int m_pending = 0;
    bool m_hadError = false;
    bool m_retryQueued = false;

    double m_price = 0;
    double m_latestPrice = 0;
    QString m_error;
    QString m_updated;
    QVariantMap m_result;

    // pang-Session B/S galing sa trade stream
    qint64 m_tradeSessionOpen = 0;       // anong session ang iniipon ngayon (ms)
    qint64 m_collectStart = 0;           // kailan nagsimulang mag-ipon (ms)
    double m_buyVol = 0;
    double m_sellVol = 0;
};
