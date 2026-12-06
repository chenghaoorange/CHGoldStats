local _, ns = ...
local DS = type(ns) == "table" and ns or _G.CHGoldStats
if type(DS) ~= "table" then
  return
end

-- 允许测试通过 DS.forceLocale 覆盖客户端语言；默认跟随 GetLocale()
function DS.IsEnglish()
  local loc = DS.forceLocale
  if not loc and type(GetLocale) == "function" then
    loc = GetLocale()
  end
  return loc ~= nil and loc ~= "zhCN" and loc ~= "zhTW"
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
  if type(text) ~= "string" or text == "" or not DS.IsEnglish() then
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
