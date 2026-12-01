//+------------------------------------------------------------------+
//|                              MonThursStrategyEA.mq4              |
//|                   Copyright 2025, Meghana Holemadlu Murthy        |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, Meghana Holemadlu Murthy"
#property link      "https://www.mql5.com"
#property version   "1.00"
#property strict

// Input parameters - Trading Settings
input bool EnableAutoTrading = false;          // Enable automatic trading
input bool EnableAlerts = true;                // Enable alert notifications
input double RiskPercentage = 2.0;             // Risk percentage per trade
input double FixedLotSize = 0.01;              // Fixed lot size (if not using risk%)
input bool UseRiskPercentage = true;           // Use risk percentage instead of fixed lots
input int MaxTradesPerDay = 3;                 // Maximum trades per day
input int StopLossPips = 50;                   // Stop loss in pips
input int TakeProfitPips = 100;                // Take profit in pips

// Input parameters - Alert Settings  
input bool EnablePushNotifications = true;     // Enable mobile push notifications
input bool EnableEmailAlerts = false;          // Enable email alerts
input bool EnableSoundAlerts = true;           // Enable sound alerts
input string SoundFile = "alert.wav";          // Sound file for alerts

// Input parameters - Symbol Selection
input bool TradeCurrentSymbolOnly = false;     // Trade only current chart symbol
input string TradingSymbols = "EURUSD,GBPUSD,USDJPY,USDCHF,AUDUSD,XAUUSD"; // Symbols to trade (comma separated)

// Global variables
bool ThursdayChecked = false;
bool SaturdayChecked = false;
int TradesToday = 0;
datetime LastTradeDate = 0;
string ValidSymbols[];

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
    if(EnableAutoTrading && !IsTradeAllowed())
    {
        Alert("Auto trading is not allowed. Please enable 'Allow live trading' in EA settings.");
        return(INIT_FAILED);
    }
    
    // Parse trading symbols
    ParseTradingSymbols();
    
    Print("Auto Trading Strategy EA initialized");
    Print("Auto Trading: ", EnableAutoTrading ? "ENABLED" : "DISABLED");
    Print("Alert Mode: ", EnableAlerts ? "ENABLED" : "DISABLED");
    Print("Risk per trade: ", UseRiskPercentage ? DoubleToString(RiskPercentage,1) + "%" : DoubleToString(FixedLotSize,2) + " lots");
    
    return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
    datetime currentTime = TimeCurrent();
    int dayOfWeek = TimeDayOfWeek(currentTime);
    int hour = TimeHour(currentTime);
    
    // Reset daily trade counter
    if(TimeToStr(currentTime, TIME_DATE) != TimeToStr(LastTradeDate, TIME_DATE))
    {
        TradesToday = 0;
    }
    
    // Check Thursday condition (Wednesday-Thursday strategy)
    if(dayOfWeek == 4 && hour >= 1 && hour <= 3 && !ThursdayChecked)
    {
        ProcessWednesdayThursdayStrategy();
        ThursdayChecked = true;
    }
    
    // Check Monday condition (Friday-Monday strategy) 
    if(dayOfWeek == 1 && hour >= 1 && hour <= 3 && !SaturdayChecked)
    {
        ProcessFridayMondayStrategy();
        SaturdayChecked = false; // Reset for next week
    }
    
    // Reset flags for new week
    if(dayOfWeek == 1 && hour <= 1)
    {
        ThursdayChecked = false;
    }
    if(dayOfWeek == 6)
    {
        SaturdayChecked = true; // Set flag to check on Monday
    }
}

//+------------------------------------------------------------------+
//| Process Wednesday-Thursday Strategy                              |
//+------------------------------------------------------------------+
void ProcessWednesdayThursdayStrategy()
{
    string alertMessage = "THURSDAY STRATEGY ANALYSIS:\n\n";
    string tradeMessage = "";
    int validSetups = 0;
    int tradesExecuted = 0;
    
    for(int i = 0; i < ArraySize(ValidSymbols); i++)
    {
        string symbol = ValidSymbols[i];
        
        if(TradeCurrentSymbolOnly && symbol != Symbol()) continue;
        
        // Get current week's Monday and Wednesday data
        datetime monday = GetMondayOfCurrentWeek();
        datetime wednesday = GetWednesdayOfCurrentWeek();
        
        double mondayHigh = iHigh(symbol, PERIOD_D1, iBarShift(symbol, PERIOD_D1, monday, false));
        double wednesdayHigh = iHigh(symbol, PERIOD_D1, iBarShift(symbol, PERIOD_D1, wednesday, false));
        double wednesdayLow = iLow(symbol, PERIOD_D1, iBarShift(symbol, PERIOD_D1, wednesday, false));
        
        if(mondayHigh > 0 && wednesdayHigh > 0 && wednesdayLow > 0)
        {
            if(wednesdayHigh < mondayHigh)
            {
                validSetups++;
                alertMessage += StringFormat("✅ %s: Target %.5f (Wed Low)\n", symbol, wednesdayLow);
                
                // Execute trade if auto trading is enabled
                if(EnableAutoTrading && TradesToday < MaxTradesPerDay)
                {
                    bool tradeResult = ExecuteSellTrade(symbol, wednesdayLow, "Wed-Thu Strategy");
                    if(tradeResult)
                    {
                        tradesExecuted++;
                        TradesToday++;
                        LastTradeDate = TimeCurrent();
                        tradeMessage += StringFormat("🚀 SELL %s executed at %.5f\n", symbol, MarketInfo(symbol, MODE_BID));
                    }
                }
            }
        }
    }
    
    alertMessage += StringFormat("\nTotal Valid Setups: %d", validSetups);
    if(EnableAutoTrading)
    {
        alertMessage += StringFormat("\nTrades Executed: %d", tradesExecuted);
        alertMessage += tradeMessage;
    }
    
    if(validSetups > 0)
    {
        SendAlert("Wednesday-Thursday Strategy", alertMessage);
    }
}

//+------------------------------------------------------------------+
//| Process Friday-Monday Strategy                                   |
//+------------------------------------------------------------------+
void ProcessFridayMondayStrategy()
{
    string alertMessage = "MONDAY STRATEGY ANALYSIS:\n\n";
    string tradeMessage = "";
    int validSetups = 0;
    int tradesExecuted = 0;
    
    for(int i = 0; i < ArraySize(ValidSymbols); i++)
    {
        string symbol = ValidSymbols[i];
        
        if(TradeCurrentSymbolOnly && symbol != Symbol()) continue;
        
        // Get last week's Thursday and Friday data
        datetime thursday = GetThursdayOfLastWeek();
        datetime friday = GetFridayOfLastWeek();
        
        double thursdayHigh = iHigh(symbol, PERIOD_D1, iBarShift(symbol, PERIOD_D1, thursday, false));
        double fridayHigh = iHigh(symbol, PERIOD_D1, iBarShift(symbol, PERIOD_D1, friday, false));
        double fridayLow = iLow(symbol, PERIOD_D1, iBarShift(symbol, PERIOD_D1, friday, false));
        
        if(thursdayHigh > 0 && fridayHigh > 0 && fridayLow > 0)
        {
            if(fridayHigh < thursdayHigh)
            {
                validSetups++;
                alertMessage += StringFormat("✅ %s: Target %.5f (Fri Low)\n", symbol, fridayLow);
                
                // Execute trade if auto trading is enabled
                if(EnableAutoTrading && TradesToday < MaxTradesPerDay)
                {
                    bool tradeResult = ExecuteSellTrade(symbol, fridayLow, "Fri-Mon Strategy");
                    if(tradeResult)
                    {
                        tradesExecuted++;
                        TradesToday++;
                        LastTradeDate = TimeCurrent();
                        tradeMessage += StringFormat("🚀 SELL %s executed at %.5f\n", symbol, MarketInfo(symbol, MODE_BID));
                    }
                }
            }
        }
    }
    
    alertMessage += StringFormat("\nTotal Valid Setups: %d", validSetups);
    if(EnableAutoTrading)
    {
        alertMessage += StringFormat("\nTrades Executed: %d", tradesExecuted);
        alertMessage += tradeMessage;
    }
    
    if(validSetups > 0)
    {
        SendAlert("Friday-Monday Strategy", alertMessage);
    }
}

//+------------------------------------------------------------------+
//| Execute Sell Trade                                               |
//+------------------------------------------------------------------+
bool ExecuteSellTrade(string symbol, double targetPrice, string comment)
{
    double currentPrice = MarketInfo(symbol, MODE_BID);
    double lotSize = CalculateLotSize(symbol, currentPrice, targetPrice);
    
    if(lotSize <= 0)
    {
        Print("Invalid lot size calculated for ", symbol);
        return false;
    }
    
    // Calculate stop loss and take profit
    double stopLoss = currentPrice + (StopLossPips * MarketInfo(symbol, MODE_POINT) * 10);
    double takeProfit = targetPrice; // Target is our take profit
    
    // Ensure minimum distance from current price
    double minDistance = MarketInfo(symbol, MODE_STOPLEVEL) * MarketInfo(symbol, MODE_POINT);
    if(MathAbs(takeProfit - currentPrice) < minDistance)
    {
        Print("Take profit too close to current price for ", symbol);
        return false;
    }
    
    int ticket = OrderSend(
        symbol,           // Symbol
        OP_SELL,          // Operation type
        lotSize,          // Lot size
        currentPrice,     // Price
        3,                // Slippage
        stopLoss,         // Stop loss
        takeProfit,       // Take profit
        comment,          // Comment
        12345,            // Magic number
        0,                // Expiration
        clrRed            // Color
    );
    
    if(ticket > 0)
    {
        Print("SELL order opened: ", symbol, " Lot: ", lotSize, " Price: ", currentPrice, " SL: ", stopLoss, " TP: ", takeProfit);
        return true;
    }
    else
    {
        Print("Error opening SELL order for ", symbol, ": ", GetLastError());
        return false;
    }
}

//+------------------------------------------------------------------+
//| Calculate lot size based on risk                                |
//+------------------------------------------------------------------+
double CalculateLotSize(string symbol, double entryPrice, double targetPrice)
{
    if(!UseRiskPercentage) return FixedLotSize;
    
    double balance = AccountBalance();
    double riskAmount = balance * RiskPercentage / 100.0;
    double pointValue = MarketInfo(symbol, MODE_TICKVALUE);
    double pointSize = MarketInfo(symbol, MODE_POINT);
    
    // Calculate pips to target
    double pipsToTarget = MathAbs(entryPrice - targetPrice) / (pointSize * 10);
    if(pipsToTarget <= 0) return FixedLotSize;
    
    double lotSize = riskAmount / (pipsToTarget * pointValue * 10);
    
    // Ensure lot size is within broker limits
    double minLot = MarketInfo(symbol, MODE_MINLOT);
    double maxLot = MarketInfo(symbol, MODE_MAXLOT);
    double lotStep = MarketInfo(symbol, MODE_LOTSTEP);
    
    lotSize = MathMax(minLot, MathMin(maxLot, lotSize));
    lotSize = NormalizeDouble(lotSize / lotStep, 0) * lotStep;
    
    return lotSize;
}

//+------------------------------------------------------------------+
//| Parse trading symbols from input string                         |
//+------------------------------------------------------------------+
void ParseTradingSymbols()
{
    string symbolList = TradingSymbols;
    string separator = ",";
    
    ArrayResize(ValidSymbols, 0);
    
    while(StringFind(symbolList, separator) >= 0)
    {
        int pos = StringFind(symbolList, separator);
        string symbol = StringTrimLeft(StringTrimRight(StringSubstr(symbolList, 0, pos)));
        
        if(StringLen(symbol) > 0)
        {
            ArrayResize(ValidSymbols, ArraySize(ValidSymbols) + 1);
            ValidSymbols[ArraySize(ValidSymbols) - 1] = symbol;
        }
        
        symbolList = StringSubstr(symbolList, pos + 1);
    }
    
    // Add the last symbol
    symbolList = StringTrimLeft(StringTrimRight(symbolList));
    if(StringLen(symbolList) > 0)
    {
        ArrayResize(ValidSymbols, ArraySize(ValidSymbols) + 1);
        ValidSymbols[ArraySize(ValidSymbols) - 1] = symbolList;
    }
    
    Print("Trading symbols loaded: ", ArraySize(ValidSymbols));
    for(int i = 0; i < ArraySize(ValidSymbols); i++)
    {
        Print("Symbol ", i+1, ": ", ValidSymbols[i]);
    }
}

//+------------------------------------------------------------------+
//| Send alert via multiple channels                                |
//+------------------------------------------------------------------+
void SendAlert(string title, string message)
{
    if(!EnableAlerts) return;
    
    Print(title, ": ", message);
    
    if(EnablePushNotifications)
        SendNotification(title + ": " + message);
    
    if(EnableSoundAlerts)
        PlaySound(SoundFile);
    
    if(EnableEmailAlerts)
        SendMail(title, message);
    
    Alert(title, ": ", message);
}

//+------------------------------------------------------------------+
//| Helper functions for date calculations                          |
//+------------------------------------------------------------------+
datetime GetMondayOfCurrentWeek()
{
    datetime now = TimeCurrent();
    int dayOfWeek = TimeDayOfWeek(now);
    return now - ((dayOfWeek - 1) * 86400);
}

datetime GetWednesdayOfCurrentWeek()
{
    return GetMondayOfCurrentWeek() + (2 * 86400);
}

datetime GetThursdayOfLastWeek()
{
    return GetMondayOfCurrentWeek() - (4 * 86400);
}

datetime GetFridayOfLastWeek()
{
    return GetMondayOfCurrentWeek() - (3 * 86400);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    Print("Auto Trading Strategy EA stopped. Reason: ", reason);
}

//+------------------------------------------------------------------+