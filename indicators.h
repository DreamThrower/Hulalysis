// indicators.h — mga kuwenta ng Hulalisys (walang Qt GUI, purong math)
#pragma once

#include <QString>
#include <QVector>

struct Candle {
    qint64 start = 0;     // ms, UTC
    double open = 0, high = 0, low = 0, close = 0, volume = 0;
};

// Isang check sa isang timeframe: +1 bullish, 0 neutral, -1 bearish
struct Check {
    int score = 0;
    QString text;
};

// Resulta ng isang timeframe (24H, 12H, 6H, 1H o 15m)
struct TimeframeResult {
    int score = 0;               // -4 .. +4
    QString verdict;             // "green" | "amber" | "red"
    QVector<Check> checks;       // 4 check
    int structureScore = 0;
    QString structureLabel;      // "HH/HL" | "LH/LL" | "Mixed" | "—"
    bool priceAboveEma50 = false;
    bool emaUp = false;          // EMA20 > EMA50
    double ema50 = 0;
    double rsi = 50;
    double lastSwingHigh = 0;    // 0 kapag wala
    double lastSwingLow = 0;
};

namespace ind {

constexpr int EmaFast = 20;
constexpr int EmaSlow = 50;
constexpr int RsiPeriod = 14;
constexpr int SwingSide = 3;

double ema(const QVector<double> &values, int period);
double sma(const QVector<double> &values, int period);
double rsi(const QVector<double> &closes, int period = RsiPeriod);
void swingPoints(const QVector<Candle> &candles, int side, QVector<double> &highs, QVector<double> &lows);

// Sinusuri ang sarado na mga candle (luma -> bago)
TimeframeResult analyze(const QVector<Candle> &closed);

// Kulay ng B/S: >1.2 berde, <0.8 pula, iba dilaw
QString bsColor(double ratio);

} // namespace ind
