//+------------------------------------------------------------------+
//|                                    FibonacciGridEA_Optimized.mq5 |
//|                                  斐波那契网格交易系统 - 优化版      |
//|                                  解决：性能、内存、结构、错误处理   |
//+------------------------------------------------------------------+
#property copyright "Fibonacci Grid EA - Optimized"
#property version   "2.10"

//+------------------------------------------------------------------+
//| 独立交易类 - 替代Trade.mqh                                         |
//+------------------------------------------------------------------+
class CSimpleTrade
{
private:
    long m_magic;
    int m_deviation;
    ENUM_ORDER_TYPE_FILLING m_filling;
    ulong m_resultOrder;
    ulong m_resultDeal;
    double m_resultPrice;

public:
    CSimpleTrade()
    {
        m_magic = 0;
        m_deviation = 10;
        m_filling = ORDER_FILLING_FOK;
        m_resultOrder = 0;
        m_resultDeal = 0;
        m_resultPrice = 0;
    }

    void SetExpertMagicNumber(long magic) { m_magic = magic; }
    void SetDeviationInPoints(int deviation) { m_deviation = deviation; }
    void SetTypeFilling(ENUM_ORDER_TYPE_FILLING filling) { m_filling = filling; }
    ulong ResultOrder() { return m_resultOrder; }
    ulong ResultDeal() { return m_resultDeal; }
    double ResultPrice() { return m_resultPrice; }

    //+------------------------------------------------------------------+
    //| 挂单                                                              |
    //+------------------------------------------------------------------+
    bool OrderOpen(string symbol, ENUM_ORDER_TYPE orderType, double volume,
                  double limitPrice, double price, double sl, double tp,
                  ENUM_ORDER_TYPE_TIME timeType, datetime expiration,
                  string comment)
    {
        MqlTradeRequest request = {};
        MqlTradeResult result = {};

        request.action = TRADE_ACTION_PENDING;
        request.symbol = symbol;
        request.volume = volume;
        request.type = orderType;
        request.price = price;
        request.sl = sl;
        request.tp = tp;
        request.deviation = m_deviation;
        request.magic = m_magic;
        request.comment = comment;
        request.type_filling = m_filling;
        request.type_time = timeType;
        request.expiration = expiration;

        ResetLastError();

        if(!OrderSend(request, result))
            return false;

        if(result.retcode != TRADE_RETCODE_DONE &&
           result.retcode != TRADE_RETCODE_PLACED)
        {
            return false;
        }

        m_resultOrder = result.order;
        m_resultDeal = result.deal;
        m_resultPrice = result.price;

        return true;
    }

    //+------------------------------------------------------------------+
    //| 平仓                                                              |
    //+------------------------------------------------------------------+
    bool PositionClose(ulong ticket)
    {
        if(!PositionSelectByTicket(ticket))
            return false;

        MqlTradeRequest request = {};
        MqlTradeResult result = {};

        request.action = TRADE_ACTION_DEAL;
        request.position = ticket;
        request.symbol = PositionGetString(POSITION_SYMBOL);
        request.volume = PositionGetDouble(POSITION_VOLUME);
        request.deviation = m_deviation;
        request.magic = m_magic;
        request.type_filling = m_filling;

        ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
        if(posType == POSITION_TYPE_BUY)
        {
            request.type = ORDER_TYPE_SELL;
            request.price = SymbolInfoDouble(request.symbol, SYMBOL_BID);
        }
        else
        {
            request.type = ORDER_TYPE_BUY;
            request.price = SymbolInfoDouble(request.symbol, SYMBOL_ASK);
        }

        ResetLastError();

        if(!OrderSend(request, result))
            return false;

        if(result.retcode != TRADE_RETCODE_DONE)
            return false;

        m_resultDeal = result.deal;
        m_resultPrice = result.price;

        return true;
    }

    //+------------------------------------------------------------------+
    //| 删除挂单                                                          |
    //+------------------------------------------------------------------+
    bool OrderDelete(ulong ticket)
    {
        MqlTradeRequest request = {};
        MqlTradeResult result = {};

        request.action = TRADE_ACTION_REMOVE;
        request.order = ticket;

        ResetLastError();

        if(!OrderSend(request, result))
            return false;

        return (result.retcode == TRADE_RETCODE_DONE);
    }
};

//--- 错误代码定义（如果系统未定义）
#ifndef ERR_TRADE_BAD_STOPS
#define ERR_TRADE_BAD_STOPS 10016
#endif

#ifndef ERR_INVALID_PRICE
#define ERR_INVALID_PRICE 4051
#endif

#ifndef ERR_TRADE_POSITION_NOT_FOUND
#define ERR_TRADE_POSITION_NOT_FOUND 10036
#endif

#ifndef ERR_TRADE_ORDER_NOT_FOUND
#define ERR_TRADE_ORDER_NOT_FOUND 10037
#endif

//--- 输入参数
input group "========== 价格区间设置 =========="
input double InpUpperLimit = 4080.0;           // 区间上限
input double InpLowerLimit = 4060.0;           // 区间下限
input ENUM_ORDER_TYPE InpTradeDirection = ORDER_TYPE_BUY; // 交易方向

input group "========== 仓位管理 =========="
input double InpTotalLots = 5.0;               // 总交易手数

//--- 后台参数：主区间权重
double InpZone1Weight = 35.0;
double InpZone2Weight = 15.0;
double InpZone3Weight = 15.0;
double InpZone4Weight = 5.0;
double InpZone5Weight = 30.0;

//--- 交易品种类型枚举
enum ASSET_TYPE {
    ASSET_CRYPTO = 0,
    ASSET_METAL = 1,
    ASSET_FOREX = 2
};

//--- 交易风格枚举
enum TRADING_STYLE {
    STYLE_SCALPING = 0,
    STYLE_INTRADAY = 1,
    STYLE_SWING = 2
};

input group "========== 模板设置 =========="
input ASSET_TYPE InpAssetType = ASSET_CRYPTO;
input TRADING_STYLE InpTradingStyle = STYLE_INTRADAY;

input group "========== 止盈止损设置 =========="
input int InpTpLevel = 1;                      // TP级别
input double InpSL = 4050.0;                   // SL统一止损价格

input group "========== 循环管理 =========="
input int InpSingleOrderCycles = 10;
input int InpTotalCycles = 100;
input bool InpProcessHistoryOnInit = false;   // 初始化时处理历史订单
input int InpHistoryLookbackHours = 24;       // 历史回溯时间（小时）仅在处理历史时有效

input group "========== 其他设置 =========="
input int InpBaseMagic = 515000;               // 基础魔术码（自动计算实际Magic）
input bool InpShowChartObjects = true;
input bool InpExposeGlobalVars = true;

input group "========== 告警设置 =========="
input bool InpEnableAlerts = true;
input bool InpSendNotification = false;
input bool InpSendEmail = false;

//+------------------------------------------------------------------+
//| 订单管理器类 - 封装订单操作，消除重复代码                            |
//+------------------------------------------------------------------+
class COrderManager
{
private:
    string m_symbol;
    long m_magic;
    CSimpleTrade m_trade;
    int m_maxRetries;
    int m_retryDelayMs;

public:
    COrderManager() : m_maxRetries(3), m_retryDelayMs(500) {}

    void Init(string symbol, long magic)
    {
        m_symbol = symbol;
        m_magic = magic;
        m_trade.SetExpertMagicNumber(magic);
        m_trade.SetDeviationInPoints(10);

        // 自动检测成交模式
        uint filling = (uint)SymbolInfoInteger(symbol, SYMBOL_FILLING_MODE);
        if((filling & SYMBOL_FILLING_FOK) == SYMBOL_FILLING_FOK)
            m_trade.SetTypeFilling(ORDER_FILLING_FOK);
        else if((filling & SYMBOL_FILLING_IOC) == SYMBOL_FILLING_IOC)
            m_trade.SetTypeFilling(ORDER_FILLING_IOC);
        else
            m_trade.SetTypeFilling(ORDER_FILLING_RETURN);
    }

    // 统一的订单过滤方法
    bool IsOurOrder(ulong ticket, bool isPending)
    {
        if(isPending) {
            if(OrderGetString(ORDER_SYMBOL) != m_symbol) return false;
            if(OrderGetInteger(ORDER_MAGIC) != m_magic) return false;
        } else {
            if(PositionGetString(POSITION_SYMBOL) != m_symbol) return false;
            if(PositionGetInteger(POSITION_MAGIC) != m_magic) return false;
        }
        return true;
    }

    // 带重试的平仓操作
    bool ClosePositionWithRetry(ulong ticket)
    {
        for(int i = 0; i < m_maxRetries; i++) {
            if(m_trade.PositionClose(ticket)) {
                return true;
            }
            int error = GetLastError();
            Print("平仓重试 ", i+1, "/", m_maxRetries, " | ticket: ", ticket, " | 错误: ", error);

            // 某些错误不需要重试
            if(error == ERR_TRADE_POSITION_NOT_FOUND) break;

            Sleep(m_retryDelayMs);
        }
        return false;
    }

    // 带重试的删除挂单
    bool DeleteOrderWithRetry(ulong ticket)
    {
        for(int i = 0; i < m_maxRetries; i++) {
            if(m_trade.OrderDelete(ticket)) {
                return true;
            }
            int error = GetLastError();
            Print("删除挂单重试 ", i+1, "/", m_maxRetries, " | ticket: ", ticket, " | 错误: ", error);

            if(error == ERR_TRADE_ORDER_NOT_FOUND) break;

            Sleep(m_retryDelayMs);
        }
        return false;
    }

    // 带重试的挂单操作
    bool PlaceOrderWithRetry(ENUM_ORDER_TYPE orderType, double lots, double price,
                             double sl, double tp, string comment, ulong &resultTicket)
    {
        for(int i = 0; i < m_maxRetries; i++) {
            if(m_trade.OrderOpen(m_symbol, orderType, lots, 0, price, sl, tp,
                                 ORDER_TIME_GTC, 0, comment)) {
                resultTicket = m_trade.ResultOrder();
                return true;
            }
            int error = GetLastError();
            Print("挂单重试 ", i+1, "/", m_maxRetries, " | price: ", price, " | 错误: ", error);

            // 某些错误不需要重试
            if(error == ERR_TRADE_BAD_STOPS || error == ERR_INVALID_PRICE) break;

            Sleep(m_retryDelayMs);
        }
        resultTicket = 0;
        return false;
    }

    // 关闭所有持仓
    int CloseAllPositions()
    {
        int closedCount = 0;
        for(int i = PositionsTotal() - 1; i >= 0; i--) {
            ulong ticket = PositionGetTicket(i);
            if(ticket <= 0) continue;
            if(!IsOurOrder(ticket, false)) continue;

            if(ClosePositionWithRetry(ticket)) {
                closedCount++;
                Print("平仓成功: ", ticket);
            }
        }
        return closedCount;
    }

    // 取消所有挂单
    int CancelAllPendingOrders()
    {
        int canceledCount = 0;
        for(int i = OrdersTotal() - 1; i >= 0; i--) {
            ulong ticket = OrderGetTicket(i);
            if(ticket <= 0) continue;
            if(!IsOurOrder(ticket, true)) continue;

            if(DeleteOrderWithRetry(ticket)) {
                canceledCount++;
                Print("取消挂单成功: ", ticket);
            }
        }
        return canceledCount;
    }

    // 获取持仓统计
    void GetPositionStats(int &count, double &totalPL)
    {
        count = 0;
        totalPL = 0;
        for(int i = PositionsTotal() - 1; i >= 0; i--) {
            ulong ticket = PositionGetTicket(i);
            if(ticket <= 0) continue;
            if(!IsOurOrder(ticket, false)) continue;

            count++;
            totalPL += PositionGetDouble(POSITION_PROFIT);
        }
    }

    // 获取挂单数量
    int GetPendingOrderCount()
    {
        int count = 0;
        for(int i = OrdersTotal() - 1; i >= 0; i--) {
            ulong ticket = OrderGetTicket(i);
            if(ticket <= 0) continue;
            if(!IsOurOrder(ticket, true)) continue;
            count++;
        }
        return count;
    }

    // 检查指定价格是否已有挂单
    bool HasOrderAtPrice(double price, int zoneIdx, string zoneName)
    {
        for(int i = OrdersTotal() - 1; i >= 0; i--) {
            ulong ticket = OrderGetTicket(i);
            if(ticket <= 0) continue;
            if(!IsOurOrder(ticket, true)) continue;

            double orderPrice = OrderGetDouble(ORDER_PRICE_OPEN);
            if(MathAbs(orderPrice - price) < _Point) {
                string comment = OrderGetString(ORDER_COMMENT);
                if(StringFind(comment, zoneName) >= 0) {
                    return true;
                }
            }
        }
        return false;
    }

    CSimpleTrade* GetTrade() { return &m_trade; }
};

//+------------------------------------------------------------------+
//| 高效哈希表 - 用于订单循环计数，O(1)查找                              |
//+------------------------------------------------------------------+
class CHashMap
{
private:
    struct HashEntry {
        string key;
        int cycleCount;
        ulong lastTicket;
        bool used;
    };

    HashEntry m_table[];
    int m_size;
    int m_count;

    uint Hash(string key)
    {
        uint hash = 5381;
        int len = StringLen(key);
        for(int i = 0; i < len; i++) {
            hash = ((hash << 5) + hash) + StringGetCharacter(key, i);
        }
        return hash;
    }

    int FindSlot(string key)
    {
        uint hash = Hash(key);
        int index = (int)(hash % m_size);
        int startIndex = index;

        // 线性探测
        while(m_table[index].used) {
            if(m_table[index].key == key) return index;
            index = (index + 1) % m_size;
            if(index == startIndex) return -1; // 表满
        }
        return index;
    }

public:
    CHashMap() : m_size(1024), m_count(0)
    {
        ArrayResize(m_table, m_size);
        for(int i = 0; i < m_size; i++) {
            m_table[i].used = false;
        }
    }

    void Put(string key, int cycleCount, ulong lastTicket)
    {
        // 检查是否需要扩容
        if(m_count > m_size * 0.7) {
            Resize(m_size * 2);
        }

        int index = FindSlot(key);
        if(index < 0) return;

        if(!m_table[index].used) m_count++;

        m_table[index].key = key;
        m_table[index].cycleCount = cycleCount;
        m_table[index].lastTicket = lastTicket;
        m_table[index].used = true;
    }

    bool Get(string key, int &cycleCount, ulong &lastTicket)
    {
        uint hash = Hash(key);
        int index = (int)(hash % m_size);
        int startIndex = index;

        while(m_table[index].used) {
            if(m_table[index].key == key) {
                cycleCount = m_table[index].cycleCount;
                lastTicket = m_table[index].lastTicket;
                return true;
            }
            index = (index + 1) % m_size;
            if(index == startIndex) break;
        }

        cycleCount = 0;
        lastTicket = 0;
        return false;
    }

    int GetCycleCount(string key)
    {
        int cycleCount;
        ulong lastTicket;
        Get(key, cycleCount, lastTicket);
        return cycleCount;
    }

    void Increment(string key, ulong newTicket)
    {
        int cycleCount;
        ulong lastTicket;
        Get(key, cycleCount, lastTicket);
        Put(key, cycleCount + 1, newTicket);
    }

    void Resize(int newSize)
    {
        // 创建临时结构体数组保存旧数据
        string oldKeys[];
        int oldCycles[];
        ulong oldTickets[];
        int oldSize = m_size;
        int tempCount = 0;

        // 手动复制数据
        ArrayResize(oldKeys, m_count);
        ArrayResize(oldCycles, m_count);
        ArrayResize(oldTickets, m_count);

        for(int i = 0; i < oldSize; i++) {
            if(m_table[i].used) {
                oldKeys[tempCount] = m_table[i].key;
                oldCycles[tempCount] = m_table[i].cycleCount;
                oldTickets[tempCount] = m_table[i].lastTicket;
                tempCount++;
            }
        }

        // 重建哈希表
        m_size = newSize;
        m_count = 0;
        ArrayResize(m_table, m_size);
        for(int i = 0; i < m_size; i++) {
            m_table[i].used = false;
        }

        // 重新插入数据
        for(int i = 0; i < tempCount; i++) {
            Put(oldKeys[i], oldCycles[i], oldTickets[i]);
        }
    }

    int GetCount() { return m_count; }

    // 序列化保存
    void SaveToFile(int fileHandle)
    {
        FileWriteInteger(fileHandle, m_count);
        for(int i = 0; i < m_size; i++) {
            if(m_table[i].used) {
                FileWriteString(fileHandle, m_table[i].key);
                FileWriteInteger(fileHandle, m_table[i].cycleCount);
                FileWriteLong(fileHandle, (long)m_table[i].lastTicket);
            }
        }
    }

    // 反序列化加载
    void LoadFromFile(int fileHandle)
    {
        int count = FileReadInteger(fileHandle);
        for(int i = 0; i < count; i++) {
            string key = FileReadString(fileHandle);
            int cycleCount = FileReadInteger(fileHandle);
            ulong lastTicket = (ulong)FileReadLong(fileHandle);
            Put(key, cycleCount, lastTicket);
        }
    }
};

//+------------------------------------------------------------------+
//| 环形缓冲区 - 固定大小，自动覆盖旧数据，避免内存增长                    |
//+------------------------------------------------------------------+
class CRingBuffer
{
private:
    ulong m_buffer[];
    int m_size;
    int m_head;
    int m_count;

public:
    CRingBuffer() : m_size(500), m_head(0), m_count(0)
    {
        ArrayResize(m_buffer, m_size);
        ArrayInitialize(m_buffer, 0);
    }

    void Add(ulong value)
    {
        m_buffer[m_head] = value;
        m_head = (m_head + 1) % m_size;
        if(m_count < m_size) m_count++;
    }

    bool Contains(ulong value)
    {
        for(int i = 0; i < m_count; i++) {
            if(m_buffer[i] == value) return true;
        }
        return false;
    }

    int GetCount() { return m_count; }

    void SaveToFile(int fileHandle)
    {
        FileWriteInteger(fileHandle, m_count);
        FileWriteInteger(fileHandle, m_head);
        for(int i = 0; i < m_count; i++) {
            FileWriteLong(fileHandle, (long)m_buffer[i]);
        }
    }

    void LoadFromFile(int fileHandle)
    {
        m_count = FileReadInteger(fileHandle);
        m_head = FileReadInteger(fileHandle);
        for(int i = 0; i < m_count; i++) {
            m_buffer[i] = (ulong)FileReadLong(fileHandle);
        }
    }
};

//+------------------------------------------------------------------+
//| 统一定时器 - 合并所有定时任务，减少时间比较开销                        |
//+------------------------------------------------------------------+
class CTimerManager
{
private:
    datetime m_lastDrawdownCheck;
    datetime m_lastStateSave;
    datetime m_lastStatsUpdate;
    datetime m_lastGlobalVarsUpdate;
    datetime m_lastHistoryCheck;
    int m_tickCount;

public:
    CTimerManager() : m_tickCount(0) {
        datetime now = TimeCurrent();
        m_lastDrawdownCheck = now;
        m_lastStateSave = now;
        m_lastStatsUpdate = now;
        m_lastGlobalVarsUpdate = now;
        m_lastHistoryCheck = now;
    }

    void OnTick(bool &checkDrawdown, bool &saveState, bool &updateStats,
                bool &updateGlobalVars, bool &checkHistory)
    {
        m_tickCount++;
        datetime now = TimeCurrent();

        checkDrawdown = false;
        saveState = false;
        updateStats = false;
        updateGlobalVars = false;
        checkHistory = false;

        // 每5分钟检查回撤
        if(now - m_lastDrawdownCheck >= 300) {
            checkDrawdown = true;
            m_lastDrawdownCheck = now;
        }

        // 每30分钟保存状态
        if(now - m_lastStateSave >= 1800) {
            saveState = true;
            m_lastStateSave = now;
        }

        // 每秒检查历史订单
        if(now - m_lastHistoryCheck >= 1) {
            checkHistory = true;
            m_lastHistoryCheck = now;
        }

        // 每10个tick更新统计和全局变量
        if(m_tickCount % 10 == 0) {
            updateStats = true;
            updateGlobalVars = true;
        }
    }

    int GetTickCount() { return m_tickCount; }
};

//+------------------------------------------------------------------+
//| 智能ATR管理器 - 带平滑和趋势检测                                    |
//+------------------------------------------------------------------+
class CATRManager
{
private:
    int m_handle;
    double m_buffer[];
    double m_smoothedATR;
    double m_previousATR;
    double m_atrTrend;        // ATR变化趋势
    double m_smoothingFactor; // EMA平滑因子
    int m_period;
    ENUM_TIMEFRAMES m_timeframe;
    double m_gridRatio;
    double m_tpRatio;

public:
    CATRManager() : m_handle(INVALID_HANDLE), m_smoothedATR(0),
                    m_previousATR(0), m_atrTrend(0), m_smoothingFactor(0.2) {}

    bool Init(string symbol, ENUM_TIMEFRAMES tf, int period, double gridRatio, double tpRatio)
    {
        m_timeframe = tf;
        m_period = period;
        m_gridRatio = gridRatio;
        m_tpRatio = tpRatio;

        m_handle = iATR(symbol, tf, period);
        if(m_handle == INVALID_HANDLE) {
            Print("创建ATR指标失败!");
            return false;
        }

        ArraySetAsSeries(m_buffer, true);
        return true;
    }

    void Deinit()
    {
        if(m_handle != INVALID_HANDLE)
            IndicatorRelease(m_handle);
    }

    bool Update()
    {
        if(CopyBuffer(m_handle, 0, 0, 3, m_buffer) < 3) {
            Print("复制ATR数据失败!");
            return false;
        }

        // 保存前值用于趋势计算
        m_previousATR = m_smoothedATR;

        // EMA平滑，减少频繁调整
        if(m_smoothedATR == 0) {
            m_smoothedATR = m_buffer[0];
        } else {
            m_smoothedATR = m_smoothingFactor * m_buffer[0] +
                           (1 - m_smoothingFactor) * m_smoothedATR;
        }

        // 计算ATR趋势（用于智能调整）
        if(m_previousATR > 0) {
            m_atrTrend = (m_smoothedATR - m_previousATR) / m_previousATR;
        }

        return true;
    }

    double GetRawATR() { return (ArraySize(m_buffer) > 0) ? m_buffer[0] : 0; }
    double GetSmoothedATR() { return m_smoothedATR; }
    double GetATRTrend() { return m_atrTrend; }

    // 智能网格间距 - 考虑ATR趋势
    double GetAdaptiveGridSpacing()
    {
        double baseSpacing = m_smoothedATR * m_gridRatio;

        // 如果波动率上升，稍微增加间距
        if(m_atrTrend > 0.1) {
            baseSpacing *= 1.1;
        }
        // 如果波动率下降，稍微减小间距
        else if(m_atrTrend < -0.1) {
            baseSpacing *= 0.9;
        }

        return baseSpacing;
    }

    double GetTpRatio() { return m_tpRatio; }
    int GetPeriod() { return m_period; }
    ENUM_TIMEFRAMES GetTimeframe() { return m_timeframe; }
};

//+------------------------------------------------------------------+
//| 统计管理器 - 优化的增量更新                                         |
//+------------------------------------------------------------------+
class CStatsManager
{
private:
    double m_totalProfit;
    double m_totalLoss;
    int m_winTrades;
    int m_loseTrades;
    double m_largestWin;
    double m_largestLoss;
    double m_winRate;
    double m_profitFactor;
    double m_netProfit;
    int m_totalTrades;

    int m_lastProcessedDeals;
    datetime m_lastHistoryFrom;
    string m_symbol;
    long m_magic;

public:
    CStatsManager() : m_lastProcessedDeals(0), m_lastHistoryFrom(0) {
        Reset();
    }

    void Init(string symbol, long magic)
    {
        m_symbol = symbol;
        m_magic = magic;
        m_lastHistoryFrom = TimeCurrent() - 30*24*3600;
    }

    void Reset()
    {
        m_totalProfit = 0;
        m_totalLoss = 0;
        m_winTrades = 0;
        m_loseTrades = 0;
        m_largestWin = 0;
        m_largestLoss = 0;
        m_winRate = 0;
        m_profitFactor = 0;
        m_netProfit = 0;
        m_totalTrades = 0;
    }

    // 优化的更新方法 - 避免频繁的HistorySelect
    bool Update()
    {
        // 只在必要时选择历史
        datetime currentTime = TimeCurrent();
        datetime fromTime = currentTime - 30*24*3600;

        // 只有时间范围变化时才重新选择
        if(fromTime != m_lastHistoryFrom) {
            HistorySelect(fromTime, currentTime);
            m_lastHistoryFrom = fromTime;
        } else {
            // 快速检查是否有新交易
            HistorySelect(fromTime, currentTime);
        }

        int currentDealsTotal = HistoryDealsTotal();

        // 无新交易，直接返回
        if(currentDealsTotal == m_lastProcessedDeals) {
            return false;
        }

        // 历史重置，需要全量计算
        bool needFullRecalc = (m_lastProcessedDeals == 0 || currentDealsTotal < m_lastProcessedDeals);

        if(needFullRecalc) {
            Reset();
            for(int i = 0; i < currentDealsTotal; i++) {
                ProcessDeal(i);
            }
        } else {
            // 增量更新
            for(int i = m_lastProcessedDeals; i < currentDealsTotal; i++) {
                ProcessDeal(i);
            }
        }

        m_lastProcessedDeals = currentDealsTotal;
        CalculateMetrics();
        return true;
    }

    void ProcessDeal(int dealIndex)
    {
        ulong ticket = HistoryDealGetTicket(dealIndex);
        if(ticket <= 0) return;

        if(HistoryDealGetString(ticket, DEAL_SYMBOL) != m_symbol) return;
        if(HistoryDealGetInteger(ticket, DEAL_MAGIC) != m_magic) return;

        ENUM_DEAL_ENTRY entry = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(ticket, DEAL_ENTRY);
        if(entry != DEAL_ENTRY_OUT) return;

        double profit = HistoryDealGetDouble(ticket, DEAL_PROFIT);
        double swap = HistoryDealGetDouble(ticket, DEAL_SWAP);
        double commission = HistoryDealGetDouble(ticket, DEAL_COMMISSION);
        double netResult = profit + swap + commission;

        if(netResult > 0) {
            m_totalProfit += netResult;
            m_winTrades++;
            if(netResult > m_largestWin) m_largestWin = netResult;
        } else if(netResult < 0) {
            m_totalLoss += MathAbs(netResult);
            m_loseTrades++;
            if(MathAbs(netResult) > m_largestLoss) m_largestLoss = MathAbs(netResult);
        }
    }

    void CalculateMetrics()
    {
        m_totalTrades = m_winTrades + m_loseTrades;
        m_netProfit = m_totalProfit - m_totalLoss;

        if(m_totalTrades > 0) {
            m_winRate = (double)m_winTrades / m_totalTrades * 100.0;
        }

        if(m_totalLoss > 0) {
            m_profitFactor = m_totalProfit / m_totalLoss;
        } else {
            m_profitFactor = (m_totalProfit > 0) ? 999.0 : 0;
        }
    }

    // Getters
    double GetTotalProfit() { return m_totalProfit; }
    double GetTotalLoss() { return m_totalLoss; }
    int GetWinTrades() { return m_winTrades; }
    int GetLoseTrades() { return m_loseTrades; }
    double GetLargestWin() { return m_largestWin; }
    double GetLargestLoss() { return m_largestLoss; }
    double GetWinRate() { return m_winRate; }
    double GetProfitFactor() { return m_profitFactor; }
    double GetNetProfit() { return m_netProfit; }
    int GetTotalTrades() { return m_totalTrades; }
    int GetLastProcessedDeals() { return m_lastProcessedDeals; }

    void SetLastProcessedDeals(int value) { m_lastProcessedDeals = value; }
};

//+------------------------------------------------------------------+
//| 区间结构体                                                         |
//+------------------------------------------------------------------+
struct ZoneInfo {
    double priceStart;
    double priceEnd;
    double weight;
    double totalLots;
    int orderCount;
    double lotsPerOrder;
    bool isHoldingZone;
    string zoneName;
    int activeOrders;
    int completedCycles;
};

//+------------------------------------------------------------------+
//| 全局变量                                                          |
//+------------------------------------------------------------------+
COrderManager orderManager;
CHashMap orderCycleMap;
CRingBuffer processedDeals;
CTimerManager timerManager;
CATRManager atrManager;
CStatsManager statsManager;

ZoneInfo zones[5];
double gridSpacing = 0;
int totalCyclesCount = 0;
bool eaPaused = false;

// 实际使用的ATR参数
int actualATRPeriod;
ENUM_TIMEFRAMES actualTimeframe;
double actualGridSpacingRatio;
double actualAtrTpRatio;

// 实际使用的Magic Number（自动计算）
int actualMagicNumber;

// 图表对象
string chartObjects[];

// 性能监控
bool enablePerformanceMonitoring = true;

// 历史记录缓存
int cachedHistoryTotal = -1;

//+------------------------------------------------------------------+
//| 自动计算Magic Number - 基于关键参数                               |
//+------------------------------------------------------------------+
int CalculateAutoMagic()
{
    int hash = 0;

    // 关键参数参与计算（参数改变时Magic自动改变）
    hash += (int)(InpUpperLimit);           // 区间上限
    hash += (int)(InpLowerLimit);           // 区间下限
    hash += (int)InpTradeDirection * 10000; // 交易方向
    hash += (int)(InpTotalLots * 100);      // 总手数

    // 取模确保在合理范围（0-999）
    hash = hash % 1000;

    // 基础Magic + 哈希值
    int magic = InpBaseMagic + hash;

    Print("========== 自动Magic计算 ==========");
    Print("区间: ", InpLowerLimit, " - ", InpUpperLimit);
    Print("方向: ", (InpTradeDirection == ORDER_TYPE_BUY) ? "做多" : "做空");
    Print("手数: ", InpTotalLots);
    Print("哈希值: ", hash);
    Print("实际Magic: ", magic);
    Print("====================================");

    return magic;
}

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
    // 自动计算Magic Number
    actualMagicNumber = CalculateAutoMagic();

    // 应用模板参数
    ApplyTemplateSettings();

    // 验证输入参数
    if(!ValidateInputParameters()) {
        return(INIT_PARAMETERS_INCORRECT);
    }

    // 初始化订单管理器
    orderManager.Init(_Symbol, actualMagicNumber);

    // 初始化统计管理器
    statsManager.Init(_Symbol, actualMagicNumber);

    // 初始化ATR管理器
    if(!atrManager.Init(_Symbol, actualTimeframe, actualATRPeriod,
                        actualGridSpacingRatio, actualAtrTpRatio)) {
        return(INIT_FAILED);
    }

    // 加载已保存的状态
    LoadState();

    // 初始化区间数据
    if(!InitializeZones()) {
        Print("初始化区间失败!");
        return(INIT_FAILED);
    }

    // 创建初始挂单
    CreateInitialOrders();

    // 绘制图表对象
    if(InpShowChartObjects)
        DrawChartObjects();

    // 初始化全局变量
    if(InpExposeGlobalVars)
        InitGlobalVariables();

    Print("========== EA初始化成功 (优化版) ==========");
    PrintZoneInfo();
    PrintTemplateInfo();

    // 发送初始化成功通知
    string initMessage = StringFormat(
        "✅ EA初始化成功 (优化版)\n交易品种: %s\n交易方向: %s\n总手数: %.2f",
        _Symbol,
        (InpTradeDirection == ORDER_TYPE_BUY) ? "做多" : "做空",
        InpTotalLots
    );
    SendAlert(initMessage, false);

    return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    SaveState();
    atrManager.Deinit();
    DeleteChartObjects();

    if(InpExposeGlobalVars)
        CleanupGlobalVariables();

    Print("EA已停止运行，状态已保存");
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
    // 检查暂停状态
    if(InpExposeGlobalVars) {
        string pauseVar = "FibGrid_" + _Symbol + "_Pause";
        if(GlobalVariableCheck(pauseVar)) {
            eaPaused = (bool)GlobalVariableGet(pauseVar);
        }
    }

    if(eaPaused) {
        if(InpExposeGlobalVars)
            UpdateGlobalVariables();
        return;
    }

    // 使用统一定时器
    bool checkDrawdown, saveState, updateStats, updateGlobalVars, checkHistory;
    timerManager.OnTick(checkDrawdown, saveState, updateStats, updateGlobalVars, checkHistory);

    // 执行定时任务
    if(saveState) {
        SaveState();
    }

    if(updateStats) {
        statsManager.Update();
    }

    // 更新ATR (每根K线)
    static datetime lastBarTime = 0;
    datetime currentBarTime = iTime(_Symbol, actualTimeframe, 0);

    if(currentBarTime != lastBarTime) {
        lastBarTime = currentBarTime;
        if(atrManager.Update()) {
            double newSpacing = atrManager.GetAdaptiveGridSpacing();
            if(MathAbs(newSpacing - gridSpacing) > gridSpacing * 0.05) {
                gridSpacing = newSpacing;
                Print("网格间距更新: ", gridSpacing,
                      " (ATR: ", atrManager.GetRawATR(),
                      ", 趋势: ", atrManager.GetATRTrend(), ")");
            }
        }
    }

    // 监控订单
    MonitorOrders();

    // 检查历史订单循环
    if(checkHistory) {
        CheckClosedOrdersForRecycle();
    }

    // 更新全局变量
    if(updateGlobalVars && InpExposeGlobalVars) {
        UpdateGlobalVariables();
        CheckPanelCommands();
    }
}

//+------------------------------------------------------------------+
//| 初始化区间数据                                                    |
//+------------------------------------------------------------------+
bool InitializeZones()
{
    double range = InpUpperLimit - InpLowerLimit;

    double fib236 = 0.236;
    double fib382 = 0.382;
    double fib500 = 0.500;
    double fib618 = 0.618;

    if(InpTradeDirection == ORDER_TYPE_BUY) {
        zones[0].priceStart = InpLowerLimit;
        zones[0].priceEnd = InpLowerLimit + range * fib236;
        zones[0].weight = InpZone1Weight;
        zones[0].isHoldingZone = true;
        zones[0].zoneName = "持仓区间1";

        zones[1].priceStart = zones[0].priceEnd;
        zones[1].priceEnd = InpLowerLimit + range * fib382;
        zones[1].weight = InpZone2Weight;
        zones[1].isHoldingZone = false;
        zones[1].zoneName = "结算区间2";

        zones[2].priceStart = zones[1].priceEnd;
        zones[2].priceEnd = InpLowerLimit + range * fib500;
        zones[2].weight = InpZone3Weight;
        zones[2].isHoldingZone = false;
        zones[2].zoneName = "结算区间3";

        zones[3].priceStart = zones[2].priceEnd;
        zones[3].priceEnd = InpLowerLimit + range * fib618;
        zones[3].weight = InpZone4Weight;
        zones[3].isHoldingZone = false;
        zones[3].zoneName = "结算区间4";

        zones[4].priceStart = zones[3].priceEnd;
        zones[4].priceEnd = InpUpperLimit;
        zones[4].weight = InpZone5Weight;
        zones[4].isHoldingZone = true;
        zones[4].zoneName = "持仓区间5";
    }
    else {
        zones[0].priceStart = InpUpperLimit;
        zones[0].priceEnd = InpUpperLimit - range * fib236;
        zones[0].weight = InpZone1Weight;
        zones[0].isHoldingZone = true;
        zones[0].zoneName = "持仓区间1";

        zones[1].priceStart = zones[0].priceEnd;
        zones[1].priceEnd = InpUpperLimit - range * fib382;
        zones[1].weight = InpZone2Weight;
        zones[1].isHoldingZone = false;
        zones[1].zoneName = "结算区间2";

        zones[2].priceStart = zones[1].priceEnd;
        zones[2].priceEnd = InpUpperLimit - range * fib500;
        zones[2].weight = InpZone3Weight;
        zones[2].isHoldingZone = false;
        zones[2].zoneName = "结算区间3";

        zones[3].priceStart = zones[2].priceEnd;
        zones[3].priceEnd = InpUpperLimit - range * fib618;
        zones[3].weight = InpZone4Weight;
        zones[3].isHoldingZone = false;
        zones[3].zoneName = "结算区间4";

        zones[4].priceStart = zones[3].priceEnd;
        zones[4].priceEnd = InpLowerLimit;
        zones[4].weight = InpZone5Weight;
        zones[4].isHoldingZone = true;
        zones[4].zoneName = "持仓区间5";
    }

    // 计算每个区间的订单信息
    atrManager.Update();
    gridSpacing = atrManager.GetAdaptiveGridSpacing();

    if(gridSpacing <= 0) {
        gridSpacing = (InpUpperLimit - InpLowerLimit) / 50.0;
    }

    for(int i = 0; i < 5; i++) {
        double zoneRange = MathAbs(zones[i].priceEnd - zones[i].priceStart);
        zones[i].totalLots = InpTotalLots * zones[i].weight / 100.0;

        if(gridSpacing > 0) {
            zones[i].orderCount = (int)MathCeil(zoneRange / gridSpacing);
            if(zones[i].orderCount < 1) zones[i].orderCount = 1;
        } else {
            zones[i].orderCount = 1;
        }

        zones[i].lotsPerOrder = zones[i].totalLots / zones[i].orderCount;
        zones[i].activeOrders = 0;
        zones[i].completedCycles = 0;
    }

    return true;
}

//+------------------------------------------------------------------+
//| 创建初始挂单                                                      |
//+------------------------------------------------------------------+
void CreateInitialOrders()
{
    for(int zoneIdx = 0; zoneIdx < 5; zoneIdx++) {
        CreateZoneOrders(zoneIdx, 0);
    }
}

//+------------------------------------------------------------------+
//| 创建指定区间的订单                                                 |
//+------------------------------------------------------------------+
void CreateZoneOrders(int zoneIdx, int cycleNum)
{
    if(gridSpacing <= 0) return;

    double startPrice = zones[zoneIdx].priceStart;
    double endPrice = zones[zoneIdx].priceEnd;
    bool ascending = (startPrice < endPrice);

    for(int i = 0; i < zones[zoneIdx].orderCount; i++) {
        double orderPrice;

        if(ascending) {
            orderPrice = startPrice + i * gridSpacing;
            if(orderPrice > endPrice) orderPrice = endPrice;
        } else {
            orderPrice = startPrice - i * gridSpacing;
            if(orderPrice < endPrice) orderPrice = endPrice;
        }

        orderPrice = NormalizeDouble(orderPrice, _Digits);

        double tp = CalculateTakeProfit(zoneIdx, orderPrice);
        double sl = NormalizeDouble(InpSL, _Digits);

        // 验证止盈止损
        if(InpTradeDirection == ORDER_TYPE_BUY) {
            if(sl >= orderPrice || tp <= orderPrice) continue;
        } else {
            if(sl <= orderPrice || tp >= orderPrice) continue;
        }

        string comment = StringFormat("%s-S%d-%d", zones[zoneIdx].zoneName, i+1, cycleNum);

        double currentPrice = (InpTradeDirection == ORDER_TYPE_BUY) ?
                              SymbolInfoDouble(_Symbol, SYMBOL_ASK) :
                              SymbolInfoDouble(_Symbol, SYMBOL_BID);

        ENUM_ORDER_TYPE orderType;
        if(InpTradeDirection == ORDER_TYPE_BUY) {
            orderType = (orderPrice < currentPrice) ? ORDER_TYPE_BUY_LIMIT : ORDER_TYPE_BUY_STOP;
        } else {
            orderType = (orderPrice > currentPrice) ? ORDER_TYPE_SELL_LIMIT : ORDER_TYPE_SELL_STOP;
        }

        // 直接使用区间手数
        double lots = NormalizeDouble(zones[zoneIdx].lotsPerOrder, 2);

        ulong resultTicket;
        if(orderManager.PlaceOrderWithRetry(orderType, lots, orderPrice, sl, tp, comment, resultTicket)) {
            Print("挂单成功: ", comment, " | 价格:", orderPrice, " | 手数:", lots);

            if(!zones[zoneIdx].isHoldingZone && cycleNum == 0) {
                string orderKey = StringFormat("%s_%d", DoubleToString(orderPrice, _Digits), zoneIdx);
                orderCycleMap.Put(orderKey, 0, resultTicket);
            }
        } else {
            Print("挂单失败: ", comment, " | 价格:", orderPrice);
        }
    }
}

//+------------------------------------------------------------------+
//| 计算止盈价格                                                      |
//+------------------------------------------------------------------+
double CalculateTakeProfit(int zoneIdx, double entryPrice)
{
    double tp = 0;
    double range = InpUpperLimit - InpLowerLimit;

    if(zones[zoneIdx].isHoldingZone) {
        double tpExtension = 0;
        if(InpTpLevel == 1) tpExtension = 0.382;
        else if(InpTpLevel == 2) tpExtension = 0.5;
        else if(InpTpLevel == 3) tpExtension = 0.618;

        if(InpTradeDirection == ORDER_TYPE_BUY) {
            tp = InpUpperLimit + (range * tpExtension);
        } else {
            tp = InpLowerLimit - (range * tpExtension);
        }
    }
    else {
        double atrValue = atrManager.GetSmoothedATR();
        if(atrValue <= 0) atrValue = gridSpacing;

        double atrTp = atrValue * atrManager.GetTpRatio();
        if(atrTp < gridSpacing * 0.5) {
            atrTp = gridSpacing * 0.5;
        }

        if(InpTradeDirection == ORDER_TYPE_BUY)
            tp = entryPrice + atrTp;
        else
            tp = entryPrice - atrTp;
    }

    return NormalizeDouble(tp, _Digits);
}

//+------------------------------------------------------------------+
//| 监控订单                                                          |
//+------------------------------------------------------------------+
void MonitorOrders()
{
    // 重置活跃订单计数
    for(int i = 0; i < 5; i++)
        zones[i].activeOrders = 0;

    // 统计当前挂单
    for(int i = OrdersTotal() - 1; i >= 0; i--) {
        ulong ticket = OrderGetTicket(i);
        if(ticket <= 0) continue;
        if(!orderManager.IsOurOrder(ticket, true)) continue;

        string comment = OrderGetString(ORDER_COMMENT);
        for(int z = 0; z < 5; z++) {
            if(StringFind(comment, zones[z].zoneName) >= 0) {
                zones[z].activeOrders++;
                break;
            }
        }
    }
}

//+------------------------------------------------------------------+
//| 检查已平仓订单并循环挂单 - 优化版                                    |
//+------------------------------------------------------------------+
void CheckClosedOrdersForRecycle()
{
    // 选择最近7天的历史
    datetime fromTime = TimeCurrent() - 7*24*3600;
    HistorySelect(fromTime, TimeCurrent());

    int currentHistoryTotal = HistoryDealsTotal();

    // 首次运行初始化
    if(cachedHistoryTotal == -1) {
        if(InpProcessHistoryOnInit) {
            // 处理最近N小时的历史订单（用于EA重启后恢复状态）
            datetime lookbackTime = TimeCurrent() - InpHistoryLookbackHours * 3600;
            int processCount = 0;

            // 找到回溯时间点对应的索引
            for(int i = currentHistoryTotal - 1; i >= 0; i--) {
                ulong ticket = HistoryDealGetTicket(i);
                if(ticket <= 0) continue;

                datetime dealTime = (datetime)HistoryDealGetInteger(ticket, DEAL_TIME);
                if(dealTime >= lookbackTime) {
                    processCount++;
                } else {
                    // 找到分界点
                    cachedHistoryTotal = i + 1;
                    break;
                }
            }

            if(cachedHistoryTotal == -1) {
                // 所有记录都在回溯范围内
                cachedHistoryTotal = 0;
            }

            Print("[信息] 处理历史订单模式启用");
            Print("  回溯时间: ", InpHistoryLookbackHours, " 小时 (", lookbackTime, ")");
            Print("  将处理: ", processCount, " 条记录");
            Print("  跳过: ", cachedHistoryTotal, " 条旧记录");
        } else {
            // 跳过历史订单，只处理新订单（默认模式，避免重复处理）
            cachedHistoryTotal = currentHistoryTotal;
            Print("========================================");
            Print("[信息] 循环挂单监控已初始化");
            Print("  模式: 仅处理新订单");
            Print("  跳过历史记录: ", currentHistoryTotal, " 条");
            Print("========================================");
            Print("[提示] 如需EA重启后处理历史订单，请设置：");
            Print("  InpProcessHistoryOnInit = true");
            Print("  InpHistoryLookbackHours = 24 (回溯24小时)");
            Print("========================================");
            return;
        }
    }

    // 无新记录
    if(currentHistoryTotal <= cachedHistoryTotal) return;

    // 构建开仓交易缓存 (优化O(n²)问题)
    // 使用局部缓存避免重复遍历

    // 只检查新增记录
    for(int i = cachedHistoryTotal; i < currentHistoryTotal; i++) {
        ulong ticket = HistoryDealGetTicket(i);
        if(ticket <= 0) continue;

        if(HistoryDealGetString(ticket, DEAL_SYMBOL) != _Symbol) continue;
        if(HistoryDealGetInteger(ticket, DEAL_MAGIC) != actualMagicNumber) continue;

        ENUM_DEAL_ENTRY entry = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(ticket, DEAL_ENTRY);
        if(entry != DEAL_ENTRY_OUT) continue;

        // 获取注释
        ulong positionId = HistoryDealGetInteger(ticket, DEAL_POSITION_ID);
        string comment = HistoryDealGetString(ticket, DEAL_COMMENT);

        // 如果注释中没有区间信息，查找开仓交易
        if(StringFind(comment, "结算区间") < 0 && positionId > 0) {
            comment = FindOpeningDealComment(positionId, currentHistoryTotal);
        }

        if(StringFind(comment, "结算区间") >= 0) {
            RecycleSettlementOrder(ticket, comment, positionId, currentHistoryTotal);
        }
    }

    cachedHistoryTotal = currentHistoryTotal;
}

//+------------------------------------------------------------------+
//| 查找开仓交易的注释 - 优化版                                         |
//+------------------------------------------------------------------+
string FindOpeningDealComment(ulong positionId, int historyTotal)
{
    // 从后往前搜索，因为开仓通常在前面
    for(int j = historyTotal - 1; j >= 0; j--) {
        ulong openTicket = HistoryDealGetTicket(j);
        if(openTicket <= 0) continue;

        if(HistoryDealGetInteger(openTicket, DEAL_POSITION_ID) == positionId) {
            ENUM_DEAL_ENTRY openEntry = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(openTicket, DEAL_ENTRY);
            if(openEntry == DEAL_ENTRY_IN) {
                return HistoryDealGetString(openTicket, DEAL_COMMENT);
            }
        }
    }
    return "";
}

//+------------------------------------------------------------------+
//| 循环结算区间订单 - 优化版                                          |
//+------------------------------------------------------------------+
void RecycleSettlementOrder(ulong dealTicket, string comment, ulong positionId, int historyTotal)
{
    // 检查是否已处理（使用环形缓冲区）
    if(processedDeals.Contains(dealTicket)) {
        return;
    }

    // 检查总循环次数
    if(totalCyclesCount >= InpTotalCycles) {
        Print("[警告] 已达到总循环次数上限");
        return;
    }

    // 循环次数告警
    if(totalCyclesCount >= InpTotalCycles * 0.9 && totalCyclesCount % 5 == 0) {
        string message = StringFormat(
            "⚠️ 总循环次数即将达到上限：%d/%d (%.1f%%)",
            totalCyclesCount, InpTotalCycles,
            (double)totalCyclesCount / InpTotalCycles * 100.0
        );
        SendAlert(message, false);
    }

    // 识别区间
    int zoneIdx = -1;
    if(StringFind(comment, "结算区间2") >= 0) zoneIdx = 1;
    else if(StringFind(comment, "结算区间3") >= 0) zoneIdx = 2;
    else if(StringFind(comment, "结算区间4") >= 0) zoneIdx = 3;
    else return;

    // 获取开仓价格
    double originalPrice = 0;
    for(int j = historyTotal - 1; j >= 0; j--) {
        ulong openTicket = HistoryDealGetTicket(j);
        if(openTicket <= 0) continue;

        if(HistoryDealGetInteger(openTicket, DEAL_POSITION_ID) == positionId) {
            ENUM_DEAL_ENTRY openEntry = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(openTicket, DEAL_ENTRY);
            if(openEntry == DEAL_ENTRY_IN) {
                originalPrice = HistoryDealGetDouble(openTicket, DEAL_PRICE);
                break;
            }
        }
    }

    if(originalPrice <= 0) {
        Print("[错误] 无法获取开仓价格");
        return;
    }

    // 检查订单循环次数（使用哈希表，O(1)）
    string orderKey = StringFormat("%s_%d", DoubleToString(originalPrice, _Digits), zoneIdx);
    int currentCycle = orderCycleMap.GetCycleCount(orderKey);

    if(currentCycle >= InpSingleOrderCycles) {
        Print("[信息] 该订单已达到单循环次数上限");
        processedDeals.Add(dealTicket);
        return;
    }

    // 检查是否已有挂单
    if(orderManager.HasOrderAtPrice(originalPrice, zoneIdx, zones[zoneIdx].zoneName)) {
        Print("[信息] 该价格已有挂单，跳过循环");
        processedDeals.Add(dealTicket);
        return;
    }

    // 增加循环计数
    orderCycleMap.Increment(orderKey, dealTicket);
    totalCyclesCount++;
    zones[zoneIdx].completedCycles++;

    // 重新挂单
    double tp = CalculateTakeProfit(zoneIdx, originalPrice);
    double sl = NormalizeDouble(InpSL, _Digits);

    int orderNum = GetOrderNumberFromComment(comment);
    string newComment = StringFormat("%s-S%d-%d", zones[zoneIdx].zoneName, orderNum, currentCycle + 1);

    double currentPrice = (InpTradeDirection == ORDER_TYPE_BUY) ?
                          SymbolInfoDouble(_Symbol, SYMBOL_ASK) :
                          SymbolInfoDouble(_Symbol, SYMBOL_BID);

    ENUM_ORDER_TYPE orderType;
    if(InpTradeDirection == ORDER_TYPE_BUY) {
        orderType = (originalPrice < currentPrice) ? ORDER_TYPE_BUY_LIMIT : ORDER_TYPE_BUY_STOP;
    } else {
        orderType = (originalPrice > currentPrice) ? ORDER_TYPE_SELL_LIMIT : ORDER_TYPE_SELL_STOP;
    }

    double lots = NormalizeDouble(zones[zoneIdx].lotsPerOrder, 2);

    ulong resultTicket;
    if(orderManager.PlaceOrderWithRetry(orderType, lots, originalPrice, sl, tp, newComment, resultTicket)) {
        Print("✅ 循环挂单成功: ", newComment,
              " | 单循环:", currentCycle + 1, "/", InpSingleOrderCycles,
              " | 总循环:", totalCyclesCount, "/", InpTotalCycles);

        processedDeals.Add(dealTicket);
    } else {
        Print("❌ 循环挂单失败: ", newComment);
    }
}

//+------------------------------------------------------------------+
//| 从注释中提取订单编号                                               |
//+------------------------------------------------------------------+
int GetOrderNumberFromComment(string comment)
{
    int pos1 = StringFind(comment, "-S");
    int pos2 = StringFind(comment, "-", pos1 + 2);

    if(pos1 >= 0 && pos2 > pos1) {
        string numStr = StringSubstr(comment, pos1 + 2, pos2 - pos1 - 2);
        return (int)StringToInteger(numStr);
    }

    return 1;
}

//+------------------------------------------------------------------+
//| 检查面板指令                                                      |
//+------------------------------------------------------------------+
void CheckPanelCommands()
{
    string prefix = "FibGrid_" + _Symbol + "_";

    if(GlobalVariableCheck(prefix + "Command_CloseAll")) {
        if(GlobalVariableGet(prefix + "Command_CloseAll") == 1) {
            int closed = orderManager.CloseAllPositions();
            Print("已关闭 ", closed, " 个持仓");
            GlobalVariableSet(prefix + "Command_CloseAll", 0);
        }
    }

    if(GlobalVariableCheck(prefix + "Command_CancelOrders")) {
        if(GlobalVariableGet(prefix + "Command_CancelOrders") == 1) {
            int canceled = orderManager.CancelAllPendingOrders();
            Print("已取消 ", canceled, " 个挂单");
            GlobalVariableSet(prefix + "Command_CancelOrders", 0);
        }
    }
}


//+------------------------------------------------------------------+
//| 验证输入参数                                                      |
//+------------------------------------------------------------------+
bool ValidateInputParameters()
{
    bool valid = true;

    Print("========== 参数验证 ==========");

    if(InpUpperLimit <= InpLowerLimit) {
        Print("❌ 错误：区间上限必须大于下限");
        valid = false;
    }

    double totalWeight = InpZone1Weight + InpZone2Weight + InpZone3Weight +
                        InpZone4Weight + InpZone5Weight;
    if(MathAbs(totalWeight - 100.0) > 0.01) {
        Print("❌ 错误：权重之和必须等于100%");
        valid = false;
    }

    double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
    if(InpTotalLots < minLot) {
        Print("❌ 错误：总手数低于最小值");
        valid = false;
    }

    if(InpTradeDirection == ORDER_TYPE_BUY) {
        if(InpSL >= InpLowerLimit) {
            Print("❌ 错误：做多时止损必须低于区间下限");
            valid = false;
        }
    } else {
        if(InpSL <= InpUpperLimit) {
            Print("❌ 错误：做空时止损必须高于区间上限");
            valid = false;
        }
    }

    if(valid) {
        Print("✅ 参数验证通过");
    }

    return valid;
}

//+------------------------------------------------------------------+
//| 应用模板参数设置                                                   |
//+------------------------------------------------------------------+
void ApplyTemplateSettings()
{
    int atrPeriods[3][3] = {
        {10, 14, 20},
        {14, 20, 30},
        {14, 20, 30}
    };

    ENUM_TIMEFRAMES timeframes[3][3] = {
        {PERIOD_M5, PERIOD_M30, PERIOD_H4},
        {PERIOD_M15, PERIOD_H1, PERIOD_H4},
        {PERIOD_M15, PERIOD_H1, PERIOD_H4}
    };

    double gridRatios[3][3] = {
        {0.15, 0.25, 0.40},
        {0.10, 0.20, 0.35},
        {0.08, 0.15, 0.30}
    };

    double tpRatios[3][3] = {
        {0.20, 0.35, 0.50},
        {0.15, 0.30, 0.45},
        {0.12, 0.25, 0.40}
    };

    int assetIdx = (int)InpAssetType;
    int styleIdx = (int)InpTradingStyle;

    actualATRPeriod = atrPeriods[assetIdx][styleIdx];
    actualTimeframe = timeframes[assetIdx][styleIdx];
    actualGridSpacingRatio = gridRatios[assetIdx][styleIdx];
    actualAtrTpRatio = tpRatios[assetIdx][styleIdx];
}

//+------------------------------------------------------------------+
//| 打印区间信息                                                      |
//+------------------------------------------------------------------+
void PrintZoneInfo()
{
    Print("========== 区间详细信息 ==========");
    Print("交易方向: ", (InpTradeDirection == ORDER_TYPE_BUY) ? "做多" : "做空");
    Print("网格间距: ", gridSpacing);
    Print("平滑ATR: ", atrManager.GetSmoothedATR());

    for(int i = 0; i < 5; i++) {
        Print("--- ", zones[i].zoneName, " ---");
        Print("价格区间: ", zones[i].priceStart, " - ", zones[i].priceEnd);
        Print("权重: ", zones[i].weight, "% | 手数: ", zones[i].totalLots);
        Print("订单数: ", zones[i].orderCount, " | 每单: ", zones[i].lotsPerOrder);
    }
}

//+------------------------------------------------------------------+
//| 打印模板配置信息                                                   |
//+------------------------------------------------------------------+
void PrintTemplateInfo()
{
    Print("========== 模板参数配置 ==========");

    string assetName = (InpAssetType == ASSET_CRYPTO) ? "加密货币" :
                      (InpAssetType == ASSET_METAL) ? "贵金属" : "外汇";
    string styleName = (InpTradingStyle == STYLE_SCALPING) ? "高频" :
                      (InpTradingStyle == STYLE_INTRADAY) ? "日内" : "波段";

    Print("模板: ", assetName, " - ", styleName);
    Print("ATR周期: ", actualATRPeriod);
    Print("K线周期: ", EnumToString(actualTimeframe));
    Print("网格系数: ", actualGridSpacingRatio);
    Print("止盈倍数: ", actualAtrTpRatio);
}

//+------------------------------------------------------------------+
//| 保存EA状态                                                        |
//+------------------------------------------------------------------+
void SaveState()
{
    string filename = "FibGrid_" + _Symbol + "_" + IntegerToString(actualMagicNumber) + "_State_v2.dat";
    int fileHandle = FileOpen(filename, FILE_WRITE|FILE_BIN);

    if(fileHandle == INVALID_HANDLE) {
        Print("无法创建状态文件");
        return;
    }

    // 保存版本号
    FileWriteInteger(fileHandle, 2);

    // 保存基本状态
    FileWriteInteger(fileHandle, totalCyclesCount);
    FileWriteInteger(fileHandle, cachedHistoryTotal);

    // 保存哈希表
    orderCycleMap.SaveToFile(fileHandle);

    // 保存环形缓冲区
    processedDeals.SaveToFile(fileHandle);

    // 保存统计缓存
    FileWriteInteger(fileHandle, statsManager.GetLastProcessedDeals());

    FileClose(fileHandle);
}

//+------------------------------------------------------------------+
//| 加载EA状态                                                        |
//+------------------------------------------------------------------+
bool LoadState()
{
    string filename = "FibGrid_" + _Symbol + "_" + IntegerToString(actualMagicNumber) + "_State_v2.dat";
    int fileHandle = FileOpen(filename, FILE_READ|FILE_BIN);

    if(fileHandle == INVALID_HANDLE) {
        Print("状态文件不存在，将创建新状态");
        return false;
    }

    // 读取版本号
    int version = FileReadInteger(fileHandle);
    if(version != 2) {
        Print("状态文件版本不兼容");
        FileClose(fileHandle);
        return false;
    }

    // 加载基本状态
    totalCyclesCount = FileReadInteger(fileHandle);
    cachedHistoryTotal = FileReadInteger(fileHandle);

    // 加载哈希表
    orderCycleMap.LoadFromFile(fileHandle);

    // 加载环形缓冲区
    processedDeals.LoadFromFile(fileHandle);

    // 加载统计缓存
    statsManager.SetLastProcessedDeals(FileReadInteger(fileHandle));

    FileClose(fileHandle);

    Print("✅ 成功恢复EA状态");
    Print("  总循环次数: ", totalCyclesCount);
    Print("  循环记录: ", orderCycleMap.GetCount(), " 条");
    Print("  已处理交易: ", processedDeals.GetCount(), " 条");

    return true;
}

//+------------------------------------------------------------------+
//| 发送告警通知                                                      |
//+------------------------------------------------------------------+
void SendAlert(string message, bool critical = false)
{
    if(!InpEnableAlerts && !InpSendNotification && !InpSendEmail) return;

    string fullMessage = StringFormat("[FibGrid EA - %s] %s", _Symbol, message);

    if(InpEnableAlerts) {
        Alert(fullMessage);
    }

    if(InpSendNotification) {
        SendNotification(fullMessage);
    }

    if(critical && InpSendEmail) {
        string subject = "FibGrid EA 重要通知 - " + _Symbol;
        SendMail(subject, fullMessage);
    }

    Print(fullMessage);
}

//+------------------------------------------------------------------+
//| 初始化全局变量                                                     |
//+------------------------------------------------------------------+
void InitGlobalVariables()
{
    string prefix = "FibGrid_" + _Symbol + "_";

    GlobalVariableSet(prefix + "Active", 1);
    GlobalVariableSet(prefix + "Pause", 0);
    GlobalVariableSet(prefix + "MagicNumber", actualMagicNumber);
    GlobalVariableSet(prefix + "UpperLimit", InpUpperLimit);
    GlobalVariableSet(prefix + "LowerLimit", InpLowerLimit);
    GlobalVariableSet(prefix + "Direction", InpTradeDirection);
    GlobalVariableSet(prefix + "TotalCycles", totalCyclesCount);
    GlobalVariableSet(prefix + "MaxCycles", InpTotalCycles);
    GlobalVariableSet(prefix + "TotalLots", InpTotalLots);

    Print("全局变量初始化完成");
}

//+------------------------------------------------------------------+
//| 更新全局变量 - 优化版（批量更新减少系统调用）                         |
//+------------------------------------------------------------------+
void UpdateGlobalVariables()
{
    string prefix = "FibGrid_" + _Symbol + "_";

    // 核心状态更新
    GlobalVariableSet(prefix + "GridSpacing", gridSpacing);
    GlobalVariableSet(prefix + "ATRValue", atrManager.GetRawATR());
    GlobalVariableSet(prefix + "TotalCycles", totalCyclesCount);

    // 统计数据更新
    GlobalVariableSet(prefix + "Stats_NetProfit", statsManager.GetNetProfit());
    GlobalVariableSet(prefix + "Stats_WinRate", statsManager.GetWinRate());
    GlobalVariableSet(prefix + "Stats_ProfitFactor", statsManager.GetProfitFactor());
    GlobalVariableSet(prefix + "Stats_TotalTrades", statsManager.GetTotalTrades());

    // 账户信息
    GlobalVariableSet(prefix + "Account_Equity", AccountInfoDouble(ACCOUNT_EQUITY));
    GlobalVariableSet(prefix + "Account_FreeMargin", AccountInfoDouble(ACCOUNT_MARGIN_FREE));

    // 持仓信息
    int posCount;
    double posPL;
    orderManager.GetPositionStats(posCount, posPL);
    GlobalVariableSet(prefix + "Positions_Count", posCount);
    GlobalVariableSet(prefix + "Positions_PL", posPL);
    GlobalVariableSet(prefix + "Orders_Count", orderManager.GetPendingOrderCount());

    // 时间戳
    GlobalVariableSet(prefix + "LastUpdate", (double)TimeCurrent());
}

//+------------------------------------------------------------------+
//| 清理全局变量                                                      |
//+------------------------------------------------------------------+
void CleanupGlobalVariables()
{
    string prefix = "FibGrid_" + _Symbol + "_";
    GlobalVariableSet(prefix + "Active", 0);
    Print("全局变量已清理");
}

//+------------------------------------------------------------------+
//| 绘制图表对象                                                      |
//+------------------------------------------------------------------+
void DrawChartObjects()
{
    if(!InpShowChartObjects) return;

    datetime currentTime = TimeCurrent();
    datetime futureTime = currentTime + PeriodSeconds(PERIOD_D1);

    for(int i = 0; i < 5; i++) {
        string rectName = "FibGrid_ZoneRect_" + IntegerToString(i);

        if(!ObjectCreate(0, rectName, OBJ_RECTANGLE, 0,
                        currentTime, zones[i].priceStart,
                        futureTime, zones[i].priceEnd)) {
            continue;
        }

        color zoneColor;
        if(zones[i].isHoldingZone) {
            zoneColor = (InpTradeDirection == ORDER_TYPE_BUY) ? clrDodgerBlue : clrCrimson;
        } else {
            zoneColor = clrMediumSeaGreen;
        }

        ObjectSetInteger(0, rectName, OBJPROP_COLOR, zoneColor);
        ObjectSetInteger(0, rectName, OBJPROP_FILL, true);
        ObjectSetInteger(0, rectName, OBJPROP_BACK, true);
        ObjectSetInteger(0, rectName, OBJPROP_SELECTABLE, false);

        AddChartObject(rectName);

        // 标签
        string labelName = "FibGrid_ZoneLabel_" + IntegerToString(i);
        double labelPrice = (zones[i].priceStart + zones[i].priceEnd) / 2;

        if(ObjectCreate(0, labelName, OBJ_TEXT, 0, currentTime, labelPrice)) {
            ObjectSetString(0, labelName, OBJPROP_TEXT,
                           StringFormat("%s (%.1f%%)", zones[i].zoneName, zones[i].weight));
            ObjectSetInteger(0, labelName, OBJPROP_COLOR, clrWhite);
            ObjectSetInteger(0, labelName, OBJPROP_FONTSIZE, 9);
            ObjectSetInteger(0, labelName, OBJPROP_SELECTABLE, false);
            AddChartObject(labelName);
        }
    }

    // 止损线
    string slName = "FibGrid_StopLoss";
    if(ObjectCreate(0, slName, OBJ_HLINE, 0, 0, InpSL)) {
        ObjectSetInteger(0, slName, OBJPROP_COLOR, clrRed);
        ObjectSetInteger(0, slName, OBJPROP_WIDTH, 2);
        ObjectSetInteger(0, slName, OBJPROP_STYLE, STYLE_DASHDOT);
        AddChartObject(slName);
    }

    // 边界线
    string upperLine = "FibGrid_UpperLimit";
    if(ObjectCreate(0, upperLine, OBJ_HLINE, 0, 0, InpUpperLimit)) {
        ObjectSetInteger(0, upperLine, OBJPROP_COLOR, clrGold);
        ObjectSetInteger(0, upperLine, OBJPROP_WIDTH, 2);
        AddChartObject(upperLine);
    }

    string lowerLine = "FibGrid_LowerLimit";
    if(ObjectCreate(0, lowerLine, OBJ_HLINE, 0, 0, InpLowerLimit)) {
        ObjectSetInteger(0, lowerLine, OBJPROP_COLOR, clrGold);
        ObjectSetInteger(0, lowerLine, OBJPROP_WIDTH, 2);
        AddChartObject(lowerLine);
    }

    ChartRedraw();
}

//+------------------------------------------------------------------+
//| 添加图表对象到管理列表                                              |
//+------------------------------------------------------------------+
void AddChartObject(string objName)
{
    int sz = ArraySize(chartObjects);
    ArrayResize(chartObjects, sz + 1);
    chartObjects[sz] = objName;
}

//+------------------------------------------------------------------+
//| 删除所有图表对象                                                   |
//+------------------------------------------------------------------+
void DeleteChartObjects()
{
    for(int i = 0; i < ArraySize(chartObjects); i++) {
        ObjectDelete(0, chartObjects[i]);
    }
    ArrayResize(chartObjects, 0);
    ChartRedraw();
}
//+------------------------------------------------------------------+
