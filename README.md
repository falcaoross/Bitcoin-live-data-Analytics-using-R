📊 BTC Analytics Pipeline (btc_analytics.R)

An advanced R-based analytics pipeline for 1-minute Bitcoin (BTC/USD) data.
This project performs data cleaning, technical indicator generation, volatility analysis, anomaly detection, clustering, forecasting, and backtesting — providing a full quantitative research framework for crypto markets.

Dataset - https://www.kaggle.com/datasets/mczielinski/bitcoin-historical-data

🚀 Overview

The script builds an end-to-end analytics workflow that:

Processes large high-frequency BTC datasets efficiently using data.table

Generates minute and daily-level technical indicators

Analyzes volatility clustering (GARCH) and performance metrics

Detects market regime changes and anomalies

Performs clustering, PCA, and forecasting (Prophet & ARIMA)

Implements a simple moving average (SMA) crossover strategy with backtesting

Outputs cleaned data for Power BI dashboards

📂 Project Structure
btc_analytics/
│
├── btc_analytics.R # Main analytics script
├── btcusd_1-min_data.csv # Input dataset (1-minute BTC/USD data)
├── btc_daily_clean.csv # Output daily dataset with indicators
├── btc_minute_anomalies.csv # Output anomalies from Isolation Forest
├── btc_minute_features_sample.csv # Sampled features for Power BI
└── README.md # Documentation

🧰 Dependencies

Install the required R packages (if not already installed):

install.packages(c(
"data.table", "dplyr", "lubridate", "ggplot2", "plotly", "TTR",
"xts", "PerformanceAnalytics", "forecast", "prophet", "rugarch",
"cluster", "factoextra", "stats", "changepoint", "isotree", "zoo"
))

Core Libraries Used

Category Libraries
Data Handling data.table, dplyr, lubridate
Visualization ggplot2, plotly, factoextra
Technical Indicators TTR
Time Series & Volatility rugarch, forecast, prophet, xts, PerformanceAnalytics
Anomaly & Change Detection isotree, changepoint
Machine Learning cluster (K-Means), stats (PCA)
⚙️ How to Run

Set CSV Path in the script:

csv_path <- "C:/path/to/btcusd_1-min_data.csv"

Run the script in RStudio or command line:

source("btc_analytics.R")

The pipeline will:

Clean and standardize data

Generate indicators (SMA, EMA, RSI, ATR, VWAP, etc.)

Aggregate to daily data

Fit GARCH, ARIMA, Prophet models

Detect anomalies and regime changes

Perform clustering & PCA

Backtest MA crossover strategy

Export all processed data

🧮 Key Analytical Modules
🔹 1. Data Cleaning & Feature Engineering

Converts UNIX timestamps to datetime

Computes returns, log returns, spreads, VWAP

Adds SMA, EMA, RSI, ATR indicators

🔹 2. Aggregation to Daily Data

Aggregates OHLC and volume to daily granularity

Recomputes indicators at daily level

🔹 3. Volatility Analysis (GARCH)

Fits GARCH(1,1) on log returns

Extracts conditional volatility (σ_t)

🔹 4. Performance Metrics

Annualized return, volatility, drawdown, Sharpe ratio

Visual summary with PerformanceAnalytics

🔹 5. Statistical Relationships

Rolling 30-day correlation between returns and volume

Change point detection using changepoint (PELT algorithm)

🔹 6. Anomaly Detection

Uses isotree (Isolation Forest) on a random 200k-row sample

Flags top 0.5% as anomalies based on score threshold

🔹 7. Clustering & PCA

K-Means clustering on daily features (Return, Volatility, Volume)

Visualized using factoextra

PCA applied for dimensionality reduction and explained variance

🔹 8. Forecasting

Prophet: Forecasts 30 days of future closing prices

ARIMA: Automatic ARIMA model for time series forecasting

🔹 9. Strategy Backtest

Simple SMA-50 vs SMA-200 crossover strategy

Computes cumulative strategy returns and Sharpe ratio

Performance visualized via charts.PerformanceSummary()

📊 Visualization Highlights

Daily Clustering Visualization

fviz_cluster(km, data = clust_scaled, geom = "point", ellipse.type = "norm")

Interactive Plotly Chart

plot_ly(btc_daily, x = ~Date, y = ~Close, type = 'scatter', mode = 'lines')

Forecast Components (Prophet)

prophet_plot_components(m, forecast_prophet)

📈 Exported Outputs
File Description
btc_daily_clean.csv Daily aggregated dataset with technical indicators
btc_minute_anomalies.csv Minute-level anomalies (high anomaly scores)
btc_minute_features_sample.csv Sample of key minute-level features for Power BI
📉 Sample Output Metrics

Example summary printed at end:

Summary metrics:
Annual return (approx): 125.4 %
Annual vol (approx): 82.3 %
Sharpe (approx): 1.52
Max drawdown: -45.7 %
Explained variance by PC1: 72.6 %
GARCH last sigma: 0.024

⚠️ Notes

Ensure the dataset uses Unix timestamps in seconds.

The script assumes column names follow Timestamp, Open, High, Low, Close, Volume.

Large datasets (multi-million rows) may require significant memory (>8 GB RAM).

Prophet and GARCH models may take longer to converge — use daily aggregation for speed.
