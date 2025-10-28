
library(data.table)
library(dplyr)
library(lubridate)
library(ggplot2)
library(plotly)
library(TTR)        
library(xts)
library(PerformanceAnalytics) 
library(forecast)    
library(prophet)     
library(rugarch)     
library(cluster)     
library(factoextra)  
library(stats)
library(changepoint) 
library(isotree)     


# 1) Load dataset 
csv_path <- "C:/Users/ROSS/Desktop/btcusd_1-min_data.csv" 
btc <- fread(csv_path, showProgress = TRUE)

# 2) Clean & standardize column names
setnames(btc, old = names(btc),
         new = c("Timestamp", "Open","High","Low","Close","Volume")[1:length(names(btc))])
# If file contains '#' in header adjust accordingly

# 3) Convert timestamp to POSIXct (assuming Unix seconds)
btc[, Datetime := as.POSIXct(as.numeric(Timestamp), origin = "1970-01-01", tz = "UTC")]

# 4) Sort
setorder(btc, Datetime)

# 5) Basic memory-saving types
btc[, c("Open","High","Low","Close","Volume") := lapply(.SD, as.numeric),
    .SDcols = c("Open","High","Low","Close","Volume")]

# 6) Create typical features
btc[, Return := (Close/shift(Close) - 1) * 100]             # percent returns per minute
btc[, LogReturn := log(Close) - log(shift(Close))]
btc[, VWAP := (cumsum((Volume * (High + Low + Close)/3)) / cumsum(Volume))] # running VWAP
btc[, Spread := High - Low]

# 7) Technical indicators (fast)
btc[, SMA_50 := SMA(Close, n = 50)]
btc[, SMA_200 := SMA(Close, n = 200)]
btc[, EMA_20 := EMA(Close, n = 20)]
btc[, RSI_14 := RSI(Close, n = 14)]
btc[, ATR_14 := ATR(HLC = as.data.frame(btc[, .(High, Low, Close)]), n = 14)$atr]

# 8) Aggregate to daily (to reduce size for many analyses)
btc_daily <- btc[, .(
  Open = first(Open),                  # first Open of the day
  High = max(High, na.rm = TRUE),      # daily High
  Low  = min(Low, na.rm = TRUE),       # daily Low
  Close = last(Close),                 # last Close of the day
  Volume = sum(Volume, na.rm = TRUE)   # total daily Volume
), by = .(Date = as.Date(Datetime, tz="UTC"))]

# Calculate daily technical indicators on aggregated data
library(TTR)  # ensure TTR is loaded

# Moving averages and RSI
btc_daily[, SMA_50 := SMA(Close, n = 50)]
btc_daily[, SMA_200 := SMA(Close, n = 200)]
btc_daily[, EMA_20 := EMA(Close, n = 20)]
btc_daily[, RSI_14 := RSI(Close, n = 14)]

# Fixed ATR calculation on daily OHLC
HLC_daily <- btc_daily[, c("High", "Low", "Close")]   # prepare HLC as data.frame
atr_result <- ATR(HLC_daily, n = 14)                  # ATR calculation
btc_daily[, ATR_14 := atr_result[, "atr"]]           # assign ATR column

# Quick check
head(btc_daily)


# 9) Volatility clustering: GARCH(1,1) on daily log-returns (if enough history)
spec <- ugarchspec(mean.model = list(armaOrder = c(0,0)), 
                   variance.model = list(garchOrder = c(1,1)), 
                   distribution.model = "std")
# fit - wrap in tryCatch for stability
garch_fit <- tryCatch(
  ugarchfit(spec = spec, data = na.omit(btc_daily$LogReturn)),
  error = function(e) NULL
)
if(!is.null(garch_fit)) {
  cat("GARCH fitted\n")
  btc_daily[, sigma_garch := sigma(garch_fit)] # conditional sigma
}

library(PerformanceAnalytics)
library(xts)

# Compute daily returns (%)
btc_daily[, Return := (Close / shift(Close) - 1) * 100]  # percent change
btc_daily[, LogReturn := log(Close) - log(shift(Close))] # optional log returns

# Remove first row which has NA returns
btc_daily_clean <- btc_daily[!is.na(Return)]

# Convert to xts for PerformanceAnalytics
returns_xts <- xts(btc_daily_clean$Return / 100, order.by = btc_daily_clean$Date) # decimal returns

# Drawdowns
dd <- Drawdowns(returns_xts)

# Performance metrics
max_dd <- min(dd)
annual_return <- Return.annualized(returns_xts)
annual_vol <- StdDev.annualized(returns_xts)
sharpe <- annual_return / annual_vol

# Print summary
cat("Annual Return:", round(annual_return*100,2), "%\n")
cat("Annual Volatility:", round(annual_vol*100,2), "%\n")
cat("Max Drawdown:", round(max_dd*100,2), "%\n")
cat("Sharpe Ratio:", round(sharpe,3), "\n")
  

# 11) Rolling correlation between returns and volume (example)
btc_daily[, VolChange := (Volume/shift(Volume)-1)]
btc_daily[, roll_cor_30 := zoo::rollapplyr(.SD[, .(LogReturn, VolChange)], width = 30,
                                           FUN = function(x) cor(x[,1], x[,2], use="complete.obs"),
                                           by.column = FALSE, fill = NA)]

# 12) Change point detection (on log returns variance or mean)
cp_mean <- cpt.meanvar(na.omit(btc_daily$LogReturn), method = "PELT")
cp_pts <- cpts(cp_mean) # indexes of change points

# 13) Anomaly detection: isolation forest on minute-level sample (because full dataset large)
set.seed(42)
# sample 200k rows for anomaly detection (change if memory allows)
sample_n <- min(200000, nrow(btc))
btc_sample <- btc[sample(.N, sample_n)]
features_iso <- btc_sample[, .(Close, Volume, Spread, Return)]
iso <- isolation.forest(as.matrix(na.omit(features_iso)), ntrees = 100)
btc_sample$anomaly_score <- predict(iso, as.matrix(na.omit(features_iso)))
# mark top anomalies
btc_sample[, is_anomaly := anomaly_score > quantile(anomaly_score, 0.995, na.rm = TRUE)]

# 14) Clustering on aggregated daily features (K-means)
library(cluster)
library(factoextra)

# Ensure Vol_30d exists
btc_daily[, LogReturn := log(Close) - log(shift(Close))]
btc_daily[, Vol_30d := runSD(LogReturn, n = 30, sample = FALSE) * sqrt(252) * 100]

# Prepare data & remember original row indices
clust_df <- na.omit(btc_daily[, .(Return, Vol_30d, Volume)])
clust_rows <- which(!is.na(btc_daily$Return) & !is.na(btc_daily$Vol_30d) & !is.na(btc_daily$Volume))

# Scale features
clust_scaled <- scale(clust_df)

# Apply K-means
set.seed(123)
k <- 3
km <- kmeans(clust_scaled, centers = k, nstart = 25)

# Assign cluster labels back
btc_daily[clust_rows, cluster := factor(km$cluster)]

# Visualize clusters
fviz_cluster(km, data = clust_scaled, geom = "point", ellipse.type = "norm") +
  labs(title = "BTC Daily Data Clustering (Return, Volatility, Volume)")



# 15) PCA for dimensionality reduction (on scaled daily numeric features)
pca_df <- na.omit(btc_daily[, .(Return, Vol_30d, Volume, Close)])
pca_res <- prcomp(scale(pca_df), center = TRUE)
# explained variance
explained <- summary(pca_res)$importance[2,]

# 16) Forecasting: Prophet (daily close)
library(prophet)

# Prepare data
df_prophet <- btc_daily %>% transmute(ds = Date, y = Close)

# Fit model with daily seasonality explicitly enabled
m <- prophet(df_prophet, daily.seasonality = TRUE)  

# Future dataframe (30 days ahead)
future <- make_future_dataframe(m, periods = 30)

# Forecast
forecast_prophet <- predict(m, future)

# Plot
plot(m, forecast_prophet)
prophet_plot_components(m, forecast_prophet)


# 17) Forecasting: ARIMA on daily log-returns or prices
ts_close <- ts(btc_daily$Close, frequency = 365, start = c(year(min(btc_daily$Date)), yday(min(btc_daily$Date))))
auto_arima <- auto.arima(ts_close)
fc_arima <- forecast(auto_arima, h = 30)

# 18) Strategy backtest (simple MA crossover on daily)
btc_daily <- btc_daily %>% arrange(Date)
btc_daily <- as.data.table(btc_daily)
btc_daily[, SMA_50 := SMA(Close, 50)]
btc_daily[, SMA_200 := SMA(Close, 200)]
btc_daily[, signal := fifelse(SMA_50 > SMA_200, 1, 0)]
btc_daily[, strategy_ret := shift(signal) * (Return/100)] # strategy uses yesterday's signal
# performance
# Combine Date and strategy_ret in a temporary data.table
tmp <- btc_daily[!is.na(strategy_ret), .(Date, strategy_ret)]

# Convert to xts
library(xts)
strategy_xts <- xts(tmp$strategy_ret, order.by = tmp$Date)

# Performance plot
library(PerformanceAnalytics)
charts.PerformanceSummary(strategy_xts, main = "MA Crossover Strategy Performance")

# 19) Interactive plots with plotly (example: daily close + change points)
p1 <- plot_ly(btc_daily, x = ~Date, y = ~Close, type = 'scatter', mode = 'lines', name='Close') %>%
  add_lines(x = ~Date[cp_pts], y = ~Close[cp_pts], name = 'Change points', mode='markers')
# in RStudio viewer call p1 to view

# 20) Exports for Power BI
fwrite(btc_daily, "btc_daily_clean.csv")
# also export anomalies and clusters
fwrite(btc_sample[is_anomaly == TRUE, .(Datetime, Close, Volume, anomaly_score)], "btc_minute_anomalies.csv")
fwrite(btc[, .(Datetime, Open, High, Low, Close, Volume, Return, LogReturn, SMA_50, SMA_200)], "btc_minute_features_sample.csv")

# 21) Summary prints
cat("Summary metrics:\n")
cat("Annual return (approx):", round(annual_return*100, 2), "%\n")
cat("Annual vol (approx):", round(annual_vol*100, 2), "%\n")
cat("Sharpe (approx):", round(sharpe, 3), "\n")
cat("Max drawdown:", round(max_dd*100, 2), "%\n")
cat("Explained variance by PC1:", round(explained[1]*100, 2), "%\n")
if(!is.null(garch_fit)) cat("GARCH last sigma:", tail(btc_daily$sigma_garch, 1), "\n")


