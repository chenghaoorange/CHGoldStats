local _, ns = ...
local DS = type(ns) == "table" and ns or _G.CHGoldStats
if type(DS) ~= "table" then
  return
end

-- 允许测试通过 DS.forceLocale 覆盖客户端语言；默认跟随 GetLocale()
function DS.LocaleMode()
  local loc = DS.forceLocale
  if not loc and type(GetLocale) == "function" then
    loc = GetLocale()
  end
  if loc == "zhTW" then
    return "zhTW"
  elseif loc ~= nil and loc ~= "zhCN" then
    return "enUS"
  end
  return "zhCN"
end

function DS.IsEnglish()
  return DS.LocaleMode() == "enUS"
end

function DS.IsTraditional()
  return DS.LocaleMode() == "zhTW"
end

-- 繁体中文（zhTW）台服惯用词组优先替换（避免单字逐一替换失真）
local TW_PHRASES = {
  { "拍卖行", "拍賣場" },
  { "邮箱", "信箱" },
  { "账号", "帳號" },
  { "设置", "設定" },
  { "掉线", "斷線" },
  { "登录", "登入" },
  { "重登", "重新登入" },
  { "小退", "登出" },
  { "浮动窗口", "浮動視窗" },
  { "窗口", "視窗" },
  { "鼠标", "滑鼠" },
  { "按钮", "按鈕" },
  { "之后", "之後" },
  { "以后", "以後" },
  { "最后", "最後" },
  { "然后", "然後" },
  { "副本里", "副本裡" },
  { "这里", "這裡" },
  { "哪里", "哪裡" },
  { "里面", "裡面" },
  { "奥术水晶", "奧術水晶" },
  { "大块魔光碎片", "大塊魔光碎片" },
  { "服务器", "伺服器" },
}

-- 覆盖插件界面与提示中使用的简体汉字 -> 繁体中文（zhTW）
local TW_CHARS = {
  ["账"] = "帳", ["银"] = "銀", ["铜"] = "銅", ["归"] = "歸", ["档"] = "檔",
  ["条"] = "條", ["历"] = "歷", ["细"] = "細", ["价"] = "價", ["载"] = "載",
  ["更"] = "更", ["卖"] = "賣", ["数"] = "數", ["据"] = "據", ["过"] = "過",
  ["请"] = "請", ["扫"] = "掃", ["准"] = "準", ["确"] = "確", ["欢"] = "歡",
  ["点"] = "點", ["击"] = "擊", ["图"] = "圖", ["币"] = "幣", ["钮"] = "鈕",
  ["开"] = "開", ["键"] = "鍵", ["驻"] = "駐", ["换"] = "換", ["时"] = "時",
  ["与"] = "與", ["显"] = "顯", ["项"] = "項", ["输"] = "輸", ["进"] = "進",
  ["游"] = "遊", ["戏"] = "戲", ["经"] = "經", ["从"] = "從", ["这"] = "這",
  ["计"] = "計", ["没"] = "沒", ["处"] = "處", ["并"] = "並", ["继"] = "繼",
  ["续"] = "續", ["统"] = "統", ["复"] = "複", ["区"] = "區", ["结"] = "結",
  ["参"] = "參", ["个"] = "個", ["现"] = "現", ["买"] = "買", ["务"] = "務",
  ["邮"] = "郵", ["装"] = "裝", ["备"] = "備", ["购"] = "購", ["学"] = "學",
  ["习"] = "習", ["飞"] = "飛", ["线"] = "線", ["费"] = "費", ["制"] = "製",
  ["竞"] = "競", ["给"] = "給", ["笔"] = "筆", ["周"] = "週", ["号"] = "號",
  ["当"] = "當", ["总"] = "總", ["无"] = "無", ["净"] = "淨", ["余"] = "餘",
  ["构"] = "構", ["赚"] = "賺", ["贬"] = "貶", ["库"] = "庫", ["来"] = "來",
  ["关"] = "關", ["闭"] = "閉", ["仅"] = "僅", ["实"] = "實", ["检"] = "檢",
  ["测"] = "測", ["还"] = "還", ["钱"] = "錢", ["几"] = "幾", ["样"] = "樣",
  ["领"] = "領", ["杀"] = "殺", ["间"] = "間", ["规"] = "規", ["则"] = "則",
  ["钟"] = "鐘", ["预"] = "預", ["应"] = "應", ["该"] = "該", ["际"] = "際",
  ["哪"] = "哪", ["后"] = "後", ["隐"] = "隱", ["认"] = "認", ["带"] = "帶",
  ["轮"] = "輪", ["词"] = "詞", ["将"] = "將", ["缩"] = "縮", ["为"] = "為",
  ["栏"] = "欄", ["报"] = "報", ["团"] = "團", ["队"] = "隊", ["么"] = "麼",
  ["东"] = "東", ["单"] = "單", ["页"] = "頁", ["签"] = "籤", ["识"] = "識",
  ["会"] = "會", ["丢"] = "丟", ["弃"] = "棄", ["台"] = "臺", ["发"] = "發",
  ["销"] = "銷", ["称"] = "稱", ["恢"] = "恢", ["设"] = "設", ["变"] = "變",
  ["类"] = "類", ["对"] = "對", ["亏"] = "虧", ["种"] = "種", ["标"] = "標",
  ["题"] = "題", ["获"] = "獲", ["览"] = "覽", ["约"] = "約", ["资"] = "資",
  ["产"] = "產", ["锁"] = "鎖", ["视"] = "視", ["诊"] = "診", ["断"] = "斷",
  ["观"] = "觀", ["户"] = "戶", ["删"] = "刪", ["综"] = "綜", ["损"] = "損",
  ["冻"] = "凍", ["战"] = "戰", ["选"] = "選", ["怀"] = "懷", ["旧"] = "舊",
  ["严"] = "嚴", ["启"] = "啟", ["优"] = "優", ["读"] = "讀", ["阈"] = "閾",
  ["离"] = "離", ["险"] = "險", ["连"] = "連", ["两"] = "兩", ["误"] = "誤",
  ["动"] = "動", ["筛"] = "篩", ["减"] = "減", ["监"] = "監", ["稳"] = "穩",
  ["调"] = "調", ["详"] = "詳", ["趋"] = "趨", ["势"] = "勢", ["较"] = "較",
  ["响"] = "響", ["顶"] = "頂", ["导"] = "導", ["纯"] = "純", ["录"] = "錄",
  ["错"] = "錯", ["杂"] = "雜", ["术"] = "術", ["块"] = "塊", ["药"] = "藥",
  ["剂"] = "劑", ["护"] = "護", ["铁"] = "鐵", ["锭"] = "錠", ["矿"] = "礦",
  ["丝"] = "絲", ["红"] = "紅", ["绿"] = "綠", ["蓝"] = "藍", ["黄"] = "黃",
  ["风"] = "風", ["奥"] = "奧", ["龙"] = "龍", ["圣"] = "聖", ["灵"] = "靈",
  ["恶"] = "惡", ["绑"] = "綁", ["极"] = "極", ["级"] = "級", ["满"] = "滿",
  ["补"] = "補", ["积"] = "積", ["齐"] = "齊", ["体"] = "體", ["验"] = "驗",
  ["帮"] = "幫", ["说"] = "說", ["话"] = "話", ["写"] = "寫", ["见"] = "見",
  ["听"] = "聽", ["里"] = "裡", ["边"] = "邊", ["长"] = "長", ["宽"] = "寬",
  ["轻"] = "輕", ["刚"] = "剛", ["别"] = "別", ["们"] = "們", ["谁"] = "誰",
  ["坏"] = "壞", ["强"] = "強", ["贵"] = "貴", ["贱"] = "賤", ["涨"] = "漲",
  ["门"] = "門", ["槛"] = "檻", ["阀"] = "閥", ["组"] = "組", ["敌"] = "敵",
  ["盘"] = "盤", ["注"] = "註", ["释"] = "釋", ["警"] = "警",
  ["汇"] = "彙", ["凭"] = "憑", ["证"] = "證", ["档"] = "檔", ["还"] = "還",
  ["滤"] = "濾", ["择"] = "擇", ["于"] = "於", ["够"] = "夠", ["剩"] = "剩",
  ["润"] = "潤", ["赔"] = "賠", ["税"] = "稅", ["财"] = "財", ["货"] = "貨",
  ["仓"] = "倉", ["饰"] = "飾", ["饮"] = "飲", ["轴"] = "軸", ["纸"] = "紙",
  ["专"] = "專", ["业"] = "業", ["锻"] = "鍛", ["炼"] = "煉", ["缝"] = "縫",
  ["剥"] = "剝", ["采"] = "採", ["钓"] = "釣", ["鱼"] = "魚", ["饪"] = "飪",
  ["骑"] = "騎", ["师"] = "師", ["奖"] = "獎", ["励"] = "勵", ["声"] = "聲",
  ["荣"] = "榮", ["誉"] = "譽", ["场"] = "場", ["头"] = "頭", ["尸"] = "屍",
  ["退"] = "退", ["暂"] = "暫", ["须"] = "須", ["却"] = "卻", ["着"] = "著",
  ["吗"] = "嗎", ["触"] = "觸", ["签"] = "籤",
}

local function TranslateTraditional(s)
  local out = s
  for _, pair in ipairs(TW_PHRASES) do
    if out:find(pair[1], 1, true) then
      out = out:gsub(pair[1]:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"), pair[2])
    end
  end
  local res, i, len = {}, 1, #out
  while i <= len do
    local b = out:byte(i)
    if b < 0x80 then
      res[#res + 1] = out:sub(i, i)
      i = i + 1
    else
      local n = (b >= 0xF0 and 4) or (b >= 0xE0 and 3) or (b >= 0xC0 and 2) or 1
      local ch = out:sub(i, i + n - 1)
      res[#res + 1] = TW_CHARS[ch] or ch
      i = i + n
    end
  end
  return table.concat(res)
end

-- 精确短语字典（键为简体中文原文，值为简洁英文，确保不超出按钮/表头宽度）
local EXACT = {
  -- 标题与主窗口按钮
  ["CH 收支账本"] = "CH GoldStats",
  ["CH 收支账本 · 设置"] = "CH GoldStats · Settings",
  ["CH 收支账本 · 今日未卖出物品明细"] = "CH GoldStats · Unsold Loot",
  ["CH账本:"] = "CHGS:",
  ["设置"] = "Settings",
  ["插件设置"] = "Addon Settings",
  ["可视化调整爆本规则、高价值阈值、提醒与面板位置"] = "Configure lockout rules, valuable loot threshold, alerts & HUD",
  ["上一页"] = "Prev",
  ["下一页"] = "Next",
  ["当前角色"] = "This Char",
  ["全部角色"] = "All Chars",
  ["导出战报"] = "Export",
  ["净值趋势"] = "Net Worth",
  ["近7天"] = "7 Days",
  ["近30天"] = "30 Days",
  ["每日上线/下线自动记录快照"] = "Auto snapshot on login & logout",
  ["归档清理"] = "Archive",
  ["存档瘦身：压缩 90 天前零散明细（保留高价值）"] = "Archive old records >90d (keep valuables)",
  ["排序：总金额"] = "Sort: Amount",
  ["排序：时间"] = "Sort: Time",
  ["银行资产"] = "Bank Assets",
  ["资产监控"] = "Assets",
  ["配方利润"] = "Craft Profit",
  ["效率排行"] = "GPH Rank",
  ["周期统计"] = "Periods",
  ["仅看盈利"] = "Profit Only",
  ["全部配方"] = "All Recipes",
  ["仅已会"] = "Known Only",
  ["当前专业"] = "This Prof",
  ["本专业"] = "This Prof",
  ["全专业"] = "All Profs",
  ["统计总价值"] = "Scan Bag/Bank",
  ["扫描 %d/%d"] = "Scan %d/%d",
  ["CH账本 · 轻量物价扫描"] = "CHGoldStats · Quick AH Scan",
  ["内置扫描"] = "Built-in Scan",
  ["团本记录"] = "Raid Loot",
  ["设置 G 团入手价格"] = "Set Raid Loot Price",
  ["入手价格"] = "Paid",
  ["来源/对象"] = "Source/Partner",
  ["点击设置"] = "Click to set",
  ["清空价格"] = "Clear",
  ["团本"] = "Raid",
  ["获得物品"] = "Looted Item",
  ["全部已会"] = "All Known",
  ["全部"] = "All",
  ["搜索物品..."] = "Search item...",
  ["搜索配方..."] = "Search recipe...",
  ["查看完整利润榜"] = "Full Profit List",
  ["CH账本 · 高利配方 Top 5"] = "CHGS · Top 5 Crafts",
  ["CH账本 库存："] = "CHGS Stock:",
  ["CH账本 制造："] = "CHGS Craft:",
  ["CH账本 均价："] = "CHGS AvgBuy:",
  ["支持今日 / 本周 / 本月纯文本战报，Ctrl+C 一键复制"] = "Export Daily / Weekly / Monthly plain-text report",
  ["切换角色视角"] = "Switch Character Scope",
  ["在“当前角色”和“全部角色（全账号）”之间切换"] = "Toggle between current character and all characters",
  ["影响顶部今日概览、按天/周/月、收支明细与战报导出"] = "Affects top summary, periods, ledgers & report export",
  ["按类别筛选明细"] = "Filter by Category",
  ["在收入明细或花费明细页签下点击切换类别"] = "Click to cycle categories under Income or Expenses tab",
  ["爆本规则预设"] = "Lockout Presets",
  ["点击依次切换：5次/60分 → 10次/60分 → 3次/60分 → 1次/60分"] = "Click to cycle: 5/60m -> 10/60m -> 3/60m -> 1/60m",
  ["更多设置请点右上角「设置」"] = "More options in Settings (top-right)",

  -- 顶部状态区与面板模式
  ["爆本计时"] = "Lockout Timer",
  ["历史记录"] = "History",
  ["按副本"] = "Dungeons",
  ["按天"] = "Daily",
  ["按周"] = "Weekly",
  ["按月"] = "Monthly",
  ["收入明细"] = "Income",
  ["花费明细"] = "Expenses",
  ["玩家交易"] = "Trades",
  ["高价值掉落"] = "Valuables",
  ["拍卖行买卖"] = "Auctions",
  ["野外Farm"] = "Farm",
  ["常驻"] = "Always",
  ["只在副本里"] = "In Instance",
  ["隐藏"] = "Hidden",

  -- 表头
  ["时间"] = "Time",
  ["副本"] = "Dungeon",
  ["用时"] = "Duration",
  ["收入"] = "Income",
  ["拾取参考"] = "Loot Est.",
  ["首领"] = "Boss",
  ["次数"] = "Runs",
  ["平均用时"] = "Avg Time",
  ["最快"] = "Best",
  ["每小时"] = "Per Hour",
  ["时段"] = "Period",
  ["日期"] = "Date",
  ["周（周一起）"] = "Week (Mon)",
  ["月份"] = "Month",
  ["类别"] = "Category",
  ["明细"] = "Details",
  ["花费"] = "Expense",
  ["对象"] = "Target",
  ["交易物品"] = "Items",
  ["收支"] = "Net",
  ["物品"] = "Item",
  ["数量"] = "Qty",
  ["参考价"] = "Est. Value",
  ["已卖"] = "Sold",
  ["成本"] = "Cost",
  ["拍卖实收"] = "AH Net",
  ["盈亏差价"] = "Profit",
  ["待售库存"] = "Stock",
  ["区域"] = "Zone",
  ["直接金币"] = "Raw Gold",
  ["倒计时"] = "Cooldown",
  ["几点能进"] = "Available At",

  -- 分类标签与估价来源
  ["拍卖行买卖"] = "Auction",
  ["玩家交易"] = "Trade",
  ["商人卖店"] = "Vendor",
  ["任务金币"] = "Quest",
  ["拾取金币"] = "Loot",
  ["邮箱收款"] = "Mail",
  ["修理装备"] = "Repair",
  ["商人购买"] = "Merchant",
  ["拍卖行"] = "Auction",
  ["邮箱"] = "Mail",
  ["学习技能"] = "Trainer",
  ["飞行路线"] = "Flight",
  ["技能"] = "Train",
  ["飞行"] = "Flight",
  ["其他花费"] = "Other",
  ["手动价"] = "Manual",
  ["TSM"] = "TSM",
  ["商人"] = "Vendor",
  ["紫装"] = "Epic",
  ["估价"] = "Est.",

  -- HUD 与悬停
  ["背包净变"] = "Bag Net",
  ["预计总收益"] = "Est. Profit",
  ["今日收入"] = "Today In",
  ["今日花费"] = "Today Out",
  ["本周收入"] = "Week In",
  ["本周花费"] = "Week Out",
  ["本月收入"] = "Month In",
  ["本月花费"] = "Month Out",
  ["累计收入"] = "Total In",
  ["累计花费"] = "Total Out",
  ["卖店/修装"] = "Vendor/Rep",
  ["本次用时"] = "Run Time",
  ["今日用时"] = "Today Time",
  ["本周用时"] = "Week Time",
  ["本月用时"] = "Month Time",
  ["累计用时"] = "Total Time",
  ["首领数"] = "Bosses",
  ["获取物品"] = "Items",
  ["今日收支速览"] = "Today Gold Summary",
  ["今日收支明细"] = "Today Gold Breakdown",
  ["今日全账号收支明细"] = "Today Account-wide Breakdown",
  ["最近花费："] = "Recent Expenses:",
  ["暂无未卖出物品（预计收益 = 净余）"] = "No unsold items (Est. Profit = Net)",
  ["暂无未卖出物品（全部已变现或已核销）"] = "No unsold items",
  ["左键点击此栏可管理 / 核销未卖出物品"] = "Left-click to manage / clear unsold items",
  ["正在进行"] = "Active",
  ["已结束"] = "Ended",
  ["可进"] = "Ready",
  ["还剩"] = "Left",

  -- 设置面板 & 未卖出弹窗
  ["爆本规则（几分钟内最多进几次）："] = "Lockout Rule (max runs per window):",
  ["无限/怀旧 5次/60分"] = "Classic 5/60m",
  ["正式服 10次/60分"] = "Retail 10/60m",
  ["严格 1次/60分"] = "Strict 1/60m",
  ["副本自动重置时长："] = "Auto-reset Duration:",
  ["15分钟"] = "15 min",
  ["30分钟"] = "30 min",
  ["60分钟"] = "60 min",
  ["统计与提醒开关"] = "Tracking & Alerts",
  ["拾取估价来源"] = "Loot Valuation Source",
  ["紫装默认收录"] = "Auto-include Epics",
  ["开启后，所有紫色及以上品质掉落均自动记入「高价值掉落」，不受金币阈值限制"] = "Automatically log Epic+ drops into Valuables regardless of gold threshold",
  ["自动切换统计周期"] = "Auto Switch Scope",
  ["开启后：进入副本自动切换为「本次」，离开副本自动切换为「今日」"] = "Switch HUD to 'This Run' inside dungeons and 'Today' outside",
  ["高价值掉落阈值："] = "Valuable Drop Threshold:",
  ["30金"] = "30g",
  ["50金"] = "50g",
  ["100金"] = "100g",
  ["200金"] = "200g",
  ["面板外观与位置"] = "HUD Appearance & Position",
  ["重置面板位置"] = "Reset HUD Pos",
  ["危险操作：清空当前角色全部历史与台账"] = "Danger: Clear all history & ledger for this character",
  ["清空历史"] = "Clear Data",
  ["再点一次确认"] = "Click Again!",
  ["清空当前角色数据"] = "Clear Character Data",
  ["清空副本记录、爆本计时、高价值掉落与花费明细"] = "Clears runs, lockouts, valuables & expenses",
  ["需在 6 秒内连续点击两次确认，防止误删"] = "Click twice within 6s to confirm",
  ["核销"] = "Clear",
  ["忽略"] = "Ignore",
  ["恢复已忽略"] = "Restore Ignored",
  ["「核销」标记为已卖/自用（扣减今日预估）；「忽略」永久不计入预期"] = "'Clear' marks sold/used today; 'Ignore' excludes permanently",
  ["全选复制"] = "Select All",
  ["收支战报导出"] = "Export Gold Report",
  ["CH 收支账本 · 银行资产与物价监控"] = "CH GoldStats · Bank & Materials",
  ["银行资产 / 材料"] = "Bank / Materials",
  ["银行资产与材料监控"] = "Bank & Materials Monitor",
  ["银行资产与材料总值"] = "Bank & Materials Value",
  ["银行高价值物品库存："] = "Bank High-Value Stock:",
  ["点击打开银行物价与库存监控面板"] = "Click to open Bank & Price Monitor",
  ["银行库存"] = "Bank Stock",
  ["单价"] = "Unit",
  ["波动"] = "Change",
  ["总值"] = "Total",
  ["平稳"] = "Stable",
  ["重设"] = "Reset",
  ["重设全部基准"] = "Reset All Baselines",
  ["暂无银行库存记录（打开一次银行后自动扫描同步）"] = "No bank snapshot yet (open Bank once to scan)",
  ["筛选：全部高价/材料"] = "Filter: All",
  ["筛选：仅大幅波动"] = "Filter: Alerts",
  ["筛选：仅材料"] = "Filter: Materials",
  ["CH账本 银行库存："] = "CHGS Bank Stock:",
  ["CH账本 库存："] = "CHGS Stock:",
  ["总价值"] = "Total Value",
  ["CH 收支账本 · 银行/邮箱资产与物价监控"] = "CH GoldStats · Bank & Mail",
  ["银行/邮箱资产与材料监控"] = "Bank & Mail Monitor",
  ["银行 / 背包 / 邮箱资产总值"] = "Bank / Bag / Mail Assets",
  ["库存(银/邮)"] = "Stock(B/M)",
  ["筛选：仅波动"] = "Filter: Alerts",
  ["暂无银行/邮箱库存记录（打开一次银行或邮箱后自动扫描同步）"] = "No bank/mail snapshot yet (open Bank or Mail once)",
  ["全账号总资产（点击查看详情）"] = "Account Total Assets (Click for Details)",
  ["全账号总资产"] = "Account Total Assets",
  ["全账号所有物品与金币总价值"] = "Account-wide Items & Gold Total Value",
  ["点击查看详细物品清单与物价波动"] = "Click to view detailed item list & price alerts",
}

-- 词组级替换（按长到短顺序匹配）
local PHRASES = {
  { "团队本计入爆本：", "Count Raids in Lockout: " },
  { "拾取按拍卖行价：", "Use AH Prices: " },
  { "爆本解除提示音：", "Lockout Ready Sound: " },
  { "打完聊天栏播报：", "Chat Summary on Exit: " },
  { "紫装默认高价值：", "Epic Auto-Valuable: " },
  { "进出本自动切换：", "Auto Scope Switch: " },
  { "锁定位置：", "Lock HUD: " },
  { "已锁定", "Locked" },
  { "可拖动", "Unlocked" },
  { "今日全账号", "Today (All)" },
  { "今日", "Today" },
  { "收入来源：", "Sources: " },
  { "收入：", "In: " },
  { "花费：", "Out: " },
  { "收入 ", "In " },
  { "花费 ", "Out " },
  { "预计总收益", "Est. Profit" },
  { "预计收益", "Est. Profit" },
  { "未卖店/待售物品预估：", "Unsold/Pending Est.: " },
  { "未卖店/待售物品", "Unsold/Pending Items" },
  { "未卖出物品", "Unsold Items" },
  { "未卖出约", "Unsold ~" },
  { "合计预估", "Total Est." },
  { "净余", "Net" },
  { "收入来源：", "Sources: " },
  { "面板：", "HUD: " },
  { "筛选：", "Filter: " },
  { "全部", "All" },
  { "高价值掉落", "Valuables" },
  { "拾取参考", "Loot Est." },
  { "拾取", "Loot" },
  { "任务", "Quest" },
  { "卖店/修装", "Vendor/Rep" },
  { "卖店", "Vendor" },
  { "邮件/AH", "Mail/AH" },
  { "修理装备", "Repair" },
  { "购买 ", "Buy " },
  { "回购 ", "Buyback " },
  { "拍卖行购买 ", "AH Buy " },
  { "拍卖行上架 ", "AH Post " },
  { "拍卖行售出 ", "AH Sold " },
  { "收到邮件：", "Mail from: " },
  { "邮箱收款", "Mail Gold" },
  { "与 ", "Trade with " },
  { " 交易收入", " (In)" },
  { " 交易支出", " (Out)" },
  { "玩家交易收入", "Player Trade (In)" },
  { "玩家交易支出", "Player Trade (Out)" },
  { "单价 ", "Unit " },
  { "首领", "Boss" },
  { "上一次 ", "Last: " },
  { "银行材料：", "Bank Mats: " },
  { "背包材料：", "Bag Mats: " },
  { "邮箱材料：", "Mail Mats: " },
  { "材料合计：", "All Mats: " },
  { "银行+邮箱物品：", "Stored Items: " },
  { "总价值(含现金)：", "Total Assets: " },
  { "监控阈值：>= ", "Threshold: >= " },
  { "未扫描（打开银行/邮箱自动记录）", "Not scanned (open Bank/Mail)" },
  { "银行总资产：", "Bank Total: " },
  { "银行全部物品：", "Bank All: " },
  { "材料总值 ", "Mats " },
  { "监控阈值：单价 >= ", "Threshold: Unit >= " },
  { "波动 >= ±", "Change >= ±" },
  { "上次扫描：", "Scanned: " },
  { "未扫描（打开银行自动记录）", "Not scanned (open Bank)" },
  { "阈值：", "Min: " },
  { "[银行物价]", "[Bank Alert]" },
  { "大幅升值", "Surged" },
  { "大幅贬值", "Dropped" },
  { "暂无数据", "No data" },
  { "暂无记录", "No records" },
  { "开", "On" },
  { "关", "Off" },
}

-- 将一段带颜色码的文本中纯中文片段进行翻译（保留外层 |c...|r 包装）
local function TranslateCore(s)
  if EXACT[s] then
    return EXACT[s]
  end

  -- 常见动态模板匹配
  local a, b, c = s:match("^规则 (%d+)分钟 (%d+)次$")
  if a then
    return string.format("Rule %sm %sx", a, b)
  end
  a = s:match("^已加载 v([^。]+)。您可以在 CurseForge %(CHGoldStats%) 或 GitHub Releases %(chenghaoorange/CHGoldStats%) 下载更新。$")
  if a then
    return string.format("Loaded v%s. Download updates on CurseForge (CHGoldStats) or GitHub Releases (chenghaoorange/CHGoldStats).", a)
  end
  a = s:match("^提醒：本地拍卖行%(AH%)价格数据已超过 (%d+) 天未更新")
  if a then
    return string.format("Notice: Local AH price data hasn't been updated for %s+ days. Please scan AH to keep estimates accurate.", a)
  end
  a = s:match("^提醒：AH价格数据已 (%d+) 天未更新")
  if a then
    return string.format("Notice: AH data is %sd old. Please scan AH!", a)
  end
  a, b = s:match("^(%d+) 分钟内最多进 (%d+) 次$")
  if a then
    return string.format("Max %s runs in %s min", b, a)
  end
  a = s:match("^第 (%d+) 次进本$")
  if a then
    return string.format("Run #%s", a)
  end
  a = s:match("^已出本 · (%d+) 秒后记录$")
  if a then
    return string.format("Exited · logging in %ss", a)
  end
  a = s:match("^(.+) 后空出1次$")
  if a then
    return string.format("1 slot at %s", a)
  end
  a, b = s:match("^恢复已忽略%((%d+)%)$")
  if a then
    return string.format("Restore Ignored (%s)", a)
  end
  a, b = s:match("^未卖出共 (%d+) 种  合计预估 (.+)$")
  if a then
    return string.format("%s unsold items  Est. %s", a, b)
  end
  a = s:match("^未卖店/待售物品（共 (%d+) 种）：$")
  if a then
    return string.format("Unsold / Pending Items (%s):", a)
  end
  a, b = s:match("^%.%.%. 其余 (%d+) 种物品合计 (.+)$")
  if a then
    return string.format("... %s more items total %s", a, b)
  end

  -- 通用词组替换（同时处理括号标注）
  local out = s
  out = out:gsub("（收入 %- 花费）", "(In - Out)")
  out = out:gsub("%(收入 %- 花费%)", "(In - Out)")
  out = out:gsub("（净余 %+ 未卖出物品）", "(Net + Unsold)")
  out = out:gsub("%(净余 %+ 未卖出物品%)", "(Net + Unsold)")
  out = out:gsub("（商人）", "(Vendor)")
  out = out:gsub("%(商人%)", "(Vendor)")
  out = out:gsub("（拍卖行）", "(AH)")
  out = out:gsub("%(拍卖行%)", "(AH)")
  out = out:gsub("（估价）", "(Est.)")
  out = out:gsub("%(估价%)", "(Est.)")
  out = out:gsub("（手动价）", "(Manual)")
  out = out:gsub("%(手动价%)", "(Manual)")
  out = out:gsub(" · 商人）", " · Vendor)")
  out = out:gsub(" · 拍卖行）", " · AH)")
  out = out:gsub(" · 估价）", " · Est.)")
  out = out:gsub(" · 手动价）", " · Manual)")
  out = out:gsub(" · 商人%)", " · Vendor)")
  out = out:gsub(" · 拍卖行%)", " · AH)")
  out = out:gsub(" · 估价%)", " · Est.)")
  out = out:gsub(" · 手动价%)", " · Manual)")
  out = out:gsub("左键打开主窗口  ·  右键菜单（已锁定）", "Left-Click: Main  ·  Right-Click: Menu (Locked)")
  out = out:gsub("左键打开主窗口  ·  右键菜单  ·  可拖动", "Left-Click: Main  ·  Right-Click: Menu  ·  Draggable")

  for _, pair in ipairs(PHRASES) do
    if out:find(pair[1], 1, true) then
      out = out:gsub(pair[1]:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"), pair[2])
    end
  end
  return out
end

function DS.L(text)
  if type(text) ~= "string" or text == "" then
    return text
  end
  local mode = DS.LocaleMode()
  if mode == "zhTW" then
    return TranslateTraditional(text)
  elseif mode ~= "enUS" then
    return text
  end
  if EXACT[text] then
    return EXACT[text]
  end
  -- 剥离外层单色前缀（如 "|cffFFD100...|r" 或 "|cffFFD100..."）
  local prefix, body, suffix = text:match("^(|cff%x%x%x%x%x%x)(.-)(|r)$")
  if prefix and body and not body:find("|c", 1, true) then
    return prefix .. TranslateCore(body) .. suffix
  end
  local prefix2, body2 = text:match("^(|cff%x%x%x%x%x%x)(.+)$")
  if prefix2 and body2 and not body2:find("|c", 1, true) and not body2:find("|r", 1, true) then
    return prefix2 .. TranslateCore(body2)
  end
  return TranslateCore(text)
end
