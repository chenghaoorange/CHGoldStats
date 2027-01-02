-- CH 收支账本 (CHGoldStats)
-- CHGoldStats.lua：进本自动计时，统计每次的金币、首领和掉落，算出每趟的预估收益，按天、周、月汇总；
-- 按无限服的规则提示什么时候会爆本、什么时候能再进
--
-- 进本（五人本、团队本都算）自动开始计时，出本约 20 秒后自动记一笔。
-- 中途出去修装备、跑尸后再进来，还算同一次，在外面待的时间不计入用时。
-- 爆本计时默认按国服无限服的规则：同一个副本 60 分钟内只能进 1 次，血色修道院各分区共用。可以改：/chgs rule 次数 分钟

local ADDON = "CHGoldStats"
local function ReadTocVersion()
  local fn = (type(C_AddOns) == "table" and type(C_AddOns.GetAddOnMetadata) == "function" and C_AddOns.GetAddOnMetadata)
    or (type(GetAddOnMetadata) == "function" and GetAddOnMetadata)
  if fn then
    local ok, v = pcall(fn, ADDON, "Version")
    if ok and type(v) == "string" and v ~= "" then
      return v
    end
  end
  return "2.12.25"
end
local DS = { VERSION = ReadTocVersion(), _dataRev = 1 }
_G.CHGoldStats = DS

-- 识别当前魔兽客户端分支（最高优先级保护国服无限服 16001 不被误判）
function DS.ClientFlavor()
  local toc = 0
  if type(GetBuildInfo) == "function" then
    local ok, _, _, _, iface = pcall(GetBuildInfo)
    if ok then
      toc = tonumber(iface) or 0
    end
  end
  if toc == 0 or (toc >= 16000 and toc < 17000) then
    return "forever", "无限服", toc
  elseif toc >= 11000 and toc < 16000 then
    return "vanilla", "经典旧世怀旧服", toc
  elseif toc >= 20000 and toc < 30000 then
    return "tbc", "TBC 怀旧服", toc
  elseif toc >= 30000 and toc < 40000 then
    return "wrath", (toc >= 38000 and "泰坦时光服" or "巫妖王怀旧服"), toc
  elseif toc >= 40000 and toc < 50000 then
    return "cata", "大灾变怀旧服", toc
  elseif toc >= 50000 and toc < 60000 then
    return "mists", "熊猫人怀旧服", toc
  elseif toc >= 100000 then
    return "retail", "正式服", toc
  end
  local pid = rawget(_G, "WOW_PROJECT_ID")
  if pid ~= nil then
    if pid == rawget(_G, "WOW_PROJECT_CLASSIC") then
      return "vanilla", "经典旧世怀旧服", toc
    elseif pid == rawget(_G, "WOW_PROJECT_BURNING_CRUSADE_CLASSIC") then
      return "tbc", "TBC 怀旧服", toc
    elseif pid == rawget(_G, "WOW_PROJECT_WRATH_CLASSIC") then
      return "wrath", "巫妖王怀旧服", toc
    elseif pid == rawget(_G, "WOW_PROJECT_CATACLYSM_CLASSIC") then
      return "cata", "大灾变怀旧服", toc
    elseif pid == rawget(_G, "WOW_PROJECT_MISTS_CLASSIC") then
      return "mists", "熊猫人怀旧服", toc
    end
  end
  return "forever", "无限服", toc
end

function DS.IsForeverClient()
  local flavor = DS.ClientFlavor()
  return flavor == "forever"
end

function DS.DefaultLockoutRule()
  local flavor = DS.ClientFlavor()
  if flavor == "forever" then
    return { limit = 2, window = 60, lockByLeave = true, lockGlobal = true, lockByReset = false }
  elseif flavor == "retail" then
    return { limit = 10, window = 60, lockByLeave = false, lockGlobal = true, lockByReset = false }
  end
  return { limit = 5, window = 60, lockByLeave = false, lockGlobal = true, lockByReset = false }
end

local PREFIX = "|cff33ccff[CH账本]|r "

local DEFAULT_SETTINGS = {
  limit = 2, -- 无限服默认：过去 60 分钟窗口内全账号五人本共享最多 2 个进度记录（离开/出本后 60 分钟滑出窗口）
  window = 60, -- 计时的窗口，分钟
  lockByReset = false, -- 为 true 时按“每 window 分钟最多重置 limit 次”计算
  lockByLeave = true, -- 为 true 时按“过去 window 分钟内不能有超过 limit 个副本进度记录（离开/出本时刻 + window 分钟释放）”计算
  lockGlobal = true, -- 为 true 时全账号跨所有五人本共享爆本限制（如厄运爆本后通灵也进不去）
  resetMinutes = 30, -- 副本无人状态下自然软重置时间（默认 30 分钟，超出后重新进本视作新进度）
  hud = "always", -- 面板：always 一直显示（默认），instance 只在副本里显示，off 不显示
  minRun = 60, -- 在副本里待的时间不到这么多秒的，不记进历史（进本的次数照记）
  finalize = 20, -- 出本后这么多秒还没再进来，就算这一次打完了
  announce = true, -- 打完后在聊天栏报一次
  countRaids = false, -- 团队副本的进本次数算不算爆本（国服无限服的团队本不限制进本）
  maxRuns = 300, -- 每个角色最多留多少条记录
  shares = { "血色修道院" }, -- 名字里带这些词的副本，共用一个爆本计时
  hudScope = "today", -- 面板显示哪一组数字：today 今天（默认），run 本次，week 本周，month 本月，dungeon 这个副本，all 合计
  -- 面板默认精简：默认显示标题、用时、直接金币、今日收入、每小时、背包净变、预计总收益和爆本计时，其余项可在右键菜单按需打开
  hudHidden = { bosses = true, items = true, quest = true, vendor = true, expense = true, loot = true, valuables = true },
  hudFont = 13, -- 面板的字号
  hudLocked = false, -- 是否锁定常驻面板位置（防误拖）
  hudAlpha = 0.82, -- 常驻面板背景透明度（0 / 0.5 / 0.82 / 0.95）
  minimapBtn = true, -- 是否显示小地图快捷按钮
  minimapAngle = 220, -- 小地图快捷按钮的角度（度）
  bankAlertMinGold = 5, -- 银行高价值物品波动检测阈值（金，默认 5G）
  bankAlertPct = 20, -- 银行高价值物品大幅涨跌提醒百分比（默认 ±20%）
  ahStaleDays = 3, -- 拍卖行(AH)扫描数据超过多少天未更新时提醒（默认 3 天）
  soundAlert = true, -- 爆本解除时播放提示音
  lootByAuction = true, -- “拾取参考”按拍卖行价折算（关掉就按商人收购价）
  shortMinutes = 3, -- 不到这么多分钟的一趟算“太短”：不计入平均用时、最快一次和每小时（0 是都算）
  valuableGold = 50, -- 一件东西的估价超过这么多金的，记进“高价值掉落”
  epicValuable = true, -- 紫色及以上品质（>= 4）默认视为高价值掉落
  autoSwitchScope = true, -- 进副本自动切换为“本次”，出副本自动切换为“今日”
  farmEnabled = true, -- 在非副本拾取时自动触发野外 Farm 收益统计
  farmIdle = 300, -- 野外 Farm 超过多少秒无拾取自动停止（默认 5 分钟）
  vendorWindow = 300, -- 出本后多少秒内在商人处卖店/修装备，自动归入刚打完的那一趟（默认 5 分钟）
  tradeSkillHelper = true, -- 打开专业技能窗口时自动显示 Top 5 盈利配方侧边小助手
  ahHelperBtn = true, -- 打开拍卖行时是否显示「统计总价值」轻量物价扫描按钮
  itemTooltip = true, -- 是否在物品鼠标提示底部追加 CH账本 库存/制造/均价/附魔信息
  bigCashGold = 10, -- 收支明细中单笔 >= 此金币数单独列出，其余小额按「日期+类别」合并汇总
  lockWarn = true, -- 全本共享名额用尽 / 释放时在屏幕中央弹出醒目提示
  releaseLead = 1, -- 名额释放前多少分钟提前提醒（0 为不提前提醒）
  hudScale = 1, -- 常驻面板缩放倍率（0.8 ~ 1.3）
  dropWatchShow = true, -- 是否显示屏幕悬浮物品掉落率追踪卡片
  craftReport = false, -- 制造物品（绷带/药水/装备等）完成后是否在聊天栏输出制造成本提示（默认关，防刷屏）
}

function DS.ApplyAutoSwitchScope(inside)
  local s = DS.db and DS.db.settings
  if s and s.autoSwitchScope then
    s.hudScope = inside and "run" or "today"
    s.hudScopeSet = true
  end
end

-- ---------------------------------------------------------------------------
-- 小工具
-- ---------------------------------------------------------------------------

local function CopyTable(src)
  if type(src) ~= "table" then
    return src
  end
  local out = {}
  for k, v in pairs(src) do
    out[k] = CopyTable(v)
  end
  return out
end

-- ---------------------------------------------------------------------------
-- secret 值（Forever、12.0 起的客户端）
-- ---------------------------------------------------------------------------
-- 这些版本的客户端在副本里把敌人的编号、有些消息的内容标成 secret。插件只要拿它做任何事——
-- 比较、拼接、当表的下标、转成数字——游戏就判违规，弹的就是“已被禁用，因为该功能只对暴雪的 UI 开放”。
-- 能做的只有问一句“这个值我能不能用”（issecretvalue / canaccessvalue），不能用的当作不知道。
-- 老客户端没有这两个函数：什么都能用
local issecretvalue = issecretvalue or function()
  return false
end
local canaccessvalue = canaccessvalue or function()
  return true
end

-- 这个值插件能不能用（nil 不能用）。两个函数都问：问不出来的也算不能用
function DS.Usable(value)
  if value == nil then
    return false
  end
  local okS, secret = pcall(issecretvalue, value)
  if not okS or secret == true then
    return false
  end
  local okA, access = pcall(canaccessvalue, value)
  if not okA or access == false then
    return false
  end
  return true
end

-- 能用、而且是个字符串。注意要先问再用：type() 也算用
local function Text(value)
  return DS.Usable(value) and type(value) == "string"
end

-- 读所在区域的名字，读不到（或者不能用的）就是空
local function ZoneText(getter)
  if not getter then
    return ""
  end
  local ok, text = pcall(getter)
  if not ok or not Text(text) then
    return ""
  end
  return text
end

-- 给 dst 补上 defaults 里有、dst 里没有的键（skipKeys 里的表不递归补齐，保留用户自己的增删）
local function FillDefaults(dst, defaults, skipKeys)
  for k, v in pairs(defaults) do
    if dst[k] == nil then
      dst[k] = CopyTable(v)
    elseif type(v) == "table" and type(dst[k]) == "table" and not (skipKeys and skipKeys[k]) then
      FillDefaults(dst[k], v)
    end
  end
end

function DS.Trim(s)
  local text = tostring(s or "")
  text = text:gsub("^%s+", "")
  text = text:gsub("%s+$", "")
  return text
end

function DS.Print(msg)
  local text = (DS.L and DS.L(msg)) or msg
  if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
    DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. text)
  elseif print then
    print(PREFIX .. text)
  end
end

local errors, reported = {}, {}

-- 包一层：出错时不让一个事件影响别的，并且只提示一次
function DS.Try(where, fn)
  return function(...)
    local ok, err = pcall(fn, ...)
    if not ok then
      errors[#errors + 1] = string.format("%s %s：%s", date("%m-%d %H:%M"), where, tostring(err))
      if #errors > 20 then
        table.remove(errors, 1)
      end
      if not reported[where] then
        reported[where] = true
        DS.Print(string.format("%s出错：%s（/chgs diag 可以看到记录）", where, tostring(err)))
      end
    end
  end
end

-- 金额统一精确到“银”（四舍五入舍弃铜，如“3金20银” / 英文“3g 20s”）。signed 为真时正数前面带 +
function DS.Money(copper, signed)
  copper = tonumber(copper) or 0
  local isNeg = copper < 0
  local totalSilver = math.floor((math.abs(copper) + 50) / 100)
  local sign = ""
  if totalSilver > 0 then
    sign = isNeg and "-" or (signed and "+" or "")
  end
  local g, s = math.floor(totalSilver / 100), totalSilver % 100
  local loc = DS.LocaleMode and DS.LocaleMode() or (DS.IsEnglish and DS.IsEnglish() and "enUS" or "zhCN")
  if loc == "enUS" then
    if g > 0 then
      if s == 0 then
        return string.format("%s%dg", sign, g)
      end
      return string.format("%s%dg %ds", sign, g, s)
    end
    return string.format("%s%ds", sign, s)
  end
  local unitS = loc == "zhTW" and "銀" or "银"
  if g > 0 then
    if s == 0 then
      return string.format("%s%d金", sign, g)
    end
    return string.format("%s%d金%d%s", sign, g, s, unitS)
  end
  return string.format("%s%d%s", sign, s, unitS)
end

-- 金币/小时这类折算数字：12.3金（英文客户端为 12.3g）；不足 1 金四舍五入写成银，彻底舍弃铜
function DS.Gold(copper)
  copper = tonumber(copper) or 0
  local loc = DS.LocaleMode and DS.LocaleMode() or (DS.IsEnglish and DS.IsEnglish() and "enUS" or "zhCN")
  local en = loc == "enUS"
  local unitS = loc == "zhTW" and "銀" or "银"
  if math.abs(copper) >= 10000 then
    return string.format(en and "%.1fg" or "%.1f金", copper / 10000)
  end
  local isNeg = copper < 0
  local s = math.floor((math.abs(copper) + 50) / 100)
  local sign = (isNeg and s > 0) and "-" or ""
  return string.format(en and "%s%ds" or ("%s%d" .. unitS), sign, s)
end

-- 83 秒 -> "1:23"；超过一小时 -> "1:02:03"；负数钳制为 0（避免 -1 % 60 变成 59:59 回卷）
function DS.Clock(secs)
  secs = math.max(0, math.floor((tonumber(secs) or 0) + 0.5))
  local h, m, s = math.floor(secs / 3600), math.floor(secs / 60) % 60, secs % 60
  if h > 0 then
    return string.format("%d:%02d:%02d", h, m, s)
  end
  return string.format("%d:%02d", m, s)
end

-- 原生金银币图标格式（UI 专用，彻底舍弃铜币单位，减少视觉干扰）
function DS.MoneyIcon(copper, signed, iconSize)
  copper = tonumber(copper) or 0
  local sz = tonumber(iconSize) or 11
  local isNeg = copper < 0
  local totalSilver = math.floor((math.abs(copper) + 50) / 100)
  local sign = ""
  if totalSilver > 0 then
    sign = isNeg and "-" or (signed and "+" or "")
  end
  local g, s = math.floor(totalSilver / 100), totalSilver % 100
  local ig = string.format("|TInterface\\MoneyFrame\\UI-GoldIcon:%d:%d:1:0|t", sz, sz)
  local is = string.format("|TInterface\\MoneyFrame\\UI-SilverIcon:%d:%d:1:0|t", sz, sz)
  if g > 0 then
    if s == 0 then
      return string.format("%s%d %s", sign, g, ig)
    end
    return string.format("%s%d %s %d %s", sign, g, ig, s, is)
  end
  return string.format("%s%d %s", sign, s, is)
end

-- 获取魔兽原生裁剪后的物品图标内联标签（安全兼容零售/无限/离线环境）
function DS.ItemIconTag(itemOrID, size)
  if not itemOrID then return "" end
  local sz = tonumber(size) or 15
  local tex
  if type(C_Item) == "table" and type(C_Item.GetItemIconByID) == "function" then
    local ok, res = pcall(C_Item.GetItemIconByID, itemOrID)
    if ok and res then tex = res end
  end
  if not tex and type(GetItemIcon) == "function" then
    local ok, res = pcall(GetItemIcon, itemOrID)
    if ok and res then tex = res end
  end
  if not tex then return "" end
  return string.format("|T%s:%d:%d:0:0:64:64:5:59:5:59|t ", tostring(tex), sz, sz)
end

-- 获取物品品质对应的边框 RGB 颜色（用于资产监控物品图标品质框）
function DS.ItemQualityColor(itemOrID)
  local q
  if itemOrID then
    if type(C_Item) == "table" and type(C_Item.GetItemQualityByID) == "function" then
      local ok, res = pcall(C_Item.GetItemQualityByID, itemOrID)
      if ok and type(res) == "number" then q = res end
    end
    if not q and type(GetItemInfo) == "function" then
      local ok, _, _, qual = pcall(GetItemInfo, itemOrID)
      if ok and type(qual) == "number" then q = qual end
    end
  end
  if q == 4 then return 0.64, 0.21, 0.93
  elseif q == 3 then return 0.00, 0.44, 0.87
  elseif q == 2 then return 0.12, 0.88, 0.12
  elseif q == 5 then return 1.00, 0.50, 0.00
  elseif q == 0 then return 0.55, 0.55, 0.55
  end
  return 0.65, 0.68, 0.75
end

-- 按大概的宽度截断：一个汉字算一个字宽，字母数字算半个多。
-- 安全保留 |cn命名颜色码:、|cXXXXXXXX、|A...|a、|T...|t 与超链接(|H...|h...|h)，截断时合法闭合链接
function DS.Cut(text, maxChars)
  text = tostring(text or "")
  local out, used, i, n = {}, 0, 1, #text
  local inLink = false
  while i <= n do
    local c = string.byte(text, i)
    if c == 0x7C then
      local nxt = text:sub(i + 1, i + 1)
      if nxt == "c" then
        if text:sub(i + 2, i + 2) == "n" then
          local colon = text:find(":", i + 3, true)
          if colon and colon - i <= 48 then
            out[#out + 1] = text:sub(i, colon) -- |cnIQ2: 命名颜色码，不占宽度
            i = colon + 1
          else
            out[#out + 1] = text:sub(i, i + 9)
            i = i + 10
          end
        else
          out[#out + 1] = text:sub(i, i + 9) -- |cXXXXXXXX 颜色码，不占宽度
          i = i + 10
        end
      elseif nxt == "r" then
        out[#out + 1] = "|r"
        i = i + 2
      elseif nxt == "T" then
        local te = text:find("|t", i + 2, true)
        if te then
          if used + 1 > maxChars then
            out[#out + 1] = inLink and "…|h|r" or "…|r"
            break
          end
          out[#out + 1] = text:sub(i, te + 1)
          used = used + 1
          i = te + 2
        else
          out[#out + 1] = text:sub(i, i)
          i = i + 1
        end
      elseif nxt == "A" then
        local ae = text:find("|a", i + 2, true)
        if ae then
          if used + 1 > maxChars then
            out[#out + 1] = inLink and "…|h|r" or "…|r"
            break
          end
          out[#out + 1] = text:sub(i, ae + 1)
          used = used + 1
          i = ae + 2
        else
          out[#out + 1] = text:sub(i, i)
          i = i + 1
        end
      elseif nxt == "H" then
        local he = text:find("|h", i + 2, true)
        if he then
          out[#out + 1] = text:sub(i, he + 1)
          inLink = true
          i = he + 2
        else
          out[#out + 1] = text:sub(i, i)
          i = i + 1
        end
      elseif nxt == "h" then
        out[#out + 1] = "|h"
        inLink = false
        i = i + 2
      else
        out[#out + 1] = text:sub(i, i)
        i = i + 1
      end
    else
      local len = c >= 0xF0 and 4 or (c >= 0xE0 and 3 or (c >= 0x80 and 2 or 1))
      local w = len >= 3 and 1 or 0.55
      if used + w > maxChars then
        out[#out + 1] = inLink and "…|h|r" or "…|r"
        break
      end
      used = used + w
      out[#out + 1] = text:sub(i, i + len - 1)
      i = i + len
    end
  end
  return table.concat(out)
end

local function ClockText(t)
  if not t then
    return "?"
  end
  return date("%H:%M", t)
end

local function GetMoneySafe()
  local ok, money = pcall(GetMoney)
  if ok and type(money) == "number" and money >= 0 then
    return money
  end
  return nil
end

-- 读取最近一次有效台账余额，避免登录/过门瞬间 GetMoney() 返回过渡态 0 污染基准
local function KnownLedgerMoney()
  local ledger = DS.data and DS.data.ledger
  if type(ledger) ~= "table" then
    return nil
  end
  local latestDay, latestVal
  for dk, l in pairs(ledger) do
    if type(l) == "table" and tonumber(l.lastMoney) and tonumber(l.lastMoney) > 0 then
      if not latestDay or dk > latestDay then
        latestDay = dk
        latestVal = tonumber(l.lastMoney)
      end
    end
  end
  return latestVal
end

-- 安全更新 DS.lastMoney：切图/进本/冷登录瞬间 GetMoney() 临时返回 0 或不可用时，
-- 沿用已有正余额或历史台账余额并标记等待恢复（zoneMoneyPending），避免下一笔拾取把整包本金算进去
local zoneMoneyPending = false
local function SyncLastMoney(allowZero)
  local m = GetMoneySafe()
  if m == nil or m == 0 then
    if not allowZero then
      local ref = (DS.lastMoney and DS.lastMoney > 0) and DS.lastMoney or KnownLedgerMoney()
      if ref and ref > 0 then
        DS.lastMoney = ref
        zoneMoneyPending = true
        return ref
      end
    end
    if m == nil then
      return DS.lastMoney
    end
  end
  zoneMoneyPending = false
  DS.lastMoney = m
  return m
end

-- ---------------------------------------------------------------------------
-- 存档
-- ---------------------------------------------------------------------------

DS.ready = false
DS.key = nil -- 现在用的存档键
DS.firstCheck = true -- 还没有检查过所在的地方（登录后的第一次不算新进本）
DS.lastMoney = nil
DS.alerted = {} -- [共用计时的名字] = 到这个时刻提醒“可以再进了”
DS.priceCache = {} -- [物品编号] = 单价（铜）；false 表示取不到价
DS.priceSource = {} -- [物品编号] = 价钱的来源（manual / auction / auctionator / tsm / vendor），/chgs diag 用
DS.marketCache, DS.marketFrom = {}, {} -- [物品编号] = 拍卖行一口价（给“高价值掉落”判断用）、它的来源

function DS.OnLoaded()
  if type(CHGOLDSTATS_DB) ~= "table" then
    CHGOLDSTATS_DB = {}
  end
  DS.db = CHGOLDSTATS_DB
  DS.db.settings = DS.db.settings or {}
  -- hudHidden 和 shares 是用户自定义集合：已有表时绝不再递归回填默认值，避免用户勾选显示的行在 /reload 后被重置
  FillDefaults(DS.db.settings, DEFAULT_SETTINGS, { hudHidden = true, shares = true })
  -- 面板设置的换代。只对旧版本的存档做一次（做完记上 hudRows = 2）：
  --   v0.6.3：“统计”默认改成“今天”（自己选过的才保留）；“任务金币”“获取物品”默认不显示；
  --           “重置倒计时”（reset）那一行换成了副本计时列表（locks）
  --   v0.6：  “击杀数”（kills）那一行换成了“首领数”（bosses）
  local settings = DS.db.settings
  if settings.hudScopeSet ~= true then
    settings.hudScope = DEFAULT_SETTINGS.hudScope
  end
  -- 爆本规则按客户端分支自动选默认（无限服保留 60分2次出本起算，其他怀旧服默认 60分5次进本起算）。
  -- 自己用 /chgs rule 改过的（ruleSet）不动
  if settings.ruleSet ~= true then
    local defRule = DS.DefaultLockoutRule()
    settings.limit, settings.window = defRule.limit, defRule.window
    settings.lockByLeave = defRule.lockByLeave
    settings.lockGlobal = defRule.lockGlobal
    settings.lockByReset = defRule.lockByReset
  elseif DS.IsForeverClient() and not settings.ruleMigV254 then
    if settings.limit == 2 and settings.window == 60 and settings.lockGlobal == true and settings.lockByReset ~= true and settings.lockByLeave == false then
      settings.lockByLeave = true
    end
  end
  settings.ruleMigV242 = true
  settings.ruleMigV254 = true
  if settings.hudRows ~= 3 then
    -- v0.7.1 面板精简：默认只保留标题、用时、今日收入、今日花费、每小时、副本计时，其余行默认隐藏（只迁移一次，且尊重玩家已手动选过的配置）
    local hidden = type(settings.hudHidden) == "table" and settings.hudHidden or {}
    settings.hudHidden = hidden
    hidden.locks = hidden.locks or hidden.reset or nil
    hidden.kills, hidden.reset = nil, nil
    if settings.hudHiddenSet ~= true then
      for k, v in pairs(DEFAULT_SETTINGS.hudHidden) do
        if v then
          hidden[k] = true
        end
      end
    end
    settings.hudRows = 3
  end
  -- v0.2 及以前，面板默认是“只在副本里显示”。v0.3 起默认常驻。
  -- 玩家没有自己用 /chgs hud 改过的话（没有 hudSet 这个标记），跟着新的默认值走
  if not DS.db.settings.hudSet then
    DS.db.settings.hud = DEFAULT_SETTINGS.hud
  end
  DS.db.chars = DS.db.chars or {}
  DS.db.assetSnapshots = DS.db.assetSnapshots or {}
  DS.db.craftCosts = DS.db.craftCosts or {}
  if DS.EnsureSyncMeta then
    DS.EnsureSyncMeta()
  end
  DS.db.ahPrices = DS.db.ahPrices or {}
  DS.db.ahPosted = DS.db.ahPosted or {}
  DS.db.manualPrices = DS.db.manualPrices or {}
  DS.db.bossRecords = DS.db.bossRecords or {}
  -- 清理历史低于 10 秒的无效首领纪录（如脱战/闪现误判）
  for bk, bv in pairs(DS.db.bossRecords) do
    if type(bv) ~= "table" or not tonumber(bv.best) or tonumber(bv.best) < 10 then
      DS.db.bossRecords[bk] = nil
    end
  end
  DS.ready = true
  if DS.MigrateAllLegacyChars then
    DS.MigrateAllLegacyChars(DS.db)
  end
  DS.data = DS.Data()
end

function DS.CharKey()
  local name, realm = nil, nil
  if type(UnitFullName) == "function" then
    local ok, n, r = pcall(UnitFullName, "player")
    if ok then
      if Text(n) and n ~= "" then name = n end
      if Text(r) and r ~= "" then realm = r end
    end
  end
  if (not name or name == "") and UnitName then
    local ok, n = pcall(UnitName, "player")
    if ok and Text(n) and n ~= "" then name = n end
  end
  if (not realm or realm == "") and GetRealmName then
    local ok, r = pcall(GetRealmName)
    if ok and Text(r) and r ~= "" then realm = r end
  end
  if (not realm or realm == "") and name and name ~= "" and DS.db and type(DS.db.chars) == "table" and DS.SplitCharKey then
    local matchedKey, matchCount = nil, 0
    for ck, cd in pairs(DS.db.chars) do
      if type(ck) == "string" and type(cd) == "table" then
        local onm, orm = DS.SplitCharKey(ck)
        if onm == name and orm ~= "" then
          matchedKey = ck
          matchCount = matchCount + 1
          if matchCount > 1 then break end
        end
      end
    end
    if matchCount == 1 and matchedKey then
      return matchedKey
    end
  end
  return (name or "?") .. " - " .. (realm or "")
end

-- 按最后一个 " - " 精准拆分存档角色键，完整保留角色名自带的后缀或连接符
function DS.SplitCharKey(key)
  if not Text(key) or key == "" then return "?", "" end
  local raw = tostring(key)
  local trimmed = DS.Trim(raw)
  if trimmed == "" then return "?", "" end
  local lastPos = nil
  local startIdx = 1
  while true do
    local p = raw:find(" - ", startIdx, true)
    if not p then break end
    lastPos = p
    startIdx = p + 3
  end
  if lastPos then
    local nm = DS.Trim(raw:sub(1, lastPos - 1))
    local rm = DS.Trim(raw:sub(lastPos + 3))
    return (nm ~= "" and nm or "?"), rm
  end
  if #trimmed >= 2 and trimmed:sub(-2) == " -" then
    local nm = DS.Trim(trimmed:sub(1, -3))
    return (nm ~= "" and nm or "?"), ""
  end
  return trimmed, ""
end

-- 获取角色展示名：保留完整角色名后缀；若账号下存在同名不同服角色，自动附带服务器名区分
function DS.DisplayCharName(key)
  if not Text(key) or key == "" then return "?" end
  local name, realm = DS.SplitCharKey(key)
  if not name or name == "?" then return tostring(key) end
  if realm ~= "" and DS.db and type(DS.db.chars) == "table" then
    local dup = false
    for ck, cd in pairs(DS.db.chars) do
      if type(ck) == "string" and type(cd) == "table" and ck ~= key then
        local onm, orm = DS.SplitCharKey(ck)
        if onm == name and orm ~= realm then
          dup = true
          break
        end
      end
    end
    if dup then
      return name .. "-" .. realm
    end
  end
  return name
end

-- 旧版角色键（"角色名 - " 或裸角色名）无损迁移继承到新版带服务器名键（"角色名 - 服务器名"）
function DS.MigrateLegacyCharKey(db, targetKey)
  if type(db) ~= "table" or type(db.chars) ~= "table" or not Text(targetKey) or targetKey == "" then
    return false
  end
  if not DS.SplitCharKey then return false end
  local name, realm = DS.SplitCharKey(targetKey)
  if not name or name == "" or name == "?" or not realm or realm == "" then
    return false
  end
  -- 安全检查：若存在多个不同非空服务器的同名角色，跳过以免误合
  local realmCount, seenRealms = 0, {}
  for ck, cd in pairs(db.chars) do
    if type(ck) == "string" and type(cd) == "table" then
      local onm, orm = DS.SplitCharKey(ck)
      if onm == name and orm ~= "" and not seenRealms[orm] then
        seenRealms[orm] = true
        realmCount = realmCount + 1
        if realmCount > 1 then return false end
      end
    end
  end

  local candidates = { name .. " - ", name }
  local migrated = false
  local function invHasItems(inv)
    if type(inv) ~= "table" or type(inv.items) ~= "table" then return false end
    for _ in pairs(inv.items) do return true end
    return false
  end
  local function invTs(inv)
    return (type(inv) == "table" and tonumber(inv.updatedAt)) or 0
  end
  local function countMap(m)
    if type(m) ~= "table" then return 0 end
    local n = 0
    for _ in pairs(m) do n = n + 1 end
    return n
  end
  local function listKey(kind, rec)
    if type(rec) ~= "table" then return nil end
    if Text(rec.uid) and rec.uid ~= "" then return rec.uid end
    local at = tostring(math.floor(tonumber(rec.at) or 0))
    if kind == "run" then
      return "r:" .. at .. ":" .. tostring(math.floor(tonumber(rec.secs) or 0)) .. ":" .. tostring(rec.name or "")
    elseif kind == "income" then
      return "i:" .. at .. ":" .. tostring(math.floor(tonumber(rec.amount) or 0)) .. ":" .. tostring(rec.kind or "")
    elseif kind == "expense" then
      return "e:" .. at .. ":" .. tostring(math.floor(tonumber(rec.amount) or 0)) .. ":" .. tostring(rec.kind or "")
    elseif kind == "trade" then
      return "t:" .. at .. ":" .. tostring(math.floor(tonumber(rec.takeMoney) or 0)) .. ":" .. tostring(math.floor(tonumber(rec.giveMoney) or 0)) .. ":" .. tostring(rec.target or "")
    elseif kind == "valuable" then
      return "v:" .. at .. ":" .. tostring(rec.item or 0) .. ":" .. tostring(rec.n or 1)
    elseif kind == "farm" then
      return "f:" .. at .. ":" .. tostring(math.floor(tonumber(rec.secs) or 0)) .. ":" .. tostring(rec.zone or "")
    elseif kind == "bossKill" then
      return "b:" .. at .. ":" .. tostring(rec.boss or rec.name or "")
    elseif kind == "raidLoot" then
      return "rl:" .. at .. ":" .. tostring(rec.id or rec.item or "") .. ":" .. tostring(math.floor(tonumber(rec.paid) or 0)) .. ":" .. tostring(rec.raid or "") .. ":" .. tostring(math.floor(tonumber(rec.qty or rec.n) or 1))
    end
    return at
  end
  local function mergeEntityArr(curArr, oldArr, kind)
    local seen, out = {}, {}
    local function pushArr(arr)
      if type(arr) ~= "table" then return end
      for _, it in ipairs(arr) do
        if type(it) == "table" then
          local k = listKey(kind, it)
          if k and not seen[k] then
            seen[k] = it
            out[#out + 1] = it
          elseif k and seen[k] then
            local prev = seen[k]
            for fk, fv in pairs(it) do
              if prev[fk] == nil or prev[fk] == "" then
                prev[fk] = fv
              end
            end
          end
        end
      end
    end
    pushArr(curArr)
    pushArr(oldArr)
    table.sort(out, function(a, b)
      return (tonumber(a.at) or 0) < (tonumber(b.at) or 0)
    end)
    return out
  end

  local syncMeta = (type(db.sync) == "table" and type(db.sync.charMeta) == "table") and db.sync.charMeta or nil
  for _, legacyKey in ipairs(candidates) do
    local old = db.chars[legacyKey]
    if legacyKey ~= targetKey and type(old) == "table" then
      local cur = db.chars[targetKey]
      if type(cur) ~= "table" then
        -- 场景 A：新带服键尚不存在，整表无损继承
        db.chars[targetKey] = old
        db.chars[legacyKey] = nil
        if syncMeta and type(syncMeta[legacyKey]) == "table" then
          syncMeta[targetKey] = syncMeta[legacyKey]
          syncMeta[legacyKey] = nil
        end
        migrated = true
      else
        -- 场景 B：新带服键已存在，将旧表资产/库存/配方/流水无损合入
        -- 1. 银行/邮箱/背包快照（严防无时间戳空壳覆盖真实库存）
        for _, invF in ipairs({ "bank", "mail", "bag" }) do
          local ci, oi = cur[invF], old[invF]
          if type(oi) == "table" then
            if type(ci) ~= "table" then
              cur[invF] = oi
            else
              local ct, ot = invTs(ci), invTs(oi)
              local ch, oh = invHasItems(ci), invHasItems(oi)
              if (ot > 0 or oh) and ct <= 0 and not ch then
                cur[invF] = oi
              elseif ot > 0 and ct > 0 and ot > ct then
                cur[invF] = oi
              elseif ot <= 0 and ct <= 0 and countMap(oi.items) > countMap(ci.items) then
                cur[invF] = oi
              end
            end
          end
        end
        -- 2. 字典并集字段（配方、成本、价格基准、忽略项、CD 等）
        for _, df in ipairs({ "knownRecipes", "recipes", "matCosts", "bankPriceSnap", "ignoredUnsold", "activeCD", "resetAt", "resetLog", "entries", "archivedDays" }) do
          local ov, cv = old[df], cur[df]
          if type(ov) == "table" then
            if type(cv) ~= "table" then
              cur[df] = ov
            else
              for kk, vv in pairs(ov) do
                if cv[kk] == nil then cv[kk] = vv end
              end
            end
          end
        end
        -- 3. soldByDay 按天并集（同天同物品取较大值）
        if type(old.soldByDay) == "table" then
          cur.soldByDay = type(cur.soldByDay) == "table" and cur.soldByDay or {}
          for dk, oDay in pairs(old.soldByDay) do
            if type(oDay) == "table" then
              local cDay = cur.soldByDay[dk]
              if type(cDay) ~= "table" then
                cur.soldByDay[dk] = oDay
              else
                for iid, oq in pairs(oDay) do
                  local nq = tonumber(oq) or 0
                  local cq = tonumber(cDay[iid]) or 0
                  if nq > cq then cDay[iid] = oq end
                end
              end
            end
          end
        end
        -- 4. ledger 按天合并（同天保留 income + expense 较大者）
        if type(old.ledger) == "table" then
          cur.ledger = type(cur.ledger) == "table" and cur.ledger or {}
          for dk, ol in pairs(old.ledger) do
            if type(ol) == "table" then
              local cl = cur.ledger[dk]
              if type(cl) ~= "table" then
                cur.ledger[dk] = ol
              else
                local osum = (tonumber(ol.income) or 0) + (tonumber(ol.expense) or 0)
                local csum = (tonumber(cl.income) or 0) + (tonumber(cl.expense) or 0)
                if osum > csum then cur.ledger[dk] = ol end
              end
            end
          end
        end
        -- 5. 7 类实体列表与团本掉落去重合并
        local entFields = {
          { "runs", "run" },
          { "incomes", "income" },
          { "expenses", "expense" },
          { "trades", "trade" },
          { "valuables", "valuable" },
          { "farms", "farm" },
          { "bossKillLog", "bossKill" },
          { "raidLoot", "raidLoot" },
        }
        for _, ef in ipairs(entFields) do
          local fld, knd = ef[1], ef[2]
          if type(old[fld]) == "table" and #old[fld] > 0 then
            cur[fld] = mergeEntityArr(cur[fld], old[fld], knd)
          end
        end
        -- 6. 采购 / 制作队列补充合并（上限 200）
        for _, qf in ipairs({ "buyQueue", "craftQueue" }) do
          local oq, cq = old[qf], cur[qf]
          if type(oq) == "table" and #oq > 0 then
            if type(cq) ~= "table" or #cq == 0 then
              cur[qf] = oq
            else
              local seenQ = {}
              for _, it in ipairs(cq) do
                if type(it) == "table" then
                  seenQ[tostring(it.id or it.item or "") .. ":" .. tostring(it.at or it.name or "")] = true
                end
              end
              for _, it in ipairs(oq) do
                if #cq >= 200 then break end
                if type(it) == "table" then
                  local qk = tostring(it.id or it.item or "") .. ":" .. tostring(it.at or it.name or "")
                  if not seenQ[qk] then
                    seenQ[qk] = true
                    cq[#cq + 1] = it
                  end
                end
              end
            end
          end
        end
        -- 7. 团本 CD 快照
        if type(old.raidCDs) == "table" and (next(old.raidCDs) ~= nil) then
          local ct = tonumber(cur.raidCDUpdatedAt) or 0
          local ot = tonumber(old.raidCDUpdatedAt) or 0
          local curHasCD = (type(cur.raidCDs) == "table" and next(cur.raidCDs) ~= nil)
          if (not curHasCD) or ot > ct then
            cur.raidCDs = old.raidCDs
            cur.raidCDUpdatedAt = ot
          end
        end
        -- 8. 标量与状态字段补齐（含 current / soldToday / blocked）
        for _, sf in ipairs({ "class", "level", "valuablesDone" }) do
          if cur[sf] == nil and old[sf] ~= nil then
            cur[sf] = old[sf]
          end
        end
        if cur.current == nil and old.current ~= nil then
          cur.current = old.current
        end
        if (type(cur.soldToday) ~= "table" or next(cur.soldToday) == nil) and type(old.soldToday) == "table" then
          cur.soldToday = old.soldToday
        end
        if type(old.blocked) == "table" and #old.blocked > 0 then
          cur.blocked = type(cur.blocked) == "table" and cur.blocked or {}
          local seenB = {}
          for _, b in ipairs(cur.blocked) do
            if type(b) == "table" then
              seenB[tostring(b.at or 0) .. ":" .. tostring(b.name or b.dungeon or "")] = true
            else
              seenB[tostring(b)] = true
            end
          end
          for _, b in ipairs(old.blocked) do
            local bk = type(b) == "table" and (tostring(b.at or 0) .. ":" .. tostring(b.name or b.dungeon or "")) or tostring(b)
            if not seenB[bk] then
              seenB[bk] = true
              cur.blocked[#cur.blocked + 1] = b
            end
          end
        end
        -- 9. 同步元数据合并并清除旧键
        if syncMeta and type(syncMeta[legacyKey]) == "table" then
          local om = syncMeta[legacyKey]
          local cm = type(syncMeta[targetKey]) == "table" and syncMeta[targetKey] or {}
          cm.updatedAt = math.max(tonumber(cm.updatedAt) or 0, tonumber(om.updatedAt) or 0)
          cm.bankAt = math.max(tonumber(cm.bankAt) or 0, tonumber(om.bankAt) or 0)
          cm.raidAt = math.max(tonumber(cm.raidAt) or 0, tonumber(om.raidAt) or 0)
          syncMeta[targetKey] = cm
          syncMeta[legacyKey] = nil
        end
        db.chars[legacyKey] = nil
        migrated = true
      end
    end
  end
  return migrated
end

function DS.MigrateAllLegacyChars(db)
  if type(db) ~= "table" or type(db.chars) ~= "table" or not DS.SplitCharKey then
    return 0
  end
  local byName = {}
  local targets = {}
  for ck, cd in pairs(db.chars) do
    if type(ck) == "string" and type(cd) == "table" then
      local nm, rm = DS.SplitCharKey(ck)
      if nm and nm ~= "" and nm ~= "?" and rm and rm ~= "" then
        byName[nm] = byName[nm] or {}
        byName[nm][#byName[nm] + 1] = ck
      end
    end
  end
  for _, list in pairs(byName) do
    if #list == 1 then
      targets[#targets + 1] = list[1]
    end
  end
  local count = 0
  for _, tk in ipairs(targets) do
    if DS.MigrateLegacyCharKey(db, tk) then
      count = count + 1
    end
  end
  return count
end

-- 当前角色的数据：runs 是打完的记录，entries 是进本的时间，current 是正在计时的这一次
function DS.Data()
  local db = DS.db
  if not db then
    return nil
  end
  local key = DS.CharKey()
  if DS.MigrateLegacyCharKey then
    DS.MigrateLegacyCharKey(db, key)
  end
  local d = db.chars[key]
  if type(d) ~= "table" then
    d = {}
    db.chars[key] = d
  end
  d.runs = d.runs or {}
  d.entries = d.entries or {}
  d.resetLog = d.resetLog or {} -- [副本] = { at, ... } 主动点击重置/服务器报告重置的时刻，用于按重置次数算爆本
  d.blocked = d.blocked or {}
  d.resetAt = d.resetAt or {} -- [副本] = 服务器说“已重置”的时刻（"*" 表示主动点击重置所有副本）
  d.activeCD = d.activeCD or {} -- [副本] = 最近一次未重置副本的 CD 信息（用于识别灭团/出本重进同一 CD）
  d.valuables = d.valuables or {} -- 高价值掉落：{ 时刻, 副本, 物品, 件数, 单价, 值多少, 价的来源 }，旧的在前
  d.ledger = d.ledger or {} -- 按天的背包真实金币台账：[YYYY-MM-DD] = { startMoney, lastMoney, net, income, expense, loot, quest, vendor, repair, mail, trade }
  d.incomes = d.incomes or {} -- 收入明细：{ at, amount, kind, detail, zone, count, sub }，旧的在前
  d.expenses = d.expenses or {} -- 花费明细：{ at, amount, kind, detail, zone }，旧的在前
  d.trades = d.trades or {} -- 玩家交易记录：{ at, target, giveMoney, takeMoney, giveItems, takeItems, zone }，旧的在前
  d.raidLoot = d.raidLoot or {} -- 团本掉落/G团获取记录：{ id, link, name, quality, qty, at, raid, paid, priceFrom, partner, note }
  d.bossKillLog = d.bossKillLog or {} -- Boss 击杀与掉落记录：{ at, dungeon, boss, secs, isRecord, best, drops = { { id, link, name, qty, quality }, ... } }
  d.soldByDay = d.soldByDay or {} -- 按天已卖出/核销物品：[YYYY-MM-DD] = { [itemID] = qty }
  d.ignoredUnsold = d.ignoredUnsold or {} -- 手动忽略估价的物品：[itemID] = true
  d.bank = d.bank or { items = {}, updatedAt = nil } -- 银行库存快照：{ items = { [itemID] = count }, updatedAt = ts }
  d.mail = d.mail or { items = {}, gold = 0, updatedAt = nil } -- 邮箱库存快照：{ items = { [itemID] = count }, gold = copper, updatedAt = ts }
  d.bankPriceSnap = d.bankPriceSnap or {} -- 银行高价值物品基准价：{ [itemID] = { price = copper, at = ts, alertedPrice = copper, alertedAt = ts } }
  -- 兼容从 v1.0.x 升级：将旧版 soldToday 迁移到 soldByDay
  if type(d.soldToday) == "table" and Text(d.soldToday.dayKey) and type(d.soldToday.items) == "table" and not d.soldToday.migrated then
    local dayMap = d.soldByDay[d.soldToday.dayKey] or {}
    for sid, sq in pairs(d.soldToday.items) do
      local numId = tonumber(sid)
      local q = tonumber(sq) or 0
      if numId and q > 0 then
        dayMap[numId] = (dayMap[numId] or 0) + q
      end
    end
    d.soldByDay[d.soldToday.dayKey] = dayMap
    d.soldToday.migrated = true
  end
  DS.key = key
  return d
end

function DS.OnLogin()
  DS.data = DS.Data()
  -- 读条那会儿可能还读不到角色名：仅处理真正的 "?" 临时键（空服务器名旧键已由 DS.Data()->DS.MigrateLegacyCharKey 全字段无损处理，不再粗暴删键）
  local live = DS.key
  for key, d in pairs(DS.db.chars) do
    local isTemp = (key ~= live) and (type(d) == "table") and (type(key) == "string") and key:find("^%?")
    if isTemp and next(d) then
      local cur = DS.data
      if d.current and not cur.current then
        cur.current = d.current
      end
      for _, invF in ipairs({ "bank", "mail", "bag" }) do
        if type(d[invF]) == "table" and type(d[invF].items) == "table" and next(d[invF].items) ~= nil then
          if type(cur[invF]) ~= "table" or type(cur[invF].items) ~= "table" or next(cur[invF].items) == nil then
            cur[invF] = d[invF]
          end
        end
      end
      for _, df in ipairs({ "knownRecipes", "recipes", "matCosts", "bankPriceSnap", "ignoredUnsold", "activeCD", "resetAt", "resetLog", "entries", "archivedDays" }) do
        if type(d[df]) == "table" then
          cur[df] = type(cur[df]) == "table" and cur[df] or {}
          for kk, vv in pairs(d[df]) do
            if cur[df][kk] == nil then cur[df][kk] = vv end
          end
        end
      end
      for _, arrF in ipairs({ "runs", "blocked", "incomes", "expenses", "trades", "valuables", "farms", "bossKillLog", "raidLoot" }) do
        if type(d[arrF]) == "table" and #d[arrF] > 0 then
          cur[arrF] = type(cur[arrF]) == "table" and cur[arrF] or {}
          for _, item in ipairs(d[arrF]) do
            cur[arrF][#cur[arrF] + 1] = item
          end
        end
      end
      for dayKey, l in pairs(d.ledger or {}) do
        cur.ledger[dayKey] = cur.ledger[dayKey] or l
      end
      if (type(cur.soldToday) ~= "table" or next(cur.soldToday) == nil) and type(d.soldToday) == "table" then
        cur.soldToday = d.soldToday
      end
      DS.db.chars[key] = nil
    end
  end
  local now = time()
  SyncLastMoney(false)
  DS.HookSpendSources()
  DS.SyncLedgerStart(now)
  DS.PurgeLedger(now)
  DS.PurgeEntries(now)
  DS.DropOutdoorEntries()
  DS.MergeRecentExpenses()
  DS.BackfillValuables()
  if DS.BackfillCraftCosts then
    DS.BackfillCraftCosts()
  end
  if DS.MergeAdjacentFarms then
    local mergedCnt = DS.MergeAdjacentFarms(DS.data, 180)
    if mergedCnt and mergedCnt > 0 then
      DS.Print(string.format("已自动合并 %d 条相连区域的野外刷金碎片记录。", mergedCnt))
    end
  end
  -- v2.4.18 & v2.5.2 历史脏数据自检与清洗：修正漏算现金的旧资产快照、清洗旧版切图假 0 对称冲正脏流水、补标同账号内部邮件转账
  if DS.AuditAndCleanOldData and (not DS.db.dataCleanV2418 or not DS.db.dataCleanV252) then
    DS.db.dataCleanV2418 = true
    DS.db.dataCleanV252 = true
    DS.AuditAndCleanOldData(false)
  elseif DS.MarkHistoricalInternalTransfers then
    DS.MarkHistoricalInternalTransfers()
  end
  -- 自动归档清理：每 7 天最多自动执行一次，将超过 90 天的零散明细压缩为按天统计
  if DS.ArchiveOldRecords and (not DS.db.lastArchiveAt or (now - DS.db.lastArchiveAt) >= 7 * 86400) then
    local res = DS.ArchiveOldRecords(ARCHIVE_KEEP_DAYS, now, true)
    DS.db.lastArchiveAt = now
    if res and res.totalArchived > 0 then
      DS.Print(string.format("已自动归档 %d 天前的 %d 条零散历史明细（高价值记录已完整保留）。", ARCHIVE_KEEP_DAYS, res.totalArchived))
    end
  end
  if DS.SyncSoldPrices then
    DS.SyncSoldPrices()
  end
  DS.RecordAssetSnapshot(now, false)
  if DS.EvaluateAllGoals then
    pcall(DS.EvaluateAllGoals, true)
  end
  -- 不在 PLAYER_LOGIN 抢跑结算：此时 IsInInstance / GetInstanceInfo 可能尚未就绪，
  -- 统一由 PLAYER_ENTERING_WORLD + 延迟补检 + Tick 兜底触发 CheckZone，避免误清副本状态或漏检
  DS.zonePending = true
  if C_Timer and C_Timer.After then
    C_Timer.After(1.0, function()
      if DS.ready and DS.zonePending then
        DS.CheckZone()
      end
    end)
    C_Timer.After(3, function()
      if DS.ready then
        DS.CheckBankPriceAlerts()
      end
    end)
    C_Timer.After(20, function()
      if DS.ready then
        DS.Print(string.format("|cff7fb8ff已加载 v%s。官网：https://wow.gangsdk.com（也可在 CurseForge / 新手盒子 / 黑盒工坊更新）。|r", DS.VERSION))
        local ah = DS.AuctionDataStatus and DS.AuctionDataStatus()
        if ah and ah.stale then
          DS.Print(string.format("|cffffaa33提醒：本地拍卖行(AH)价格数据已超过 %d 天未更新，请抽空前往拍卖行扫描以保持估价准确。|r", ah.days or 3))
        end
      end
    end)
  else
    DS.Print(string.format("|cff7fb8ff已加载 v%s。官网：https://wow.gangsdk.com（也可在 CurseForge / 新手盒子 / 黑盒工坊更新）。|r", DS.VERSION))
  end
  if not DS.db.settings.welcomed then
    DS.db.settings.welcomed = true
    DS.Print("欢迎使用「CH 收支账本」v" .. DS.VERSION .. "：点击小地图金币按钮打开主窗口，右键常驻面板可切换时段与显示项，输入 /chgs help 查看命令。")
  end
end

-- 名字里带设定里的词的副本（比如血色修道院的四个分区）共用一个爆本计时
function DS.Group(name)
  name = DS.Trim(name)
  local words = (DS.db and DS.db.settings.shares) or DEFAULT_SETTINGS.shares
  for _, word in ipairs(words) do
    if word ~= "" and name:find(word, 1, true) then
      return word
    end
  end
  return name
end

-- ---------------------------------------------------------------------------
-- 进本、出本
-- ---------------------------------------------------------------------------

local RESUME_GAP = 120 -- 秒：掉线后上线人已在副本外时，最后一段最多按这么多秒算
local LOGOUT_RESUME = 300 -- 秒：小退或退出游戏后，间隔小于 5 分钟重新登录仍在同一个副本里，无缝接着上次继续计时和统计

local events -- 接事件的框，在文件末尾建出来

-- 人现在在不在一个要计时的副本里。战场、竞技场不算。
-- 第二个返回值 pending=true 表示客户端已确认在副本里，但副本名/类型刚上线尚未就绪（需稍后重试，绝不能当作在副本外）
local function Where()
  local ok, inInstance, instanceType = pcall(IsInInstance)
  if not ok or not inInstance then
    return nil, false
  end
  -- 第 8 个返回值是副本编号：每个副本、每个分区都有自己的编号，比名字可靠
  -- （血色修道院的墓地区和教堂区，名字是一样的）
  -- 每一个返回值都可能是 secret（有的客户端里副本编号就是）：先问能不能用，不能用就当没有
  local okI, name, itype, _, diff, _, _, _, id = pcall(GetInstanceInfo)
  if not okI then
    name, itype, diff, id = nil, nil, nil, nil
  end
  if not Text(itype) then
    itype = instanceType
  end
  if Text(itype) and (itype == "pvp" or itype == "arena" or itype == "none" or itype == "scenario") then
    return nil, false
  end
  if not Text(name) or name == "" then
    -- 刚进世界首帧 GetInstanceInfo() 偶尔为空：先用 GetRealZoneText 兜底
    local fallback = ZoneText(GetRealZoneText)
    if fallback ~= "" and Text(itype) and DS.IsInstanceType(itype) then
      name = fallback
    else
      return nil, true
    end
  end
  if not Text(itype) or not DS.IsInstanceType(itype) then
    -- 已知在副本中但类型暂时未就绪（或为 secret），等待下一次重试
    return nil, true
  end
  return {
    name = name,
    type = itype,
    diff = Text(diff) and DS.Trim(diff) or "",
    id = DS.Usable(id) and tonumber(id) or nil,
  }, false
end

-- 是不是副本（五人本、团队本）。野外、战场、竞技场、场景都不算
function DS.IsInstanceType(itype)
  return itype == "party" or itype == "raid"
end

local function RunTitle(run)
  local text = run.name or "副本"
  local diff = run.diff
  if diff and diff ~= "" and diff ~= "普通" and diff ~= "Normal" and diff ~= "normal" then
    text = text .. "（" .. diff .. "）"
  end
  return text
end
DS.RunTitle = RunTitle

function DS.RecordResetEvent(group, nowTime)
  local data = DS.data
  if not data or not Text(group) or group == "" then
    return false
  end
  nowTime = nowTime or time()
  local entries = data.entries and data.entries[group]
  if type(entries) ~= "table" or #entries == 0 then
    return false
  end
  local lastEntry = entries[#entries]
  if not lastEntry or (nowTime - (lastEntry.at or 0)) > (DS.db and DS.db.settings and DS.db.settings.window or 60) * 60 then
    return false
  end
  data.resetLog = data.resetLog or {}
  local rlog = data.resetLog[group]
  if type(rlog) ~= "table" then
    rlog = {}
    data.resetLog[group] = rlog
  end
  local prev = rlog[#rlog]
  -- 防止连点两次“重置所有副本”或同时触发 ResetInstances + 系统提示导致重复记 1 次重置
  if prev and (nowTime - prev <= 5 or prev >= lastEntry.at) then
    return false
  end
  rlog[#rlog + 1] = nowTime
  if not lastEntry.inside then
    lastEntry.leftAt = math.max(lastEntry.leftAt or 0, nowTime)
  end
  data.resetAt = data.resetAt or {}
  data.resetAt[group] = nowTime
  if type(data.activeCD) == "table" then
    data.activeCD[group] = nil
  end
  return true
end

local function CollectResetConsumes(winEntries, winResets)
  local consumes = {}
  local rIdx = 1
  for i = 1, #winEntries - 1 do
    local eCur, eNext = winEntries[i], winEntries[i + 1]
    local matchedR = nil
    while rIdx <= #winResets and winResets[rIdx] <= eNext do
      if winResets[rIdx] >= eCur and not matchedR then
        matchedR = winResets[rIdx]
      end
      rIdx = rIdx + 1
    end
    consumes[#consumes + 1] = matchedR or eNext
  end
  if #winEntries > 0 then
    local lastE = winEntries[#winEntries]
    while rIdx <= #winResets do
      if winResets[rIdx] >= lastE then
        consumes[#consumes + 1] = winResets[rIdx]
        break
      end
      rIdx = rIdx + 1
    end
  end
  return consumes
end

local function IsEntryStillInside(charKey, charData, e)
  if not e or not e.inside then
    return false
  end
  local curKey = DS.CharKey and DS.CharKey() or nil
  if charKey and charKey ~= "_cur" and curKey and charKey ~= curKey then
    return false
  end
  local cur = charData and charData.current
  if not cur or not cur.inside then
    return false
  end
  if cur.entryAt and e.at and cur.entryAt ~= e.at then
    return false
  end
  return true
end

-- 清空服务器爆本受限标记（成功进入副本或超过受限时间时调用）
function DS.ClearServerBlock()
  if DS.db then
    DS.db.lockBlockedUntil = nil
    DS.db.lockBlockedAt = nil
    DS.db.lockBlockedUsed = nil
    DS.db.lockBlockedReason = nil
  end
end

-- 读取当前账号级服务器受限到期时刻（过期自动清除）
function DS.GetServerBlockUntil(now)
  now = now or time()
  local u = DS.db and tonumber(DS.db.lockBlockedUntil) or nil
  if u and u > now then
    return u
  end
  if u and DS.db then
    DS.db.lockBlockedUntil = nil
    DS.db.lockBlockedReason = nil
  end
  return nil
end

-- 获取当前队伍/团队成员集合（不含自己，用于识别换队进新进度）
local function GetGroupRoster()
  local inRaid = type(IsInRaid) == "function" and IsInRaid()
  local inGroup = type(IsInGroup) == "function" and IsInGroup()
  if not (inRaid or inGroup) then
    return nil
  end
  local set = {}
  local me = type(UnitName) == "function" and UnitName("player") or nil
  local pre, maxN = inRaid and "raid" or "party", inRaid and 40 or 4
  for i = 1, maxN do
    local ok, nm = pcall(UnitName, pre .. i)
    if ok and Text(nm) and nm ~= "" and nm ~= me then
      set[nm] = true
    end
  end
  return set
end

-- 获取当前队伍/团队队长名字（兼容小队/团队）
local function GetGroupLeader()
  local inRaid = type(IsInRaid) == "function" and IsInRaid()
  local inGroup = type(IsInGroup) == "function" and IsInGroup()
  if not (inRaid or inGroup) or type(UnitIsGroupLeader) ~= "function" then
    return nil
  end
  local okMe, isMe = pcall(UnitIsGroupLeader, "player")
  if okMe and isMe then
    local okN, nm = pcall(UnitName, "player")
    if okN and Text(nm) and nm ~= "" then return nm end
  end
  local pre, maxN = inRaid and "raid" or "party", inRaid and 40 or 4
  for i = 1, maxN do
    local unit = pre .. i
    local okL, isL = pcall(UnitIsGroupLeader, unit)
    if okL and isL then
      local okN, nm = pcall(UnitName, unit)
      if okN and Text(nm) and nm ~= "" then return nm end
    end
  end
  return nil
end

-- 统计两份队伍名单重合度：返回 共同队友数, 旧人数, 新人数, 重合比例
local function RosterOverlap(a, b)
  local ca, cb, common = 0, 0, 0
  if type(a) == "table" then
    for k in pairs(a) do
      ca = ca + 1
      if type(b) == "table" and b[k] then
        common = common + 1
      end
    end
  end
  if type(b) == "table" then
    for _ in pairs(b) do
      cb = cb + 1
    end
  end
  local denom = math.max(ca, cb)
  return common, ca, cb, denom > 0 and (common / denom) or 1
end

-- 两个队伍名单是否完全换人（均单人=false；单人与有队互切=true；全员无交集=true；有任意共同队友=false）
local function RosterTotallyChanged(a, b)
  if (a == nil) ~= (b == nil) then
    return true
  end
  if a == nil then
    return false
  end
  for k in pairs(a) do
    if b[k] then
      return false
    end
  end
  return next(a) ~= nil or next(b) ~= nil
end

-- 检查某角色 entries[group] 中是否存在指定 entryAt 的未过期记录
local function FindEntryByAt(charData, group, entryAt)
  if not charData or not group or not entryAt or type(charData.entries) ~= "table" then
    return nil
  end
  local list = charData.entries[group]
  if type(list) ~= "table" then
    return nil
  end
  for i = #list, 1, -1 do
    if list[i].at == entryAt then
      return list[i]
    end
  end
  return nil
end

-- 全账号跨所有五人本共享的爆本状态（当设置 lockGlobal=true 时启用，如国服无限服/怀旧服全号全本共享限制）
function DS.GlobalLockStatus(now)
  now = now or time()
  local s = DS.db and DS.db.settings
  if not s then
    return nil
  end
  local window = s.window * 60
  local limit = math.max(1, s.limit)
  local byReset = s.lockByReset == true
  local byLeave = s.lockByLeave == true
  local allEntries = {}
  local allConsumes = {}
  local activeSlots = {}
  local lastAny = nil

  local chars = (DS.db and type(DS.db.chars) == "table" and DS.db.chars) or {}
  if not next(chars) and DS.data then
    chars = { _cur = DS.data }
  end
  local curKey = DS.CharKey and DS.CharKey() or nil
  for charKey, charData in pairs(chars) do
    if type(charData) == "table" and type(charData.entries) == "table" then
      local shortChar = (charKey ~= "_cur" and curKey and charKey ~= curKey) and DS.DisplayCharName(charKey) or nil
      for group, list in pairs(charData.entries) do
        local winEntries = {}
        local isDungeon = false
        for _, e in ipairs(list) do
          if DS.IsInstanceType(e.type) then
            isDungeon = true
          end
          if (e.type ~= "raid" or s.countRaids) and DS.IsInstanceType(e.type) then
            local stillInside = byLeave and IsEntryStillInside(charKey, charData, e)
            local refAt = byLeave and (e.leftAt or e.leftWorldAt or e.at) or e.at
            if stillInside or (now - refAt < window) then
              winEntries[#winEntries + 1] = refAt
              allEntries[#allEntries + 1] = refAt
              activeSlots[#activeSlots + 1] = {
                slotRow = true,
                group = group,
                charKey = charKey,
                name = (type(e.name) == "string" and e.name ~= "") and e.name or group,
                char = shortChar,
                at = e.at,
                leftAt = e.leftAt or e.leftWorldAt,
                inside = stillInside,
                expiresAt = stillInside and nil or (refAt + window),
                window = s.window,
              }
            end
            if not lastAny or e.at > lastAny then
              lastAny = e.at
            end
          end
        end
        if isDungeon and byReset and #winEntries > 0 then
          table.sort(winEntries)
          local rlog = (type(charData.resetLog) == "table" and charData.resetLog[group]) or {}
          local winResets = {}
          for _, rt in ipairs(rlog) do
            if now - rt < window then
              winResets[#winResets + 1] = rt
            end
          end
          table.sort(winResets)
          for _, ct in ipairs(CollectResetConsumes(winEntries, winResets)) do
            allConsumes[#allConsumes + 1] = ct
          end
        end
      end
    end
  end
  table.sort(allEntries)
  table.sort(allConsumes)
  table.sort(activeSlots, function(a, b)
    if a.inside ~= b.inside then return not a.inside end
    local ea, eb = a.expiresAt or 0, b.expiresAt or 0
    if ea ~= eb then return ea < eb end
    return (a.at or 0) < (b.at or 0)
  end)

  local used = #allEntries
  local usedResets = #allConsumes
  local blocked, nextAt, nextLeft
  if byLeave then
    local leaveRefs = {}
    local activeCount = 0
    for _, sl in ipairs(activeSlots) do
      if sl.inside then
        activeCount = activeCount + 1
      elseif sl.expiresAt then
        leaveRefs[#leaveRefs + 1] = sl.expiresAt - window
      end
    end
    table.sort(leaveRefs)
    used = activeCount + #leaveRefs
    blocked = used >= limit
    local oldest = leaveRefs[1]
    nextAt = oldest and (oldest + window) or nil
    nextLeft = oldest and math.max(0, oldest + window - now) or 0
  elseif byReset then
    blocked = usedResets >= limit
    local oldest = allConsumes[1]
    nextAt = oldest and (oldest + window) or nil
    nextLeft = oldest and math.max(0, oldest + window - now) or 0
  else
    blocked = used >= limit
    local oldest = allEntries[1]
    nextAt = oldest and (oldest + window) or nil
    nextLeft = oldest and math.max(0, oldest + window - now) or 0
  end
  local srvUntil = DS.GetServerBlockUntil(now)
  local serverBlocked = false
  if srvUntil then
    -- 若触发受限时的本地占用数已满额(>= limit)，而现在已有老记录过期释放(used < limit)，自动解除陈旧的受限标记
    local prevUsed = DS.db and tonumber(DS.db.lockBlockedUsed) or nil
    if prevUsed and prevUsed >= limit and used < limit then
      DS.ClearServerBlock()
      srvUntil = nil
    -- 兜底：若当前窗口内只剩 0~1 条记录且受限发生时间距离最早那条的 expiresAt 明显不符（如错锁到最新一条 +60 分钟）
    elseif used < limit and #activeSlots > 0 and activeSlots[1].expiresAt and srvUntil >= activeSlots[1].expiresAt - 5 and not (DS.db and DS.db.lockBlockedUsed) then
      DS.ClearServerBlock()
      srvUntil = nil
    else
      serverBlocked = true
      blocked = true
      if not nextAt or srvUntil > nextAt then
        nextAt = srvUntil
        nextLeft = math.max(0, srvUntil - now)
      end
    end
  end
  return {
    group = "全本共享",
    used = used,
    usedResets = usedResets,
    resetMode = byReset,
    leaveMode = byLeave,
    globalMode = true,
    limit = limit,
    window = window,
    last = lastAny,
    blocked = blocked,
    serverBlocked = serverBlocked,
    nextAt = nextAt,
    nextLeft = nextLeft,
    resetLeft = 0,
    resetDone = true,
    dungeon = true,
    activeSlots = activeSlots,
  }
end

-- 某个副本现在的爆本状态：window 分钟内进了几次（或重置了几次）、按规则现在能不能进、最早什么时候空出一次
function DS.LockStatus(group, now)
  now = now or time()
  local s = DS.db.settings
  local window = s.window * 60
  local limit = math.max(1, s.limit)
  local byReset = s.lockByReset == true
  local list = (DS.data and DS.data.entries[group]) or {}
  local used, oldest, last = 0, nil, nil
  local byLeave = s.lockByLeave == true
  local winEntries = {}
  local anyInside = false
  for _, e in ipairs(list) do
    local stillInside = byLeave and IsEntryStillInside(nil, DS.data, e)
    local refAt = byLeave and (e.leftAt or e.leftWorldAt or e.at) or e.at
    if stillInside or (now - refAt < window) then
      used = used + 1
      winEntries[#winEntries + 1] = refAt
      if stillInside then
        anyInside = true
      elseif not oldest or refAt < oldest then
        oldest = refAt
      end
    end
    if not last or e.at > last then
      last = e.at
    end
  end
  table.sort(winEntries)

  local blocked, nextAt, nextLeft
  local usedResets = 0
  if byReset then
    -- 按“重置次数”计算（例如无限服 1 小时可重置 1 次）：
    -- 第 1 次进本占用初始进度（不消耗重置）；点重置或进入第 2+ 次新本才真正消耗 1 次重置名额，并从消耗时刻起算 window 冷却
    local rlog = (DS.data and DS.data.resetLog and DS.data.resetLog[group]) or {}
    local winResets = {}
    for _, rt in ipairs(rlog) do
      if now - rt < window then
        winResets[#winResets + 1] = rt
      end
    end
    table.sort(winResets)

    local consumes = CollectResetConsumes(winEntries, winResets)
    table.sort(consumes)
    usedResets = #consumes
    blocked = usedResets >= limit
    local oldestConsume = consumes[1]
    nextAt = oldestConsume and (oldestConsume + window) or nil
    nextLeft = oldestConsume and math.max(0, oldestConsume + window - now) or 0
  else
    blocked = used >= limit
    nextAt = oldest and (oldest + window) or nil
    nextLeft = oldest and math.max(0, oldest + window - now) or 0
  end
  local srvUntil = DS.GetServerBlockUntil(now)
  local serverBlocked = false
  if srvUntil then
    -- 若触发受限时的本地占用数已满额(>= limit)，而现在已有老记录过期释放(used < limit)，自动解除陈旧的受限标记
    local prevUsed = DS.db and tonumber(DS.db.lockBlockedUsed) or nil
    if prevUsed and prevUsed >= limit and used < limit then
      DS.ClearServerBlock()
      srvUntil = nil
    -- 兜底：若当前窗口内只剩 0~1 条记录且受限发生时间距离最早那条的 expiresAt 明显不符（如错锁到最新一条 +60 分钟）
    elseif used < limit and #activeSlots > 0 and activeSlots[1].expiresAt and srvUntil >= activeSlots[1].expiresAt - 5 and not (DS.db and DS.db.lockBlockedUsed) then
      DS.ClearServerBlock()
      srvUntil = nil
    else
      serverBlocked = true
      blocked = true
      if not nextAt or srvUntil > nextAt then
        nextAt = srvUntil
        nextLeft = math.max(0, srvUntil - now)
      end
    end
  end
  -- 自动重置：副本在“这一轮”第一次进本的 resetMinutes 分钟后重置，之后再进去就是新的一轮。
  -- 进去一下就出来、隔一会儿又进去，只要离这一轮的第一次还不到 resetMinutes 分钟，算同一轮；
  -- 离上一次到期已经过了（或者服务器说了“已重置”）以后的第一次进本，才算新一轮。
  -- 举例子（按 30 分钟算）：16:56 进去一下就出来、17:08 又进去一下、17:26 正式去打——
  -- 16:56 那一轮到 17:26 就到期了，17:26 这次是新一轮，到 17:56 才重置
  local resetSecs = math.max(1, tonumber(s.resetMinutes) or 30) * 60
  local saidAt = DS.data and DS.data.resetAt and DS.data.resetAt[group] or nil
  local allAt = DS.data and DS.data.resetAt and DS.data.resetAt["*"] or nil
  if allAt and (not saidAt or allAt > saidAt) then
    saidAt = allAt
  end
  local times = {}
  for _, e in ipairs(list) do
    times[#times + 1] = e.at
  end
  table.sort(times)
  local resetFrom
  for _, at in ipairs(times) do
    if not resetFrom or at >= resetFrom + resetSecs or (saidAt and saidAt > resetFrom and at >= saidAt) then
      resetFrom = at -- 新的一轮
    end
  end
  local resetDone = resetFrom ~= nil and (now >= resetFrom + resetSecs or (saidAt ~= nil and saidAt > resetFrom))
  -- 是不是副本：进本记录里带着类型的看类型；老版本记的没有类型，就看历史记录里、或者正在打的这一趟里有没有它
  -- （野外区域以前也被记进来过，不算）
  local dungeon = false
  for _, e in ipairs(list) do
    if DS.IsInstanceType(e.type) then
      dungeon = true
    end
  end
  if not dungeon then
    dungeon = DS.KnownDungeon(group)
  end
  return {
    group = group, used = used, usedResets = usedResets, resetMode = byReset, leaveMode = byLeave, limit = limit, window = window, last = last,
    blocked = blocked,
    serverBlocked = serverBlocked,
    nextAt = nextAt, -- 最近这一次过期的时刻
    nextLeft = nextLeft, -- 还有多久空出一次
    count = #list,
    resetAt = (resetFrom and not resetDone) and (resetFrom + resetSecs) or nil, -- 什么时候自动重置
    resetLeft = (resetFrom and not resetDone) and math.max(0, resetFrom + resetSecs - now) or 0, -- 还有多久自动重置
    resetDone = resetDone, -- 已经重置了（到时间了，或者服务器说过的）
    resetUsed = resetFrom ~= nil, -- 进过这个副本（面板上要不要列它）
    dungeon = dungeon, -- 是不是副本（不是的，面板和窗口都不列）
  }
end

function DS.PurgeEntries(now)
  if not DS.data then
    return
  end
  local keep = DS.db.settings.window * 60 * 2 -- 留两个窗口，够显示上一回是什么时候进的
  for group, list in pairs(DS.data.entries) do
    for i = #list, 1, -1 do
      if not (DS.db and DS.db.settings and DS.db.settings.lockByLeave and list[i].inside) and now - list[i].at > keep then
        table.remove(list, i)
      end
    end
    if #list == 0 then
      DS.data.entries[group] = nil
    end
  end
  if type(DS.data.resetLog) == "table" then
    for group, rlog in pairs(DS.data.resetLog) do
      for i = #rlog, 1, -1 do
        if now - rlog[i] > keep then
          table.remove(rlog, i)
        end
      end
      if #rlog == 0 then
        DS.data.resetLog[group] = nil
      end
    end
  end
end

-- 历史记录里（或者正在打的这一趟里）有没有打过这个副本
function DS.KnownDungeon(group)
  local data = DS.data
  if not data then
    return false
  end
  local run = data.current
  if run and DS.IsInstanceType(run.type) and DS.Group(run.name) == group then
    return true
  end
  local runs = data.runs or {}
  for i = #runs, 1, -1 do
    local r = runs[i]
    if DS.IsInstanceType(r.type) and DS.Group(r.name) == group then
      return true
    end
  end
  return false
end

-- 老版本把野外区域（贫瘠之地这种）也记进了爆本计时。进本记录里没有一条带着副本类型、历史记录里也没有
-- 打过它的，就不是副本：它的进本记录清掉，面板和窗口里也不再列。返回清掉了几个
function DS.DropOutdoorEntries()
  local data = DS.data
  if not data then
    return 0
  end
  local dropped = 0
  for group, list in pairs(data.entries or {}) do
    local keep = false
    for _, e in ipairs(list) do
      if DS.IsInstanceType(e.type) then
        keep = true
      end
    end
    if not keep and not DS.KnownDungeon(group) then
      data.entries[group] = nil
      if type(data.resetAt) == "table" then
        data.resetAt[group] = nil
      end
      DS.alerted[group] = nil
      dropped = dropped + 1
    end
  end
  return dropped
end

local function TouchEntryState(run, inside, nowTime)
  if not run or not DS.data or not DS.IsInstanceType(run.type) then
    return
  end
  local group = DS.Group(run.name)
  local list = DS.data.entries and DS.data.entries[group]
  if type(list) ~= "table" or #list == 0 then
    return
  end
  local target = nil
  if run.entryAt then
    for i = #list, 1, -1 do
      if list[i].at == run.entryAt then
        target = list[i]
        break
      end
    end
    -- 明确指定了 entryAt 但记录已过期或被删除时，不要误改同副本其他记录
    if not target then
      return
    end
  else
    target = list[#list]
  end
  if target then
    target.inside = inside and true or false
    if not inside then
      target.leftAt = math.max(target.leftAt or 0, nowTime or time())
    else
      target.leftAt = nil
      target.leftWorldAt = nil
    end
    run.entryAt = target.at
  end
end

-- 每进一次副本本都记下时刻，用来算爆本。只有副本才记（野外的区域没有“进了几次”一说）
function DS.RecordEntry(name, itype, entryAt)
  if itype == "raid" and not DS.db.settings.countRaids then
    return nil
  end
  if not DS.IsInstanceType(itype) then
    return nil
  end
  local now = entryAt or time()
  local group = DS.Group(name)
  local list = DS.data.entries[group]
  if type(list) ~= "table" then
    list = {}
    DS.data.entries[group] = list
  end
  local rec = { at = now, inside = true, leftAt = nil, name = name, type = itype }
  list[#list + 1] = rec
  DS.PurgeEntries(now)
  DS.alerted[group] = nil
  return rec
end

-- 手动纠偏 1：把当前（刚进来的这一趟）标记为新进度（补记 1 次进本）
function DS.MarkCurrentAsNewEntry()
  local run = DS.data and DS.data.current
  if not run or not DS.IsInstanceType(run.type) then
    DS.Print("当前不在副本进度中，无法标记。")
    return false
  end
  local now = time()
  local rec = DS.RecordEntry(run.name, run.type, now)
  if rec then
    run.entries = (run.entries or 0) + 1
    run.entryAt = rec.at
    DS.Print(string.format("已将当前 %s 记为新进度（累计 %d 次）。", RunTitle(run), run.entries))
    DS.Refresh()
    return true
  end
  return false
end

-- 手动纠偏 2：把当前这趟合并回上一条旧进度（撤销刚记的那次新进本）
function DS.MergeCurrentToPrevEntry()
  local run = DS.data and DS.data.current
  if not run or not DS.IsInstanceType(run.type) then
    DS.Print("当前不在副本进度中，无法合并。")
    return false
  end
  local group = DS.Group(run.name)
  local list = DS.data and DS.data.entries and DS.data.entries[group]
  if type(list) ~= "table" or #list < 2 then
    DS.Print("没有可合并的上一条同副本进度。")
    return false
  end
  for i = #list, 1, -1 do
    if (run.entryAt and list[i].at == run.entryAt) or i == #list then
      table.remove(list, i)
      break
    end
  end
  local prev = list[#list]
  if prev then
    prev.inside = run.inside and true or false
    if prev.inside then
      prev.leftAt = nil
      prev.leftWorldAt = nil
    end
    run.entryAt = prev.at
  end
  run.entries = math.max(1, (run.entries or 1) - 1)
  DS.Print(string.format("已将当前 %s 合并为旧进度，不重复计入爆本。", RunTitle(run)))
  DS.Refresh()
  return true
end

-- 手动纠偏 3：直接在主窗口将同副本被拆开的两条槽位合并为一条（支持点击任意一条、支持本内/已出本/跨角色）
function DS.MergeSlotWithPrev(group, entryAt, charKey)
  local charData = (charKey and DS.db and DS.db.chars and DS.db.chars[charKey]) or DS.data
  if not group or not charData or type(charData.entries) ~= "table" then
    return false
  end
  local list = charData.entries[group]
  if type(list) ~= "table" or #list < 2 then
    DS.Print("没有可合并的同副本重复进度。")
    return false
  end
  local idx = #list
  if entryAt then
    for i = #list, 1, -1 do
      if list[i].at == entryAt then
        idx = i
        break
      end
    end
  end
  -- 若点击的是较早那条（idx == 1），则与紧邻的下一条（idx + 1）合并
  local targetIdx = idx > 1 and (idx - 1) or 2
  local removeIdx = idx > 1 and idx or 2
  local keepIdx = idx > 1 and (idx - 1) or 1
  local removed = table.remove(list, removeIdx)
  local kept = list[keepIdx]
  if kept and removed then
    kept.at = math.min(kept.at or removed.at, removed.at or kept.at)
    if kept.inside or removed.inside then
      kept.inside = true
      kept.leftAt = nil
      kept.leftWorldAt = nil
    else
      local l1 = kept.leftAt or kept.leftWorldAt or 0
      local l2 = removed.leftAt or removed.leftWorldAt or 0
      local maxL = math.max(l1, l2)
      if maxL > 0 then
        kept.leftAt = maxL
      end
      kept.inside = false
    end
    local run = charData.current
    if run and DS.Group(run.name) == group and (run.entryAt == removed.at or removed.inside) then
      run.entryAt = kept.at
      run.entries = math.max(1, (run.entries or 1) - 1)
    end
  end
  DS.Print(string.format("已将 %s 的两条重复进度合并为 1 条，不重复计入爆本。", group))
  DS.Refresh()
  return true
end

-- 手动纠偏 4：直接删除一条误记的爆本进度记录
function DS.DeleteLockSlot(group, entryAt, charKey)
  local charData = (charKey and DS.db and DS.db.chars and DS.db.chars[charKey]) or DS.data
  if not group or not charData or type(charData.entries) ~= "table" then
    return false
  end
  local list = charData.entries[group]
  if type(list) ~= "table" or #list == 0 then
    return false
  end
  local idx = nil
  if entryAt then
    for i = #list, 1, -1 do
      if list[i].at == entryAt then
        idx = i
        break
      end
    end
  end
  if not idx then
    idx = #list
  end
  local removed = table.remove(list, idx)
  if #list == 0 then
    charData.entries[group] = nil
  end
  local run = charData.current
  if run and removed and DS.Group(run.name) == group then
    if run.entryAt == removed.at then
      local last = list[#list]
      run.entryAt = last and last.at or nil
    end
    run.entries = math.max(0, (run.entries or 1) - 1)
  end
  local tStr = removed and removed.at and date("%H:%M", removed.at) or ""
  DS.Print(string.format("已删除 %s%s 的一条爆本进度。", group, tStr ~= "" and ("（" .. tStr .. "）") or ""))
  DS.Refresh()
  return true
end

-- 最近进过的那个副本（猜“爆本”提示说的是哪一个）
function DS.LastGroup()
  local best, bestAt = nil, 0
  for group, list in pairs(DS.data and DS.data.entries or {}) do
    for _, e in ipairs(list) do
      if e.at > bestAt then
        best, bestAt = group, e.at
      end
    end
  end
  return best
end

local CORPSE_FINALIZE = 600 -- 灭团跑尸时延长出本缓冲至 10 分钟，避免跑尸超过 20 秒断趟或重记爆本

-- 存在多个独立大门（同名同 ID）的副本，需要通过入口子区域区分不同分区（如厄运东/西/北、血色各区、玛拉顿橙/紫门）
local MULTI_WING_GROUPS = {
  ["厄运之槌"] = true,
  ["血色修道院"] = true,
  ["玛拉顿"] = true,
}

local function CurrentSubZone()
  return ZoneText(rawget(_G, "GetSubZoneText"))
end

local function RecordSubZone(run)
  if not run or not run.inside then
    return
  end
  local sub = CurrentSubZone()
  if sub ~= "" then
    run.subZones = run.subZones or {}
    run.subZones[sub] = true
  end
end

local function IsResetSince(group, since)
  if not since or not DS.data or type(DS.data.resetAt) ~= "table" then
    return false
  end
  local gAt = DS.data.resetAt[group]
  if gAt and gAt >= since then
    return true
  end
  local allAt = DS.data.resetAt["*"]
  if allAt and allAt >= since then
    return true
  end
  return false
end

-- 已知五人本最终首领（击杀后若非跑尸出本并回城整备，极高概率是已经全通，再次进本视为新 CD）
local FINAL_BOSS_NAMES = {
  ["巴扎兰"] = true, ["吞噬者穆坦努斯"] = true, ["艾德温·范克里夫"] = true, ["大法师阿鲁高"] = true,
  ["阿库麦尔"] = true, ["巴基尔·斯瑞德"] = true, ["麦克尼尔·瑟玛普拉格"] = true,
  ["卡尔加·刺肋"] = true, ["寒冰之王亚门纳尔"] = true, ["大检察官怀特迈恩"] = true,
  ["阿扎达斯"] = true, ["乌克兹·沙顶"] = true, ["瑟莱德丝公主"] = true, ["伊兰尼库斯的阴影"] = true,
  ["达格兰·索瑞森大帝"] = true, ["维姆萨拉克"] = true, ["达基萨斯将军"] = true,
  ["奥兹恩"] = true, ["托塞德林王子"] = true, ["戈多克大王"] = true, ["黑暗院长加丁"] = true,
  ["巴纳扎尔"] = true, ["瑞文戴尔男爵"] = true,
}

local MAX_SAME_CD_SPAN = 5400 -- 同一非跑尸趟次超过 90 分钟后不再无限连环续接，防止多趟滚雪球合并成一条

local CAPITAL_CITIES = {
  ["奥格瑞玛"] = true, ["雷霆崖"] = true, ["幽暗城"] = true, ["银月城"] = true,
  ["暴风城"] = true, ["铁炉堡"] = true, ["达纳苏斯"] = true, ["埃索达"] = true,
  ["沙塔斯城"] = true, ["达拉然"] = true, ["藏宝海湾"] = true, ["加基森"] = true, ["棘齿城"] = true,
  ["Orgrimmar"] = true, ["Thunder Bluff"] = true, ["Undercity"] = true, ["Silvermoon City"] = true,
  ["Stormwind City"] = true, ["Ironforge"] = true, ["Darnassus"] = true, ["The Exodar"] = true,
  ["Shattrath City"] = true, ["Dalaran"] = true,
}

local function IsInCapitalCity()
  local z = DS.Trim(ZoneText(GetRealZoneText))
  if z ~= "" and CAPITAL_CITIES[z] then
    return true
  end
  local sz = DS.Trim(ZoneText(GetZoneText))
  if sz ~= "" and CAPITAL_CITIES[sz] then
    return true
  end
  return false
end

local function IsPlayerDeadOrGhost()
  local d = type(UnitIsDeadOrGhost) == "function" and UnitIsDeadOrGhost("player") == true
  local g = type(UnitIsGhost) == "function" and UnitIsGhost("player") == true
  return d or g
end

-- 离开副本后在主城修理/卖店时给最近 30 分钟内的 activeCD 打上标记，辅助识别“全通回城整备→新开一趟”
local function NoteCityService(nowTime)
  local data = DS.data
  if not data then
    return
  end
  local now = nowTime or time()
  if data.current and not data.current.inside and data.current.corpseRun and not IsPlayerDeadOrGhost() then
    data.current.corpseRun = nil
  end
  if type(data.activeCD) ~= "table" then
    return
  end
  if data.current and data.current.inside then
    return
  end
  local maxAge = math.max(1, tonumber(DS.db and DS.db.settings and DS.db.settings.resetMinutes) or 30) * 60
  for _, cd in pairs(data.activeCD) do
    if type(cd) == "table" and cd.leftAt and now >= cd.leftAt and (now - cd.leftAt) <= maxAge then
      cd.cityServiceAt = now
      cd.corpseRun = nil
    end
  end
end

local function SaveActiveCD(run, now)
  if not run or not DS.data or not DS.IsInstanceType(run.type) then
    return
  end
  local group = DS.Group(run.name)
  DS.data.activeCD = DS.data.activeCD or {}
  local prev = DS.data.activeCD[group]
  local firstAt = run.cdFirstAt or run.startedAt or now
  local subZones = CopyTable(run.subZones or {})
  local bossDone = {}
  local bossCount = 0
  local clearedHint = false
  local lastBossAt = nil
  if type(run.bossNames) == "table" then
    for _, bn in ipairs(run.bossNames) do
      if Text(bn) and bn ~= "" and bn ~= "首领" and not bossDone[bn] then
        bossDone[bn] = true
        bossCount = bossCount + 1
        if FINAL_BOSS_NAMES[bn] then
          clearedHint = true
        end
      end
    end
  end
  if type(run.bossDone) == "table" then
    for bn, ok in pairs(run.bossDone) do
      if ok and Text(bn) and bn ~= "" and bn ~= "首领" and not bossDone[bn] then
        bossDone[bn] = true
        bossCount = bossCount + 1
        if FINAL_BOSS_NAMES[bn] then
          clearedHint = true
        end
      end
    end
  end
  if type(run.bossKills) == "table" then
    for _, bk in ipairs(run.bossKills) do
      local bat = type(bk) == "table" and tonumber(bk.at) or nil
      if bat and (not lastBossAt or bat > lastBossAt) then
        lastBossAt = bat
      end
    end
  end
  if bossCount >= 4 and not run.corpseRun then
    clearedHint = true
  end
  if prev and prev.name == run.name and prev.type == run.type and prev.diff == run.diff
    and (prev.id == nil or run.id == nil or prev.id == run.id)
    and not IsResetSince(group, prev.leftAt) and prev.firstAt and prev.firstAt < firstAt then
    firstAt = prev.firstAt
    if type(prev.subZones) == "table" then
      for k, v in pairs(prev.subZones) do
        if v then subZones[k] = true end
      end
    end
    if type(prev.bossDone) == "table" then
      for bn, ok in pairs(prev.bossDone) do
        if ok and not bossDone[bn] then
          bossDone[bn] = true
          bossCount = bossCount + 1
          if FINAL_BOSS_NAMES[bn] then clearedHint = true end
        end
      end
    end
    if prev.clearedHint and not run.corpseRun then
      clearedHint = true
    end
  end
  local curRoster = GetGroupRoster()
  local curLeader = GetGroupLeader()
  DS.data.activeCD[group] = {
    name = run.name, type = run.type, id = run.id, diff = run.diff,
    firstAt = firstAt, leftAt = now, corpseRun = run.corpseRun or nil,
    subZones = subZones,
    roster = curRoster and CopyTable(curRoster) or nil,
    leader = curLeader,
    bossDone = next(bossDone) and bossDone or nil,
    bossCount = bossCount > 0 and bossCount or nil,
    lastBossAt = lastBossAt,
    clearedHint = clearedHint or nil,
    entryAt = run.entryAt,
  }
  DS.cdRoster = DS.cdRoster or {}
  DS.cdRoster[group] = curRoster
end

local function IsSameActiveCD(info, now, isLogin)
  if not info or not DS.data or type(DS.data.activeCD) ~= "table" then
    return nil
  end
  local group = DS.Group(info.name)
  local cd = DS.data.activeCD[group]
  if type(cd) ~= "table" then
    return nil
  end
  if cd.name ~= info.name or cd.type ~= info.type or cd.diff ~= info.diff then
    return nil
  end
  if cd.id ~= nil and info.id ~= nil and cd.id ~= info.id then
    return nil
  end
  local function clearCD()
    DS.data.activeCD[group] = nil
    if DS.cdRoster then DS.cdRoster[group] = nil end
  end
  if IsResetSince(group, cd.leftAt) then
    clearCD()
    return nil
  end
  local resetSecs = math.max(1, tonumber(DS.db and DS.db.settings and DS.db.settings.resetMinutes) or 30) * 60
  local awaySecs = cd.leftAt and math.max(0, now - cd.leftAt) or 0
  if cd.leftAt and awaySecs >= resetSecs then
    clearCD()
    return nil
  end
  -- 非登录情况下，先检查单趟总跨度与全通/主城整备信号
  if not isLogin then
    if DS.leftGroupInside then
      clearCD()
      DS.leftGroupInside = false
      return nil
    end
    -- 1. 超过 90 分钟跨度且非跑尸重进：禁止无限滚雪球续接合并
    if not cd.corpseRun and cd.firstAt and (now - cd.firstAt) >= MAX_SAME_CD_SPAN then
      clearCD()
      return nil
    end
    -- 2. 已击杀尾王或 >=4 个首领且非跑尸出本：离开 >= 3 分钟或回主城修理/卖店，判定为已通本开启新 CD
    local hadCityService = cd.cityServiceAt and cd.leftAt and cd.cityServiceAt >= cd.leftAt
    if not cd.corpseRun and cd.clearedHint and (awaySecs >= 180 or hadCityService) then
      clearCD()
      return nil
    end
    -- 3. 队伍指纹对比（优先内存，重载/重登后回退持久化存档中的 cd.roster）
    local prevRoster = (DS.cdRoster and DS.cdRoster[group] ~= nil) and DS.cdRoster[group] or cd.roster
    local curRoster = GetGroupRoster()
    local curLeader = GetGroupLeader()
    if prevRoster ~= nil then
      if RosterTotallyChanged(prevRoster, curRoster) then
        clearCD()
        return nil
      end
      local common, ca, cb, ratio = RosterOverlap(prevRoster, curRoster)
      local changedCount = math.max(ca, cb) - common
      -- 队长变更且队友重合度低于 50%：判定换了新队/新 CD
      if cd.leader and curLeader and cd.leader ~= curLeader and ratio < 0.5 then
        clearCD()
        return nil
      end
      -- 非跑尸出本，离开 >= 3 分钟且换掉了至少 2 人（重合度 < 60%）：判定为新队/新 CD
      if not cd.corpseRun and awaySecs >= 180 and changedCount >= 2 and ratio < 0.6 then
        clearCD()
        return nil
      end
      -- 回过主城修理/卖店，且队伍有变动或离开 >= 5 分钟：视为新开一趟
      if not cd.corpseRun and hadCityService and (changedCount > 0 or awaySecs >= 300) then
        clearCD()
        return nil
      end
    elseif not cd.corpseRun and hadCityService and awaySecs >= 300 then
      clearCD()
      return nil
    end
  end
  -- 同名同 ID 多翼副本（如厄运东→厄运北）：不重置直接换门进另一个翼，按子区域识别为新进度
  if MULTI_WING_GROUPS[group] and type(cd.subZones) == "table" and next(cd.subZones) then
    local sub = CurrentSubZone()
    if sub ~= "" and not cd.subZones[sub] then
      return nil
    end
  end
  -- 必须确认爆本记录里确实已有这个副本更早的进本记录，才视作沿用同一 CD
  local list = DS.data.entries and DS.data.entries[group]
  if type(list) ~= "table" or #list == 0 then
    return nil
  end
  return cd
end

-- 将已保存的历史记录（同 CD）重新还原为进行中的 run，避免同一 CD 被拆成多条记录
-- 同时保存轻量 reopenSnap：一旦本内再次遇到已击杀首领（硬证），立即无损拆分为新 CD！
local function ReopenRun(rec, info, sameCD, now, curMoney)
  local items = {}
  local recorded = {}
  local vline = DS.ValuableLine()
  for _, it in ipairs(rec.items or {}) do
    local id = type(it) == "table" and it[1] or nil
    local n = type(it) == "table" and (tonumber(it[2]) or 0) or 0
    if id and n > 0 then
      items[id] = (items[id] or 0) + n
      local mp = DS.MarketPrice(id)
      if mp and mp > vline then
        recorded[id] = (recorded[id] or 0) + n
      end
    end
  end
  local bossNames = CopyTable(rec.bossNames or {})
  local bossKills = CopyTable(rec.bossKills or {})
  local group = CopyTable(rec.group or {})
  local bossDone = {}
  local prevBossDone = {}
  for _, bname in ipairs(bossNames) do
    if Text(bname) and bname ~= "" and bname ~= "首领" then
      bossDone[bname] = true
      prevBossDone[bname] = true
    end
  end
  if curMoney == nil then
    curMoney = SyncLastMoney(false)
  end
  local snap = next(prevBossDone) and {
    prevRec = CopyTable(rec),
    prevBossDone = prevBossDone,
    reopenAt = now,
    baseSecs = rec.secs or 0,
    baseCoin = rec.coin or 0,
    baseQuest = rec.quest or 0,
    baseItems = CopyTable(items),
  } or nil
  return {
    name = info.name, type = info.type, diff = info.diff, id = info.id or rec.id,
    startedAt = rec.at or now, cdFirstAt = rec.cdFirstAt or sameCD.firstAt or rec.at,
    secs = rec.secs or 0, syncAt = now, outsideSince = nil, inside = true,
    entries = math.max(1, rec.entries or 1), coin = rec.coin or 0, quest = rec.quest or 0,
    vendor = 0, repair = 0, startMoney = curMoney,
    bosses = rec.bosses or 0, bossNames = bossNames, bossKills = bossKills, bossSeen = {}, bossDone = bossDone, bossAt = {},
    group = group,
    items = items, valuablesRecorded = recorded,
    subZones = CopyTable(sameCD.subZones or {}),
    reopenSnap = snap,
  }
end

-- 当续接中的副本检测到“已真实击杀过的首领再次出现/开战/被击杀”（100% 物理铁证新 CD）时，
-- 无损还原上一趟记录回历史，并把本次重进以来的增量拆分为一条全新的独立副本记录。
function DS.SplitReopenedRun(run, reasonBoss)
  if not run or type(run.reopenSnap) ~= "table" then
    return false
  end
  local snap = run.reopenSnap
  run.reopenSnap = nil
  local data = DS.data
  if not data then
    return false
  end
  data.runs = data.runs or {}
  local prevRec = snap.prevRec
  if type(prevRec) == "table" then
    local inserted = false
    for i = #data.runs, 1, -1 do
      if (data.runs[i].at or 0) <= (prevRec.at or 0) then
        table.insert(data.runs, i + 1, prevRec)
        inserted = true
        break
      end
    end
    if not inserted then
      table.insert(data.runs, 1, prevRec)
    end
    while #data.runs > (DS.db and DS.db.settings and DS.db.settings.maxRuns or 300) do
      table.remove(data.runs, 1)
    end
  end
  local prevAt = prevRec and prevRec.at or run.startedAt
  -- 仅保留自 reopenAt 起算的新 CD 增量
  local now = time()
  local newItems = {}
  local baseItems = type(snap.baseItems) == "table" and snap.baseItems or {}
  for id, qty in pairs(run.items or {}) do
    local diff = (tonumber(qty) or 0) - (tonumber(baseItems[id]) or 0)
    if diff > 0 then
      newItems[id] = diff
    end
  end
  run.startedAt = snap.reopenAt or now
  run.cdFirstAt = run.startedAt
  run.secs = math.max(0, (run.secs or 0) - (snap.baseSecs or 0))
  run.coin = (run.coin or 0) - (snap.baseCoin or 0)
  run.quest = math.max(0, (run.quest or 0) - (snap.baseQuest or 0))
  run.items = newItems
  run.valuablesRecorded = {}
  run.bosses = 0
  run.bossNames = {}
  run.bossKills = {}
  run.bossDone = {}
  run.lastName = nil
  run.lastBossAt = nil
  run.entries = 0
  run.entryAt = nil
  local group = DS.Group(run.name)
  if type(data.activeCD) == "table" then
    data.activeCD[group] = nil
  end
  if DS.cdRoster then
    DS.cdRoster[group] = nil
  end
  DS.Enter(run)
  DS.Print(string.format("检测到已击杀首领 [%s] 再次出现：判定为新 CD 的%s，已自动拆出新记录（上一趟 %s 已独立保留）。",
    tostring(reasonBoss or "首领"), RunTitle(run), date("%H:%M", prevAt or now)))
  DS.Refresh()
  return true
end

local function TakeSameCDRun(info, sameCD)
  local runs = DS.data and DS.data.runs
  if type(runs) ~= "table" then
    return nil
  end
  for i = #runs, 1, -1 do
    local r = runs[i]
    if r.name == info.name and r.type == info.type and (r.diff or "") == (info.diff or "") then
      if (r.cdFirstAt and r.cdFirstAt == sameCD.firstAt) or (r.at == sameCD.firstAt) then
        return table.remove(runs, i)
      end
    end
  end
  return nil
end

-- 新的一趟
-- first：登录时人已经在副本里（接着算，不算新进一次）
-- noEntry：这一趟是重新开始计的（右键菜单“重置本次”），人没有出去再进来，不多记一次进本
local function Begin(info, first, noEntry)
  if DS.data and DS.data.farm then
    DS.FinishFarm(false)
  end
  local now = time()
  local curMoney = SyncLastMoney(false)
  local run = {
    name = info.name, type = info.type, diff = info.diff, id = info.id,
    startedAt = now, secs = 0, syncAt = now, outsideSince = nil, inside = true,
    entries = 0, coin = 0, quest = 0, vendor = 0, repair = 0, startMoney = curMoney,
    bosses = 0, bossNames = {}, bossKills = {}, bossSeen = {}, bossDone = {}, bossAt = {},
    group = {},
    items = {},
  }
  DS.data.current = run
  DS.CaptureGroup(run)
  RecordSubZone(run)
  DS.ApplyAutoSwitchScope(true)
  if noEntry then
    -- 不算又进了一次
  elseif first then
    local minSec = math.max(10, tonumber(DS.db and DS.db.settings and DS.db.settings.minRun) or 60)
    DS.Print(string.format("进游戏时你已经在%s里，已开始计时（停留满 %d 秒或有击杀/拾取将自动计入爆本；如只是上线离开请直接出本）。", RunTitle(run), minSec))
  else
    local sameCD = IsSameActiveCD(info, now, false)
    if sameCD then
      DS.ClearServerBlock()
      local prevRec = TakeSameCDRun(info, sameCD)
      if prevRec then
        run = ReopenRun(prevRec, info, sameCD, now, curMoney)
        DS.data.current = run
        TouchEntryState(run, true, now)
        DS.Print(string.format("回到未重置的%s：合并入 %s 的记录继续统计（同一 CD 不拆开、不重复计入爆本）。", RunTitle(run), date("%H:%M", run.startedAt)))
      else
        run.cdFirstAt = sameCD.firstAt
        run.entries = math.max(1, run.entries or 1)
        TouchEntryState(run, true, now)
        DS.Print(string.format("回到未重置的%s：沿用 %s 的进本计时（同一 CD 不重复计入爆本）。", RunTitle(run), date("%H:%M", sameCD.firstAt or now)))
      end
    else
      if DS.data.activeCD then
        DS.data.activeCD[DS.Group(info.name)] = nil
      end
      if DS.cdRoster then
        DS.cdRoster[DS.Group(info.name)] = nil
      end
      DS.Enter(run)
    end
  end
end

-- 右键菜单“重置本次”：这一趟不记了，马上从头再计。
-- 用时、金币、首领、拾取都从 0 起；进本的次数不变（人没有出去再进来）
function DS.ResetRun()
  local run = DS.data.current
  if not run then
    return false
  end
  Begin({ name = run.name, type = run.type, id = run.id, diff = run.diff }, false, true)
  DS.data.current.manual = run.manual
  DS.data.current.entries = run.entries
  DS.Refresh()
  return true
end

function DS.Enter(run)
  local now = time()
  local s = DS.db and DS.db.settings
  -- 成功进入副本：说明服务器已放行，立即解除先前的“服务器受限”标记
  DS.ClearServerBlock()
  if s and s.lockGlobal and not DS.manual and DS.IsInstanceType(run.type) and (run.type ~= "raid" or s.countRaids) then
    local g = DS.GlobalLockStatus(now)
    if g and (g.used or 0) >= (g.limit or 2) then
      run.entries = math.max(1, run.entries or 0)
      -- 仅在同副本确有未过期的旧记录时才绑定并更新其状态，绝不篡改别的副本记录
      local grp = DS.Group(run.name)
      local list = DS.data and DS.data.entries and DS.data.entries[grp]
      local latest = type(list) == "table" and list[#list] or nil
      if latest and (now - (latest.at or 0)) < (s.window or 60) * 60 then
        run.entryAt = latest.at
        TouchEntryState(run, true, now)
      end
      if run.entries == 1 then
        DS.Print(string.format("开始计时：%s（名额已满 %d/%d 仍成功进本：判定为重进旧进度，不重复占名额）。", RunTitle(run), g.used, g.limit))
      end
      return
    end
  end
  run.entries = run.entries + 1
  local rec = DS.RecordEntry(run.name, run.type, now)
  if rec then
    run.entryAt = rec.at
  end
  DS.leftGroupInside = false
  DS.cdRoster = DS.cdRoster or {}
  DS.cdRoster[DS.Group(run.name)] = GetGroupRoster()
  if run.entries == 1 then
    DS.Print(string.format("开始计时：%s。", RunTitle(run)))
  end
end

-- 把到现在为止在副本里待的时间记到 run.secs 上。在副本里时每秒记一次，
-- 这样 /reload 以后接着算：存档里留着的就是准确的用时
local function Sync(run, now)
  if run.inside then
    run.secs = (run.secs or 0) + math.max(0, now - (run.syncAt or now))
    RecordSubZone(run)
    -- 上线时人已在副本里（未经过传送门，初始未记爆本）：一旦在副本里实际开始打本（待满 minRun 秒或有击杀/拾取），自动补记本次进本时间与名额
    local s = DS.db and DS.db.settings
    if (run.entries or 0) == 0 and not run.entryAt and not DS.manual
      and DS.IsInstanceType(run.type) and (run.type ~= "raid" or (s and s.countRaids)) then
      local minSec = math.max(10, tonumber(s and s.minRun) or 60)
      local hasActivity = (run.secs or 0) >= minSec or (run.bosses or 0) > 0 or (run.coin or 0) > 0 or (type(run.items) == "table" and next(run.items) ~= nil)
      if hasActivity then
        local at = run.startedAt or now
        local canRecord = true
        if s and s.lockGlobal then
          local g = DS.GlobalLockStatus(now)
          if g and (g.used or 0) >= (g.limit or 2) then
            canRecord = false
          end
        end
        run.entries = 1
        if canRecord then
          local rec = DS.RecordEntry(run.name, run.type, at)
          if rec then
            run.entryAt = rec.at
            DS.Print(string.format("已自动补记当前 %s 的进本爆本记录（开始于 %s）。", RunTitle(run), date("%H:%M", rec.at)))
          end
        end
      end
    end
  end
  run.syncAt = now
end

-- 出去了一小会儿又回来（修装备、跑尸）：接着算同一次，在外面待的时间不计。
-- 如果出去期间副本没有被重置，回的是同一个副本进度，不消耗新的爆本次数（避免超过 1 小时后跑尸/修装重新拉回 60 分钟）
local function Reenter(run)
  local now = time()
  local leftAt = run.outsideSince
  local group = DS.Group(run.name)
  -- 若出本期间已触发重置（无论手动点击或系统消息），绝不续接旧趟：立即结算旧趟并开启全新记录
  if IsResetSince(group, leftAt or run.syncAt or run.startedAt) then
    if DS.data and DS.data.activeCD then
      DS.data.activeCD[group] = nil
    end
    if DS.cdRoster then
      DS.cdRoster[group] = nil
    end
    local info = { name = run.name, type = run.type, diff = run.diff, id = run.id }
    DS.Finish(run, false, true)
    Begin(info, false)
    return
  end
  run.inside, run.syncAt, run.outsideSince, run.leftWorldAt = true, now, nil, nil
  run.corpseRun, run.deadAt = nil, nil
  SyncLastMoney(false)
  DS.ApplyAutoSwitchScope(true)
  DS.ClearServerBlock()
  TouchEntryState(run, true, now)
end

local function Leave(run, now)
  Sync(run, now)
  run.inside, run.outsideSince, run.leftWorldAt = false, now, nil
  DS.ApplyAutoSwitchScope(false)
  local deadOrGhost = IsPlayerDeadOrGhost()
  local recentDeath = run.deadAt and (now - run.deadAt <= 180)
  if deadOrGhost or (recentDeath and not IsInCapitalCity()) then
    run.corpseRun = true
  else
    run.corpseRun = nil
  end
  TouchEntryState(run, false, now)
  SaveActiveCD(run, now)
end

-- 副本内死亡时打个标记，方便出本跑尸时识别为灭团重进
function DS.OnPlayerDead()
  local run = DS.data and DS.data.current
  if run and run.inside then
    run.deadAt = time()
  end
end

-- 职业中文名与标准职业色兜底（用于副本队友记录展示）
DS.CLASS_LABEL = {
  WARRIOR = "战士",
  PALADIN = "圣骑士",
  HUNTER = "猎人",
  ROGUE = "潜行者",
  PRIEST = "牧师",
  DEATHKNIGHT = "死亡骑士",
  SHAMAN = "萨满",
  MAGE = "法师",
  WARLOCK = "术士",
  MONK = "武僧",
  DRUID = "德鲁伊",
  DEMONHUNTER = "恶魔猎手",
  EVOKER = "唤魔师",
}

local CLASS_HEX_FALLBACK = {
  WARRIOR = "|cffc79c6e",
  PALADIN = "|cfff58cba",
  HUNTER = "|cffabd473",
  ROGUE = "|cfffff569",
  PRIEST = "|cffffffff",
  DEATHKNIGHT = "|cffc41f3b",
  SHAMAN = "|cff0070de",
  MAGE = "|cff69ccf0",
  WARLOCK = "|cff9482c9",
  MONK = "|cff00ff96",
  DRUID = "|cffff7d0a",
  DEMONHUNTER = "|cffa330c9",
  EVOKER = "|cff33937f",
}

function DS.ClassLabel(classFile)
  if type(classFile) ~= "string" or classFile == "" then return "未知" end
  local up = string.upper(classFile)
  return DS.CLASS_LABEL[up] or classFile
end

function DS.ClassHex(classFile)
  if type(classFile) ~= "string" or classFile == "" then return "|cffc8d0dc" end
  local up = string.upper(classFile)
  if type(RAID_CLASS_COLORS) == "table" and type(RAID_CLASS_COLORS[up]) == "table" then
    local c = RAID_CLASS_COLORS[up]
    if c.colorStr and c.colorStr ~= "" then
      return "|c" .. c.colorStr
    end
    local r = math.floor(math.max(0, math.min(1, tonumber(c.r) or 1)) * 255 + 0.5)
    local g = math.floor(math.max(0, math.min(1, tonumber(c.g) or 1)) * 255 + 0.5)
    local b = math.floor(math.max(0, math.min(1, tonumber(c.b) or 1)) * 255 + 0.5)
    return string.format("|cff%02x%02x%02x", r, g, b)
  end
  return CLASS_HEX_FALLBACK[up] or "|cffc8d0dc"
end

-- 将 src 中的队友按角色 ID 去重合并进 dst（保留顺序，上限 45 人覆盖 40 人团换人）
local function MergeGroupList(dst, src)
  if type(dst) ~= "table" then dst = {} end
  if type(src) ~= "table" then return dst end
  local idx = {}
  for i, m in ipairs(dst) do
    if type(m) == "table" and m.name and m.name ~= "" then
      idx[m.name] = i
    end
  end
  for _, m in ipairs(src) do
    if type(m) == "table" and type(m.name) == "string" and m.name ~= "" then
      local pos = idx[m.name]
      if pos then
        if (not dst[pos].class or dst[pos].class == "") and type(m.class) == "string" and m.class ~= "" then
          dst[pos].class = string.upper(m.class)
        end
      elseif #dst < 45 then
        dst[#dst + 1] = {
          name = m.name,
          class = (type(m.class) == "string" and m.class ~= "") and string.upper(m.class) or nil,
        }
        idx[m.name] = #dst
      end
    end
  end
  return dst
end

-- 采集当前队伍/团队中的队友 ID 与职业（排除自己，跨服拼接 服务器名 防重名）
function DS.CaptureGroup(run)
  if type(run) ~= "table" then return end
  if type(GetNumGroupMembers) ~= "function" then return end
  local n = tonumber(GetNumGroupMembers()) or 0
  if n <= 1 then return end
  local isRaid = type(IsInRaid) == "function" and IsInRaid()
  local prefix = isRaid and "raid" or "party"
  local maxUnits = isRaid and n or math.min(4, n)
  local found = {}
  for i = 1, maxUnits do
    local unit = prefix .. i
    local exists = (type(UnitExists) ~= "function") or UnitExists(unit)
    local isSelf = (type(UnitIsUnit) == "function") and UnitIsUnit(unit, "player")
    if exists and not isSelf and type(UnitName) == "function" then
      local okN, name, realm = pcall(UnitName, unit)
      if okN and type(name) == "string" and name ~= "" and name ~= "未知目标" and name ~= "Unknown" then
        local fullName = (type(realm) == "string" and realm ~= "") and (name .. "-" .. realm) or name
        local classFile
        if type(UnitClass) == "function" then
          local okC, _, cf = pcall(UnitClass, unit)
          if okC and type(cf) == "string" and cf ~= "" then
            classFile = string.upper(cf)
          end
        end
        found[#found + 1] = { name = fullName, class = classFile }
      end
    end
  end
  if #found > 0 then
    run.group = MergeGroupList(run.group, found)
  end
end

-- 只有从队伍中完全离开（有队 -> 单人）且不在副本内时，才清除原队伍留下的 CD 缓存；
-- 队伍里正常拉人/加人/换人（如 3->4->5 或 0->2）不清空 activeCD，避免回同 CD 被误拆成新爆本
local lastGroupCount
function DS.OnGroupChanged()
  local n = (type(GetNumGroupMembers) == "function" and GetNumGroupMembers()) or 0
  local run = DS.data and DS.data.current
  if run and run.inside and n > 1 then
    DS.CaptureGroup(run)
  end
  if lastGroupCount ~= nil and lastGroupCount > 0 and n == 0 then
    if run and run.inside then
      DS.leftGroupInside = true
    else
      if DS.data and type(DS.data.activeCD) == "table" then
        DS.data.activeCD = {}
      end
      DS.cdRoster = {}
    end
  end
  lastGroupCount = n
end

-- 到此为止，记进历史。quiet 为真时不往聊天栏报（下线的时候）
function DS.Finish(run, quiet, noSaveCD)
  local data = DS.data
  if not data or data.current ~= run then
    return
  end
  data.current = nil
  run.reopenSnap = nil
  local outAt = run.outsideSince or time()
  local grpKey = DS.Group(run.name)
  if not noSaveCD and not IsResetSince(grpKey, outAt) then
    SaveActiveCD(run, outAt)
  end
  local secs = math.floor((run.secs or 0) + 0.5)
  -- 高价值掉落先记下来：太短、没记进历史的一趟，捡到值钱的东西也算
  local valuables, valuableGold = DS.RecordValuables(run, run.startedAt)
  if secs < DS.db.settings.minRun then
    if not quiet then
      DS.Print(string.format("%s 只待了 %s，没有记进历史。", RunTitle(run), DS.Clock(secs)))
    end
    DS.Refresh()
    return
  end
  local loot, items, unpriced = DS.ValueItems(run)
  local vendorLoot = DS.VendorLootValue(run)
  DS.CaptureGroup(run)
  local grp = (type(run.group) == "table" and #run.group > 0) and CopyTable(run.group) or nil
  local rec = {
    at = run.startedAt, endAt = time(), cdFirstAt = run.cdFirstAt or run.startedAt,
    name = run.name, type = run.type, diff = run.diff, id = run.id,
    secs = secs, coin = run.coin or 0, quest = run.quest or 0, vendorLoot = vendorLoot,
    bosses = run.bosses, bossNames = run.bossNames, bossKills = run.bossKills,
    group = grp,
    loot = loot, items = items, unpriced = unpriced, entries = run.entries, itemCount = DS.ItemCount(run),
    valuables = #valuables > 0 and #valuables or nil, valuableGold = #valuables > 0 and valuableGold or nil, -- 高价值掉落几件、一共值多少
  }
  if DS.AssignRecordUID then
    DS.AssignRecordUID("run", rec, DS.key, data.runs)
  end
  data.runs[#data.runs + 1] = rec
  if DS.TouchSync then
    DS.TouchSync("run", DS.key)
  end
  while #data.runs > DS.db.settings.maxRuns do
    table.remove(data.runs, 1)
  end
  DS.last = rec
  if not quiet and DS.db.settings.announce then
    DS.Print(DS.RunLine(rec))
  end
  -- 这个副本过一会儿能再进了，到时候提醒一声
  local status = DS.LockStatus(DS.Group(run.name))
  if status.blocked and status.nextAt then
    DS.alerted[status.group] = status.nextAt
  end
  DS.Refresh()
end

function DS.FinishNow(run, now, first, quiet)
  if run.inside then
    if not first then
      Leave(run, now)
    else
      -- 上线时人已经不在里面了：最后那一段不知道什么时候出去的，最多按 RESUME_GAP 秒算；
      -- 并把 outsideSince 设为真正的离线/离开时刻 now，避免 SaveActiveCD 错用上线时刻导致软重置判定失灵
      run.secs = (run.secs or 0) + math.min(RESUME_GAP, math.max(0, now - (run.syncAt or now)))
      run.inside = false
      run.outsideSince = now
      run.leftWorldAt = nil
      TouchEntryState(run, false, now)
    end
  end
  DS.ApplyAutoSwitchScope(false)
  DS.Finish(run, quiet)
end

-- ---------------------------------------------------------------------------
-- 野外跨界相连区域统一引擎（相连区组 + 怪物族群/生物类型 + 掉落指纹 + 历史合并）
-- ---------------------------------------------------------------------------
DS.FARM_LINKED_ZONES = {
  { ["死木兽穴"] = true, ["海加尔山"] = true, ["费伍德森林"] = true },
  { ["木喉要塞"] = true, ["冬泉谷"] = true },
  { ["东瘟疫之地"] = true, ["西瘟疫之地"] = true },
  { ["燃烧平原"] = true, ["灼热峡谷"] = true, ["黑石山"] = true },
  { ["希利苏斯"] = true, ["安其拉"] = true },
  { ["逆风小径"] = true, ["暮色森林"] = true, ["悲伤沼泽"] = true },
  { ["诅咒之地"] = true, ["悲伤沼泽"] = true },
  { ["荆棘谷"] = true, ["藏宝海湾"] = true },
}

-- 提取怪物族群前缀（UTF-8 中文取前 2 个汉字，如“死木”；英文取首词，如“Deadwood”）
function DS.ExtractMobPrefix(mobName)
  if not Text(mobName) then return nil end
  local s = DS.Trim(mobName)
  if s == "" then return nil end
  local b1 = string.byte(s, 1)
  if b1 and b1 >= 128 then
    local chars = {}
    local idx, len = 1, #s
    while idx <= len and #chars < 2 do
      local c = string.byte(s, idx)
      local step = 1
      if c >= 240 then step = 4
      elseif c >= 224 then step = 3
      elseif c >= 192 then step = 2 end
      chars[#chars + 1] = string.sub(s, idx, math.min(len, idx + step - 1))
      idx = idx + step
    end
    if #chars >= 2 then
      local pre = table.concat(chars)
      if pre ~= "" and pre ~= "未知" then return pre end
    end
    return s
  end
  local word = s:match("^([A-Za-z]+)")
  if word and #word >= 3 then return word end
  return nil
end

function DS.AreLinkedFarmZones(zonesMap, curZone)
  if type(zonesMap) ~= "table" or not Text(curZone) or curZone == "" then return false end
  if zonesMap[curZone] then return true end
  for _, grp in ipairs(DS.FARM_LINKED_ZONES or {}) do
    if grp[curZone] then
      for z, ok in pairs(zonesMap) do
        if ok and grp[z] then
          return true
        end
      end
    end
  end
  return false
end

function DS.FormatFarmName(zonesMap, fallback)
  local list = {}
  if type(zonesMap) == "table" then
    for z, ok in pairs(zonesMap) do
      if ok and Text(z) and z ~= "" and z ~= "野外区域" then
        list[#list + 1] = z
      end
    end
  end
  if #list == 0 then return (Text(fallback) and fallback ~= "") and fallback or "野外区域" end
  if #list == 1 then return list[1] end
  table.sort(list)
  if #list == 2 then
    return list[1] .. "·" .. list[2]
  end
  return list[1] .. "·" .. list[2] .. "等"
end

function DS.FormatFarmMobTag(prefixes, types)
  local bestPre, bestPreN = nil, 0
  if type(prefixes) == "table" then
    for k, v in pairs(prefixes) do
      local n = tonumber(v) or 0
      if n > bestPreN then bestPre, bestPreN = k, n end
    end
  end
  local bestType, bestTypeN = nil, 0
  if type(types) == "table" then
    for k, v in pairs(types) do
      local n = tonumber(v) or 0
      if n > bestTypeN then bestType, bestTypeN = k, n end
    end
  end
  if bestPre and bestType then return bestPre .. " · " .. bestType end
  return bestPre or bestType or nil
end

function DS.RecordFarmMob(farm, info)
  if not farm or type(info) ~= "table" then return end
  farm.mobs = farm.mobs or {}
  farm.mobPrefixes = farm.mobPrefixes or {}
  farm.mobTypes = farm.mobTypes or {}
  if Text(info.name) and info.name ~= "" then
    farm.mobs[info.name] = (farm.mobs[info.name] or 0) + 1
  end
  if Text(info.prefix) and info.prefix ~= "" then
    farm.mobPrefixes[info.prefix] = (farm.mobPrefixes[info.prefix] or 0) + 1
  end
  if Text(info.ctype) and info.ctype ~= "" then
    farm.mobTypes[info.ctype] = (farm.mobTypes[info.ctype] or 0) + 1
  end
end

function DS.CaptureFarmMob(unit)
  unit = unit or "target"
  if type(UnitExists) ~= "function" then return nil end
  local okE, ex = pcall(UnitExists, unit)
  if not (okE and DS.Usable(ex) and ex) then return nil end
  if type(UnitIsPlayer) == "function" then
    local okP, isP = pcall(UnitIsPlayer, unit)
    if okP and DS.Usable(isP) and isP then return nil end
  end
  -- 仅采样敌对或已死亡可拾取的目标
  local isHostile = false
  if type(UnitCanAttack) == "function" then
    local okA, canAtk = pcall(UnitCanAttack, "player", unit)
    if okA and DS.Usable(canAtk) and canAtk then isHostile = true end
  end
  local isDead = false
  if type(UnitIsDead) == "function" then
    local okD, d = pcall(UnitIsDead, unit)
    if okD and DS.Usable(d) and d then isDead = true end
  end
  if not isHostile and not isDead then return nil end

  local ctype = nil
  if type(UnitCreatureType) == "function" then
    local okT, rawT = pcall(UnitCreatureType, unit)
    if okT and DS.Usable(rawT) and Text(rawT) and rawT ~= "" then
      if rawT == "小动物" or rawT == "Critter" then return nil end
      ctype = DS.Trim(rawT)
    end
  end

  local name = nil
  if type(UnitName) == "function" then
    local okN, rawN = pcall(UnitName, unit)
    if okN and DS.Usable(rawN) and Text(rawN) and rawN ~= "" then
      name = DS.Trim(rawN)
    end
  end
  if not name and not ctype then return nil end

  local now = time()
  local info = { name = name, prefix = DS.ExtractMobPrefix(name), ctype = ctype, at = now }
  DS._lastFarmMob = info
  local farm = DS.data and DS.data.farm
  if farm then
    local key = (name or "") .. "|" .. (ctype or "")
    if farm._lastMobKey ~= key or (now - (farm._lastMobAt or 0)) >= 2 then
      farm._lastMobKey = key
      farm._lastMobAt = now
      DS.RecordFarmMob(farm, info)
    end
  end
  return info
end

function DS.ShouldUnifyFarmZone(farm, curZone, itemID, now)
  if not farm or not Text(curZone) or curZone == "" then return false end
  farm.zones = farm.zones or { [farm.name or curZone] = true }
  if farm.zones[curZone] then return true end
  -- 层 1：相连野外刷怪区组
  if DS.AreLinkedFarmZones(farm.zones, curZone) then
    return true
  end
  now = now or time()
  local sinceLoot = math.max(0, now - (farm.lastLootAt or farm.startedAt or now))
  -- 层 2：怪物名 / 族群前缀 / 生物类型匹配
  local mob = DS._lastFarmMob
  if mob and (now - (mob.at or 0)) <= 15 then
    if mob.name and farm.mobs and farm.mobs[mob.name] then
      return true
    end
    if mob.prefix and farm.mobPrefixes and farm.mobPrefixes[mob.prefix] then
      return true
    end
    if mob.ctype and farm.mobTypes and farm.mobTypes[mob.ctype] and sinceLoot <= 90 then
      return true
    end
  end
  -- 层 3：掉落物品指纹匹配（120 秒内连续掉同种物品）
  if itemID and farm.items and farm.items[itemID] and sinceLoot <= 120 then
    return true
  end
  return false
end

local function FarmZonesMapFromRec(rec)
  local zm = {}
  if type(rec.zones) == "table" and #rec.zones > 0 then
    for _, z in ipairs(rec.zones) do
      if Text(z) and z ~= "" then zm[z] = true end
    end
  elseif Text(rec.name) and rec.name ~= "" then
    -- 兼容历史单区或已用 · 拼接过的名称
    for part in string.gmatch(rec.name, "[^·]+") do
      local p = DS.Trim(part)
      if p ~= "" and p ~= "野外区域" and p ~= "等" then
        p = p:gsub("等$", "")
        if p ~= "" then zm[p] = true end
      end
    end
    if next(zm) == nil then zm[rec.name] = true end
  end
  return zm
end

function DS.CanMergeFarmRecs(prev, rec, maxGap)
  if type(prev) ~= "table" or type(rec) ~= "table" then return false end
  maxGap = tonumber(maxGap) or 180
  local prevEnd = tonumber(prev.endAt) or ((tonumber(prev.at) or 0) + (tonumber(prev.secs) or 0))
  local recStart = tonumber(rec.at) or 0
  local gap = recStart - prevEnd
  if gap < -10 or gap > maxGap then return false end

  local zm1 = FarmZonesMapFromRec(prev)
  local zm2 = FarmZonesMapFromRec(rec)
  for z, ok in pairs(zm2) do
    if ok and (zm1[z] or DS.AreLinkedFarmZones(zm1, z)) then
      return true
    end
  end
  -- 族群前缀交集匹配
  if type(prev.mobPrefixes) == "table" and type(rec.mobPrefixes) == "table" then
    for k, v in pairs(rec.mobPrefixes) do
      if v and prev.mobPrefixes[k] then return true end
    end
  end
  return false
end

function DS.MergeFarmRecords(prev, rec)
  if type(prev) ~= "table" or type(rec) ~= "table" then return prev end
  local prevStart = tonumber(prev.at) or 0
  local prevEnd = tonumber(prev.endAt) or (prevStart + (tonumber(prev.secs) or 0))
  local recStart = tonumber(rec.at) or prevStart
  local recEnd = tonumber(rec.endAt) or (recStart + (tonumber(rec.secs) or 0))

  prev.at = (prevStart > 0 and recStart > 0) and math.min(prevStart, recStart) or (prevStart > 0 and prevStart or recStart)
  prev.endAt = math.max(prevEnd, recEnd)
  prev.secs = (tonumber(prev.secs) or 0) + (tonumber(rec.secs) or 0)
  prev.coin = (tonumber(prev.coin) or 0) + (tonumber(rec.coin) or 0)
  prev.loot = (tonumber(prev.loot) or 0) + (tonumber(rec.loot) or 0)
  prev.vendorLoot = (tonumber(prev.vendorLoot) or 0) + (tonumber(rec.vendorLoot) or 0)
  prev.itemCount = (tonumber(prev.itemCount) or 0) + (tonumber(rec.itemCount) or 0)
  prev.unpriced = (tonumber(prev.unpriced) or 0) + (tonumber(rec.unpriced) or 0)

  -- 合并区域集合并重算规范名称
  local zm = FarmZonesMapFromRec(prev)
  for z, ok in pairs(FarmZonesMapFromRec(rec)) do
    if ok then zm[z] = true end
  end
  local zList = {}
  for z, ok in pairs(zm) do if ok then zList[#zList + 1] = z end end
  table.sort(zList)
  prev.zones = zList
  prev.name = DS.FormatFarmName(zm, prev.name)

  -- 合并怪物特征
  prev.mobPrefixes = prev.mobPrefixes or {}
  prev.mobTypes = prev.mobTypes or {}
  for k, v in pairs(rec.mobPrefixes or {}) do
    prev.mobPrefixes[k] = (prev.mobPrefixes[k] or 0) + (tonumber(v) or 0)
  end
  for k, v in pairs(rec.mobTypes or {}) do
    prev.mobTypes[k] = (prev.mobTypes[k] or 0) + (tonumber(v) or 0)
  end
  prev.mobTag = DS.FormatFarmMobTag(prev.mobPrefixes, prev.mobTypes) or prev.mobTag or rec.mobTag

  -- 合并物品清单并按总价值保留 Top 10
  local byId = {}
  for _, it in ipairs(prev.items or {}) do
    if type(it) == "table" and it[1] then
      local cur = byId[it[1]]
      if cur then
        cur[2] = cur[2] + (tonumber(it[2]) or 0)
        cur[3] = cur[3] + (tonumber(it[3]) or 0)
      else
        byId[it[1]] = { it[1], tonumber(it[2]) or 0, tonumber(it[3]) or 0 }
      end
    end
  end
  for _, it in ipairs(rec.items or {}) do
    if type(it) == "table" and it[1] then
      local cur = byId[it[1]]
      if cur then
        cur[2] = cur[2] + (tonumber(it[2]) or 0)
        cur[3] = cur[3] + (tonumber(it[3]) or 0)
      else
        byId[it[1]] = { it[1], tonumber(it[2]) or 0, tonumber(it[3]) or 0 }
      end
    end
  end
  local mergedItems = {}
  for _, v in pairs(byId) do mergedItems[#mergedItems + 1] = v end
  table.sort(mergedItems, function(a, b)
    if (a[3] or 0) ~= (b[3] or 0) then return (a[3] or 0) > (b[3] or 0) end
    return (a[1] or 0) < (b[1] or 0)
  end)
  local top = {}
  for i = 1, math.min(10, #mergedItems) do top[i] = mergedItems[i] end
  prev.items = top
  return prev
end

function DS.MergeAdjacentFarms(charData, maxGap)
  if type(charData) ~= "table" or type(charData.farms) ~= "table" or #charData.farms < 2 then
    return 0
  end
  table.sort(charData.farms, function(a, b)
    return (tonumber(a and a.at) or 0) < (tonumber(b and b.at) or 0)
  end)
  local out = { charData.farms[1] }
  local mergedCount = 0
  for i = 2, #charData.farms do
    local cur = charData.farms[i]
    local prev = out[#out]
    if cur and prev and DS.CanMergeFarmRecs(prev, cur, maxGap or 180) then
      if DS.RecordTombstone then DS.RecordTombstone("farm", cur, DS.key) end
      DS.MergeFarmRecords(prev, cur)
      mergedCount = mergedCount + 1
    elseif cur then
      out[#out + 1] = cur
    end
  end
  if mergedCount > 0 then
    charData.farms = out
    DS.lastFarm = out[#out]
  end
  return mergedCount
end

-- 看一眼人在哪：进本了就开始计时，出本了先等一会儿（可能马上又回来）
function DS.StartFarm(zone)
  local data = DS.data
  if not data then return nil end
  local now = time()
  local z = (Text(zone) and zone ~= "") and zone or ZoneText(GetRealZoneText)
  if not z or z == "" then z = "野外区域" end
  local farm = {
    name = z, zones = { [z] = true }, type = "farm", startedAt = now, lastLootAt = now, secs = 0,
    coin = 0, quest = 0, vendor = 0, repair = 0, bosses = 0, items = {},
    mobs = {}, mobPrefixes = {}, mobTypes = {},
  }
  data.farm = farm
  if DS.CaptureFarmMob then
    local mob = DS.CaptureFarmMob("target")
    if not mob and DS._lastFarmMob and (now - (DS._lastFarmMob.at or 0)) <= 15 then
      DS.RecordFarmMob(farm, DS._lastFarmMob)
    end
  end
  DS.ApplyAutoSwitchScope(true)
  return farm
end

function DS.TouchFarm(nowTime, itemID)
  local data = DS.data
  if not data then return nil end
  local now = nowTime or time()
  if DS.CaptureFarmMob then
    DS.CaptureFarmMob("target")
  end
  local farm = data.farm
  if not farm then
    farm = DS.StartFarm()
  else
    local curZone = ZoneText(GetRealZoneText)
    farm.zones = farm.zones or { [farm.name or "野外区域"] = true }
    if curZone ~= "" and not farm.zones[curZone] then
      if farm.name == "野外区域" then
        farm.name = curZone
        farm.zones = { [curZone] = true }
        farm.zoneLeftAt = nil
      elseif DS.ShouldUnifyFarmZone(farm, curZone, itemID, now) then
        farm.zones[curZone] = true
        farm.zoneLeftAt = nil
        farm.name = DS.FormatFarmName(farm.zones, farm.name)
      else
        DS.FinishFarm(false)
        farm = DS.StartFarm(curZone)
      end
    elseif curZone ~= "" and farm.zones[curZone] then
      farm.zoneLeftAt = nil
    end
  end
  if farm then
    if DS._lastFarmMob and (now - (DS._lastFarmMob.at or 0)) <= 15 and not farm._lastMobKey then
      DS.RecordFarmMob(farm, DS._lastFarmMob)
    end
    farm.lastLootAt = now
    farm.secs = math.max(0, now - (farm.startedAt or now))
  end
  return farm
end

function DS.FinishFarm(quiet)
  local data = DS.data
  local farm = data and data.farm
  if not farm then return nil end
  data.farm = nil
  local now = time()
  local endAt = farm.lastLootAt or now
  local secs = math.max(0, endAt - (farm.startedAt or endAt))
  local valuables = DS.RecordValuables(farm, farm.startedAt or now)
  if secs < (DS.db and DS.db.settings and DS.db.settings.minRun or 60) and #valuables == 0 then
    if not (data.current and data.current.inside) then
      DS.ApplyAutoSwitchScope(false)
    end
    DS.Refresh()
    return nil
  end
  local loot, items, unpriced = DS.ValueItems(farm)
  local vendorLoot = DS.VendorLootValue(farm)
  local zList = {}
  for z, ok in pairs(farm.zones or {}) do
    if ok and Text(z) and z ~= "" and z ~= "野外区域" then zList[#zList + 1] = z end
  end
  table.sort(zList)
  local recName = #zList > 0 and DS.FormatFarmName(farm.zones, farm.name) or (farm.name or "野外区域")
  local rec = {
    at = farm.startedAt or now,
    endAt = endAt,
    name = recName,
    zones = (#zList > 0) and zList or nil,
    mobTag = DS.FormatFarmMobTag(farm.mobPrefixes, farm.mobTypes),
    mobPrefixes = (farm.mobPrefixes and next(farm.mobPrefixes)) and farm.mobPrefixes or nil,
    mobTypes = (farm.mobTypes and next(farm.mobTypes)) and farm.mobTypes or nil,
    type = "farm",
    secs = secs,
    coin = farm.coin or 0,
    quest = 0,
    vendorLoot = vendorLoot,
    bosses = 0,
    loot = loot,
    items = items,
    unpriced = unpriced,
    itemCount = DS.ItemCount(farm),
  }
  data.farms = data.farms or {}
  local prev = data.farms[#data.farms]
  if prev and DS.CanMergeFarmRecs and DS.CanMergeFarmRecs(prev, rec, 180) then
    DS.MergeFarmRecords(prev, rec)
    rec = prev
  else
    data.farms[#data.farms + 1] = rec
    while #data.farms > (DS.db and DS.db.settings and DS.db.settings.maxRuns or 300) do
      table.remove(data.farms, 1)
    end
  end
  DS.lastFarm = rec
  if not quiet and DS.db and DS.db.settings and DS.db.settings.announce ~= false then
    local totalSecs = tonumber(rec.secs) or secs
    local perHour = totalSecs >= 60 and DS.Gold((rec.coin + (rec.loot or 0)) * 3600 / totalSecs) or "-"
    DS.Print(string.format("野外Farm [%s] 结束：用时 %s，拾取金币 %s，拾取参考 %s（%s/小时）。",
      rec.name, DS.Clock(totalSecs), DS.Money(rec.coin, true), DS.Money(rec.loot or 0), perHour))
  end
  if not (data.current and data.current.inside) then
    DS.ApplyAutoSwitchScope(false)
  end
  DS.Refresh()
  return rec
end

function DS.DeleteFarm(rec)
  local farms = DS.data and DS.data.farms
  if not rec or type(farms) ~= "table" then return false end
  for i = #farms, 1, -1 do
    if farms[i] == rec then
      if DS.RecordTombstone then DS.RecordTombstone("farm", rec, DS.key) end
      table.remove(farms, i)
      if DS.lastFarm == rec then
        DS.lastFarm = farms[#farms]
      end
      DS.Refresh()
      return true
    end
  end
  return false
end

function DS.CheckZone()
  if not DS.ready or DS.manual then
    return
  end
  DS.data = DS.data or DS.Data()
  local info, pending = Where()
  if pending then
    -- 客户端已报告在副本内，但名称/类型尚未加载完成：保留 firstCheck 等待稍后重试，绝不误结算或漏检
    DS.zonePending = true
    return
  end
  DS.zonePending = false
  local first = DS.firstCheck
  DS.firstCheck = false
  local run = DS.data.current
  local now = time()
  if info then
    if run and run.name == info.name and run.type == info.type then
      -- 换了分区（副本编号变了）：人还在同一个副本里接着打，计时不断；
      -- 但服务器把再进一个分区算作又进了一次本，这里也要记一次，爆本的次数才对得上
      local otherWing = info.id ~= nil and run.id ~= nil and info.id ~= run.id
      if otherWing then
        run.id = info.id
        if run.diff ~= info.diff then
          run.diff = info.diff
        end
        DS.Enter(run)
        DS.Print(string.format("换到了%s的另一个分区：计时接着算，爆本的进本次数又记了一次（现在 %d 次）。", RunTitle(run), run.entries))
      elseif run.id == nil and info.id ~= nil then
        run.id = info.id
      end
      if first or run.leftWorldAt then
        local leftAt = run.leftWorldAt or run.syncAt or now
        local gap = math.max(0, now - leftAt)
        if gap < LOGOUT_RESUME then
          -- 小退、重载或短时间退出重登（间隔小于 5 分钟）：无缝接着上次的计时、金币、拾取和首领算，中间离线/读条那段不计入用时
          run.syncAt = now
          run.inside, run.outsideSince, run.leftWorldAt = true, nil, nil
          TouchEntryState(run, true, now)
          SyncLastMoney(false)
          DS.ApplyAutoSwitchScope(true)
        else
          -- 离线超过 5 分钟（如被系统送回副本门口仍在副本内）或上下线多次：
          -- 历史计时分段结算；爆本名额按完整爆本窗口（默认 60 分钟）保留，不因 30 分钟软重置提前丢弃旧 entryAt，避免误补记 2/2 假爆本；
          -- 若离线已超过整个爆本窗口（如下午离线晚上上线），旧名额已释放，不再延续旧 entryAt
          local s = DS.db and DS.db.settings
          local winSecs = math.max(60, (tonumber(s and s.window) or 60) * 60)
          local grp = DS.Group(info.name)
          local keepEntryAt = run.entryAt
          local keepEntries = math.max(0, run.entries or 0)
          local keepFirstAt = run.cdFirstAt or run.startedAt
          local keepSubZones = CopyTable(run.subZones or {})
          local keepRoster = DS.cdRoster and DS.cdRoster[grp] or nil
          local validEntry = keepEntryAt and FindEntryByAt(DS.data, grp, keepEntryAt) or nil
          local entryStillAlive = validEntry and (now - (validEntry.at or 0) < winSecs) and not IsResetSince(grp, validEntry.at)
          DS.FinishNow(run, leftAt, true, true)
          Begin(info, true)
          local cur = DS.data and DS.data.current
          if entryStillAlive then
            if cur then
              cur.entryAt = keepEntryAt
              cur.entries = math.max(1, keepEntries)
              cur.cdFirstAt = keepFirstAt
              cur.leftWorldAt = nil
              for k, v in pairs(keepSubZones) do
                if v then
                  cur.subZones = cur.subZones or {}
                  cur.subZones[k] = true
                end
              end
              if keepRoster ~= nil then
                DS.cdRoster = DS.cdRoster or {}
                DS.cdRoster[grp] = keepRoster
              end
              TouchEntryState(cur, true, now)
            end
          else
            if DS.data and DS.data.activeCD then
              DS.data.activeCD[grp] = nil
            end
            if DS.cdRoster then
              DS.cdRoster[grp] = nil
            end
            DS.PurgeEntries(now)
          end
        end
      elseif not run.inside then
        local grpKey = DS.Group(run.name)
        if IsResetSince(grpKey, run.outsideSince or run.syncAt or run.startedAt) then
          if DS.data and DS.data.activeCD then
            DS.data.activeCD[grpKey] = nil
          end
          if DS.cdRoster then
            DS.cdRoster[grpKey] = nil
          end
          DS.Finish(run, false, true)
          Begin(info, false)
        else
          Reenter(run)
        end
      end
    else
      if run then
        DS.FinishNow(run, first and (run.leftWorldAt or now) or now, first, first)
      end
      Begin(info, first)
    end
  elseif run and run.inside then
    if first then
      local leftAt = run.leftWorldAt or run.syncAt or now
      local gap = math.max(0, now - leftAt)
      if run.leftWorldAt and gap < LOGOUT_RESUME then
        -- 短时间小退后上线人在副本外：先保留 20 秒缓冲（马上跑回本里可继续算，否则 20 秒后自动记进历史）
        run.inside, run.outsideSince, run.leftWorldAt = false, now, nil
        SyncLastMoney(false)
        DS.ApplyAutoSwitchScope(false)
      else
        DS.FinishNow(run, run.leftWorldAt or now, true, run.leftWorldAt ~= nil)
      end
    else
      Leave(run, now)
    end
  elseif DS.data.farm then
    local farm = DS.data.farm
    local curZone = ZoneText(GetRealZoneText)
    farm.zones = farm.zones or { [farm.name or "野外区域"] = true }
    if curZone ~= "" and farm.name and farm.name ~= "野外区域" then
      if farm.zones[curZone] or (DS.AreLinkedFarmZones and DS.AreLinkedFarmZones(farm.zones, curZone)) then
        farm.zoneLeftAt = nil
      else
        farm.zoneLeftAt = farm.zoneLeftAt or now
      end
    end
  end
  DS.Refresh()
end

-- 小退、重载或退出游戏：先把已用时间同步保存并记下离开时刻，不立刻强行结束当前趟。
-- 若 5 分钟内重新登录仍在同一个副本里，直接无缝续接；超过 5 分钟再静默结算进历史
function DS.OnLeaving()
  local now = time()
  if DS.RecordAssetSnapshot then
    DS.RecordAssetSnapshot(now, true)
  end
  local run = DS.data and DS.data.current
  if not run then
    return
  end
  if run.inside then
    Sync(run, now)
    local grp = DS.IsInstanceType(run.type) and DS.Group(run.name) or nil
    local list = grp and DS.data and DS.data.entries and DS.data.entries[grp] or nil
    if type(list) == "table" and #list > 0 then
      local target = list[#list]
      if run.entryAt then
        for i = #list, 1, -1 do
          if list[i].at == run.entryAt then
            target = list[i]
            break
          end
        end
      end
      if target then
        target.leftWorldAt = now
      end
    end
  end
  run.leftWorldAt = now
end

function DS.Elapsed(run)
  if not run then
    return 0
  end
  local extra = run.inside and (time() - (run.syncAt or time())) or 0
  return math.floor((run.secs or 0) + extra + 0.5)
end

-- ---------------------------------------------------------------------------
-- 金币、背包真实台账、拾取
-- ---------------------------------------------------------------------------

local LEDGER_KEEP_DAYS = 60 -- 背包按天台账最多留多少天
local MAX_EXPENSES = 2000 -- 最多保留多少条花费/收入明细（扩容至 2000 防止高频拍卖制造角色月内挤掉早期明细）
local ARCHIVE_KEEP_DAYS = 90 -- 超过 90 天的零散明细自动/手动归档压缩
local EXPENSE_MERGE_WINDOW = 300 -- 5 分钟内同类别、同地点的连续收支（如连续卖灰/买材料/多次上架）合并为一条

DS.INCOME_LABEL = {
  auction = "拍卖行买卖",
  trade = "玩家交易",
  vendor = "商人卖店",
  quest = "任务金币",
  loot = "拾取金币",
  mail = "邮箱收款",
}

DS.EXPENSE_LABEL = {
  repair = "修理装备",
  merchant = "商人购买",
  auction = "拍卖行",
  mail = "邮箱",
  trade = "玩家交易",
  trainer = "学习技能",
  taxi = "飞行路线",
  other = "其他花费",
}

local function FrameShown(name)
  local f = _G[name]
  return f ~= nil and type(f.IsShown) == "function" and f:IsShown() == true
end

-- 当前金币变动属于哪一类：卖店、修理/商人消费、邮箱/拍卖行、交易、直接拾取
local function MoneyCategory(delta)
  local nowT = time()
  if delta < 0 and DS.lastSpendHint and DS.lastSpendHint.kind == "trade" and (nowT - (DS.lastSpendHint.at or 0)) <= 5 then
    return "trade"
  end
  if delta > 0 and DS.lastIncomeHint and DS.lastIncomeHint.kind == "trade" and (nowT - (DS.lastIncomeHint.at or 0)) <= 5 then
    return "trade"
  end
  if FrameShown("MerchantFrame") then
    return delta > 0 and "vendor" or "repair"
  end
  if FrameShown("MailFrame") or FrameShown("AuctionFrame") or FrameShown("AuctionHouseFrame") then
    return "mail"
  end
  if FrameShown("TradeFrame") then
    return "trade"
  end
  -- TradeFrame 在 TRADE_CLOSED 瞬间可能已先关闭，再用刚缓存的 pendingTrade 净金币差额兜底匹配
  local pt = DS.pendingTrade
  if pt and (nowT - (pt.at or 0)) <= 10 then
    local expectedDelta = (pt.takeMoney or 0) - (pt.giveMoney or 0)
    if expectedDelta ~= 0 and expectedDelta == delta then
      return "trade"
    end
  end
  return "loot"
end

-- 截取字符串中全角“（”或半角“(”之前的部分（避免在 Lua 字节级 [...] 字符集里放多字节中文括号导致误截汉字如“爱”）
local function BeforeParen(str)
  if type(str) ~= "string" then return nil end
  local p1 = str:find("（", 1, true)
  local p2 = str:find("(", 1, true)
  local cut = (p1 and p2 and math.min(p1, p2)) or p1 or p2
  return cut and str:sub(1, cut - 1) or str
end

-- 提取干净的角色名（剥离颜色码、括号注释与 " - 服务器名" 规范后缀，保留角色名自带后缀）
function DS.CleanCharShortName(name)
  if not Text(name) then return nil end
  local s = tostring(name):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]+:", ""):gsub("|r", "")
  s = DS.Trim(BeforeParen(s) or s)
  if s == "" then return nil end
  local nm = DS.SplitCharKey(s)
  nm = DS.Trim(nm or s)
  if DS.db and type(DS.db.chars) == "table" and nm:find("-", 1, true) then
    for k in pairs(DS.db.chars) do
      local kn = DS.SplitCharKey(k)
      if kn == nm then
        return (nm ~= "" and nm ~= "?") and nm or nil
      end
    end
  end
  return (nm ~= "" and nm ~= "?") and nm or nil
end

-- 判断角色名是否属于本账号下的其他已记录角色（支持跨服同名与同前缀不同后缀）
function DS.IsOwnAltName(name, excludeKey)
  local want = DS.CleanCharShortName(name)
  if not want or not DS.db or type(DS.db.chars) ~= "table" then
    return false, nil
  end
  for k, cd in pairs(DS.db.chars) do
    if type(k) == "string" and type(cd) == "table" and k ~= excludeKey then
      local ks, kr = DS.SplitCharKey(k)
      if ks == want or (kr ~= "" and (ks .. "-" .. kr) == want) then
        return true, k
      end
    end
  end
  return false, nil
end

-- 记录最近一次花费/收入动作的线索（通过安全的 hooksecurefunc 捕获：修理、商人买卖、拍卖行、邮件等）
function DS.NoteSpendHint(kind, detail, itemID, qty, internal)
  DS.lastSpendHint = {
    kind = kind,
    detail = detail,
    itemID = tonumber(itemID) or nil,
    qty = tonumber(qty) or nil,
    internal = internal and true or nil,
    at = time(),
  }
end

-- 从拍卖收入 detail/itemName 中提取纯净物品名（去掉方括号、数量后缀与“拍卖成功：”等前缀）
local function ExtractAuctionItemName(itemName, detail)
  local s = Text(itemName) and tostring(itemName) or nil
  if not s and Text(detail) then
    s = tostring(detail)
  end
  if not s then return nil end
  s = s:match("^拍卖行售出%s+(.-)%s*[×x]%d+$")
    or s:match("^拍卖行售出%s+(.+)$")
    or s:match("^拍卖成功：(.+)$")
    or s:match("^拍卖成功:%s*(.+)$")
    or s:match("^Auction successful:%s*(.+)$")
    or s
  local inLink = s:match("|h%[(.-)%]|h")
  if inLink and inLink ~= "" then
    s = inLink
  else
    s = s:gsub("^%[", ""):gsub("%]$", "")
  end
  s = DS.Trim(s:gsub("%s*[×x]%d+$", ""):gsub("%s*%(%d+%)$", ""))
  return (s and s ~= "") and s or nil
end

-- 根据物品名反查 itemID（用于“拍卖成功：骨火”等纯金币邮件无物品链接时精确绑定 itemID）
function DS.FindItemIDByName(itemName)
  local want = ExtractAuctionItemName(itemName, nil)
  if not want then return nil end
  -- 1. 游戏本地缓存
  if type(GetItemInfo) == "function" then
    local ok, _, link = pcall(GetItemInfo, want)
    if ok and Text(link) then
      local id = tonumber(link:match("|Hitem:(%-?%d+)"))
      if id and id > 0 then return id end
    end
  end
  -- 2. craftCosts 名字索引
  local cc = DS.db and DS.db.craftCosts
  if type(cc) == "table" then
    local e = cc["name:" .. want]
    if type(e) == "table" and tonumber(e.itemID) and tonumber(e.itemID) > 0 then
      return tonumber(e.itemID)
    end
  end
  -- 3. 全账号 valuables / bossKillLog / runs.bossKills.drops / runs.items / bank.items
  local function scanChar(cd)
    if type(cd) ~= "table" then return nil end
    for _, v in ipairs(cd.valuables or {}) do
      local id = tonumber(v.item)
      if id and id > 0 and ExtractAuctionItemName(DS.ItemName and DS.ItemName(id) or nil, nil) == want then
        return id
      end
    end
    for _, bk in ipairs(cd.bossKillLog or {}) do
      for _, dr in ipairs(bk.drops or {}) do
        local id = tonumber(dr.id)
        if id and id > 0 and ExtractAuctionItemName(dr.name, nil) == want then
          return id
        end
      end
    end
    for _, r in ipairs(cd.runs or {}) do
      for _, bk in ipairs(r.bossKills or {}) do
        for _, dr in ipairs(bk.drops or {}) do
          local id = tonumber(dr.id)
          if id and id > 0 and ExtractAuctionItemName(dr.name, nil) == want then
            return id
          end
        end
      end
      for _, it in ipairs(r.items or {}) do
        local id = type(it) == "table" and tonumber(it[1]) or nil
        if id and id > 0 and ExtractAuctionItemName(DS.ItemName and DS.ItemName(id) or nil, nil) == want then
          return id
        end
      end
    end
    if type(cd.bank) == "table" and type(cd.bank.items) == "table" then
      for id in pairs(cd.bank.items) do
        local nid = tonumber(id)
        if nid and nid > 0 and ExtractAuctionItemName(DS.ItemName and DS.ItemName(nid) or nil, nil) == want then
          return nid
        end
      end
    end
    return nil
  end
  if DS.db and type(DS.db.chars) == "table" then
    for _, cd in pairs(DS.db.chars) do
      local hit = scanChar(cd)
      if hit then return hit end
    end
  elseif DS.data then
    local hit = scanChar(DS.data)
    if hit then return hit end
  end
  return nil
end

local InvalidatePriceCaches, InvalidateSoldIndex

-- 将已确认的真实成交单价同步应用到全账号高价值掉落与历史副本记录中，并清除估价缓存
function DS.ApplyVerifiedSalePrice(itemID, itemName, unitPrice, soldAt)
  local u = math.floor((tonumber(unitPrice) or 0) + 0.5)
  if u <= 0 or not DS.db then return 0 end
  local id = tonumber(itemID)
  local wantName = ExtractAuctionItemName(itemName, nil)
  if not id and wantName then
    id = DS.FindItemIDByName(wantName)
  end
  if id then
    InvalidatePriceCaches(id)
  else
    InvalidatePriceCaches()
  end
  InvalidateSoldIndex()
  local updated = 0
  local function applyChar(cd)
    if type(cd) ~= "table" then return end
    for _, v in ipairs(cd.valuables or {}) do
      local vid = tonumber(v.item)
      local match = (id and vid == id)
        or (not id and wantName and vid and ExtractAuctionItemName(DS.ItemName and DS.ItemName(vid) or nil, nil) == wantName)
      if match and not (v.paid and v.paid > 0) and v.from ~= "trade" and v.from ~= "manual" then
        local n = math.max(1, tonumber(v.n) or 1)
        if v.price ~= u or v.from ~= "sold" then
          v.price = u
          v.v = math.floor(u * n + 0.5)
          v.from = "sold"
          updated = updated + 1
        end
      end
    end
    if id then
      for _, r in ipairs(cd.runs or {}) do
        if type(r.items) == "table" then
          local changed = false
          local newLoot = 0
          for _, it in ipairs(r.items) do
            if type(it) == "table" then
              if tonumber(it[1]) == id then
                local qty = math.max(1, tonumber(it[2]) or 1)
                local nv = math.floor(u * qty + 0.5)
                if tonumber(it[3]) ~= nv then
                  it[3] = nv
                  changed = true
                end
              end
              newLoot = newLoot + (tonumber(it[3]) or 0)
            end
          end
          if changed then
            r.loot = newLoot
            updated = updated + 1
          end
        end
      end
    end
  end
  if type(DS.db.chars) == "table" then
    for _, cd in pairs(DS.db.chars) do applyChar(cd) end
  else
    applyChar(DS.data)
  end
  return updated
end

-- 启动/手动同步：为历史中缺少 itemID 的拍卖成功记录补齐 itemID，并按最新成交价单次批量刷新（O(N+M)）
function DS.SyncSoldPrices()
  if not DS.db then return 0 end
  local latest = {}
  local hasAny = false
  local nameCache = {}
  local function scanCharIncomes(cd)
    if type(cd) ~= "table" then return end
    for _, inc in ipairs(cd.incomes or {}) do
      if type(inc) == "table" and inc.kind == "auction" and (tonumber(inc.amount) or 0) > 0 then
        local iname = ExtractAuctionItemName(inc.itemName, inc.detail)
        local iid = tonumber(inc.itemID)
        if not iid and iname then
          local cached = nameCache[iname]
          if cached == nil then
            cached = DS.FindItemIDByName(iname) or false
            nameCache[iname] = cached
          end
          if cached then
            iid = cached
            inc.itemID = iid
            inc.itemName = inc.itemName or iname
          end
        end
        if iid then
          local qty = math.max(1, tonumber(inc.qty) or 1)
          local unit = math.floor(tonumber(inc.amount) / qty + 0.5)
          local at = tonumber(inc.at) or 0
          if unit > 0 then
            local prev = latest[iid]
            if not prev or at >= prev.at then
              latest[iid] = { unit = unit, at = at }
              hasAny = true
            end
          end
        end
      end
    end
  end
  if type(DS.db.chars) == "table" then
    for _, cd in pairs(DS.db.chars) do scanCharIncomes(cd) end
  else
    scanCharIncomes(DS.data)
  end
  if not hasAny then return 0 end

  InvalidatePriceCaches()
  InvalidateSoldIndex()

  local synced = 0
  local function applyCharBatch(cd)
    if type(cd) ~= "table" then return end
    for _, v in ipairs(cd.valuables or {}) do
      local vid = tonumber(v.item)
      local info = vid and latest[vid] or nil
      if info and not (v.paid and v.paid > 0) and v.from ~= "trade" and v.from ~= "manual" then
        local n = math.max(1, tonumber(v.n) or 1)
        if v.price ~= info.unit or v.from ~= "sold" then
          v.price = info.unit
          v.v = math.floor(info.unit * n + 0.5)
          v.from = "sold"
          synced = synced + 1
        end
      end
    end
    for _, r in ipairs(cd.runs or {}) do
      if type(r.items) == "table" then
        local changed = false
        local newLoot = 0
        for _, it in ipairs(r.items) do
          if type(it) == "table" then
            local iid = tonumber(it[1])
            local info = iid and latest[iid] or nil
            if info then
              local qty = math.max(1, tonumber(it[2]) or 1)
              local nv = math.floor(info.unit * qty + 0.5)
              if tonumber(it[3]) ~= nv then
                it[3] = nv
                changed = true
              end
            end
            newLoot = newLoot + (tonumber(it[3]) or 0)
          end
        end
        if changed then
          r.loot = newLoot
          synced = synced + 1
        end
      end
    end
  end
  if type(DS.db.chars) == "table" then
    for _, cd in pairs(DS.db.chars) do applyCharBatch(cd) end
  else
    applyCharBatch(DS.data)
  end
  if synced > 0 then
    DS.Refresh()
  end
  return synced
end

function DS.NoteIncomeHint(kind, detail, itemID, qty, quality, itemName, internal)
  local h = {
    kind = kind,
    detail = detail,
    itemID = tonumber(itemID) or nil,
    qty = tonumber(qty) or nil,
    quality = quality,
    itemName = itemName,
    internal = internal and true or nil,
    at = time(),
  }
  DS.lastIncomeHint = h
  DS.incomeHintQueue = DS.incomeHintQueue or {}
  local now = h.at
  for i = #DS.incomeHintQueue, 1, -1 do
    if now - (DS.incomeHintQueue[i].at or 0) > 5 then
      table.remove(DS.incomeHintQueue, i)
    end
  end
  DS.incomeHintQueue[#DS.incomeHintQueue + 1] = h
end

-- 高速内存索引与短时缓存（彻底消除 O(N*M) 嵌套全表扫描造成的 CPU 飙升与掉帧）
local soldIndex = nil -- { at = ts, byID = { [id] = { at, unit } }, byName = { [name] = { at, unit } } }
local assetPriceCache = {} -- [itemID] = { price = p|false, src = s, at = ts }
local buyCostCache = {} -- [charData] = { dirty = true, map = { [id] = { unit, qty } } }
local bankSummaryCache = {} -- [cacheKey] = { val = bs, at = ts }
local craftRankCache = {} -- [knownMode] = { list = ..., at = ts }
local internalTransferDirty = true
local internalOffsetCache = {} -- [which|period] = { val = ..., at = ts }
local ASSET_PRICE_TTL = 15
local BANK_SUMMARY_TTL = 3

local function InvalidateBankSummary()
  bankSummaryCache = {}
  craftRankCache = {}
end

function InvalidatePriceCaches(itemID)
  if itemID then
    local id = tonumber(itemID)
    if id then
      DS.priceCache[id] = nil
      DS.priceSource[id] = nil
      DS.marketCache[id] = nil
      DS.marketFrom[id] = nil
      assetPriceCache[id] = nil
    end
  else
    DS.priceCache = {}
    DS.priceSource = {}
    DS.marketCache = {}
    DS.marketFrom = {}
    assetPriceCache = {}
  end
  bankSummaryCache = {}
  craftRankCache = {}
end

function InvalidateSoldIndex()
  soldIndex = nil
end

local function InvalidateBuyCostCache(charData)
  if charData then
    buyCostCache[charData] = nil
  else
    buyCostCache = {}
  end
end

local function InvalidateInternalTransfers()
  internalTransferDirty = true
  internalOffsetCache = {}
end

DS.InvalidatePriceCaches = InvalidatePriceCaches
DS.InvalidateBankSummary = InvalidateBankSummary

local function EnsureSoldIndex()
  local now = time()
  if soldIndex and (now - soldIndex.at) < 30 then
    return soldIndex
  end
  local byID, byName = {}, {}
  local function scan(charData)
    for _, inc in ipairs((type(charData) == "table" and charData.incomes) or {}) do
      if inc.kind == "auction" and (tonumber(inc.amount) or 0) > 0 then
        local at = tonumber(inc.at) or 0
        local qty = math.max(1, tonumber(inc.qty) or 1)
        local unit = math.floor(tonumber(inc.amount) / qty + 0.5)
        local incID = tonumber(inc.itemID)
        if incID then
          local prev = byID[incID]
          if not prev or at >= prev.at then
            byID[incID] = { at = at, unit = unit }
          end
        end
        if not incID then
          local iname = ExtractAuctionItemName(inc.itemName, inc.detail)
          if iname then
            local prev = byName[iname]
            if not prev or at >= prev.at then
              byName[iname] = { at = at, unit = unit, inc = inc }
            end
          end
        end
      end
    end
  end
  if DS.db and type(DS.db.chars) == "table" then
    for _, cd in pairs(DS.db.chars) do scan(cd) end
  elseif DS.data then
    scan(DS.data)
  end
  soldIndex = { at = now, byID = byID, byName = byName }
  return soldIndex
end

-- 记录材料累计加权平均买入单价（拍卖行购买后自动累加总花费与总数量，用于制造成本与资产核算）
function DS.RecordMaterialCost(itemID, qty, totalSpent, source)
  local data = DS.data
  local id = tonumber(itemID)
  local q = tonumber(qty) or 0
  local spent = tonumber(totalSpent) or 0
  if not data or not id or q <= 0 or spent <= 0 then
    return
  end
  data.matCosts = data.matCosts or {}
  local prev = data.matCosts[id]
  local prevQty, prevSpent = 0, 0
  if type(prev) == "table" then
    prevQty = tonumber(prev.totalQty) or tonumber(prev.qty) or 0
    prevSpent = tonumber(prev.totalSpent) or ((tonumber(prev.unit) or 0) * prevQty)
  end
  local newQty = prevQty + q
  local newSpent = prevSpent + spent
  data.matCosts[id] = {
    unit = math.floor(newSpent / newQty + 0.5),
    totalSpent = newSpent,
    totalQty = newQty,
    at = time(),
    from = source or "buy",
    qty = newQty,
  }
  InvalidateBuyCostCache(data)
end

-- 计算某物品基于所有已记录买入数据的加权平均成本（优先汇总 buyQueue 全量历史批次，兜底 matCosts；带内存缓存）
function DS.AvgBuyCost(itemID, charData)
  local data = charData or DS.data
  local id = tonumber(itemID)
  if not data or not id then
    return nil, 0
  end
  local now = time()
  local bc = buyCostCache[data]
  if not bc or (now - bc.at) >= 30 then
    local map = {}
    if type(data.buyQueue) == "table" then
      local sums = {}
      for _, lot in ipairs(data.buyQueue) do
        if type(lot) == "table" then
          local lid = tonumber(lot.itemID)
          local q = tonumber(lot.qty) or 0
          local u = tonumber(lot.unit) or 0
          if lid and q > 0 and u > 0 then
            local s = sums[lid]
            if not s then
              s = { q = 0, spent = 0 }
              sums[lid] = s
            end
            s.q = s.q + q
            s.spent = s.spent + u * q
          end
        end
      end
      for lid, s in pairs(sums) do
        map[lid] = { unit = math.floor(s.spent / s.q + 0.5), qty = s.q }
      end
    end
    if type(data.matCosts) == "table" then
      for lid, mat in pairs(data.matCosts) do
        local nid = tonumber(lid)
        if nid and not map[nid] and type(mat) == "table" and (tonumber(mat.unit) or 0) > 0 then
          map[nid] = { unit = math.floor(tonumber(mat.unit) + 0.5), qty = tonumber(mat.totalQty) or tonumber(mat.qty) or 1 }
        end
      end
    end
    bc = { at = now, map = map }
    buyCostCache[data] = bc
  end
  local entry = bc.map[id]
  if entry then
    return entry.unit, entry.qty
  end
  return nil, 0
end

-- 查询材料单价：优先用历史加权平均买入单价，其次用物品估价（Auctionator/TSM/GPH/商人保底）
function DS.MaterialUnitCost(itemID)
  local id = tonumber(itemID)
  if not id then
    return 0, nil
  end
  local avg = DS.AvgBuyCost(id)
  if avg and avg > 0 then
    return avg, "平均买入价"
  end
  local p, src = DS.ItemPrice(id)
  if p and p > 0 then
    return p, DS.PRICE_LABEL[src] or "估价"
  end
  return 0, nil
end

local function StripBrackets(s)
  if type(s) ~= "string" then return nil end
  local inLink = s:match("|h%[(.-)%]|h")
  if inLink and inLink ~= "" then return inLink end
  return (s:gsub("^%[", ""):gsub("%]$", ""))
end

-- 持久化配方制造成本（跨角色共享，供批量制造/小号代卖/历史补全使用）
function DS.SaveCraftRecipeCost(itemID, itemName, unitCost, mats, profName, madeQty)
  if not DS.db then return end
  local u = math.floor((tonumber(unitCost) or 0) + 0.5)
  if u <= 0 then return end
  DS.db.craftCosts = DS.db.craftCosts or {}
  local id = tonumber(itemID)
  local clean = StripBrackets(itemName)
  local prev = (id and DS.db.craftCosts["id:" .. id]) or (clean and clean ~= "" and DS.db.craftCosts["name:" .. clean]) or nil
  local made = tonumber(madeQty) or (type(prev) == "table" and tonumber(prev.made)) or 1
  if made < 1 then made = 1 end
  local entry = {
    itemID = id,
    name = clean,
    cost = u,
    made = made,
    mats = type(mats) == "table" and mats or (type(prev) == "table" and prev.mats or nil),
    prof = (Text(profName) and profName ~= "" and profName) or (type(prev) == "table" and prev.prof or nil),
    at = time(),
  }
  if id then
    DS.db.craftCosts["id:" .. id] = entry
  end
  if clean and clean ~= "" then
    DS.db.craftCosts["name:" .. clean] = entry
  end
  craftRankCache = {}
end

function DS.FindCraftRecipeCost(itemID, itemName)
  local cc = DS.db and DS.db.craftCosts
  if type(cc) ~= "table" then return nil, nil end
  local id = tonumber(itemID)
  local e = id and cc["id:" .. id] or nil
  if not e then
    local clean = StripBrackets(itemName)
    if clean and clean ~= "" then
      e = cc["name:" .. clean]
    end
  end
  if type(e) == "table" and (tonumber(e.cost) or 0) > 0 then
    local mats = type(e.mats) == "table" and e.mats or nil
    return tonumber(e.cost), mats
  end
  -- 未记录真实制造配方时严格返回 nil，严禁回退到拍卖行扫价（避免把图纸/普通物品误标为制造成本）
  return nil, nil
end

-- 按最新材料均价/市价实时重算配方单件成本（供 Tooltip 与利润榜统一口径使用）
function DS.LiveCraftCost(itemID, itemName)
  local baseCost, mats = DS.FindCraftRecipeCost(itemID, itemName)
  if not baseCost or baseCost <= 0 then
    return nil, nil
  end
  if type(mats) == "table" and #mats > 0 then
    local sum, allValid = 0, true
    for _, m in ipairs(mats) do
      local mid = tonumber(m.id)
      local cnt = tonumber(m.count) or 0
      if mid and cnt > 0 then
        local u = DS.MaterialUnitCost(mid)
        if (u or 0) <= 0 then
          allValid = false
          u = tonumber(m.unit) or 0
        end
        sum = sum + u * cnt
      end
    end
    if sum > 0 and allValid then
      return math.floor(sum + 0.5), mats
    end
  end
  return baseCost, mats
end

-- 记录即将制造的配方成本快照（待 CHAT_MSG_LOOT 确认制造完成后入队列）
function DS.NoteCraftAttempt(itemID, itemName, madeQty, mats, repeatCount)
  local total = 0
  local matList = {}
  for _, m in ipairs(mats or {}) do
    local mid = tonumber(m.id)
    local mqty = tonumber(m.count) or 0
    if mqty > 0 then
      local unit, src = 0, nil
      if mid then
        unit, src = DS.MaterialUnitCost(mid)
      end
      local sub = unit * mqty
      total = total + sub
      matList[#matList + 1] = {
        id = mid,
        name = m.name or (mid and DS.ItemName(mid)) or "材料",
        count = mqty,
        unit = unit,
        src = src,
      }
    end
  end
  local made = math.max(1, tonumber(madeQty) or 1)
  local rep = math.max(1, tonumber(repeatCount) or 1)
  local unitCost = math.floor(total / made + 0.5)
  local now = time()
  if unitCost > 0 then
    DS.SaveCraftRecipeCost(itemID, itemName, unitCost, matList)
  end
  DS.pendingCraft = {
    itemID = tonumber(itemID) or nil,
    itemName = itemName,
    cost = unitCost,
    mats = matList,
    at = now,
    expiresAt = now + math.max(120, rep * 12),
  }
  return DS.pendingCraft
end

local MAX_CRAFT_QUEUE = 200
local MAX_BUY_QUEUE = 300

function DS.RecordBuyLot(itemID, itemName, qty, totalSpent)
  local data = DS.data
  local q = math.floor(tonumber(qty) or 0)
  local spent = tonumber(totalSpent) or 0
  local id = tonumber(itemID)
  local name = StripBrackets(itemName) or (id and StripBrackets(DS.ItemName(id))) or nil
  if not data or q <= 0 or spent <= 0 or (not id and (not name or name == "")) then
    return
  end
  data.buyQueue = data.buyQueue or {}
  data.buyQueue[#data.buyQueue + 1] = {
    itemID = id,
    name = name or ("物品#" .. id),
    unit = math.floor(spent / q + 0.5),
    qty = q,
    at = time(),
  }
  while #data.buyQueue > MAX_BUY_QUEUE do
    table.remove(data.buyQueue, 1)
  end
  InvalidateBuyCostCache(data)
end

function DS.ConsumeBuyCost(itemID, itemName, qty)
  local queue = DS.data and DS.data.buyQueue
  if type(queue) ~= "table" or #queue == 0 then
    return 0, 0
  end
  local wantID = tonumber(itemID)
  local wantName = StripBrackets(itemName)
  if not wantID and (not wantName or wantName == "") then
    return 0, 0
  end
  local need = math.max(1, tonumber(qty) or 1)
  local totalCost, matched = 0, 0
  local i = 1
  while i <= #queue and matched < need do
    local lot = queue[i]
    local hit = (wantID and lot.itemID and lot.itemID == wantID)
      or (wantName and lot.name and StripBrackets(lot.name) == wantName)
    local lotQty = math.max(0, tonumber(lot.qty) or 0)
    if hit and lotQty > 0 then
      local take = math.min(need - matched, lotQty)
      totalCost = totalCost + (tonumber(lot.unit) or 0) * take
      lot.qty = lotQty - take
      matched = matched + take
      if lot.qty <= 0 then
        table.remove(queue, i)
      else
        i = i + 1
      end
    else
      i = i + 1
    end
  end
  if matched > 0 then
    InvalidateBuyCostCache(DS.data)
  end
  return totalCost, matched
end

function DS.CompleteCraft(itemID, itemName, qty, customCost, customMats)
  local data = DS.data
  if not data then return end
  local id = tonumber(itemID)
  local name = StripBrackets(itemName) or (id and StripBrackets(DS.ItemName(id))) or nil
  local q = math.max(1, tonumber(qty) or 1)
  local cost = tonumber(customCost)
  local mats = customMats
  local pc = DS.pendingCraft
  local now = time()
  if cost == nil and pc and now <= (pc.expiresAt or ((pc.at or 0) + 120)) then
    local nameMatch = name and pc.itemName and StripBrackets(pc.itemName) == name
    if (id and pc.itemID and id == pc.itemID) or nameMatch then
      cost = pc.cost
      mats = pc.mats
    end
  end
  if (not cost or cost <= 0) then
    local rc, rmats = DS.FindCraftRecipeCost(id, name)
    if rc and rc > 0 then
      cost = rc
      mats = mats or rmats
    end
  end
  if not cost or cost <= 0 then
    return
  end
  DS.SaveCraftRecipeCost(id, name, cost, mats)
  -- 消耗掉的原材料若此前通过拍卖行买入过，自动从待售倒卖队列中核销，避免重复计入待售库存
  if type(mats) == "table" then
    for _, m in ipairs(mats) do
      local mq = (tonumber(m.count) or 0) * q
      if mq > 0 then
        DS.ConsumeBuyCost(m.id, m.name, mq)
      end
    end
  end
  data.craftQueue = data.craftQueue or {}
  local now = time()
  for _ = 1, q do
    data.craftQueue[#data.craftQueue + 1] = {
      itemID = id,
      name = name or (id and ("物品#" .. id)) or "制造品",
      cost = cost,
      mats = mats,
      at = now,
    }
  end
  while #data.craftQueue > MAX_CRAFT_QUEUE do
    table.remove(data.craftQueue, 1)
  end
  return cost
end

-- 拍卖行卖出时按 FIFO 扣减待售制造成本，返回 (总成本, 代表材料明细, 匹配件数)
function DS.ConsumeCraftCost(itemID, itemName, qty)
  local queue = DS.data and DS.data.craftQueue
  if type(queue) ~= "table" or #queue == 0 then
    return 0, nil, 0
  end
  local wantID = tonumber(itemID)
  local wantName = StripBrackets(itemName)
  if not wantID and (not wantName or wantName == "") then
    return 0, nil, 0
  end
  local need = math.max(1, tonumber(qty) or 1)
  local totalCost, matched, sampleMats = 0, 0, nil
  local i = 1
  while i <= #queue and matched < need do
    local entry = queue[i]
    local hit = (wantID and entry.itemID and entry.itemID == wantID)
      or (wantName and entry.name and StripBrackets(entry.name) == wantName)
    if hit then
      totalCost = totalCost + (tonumber(entry.cost) or 0)
      if not sampleMats and type(entry.mats) == "table" then
        sampleMats = entry.mats
      end
      table.remove(queue, i)
      matched = matched + 1
    else
      i = i + 1
    end
  end
  return totalCost, sampleMats, matched
end

function DS.FindPendingCraft(itemName, itemID)
  local wantID = tonumber(itemID)
  local wantName = StripBrackets(itemName)
  local cnt, sum = 0, 0
  for _, e in ipairs((DS.data and DS.data.craftQueue) or {}) do
    local hit = (wantID and e.itemID and e.itemID == wantID)
      or (wantName and e.name and StripBrackets(e.name) == wantName)
    if hit then
      cnt = cnt + 1
      sum = sum + (tonumber(e.cost) or 0)
    end
  end
  for _, lot in ipairs((DS.data and DS.data.buyQueue) or {}) do
    local hit = (wantID and lot.itemID and lot.itemID == wantID)
      or (wantName and lot.name and StripBrackets(lot.name) == wantName)
    local lq = tonumber(lot.qty) or 0
    if hit and lq > 0 then
      cnt = cnt + lq
      sum = sum + (tonumber(lot.unit) or 0) * lq
    end
  end
  return cnt, sum
end

function DS.ClearPendingCraft(itemName, itemID)
  local wantID = tonumber(itemID)
  local wantName = StripBrackets(itemName)
  local removed = 0
  local queue = DS.data and DS.data.craftQueue
  if type(queue) == "table" then
    for i = #queue, 1, -1 do
      local e = queue[i]
      local hit = (wantID and e.itemID and e.itemID == wantID)
        or (wantName and e.name and StripBrackets(e.name) == wantName)
      if hit then
        table.remove(queue, i)
        removed = removed + 1
      end
    end
  end
  local bq = DS.data and DS.data.buyQueue
  if type(bq) == "table" then
    for i = #bq, 1, -1 do
      local lot = bq[i]
      local hit = (wantID and lot.itemID and lot.itemID == wantID)
        or (wantName and lot.name and StripBrackets(lot.name) == wantName)
      if hit then
        removed = removed + (tonumber(lot.qty) or 1)
        table.remove(bq, i)
      end
    end
  end
  if removed > 0 then
    DS.Refresh()
  end
  return removed
end

function DS.NoteSoldItem(itemID, qty, dayKey)
  local data = DS.data
  local id = tonumber(itemID)
  local q = tonumber(qty) or 1
  if not data or not id or q <= 0 then
    return
  end
  local dk = Text(dayKey) and dayKey or DS.PeriodKey(time(), "day")
  data.soldByDay = data.soldByDay or {}
  data.soldByDay[dk] = data.soldByDay[dk] or {}
  data.soldByDay[dk][id] = (data.soldByDay[dk][id] or 0) + q
end

-- 按物品名称匹配当前未卖出物品并核销（用于邮箱主题“拍卖成功：xxx”无链接时）
function DS.NoteSoldByName(itemName, qty)
  if not Text(itemName) or itemName == "" then
    return false
  end
  local cleanTarget = itemName:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%[", ""):gsub("%]$", ""):match("^%s*(.-)%s*$")
  if not cleanTarget or cleanTarget == "" then
    return false
  end
  local _, items = DS.UnsoldLootDetails("all", time(), false)
  for _, entry in ipairs(items or {}) do
    local rawName = DS.ItemName(entry.id)
    local cleanName = tostring(rawName):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^.*|h%[(.-)%]|h.*$", "%1"):match("^%s*(.-)%s*$")
    if cleanName == cleanTarget then
      DS.NoteSoldItem(entry.id, qty or 1)
      return true
    end
  end
  return false
end

-- 设置或切换忽略未卖出物品估价
function DS.IgnoreUnsoldItem(itemID, ignore)
  local data = DS.data
  local id = tonumber(itemID)
  if not data or not id then
    return false
  end
  data.ignoredUnsold = data.ignoredUnsold or {}
  if ignore == nil then
    data.ignoredUnsold[id] = not data.ignoredUnsold[id] or nil
  elseif ignore then
    data.ignoredUnsold[id] = true
  else
    data.ignoredUnsold[id] = nil
  end
  DS.Refresh()
  return data.ignoredUnsold[id] == true
end

-- 按输入字符串（物品ID或名称）查找未卖出物品 ID
function DS.ResolveUnsoldItemID(query)
  local q = Text(query) and query:match("^%s*(.-)%s*$") or ""
  if q == "" then
    return nil
  end
  local num = tonumber(q) or tonumber(q:match("|Hitem:(%-?%d+)"))
  if num then
    return num
  end
  local cleanQ = q:gsub("^%[", ""):gsub("%]$", "")
  local _, items = DS.UnsoldLootDetails("all", time(), false)
  for _, entry in ipairs(items or {}) do
    local rawName = DS.ItemName(entry.id)
    local cleanName = tostring(rawName):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^.*|h%[(.-)%]|h.*$", "%1"):match("^%s*(.-)%s*$")
    if cleanName == cleanQ then
      return entry.id
    end
  end
  return nil
end

-- 扫描指定容器编号列表的所有物品数量映射
local function ScanContainerList(bagIDs, skipBound)
  local counts = {}
  local getNumSlots = (type(C_Container) == "table" and C_Container.GetContainerNumSlots) or GetContainerNumSlots
  local getInfo = (type(C_Container) == "table" and C_Container.GetContainerItemInfo) or nil
  local getLink = (type(C_Container) == "table" and C_Container.GetContainerItemLink) or GetContainerItemLink
  local getID = (type(C_Container) == "table" and C_Container.GetContainerItemID) or GetContainerItemID
  if type(getNumSlots) ~= "function" then
    return counts
  end
  for _, bag in ipairs(bagIDs) do
    local okN, slots = pcall(getNumSlots, bag)
    slots = okN and tonumber(slots) or 0
    for slot = 1, slots do
      local id, qty, isBound
      if type(getInfo) == "function" then
        local ok, info = pcall(getInfo, bag, slot)
        if ok and type(info) == "table" then
          id = tonumber(info.itemID)
          qty = tonumber(info.stackCount) or 1
          isBound = info.isBound == true
        end
      elseif type(GetContainerItemInfo) == "function" then
        local ok, _, stackCount, _, _, _, _, itemLink, _, _, itemID, bound = pcall(GetContainerItemInfo, bag, slot)
        if ok then
          qty = tonumber(stackCount) or 1
          if itemID then
            id = tonumber(itemID)
          elseif Text(itemLink) then
            id = tonumber(itemLink:match("|Hitem:(%-?%d+)"))
          end
          isBound = bound == true
        end
      end
      if skipBound and not isBound and type(ItemLocation) == "table" and type(ItemLocation.CreateFromBagAndSlot) == "function"
        and type(C_Item) == "table" and type(C_Item.IsBound) == "function" then
        local okLoc, loc = pcall(ItemLocation.CreateFromBagAndSlot, bag, slot)
        if okLoc and loc then
          local okB, b = pcall(C_Item.IsBound, loc)
          if okB and b == true then
            isBound = true
          end
        end
      end
      if not id and type(getID) == "function" then
        local ok, itemID = pcall(getID, bag, slot)
        if ok then
          id = tonumber(itemID)
        end
      end
      if not id and type(getLink) == "function" then
        local ok, link = pcall(getLink, bag, slot)
        if ok and Text(link) then
          id = tonumber(link:match("|Hitem:(%-?%d+)"))
        end
      end
      if id and (qty or 1) > 0 and (not skipBound or not isBound) then
        counts[id] = (counts[id] or 0) + (qty or 1)
      end
    end
  end
  return counts
end

-- 扫描当前背包所有物品的数量映射（用于商人卖店差值扣减与背包材料估值）
local function ScanBagItemCounts(skipBound)
  local list = {}
  local maxBag = tonumber(rawget(_G, "NUM_BAG_SLOTS")) or 4
  for bag = 0, maxBag do
    list[#list + 1] = bag
  end
  return ScanContainerList(list, skipBound)
end

-- 扫描银行主栏位及银行扩展包的可出售物品数量映射（skipBound=true 自动过滤灵魂绑定装备）
local function ScanBankItemCounts()
  local list = {}
  local seen = {}
  local function addBag(id)
    if type(id) == "number" and not seen[id] then
      seen[id] = true
      list[#list + 1] = id
    end
  end
  addBag(tonumber(rawget(_G, "BANK_CONTAINER")) or -1)
  local maxBag = tonumber(rawget(_G, "NUM_BAG_SLOTS")) or 4
  local maxBank = tonumber(rawget(_G, "NUM_BANKBAGSLOTS")) or 7
  for bag = maxBag + 1, maxBag + maxBank do
    addBag(bag)
  end
  local enum = rawget(_G, "Enum")
  if type(enum) == "table" and type(enum.BagIndex) == "table" then
    for i = 1, 6 do
      addBag(enum.BagIndex["CharacterBankTab_" .. i])
    end
  end
  return ScanContainerList(list, true)
end

local merchantBagSnap = nil
local merchantSoldAt = nil

function DS.ResetMerchantSnap()
  merchantBagSnap = ScanBagItemCounts()
  merchantSoldAt = nil
end

function DS.DiffMerchantSnap(nowTime)
  if not merchantBagSnap then
    merchantBagSnap = ScanBagItemCounts()
    return 0
  end
  local curr = ScanBagItemCounts()
  local soldKinds = 0
  for id, prevQty in pairs(merchantBagSnap) do
    local currQty = curr[id] or 0
    if prevQty > currQty then
      DS.NoteSoldItem(id, prevQty - currQty)
      soldKinds = soldKinds + 1
    end
  end
  merchantBagSnap = curr
  if soldKinds > 0 then
    DS.Refresh()
  end
  return soldKinds
end

function DS.OnMerchantIncome(nowTime)
  merchantSoldAt = nowTime or time()
  DS.DiffMerchantSnap(merchantSoldAt)
end

function DS.OnMerchantBagUpdate()
  if not FrameShown("MerchantFrame") then
    return
  end
  local nowTime = time()
  if merchantSoldAt and (nowTime - merchantSoldAt) <= 2 then
    DS.DiffMerchantSnap(nowTime)
  else
    merchantBagSnap = ScanBagItemCounts()
  end
end

local disenchantStartSnap = nil
local disenchantPendingAt = nil

function DS.OnDisenchantCastStart()
  disenchantStartSnap = ScanBagItemCounts()
end

function DS.OnDisenchantCastSucceeded(nowTime)
  DS.lastDisenchantAt = nowTime or time()
  disenchantPendingAt = DS.lastDisenchantAt
end

function DS.OnBagUpdateDelayed()
  InvalidateBankSummary()
  DS.OnMerchantBagUpdate()
  if FrameShown("BankFrame") and DS.ScanBank then
    DS.ScanBank(true)
  end
  if disenchantPendingAt and (time() - disenchantPendingAt) <= 2 and disenchantStartSnap then
    local curr = ScanBagItemCounts()
    local changed = 0
    for id, prevQty in pairs(disenchantStartSnap) do
      local currQty = curr[id] or 0
      if prevQty > currQty then
        DS.NoteSoldItem(id, prevQty - currQty)
        changed = changed + 1
      end
    end
    disenchantStartSnap = nil
    disenchantPendingAt = nil
    if changed > 0 then
      DS.Refresh()
    end
  end
end

function DS.CloseMerchantSnap()
  local nowTime = time()
  if merchantSoldAt and (nowTime - merchantSoldAt) <= 2 then
    DS.DiffMerchantSnap(nowTime)
  end
  merchantBagSnap = nil
  merchantSoldAt = nil
end

local spendHooked = false
function DS.HookSpendSources()
  if spendHooked or type(hooksecurefunc) ~= "function" then
    return
  end
  spendHooked = true
  -- 0. 监控玩家手动“重置所有副本”动作（只要不在副本内，即使出本事件尚未触发，也立即结算上一趟并清空 CD，确保下次重进一定开新记录）
  if type(ResetInstances) == "function" then
    pcall(hooksecurefunc, "ResetInstances", function()
      local okI, inInst = pcall(IsInInstance)
      local data = DS.data or (DS.ready and DS.Data()) or nil
      if okI and inInst then
        return
      end
      if data then
        local now = time()
        data.resetAt = data.resetAt or {}
        data.resetAt["*"] = now
        data.activeCD = {}
        DS.cdRoster = {}
        DS.leftGroupInside = false
        local lastGrp = DS.LastGroup and DS.LastGroup() or nil
        if lastGrp and DS.RecordResetEvent then
          DS.RecordResetEvent(lastGrp, now)
        end
        if data.current and DS.Finish then
          if data.current.inside then
            Sync(data.current, now)
            data.current.inside = false
            data.current.outsideSince = now
            data.current.leftWorldAt = nil
          end
          DS.Finish(data.current, false, true)
        end
      end
    end)
  end
  -- 1. 修理装备
  if type(RepairAllItems) == "function" then
    pcall(hooksecurefunc, "RepairAllItems", function()
      DS.NoteSpendHint("repair", "修理装备")
    end)
  end
  -- 2. 商人购买物品
  if type(BuyMerchantItem) == "function" then
    pcall(hooksecurefunc, "BuyMerchantItem", function(index, qty)
      local link = type(GetMerchantItemLink) == "function" and GetMerchantItemLink(index) or nil
      local name = Text(link) and link or nil
      if not name and type(GetMerchantItemInfo) == "function" then
        local n = GetMerchantItemInfo(index)
        if Text(n) and n ~= "" then
          name = n
        end
      end
      local q = tonumber(qty) or 1
      local detail = name and ("购买 " .. name .. (q > 1 and (" ×" .. q) or "")) or "商人购买物品"
      DS.NoteSpendHint("merchant", detail)
    end)
  end
  -- 3. 商人回购
  if type(BuybackItem) == "function" then
    pcall(hooksecurefunc, "BuybackItem", function(index)
      local link = type(GetBuybackItemLink) == "function" and GetBuybackItemLink(index) or nil
      local name = Text(link) and link or nil
      DS.NoteSpendHint("merchant", name and ("回购 " .. name) or "商人回购物品")
    end)
  end
  -- 4. 传统拍卖行购买/竞拍
  if type(PlaceAuctionBid) == "function" then
    pcall(hooksecurefunc, "PlaceAuctionBid", function(listType, index)
      local link = type(GetAuctionItemLink) == "function" and GetAuctionItemLink(listType, index) or nil
      local name = Text(link) and link or nil
      local itemID = Text(link) and tonumber(link:match("|Hitem:(%-?%d+)")) or nil
      local qty = 1
      if type(GetAuctionItemInfo) == "function" then
        local n, _, count = GetAuctionItemInfo(listType, index)
        if not name and Text(n) and n ~= "" then
          name = n
        end
        qty = tonumber(count) or 1
      end
      local detail = name and ("拍卖行购买 " .. name .. (qty > 1 and (" ×" .. qty) or "")) or "拍卖行购买"
      DS.NoteSpendHint("auction", detail, itemID, qty)
    end)
  end
local function ItemLocName(loc)
  if type(loc) ~= "table" then
    return nil
  end
  if type(C_Item) == "table" and type(C_Item.GetItemLink) == "function" then
    local ok, link = pcall(C_Item.GetItemLink, loc)
    if ok and Text(link) and link ~= "" then
      return link
    end
  end
  local bag, slot = loc.bagID, loc.slotIndex
  if bag and slot then
    local getLink = (type(C_Container) == "table" and C_Container.GetContainerItemLink) or GetContainerItemLink
    if type(getLink) == "function" then
      local ok, link = pcall(getLink, bag, slot)
      if ok and Text(link) and link ~= "" then
        return link
      end
    end
  end
  if type(C_Item) == "table" and type(C_Item.GetItemID) == "function" then
    local ok, id = pcall(C_Item.GetItemID, loc)
    if ok and tonumber(id) then
      return DS.ItemName(tonumber(id))
    end
  end
  return nil
end

  -- 4b. 传统拍卖行上架（同步记录自己实际挂出的一口单价，供后续估价优先采用）
  if type(PostAuction) == "function" then
    pcall(hooksecurefunc, "PostAuction", function(_, buyoutPrice, _, stackSize)
      local n, _, count, _, _, _, _, _, _, link = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
      if type(GetAuctionSellItemInfo) == "function" then
        n, _, count = GetAuctionSellItemInfo()
      end
      if type(GetAuctionSellItemLink) == "function" then
        link = GetAuctionSellItemLink()
      end
      local detail = (Text(n) and n ~= "") and ("拍卖行上架 " .. n) or "拍卖行上架押金"
      DS.NoteSpendHint("auction", detail)
      local bo = DS.Usable(buyoutPrice) and tonumber(buyoutPrice) or 0
      local st = DS.Usable(stackSize) and tonumber(stackSize) or (DS.Usable(count) and tonumber(count) or 1)
      local id = Text(link) and tonumber(link:match("|Hitem:(%-?%d+)")) or nil
      if bo > 0 and st > 0 and id and DS.RecordPostedPrice then
        DS.RecordPostedPrice(id, math.floor(bo / st + 0.5))
      end
    end)
  end
  -- 5b. 玩家交易确认快照
  if type(AcceptTrade) == "function" then
    pcall(hooksecurefunc, "AcceptTrade", function()
      if DS.UpdateTradeSnapshot then
        DS.UpdateTradeSnapshot()
      end
    end)
  end
  -- 5b2. 发件箱寄送邮件（自动识别寄给本账号其他角色的内部转账）
  if type(SendMail) == "function" then
    pcall(hooksecurefunc, "SendMail", function(recipient, subject)
      local target = Text(recipient) and DS.Trim(recipient) or nil
      DS.lastSendMailTarget = target
      DS.lastSendMailAt = time()
      if target and target ~= "" then
        local isAlt = DS.IsOwnAltName and DS.IsOwnAltName(target, DS.key)
        local subTxt = (Text(subject) and DS.Trim(subject) ~= "") and ("（" .. DS.Trim(subject) .. "）") or ""
        if isAlt then
          DS.NoteSpendHint("mail", "邮寄给本号角色 " .. (DS.CleanCharShortName(target) or target) .. subTxt, nil, nil, true)
        else
          DS.NoteSpendHint("mail", "寄送邮件给 " .. target .. subTxt)
        end
      end
    end)
  end
  -- 5c. 邮箱收款/取件（区分拍卖成功收款 vs 拍卖行撤销/到期/被超退回）
  local function IsAuctionReturnMail(subject, sender, invType)
    if invType == "seller" then
      return false
    end
    local sub = Text(subject) and subject or ""
    if sub ~= "" then
      if sub:find("拍卖成功", 1, true) or sub:find("Auction successful", 1, true) then
        return false
      end
      if sub:find("拍卖已取消", 1, true) or sub:find("拍卖取消", 1, true) or sub:find("已取消拍卖", 1, true)
        or sub:find("拍卖已过期", 1, true) or sub:find("拍卖过期", 1, true) or sub:find("拍卖流拍", 1, true)
        or sub:find("竞拍被超过", 1, true) or sub:find("出价被超过", 1, true)
        or sub:find("Auction cancelled", 1, true) or sub:find("Auction canceled", 1, true)
        or sub:find("Auction expired", 1, true) or sub:find("Outbid", 1, true) then
        return true
      end
    end
    local snd = Text(sender) and sender or ""
    if snd:find("拍卖行", 1, true) or snd:find("Auction House", 1, true) then
      return true
    end
    return false
  end
  local function HookMailTake(mailIndex)
    DS.lastMailAt = time()
    local invType, itemName, count
    if type(GetInboxInvoiceInfo) == "function" then
      local okI, it, iname, _, _, _, _, _, _, _, _, cnt = pcall(GetInboxInvoiceInfo, mailIndex)
      if okI then
        invType, itemName, count = it, iname, cnt
      end
    end
    local sender, subject
    if type(GetInboxHeaderInfo) == "function" then
      local okH, _, _, snd, sub = pcall(GetInboxHeaderInfo, mailIndex)
      if okH then
        sender, subject = snd, sub
      end
    end
    if IsAuctionReturnMail(subject, sender, invType) then
      DS.lastMailReturnAt = time()
      DS.lastIncomeHint = nil
      return
    end
    DS.lastMailReturnAt = nil
    if invType == "seller" and Text(itemName) and itemName ~= "" then
      local c = tonumber(count) or 1
      local itemID
      if type(GetInboxItemLink) == "function" then
        local okL, link = pcall(GetInboxItemLink, mailIndex, 1)
        if okL and Text(link) then
          itemID = tonumber(link:match("|Hitem:(%-?%d+)"))
        end
      end
      if not itemID then
        itemID = DS.FindItemIDByName(itemName)
      end
      local detail = "拍卖行售出 " .. itemName .. (c > 1 and (" ×" .. c) or "")
      DS.NoteIncomeHint("auction", detail, itemID, c, nil, itemName)
      return
    end
    if Text(subject) and subject ~= "" then
      if subject:find("拍卖成功", 1, true) or subject:find("Auction successful", 1, true) then
        local sName = subject:match("拍卖成功：(.+)$") or subject:match("拍卖成功:%s*(.+)$") or subject:match("Auction successful:%s*(.+)$")
        local sID = sName and DS.FindItemIDByName(sName) or nil
        DS.NoteIncomeHint("auction", subject, sID, 1, nil, sName)
        return
      end
    end
    if Text(sender) and sender ~= "" then
      local isAlt = DS.IsOwnAltName and DS.IsOwnAltName(sender, DS.key)
      local subPart = (Text(subject) and subject ~= "") and ("（" .. subject .. "）") or ""
      DS.NoteIncomeHint("mail", "收到邮件：" .. sender .. subPart, nil, nil, nil, nil, isAlt)
      return
    end
  end
  if type(TakeInboxMoney) == "function" then
    pcall(hooksecurefunc, "TakeInboxMoney", HookMailTake)
  end
  if type(TakeInboxItem) == "function" then
    pcall(hooksecurefunc, "TakeInboxItem", HookMailTake)
  end
  if type(AutoLootMailItem) == "function" then
    pcall(hooksecurefunc, "AutoLootMailItem", HookMailTake)
  end
  -- 5d. 商人卖店物品追踪（区分高价单品与灰色/低价值垃圾，同时扣减今日未卖出物品预估）
  local function HookVendorUse(bag, slot)
    if not FrameShown("MerchantFrame") then
      return
    end
    local getLink = (type(C_Container) == "table" and C_Container.GetContainerItemLink) or GetContainerItemLink
    local link = type(getLink) == "function" and getLink(bag, slot) or nil
    local id = Text(link) and tonumber(link:match("|Hitem:(%-?%d+)")) or nil
    local qty = 1
    if type(C_Container) == "table" and type(C_Container.GetContainerItemInfo) == "function" then
      local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
      if ok and type(info) == "table" then
        qty = tonumber(info.stackCount) or 1
        id = id or tonumber(info.itemID)
      end
    elseif type(GetContainerItemInfo) == "function" then
      local ok, _, stackCount = pcall(GetContainerItemInfo, bag, slot)
      if ok then
        qty = tonumber(stackCount) or 1
      end
    end
    if id then
      local info = DS.GetItemInfo(id)
      local q = info and info.quality or 0
      local name = Text(link) and link or DS.ItemName(id)
      DS.NoteIncomeHint("vendor", "卖店 " .. name .. (qty > 1 and (" ×" .. qty) or ""), id, qty, q)
    end
  end
  if type(C_Container) == "table" and type(C_Container.UseContainerItem) == "function" then
    pcall(hooksecurefunc, C_Container, "UseContainerItem", HookVendorUse)
  elseif type(UseContainerItem) == "function" then
    pcall(hooksecurefunc, "UseContainerItem", HookVendorUse)
  end
  -- 6. 现代/无限服拍卖行（C_AuctionHouse）
  if type(C_AuctionHouse) == "table" then
    if type(C_AuctionHouse.ConfirmCommoditiesPurchase) == "function" then
      pcall(hooksecurefunc, C_AuctionHouse, "ConfirmCommoditiesPurchase", function(itemID, quantity)
        local id = DS.Usable(itemID) and tonumber(itemID) or nil
        local q = DS.Usable(quantity) and tonumber(quantity) or 1
        local detail = id and ("拍卖行购买 " .. DS.ItemName(id) .. (q > 1 and (" ×" .. q) or "")) or "拍卖行购买商品"
        DS.NoteSpendHint("auction", detail, id, q)
      end)
    end
    if type(C_AuctionHouse.PlaceBid) == "function" then
      pcall(hooksecurefunc, C_AuctionHouse, "PlaceBid", function(auctionID)
        local name, itemID, qty
        if DS.Usable(auctionID) and type(C_AuctionHouse.GetAuctionInfoByID) == "function" then
          local ok, info = pcall(C_AuctionHouse.GetAuctionInfoByID, auctionID)
          if ok and type(info) == "table" then
            qty = tonumber(info.quantity) or 1
            if Text(info.itemLink) and info.itemLink ~= "" then
              name = info.itemLink
              itemID = tonumber(info.itemLink:match("|Hitem:(%-?%d+)"))
            elseif type(info.itemKey) == "table" and tonumber(info.itemKey.itemID) then
              itemID = tonumber(info.itemKey.itemID)
              name = DS.ItemName(itemID)
            end
          end
        end
        DS.NoteSpendHint("auction", name and ("拍卖行购买 " .. name) or "拍卖行一口价/竞拍", itemID, qty or 1)
      end)
    end
    if type(C_AuctionHouse.PostItem) == "function" then
      pcall(hooksecurefunc, C_AuctionHouse, "PostItem", function(item, _, quantity, _, buyout)
        local name = ItemLocName(item)
        local q = DS.Usable(quantity) and tonumber(quantity) or 1
        local detail = name and ("拍卖行上架 " .. name .. (q > 1 and (" ×" .. q) or "")) or "拍卖行上架押金"
        DS.NoteSpendHint("auction", detail)
        local bo = DS.Usable(buyout) and tonumber(buyout) or 0
        local id = nil
        if type(item) == "table" and type(C_Item) == "table" and type(C_Item.GetItemID) == "function" then
          local okId, vId = pcall(C_Item.GetItemID, item)
          if okId and DS.Usable(vId) then id = tonumber(vId) end
        end
        if bo > 0 and q > 0 and id and DS.RecordPostedPrice then
          DS.RecordPostedPrice(id, math.floor(bo / q + 0.5))
        end
      end)
    end
    if type(C_AuctionHouse.PostCommodity) == "function" then
      pcall(hooksecurefunc, C_AuctionHouse, "PostCommodity", function(item, _, quantity, unitPrice)
        local name = ItemLocName(item)
        local q = DS.Usable(quantity) and tonumber(quantity) or 1
        local detail = name and ("拍卖行上架 " .. name .. (q > 1 and (" ×" .. q) or "")) or "拍卖行上架押金"
        DS.NoteSpendHint("auction", detail)
        local up = DS.Usable(unitPrice) and tonumber(unitPrice) or 0
        local id = nil
        if type(item) == "table" and type(C_Item) == "table" and type(C_Item.GetItemID) == "function" then
          local okId, vId = pcall(C_Item.GetItemID, item)
          if okId and DS.Usable(vId) then id = tonumber(vId) end
        end
        if up > 0 and id and DS.RecordPostedPrice then
          DS.RecordPostedPrice(id, math.floor(up + 0.5))
        end
      end)
    end
  end
  -- 7. 专业制造捕捉（经典/TBC/WLK/时光服 DoTradeSkill 与现代 C_TradeSkillUI.CraftRecipe）
  if type(DoTradeSkill) == "function" then
    pcall(hooksecurefunc, "DoTradeSkill", function(index, repeatCount)
      if not DS.Usable(index) then return end
      local link = type(GetTradeSkillItemLink) == "function" and GetTradeSkillItemLink(index) or nil
      local outID = Text(link) and tonumber(link:match("|Hitem:(%-?%d+)")) or nil
      local outName = type(GetTradeSkillInfo) == "function" and GetTradeSkillInfo(index) or nil
      local made = 1
      if type(GetTradeSkillNumMade) == "function" then
        local m1, m2 = GetTradeSkillNumMade(index)
        local lo = math.max(1, tonumber(m1) or 1)
        local hi = tonumber(m2)
        made = (hi and hi > lo) and ((lo + hi) / 2) or lo
      end
      local mats = {}
      local nReag = type(GetTradeSkillNumReagents) == "function" and (tonumber(GetTradeSkillNumReagents(index)) or 0) or 0
      for r = 1, nReag do
        local rName, rCount
        if type(GetTradeSkillReagentInfo) == "function" then
          local n1, _, c3 = GetTradeSkillReagentInfo(index, r)
          rName, rCount = n1, c3
        end
        local rLink = type(GetTradeSkillReagentItemLink) == "function" and GetTradeSkillReagentItemLink(index, r) or nil
        local rID = Text(rLink) and tonumber(rLink:match("|Hitem:(%-?%d+)")) or nil
        if (rID or Text(rName)) and (tonumber(rCount) or 0) > 0 then
          mats[#mats + 1] = { id = rID, name = Text(rLink) and rLink or rName, count = tonumber(rCount) }
        end
      end
      DS.NoteCraftAttempt(outID, Text(link) and link or outName, made, mats, repeatCount)
    end)
  end
  if type(C_TradeSkillUI) == "table" and type(C_TradeSkillUI.CraftRecipe) == "function" then
    pcall(hooksecurefunc, C_TradeSkillUI, "CraftRecipe", function(recipeID, repeatCount)
      if not DS.Usable(recipeID) or type(C_TradeSkillUI.GetRecipeSchematic) ~= "function" then return end
      local ok, schem = pcall(C_TradeSkillUI.GetRecipeSchematic, recipeID, false)
      if not ok or type(schem) ~= "table" then return end
      local outID = tonumber(schem.outputItemID)
      local made = math.max(1, tonumber(schem.quantityMin) or 1)
      local mats = {}
      for _, slot in ipairs(schem.reagentSlotSchematics or {}) do
        if slot.required ~= false and type(slot.reagents) == "table" and slot.reagents[1] then
          local rid = tonumber(slot.reagents[1].itemID)
          local rq = tonumber(slot.quantityRequired) or 0
          if rid and rq > 0 then
            mats[#mats + 1] = { id = rid, name = DS.ItemName(rid), count = rq }
          end
        end
      end
      DS.NoteCraftAttempt(outID, schem.name or (outID and DS.ItemName(outID)), made, mats, repeatCount)
    end)
  end
  if type(DoCraft) == "function" then
    pcall(hooksecurefunc, "DoCraft", function(index, repeatCount)
      if not DS.Usable(index) then return end
      local link = type(GetCraftItemLink) == "function" and GetCraftItemLink(index) or nil
      local outID = Text(link) and tonumber(link:match("|Hitem:(%-?%d+)")) or nil
      if not outID then return end
      local outName = type(GetCraftInfo) == "function" and GetCraftInfo(index) or nil
      local mats = {}
      local nReag = type(GetCraftNumReagents) == "function" and (tonumber(GetCraftNumReagents(index)) or 0) or 0
      for r = 1, nReag do
        local rName, rCount
        if type(GetCraftReagentInfo) == "function" then
          local n1, _, c3 = GetCraftReagentInfo(index, r)
          rName, rCount = n1, c3
        end
        local rLink = type(GetCraftReagentItemLink) == "function" and GetCraftReagentItemLink(index, r) or nil
        local rID = Text(rLink) and tonumber(rLink:match("|Hitem:(%-?%d+)")) or nil
        if (rID or Text(rName)) and (tonumber(rCount) or 0) > 0 then
          mats[#mats + 1] = { id = rID, name = Text(rLink) and rLink or rName, count = tonumber(rCount) }
        end
      end
      DS.NoteCraftAttempt(outID, Text(link) and link or outName, 1, mats, repeatCount)
    end)
  end
end

-- 为历史已卖出但缺少成本记录的制造品补全配方制造成本与盈利
function DS.BackfillCraftCosts()
  if not DS.db or type(DS.db.craftCosts) ~= "table" or next(DS.db.craftCosts) == nil then
    return 0
  end
  local updated = 0
  local function scan(charData)
    if type(charData) ~= "table" or type(charData.incomes) ~= "table" then return end
    for _, inc in ipairs(charData.incomes) do
      if type(inc) == "table" and inc.kind == "auction" and not inc.crafted and not inc.resale and inc.cost == nil then
        local d = tostring(inc.detail or "")
        local name = inc.itemName or d:match("^拍卖行售出%s+(.-)%s*[×x]%d+$") or d:match("^拍卖行售出%s+(.+)$")
          or d:match("^拍卖成功：(.+)$") or d:match("^拍卖成功:%s*(.+)$")
        local rc, rmats = DS.FindCraftRecipeCost(inc.itemID, name)
        if rc and rc > 0 then
          local q = math.max(1, tonumber(inc.qty) or 1)
          local c = rc * q
          inc.crafted = true
          inc.costSource = "craft_recipe"
          inc.cost = c
          inc.profit = (tonumber(inc.amount) or 0) - c
          inc.mats = inc.mats or rmats
          if not inc.itemName and name then
            inc.itemName = StripBrackets(name)
          end
          updated = updated + 1
        end
      end
    end
  end
  if type(DS.db.chars) == "table" then
    for _, cd in pairs(DS.db.chars) do
      scan(cd)
    end
  elseif DS.data then
    scan(DS.data)
  end
  return updated
end

function DS.MarkKnownRecipe(itemID, itemName)
  if not DS.data then return end
  DS.data.knownRecipes = DS.data.knownRecipes or {}
  local id = tonumber(itemID)
  local clean = StripBrackets(itemName)
  if id then DS.data.knownRecipes["id:" .. id] = true end
  if clean and clean ~= "" then DS.data.knownRecipes["name:" .. clean] = true end
end

function DS.IsKnownRecipe(itemID, itemName)
  local kr = DS.data and DS.data.knownRecipes
  if type(kr) ~= "table" then return false end
  local id = tonumber(itemID)
  if id and kr["id:" .. id] then return true end
  local clean = StripBrackets(itemName)
  if clean and clean ~= "" and kr["name:" .. clean] then return true end
  return false
end

-- 打开专业窗口时自动扫描所有已学配方材料成本（兼容裁缝/炼金/锻造/工程/制皮/烹饪等），保存到 DS.db.craftCosts
function DS.ScanTradeSkillCosts()
  if not DS.ready or not DS.db then return 0 end
  local scanned = 0
  local active = {}
  local profName = nil
  local function addActive(outID, name)
    local clean = StripBrackets(name)
    if outID then active["id:" .. outID] = true end
    if clean and clean ~= "" then active["name:" .. clean] = true end
  end
  if type(GetNumTradeSkills) == "function" and type(GetTradeSkillInfo) == "function" then
    if type(GetTradeSkillLine) == "function" then
      local okP, pName = pcall(GetTradeSkillLine)
      if okP and Text(pName) and pName ~= "" and pName ~= "UNKNOWN" then
        profName = pName
      end
    end
    local n = tonumber(GetNumTradeSkills()) or 0
    for i = 1, n do
      local skillName, skillType = GetTradeSkillInfo(i)
      if skillName and skillType ~= "header" then
        local link = type(GetTradeSkillItemLink) == "function" and GetTradeSkillItemLink(i) or nil
        local outID = Text(link) and tonumber(link:match("|Hitem:(%-?%d+)")) or nil
        DS.MarkKnownRecipe(outID, Text(link) and link or skillName)
        addActive(outID, Text(link) and link or skillName)
        local made = 1
        if type(GetTradeSkillNumMade) == "function" then
          local m1, m2 = GetTradeSkillNumMade(i)
          local lo = math.max(1, tonumber(m1) or 1)
          local hi = tonumber(m2)
          made = (hi and hi > lo) and ((lo + hi) / 2) or lo
        end
        local mats, total = {}, 0
        local nReag = type(GetTradeSkillNumReagents) == "function" and (tonumber(GetTradeSkillNumReagents(i)) or 0) or 0
        for r = 1, nReag do
          local rName, rCount
          if type(GetTradeSkillReagentInfo) == "function" then
            local n1, _, c3 = GetTradeSkillReagentInfo(i, r)
            rName, rCount = n1, c3
          end
          local rLink = type(GetTradeSkillReagentItemLink) == "function" and GetTradeSkillReagentItemLink(i, r) or nil
          local rID = Text(rLink) and tonumber(rLink:match("|Hitem:(%-?%d+)")) or nil
          local rc = tonumber(rCount) or 0
          if (rID or Text(rName)) and rc > 0 then
            local unit, src = rID and DS.MaterialUnitCost(rID) or 0, nil
            if rID then unit, src = DS.MaterialUnitCost(rID) end
            total = total + unit * rc
            mats[#mats + 1] = { id = rID, name = Text(rLink) and rLink or rName, count = rc, unit = unit, src = src }
          end
        end
        local unitCost = math.floor(total / made + 0.5)
        if unitCost > 0 and (outID or Text(skillName)) then
          DS.SaveCraftRecipeCost(outID, Text(link) and link or skillName, unitCost, mats, profName, made)
          scanned = scanned + 1
        end
      end
    end
  elseif type(C_TradeSkillUI) == "table" and type(C_TradeSkillUI.GetAllRecipeIDs) == "function" and type(C_TradeSkillUI.GetRecipeSchematic) == "function" then
    if type(C_TradeSkillUI.GetBaseProfessionInfo) == "function" then
      local okP, pInfo = pcall(C_TradeSkillUI.GetBaseProfessionInfo)
      if okP and type(pInfo) == "table" and Text(pInfo.professionName) and pInfo.professionName ~= "" then
        profName = pInfo.professionName
      end
    end
    local okIds, ids = pcall(C_TradeSkillUI.GetAllRecipeIDs)
    if okIds and type(ids) == "table" then
      for _, recipeID in ipairs(ids) do
        local isLearned = true
        if type(C_TradeSkillUI.GetRecipeInfo) == "function" then
          local okR, rInfo = pcall(C_TradeSkillUI.GetRecipeInfo, recipeID)
          if okR and type(rInfo) == "table" and rInfo.learned == false then
            isLearned = false
          end
        end
        local okS, schem = pcall(C_TradeSkillUI.GetRecipeSchematic, recipeID, false)
        if okS and type(schem) == "table" and schem.outputItemID then
          local outID = tonumber(schem.outputItemID)
          if isLearned then
            DS.MarkKnownRecipe(outID, schem.name or DS.ItemName(outID))
          end
          addActive(outID, schem.name or DS.ItemName(outID))
          local lo = math.max(1, tonumber(schem.quantityMin) or 1)
          local hi = tonumber(schem.quantityMax)
          local made = (hi and hi > lo) and ((lo + hi) / 2) or lo
          local mats, total = {}, 0
          for _, slot in ipairs(schem.reagentSlotSchematics or {}) do
            if slot.required ~= false and type(slot.reagents) == "table" and slot.reagents[1] then
              local rid = tonumber(slot.reagents[1].itemID)
              local rq = tonumber(slot.quantityRequired) or 0
              if rid and rq > 0 then
                local unit, src = DS.MaterialUnitCost(rid)
                total = total + unit * rq
                mats[#mats + 1] = { id = rid, name = DS.ItemName(rid), count = rq, unit = unit, src = src }
              end
            end
          end
          local unitCost = math.floor(total / made + 0.5)
          if unitCost > 0 then
            DS.SaveCraftRecipeCost(outID, schem.name or DS.ItemName(outID), unitCost, mats, profName)
            scanned = scanned + 1
          end
        end
      end
    end
  end
  -- 切换专业时严格清空上一专业的活跃列表，绝不残留旧专业配方
  DS.activeTradeRecipes = next(active) ~= nil and active or {}
  if profName then
    DS.activeTradeProf = profName
  end
  if scanned > 0 and (DS.lastBackfillCount ~= scanned or not DS.backfillCraftDone) then
    DS.lastBackfillCount = scanned
    DS.backfillCraftDone = true
    DS.BackfillCraftCosts()
    DS.Refresh()
  end
  return scanned
end

-- 经典/永久服附魔(CraftFrame)窗口扫描（如魔棒、巫师之油等可交易制成品）
function DS.ScanCraftCosts()
  if not DS.ready or not DS.db or type(GetNumCrafts) ~= "function" or type(GetCraftInfo) ~= "function" then
    return 0
  end
  local scanned, active = 0, {}
  local profName = "附魔"
  if type(GetCraftDisplaySkillLine) == "function" then
    local okP, pName = pcall(GetCraftDisplaySkillLine)
    if okP and Text(pName) and pName ~= "" then profName = pName end
  end
  local n = tonumber(GetNumCrafts()) or 0
  for i = 1, n do
    local craftName, _, craftType = GetCraftInfo(i)
    if craftName and craftType ~= "header" then
      local link = type(GetCraftItemLink) == "function" and GetCraftItemLink(i) or nil
      local outID = Text(link) and tonumber(link:match("|Hitem:(%-?%d+)")) or nil
      if outID then
        DS.MarkKnownRecipe(outID, link or craftName)
        active["id:" .. outID] = true
        local clean = StripBrackets(link or craftName)
        if clean and clean ~= "" then active["name:" .. clean] = true end
        local mats, total = {}, 0
        local nReag = type(GetCraftNumReagents) == "function" and (tonumber(GetCraftNumReagents(i)) or 0) or 0
        for r = 1, nReag do
          local rName, rCount
          if type(GetCraftReagentInfo) == "function" then
            local n1, _, c3 = GetCraftReagentInfo(i, r)
            rName, rCount = n1, c3
          end
          local rLink = type(GetCraftReagentItemLink) == "function" and GetCraftReagentItemLink(i, r) or nil
          local rID = Text(rLink) and tonumber(rLink:match("|Hitem:(%-?%d+)")) or nil
          local rc = tonumber(rCount) or 0
          if (rID or Text(rName)) and rc > 0 then
            local unit, src = rID and DS.MaterialUnitCost(rID) or 0, nil
            if rID then unit, src = DS.MaterialUnitCost(rID) end
            total = total + unit * rc
            mats[#mats + 1] = { id = rID, name = Text(rLink) and rLink or rName, count = rc, unit = unit, src = src }
          end
        end
        if total > 0 then
          DS.SaveCraftRecipeCost(outID, link or craftName, math.floor(total + 0.5), mats, profName)
          scanned = scanned + 1
        end
      end
    end
  end
  if next(active) ~= nil then
    DS.activeTradeRecipes = active
    DS.activeTradeProf = profName
  end
  if scanned > 0 then
    DS.BackfillCraftCosts()
    DS.Refresh()
  end
  return scanned
end

function DS.UpdateTradeSnapshot(isNewTrade)
  if isNewTrade then
    DS.pendingTrade = nil
  end
  local target = type(UnitName) == "function" and UnitName("NPC") or nil
  local gm = (type(GetPlayerTradeMoney) == "function" and DS.Usable(GetPlayerTradeMoney()) and tonumber(GetPlayerTradeMoney())) or 0
  local tm = (type(GetTargetTradeMoney) == "function" and DS.Usable(GetTargetTradeMoney()) and tonumber(GetTargetTradeMoney())) or 0
  local function ScanTradeItems(infoFn, linkFn)
    local items = {}
    if type(infoFn) ~= "function" and type(linkFn) ~= "function" then
      return items
    end
    for slot = 1, 6 do
      local name, qty
      if type(infoFn) == "function" then
        local ok, n, _, q = pcall(infoFn, slot)
        if ok then
          name, qty = n, q
        end
      end
      local link
      if type(linkFn) == "function" then
        local okL, l = pcall(linkFn, slot)
        if okL and Text(l) and l ~= "" then
          link = l
        end
      end
      local label = link or ((Text(name) and name ~= "") and name or nil)
      if label then
        local q = (DS.Usable(qty) and tonumber(qty)) or 1
        items[#items + 1] = label .. (q > 1 and ("×" .. q) or "")
      end
    end
    return items
  end
  local gi = ScanTradeItems(GetTradePlayerItemInfo, GetTradePlayerItemLink)
  local ti = ScanTradeItems(GetTradeTargetItemInfo, GetTradeTargetItemLink)
  local hasContent = (gm > 0 or tm > 0 or #gi > 0 or #ti > 0)
  local prev = DS.pendingTrade
  -- 防止交易窗口关闭瞬间（物品格已清空但 UnitName("NPC") 尚未清空）把已采集到的装备洗白
  if not isNewTrade and not hasContent and prev and (prev.giveMoney > 0 or prev.takeMoney > 0 or #(prev.giveItems or {}) > 0 or #(prev.takeItems or {}) > 0) then
    if Text(target) and target ~= "" and (not prev.target or prev.target == "未知玩家") then
      prev.target = target
    end
    prev.at = time()
    return
  end
  if (Text(target) and target ~= "") or hasContent then
    DS.pendingTrade = {
      at = time(),
      target = (Text(target) and target ~= "") and target or (prev and prev.target) or "未知玩家",
      giveMoney = gm,
      takeMoney = tm,
      giveItems = gi,
      takeItems = ti,
    }
  end
end

local function FormatTradeDetail(tr)
  local parts = {}
  if tr.takeItems and #tr.takeItems > 0 then
    parts[#parts + 1] = "收 " .. table.concat(tr.takeItems, " ")
  end
  if tr.giveItems and #tr.giveItems > 0 then
    parts[#parts + 1] = "出 " .. table.concat(tr.giveItems, " ")
  end
  local itemNote = #parts > 0 and ("（" .. table.concat(parts, " / ") .. "）") or ""
  local net = (tr.takeMoney or 0) - (tr.giveMoney or 0)
  if net < 0 then
    return "交易给 " .. (tr.target or "玩家") .. itemNote
  elseif net > 0 then
    return "与 " .. (tr.target or "玩家") .. " 交易收入" .. itemNote
  end
  return "与 " .. (tr.target or "玩家") .. " 交易物品" .. itemNote
end

local MAX_RAID_LOOT = 500
local recentTradeLoot = {}

-- 友好解析金币输入（支持 "500" / "500.5" / "500g" / "500金20银" / "20银" / "100c"，纯数字默认为金）
function DS.ParseGoldInput(text)
  if type(text) == "number" then
    return text >= 0 and math.floor(text * 10000 + 0.5) or nil
  end
  local s = DS.Trim(tostring(text or ""))
  if s == "" then
    return nil
  end
  local pure = tonumber(s)
  if pure ~= nil then
    if pure < 0 then return nil end
    return math.floor(pure * 10000 + 0.5)
  end
  local lower = s:lower():gsub("%s+", "")
  local hasUnit = false
  local total = 0
  local g = tonumber(lower:match("([%d%.]+)g") or lower:match("([%d%.]+)金"))
  if g then
    total = total + g * 10000
    hasUnit = true
  end
  local sl = tonumber(lower:match("([%d%.]+)s") or lower:match("([%d%.]+)银"))
  if sl then
    total = total + sl * 100
    hasUnit = true
  end
  local c = tonumber(lower:match("([%d%.]+)c") or lower:match("([%d%.]+)铜"))
  if c then
    total = total + c
    hasUnit = true
  end
  if hasUnit and total >= 0 then
    return math.floor(total + 0.5)
  end
  return nil
end

function DS.HasRecentRaidLoot(nowTime, windowSecs)
  local list = DS.data and DS.data.raidLoot
  if type(list) ~= "table" or #list == 0 then
    return false
  end
  nowTime = nowTime or time()
  local win = windowSecs or 1800
  local last = list[#list]
  return last and last.at and (nowTime - last.at) <= win or false
end

local function ConsumeRecentTradeLoot(itemID, nowTime)
  local rec = recentTradeLoot[itemID]
  if not rec then
    return false
  end
  if (nowTime - rec.at) <= 5 then
    recentTradeLoot[itemID] = nil
    return true
  end
  recentTradeLoot[itemID] = nil
  return false
end

-- 记录团本掉落并获得的物品（用于 G 团账本）
function DS.RecordRaidLoot(itemID, qty, link, nowTime, raidName, paid, priceFrom, partner)
  local data = DS.data
  local id = tonumber(itemID)
  if not data or not id then
    return nil
  end
  data.raidLoot = data.raidLoot or {}
  nowTime = nowTime or time()
  local q = math.max(1, tonumber(qty) or 1)
  local info = DS.GetItemInfo(id)
  local itemName = (info and info.itemName) or (Text(link) and link:match("|h%[(.-)%]|h")) or ("物品" .. tostring(id))
  local itemLink = (Text(link) and link ~= "" and link) or (info and info.itemLink) or itemName
  local quality = (info and info.quality) or 1
  local raidTitle = Text(raidName) and raidName ~= "" and raidName
    or (data.current and data.current.type == "raid" and data.current.name)
    or ZoneText(GetRealZoneText)
    or "团队副本"

  -- 若同一件物品在最近短时间内刚获得且尚未填价，按规则：如果是从交易补价，则直接更新价格而不是重复记一条
  local paidNum = tonumber(paid) or 0
  if priceFrom == "trade" then
    for i = #data.raidLoot, 1, -1 do
      local e = data.raidLoot[i]
      if e.id == id and (nowTime - (e.at or 0)) <= 1800 and (e.paid or 0) == 0 and not e.priceFrom then
        e.paid = math.max(0, math.floor(paidNum + 0.5))
        e.priceFrom = "trade"
        e.partner = Text(partner) and partner or e.partner
        if Text(link) and link ~= "" then e.link = link end
        DS.Refresh()
        return e
      end
    end
  end

  local rec = {
    id = id,
    link = itemLink,
    name = itemName,
    quality = quality,
    qty = q,
    at = nowTime,
    raid = raidTitle,
    paid = math.max(0, math.floor(paidNum + 0.5)),
    priceFrom = priceFrom,
    partner = Text(partner) and partner or nil,
  }
  data.raidLoot[#data.raidLoot + 1] = rec
  while #data.raidLoot > MAX_RAID_LOOT do
    table.remove(data.raidLoot, 1)
  end
  DS.Refresh()
  return rec
end

function DS.MatchPendingRaidLootByTrade(netPaid, partner, nowTime)
  local list = DS.data and DS.data.raidLoot
  if type(list) ~= "table" or #list == 0 or (tonumber(netPaid) or 0) <= 0 then
    return nil
  end
  nowTime = nowTime or time()
  -- 优先找最近 30 分钟内还未定价的较高品质装备（>=3），没有则找最近一条未定价记录
  local bestIdx = nil
  for i = #list, 1, -1 do
    local e = list[i]
    if (nowTime - (e.at or 0)) <= 1800 and (e.paid or 0) == 0 and not e.priceFrom then
      if (e.quality or 1) >= 3 then
        bestIdx = i
        break
      elseif not bestIdx then
        bestIdx = i
      end
    end
  end
  if not bestIdx then
    return nil
  end
  local target = list[bestIdx]
  target.paid = math.floor(netPaid + 0.5)
  target.priceFrom = "trade"
  target.partner = Text(partner) and partner or target.partner
  DS.Print(string.format("G团交易关联：已将支付给 %s 的 %s 记为 %s 的入手价格。",
    target.partner or "玩家", DS.Money(target.paid), target.link or target.name or "物品"))
  DS.Refresh()
  return target
end

function DS.SetRaidLootPrice(entry, copper, note)
  if type(entry) ~= "table" then
    return false
  end
  local p = math.max(0, math.floor((tonumber(copper) or 0) + 0.5))
  entry.paid = p
  entry.priceFrom = p > 0 and "manual" or nil
  if note ~= nil then
    local trimmed = DS.Trim(tostring(note))
    entry.note = trimmed ~= "" and trimmed or nil
  end
  DS.Refresh()
  return true
end

function DS.DeleteRaidLoot(entry)
  local list = DS.data and DS.data.raidLoot
  if type(list) ~= "table" or not entry then
    return false
  end
  for i = #list, 1, -1 do
    if list[i] == entry then
      table.remove(list, i)
      DS.Refresh()
      return true
    end
  end
  return false
end

function DS.RaidLootList(allChars)
  local out = {}
  local totalPaid, pricedCount = 0, 0
  local function addFrom(charData, charName)
    for _, e in ipairs((charData and charData.raidLoot) or {}) do
      out[#out + 1] = {
        raw = e,
        id = e.id,
        link = e.link,
        name = e.name,
        quality = e.quality or 1,
        qty = e.qty or 1,
        at = e.at or 0,
        raid = e.raid or "团队副本",
        paid = e.paid or 0,
        priceFrom = e.priceFrom,
        partner = e.partner,
        note = e.note,
        char = charName,
      }
      if (e.paid or 0) > 0 then
        totalPaid = totalPaid + (e.paid or 0)
        pricedCount = pricedCount + 1
      end
    end
  end
  if allChars and DS.db and type(DS.db.chars) == "table" then
    for key, charData in pairs(DS.db.chars) do
      if type(charData) == "table" then
        local short = key == DS.key and nil or DS.DisplayCharName(key)
        addFrom(charData, short)
      end
    end
  else
    addFrom(DS.data, nil)
  end
  table.sort(out, function(x, y)
    return (x.at or 0) > (y.at or 0)
  end)
  return out, totalPaid, pricedCount
end

function DS.CommitPendingTrade(nowTime)
  local tr = DS.pendingTrade
  local data = DS.data
  if not tr or not data then
    return nil
  end
  nowTime = nowTime or time()
  if nowTime - (tr.at or nowTime) > 180 then
    DS.pendingTrade = nil
    return nil
  end
  DS.pendingTrade = nil
  local gm, tm = tr.giveMoney or 0, tr.takeMoney or 0
  local gi, ti = tr.giveItems or {}, tr.takeItems or {}
  if gm == 0 and tm == 0 and #gi == 0 and #ti == 0 then
    return nil
  end
  data.trades = data.trades or {}
  local zone = ZoneText(GetRealZoneText)
  local rec = {
    at = nowTime,
    target = tr.target or "玩家",
    giveMoney = gm,
    takeMoney = tm,
    giveItems = gi,
    takeItems = ti,
    zone = zone ~= "" and zone or nil,
  }
  data.trades[#data.trades + 1] = rec
  while #data.trades > MAX_EXPENSES do
    table.remove(data.trades, 1)
  end
  if gm > tm then
    DS.NoteSpendHint("trade", FormatTradeDetail(rec))
  elseif tm > gm then
    DS.NoteIncomeHint("trade", FormatTradeDetail(rec))
  end
  for _, itemStr in ipairs(gi) do
    local sid = tonumber(tostring(itemStr):match("|Hitem:(%-?%d+)"))
    local sq = tonumber(tostring(itemStr):match("×(%d+)$")) or 1
    if sid then
      DS.NoteSoldItem(sid, sq)
    end
  end
  -- G团交易价格检测：在团队副本内（或刚离开团本30分钟内）交易获得装备或支付金币时自动记录/关联入手价
  local inRaidNow = (data.current and data.current.type == "raid")
  local raidCtx = inRaidNow or DS.HasRecentRaidLoot(nowTime, 1800)
  local netPaid = math.max(0, gm - tm)
  if raidCtx then
    local parsedTake = {}
    for _, itemStr in ipairs(ti) do
      local sid = tonumber(tostring(itemStr):match("|Hitem:(%-?%d+)"))
      local sq = tonumber(tostring(itemStr):match("×(%d+)$")) or 1
      local slink = tostring(itemStr):gsub("×%d+$", "")
      if sid then
        parsedTake[#parsedTake + 1] = { id = sid, qty = sq, link = slink }
      end
    end
    if #parsedTake > 0 then
      local raidName = (data.current and data.current.type == "raid" and data.current.name) or (zone ~= "" and zone) or "团队副本"
      for idx, tk in ipairs(parsedTake) do
        local assignPaid = (idx == 1 and netPaid > 0) and netPaid or 0
        local assignFrom = assignPaid > 0 and "trade" or nil
        DS.RecordRaidLoot(tk.id, tk.qty, tk.link, nowTime, raidName, assignPaid, assignFrom, rec.target)
        recentTradeLoot[tk.id] = { at = nowTime, qty = tk.qty }
      end
      if netPaid > 0 then
        DS.Print(string.format("G团交易记录：已记入 %s（价格 %s，交易对象 %s）。",
          parsedTake[1].link, DS.Money(netPaid), rec.target))
      end
    elseif netPaid > 0 then
      DS.MatchPendingRaidLootByTrade(netPaid, rec.target, nowTime)
    end
  end
  DS.Refresh()
  return rec
end

function DS.AllTrades(allChars)
  local out = {}
  local function addFrom(charData, charName)
    for _, tr in ipairs((charData and charData.trades) or {}) do
      out[#out + 1] = {
        at = tr.at, target = tr.target, giveMoney = tr.giveMoney or 0, takeMoney = tr.takeMoney or 0,
        giveItems = tr.giveItems or {}, takeItems = tr.takeItems or {}, zone = tr.zone, char = charName,
      }
    end
  end
  if allChars and DS.db and type(DS.db.chars) == "table" then
    for key, charData in pairs(DS.db.chars) do
      if type(charData) == "table" then
        local short = key == DS.key and nil or DS.DisplayCharName(key)
        addFrom(charData, short)
      end
    end
  else
    addFrom(DS.data, nil)
  end
  table.sort(out, function(x, y)
    return (x.at or 0) > (y.at or 0)
  end)
  return out
end

function DS.DeleteTrade(rec)
  local data = DS.data
  if not data or type(data.trades) ~= "table" or not rec then
    return false
  end
  for i = #data.trades, 1, -1 do
    local tr = data.trades[i]
    if tr == rec or (tr.at == rec.at and tr.target == rec.target and (tr.giveMoney or 0) == (rec.giveMoney or 0) and (tr.takeMoney or 0) == (rec.takeMoney or 0)) then
      if DS.RecordTombstone then DS.RecordTombstone("trade", tr, DS.key) end
      table.remove(data.trades, i)
      DS.Refresh()
      return true
    end
  end
  return false
end

-- 判断这笔正向收入（amount > 0）来自哪里，并返回是否可短期合并（灰色卖店/低价值拾取可合并；AH/玩家交易/高价单品单独列出）
local function ClassifyIncome(nowTime, cat)
  if type(DS.incomeHintQueue) == "table" then
    while #DS.incomeHintQueue > 0 do
      local qh = table.remove(DS.incomeHintQueue, 1)
      if qh and nowTime - (qh.at or 0) <= 5 then
        if DS.lastIncomeHint == qh then DS.lastIncomeHint = nil end
        return qh.kind or cat or "loot", qh.detail or (DS.INCOME_LABEL[qh.kind] or "其他收入"), qh.quality, qh.itemID, qh.qty, qh.itemName, qh.internal
      end
    end
  end
  local hint = DS.lastIncomeHint
  if hint and nowTime - hint.at <= 5 then
    DS.lastIncomeHint = nil
    return hint.kind or cat or "loot", hint.detail or (DS.INCOME_LABEL[hint.kind] or "其他收入"), hint.quality, hint.itemID, hint.qty, hint.itemName, hint.internal
  end
  if FrameShown("MailFrame") then
    return "mail", "邮箱收款"
  end
  if FrameShown("AuctionFrame") or FrameShown("AuctionHouseFrame") then
    return "auction", "拍卖行买卖"
  end
  if FrameShown("MerchantFrame") then
    return "vendor", "商人卖店", 0
  end
  if FrameShown("TradeFrame") then
    if DS.pendingTrade then
      return "trade", FormatTradeDetail(DS.pendingTrade)
    end
    local target = type(UnitName) == "function" and UnitName("NPC") or nil
    return "trade", (Text(target) and target ~= "") and ("与 " .. target .. " 交易收入") or "玩家交易收入"
  end
  return "loot", "拾取金币"
end

local function ShouldMergeIncome(kind, amt, quality)
  if kind == "auction" or kind == "trade" or kind == "mail" then
    return false
  end
  if kind == "vendor" then
    -- 灰色/低价值（< 1 金）卖店合并；>= 1 金且绿/蓝/紫单品单独列出
    return amt < 10000 or (tonumber(quality) or 0) <= 1
  end
  if kind == "quest" then
    return amt < 10000
  end
  -- 拾取金币（散落铜/银币）5 分钟内合并
  return amt < 10000
end

local function MergeIncomeInto(prev, amt, detail, at)
  if type(prev.sub) ~= "table" then
    prev.sub = { { text = prev.detail or (DS.INCOME_LABEL[prev.kind] or "收入"), count = prev.count or 1, amount = prev.amount or 0 } }
  end
  local found = false
  for _, it in ipairs(prev.sub) do
    if it.text == detail then
      it.count = (it.count or 1) + 1
      it.amount = (it.amount or 0) + amt
      found = true
      break
    end
  end
  if not found then
    if #prev.sub < 30 then
      prev.sub[#prev.sub + 1] = { text = detail, count = 1, amount = amt }
    else
      local tail = prev.sub[#prev.sub]
      tail.count = (tail.count or 1) + 1
      tail.amount = (tail.amount or 0) + amt
    end
  end
  prev.amount = (prev.amount or 0) + amt
  prev.at = math.max(prev.at or 0, at or 0)
  prev.count = (prev.count or 1) + 1
  if #prev.sub == 1 then
    prev.detail = string.format("%s（%d 笔）", prev.sub[1].text, prev.count)
  else
    prev.detail = string.format("%s 等 %d 项（%d 笔）", prev.sub[1].text, #prev.sub, prev.count)
  end
end

function DS.RecordIncome(amount, kind, detail, nowTime, quality, itemID, qty, itemName, internal)
  local data = DS.data
  local amt = math.floor((tonumber(amount) or 0) + 0.5)
  if not data or amt <= 0 then
    return
  end
  data.incomes = data.incomes or {}
  local at = nowTime or time()
  local k = kind or "loot"
  local d = detail or DS.INCOME_LABEL[k] or "其他收入"
  local zone = ZoneText(GetRealZoneText)
  local z = zone ~= "" and zone or nil
  local mergeable = (not internal) and ShouldMergeIncome(k, amt, quality) or false
  local prev = data.incomes[#data.incomes]
  if mergeable and prev and prev.mergeable and prev.kind == k and prev.zone == z and math.abs(at - (prev.at or 0)) <= EXPENSE_MERGE_WINDOW then
    MergeIncomeInto(prev, amt, d, at)
    if k == "vendor" then NoteCityService(at) end
    return
  end
  local cost, mats, craftMatched, buyCost, buyMatched = 0, nil, 0, 0, 0
  local wantQty = math.max(1, tonumber(qty) or 1)
  local matchName
  if k == "auction" then
    matchName = itemName or d:match("^拍卖行售出%s+(.-)%s*[×x]%d+$") or d:match("^拍卖行售出%s+(.+)$") or d:match("^拍卖成功：(.+)$") or d:match("^拍卖成功:%s*(.+)$")
    cost, mats, craftMatched = DS.ConsumeCraftCost(itemID, matchName, wantQty)
    if craftMatched < wantQty then
      buyCost, buyMatched = DS.ConsumeBuyCost(itemID, matchName, wantQty - craftMatched)
      cost = cost + buyCost
    end
    if craftMatched == 0 and buyMatched == 0 then
      local rc, rmats = DS.FindCraftRecipeCost(itemID, matchName)
      if rc and rc > 0 then
        cost = rc * wantQty
        mats = rmats
        craftMatched = wantQty
      end
    end
  end
  local totalMatched = craftMatched + buyMatched
  local rec = {
    at = at,
    amount = amt,
    kind = k,
    detail = d,
    zone = z,
    mergeable = mergeable or nil,
    internal = internal and true or nil,
  }
  if totalMatched > 0 then
    if craftMatched > 0 then
      rec.crafted = true
    end
    if buyMatched > 0 then
      rec.resale = true
    end
    rec.costSource = (craftMatched > 0 and buyMatched > 0) and "mixed" or (craftMatched > 0 and "craft" or "resale")
    rec.cost = cost
    rec.profit = amt - cost
    rec.qty = math.max(1, tonumber(qty) or totalMatched)
    rec.itemID = tonumber(itemID) or nil
    rec.itemName = StripBrackets(itemName) or StripBrackets(d:match("^拍卖行售出%s+(.-)%s*[×x]%d+$") or d:match("^拍卖行售出%s+(.+)$"))
    rec.mats = mats
  elseif k == "auction" then
    rec.qty = wantQty
    local resolvedName = ExtractAuctionItemName(itemName, d)
    rec.itemID = tonumber(itemID) or (resolvedName and DS.FindItemIDByName(resolvedName)) or nil
    rec.itemName = resolvedName
  end
  if k == "auction" and not rec.itemID and rec.itemName then
    rec.itemID = DS.FindItemIDByName(rec.itemName)
  end
  data.incomes[#data.incomes + 1] = rec
  while #data.incomes > MAX_EXPENSES do
    table.remove(data.incomes, 1)
  end
  if k == "auction" then
    InvalidateSoldIndex()
    InvalidatePriceCaches(rec.itemID)
  elseif k == "mail" then
    InvalidateInternalTransfers()
  end
  if k == "auction" and amt > 0 and (rec.itemID or rec.itemName) then
    local q = math.max(1, tonumber(rec.qty) or wantQty)
    local unit = math.floor(amt / q + 0.5)
    local n = DS.ApplyVerifiedSalePrice(rec.itemID, rec.itemName, unit, at)
    if n > 0 then
      local dispName = rec.itemName or (rec.itemID and DS.ItemName and DS.ItemName(rec.itemID)) or "物品"
      DS.Print(string.format("已按实际成交价 %s 更新 [%s] 的掉落与参考估价。", DS.Money(unit), dispName))
      DS.Refresh()
    end
  end
  if k == "vendor" then
    NoteCityService(at)
  end
end

function DS.AllIncomes(allChars, kindFilter)
  local out = {}
  local wantAll = not kindFilter or kindFilter == "all"
  local function collect(list, charName)
    for _, inc in ipairs(list or {}) do
      if wantAll or inc.kind == kindFilter then
        if charName then
          out[#out + 1] = {
            at = inc.at, amount = inc.amount, kind = inc.kind, detail = inc.detail,
            count = inc.count, sub = inc.sub, zone = inc.zone, char = charName,
            crafted = inc.crafted, resale = inc.resale, costSource = inc.costSource,
            cost = inc.cost, profit = inc.profit,
            itemID = inc.itemID, itemName = inc.itemName, qty = inc.qty, mats = inc.mats,
            internal = inc.internal, internalPairAt = inc.internalPairAt, internalPairAmt = inc.internalPairAmt,
          }
        else
          out[#out + 1] = inc
        end
      end
    end
  end
  if allChars and DS.db and type(DS.db.chars) == "table" then
    for key, charData in pairs(DS.db.chars) do
      if type(charData) == "table" then
        local shortChar = DS.DisplayCharName(key)
        collect(charData.incomes, shortChar)
      end
    end
    table.sort(out, function(a, b)
      return (a.at or 0) < (b.at or 0)
    end)
  else
    collect(DS.data and DS.data.incomes, nil)
  end
  return out
end

-- 统一统计指定时段的「拍卖行买卖」收入、买料花费、制造成本、赚取差价与待售库存规划
function DS.AuctionTradeStats(which, now, allChars, sortBy)
  which = which or "all"
  now = now or time()
  sortBy = sortBy or (DS.db and DS.db.settings and DS.db.settings.auctionSort) or "amount"
  local dayKey = DS.PeriodKey(now, "day")
  local weekKey = DS.PeriodKey(now, "week")
  local monthKey = DS.PeriodKey(now, "month")
  local function matchAt(t)
    if not t then return false end
    if which == "all" then return true end
    if which == "today" then return DS.PeriodKey(t, "day") == dayKey end
    if which == "week" then return DS.PeriodKey(t, "week") == weekKey end
    if which == "month" then return DS.PeriodKey(t, "month") == monthKey end
    return true
  end

  local soldTotal, buyTotal, craftSoldCost, craftProfit, craftSoldCount = 0, 0, 0, 0, 0
  local byKey, byItem = {}, {}
  local isTimeMode = (sortBy == "time")
  local function getRow(name, itemID, at)
    local clean = StripBrackets(name) or (itemID and ("物品#" .. itemID)) or "其他拍品"
    local dayBucket = isTimeMode and DS.PeriodKey(tonumber(at) or now, "day") or nil
    local key = dayBucket and (dayBucket .. "|" .. clean) or clean
    local row = byKey[key]
    if not row then
      row = {
        name = clean, itemID = itemID, soldCount = 0, soldAmount = 0,
        craftCost = 0, profit = 0, craftedCount = 0, pendingCount = 0, pendingCost = 0,
        lastAt = 0, dayKey = dayBucket,
      }
      byKey[key] = row
      byItem[#byItem + 1] = row
    elseif not row.itemID and itemID then
      row.itemID = itemID
    end
    return row
  end

  for _, inc in ipairs(DS.AllIncomes(allChars, "auction")) do
    if matchAt(inc.at) then
      local amt = tonumber(inc.amount) or 0
      soldTotal = soldTotal + amt
      local q = math.max(1, tonumber(inc.qty) or 1)
      local rawName = inc.itemName or inc.detail:match("^拍卖行售出%s+(.-)%s*[×x]%d+$") or inc.detail:match("^拍卖行售出%s+(.+)$") or inc.detail
      local row = getRow(rawName, inc.itemID, inc.at)
      row.soldCount = row.soldCount + q
      row.soldAmount = row.soldAmount + amt
      if (tonumber(inc.at) or 0) > (row.lastAt or 0) then
        row.lastAt = tonumber(inc.at) or 0
      end
      if inc.crafted or inc.resale then
        local c = tonumber(inc.cost) or 0
        local p = tonumber(inc.profit) or (amt - c)
        craftSoldCost = craftSoldCost + c
        craftProfit = craftProfit + p
        craftSoldCount = craftSoldCount + q
        row.craftCost = row.craftCost + c
        row.profit = row.profit + p
        row.craftedCount = row.craftedCount + q
      end
    end
  end

  for _, ex in ipairs(DS.AllExpenses(allChars, "auction")) do
    if matchAt(ex.at) then
      buyTotal = buyTotal + (tonumber(ex.amount) or 0)
    end
  end

  local pendingCount, pendingCost = 0, 0
  local hasLiveBag = (type(C_Container) == "table" and type(C_Container.GetContainerNumSlots) == "function"
    and (tonumber(C_Container.GetContainerNumSlots(0)) or 0) > 0)
    or (type(GetContainerNumSlots) == "function" and (tonumber(GetContainerNumSlots(0)) or 0) > 0)
  local liveBagCounts = hasLiveBag and ScanBagItemCounts() or nil
  local function scanPending(charData)
    if type(charData) ~= "table" then return end
    local isCurrent = (charData == DS.data)
    local hasBankSnap = type(charData.bank) == "table" and charData.bank.updatedAt ~= nil
    local checkOwned = (isCurrent and (hasLiveBag or hasBankSnap)) or (not isCurrent and hasBankSnap)
    local ownedLeft = nil
    if checkOwned then
      ownedLeft = {}
      if isCurrent and liveBagCounts then
        for id, cnt in pairs(liveBagCounts) do
          ownedLeft[tonumber(id) or id] = (ownedLeft[tonumber(id) or id] or 0) + (tonumber(cnt) or 0)
        end
      end
      if type(charData.bank) == "table" and type(charData.bank.items) == "table" then
        for id, cnt in pairs(charData.bank.items) do
          local numId = tonumber(id) or id
          ownedLeft[numId] = (ownedLeft[numId] or 0) + (tonumber(cnt) or 0)
        end
      end
    end
    local function takeOwned(itemID, wantQty)
      if not ownedLeft then return wantQty end
      local id = tonumber(itemID)
      if not id then return wantQty end
      local left = ownedLeft[id] or 0
      if left <= 0 then return 0 end
      local take = math.min(wantQty, left)
      ownedLeft[id] = left - take
      return take
    end

    for _, q in ipairs(charData.craftQueue or {}) do
      local take = takeOwned(q.itemID, 1)
      if take > 0 then
        pendingCount = pendingCount + 1
        pendingCost = pendingCost + (tonumber(q.cost) or 0)
        local row = getRow(q.name, q.itemID, q.at)
        row.pendingCount = row.pendingCount + 1
        row.pendingCost = row.pendingCost + (tonumber(q.cost) or 0)
        if (tonumber(q.at) or 0) > (row.lastAt or 0) then
          row.lastAt = tonumber(q.at) or 0
        end
      end
    end
    for _, lot in ipairs(charData.buyQueue or {}) do
      local lq = tonumber(lot.qty) or 0
      if lq > 0 then
        local take = takeOwned(lot.itemID, lq)
        if take > 0 then
          local lc = (tonumber(lot.unit) or 0) * take
          pendingCount = pendingCount + take
          pendingCost = pendingCost + lc
          local row = getRow(lot.name, lot.itemID, lot.at)
          row.pendingCount = row.pendingCount + take
          row.pendingCost = row.pendingCost + lc
          if (tonumber(lot.at) or 0) > (row.lastAt or 0) then
            row.lastAt = tonumber(lot.at) or 0
          end
        end
      end
    end
  end
  if allChars and DS.db and type(DS.db.chars) == "table" then
    for _, cd in pairs(DS.db.chars) do
      if type(cd) == "table" then scanPending(cd) end
    end
  else
    scanPending(DS.data)
  end

  table.sort(byItem, function(a, b)
    if sortBy == "time" then
      if (a.lastAt or 0) ~= (b.lastAt or 0) then
        return (a.lastAt or 0) > (b.lastAt or 0)
      end
      return (a.soldAmount + a.pendingCost) > (b.soldAmount + b.pendingCost)
    end
    if a.profit ~= b.profit then return a.profit > b.profit end
    if a.soldAmount ~= b.soldAmount then return a.soldAmount > b.soldAmount end
    return a.pendingCost > b.pendingCost
  end)

  return {
    soldTotal = soldTotal,
    buyTotal = buyTotal,
    netCash = soldTotal - buyTotal,
    craftSoldCost = craftSoldCost,
    craftProfit = craftProfit,
    craftSoldCount = craftSoldCount,
    pendingCount = pendingCount,
    pendingCost = pendingCost,
    byItem = byItem,
  }
end

-- 配方制造实时利润榜：结合缓存配方材料成本（优先最新平均买入价/市价）与 AH 最新一口价，扣除 5% 手续费计算净利
-- knownMode: nil/false=跨专业全部, true/"known"=本角色全部已会, "active"=当前专业(已会), "active_all"=当前专业(含未学)
function DS.CraftProfitRanking(onlyProfitable, knownMode)
  local cc = DS.db and DS.db.craftCosts
  if type(cc) ~= "table" then return {} end
  local now = time()
  local modeKey = tostring(knownMode == nil and false or knownMode)
  if modeKey == "active" or modeKey == "active_all" then
    modeKey = modeKey .. ":" .. tostring(DS.activeTradeProf or "")
  end
  local cached = craftRankCache[modeKey]
  local fullList
  if cached and (now - cached.at) < 15 then
    fullList = cached.list
  else
    local activeProf = DS.activeTradeProf
    local hasActiveMap = type(DS.activeTradeRecipes) == "table" and next(DS.activeTradeRecipes) ~= nil
    local hasActiveProf = (activeProf ~= nil and activeProf ~= "")
    local wantActive = (knownMode == "active" or knownMode == "active_all") and (hasActiveMap or hasActiveProf)
    local useKnown = (knownMode == true or knownMode == "known" or knownMode == "active")
    local seen, out = {}, {}
    local matUnitCache = {}
    local matSrcCache = {}
    local function FastMatCost(mid)
      local u = matUnitCache[mid]
      if u ~= nil then
        return u or 0, matSrcCache[mid]
      end
      local p, src = DS.MaterialUnitCost(mid)
      matUnitCache[mid] = (p and p > 0) and p or false
      matSrcCache[mid] = src
      return p or 0, src
    end
    for _, entry in pairs(cc) do
      if type(entry) == "table" and entry.itemID and not seen[entry.itemID] then
        seen[entry.itemID] = true
        local id = tonumber(entry.itemID)
        local clean = StripBrackets(entry.name)
        local known = DS.IsKnownRecipe(id, entry.name)
        local matchActive = true
        if wantActive then
          local profMatch = (not activeProf) or (entry.prof == activeProf)
          if hasActiveMap then
            local inMap = DS.activeTradeRecipes["id:" .. id] or (clean and DS.activeTradeRecipes["name:" .. clean])
            matchActive = inMap and (not entry.prof or profMatch)
          else
            matchActive = (activeProf ~= nil and entry.prof == activeProf)
          end
        end
        if matchActive and (not useKnown or known) then
          -- 过滤拾取绑定(BoP=1)或任务物品(4)，这些成品无法在拍卖行出售
          local info = DS.GetItemInfo and DS.GetItemInfo(id) or nil
          local bindType = info and info.bindType
          local tradable = (bindType ~= 1 and bindType ~= 4)
          local cost = 0
          local allValid = false
          local liveMats = nil
          local made = math.max(1, tonumber(entry.made) or 1)
          if tradable and type(entry.mats) == "table" and #entry.mats > 0 then
            local sum = 0
            allValid = true
            liveMats = {}
            for _, m in ipairs(entry.mats) do
              local mid = tonumber(m.id)
              local cnt = tonumber(m.count) or 0
              if cnt > 0 then
                if not mid then
                  allValid = false
                else
                  local u, src = FastMatCost(mid)
                  if (u or 0) <= 0 then
                    u = tonumber(m.unit) or 0
                    src = m.src
                  end
                  if (u or 0) <= 0 then
                    allValid = false
                  else
                    sum = sum + u * cnt
                  end
                  -- 排行循环内绝不批量调用 DS.ItemName 轰炸 RequestLoadItemDataByID，悬停时再按需取名
                  liveMats[#liveMats + 1] = {
                    id = mid,
                    name = m.name or ("物品" .. tostring(mid)),
                    count = cnt,
                    unit = u,
                    src = src or m.src or "缓存",
                  }
                end
              end
            end
            if allValid and sum > 0 then
              cost = math.floor(sum / made + 0.5)
            end
          end
          local sellPrice, sellSrc = nil, nil
          if tradable and allValid and cost > 0 then
            sellPrice, sellSrc = DS.CurrentAssetPrice(id)
          end
          if tradable and allValid and cost > 0 and sellPrice and sellPrice > 0 then
            local netSell = math.floor(sellPrice * 0.95 + 0.5)
            local profit = netSell - cost
            local margin = profit * 100 / cost
            out[#out + 1] = {
              itemID = id,
              name = entry.name or (info and info.itemName) or ("物品" .. tostring(id)),
              prof = entry.prof,
              known = known,
              cost = cost,
              sellPrice = sellPrice,
              sellSrc = sellSrc or "拍卖行",
              netSell = netSell,
              profit = profit,
              margin = margin,
              mats = (liveMats and #liveMats > 0) and liveMats or entry.mats,
            }
          end
        end
      end
    end
    table.sort(out, function(a, b)
      if a.profit ~= b.profit then return a.profit > b.profit end
      if a.margin ~= b.margin then return a.margin > b.margin end
      return (a.sellPrice or 0) > (b.sellPrice or 0)
    end)
    fullList = out
    craftRankCache[modeKey] = { list = fullList, at = now }
  end
  if not onlyProfitable then
    return fullList
  end
  local profOnly = {}
  for _, it in ipairs(fullList) do
    if it.profit > 0 then
      profOnly[#profOnly + 1] = it
    end
  end
  return profOnly
end

-- 副本与野外 Farm 综合 GPH 效率对比榜（合并副本与野外记录，按每小时效率降序）
function DS.GphRanking(allChars)
  local byKey, list = {}, {}
  local function ensure(kind, name)
    local clean = name or (kind == "farm" and "野外区域" or "副本")
    local key = kind .. ":" .. clean
    local r = byKey[key]
    if not r then
      r = {
        kind = kind,
        kindLabel = kind == "farm" and "野外" or "副本",
        name = clean,
        count = 0,
        secs = 0,
        coin = 0,
        quest = 0,
        vendorLoot = 0,
        loot = 0,
        itemCounts = {},
      }
      byKey[key] = r
      list[#list + 1] = r
    end
    return r
  end
  local function addItems(r, rec)
    if type(rec.items) ~= "table" then return end
    for k, v in pairs(rec.items) do
      local id, q
      if type(v) == "table" then
        id, q = tonumber(v[1]), tonumber(v[2]) or 0
      else
        id, q = tonumber(k), tonumber(v) or 0
      end
      if id and q > 0 then
        r.itemCounts[id] = (r.itemCounts[id] or 0) + q
      end
    end
  end
  local function scanChar(cd)
    if type(cd) ~= "table" then return end
    for _, rec in ipairs(cd.runs or {}) do
      local f = DS.Figures(rec)
      if f and (f.secs or 0) > 0 then
        local r = ensure("dungeon", DS.Group(rec.name))
        r.count = r.count + 1
        r.secs = r.secs + f.secs
        r.coin = r.coin + f.coin
        r.quest = r.quest + f.quest
        r.vendorLoot = r.vendorLoot + (f.vendorLoot or 0)
        r.loot = r.loot + f.loot
        addItems(r, rec)
      end
    end
    for _, fRec in ipairs(cd.farms or {}) do
      local secs = tonumber(fRec.secs) or 0
      if secs > 0 then
        local r = ensure("farm", fRec.name)
        r.count = r.count + 1
        r.secs = r.secs + secs
        r.coin = r.coin + (tonumber(fRec.coin) or 0)
        r.vendorLoot = r.vendorLoot + (tonumber(fRec.vendorLoot) or 0)
        r.loot = r.loot + (tonumber(fRec.loot) or 0)
        addItems(r, fRec)
      end
    end
  end
  if allChars and DS.db and type(DS.db.chars) == "table" then
    for _, cd in pairs(DS.db.chars) do
      scanChar(cd)
    end
  else
    scanChar(DS.data)
  end
  for _, r in ipairs(list) do
    local real = r.coin + r.quest
    local yield = real + r.vendorLoot
    local estTotal = real + r.loot
    r.real = real
    r.yield = yield
    r.estTotal = estTotal
    r.gph = r.secs > 0 and (yield * 3600 / r.secs) or 0
    r.estGph = r.secs > 0 and (estTotal * 3600 / r.secs) or 0
    local tops = {}
    for id, cnt in pairs(r.itemCounts) do
      local p = DS.CurrentAssetPrice(id) or DS.VendorPrice(id) or 0
      tops[#tops + 1] = { id = id, count = cnt, value = p * cnt }
    end
    table.sort(tops, function(a, b) return a.value > b.value end)
    r.topItems = {}
    for i = 1, math.min(3, #tops) do
      r.topItems[i] = tops[i]
    end
    r.itemCounts = nil
  end
  table.sort(list, function(a, b)
    if a.estGph ~= b.estGph then return a.estGph > b.estGph end
    return a.gph > b.gph
  end)
  return list
end

local NormalizeLedgerDay

-- 删除单条收入明细（同时同步修正当天的台账 income / 对应分类 / net，保持账目一致）
function DS.DeleteIncome(rec)
  local data = DS.data
  if not data or type(data.incomes) ~= "table" or not rec then
    return false
  end
  for i = #data.incomes, 1, -1 do
    if data.incomes[i] == rec then
      if DS.RecordTombstone then DS.RecordTombstone("income", rec, DS.key) end
      table.remove(data.incomes, i)
      local amt = tonumber(rec.amount) or 0
      if amt > 0 and rec.at then
        local l = DS.LedgerDay(DS.PeriodKey(rec.at, "day"), false)
        if l then
          NormalizeLedgerDay(l)
          l.income = math.max(0, (l.income or 0) - amt)
          local cat = rec.kind
          if cat == "auction" then cat = "mail" end
          if cat == "loot" or cat == "quest" or cat == "vendor" or cat == "mail" or cat == "trade" then
            if (l[cat] or 0) > 0 then
              l[cat] = math.max(0, (l[cat] or 0) - amt)
            end
          end
          l.net = (l.income or 0) - (l.expense or 0)
        end
      end
      DS.Refresh()
      return true
    end
  end
  return false
end

-- 判断 dayKey（YYYY-MM-DD）是否落在指定统计周期内（today / week / month / all）
local function MatchDayKey(which, dayKey, now)
  if type(dayKey) ~= "string" then
    return false
  end
  if which == "all" then
    return true
  elseif which == "today" then
    return dayKey == DS.PeriodKey(now, "day")
  elseif which == "month" then
    return dayKey:sub(1, 7) == DS.PeriodKey(now, "month")
  elseif which == "week" then
    local y, m, d = dayKey:match("^(%d+)-(%d+)-(%d+)$")
    if not y then
      return false
    end
    local t = time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12, min = 0, sec = 0 })
    return DS.PeriodKey(t, "week") == DS.PeriodKey(now, "week")
  end
  return false
end

-- 计算未卖出物品预估价值及明细（按周期扣减 soldByDay 已卖出记录与忽略物品，避免重复计入）
local function CalcUnsoldLoot(which, now, allChars, wantDetails)
  which = which or "today"
  now = now or time()
  local function matchRun(r)
    local t = r and (r.at or r.startedAt)
    if not t then return false end
    return MatchDayKey(which, DS.PeriodKey(t, "day"), now)
  end
  local total = 0
  local allItems = wantDetails and {} or nil
  local function calcChar(charData)
    if type(charData) ~= "table" then return 0 end
    local itemMap = {}
    local function addRunItems(r)
      for k, v in pairs(r.items or {}) do
        if type(v) == "table" then
          if v[1] and (tonumber(v[2]) or 0) > 0 then
            itemMap[v[1]] = (itemMap[v[1]] or 0) + (tonumber(v[2]) or 0)
          end
        elseif k and (tonumber(v) or 0) > 0 then
          itemMap[k] = (itemMap[k] or 0) + (tonumber(v) or 0)
        end
      end
    end
    for _, r in ipairs(charData.runs or {}) do
      if matchRun(r) then addRunItems(r) end
    end
    if charData.current and matchRun(charData.current) then
      addRunItems(charData.current)
    end
    for _, f in ipairs(charData.farms or {}) do
      if matchRun(f) then addRunItems(f) end
    end
    if charData.farm and matchRun(charData.farm) then
      addRunItems(charData.farm)
    end
    -- 按天扣减已卖出/核销物品（支持 today/week/month/all 全周期）
    local soldDays = {}
    if type(charData.soldByDay) == "table" then
      for dk, items in pairs(charData.soldByDay) do
        if MatchDayKey(which, dk, now) and type(items) == "table" then
          soldDays[dk] = true
          for id, sq in pairs(items) do
            if itemMap[id] then
              itemMap[id] = math.max(0, itemMap[id] - (tonumber(sq) or 0))
            end
          end
        end
      end
    end
    -- 兼容尚未迁移的旧版 soldToday
    if type(charData.soldToday) == "table" and not charData.soldToday.migrated
      and Text(charData.soldToday.dayKey) and not soldDays[charData.soldToday.dayKey]
      and MatchDayKey(which, charData.soldToday.dayKey, now) then
      for id, sq in pairs(charData.soldToday.items or {}) do
        if itemMap[id] then
          itemMap[id] = math.max(0, itemMap[id] - (tonumber(sq) or 0))
        end
      end
    end
    local ignored = type(charData.ignoredUnsold) == "table" and charData.ignoredUnsold or nil
    local sum = 0
    for id, cnt in pairs(itemMap) do
      if cnt > 0 and not (ignored and ignored[id]) then
        local p = DS.ItemPrice(id)
        if p and p > 0 then
          sum = sum + p * cnt
          if allItems then
            local src = DS.priceSource and DS.priceSource[id] or nil
            local srcLabel = (DS.PRICE_LABEL and src and DS.PRICE_LABEL[src]) or "估价"
            local entry = allItems[id]
            if entry then
              entry.count = entry.count + cnt
              entry.totalPrice = entry.totalPrice + p * cnt
            else
              allItems[id] = {
                id = id,
                count = cnt,
                unitPrice = p,
                totalPrice = p * cnt,
                source = src,
                sourceLabel = srcLabel,
              }
            end
          end
        end
      end
    end
    return sum
  end
  if allChars and DS.db and type(DS.db.chars) == "table" then
    for _, charData in pairs(DS.db.chars) do
      total = total + calcChar(charData)
    end
  else
    total = calcChar(DS.data)
  end
  total = math.floor(total + 0.5)
  if not wantDetails then
    return total
  end
  local list = {}
  for _, entry in pairs(allItems) do
    entry.totalPrice = math.floor(entry.totalPrice + 0.5)
    list[#list + 1] = entry
  end
  table.sort(list, function(a, b)
    if a.totalPrice ~= b.totalPrice then
      return a.totalPrice > b.totalPrice
    end
    return tostring(a.id) < tostring(b.id)
  end)
  return total, list
end

-- 未卖出物品预估价值（今日副本拾取物减去已卖出记录，避免重复计入）
function DS.UnsoldLootValue(which, now, allChars)
  return CalcUnsoldLoot(which, now, allChars, false)
end

-- 未卖出物品预估价值及按总价降序排列的物品明细列表
function DS.UnsoldLootDetails(which, now, allChars)
  return CalcUnsoldLoot(which, now, allChars, true)
end

-- 预计总收益 = (已入账真实收入 - 成本开销) + 未卖出物品预估 = 背包净收益 + 未卖出物品预估
function DS.ExpectedIncome(which, now, allChars)
  local bag = DS.BagLedger(which or "today", now, allChars)
  local realNet = bag.net or ((bag.income or 0) - (bag.expense or 0))
  local unsold = DS.UnsoldLootValue(which or "today", now, allChars)
  return realNet + unsold, realNet, unsold, bag.income or 0, bag.expense or 0
end
DS.ExpectedProfit = DS.ExpectedIncome

-- 根据最近的操作线索和当前打开的窗口，判断这笔花费（amount > 0）花在了哪里
local function ClassifyExpense(nowTime)
  local hint = DS.lastSpendHint
  if hint and nowTime - hint.at <= 5 then
    DS.lastSpendHint = nil
    return hint.kind or "other", hint.detail or (DS.EXPENSE_LABEL[hint.kind] or "其他花费"), hint.itemID, hint.qty, hint.internal
  end
  if FrameShown("MerchantFrame") then
    local repairing = type(InRepairMode) == "function" and InRepairMode() == true
    if repairing then
      return "repair", "修理装备"
    end
    return "merchant", "商人购买/修理"
  end
  if FrameShown("AuctionFrame") or FrameShown("AuctionHouseFrame") then
    return "auction", "拍卖行购买/押金"
  end
  if FrameShown("MailFrame") then
    if FrameShown("SendMailFrame") then
      local target = DS.lastSendMailTarget
      if Text(target) and target ~= "" and (nowTime - (DS.lastSendMailAt or 0)) <= 10 then
        if DS.IsOwnAltName and DS.IsOwnAltName(target, DS.key) then
          return "mail", "邮寄给本号角色 " .. (DS.CleanCharShortName(target) or target), nil, nil, true
        end
        return "mail", "寄送邮件给 " .. target
      end
      return "mail", "寄送邮件/金币"
    end
    return "mail", "邮箱邮费/付费取信"
  end
  if FrameShown("TradeFrame") then
    if DS.pendingTrade then
      local detail = FormatTradeDetail(DS.pendingTrade)
      return "trade", detail
    end
    local target = type(UnitName) == "function" and UnitName("NPC") or nil
    if Text(target) and target ~= "" then
      return "trade", "交易给 " .. target
    end
    return "trade", "玩家交易"
  end
  if FrameShown("ClassTrainerFrame") then
    return "trainer", "学习技能"
  end
  if FrameShown("TaxiFrame") or FrameShown("FlightMapFrame") then
    return "taxi", "飞行路线"
  end
  return "other", "其他花费"
end

local function MergeExpenseInto(prev, amt, detail, at)
  if type(prev.sub) ~= "table" then
    prev.sub = { { text = prev.detail or (DS.EXPENSE_LABEL[prev.kind] or "其他花费"), count = prev.count or 1, amount = prev.amount or 0 } }
  end
  local found = false
  for _, it in ipairs(prev.sub) do
    if it.text == detail then
      it.count = (it.count or 1) + 1
      it.amount = (it.amount or 0) + amt
      found = true
      break
    end
  end
  if not found then
    if #prev.sub < 30 then
      prev.sub[#prev.sub + 1] = { text = detail, count = 1, amount = amt }
    else
      local tail = prev.sub[#prev.sub]
      tail.count = (tail.count or 1) + 1
      tail.amount = (tail.amount or 0) + amt
    end
  end
  prev.amount = (prev.amount or 0) + amt
  prev.at = math.max(prev.at or 0, at or 0)
  prev.count = (prev.count or 1) + 1
  if #prev.sub == 1 then
    prev.detail = string.format("%s（%d 笔）", prev.sub[1].text, prev.count)
  else
    prev.detail = string.format("%s 等 %d 项（%d 笔）", prev.sub[1].text, #prev.sub, prev.count)
  end
end

-- 记一笔花费明细（5 分钟内同类别同地点自动合并，悬停可看逐项明细；内部转账独立记录不与普通邮费合并）
function DS.RecordExpense(amount, kind, detail, nowTime, internal)
  local data = DS.data
  local amt = math.floor((tonumber(amount) or 0) + 0.5)
  if not data or amt <= 0 then
    return
  end
  data.expenses = data.expenses or {}
  local at = nowTime or time()
  local k = kind or "other"
  local d = detail or DS.EXPENSE_LABEL[k] or "其他花费"
  local zone = ZoneText(GetRealZoneText)
  local z = zone ~= "" and zone or nil
  local isInt = internal == true
  local prev = data.expenses[#data.expenses]
  local function sameSubKind(d1, d2)
    if k ~= "auction" then return true end
    local s1 = tostring(d1 or ""):find("上架", 1, true) ~= nil
    local s2 = tostring(d2 or ""):find("上架", 1, true) ~= nil
    return s1 == s2
  end
  if not isInt and prev and not prev.internal and prev.kind == k and prev.zone == z and sameSubKind(prev.detail, d) and math.abs(at - (prev.at or 0)) <= EXPENSE_MERGE_WINDOW then
    MergeExpenseInto(prev, amt, d, at)
    return
  end
  data.expenses[#data.expenses + 1] = {
    at = at,
    amount = amt,
    kind = k,
    detail = d,
    zone = z,
    internal = isInt or nil,
  }
  while #data.expenses > MAX_EXPENSES do
    table.remove(data.expenses, 1)
  end
  if k == "mail" then
    InvalidateInternalTransfers()
  end
  if k == "repair" then
    NoteCityService(at)
  end
end

-- 合并已有存档中 5 分钟内连续的同类花费（清理历史刷屏条目）
function DS.MergeRecentExpenses()
  local data = DS.data
  if not data or type(data.expenses) ~= "table" or #data.expenses < 2 then
    return 0
  end
  local out = { data.expenses[1] }
  local merged = 0
  for i = 2, #data.expenses do
    local cur = data.expenses[i]
    local prev = out[#out]
    if prev and not prev.internal and not cur.internal and prev.kind == cur.kind and prev.zone == cur.zone
      and (cur.kind ~= "auction" or ((tostring(prev.detail or ""):find("上架", 1, true) ~= nil) == (tostring(cur.detail or ""):find("上架", 1, true) ~= nil)))
      and math.abs((cur.at or 0) - (prev.at or 0)) <= EXPENSE_MERGE_WINDOW then
      if type(cur.sub) == "table" then
        for _, it in ipairs(cur.sub) do
          MergeExpenseInto(prev, it.amount or 0, it.text or cur.detail, cur.at)
          -- 保留原有笔数累计
          if (it.count or 1) > 1 then
            prev.count = (prev.count or 1) + (it.count - 1)
          end
        end
      else
        MergeExpenseInto(prev, cur.amount or 0, cur.detail or (DS.EXPENSE_LABEL[cur.kind] or "其他花费"), cur.at)
      end
      merged = merged + 1
    else
      out[#out + 1] = cur
    end
  end
  if merged > 0 then
    data.expenses = out
  end
  return merged
end

-- 取某天的背包真实金币台账；create 为真时不存在则按当前背包金币建一条
function DS.LedgerDay(dayKey, create)
  local data = DS.data
  if not data then
    return nil
  end
  dayKey = dayKey or DS.PeriodKey(time(), "day")
  data.ledger = data.ledger or {}
  local l = data.ledger[dayKey]
  if not l and create then
    local cur = SyncLastMoney(false)
    l = {
      startMoney = cur,
      lastMoney = cur,
      net = 0,
      income = 0,
      expense = 0,
      loot = 0,
      quest = 0,
      vendor = 0,
      repair = 0,
      mail = 0,
      trade = 0,
    }
    data.ledger[dayKey] = l
  end
  return l
end

-- 登录或新建当天台账时，把当前背包金币记为基准
function DS.SyncLedgerStart(now)
  local l = DS.LedgerDay(DS.PeriodKey(now or time(), "day"), true)
  local cur = SyncLastMoney(false)
  if l and cur ~= nil and not (cur == 0 and (tonumber(l.lastMoney) or 0) > 0) then
    if l.startMoney == nil or (l.startMoney == 0 and cur > 0) then
      l.startMoney = cur
    end
    l.lastMoney = cur
  end
  return l
end

-- 清理太久的按天台账及按天已卖出记录
function DS.PurgeLedger(now)
  local data = DS.data
  if not data then
    return
  end
  local cutoff = DS.PeriodKey((now or time()) - LEDGER_KEEP_DAYS * 86400, "day")
  if type(data.ledger) == "table" then
    for dayKey in pairs(data.ledger) do
      if type(dayKey) == "string" and dayKey < cutoff then
        data.ledger[dayKey] = nil
      end
    end
  end
  if type(data.soldByDay) == "table" then
    for dayKey in pairs(data.soldByDay) do
      if type(dayKey) == "string" and dayKey < cutoff then
        data.soldByDay[dayKey] = nil
      end
    end
  end
end

-- 校准单日台账，确保 income >= 0、expense >= 0 且 income - expense == net（兼容从 v0.7.2/v0.7.3 升级的当天数据）
NormalizeLedgerDay = function(l)
  if type(l) ~= "table" then
    return
  end
  local net = l.net or 0
  if l.income == nil and l.expense == nil then
    l.income = math.max(0, net)
    l.expense = math.max(0, -net)
    return
  end
  l.income = l.income or 0
  l.expense = l.expense or 0
  local diff = (l.income - l.expense) - net
  if diff > 0 then
    -- 升级前有未记入 expense 的负 net，补到 expense 上使三者恒等
    l.expense = l.expense + diff
  elseif diff < 0 then
    l.income = l.income + (-diff)
  end
end

-- 某时段（today / week / month / all）的背包真实金币汇总：收支分离（income >= 0，expense >= 0，net = income - expense）
-- 对于升级前还没有 ledger 台账的历史日期，用当天副本历史记录的现金收入自动补齐，保证切换本周/本月/合计有真实差异
-- allChars 为真时汇总账号下全部角色
-- 扫描全账号历史收支明细，幂等补标大小号之间的内部邮件互转（支持双向配对及早期被 500 条上限挤出的历史邮件对冲）
function DS.MarkHistoricalInternalTransfers()
  if not DS.db or type(DS.db.chars) ~= "table" then
    return 0
  end
  local ownByShort = {}
  local charCount = 0
  for k, cd in pairs(DS.db.chars) do
    if type(k) == "string" and type(cd) == "table" then
      local short = DS.CleanCharShortName(k)
      if short then
        ownByShort[short] = ownByShort[short] or {}
        ownByShort[short][#ownByShort[short] + 1] = k
        local _, realm = DS.SplitCharKey(k)
        if realm ~= "" then
          local full = short .. "-" .. realm
          ownByShort[full] = ownByShort[full] or {}
          ownByShort[full][#ownByShort[full] + 1] = k
        end
        charCount = charCount + 1
      end
    end
  end
  local function PickOtherCharKey(nameShort, selfKey)
    local cands = nameShort and ownByShort[nameShort]
    if not cands then return nil end
    for _, ck in ipairs(cands) do
      if ck ~= selfKey then return ck end
    end
    return nil
  end
  if charCount < 2 then
    return 0
  end
  local newlyMarked = 0
  for _, cd in pairs(DS.db.chars) do
    if type(cd) == "table" then
      for _, ex in ipairs(cd.expenses or {}) do
        ex._paired = nil
      end
      for _, inc in ipairs(cd.incomes or {}) do
        inc._paired = nil
      end
    end
  end
  -- 1. 从收件方邮件标题反查发件角色（如“收到邮件：星成浩宇...”）并配对发件方支出
  for charKey, cd in pairs(DS.db.chars) do
    if type(cd) == "table" then
      for _, inc in ipairs(cd.incomes or {}) do
        local iAmt = tonumber(inc.amount) or 0
        if inc.kind == "mail" and iAmt > 0 then
          local d = tostring(inc.detail or "")
          local afterColon = d:match("^收到邮件：(.+)$") or d:match("^收到邮件:%s*(.+)$")
          local rawSender = afterColon and BeforeParen(afterColon) or nil
          local senderShort = rawSender and DS.CleanCharShortName(rawSender) or nil
          local senderKey = PickOtherCharKey(senderShort, charKey)
          if senderKey and senderKey ~= charKey then
            if not inc.internal then
              newlyMarked = newlyMarked + 1
            end
            inc.internal = true
            inc.internalFrom = senderKey
            local senderCD = DS.db.chars[senderKey]
            local bestEx, bestDt = nil, nil
            for _, ex in ipairs((senderCD and senderCD.expenses) or {}) do
              if ex.kind == "mail" and not ex._paired then
                local dt = (tonumber(inc.at) or 0) - (tonumber(ex.at) or 0)
                local da = (tonumber(ex.amount) or 0) - iAmt
                if dt >= -120 and dt <= 86400 * 30 and da >= -100 and da <= 5000 then
                  local adt = math.abs(dt)
                  if not bestDt or adt < bestDt then
                    bestEx, bestDt = ex, adt
                  end
                end
              end
            end
            if bestEx then
              if not bestEx.internal then
                newlyMarked = newlyMarked + 1
              end
              bestEx._paired = true
              inc._paired = true
              bestEx.internal = true
              local pairAmt = math.min(tonumber(bestEx.amount) or 0, iAmt)
              bestEx.internalTransferAmt = pairAmt
              bestEx.internalPairAt = inc.at
              bestEx.internalUnpairedAmt = nil
              inc.internalPairAt = bestEx.at
              inc.internalPairAmt = pairAmt
            end
          end
        end
      end
    end
  end
  -- 2. 反向兜底：发件方已明确记录“邮寄给本号角色 XXX”，收件方无主题邮件补配对
  for charKey, cd in pairs(DS.db.chars) do
    if type(cd) == "table" then
      for _, ex in ipairs(cd.expenses or {}) do
        local eAmt = tonumber(ex.amount) or 0
        if ex.internal and not ex._paired and ex.kind == "mail" and eAmt > 0 then
          local d = tostring(ex.detail or "")
          local afterPrefix = d:match("^邮寄给本号角色%s+(.+)$")
          local rawTarget = afterPrefix and BeforeParen(afterPrefix) or nil
          local targetShort = rawTarget and DS.CleanCharShortName(rawTarget) or nil
          local targetKey = PickOtherCharKey(targetShort, charKey)
          if targetKey and targetKey ~= charKey then
            local targetCD = DS.db.chars[targetKey]
            local bestInc, bestDt = nil, nil
            for _, inc in ipairs((targetCD and targetCD.incomes) or {}) do
              local iAmt = tonumber(inc.amount) or 0
              if inc.kind == "mail" and not inc._paired and iAmt > 0 then
                local dt = (tonumber(inc.at) or 0) - (tonumber(ex.at) or 0)
                local da = eAmt - iAmt
                if dt >= -120 and dt <= 86400 * 30 and da >= -100 and da <= 5000 then
                  local adt = math.abs(dt)
                  if not bestDt or adt < bestDt then
                    bestInc, bestDt = inc, adt
                  end
                end
              end
            end
            if bestInc then
              if not bestInc.internal then
                newlyMarked = newlyMarked + 1
              end
              ex._paired = true
              bestInc._paired = true
              bestInc.internal = true
              bestInc.internalFrom = charKey
              local pairAmt = math.min(eAmt, tonumber(bestInc.amount) or 0)
              ex.internalTransferAmt = pairAmt
              ex.internalPairAt = bestInc.at
              ex.internalUnpairedAmt = nil
              bestInc.internalPairAt = ex.at
              bestInc.internalPairAmt = pairAmt
            end
          end
        end
      end
    end
  end
  -- 3. 早期收件角色 incomes 已被旧 500 条上限顶出的大额整金内转补标（需另一角色同日台账 mail 渠道实证到账）
  for charKey, cd in pairs(DS.db.chars) do
    if type(cd) == "table" then
      for _, ex in ipairs(cd.expenses or {}) do
        local eAmt = tonumber(ex.amount) or 0
        if not ex._paired and ex.kind == "mail" and eAmt >= 500000 and ex.at then
          local d = tostring(ex.detail or "")
          if d == "寄送邮件/金币" or d:find("邮寄给本号角色", 1, true) then
            local xfer = math.floor(eAmt / 10000) * 10000
            if xfer >= 500000 and (eAmt - xfer) <= 5000 then
              local dayKey = DS.PeriodKey(ex.at, "day")
              for otherKey, otherCD in pairs(DS.db.chars) do
                if otherKey ~= charKey and type(otherCD) == "table" then
                  local firstIncAt = (type(otherCD.incomes) == "table" and otherCD.incomes[1] and tonumber(otherCD.incomes[1].at)) or math.huge
                  if tonumber(ex.at) < firstIncAt then
                    local otherL = type(otherCD.ledger) == "table" and otherCD.ledger[dayKey]
                    if type(otherL) == "table" and (tonumber(otherL.income) or 0) >= xfer then
                      local otherMailAhOut = 0
                      for _, oex in ipairs(otherCD.expenses or {}) do
                        if oex.at and DS.PeriodKey(oex.at, "day") == dayKey and (oex.kind == "mail" or oex.kind == "auction") then
                          otherMailAhOut = otherMailAhOut + (tonumber(oex.amount) or 0)
                        end
                      end
                      local otherMailAhIn = (tonumber(otherL.mail) or 0) + otherMailAhOut
                      if otherMailAhIn >= xfer * 0.9 then
                        if not ex.internal or ex.internalUnpairedAmt ~= xfer then
                          newlyMarked = newlyMarked + 1
                        end
                        ex.internal = true
                        ex.internalUnpairedAmt = xfer
                        ex.internalRecvChar = otherKey
                        break
                      end
                    end
                  end
                end
              end
            end
          end
        end
      end
    end
  end
  for _, cd in pairs(DS.db.chars) do
    if type(cd) == "table" then
      for _, ex in ipairs(cd.expenses or {}) do
        ex._paired = nil
      end
      for _, inc in ipairs(cd.incomes or {}) do
        inc._paired = nil
      end
    end
  end
  return newlyMarked
end

-- 计算指定周期内（today / week / month / all）全账号大小号内部邮件互转的已对冲本金（带缓存，避免每秒重复扫描全账号明细）
function DS.CalcInternalOffsets(which, now)
  if not DS.db or type(DS.db.chars) ~= "table" then
    return 0
  end
  which = which or "today"
  now = now or time()
  if internalTransferDirty then
    DS.MarkHistoricalInternalTransfers()
    internalTransferDirty = false
    internalOffsetCache = {}
  end
  local ck = "off:" .. which .. ":" .. DS.PeriodKey(now, which == "month" and "month" or (which == "week" and "week" or "day"))
  local cached = internalOffsetCache[ck]
  if cached and (now - cached.at) < 30 then
    return cached.val
  end
  local total = 0
  for _, cd in pairs(DS.db.chars) do
    if type(cd) == "table" then
      for _, inc in ipairs(cd.incomes or {}) do
        if inc.internal and (tonumber(inc.amount) or 0) > 0 and inc.at and inc.internalPairAt then
          if MatchDayKey(which, DS.PeriodKey(inc.at, "day"), now)
            and MatchDayKey(which, DS.PeriodKey(inc.internalPairAt, "day"), now) then
            total = total + (tonumber(inc.internalPairAmt) or tonumber(inc.amount) or 0)
          end
        end
      end
      for _, ex in ipairs(cd.expenses or {}) do
        if ex.internal and (tonumber(ex.internalUnpairedAmt) or 0) > 0 and ex.at then
          if MatchDayKey(which, DS.PeriodKey(ex.at, "day"), now) then
            total = total + tonumber(ex.internalUnpairedAmt)
          end
        end
      end
    end
  end
  internalOffsetCache[ck] = { val = total, at = now }
  return total
end

-- 按时段键（day / week / month）汇总全账号内部邮件互转对冲本金映射表 { [periodKey] = copper }（带缓存）
function DS.CalcInternalOffsetsByPeriod(periodKind)
  if not DS.db or type(DS.db.chars) ~= "table" then
    return {}
  end
  local now = time()
  if internalTransferDirty then
    DS.MarkHistoricalInternalTransfers()
    internalTransferDirty = false
    internalOffsetCache = {}
  end
  periodKind = periodKind or "day"
  local ck = "map:" .. periodKind
  local cached = internalOffsetCache[ck]
  if cached and (now - cached.at) < 30 then
    return cached.val
  end
  local map = {}
  for _, cd in pairs(DS.db.chars) do
    if type(cd) == "table" then
      for _, inc in ipairs(cd.incomes or {}) do
        if inc.internal and (tonumber(inc.amount) or 0) > 0 and inc.at and inc.internalPairAt then
          local pkIn = DS.PeriodKey(inc.at, periodKind)
          local pkOut = DS.PeriodKey(inc.internalPairAt, periodKind)
          if pkIn == pkOut then
            local amt = tonumber(inc.internalPairAmt) or tonumber(inc.amount) or 0
            map[pkIn] = (map[pkIn] or 0) + amt
          end
        end
      end
      for _, ex in ipairs(cd.expenses or {}) do
        if ex.internal and (tonumber(ex.internalUnpairedAmt) or 0) > 0 and ex.at then
          local pk = DS.PeriodKey(ex.at, periodKind)
          map[pk] = (map[pk] or 0) + tonumber(ex.internalUnpairedAmt)
        end
      end
    end
  end
  internalOffsetCache[ck] = { val = map, at = now }
  return map
end

function DS.BagLedger(which, now, allChars)
  which = which or "today"
  now = now or time()
  local out = { net = 0, income = 0, expense = 0, loot = 0, quest = 0, vendor = 0, repair = 0, mail = 0, trade = 0, hasData = false }
  local function matchDay(dayKey)
    return MatchDayKey(which, dayKey, now)
  end
  local function addChar(charData)
    if type(charData) ~= "table" then
      return
    end
    local seenDays = {}
    local ledger = charData.ledger
    if type(ledger) == "table" then
      for dayKey, l in pairs(ledger) do
        if type(l) == "table" and matchDay(dayKey) then
          NormalizeLedgerDay(l)
          seenDays[dayKey] = true
          out.hasData = true
          out.net = out.net + (l.net or 0)
          out.income = out.income + (l.income or 0)
          out.expense = out.expense + (l.expense or 0)
          out.loot = out.loot + (l.loot or 0)
          out.quest = out.quest + (l.quest or 0)
          out.vendor = out.vendor + (l.vendor or 0)
          out.repair = out.repair + (l.repair or 0)
          out.mail = out.mail + (l.mail or 0)
          out.trade = out.trade + (l.trade or 0)
        end
      end
    end
    -- 补齐升级前没有 ledger 台账的历史日期（仅对没有 ledger 的日期从 runs 补齐现金收入，绝不重复算）
    for _, rec in ipairs(charData.runs or {}) do
      local dayKey = DS.PeriodKey(rec.at, "day")
      if not seenDays[dayKey] and matchDay(dayKey) then
        local cash = (rec.coin or 0) + (rec.quest or 0)
        if cash ~= 0 then
          out.hasData = true
          out.net = out.net + cash
          if cash > 0 then
            out.income = out.income + cash
          else
            out.expense = out.expense + (-cash)
          end
          out.loot = out.loot + (rec.coin or 0)
          out.quest = out.quest + (rec.quest or 0)
        end
      end
    end
  end
  if allChars and DS.db and type(DS.db.chars) == "table" then
    for _, charData in pairs(DS.db.chars) do
      addChar(charData)
    end
    local off = DS.CalcInternalOffsets(which, now)
    if off > 0 then
      local deduct = math.min(out.income, out.expense, off)
      if deduct > 0 then
        out.income = out.income - deduct
        out.expense = out.expense - deduct
        out.internalOffset = deduct
      end
    end
  else
    addChar(DS.data)
  end
  return out
end

-- 删除单条副本历史记录
function DS.DeleteRun(rec)
  local runs = DS.data and DS.data.runs
  if not rec or type(runs) ~= "table" then
    return false
  end
  for i = #runs, 1, -1 do
    if runs[i] == rec then
      if DS.RecordTombstone then DS.RecordTombstone("run", rec, DS.key) end
      table.remove(runs, i)
      if DS.last == rec then
        DS.last = runs[#runs]
      end
      DS.Refresh()
      return true
    end
  end
  return false
end

-- 删除单条花费明细（同时同步修正当天的台账 expense 和 net，保持账目一致）
function DS.DeleteExpense(ex)
  local list = DS.data and DS.data.expenses
  if not ex or type(list) ~= "table" then
    return false
  end
  for i = #list, 1, -1 do
    if list[i] == ex then
      if DS.RecordTombstone then DS.RecordTombstone("expense", ex, DS.key) end
      table.remove(list, i)
      local amt = tonumber(ex.amount) or 0
      if amt > 0 and ex.at then
        local l = DS.LedgerDay(DS.PeriodKey(ex.at, "day"), false)
        if l then
          NormalizeLedgerDay(l)
          l.expense = math.max(0, (l.expense or 0) - amt)
          local cat = ex.kind
          if cat == "auction" then cat = "mail" end
          if cat == "repair" or cat == "mail" or cat == "trade" then
            if (l[cat] or 0) < 0 then
              l[cat] = math.min(0, (l[cat] or 0) + amt)
            end
          end
          l.net = (l.income or 0) - l.expense
        end
      end
      DS.Refresh()
      return true
    end
  end
  return false
end

-- 删除单条高价值掉落记录
function DS.DeleteValuable(v)
  local list = DS.data and DS.data.valuables
  if not v or type(list) ~= "table" then
    return false
  end
  local target = v.raw or v
  for i = #list, 1, -1 do
    if list[i] == target then
      if DS.RecordTombstone then DS.RecordTombstone("valuable", target, DS.key) end
      table.remove(list, i)
      DS.Refresh()
      return true
    end
  end
  return false
end

-- 获取花费明细列表（旧的在前）：支持当前角色 / 全部角色，以及按类别过滤（kindFilter 为 nil 或 "all" 表示全部）
function DS.AllExpenses(allChars, kindFilter)
  local out = {}
  local wantAll = not kindFilter or kindFilter == "all"
  local function collect(list, charName)
    for _, ex in ipairs(list or {}) do
      if wantAll or ex.kind == kindFilter then
        if charName then
          out[#out + 1] = {
            at = ex.at, amount = ex.amount, kind = ex.kind, detail = ex.detail,
            count = ex.count, sub = ex.sub, zone = ex.zone, char = charName,
            internal = ex.internal, internalPairAt = ex.internalPairAt,
            internalTransferAmt = ex.internalTransferAmt, internalUnpairedAmt = ex.internalUnpairedAmt,
          }
        else
          out[#out + 1] = ex
        end
      end
    end
  end
  if allChars and DS.db and type(DS.db.chars) == "table" then
    for key, charData in pairs(DS.db.chars) do
      if type(charData) == "table" then
        local shortChar = DS.DisplayCharName(key)
        collect(charData.expenses, shortChar)
      end
    end
    table.sort(out, function(a, b)
      return (a.at or 0) < (b.at or 0)
    end)
  else
    collect(DS.data and DS.data.expenses, nil)
  end
  return out
end

-- 剥离魔兽颜色码与物品链接，保证复制到微信/QQ/论坛时是干净纯文本
local function PlainText(s)
  s = tostring(s or "")
  s = s:gsub("|H[^|]*|h(.-)|h", "%1")
  s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  return s
end

-- 按天对齐还原指定周期（today / week / month / all）的完整分类收支构成，确保：
-- 1) 不会错误使用正负抵消后的 bag.loot / bag.mail / bag.trade 导致吞没拍卖、交易与拾取；
-- 2) 即使早期 incomes 明细曾被旧 500 条上限挤出，也能结合单日台账精确回填各渠道正向收入；
-- 3) 全账号模式下自动扣除大小号内部邮件互转本金，且严格满足：各收入分类之和 == income、各花费分类之和 == expense、income - expense == net。
function DS.PeriodBreakdown(scope, now, allChars)
  now = now or time()
  scope = (scope == "week" or scope == "month" or scope == "all") and scope or "today"
  local bag = DS.BagLedger(scope, now, allChars)
  local incByKind = { vendor = 0, quest = 0, loot = 0, mail = 0, auction = 0, trade = 0 }
  local expByKind = { repair = 0, merchant = 0, auction = 0, mail = 0, trade = 0, trainer = 0, taxi = 0, other = 0 }

  -- 预收集早期被 500 条上限挤出的内部收件角色单日收款额度（用于精确归入 mail 渠道对冲）
  local unpairedRecv = {}
  if allChars and DS.db and type(DS.db.chars) == "table" then
    for _, cd in pairs(DS.db.chars) do
      if type(cd) == "table" then
        for _, ex in ipairs(cd.expenses or {}) do
          local uAmt = tonumber(ex.internalUnpairedAmt) or 0
          if ex.internal and uAmt > 0 and ex.at and ex.internalRecvChar then
            local dk = DS.PeriodKey(ex.at, "day")
            if MatchDayKey(scope, dk, now) then
              unpairedRecv[ex.internalRecvChar] = unpairedRecv[ex.internalRecvChar] or {}
              unpairedRecv[ex.internalRecvChar][dk] = (unpairedRecv[ex.internalRecvChar][dk] or 0) + uAmt
            end
          end
        end
      end
    end
  end

  local function processChar(charKey, cd)
    if type(cd) ~= "table" then return end
    local days = {}
    local incDay, expDay, runDay = {}, {}, {}
    for _, inc in ipairs(cd.incomes or {}) do
      if inc.at then
        local dk = DS.PeriodKey(inc.at, "day")
        if MatchDayKey(scope, dk, now) then
          days[dk] = true
          local b = incDay[dk]
          if not b then
            b = { vendor = 0, quest = 0, loot = 0, mail = 0, auction = 0, trade = 0 }
            incDay[dk] = b
          end
          local k = (b[inc.kind] ~= nil) and inc.kind or "loot"
          b[k] = b[k] + (tonumber(inc.amount) or 0)
        end
      end
    end
    for _, ex in ipairs(cd.expenses or {}) do
      if ex.at then
        local dk = DS.PeriodKey(ex.at, "day")
        if MatchDayKey(scope, dk, now) then
          days[dk] = true
          local b = expDay[dk]
          if not b then
            b = { repair = 0, merchant = 0, auction = 0, mail = 0, trade = 0, trainer = 0, taxi = 0, other = 0 }
            expDay[dk] = b
          end
          local k = (b[ex.kind] ~= nil) and ex.kind or "other"
          b[k] = b[k] + (tonumber(ex.amount) or 0)
        end
      end
    end
    if type(cd.ledger) == "table" then
      for dk, l in pairs(cd.ledger) do
        if type(l) == "table" and MatchDayKey(scope, dk, now) then
          days[dk] = true
        end
      end
    end
    for _, rec in ipairs(cd.runs or {}) do
      if rec.at then
        local dk = DS.PeriodKey(rec.at, "day")
        if MatchDayKey(scope, dk, now) then
          days[dk] = true
          local rb = runDay[dk]
          if not rb then
            rb = { posCoin = 0, posQuest = 0, negCash = 0 }
            runDay[dk] = rb
          end
          local c = tonumber(rec.coin) or 0
          local q = tonumber(rec.quest) or 0
          local cash = c + q
          if cash > 0 then
            if c >= 0 and q >= 0 then
              rb.posCoin = rb.posCoin + c
              rb.posQuest = rb.posQuest + q
            elseif q > 0 then
              rb.posQuest = rb.posQuest + cash
            else
              rb.posCoin = rb.posCoin + cash
            end
          elseif cash < 0 then
            rb.negCash = rb.negCash + (-cash)
          end
        end
      end
    end

    for dk in pairs(days) do
      local dIn = incDay[dk] or { vendor = 0, quest = 0, loot = 0, mail = 0, auction = 0, trade = 0 }
      local dOut = expDay[dk] or { repair = 0, merchant = 0, auction = 0, mail = 0, trade = 0, trainer = 0, taxi = 0, other = 0 }
      local l = type(cd.ledger) == "table" and cd.ledger[dk] or nil
      if type(l) == "table" then
        NormalizeLedgerDay(l)
        local targetIn = tonumber(l.income) or 0
        local targetOut = tonumber(l.expense) or 0
        -- 1. 花费分项与单日台账对齐
        local sumOut = dOut.repair + dOut.merchant + dOut.auction + dOut.mail + dOut.trade + dOut.trainer + dOut.taxi + dOut.other
        if targetOut > sumOut then
          local miss = targetOut - sumOut
          local addRep = math.min(miss, math.max(0, -(tonumber(l.repair) or 0) - dOut.repair - dOut.merchant))
          dOut.repair = dOut.repair + addRep; miss = miss - addRep
          local addTr = math.min(miss, math.max(0, -(tonumber(l.trade) or 0) - dOut.trade))
          dOut.trade = dOut.trade + addTr; miss = miss - addTr
          local addAh = math.min(miss, math.max(0, -(tonumber(l.mail) or 0) - dOut.auction - dOut.mail))
          dOut.auction = dOut.auction + addAh; miss = miss - addAh
          if miss > 0 then dOut.other = dOut.other + miss end
        elseif sumOut > targetOut then
          local over = sumOut - targetOut
          for _, ok in ipairs({ "other", "auction", "mail", "trade", "merchant", "trainer", "taxi", "repair" }) do
            if over <= 0 then break end
            local cut = math.min(dOut[ok], over)
            dOut[ok] = dOut[ok] - cut
            over = over - cut
          end
        end
        -- 2. 收入分项与单日台账对齐（精确补回早期被 500 条上限挤出的卖店/任务/交易/拍卖/拾取收入）
        local sumIn = dIn.vendor + dIn.quest + dIn.loot + dIn.mail + dIn.auction + dIn.trade
        if targetIn > sumIn then
          local miss = targetIn - sumIn
          local addV = math.min(miss, math.max(0, (tonumber(l.vendor) or 0) - dIn.vendor))
          dIn.vendor = dIn.vendor + addV; miss = miss - addV
          local addQ = math.min(miss, math.max(0, (tonumber(l.quest) or 0) - dIn.quest))
          dIn.quest = dIn.quest + addQ; miss = miss - addQ
          local addT = math.min(miss, math.max(0, (tonumber(l.trade) or 0) + dOut.trade - dIn.trade))
          dIn.trade = dIn.trade + addT; miss = miss - addT
          local addMA = math.min(miss, math.max(0, (tonumber(l.mail) or 0) + dOut.auction + dOut.mail - dIn.mail - dIn.auction))
          if addMA > 0 then
            local uNeed = (charKey and unpairedRecv[charKey] and unpairedRecv[charKey][dk]) or 0
            local toMail = math.min(addMA, uNeed)
            dIn.mail = dIn.mail + toMail
            dIn.auction = dIn.auction + (addMA - toMail)
            miss = miss - addMA
          end
          if miss > 0 then
            dIn.loot = dIn.loot + miss
          end
        elseif sumIn > targetIn then
          local over = sumIn - targetIn
          for _, ik in ipairs({ "loot", "auction", "mail", "vendor", "trade", "quest" }) do
            if over <= 0 then break end
            local cut = math.min(dIn[ik], over)
            dIn[ik] = dIn[ik] - cut
            over = over - cut
          end
        end
      elseif runDay[dk] then
        local rb = runDay[dk]
        dIn = { vendor = 0, quest = rb.posQuest or 0, loot = rb.posCoin or 0, mail = 0, auction = 0, trade = 0 }
        dOut = { repair = 0, merchant = 0, auction = 0, mail = 0, trade = 0, trainer = 0, taxi = 0, other = rb.negCash or 0 }
      end
      for k, v in pairs(dIn) do
        incByKind[k] = (incByKind[k] or 0) + v
      end
      for k, v in pairs(dOut) do
        expByKind[k] = (expByKind[k] or 0) + v
      end
    end
  end

  if allChars and DS.db and type(DS.db.chars) == "table" then
    for ck, cd in pairs(DS.db.chars) do
      processChar(ck, cd)
    end
    local off = tonumber(bag.internalOffset) or 0
    if off > 0 then
      local remOut = off
      for _, ok in ipairs({ "mail", "other", "auction" }) do
        if remOut <= 0 then break end
        local cut = math.min(expByKind[ok] or 0, remOut)
        expByKind[ok] = (expByKind[ok] or 0) - cut
        remOut = remOut - cut
      end
      local remIn = off
      for _, ik in ipairs({ "mail", "auction", "loot" }) do
        if remIn <= 0 then break end
        local cut = math.min(incByKind[ik] or 0, remIn)
        incByKind[ik] = (incByKind[ik] or 0) - cut
        remIn = remIn - cut
      end
    end
  else
    processChar(DS.key, DS.data)
  end

  local dailyIn = incByKind.vendor + incByKind.quest + incByKind.loot + incByKind.mail
  local dailyOut = expByKind.repair + expByKind.merchant + expByKind.trainer + expByKind.taxi + expByKind.mail + expByKind.other
  local ahIn = incByKind.auction
  local ahOut = expByKind.auction
  local tradeIn = incByKind.trade
  local tradeOut = expByKind.trade
  return {
    income = bag.income or 0,
    expense = bag.expense or 0,
    net = bag.net or 0,
    internalOffset = bag.internalOffset or 0,
    incByKind = incByKind,
    expByKind = expByKind,
    dailyIn = dailyIn,
    dailyOut = dailyOut,
    dailyNet = dailyIn - dailyOut,
    ahIn = ahIn,
    ahOut = ahOut,
    ahNet = ahIn - ahOut,
    tradeIn = tradeIn,
    tradeOut = tradeOut,
    tradeNet = tradeIn - tradeOut,
  }
end

-- 抽取战报结构化数据（海报可视化卡片与纯文本战报共用同一份 100% 守恒数据源）
function DS.ReportData(allChars, now, scope)
  now = now or time()
  scope = (scope == "week" or scope == "month") and scope or "today"
  local periodKind = scope == "today" and "day" or scope
  local periodKey = DS.PeriodKey(now, periodKind)
  local scopeLabel = scope == "week" and "本周" or (scope == "month" and "本月" or "今日")
  local bd = DS.PeriodBreakdown(scope, now, allChars)
  local who
  if allChars then
    if (bd.internalOffset or 0) > 0 then
      who = string.format("全账号（已剔除号内互转 %s）", DS.Money(bd.internalOffset))
    else
      who = "全账号"
    end
  else
    local short = DS.CleanCharShortName(DS.key)
    who = short and ("角色：" .. short) or "当前角色"
  end
  local periods = DS.Periods(periodKind, now, allChars)
  local curRun
  for _, p in ipairs(periods) do
    if p.key == periodKey then
      curRun = p
      break
    end
  end
  local ah = DS.AuctionTradeStats(scope, now, allChars)
  local fCnt, fSecs, fCoin, fLoot = 0, 0, 0, 0
  local function scanFarms(cd)
    for _, f in ipairs((cd and cd.farms) or {}) do
      if DS.PeriodKey(f.at, periodKind) == periodKey then
        fCnt = fCnt + 1
        fSecs = fSecs + (f.secs or 0)
        fCoin = fCoin + (f.coin or 0)
        fLoot = fLoot + (f.loot or 0)
      end
    end
  end
  if allChars and DS.db and type(DS.db.chars) == "table" then
    for _, cd in pairs(DS.db.chars) do if type(cd) == "table" then scanFarms(cd) end end
  else
    scanFarms(DS.data)
  end
  return {
    scope = scope,
    scopeLabel = scopeLabel,
    periodKind = periodKind,
    periodKey = periodKey,
    who = who,
    allChars = allChars and true or false,
    bd = bd,
    run = curRun,
    ah = ah,
    farm = { count = fCnt, secs = fSecs, coin = fCoin, loot = fLoot },
    totalAssets = DS.TotalAssetsValue and (DS.TotalAssetsValue(allChars) or 0) or 0,
  }
end

-- 生成一段可复制的战报纯文本（支持 today / week / month，发群/记账用）
-- 将「实际净盈余（日常打金净收）」与「拍卖行/玩家交易本金周转流水」清晰分层展示，各分项之和严格守恒
function DS.TodayReport(allChars, now, scope)
  local rd = DS.ReportData(allChars, now, scope)
  local bd, curRun, ah, fm = rd.bd, rd.run, rd.ah, rd.farm
  local scopeLabel, periodKey, who = rd.scopeLabel, rd.periodKey, rd.who
  local lines = {
    string.format("【CH 收支账本 · %s %s】%s", scopeLabel, periodKey, who),
  }
  if curRun and curRun.count > 0 then
    lines[#lines + 1] = string.format("副本：%d 次，总用时 %s，效率 %s/小时",
      curRun.count, DS.Clock(curRun.secs), curRun.rateSecs > 0 and DS.Gold(curRun.perHour) or "-")
  else
    lines[#lines + 1] = string.format("副本：%s暂无记录", scopeLabel)
  end

  local hasAhTurn = (bd.ahIn > 0 or bd.ahOut > 0)
  local hasTradeTurn = (bd.tradeIn > 0 or bd.tradeOut > 0)
  if hasAhTurn or hasTradeTurn then
    local subParts = { "日常净收 " .. DS.Money(bd.dailyNet, true) }
    if hasAhTurn then
      subParts[#subParts + 1] = "拍卖净额 " .. DS.Money(bd.ahNet, true)
    end
    if hasTradeTurn then
      subParts[#subParts + 1] = "交易净额 " .. DS.Money(bd.tradeNet, true)
    end
    lines[#lines + 1] = string.format("%s净盈余：%s（%s）",
      scopeLabel, DS.Money(bd.net, true), table.concat(subParts, "  |  "))
  else
    lines[#lines + 1] = string.format("%s净盈余：%s（日常收入 %s  |  日常花费 %s）",
      scopeLabel, DS.Money(bd.net, true), DS.Money(bd.dailyIn, true), DS.Money(bd.dailyOut))
  end

  local dailyInParts = {}
  local ik = bd.incByKind
  if (ik.vendor or 0) > 0 then dailyInParts[#dailyInParts + 1] = "卖店 " .. DS.Money(ik.vendor) end
  if (ik.quest or 0) > 0 then dailyInParts[#dailyInParts + 1] = "任务 " .. DS.Money(ik.quest) end
  if (ik.loot or 0) > 0 then dailyInParts[#dailyInParts + 1] = "拾取 " .. DS.Money(ik.loot) end
  if (ik.mail or 0) > 0 then dailyInParts[#dailyInParts + 1] = "邮件 " .. DS.Money(ik.mail) end
  if #dailyInParts > 0 then
    lines[#lines + 1] = string.format("日常收入 (+%s)：%s", DS.Money(bd.dailyIn), table.concat(dailyInParts, "，"))
  end

  local dailyOutParts = {}
  local ek = bd.expByKind
  for _, k in ipairs({ "repair", "merchant", "trainer", "taxi", "mail", "other" }) do
    if (ek[k] or 0) > 0 then
      dailyOutParts[#dailyOutParts + 1] = (DS.EXPENSE_LABEL[k] or k) .. " " .. DS.Money(ek[k])
    end
  end
  if #dailyOutParts > 0 then
    lines[#lines + 1] = string.format("日常花费 (-%s)：%s", DS.Money(bd.dailyOut), table.concat(dailyOutParts, "，"))
  end

  if hasAhTurn or (ah and ah.pendingCount > 0) then
    local ahLine = string.format("拍卖周转 (净 %s)：回款 +%s  |  买料/押金 -%s",
      DS.Money(bd.ahNet, true), DS.Money(bd.ahIn), DS.Money(bd.ahOut))
    if ah and ((ah.craftSoldCount or 0) > 0 or (ah.pendingCount or 0) > 0) then
      ahLine = ahLine .. string.format("  |  已售制造净赚 %s（待售 %d 件，成本 %s）",
        DS.Money(ah.craftProfit, true), ah.pendingCount, DS.Money(ah.pendingCost))
    end
    lines[#lines + 1] = ahLine
  end

  if hasTradeTurn then
    lines[#lines + 1] = string.format("玩家交易 (净 %s)：收金 +%s  |  支出 -%s",
      DS.Money(bd.tradeNet, true), DS.Money(bd.tradeIn), DS.Money(bd.tradeOut))
  end

  if fm.count > 0 then
    lines[#lines + 1] = string.format("野外Farm：%d 次，总用时 %s，金币 +%s，拾取参考 %s",
      fm.count, DS.Clock(fm.secs), DS.Money(fm.coin), DS.Money(fm.loot))
  end
  return PlainText(table.concat(lines, "\n"))
end

function DS.OnMoney()
  local now = GetMoneySafe()
  local last = DS.lastMoney
  if zoneMoneyPending then
    -- 读条/切图等待期间忽略重复的无来源 0 值；保留交易、买货等有明确来源的花光支出
    if not now or (now == 0 and last and MoneyCategory(-last) == "loot") then
      return
    end
    zoneMoneyPending = false
  end
  if not now then
    return
  end
  local nowTime = time()
  local anyCashUI = FrameShown("MerchantFrame") or FrameShown("MailFrame")
    or FrameShown("AuctionFrame") or FrameShown("AuctionHouseFrame") or FrameShown("TradeFrame")
  -- 已知正余额且无明确来源/无花钱窗口打开却瞬变为 0 -> 视为过渡态假 0，不覆写 DS.lastMoney
  if now == 0 and last and last > 0 and not anyCashUI and MoneyCategory(-last) == "loot" then
    zoneMoneyPending = true
    return
  end
  local dayKey = DS.PeriodKey(nowTime, "day")
  local l = DS.LedgerDay(dayKey, true)
  if not last then
    local known = KnownLedgerMoney()
    if now == 0 and known and known > 0 then
      DS.lastMoney = known
      zoneMoneyPending = true
      return
    end
    DS.lastMoney = now
  InvalidateBankSummary()
    if l then
      l.lastMoney = now
    end
    return
  end
  local delta = now - last
  if delta == 0 then
    DS.lastMoney = now
  InvalidateBankSummary()
    return
  end
  local cat = MoneyCategory(delta)
  -- 仅在基准确实丢失为 0 且历史上确有正余额（非 0 铜新号）时同步基准，不按金额大小过滤真实大额收入
  if last == 0 and now > 0 and (KnownLedgerMoney() or 0) > 0 and (
      (DS.moneySettleUntil and nowTime <= DS.moneySettleUntil)
      or (cat == "loot" and not anyCashUI)
    ) then
    DS.lastMoney = now
  InvalidateBankSummary()
    if l then
      l.lastMoney = now
    end
    return
  end
  DS.lastMoney = now
  InvalidateBankSummary()
  -- 如果刚收到过 QUEST_TURNED_IN 并已经记过账，这里只同步背包余额，避免任务金币双倍计算
  local pq = DS.pendingQuest
  if pq and nowTime - pq.at <= 2 and delta == pq.copper then
    DS.pendingQuest = nil
    if l then
      l.lastMoney = now
    end
    return
  end
  -- 拍卖行撤销/到期/竞拍被超退回的金币不计入今日收入和净盈余，仅同步余额基准
  if delta > 0 and DS.lastMailReturnAt and (nowTime - DS.lastMailReturnAt) <= 3
    and (FrameShown("MailFrame") or (DS.lastMailAt and nowTime - DS.lastMailAt <= 3)) then
    DS.lastMailReturnAt = nil
    if l then
      l.lastMoney = now
    end
    DS.Refresh()
    return
  end
  -- 收支分离：delta > 0 记入收入（永远 >= 0），delta < 0 记入花费并记录明细
  if l then
    NormalizeLedgerDay(l)
    l.net = (l.net or 0) + delta
    if delta > 0 then
      l.income = (l.income or 0) + delta
    else
      l.expense = (l.expense or 0) + (-delta)
    end
    l[cat] = (l[cat] or 0) + delta
    l.lastMoney = now
  end
  if cat == "trade" and DS.pendingTrade then
    DS.CommitPendingTrade(nowTime)
  end
  if delta < 0 then
    local kind, detail, itemID, qty, internal = ClassifyExpense(nowTime)
    DS.RecordExpense(-delta, kind, detail, nowTime, internal)
    if kind == "auction" then
      local buyName = detail:match("^拍卖行购买%s+(.-)%s*[×x]%d+$") or detail:match("^拍卖行购买%s+(.+)$")
      local bq = math.max(1, tonumber(qty) or 1)
      if itemID then
        DS.RecordMaterialCost(itemID, bq, -delta, "auction")
      end
      if itemID or (buyName and buyName ~= "" and not detail:find("上架", 1, true)) then
        DS.RecordBuyLot(itemID, buyName, bq, -delta)
      end
    end
  else
    local kind, detail, quality, itemID, qty, itemName, internal = ClassifyIncome(nowTime, cat)
    DS.RecordIncome(delta, kind, detail, nowTime, quality, itemID, qty, itemName, internal)
    if kind == "vendor" or FrameShown("MerchantFrame") then
      DS.OnMerchantIncome(nowTime)
    elseif kind == "auction" then
      if itemID then
        DS.NoteSoldItem(itemID, qty or 1)
      elseif Text(itemName) and itemName ~= "" then
        DS.NoteSoldByName(itemName, qty or 1)
      end
    end
  end
  -- 卖店/修装/邮件/交易只影响今日收支台账，不再塞进单趟副本效率，避免一次性卖存货拉爆每小时或重复计算
  local run = DS.data and DS.data.current
  if run and cat == "loot" and run.inside and delta > 0 then
    run.coin = (run.coin or 0) + delta
    DS.lastLootMoney = { delta = delta, at = nowTime, dayKey = dayKey, run = run }
  elseif not run and cat == "loot" and delta > 0 and not Where()
    and not FrameShown("QuestFrame") and not FrameShown("GossipFrame")
    and not (DS.lastQuestAt and nowTime - DS.lastQuestAt <= 3)
    and not (DS.lastMailAt and nowTime - DS.lastMailAt <= 3)
    and DS.db and DS.db.settings and DS.db.settings.farmEnabled ~= false then
    local wasNewFarm = not (DS.data and DS.data.farm)
    local farm = DS.TouchFarm(nowTime)
    if farm then
      farm.coin = (farm.coin or 0) + delta
      DS.lastLootMoney = { delta = delta, at = nowTime, dayKey = dayKey, run = nil, farm = farm, isNewFarm = wasNewFarm }
    else
      DS.lastLootMoney = { delta = delta, at = nowTime, dayKey = dayKey, run = nil }
    end
  elseif not run and cat == "loot" then
    DS.lastLootMoney = { delta = delta, at = nowTime, dayKey = dayKey, run = nil }
  end
  DS.Refresh()
end

-- 交任务给的钱。QUEST_TURNED_IN 的第 3 个返回值就是任务给了多少钱（铜）。
-- 无论 PLAYER_MONEY 和 QUEST_TURNED_IN 谁先触发，都保证只记一次且准确归类到 quest
function DS.OnQuestTurnedIn(_, _, money) -- 任务编号、经验、钱
  DS.lastQuestAt = time()
  -- 这个数有时是 secret（副本里受保护）：那就当没给钱，总比拿它去算、被游戏判违规强
  if not DS.Usable(money) then
    return
  end
  local copper = tonumber(money) or 0
  if copper <= 0 then
    return
  end
  local nowTime = time()
  local dayKey = DS.PeriodKey(nowTime, "day")
  -- 情况 1：PLAYER_MONEY 先到了，刚把这笔钱记成了 loot / run.coin -> 重分类到 quest，总金额不变
  local lm = DS.lastLootMoney
  if lm and nowTime - lm.at <= 2 and lm.delta == copper then
    DS.lastLootMoney = nil
    local l = DS.LedgerDay(lm.dayKey or dayKey, false)
    if l then
      l.loot = (l.loot or 0) - copper
      l.quest = (l.quest or 0) + copper
    end
    if lm.run then
      lm.run.coin = (lm.run.coin or 0) - copper
      lm.run.quest = (lm.run.quest or 0) + copper
    end
    if lm.farm then
      lm.farm.coin = math.max(0, (lm.farm.coin or 0) - copper)
      if lm.isNewFarm and lm.farm == (DS.data and DS.data.farm) and next(lm.farm.items or {}) == nil and lm.farm.coin == 0 then
        DS.data.farm = nil
        DS.ApplyAutoSwitchScope(false)
      end
    end
    local incs = DS.data and DS.data.incomes
    local lastInc = incs and incs[#incs]
    if lastInc and lastInc.kind == "loot" and lastInc.amount == copper and nowTime - (lastInc.at or 0) <= 2 then
      lastInc.kind = "quest"
      lastInc.detail = "任务金币"
    end
    DS.Refresh()
    return
  end
  -- 情况 2：QUEST_TURNED_IN 先到（或测试中直接触发）：记进台账和当前副本；
  -- 如果背包金币还没更新，则挂上 pendingQuest，等紧接着的 PLAYER_MONEY 到来时抵消
  local cur = GetMoneySafe()
  local l = DS.LedgerDay(dayKey, true)
  if cur ~= nil and DS.lastMoney ~= nil and cur - DS.lastMoney == copper then
    DS.lastMoney = cur
  else
    DS.pendingQuest = { copper = copper, at = nowTime }
  end
  if l then
    l.net = (l.net or 0) + copper
    l.income = (l.income or 0) + copper
    l.quest = (l.quest or 0) + copper
    if cur ~= nil then
      l.lastMoney = cur
    end
  end
  DS.RecordIncome(copper, "quest", "任务金币", nowTime)
  local run = DS.data and DS.data.current
  if run and run.inside then
    run.quest = (run.quest or 0) + copper
  end
  DS.Refresh()
end

-- 拾取消息的前缀，用的是客户端自己的字符串，中英文客户端都能对上。
-- 覆盖单件拾取、堆叠拾取与直接进包（箱子/任务/直给）；
-- 排除 LOOT_ITEM_CREATED_SELF（“你制造了：...”），避免分解装备（大块魔光碎片等）或专业制造与原装备重复计算
local LOOT_PREFIXES = {}
for _, g in ipairs({
  LOOT_ITEM,
  LOOT_ITEM_SELF,
  LOOT_ITEM_SELF_MULTIPLE,
  LOOT_ITEM_PUSHED_SELF,
  LOOT_ITEM_PUSHED_SELF_MULTIPLE,
}) do
  if type(g) == "string" then
    local p = g:match("^(.-)%%s")
    if p and p ~= "" then
      local dup = false
      for _, ep in ipairs(LOOT_PREFIXES) do
        if ep == p then
          dup = true
          break
        end
      end
      if not dup then
        LOOT_PREFIXES[#LOOT_PREFIXES + 1] = p
      end
    end
  end
end

local function IsPushedLoot(msg)
  for _, g in ipairs({ LOOT_ITEM_PUSHED_SELF, LOOT_ITEM_PUSHED_SELF_MULTIPLE }) do
    if type(g) == "string" then
      local p = g:match("^(.-)%%s")
      if p and p ~= "" and msg:sub(1, #p) == p then
        return true
      end
    end
  end
  return msg:sub(1, 21) == "你获得了物品：" or msg:sub(1, 18) == "你获得了物品" or msg:sub(1, 17) == "You receive item:"
end

local CREATED_PREFIXES = {}
for _, g in ipairs({ LOOT_ITEM_CREATED_SELF, LOOT_ITEM_CREATED_SELF_MULTIPLE }) do
  if type(g) == "string" then
    local p = g:match("^(.-)%%s")
    if p and p ~= "" then
      CREATED_PREFIXES[#CREATED_PREFIXES + 1] = p
    end
  end
end

local function IsCreatedLoot(msg)
  for _, p in ipairs(CREATED_PREFIXES) do
    if msg:sub(1, #p) == p then
      return true
    end
  end
  return msg:sub(1, 15) == "你制造了：" or msg:sub(1, 12) == "你制造了" or msg:sub(1, 11) == "You create:"
end

local craftReportBatch = nil

local function FlushCraftReport()
  if not craftReportBatch then
    return
  end
  local b = craftReportBatch
  craftReportBatch = nil
  if not (DS.db and DS.db.settings and DS.db.settings.craftReport == true) then
    return
  end
  local qStr = b.qty > 1 and (" ×" .. b.qty) or ""
  DS.Print(string.format("记录制造成本：%s%s  成本 %s（待拍卖卖出结算差价）。", b.disp, qStr, DS.Money(b.totalCost)))
end

local function QueueCraftReport(cid, disp, qty, cost)
  local key = tostring(cid or disp)
  if craftReportBatch and craftReportBatch.key ~= key then
    FlushCraftReport()
  end
  if craftReportBatch then
    craftReportBatch.qty = craftReportBatch.qty + qty
    craftReportBatch.totalCost = craftReportBatch.totalCost + cost
    craftReportBatch.lastAt = time()
  else
    craftReportBatch = {
      key = key,
      disp = disp,
      qty = qty,
      totalCost = cost,
      lastAt = time(),
    }
  end
end

function DS.OnLoot(msg)
  if not Text(msg) then
    return
  end
  if IsCreatedLoot(msg) then
    if not (DS.lastDisenchantAt and time() - DS.lastDisenchantAt <= 2) then
      local cid = tonumber(msg:match("|Hitem:(%-?%d+)"))
      local cname = msg:match("|h%[(.-)%]|h")
      local cqty = 1
      local tailAt = msg:match(".*|h|r()")
      if tailAt then
        cqty = tonumber(msg:sub(tailAt):match("[xX×](%d+)")) or 1
      end
      if cid or cname then
        local unitCost = DS.CompleteCraft(cid, cname, cqty)
        if unitCost and unitCost > 0 then
          local disp = cname and ("[" .. cname .. "]") or (cid and DS.ItemName(cid)) or "制造品"
          QueueCraftReport(cid, disp, cqty, unitCost * cqty)
          DS.Refresh()
        end
      end
    end
    return
  end
  local run = DS.data and DS.data.current
  local inDungeon = run and run.inside
  local nowTime = time()
  -- 邮箱打开或刚从邮箱取件时（含副本内随身邮箱），绝不将取出的物品计入拾取价值或掉落
  if FrameShown("MailFrame") or (DS.lastMailAt and nowTime - DS.lastMailAt <= 3) then
    return
  end
  local canFarm = (not run) and (not Where()) and (DS.db and DS.db.settings and DS.db.settings.farmEnabled ~= false)
    and not FrameShown("MailFrame") and not FrameShown("MerchantFrame")
    and not FrameShown("AuctionFrame") and not FrameShown("AuctionHouseFrame")
    and not FrameShown("TradeFrame") and not FrameShown("QuestFrame") and not FrameShown("GossipFrame")
    and not FrameShown("BankFrame") and not FrameShown("GuildBankFrame")
    and not (DS.lastMailAt and nowTime - DS.lastMailAt <= 3)
  -- 消息内容有时是 secret：不碰；非副本野外 Farm 不接受系统发放/邮箱/任务奖励物品(IsPushedLoot)
  if not inDungeon and (not canFarm or IsPushedLoot(msg)) then
    return
  end
  if #LOOT_PREFIXES > 0 then
    local mine = false
    for _, prefix in ipairs(LOOT_PREFIXES) do
      if msg:sub(1, #prefix) == prefix then
        mine = true
      end
    end
    if not mine then
      -- 团本内非本人拾取（队长分配/队伍分配/G团拾取等）：在 Boss 击杀掉落窗口内依然记录到该 Boss 掉落列表
      if inDungeon and run.type == "raid" and DS.AttachBossDrop then
        local otherID = tonumber(msg:match("|Hitem:(%-?%d+)"))
        if otherID then
          local otherQty = 1
          local oTail = msg:match(".*|h|r()")
          if oTail then
            otherQty = tonumber(msg:sub(oTail):match("[xX×](%d+)")) or 1
          end
          local otherLink = msg:match("(|c%x+|Hitem:.-|h%[.-%]|h|r)") or msg:match("(|Hitem:.-|h%[.-%]|h)")
          local looter = msg:match("^([^：:%s]+)获得了") or msg:match("^([^：:%s]+)赢得了") or msg:match("^([^%s]+)%s+receives") or msg:match("^([^%s]+)%s+won")
          if looter then
            looter = looter:match("^([^%-]+)") or looter
          end
          DS.AttachBossDrop(run, otherID, otherQty, otherLink, nowTime, looter, true)
        end
      end
      return
    end
  end
  -- 刚刚在副本内施放了附魔“分解”(13262)：紧随其后进包的分解产物（大块魔光碎片等）不再重复计入拾取参考
  if DS.lastDisenchantAt and time() - DS.lastDisenchantAt <= 2 and IsPushedLoot(msg) then
    return
  end
  local itemID = tonumber(msg:match("|Hitem:(%-?%d+)"))
  if not itemID then
    return
  end
  -- 数量写在物品链接后面（“|h|rx3”），只在链接之后找，免得物品名里的数字被当成数量
  local qty = 1
  local tailAt = msg:match(".*|h|r()")
  if tailAt then
    qty = tonumber(msg:sub(tailAt):match("[xX](%d+)")) or 1
  end
  if inDungeon then
    run.items[itemID] = (run.items[itemID] or 0) + qty
    local isTradeLoot = ConsumeRecentTradeLoot(itemID, nowTime)
    if not isTradeLoot then
      local link = msg:match("(|c%x+|Hitem:.-|h%[.-%]|h|r)") or msg:match("(|Hitem:.-|h%[.-%]|h)")
      if run.type == "raid" then
        DS.RecordRaidLoot(itemID, qty, link, nowTime, run.name)
      end
      if DS.AttachBossDrop then
        DS.AttachBossDrop(run, itemID, qty, link, nowTime)
      end
      if DS.OnDropWatchLoot then
        DS.OnDropWatchLoot(itemID, qty, link, nowTime)
      end
      if DS.OnGoalLoot then
        pcall(DS.OnGoalLoot, itemID, qty, link)
      end
    end
  elseif canFarm then
    local farm = DS.TouchFarm(time(), itemID)
    if farm then
      farm.items[itemID] = (farm.items[itemID] or 0) + qty
      DS.Refresh()
    end
    local link = msg:match("(|c%x+|Hitem:.-|h%[.-%]|h|r)") or msg:match("(|Hitem:.-|h%[.-%]|h)")
    if DS.OnDropWatchLoot then
      DS.OnDropWatchLoot(itemID, qty, link, nowTime)
    end
    if DS.OnGoalLoot then
      pcall(DS.OnGoalLoot, itemID, qty, link)
    end
  end
end

-- 这一趟拾到了几件东西（一叠 5 个算 5 件）。
-- 正在打的：items 是 { [物品编号] = 数量 }；记进历史的：items 是 { { 物品, 数量, 值多少 }, ... }，
-- 而且只留了最值钱的 10 样。所以历史记录另存一个 items 总数
function DS.ItemCount(rec)
  if not rec then
    return 0
  end
  -- 历史记录：总数是记下来的
  if rec.itemCount ~= nil then
    return rec.itemCount
  end
  if type(rec.items) ~= "table" then
    return tonumber(rec.items) or 0
  end
  local n = 0
  for _, v in pairs(rec.items or {}) do
    if type(v) == "table" then
      n = n + (v[2] or 0) -- { 物品, 数量, ... }
    else
      n = n + (v or 0) -- 数量
    end
  end
  return n
end

-- 不到这么多分钟的一趟算“太短”（进去看一眼就出来、跑尸进来又出去）：
-- 不计入平均用时、最快一次和每小时。次数、用时、钱的总数照算。设置成 0 是都算
function DS.IsShort(secs)
  local minutes = tonumber(DS.db and DS.db.settings.shortMinutes) or 3
  return minutes > 0 and (tonumber(secs) or 0) < minutes * 60
end

-- 兼容 WoW 标准多返回值接口（C_Item.GetItemInfo / GetItemInfo）与表返回接口
function DS.GetItemInfo(itemID)
  local id = tonumber(itemID)
  if not id then
    return nil
  end
  local fn = (type(C_Item) == "table" and type(C_Item.GetItemInfo) == "function" and C_Item.GetItemInfo)
    or (type(GetItemInfo) == "function" and GetItemInfo)
  if not fn then
    return nil
  end
  local ok, first, link, quality, _, _, itemType, _, _, _, _, sellPrice, classID, _, bindType = pcall(fn, id)
  if not ok or first == nil then
    return nil
  end
  if type(first) == "table" then
    local name = (Text(first.itemName) and first.itemName ~= "" and first.itemName ~= tostring(id)) and first.itemName or nil
    local itemLink = (Text(first.itemLink) and first.itemLink ~= "") and first.itemLink or nil
    return {
      itemName = name, itemLink = itemLink, quality = tonumber(first.quality),
      sellPrice = tonumber(first.sellPrice), itemType = first.itemType,
      classID = tonumber(first.classID), bindType = tonumber(first.bindType),
    }
  elseif type(first) == "string" then
    local name = (Text(first) and first ~= "" and first ~= tostring(id)) and first or nil
    local itemLink = (Text(link) and link ~= "") and link or nil
    return {
      itemName = name, itemLink = itemLink, quality = tonumber(quality),
      sellPrice = tonumber(sellPrice), itemType = itemType,
      classID = tonumber(classID), bindType = tonumber(bindType),
    }
  end
  return nil
end

-- 判断物品是否属于“材料”（商业技能商品 classID=7 或施法材料 classID=5）
function DS.IsMaterialItem(itemID)
  local id = tonumber(itemID)
  if not id then
    return false
  end
  local instant = (type(C_Item) == "table" and type(C_Item.GetItemInfoInstant) == "function" and C_Item.GetItemInfoInstant)
    or (type(GetItemInfoInstant) == "function" and GetItemInfoInstant)
  if instant then
    local ok, _, itemType, _, _, _, classID = pcall(instant, id)
    if ok then
      local cid = tonumber(classID)
      if cid == 7 or cid == 5 then
        return true
      elseif cid ~= nil then
        return false
      end
      if type(itemType) == "string" and (itemType:find("商品", 1, true) or itemType:find("材料", 1, true) or itemType:find("Trade", 1, true) or itemType:find("Reagent", 1, true)) then
        return true
      end
    end
  end
  local info = DS.GetItemInfo(id)
  if info then
    if info.classID == 7 or info.classID == 5 then
      return true
    elseif info.classID ~= nil then
      return false
    end
    local it = info.itemType
    if type(it) == "string" and (it:find("商品", 1, true) or it:find("材料", 1, true) or it:find("Trade", 1, true) or it:find("Reagent", 1, true)) then
      return true
    end
  end
  return false
end

-- 扫描当前角色邮箱收件箱内的附件物品与待领金币
local function ScanMailItems()
  local counts = {}
  local goldTotal = 0
  if type(GetInboxNumItems) ~= "function" then
    return counts, 0
  end
  local okN, numItems = pcall(GetInboxNumItems)
  numItems = okN and tonumber(numItems) or 0
  local maxAttach = tonumber(rawget(_G, "ATTACHMENTS_MAX_RECEIVE")) or 16
  for i = 1, numItems do
    if type(GetInboxHeaderInfo) == "function" then
      local okH, _, _, _, _, money = pcall(GetInboxHeaderInfo, i)
      if okH and tonumber(money) and tonumber(money) > 0 then
        goldTotal = goldTotal + tonumber(money)
      end
    end
    for a = 1, maxAttach do
      local id, qty
      if type(GetInboxItem) == "function" then
        local okI, _, itemID, _, count = pcall(GetInboxItem, i, a)
        if okI then
          id = tonumber(itemID)
          qty = tonumber(count) or 1
        end
      end
      if not id and type(GetInboxItemLink) == "function" then
        local okL, link = pcall(GetInboxItemLink, i, a)
        if okL and Text(link) then
          id = tonumber(link:match("|Hitem:(%-?%d+)"))
        end
      end
      if id and (qty or 1) > 0 then
        counts[id] = (counts[id] or 0) + (qty or 1)
      end
    end
  end
  return counts, goldTotal
end

local function AHRealmKey()
  local realm = type(GetRealmName) == "function" and GetRealmName() or nil
  if Text(realm) and realm ~= "" then
    return realm
  end
  return "default"
end

local function AHPriceBucket(create)
  if not DS.db then
    return nil
  end
  if type(DS.db.ahPrices) ~= "table" then
    if not create then return nil end
    DS.db.ahPrices = {}
  end
  local key = AHRealmKey()
  local bucket = DS.db.ahPrices[key]
  if type(bucket) ~= "table" then
    if not create then return nil end
    bucket = {}
    DS.db.ahPrices[key] = bucket
  end
  return bucket
end

-- 读取内置扫描缓存的单件拍卖行最低一口价（未扣手续费，返回 price, scannedAt）
function DS.BuiltinAHPrice(itemID)
  local id = tonumber(itemID)
  if not id then
    return nil, nil
  end
  local bucket = AHPriceBucket(false)
  local entry = bucket and bucket[id]
  if type(entry) == "table" and tonumber(entry.price) and entry.price > 0 then
    return math.floor(entry.price + 0.5), tonumber(entry.at)
  end
  return nil, nil
end

function DS.SaveBuiltinAHPrice(itemID, price, now)
  local id = tonumber(itemID)
  local p = tonumber(price)
  if not id or not p or p <= 0 then
    return false
  end
  local bucket = AHPriceBucket(true)
  if not bucket then
    return false
  end
  bucket[id] = { price = math.floor(p + 0.5), at = now or time() }
  InvalidatePriceCaches(id)
  return true
end

function DS.BuiltinAHStats()
  local bucket = AHPriceBucket(false)
  local count, newest = 0, nil
  if bucket then
    for _, entry in pairs(bucket) do
      if type(entry) == "table" and tonumber(entry.price) and entry.price > 0 then
        count = count + 1
        local at = tonumber(entry.at)
        if at and (not newest or at > newest) then
          newest = at
        end
      end
    end
  end
  local scanAt = DS.db and tonumber(DS.db.ahLastScanAt) or nil
  if scanAt and (not newest or scanAt > newest) then
    newest = scanAt
  end
  return count, newest
end

function DS.HasBuiltinAHPrices()
  local count = DS.BuiltinAHStats()
  return count > 0
end

function DS.IsAuctionHouseOpen()
  return FrameShown("AuctionHouseFrame") or FrameShown("AuctionFrame")
end

-- 检查物品是否可上拍卖行扫描：跳过灰色垃圾与拾取绑定物品；背包里若全为已绑定状态也跳过
local function IsBagItemAllBound(targetID)
  if type(C_Container) ~= "table" or type(C_Container.GetContainerNumSlots) ~= "function"
    or type(C_Container.GetContainerItemID) ~= "function"
    or type(C_Item) ~= "table" or type(C_Item.IsBound) ~= "function"
    or type(ItemLocation) ~= "table" or type(ItemLocation.CreateFromBagAndSlot) ~= "function" then
    return false
  end
  local found, anyUnbound = false, false
  local maxBag = tonumber(rawget(_G, "NUM_BAG_SLOTS")) or 4
  for bag = 0, maxBag + 1 do
    local okN, slots = pcall(C_Container.GetContainerNumSlots, bag)
    if okN and tonumber(slots) and slots > 0 then
      for slot = 1, slots do
        local okID, id = pcall(C_Container.GetContainerItemID, bag, slot)
        if okID and tonumber(id) == targetID then
          found = true
          local okLoc, loc = pcall(ItemLocation.CreateFromBagAndSlot, ItemLocation, bag, slot)
          if okLoc and loc then
            local okB, bound = pcall(C_Item.IsBound, loc)
            if okB and bound == false then
              anyUnbound = true
            end
          else
            anyUnbound = true
          end
        end
      end
    end
  end
  return found and not anyUnbound
end

-- 收集当前角色背包、已存银行及邮箱中待扫描的可交易物品列表（去重并排序）
function DS.CollectOwnedScanItems(overrideBag, overrideBank, overrideMail, onlyMissing)
  local seen = {}
  local bagCounts = type(overrideBag) == "table" and overrideBag or ScanBagItemCounts()
  local data = DS.data
  local bankCounts = type(overrideBank) == "table" and overrideBank or (data and data.bank and data.bank.items) or {}
  local mailCounts = type(overrideMail) == "table" and overrideMail or (data and data.mail and data.mail.items) or {}

  for _, src in ipairs({ bagCounts, bankCounts, mailCounts }) do
    if type(src) == "table" then
      for itemID, qty in pairs(src) do
        local id = tonumber(itemID)
        if id and (tonumber(qty) or 0) > 0 then
          seen[id] = true
        end
      end
    end
  end

  local queue = {}
  for id in pairs(seen) do
    local info = DS.GetItemInfo(id)
    local skip = false
    if info then
      if info.quality == 0 or info.bindType == 1 or info.bindType == 4 then
        skip = true
      end
    end
    if not skip and not overrideBag and IsBagItemAllBound(id) then
      skip = true
    end
    if not skip and onlyMissing and DS.MarketPrice then
      local mp = DS.MarketPrice(id)
      if mp and mp > 0 then
        skip = true
      end
    end
    if not skip then
      queue[#queue + 1] = id
    end
  end
  table.sort(queue)
  return queue
end

local ahScan = {
  active = false,
  queue = {},
  index = 0,
  total = 0,
  updated = 0,
  missing = 0,
  currentID = nil,
  waiting = false,
  sentAt = 0,
}

function DS.AHScanState()
  return ahScan
end

local function FinishAHScan(cancelled)
  if not ahScan.active then
    return
  end
  local updated, total, missing = ahScan.updated, ahScan.total, ahScan.missing
  ahScan.active = false
  ahScan.waiting = false
  ahScan.currentID = nil
  local now = time()
  if DS.db and updated > 0 then
    DS.db.ahLastScanAt = now
    DS.db.ahLastSeenAt = now
  end
  DS.priceCache = {}
  DS.marketCache = {}
  if DS.RecordAssetSnapshot then
    DS.RecordAssetSnapshot(now, true)
  end
  if cancelled then
    DS.Print(string.format("已停止背包/银行物价扫描（已完成 %d/%d，更新 %d 种市价）。", math.min(ahScan.index, total), total, updated))
  else
    local totalVal = DS.TotalAssetsValue and DS.TotalAssetsValue(false) or 0
    DS.Print(string.format("物价扫描完成：共扫描 %d 种背包/银行物品（更新 %d 种市价，%d 种暂无挂单），当前角色总资产估价 %s。",
      total, updated, missing, DS.Money(totalVal)))
  end
  if DS.UI and DS.UI.UpdateAuctionHelper then
    DS.UI.UpdateAuctionHelper()
  end
  DS.Refresh()
end

function DS.StopAHScan(silent)
  if not ahScan.active then
    return false
  end
  if silent then
    ahScan.active = false
    ahScan.waiting = false
    ahScan.currentID = nil
    if DS.UI and DS.UI.UpdateAuctionHelper then
      DS.UI.UpdateAuctionHelper()
    end
    return true
  end
  FinishAHScan(true)
  return true
end

local StepNextAHScan

local function ScheduleNextAHScan(delay)
  if C_Timer and C_Timer.After then
    C_Timer.After(delay or 0.3, function()
      if ahScan.active and not ahScan.waiting then
        StepNextAHScan()
      end
    end)
  end
end

StepNextAHScan = function()
  if not ahScan.active then
    return
  end
  if not DS.IsAuctionHouseOpen() then
    FinishAHScan(true)
    return
  end
  if ahScan.index >= ahScan.total then
    FinishAHScan(false)
    return
  end

  local nextIdx = ahScan.index + 1
  local itemID = ahScan.queue[nextIdx]
  if not itemID then
    FinishAHScan(false)
    return
  end

  local cah = rawget(_G, "C_AuctionHouse")
  if type(cah) == "table" and type(cah.SendSearchQuery) == "function" then
    ahScan.index = nextIdx
    ahScan.currentID = itemID
    ahScan.waiting = true
    ahScan.sentAt = time()
    local itemKey = type(cah.MakeItemKey) == "function" and cah.MakeItemKey(itemID) or { itemID = itemID }
    local ok = pcall(cah.SendSearchQuery, itemKey, {}, false)
    if not ok then
      ahScan.waiting = false
      ahScan.missing = ahScan.missing + 1
      ScheduleNextAHScan(0.1)
    elseif DS.UI and DS.UI.UpdateAuctionHelper then
      DS.UI.UpdateAuctionHelper()
    end
    return
  end

  if type(QueryAuctionItems) == "function" then
    local canQuery = type(CanSendAuctionQuery) ~= "function" or CanSendAuctionQuery()
    if not canQuery then
      ahScan.waiting = false
      return
    end
    local info = DS.GetItemInfo(itemID)
    local name = info and info.itemName
    if not name or name == "" then
      if type(C_Item) == "table" and type(C_Item.RequestLoadItemDataByID) == "function" then
        pcall(C_Item.RequestLoadItemDataByID, itemID)
      end
      ahScan.index = nextIdx
      ahScan.missing = ahScan.missing + 1
      ScheduleNextAHScan(0.15)
      return
    end
    ahScan.index = nextIdx
    ahScan.currentID = itemID
    ahScan.waiting = true
    ahScan.sentAt = time()
    local ok = pcall(QueryAuctionItems, name, nil, nil, 0, nil, nil, false, true, nil)
    if not ok then
      ok = pcall(QueryAuctionItems, name, nil, nil, 0, nil, nil, false)
    end
    if not ok then
      ahScan.waiting = false
      ahScan.missing = ahScan.missing + 1
      ScheduleNextAHScan(0.2)
    elseif DS.UI and DS.UI.UpdateAuctionHelper then
      DS.UI.UpdateAuctionHelper()
    end
    return
  end

  FinishAHScan(true)
end

function DS.StartAHScan()
  if not DS.ready then
    return false
  end
  if ahScan.active then
    DS.StopAHScan(false)
    return false
  end
  if not DS.IsAuctionHouseOpen() then
    DS.Print("请先站在拍卖行旁并打开拍卖行窗口，再点击「统计总价值」扫描背包和银行物价。")
    return false
  end
  local queue = DS.CollectOwnedScanItems()
  if #queue == 0 then
    DS.Print("当前背包和已缓存银行中没有可拍卖估价的物品。")
    return false
  end
  ahScan.active = true
  ahScan.queue = queue
  ahScan.index = 0
  ahScan.total = #queue
  ahScan.updated = 0
  ahScan.missing = 0
  ahScan.currentID = nil
  ahScan.waiting = false
  ahScan.sentAt = 0
  DS.Print(string.format("开始轻量扫描：共 %d 种背包/银行物品，请保持拍卖行窗口开启...", #queue))
  if DS.UI and DS.UI.UpdateAuctionHelper then
    DS.UI.UpdateAuctionHelper()
  end
  StepNextAHScan()
  return true
end

function DS.TickAHScan(now)
  if not ahScan.active then
    return
  end
  if not DS.IsAuctionHouseOpen() then
    FinishAHScan(true)
    return
  end
  now = now or time()
  if ahScan.waiting and (now - (ahScan.sentAt or 0)) >= 3 then
    ahScan.waiting = false
    ahScan.missing = ahScan.missing + 1
    StepNextAHScan()
  elseif not ahScan.waiting and type(rawget(_G, "C_AuctionHouse")) ~= "table" then
    StepNextAHScan()
  end
end

-- 收到拍卖行查询结果时：不仅支持主动队列，也在玩家手动逛拍卖行时顺手记录最新最低一口价
function DS.OnAuctionEvent(event, arg1)
  local now = time()
  local cah = rawget(_G, "C_AuctionHouse")
  local scannedID, minPrice = nil, nil

  if event == "COMMODITY_SEARCH_RESULTS_UPDATED" and type(cah) == "table" then
    local itemID = DS.Usable(arg1) and tonumber(arg1) or nil
    if itemID and type(cah.GetCommoditySearchResultsQuantity) == "function"
      and type(cah.GetCommoditySearchResultInfo) == "function" then
      scannedID = itemID
      local okQ, qty = pcall(cah.GetCommoditySearchResultsQuantity, itemID)
      if okQ and tonumber(qty) and qty > 0 then
        local okR, res = pcall(cah.GetCommoditySearchResultInfo, itemID, 1)
        if okR and type(res) == "table" and tonumber(res.unitPrice) and res.unitPrice > 0 then
          minPrice = tonumber(res.unitPrice)
        end
      end
    end
  elseif event == "ITEM_SEARCH_RESULTS_UPDATED" and type(cah) == "table" then
    local itemKey = type(arg1) == "table" and arg1 or nil
    local itemID = itemKey and DS.Usable(itemKey.itemID) and tonumber(itemKey.itemID) or nil
    if itemID and type(cah.GetItemSearchResultsQuantity) == "function"
      and type(cah.GetItemSearchResultInfo) == "function" then
      scannedID = itemID
      local okQ, qty = pcall(cah.GetItemSearchResultsQuantity, itemKey)
      local n = okQ and tonumber(qty) or 0
      for i = 1, math.min(n, 20) do
        local okR, res = pcall(cah.GetItemSearchResultInfo, itemKey, i)
        if okR and type(res) == "table" and tonumber(res.buyoutAmount) and res.buyoutAmount > 0 then
          local cnt = math.max(1, tonumber(res.quantity) or 1)
          local unit = math.floor(res.buyoutAmount / cnt + 0.5)
          if unit > 0 and (not minPrice or unit < minPrice) then
            minPrice = unit
          end
        end
      end
    end
  elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" and type(cah) == "table" then
    if type(cah.GetBrowseResults) == "function" then
      local okB, results = pcall(cah.GetBrowseResults)
      if okB and type(results) == "table" then
        for _, res in ipairs(results) do
          if type(res) == "table" and type(res.itemKey) == "table" then
            local bid = DS.Usable(res.itemKey.itemID) and tonumber(res.itemKey.itemID) or nil
            local p = tonumber(res.minPrice)
            if bid and p and p > 0 then
              DS.SaveBuiltinAHPrice(bid, p, now)
            end
          end
        end
      end
    end
  elseif event == "AUCTION_ITEM_LIST_UPDATE" and type(GetNumAuctionItems) == "function" and type(GetAuctionItemInfo) == "function" then
    local okN, shown = pcall(GetNumAuctionItems, "list")
    local n = okN and tonumber(shown) or 0
    local bestByID = {}
    for i = 1, math.min(n, 50) do
      local okL, link = pcall(GetAuctionItemLink, "list", i)
      local id = okL and Text(link) and tonumber(link:match("|Hitem:(%-?%d+)")) or nil
      if id then
        local okI, _, _, count, _, _, _, _, _, _, buyoutPrice = pcall(GetAuctionItemInfo, "list", i)
        if okI and tonumber(buyoutPrice) and buyoutPrice > 0 then
          local unit = math.floor(buyoutPrice / math.max(1, tonumber(count) or 1) + 0.5)
          if unit > 0 and (not bestByID[id] or unit < bestByID[id]) then
            bestByID[id] = unit
          end
        end
      end
    end
    for id, unit in pairs(bestByID) do
      DS.SaveBuiltinAHPrice(id, unit, now)
    end
    if ahScan.active and ahScan.waiting and ahScan.currentID then
      scannedID = ahScan.currentID
      minPrice = bestByID[scannedID]
    end
  end

  if scannedID and minPrice and minPrice > 0 then
    DS.SaveBuiltinAHPrice(scannedID, minPrice, now)
  end

  if ahScan.active and ahScan.waiting and scannedID and scannedID == ahScan.currentID then
    ahScan.waiting = false
    if minPrice and minPrice > 0 then
      ahScan.updated = ahScan.updated + 1
    else
      ahScan.missing = ahScan.missing + 1
    end
    ScheduleNextAHScan(0.3)
  end
end

-- 获取资产当前真实市场单价（不打折、不用3天历史中位数，优先直接读取 Auctionator/TSM/GPH 最新当前价，其次内置扫描价）
-- 记录玩家自己在拍卖行挂出的一口单价（铜），有效期 7 天，用于真实估价
function DS.RecordPostedPrice(itemID, unitCopper, nowTime)
  local id = tonumber(itemID)
  local p = tonumber(unitCopper)
  if not id or not p or p <= 0 or not DS.db then
    return false
  end
  DS.db.ahPosted = DS.db.ahPosted or {}
  local rk = (GetRealmName and GetRealmName()) or "default"
  DS.db.ahPosted[rk] = DS.db.ahPosted[rk] or {}
  DS.db.ahPosted[rk][id] = { price = math.floor(p + 0.5), at = nowTime or time() }
  InvalidatePriceCaches(id)
  return true
end

-- 查询最近 maxAgeDays 天内自己真实拍卖成交的最近一笔单价（铜）
-- O(1) 命中内存索引 soldIndex，彻底消除价格查询时的全账号历史线性扫描
function DS.LastSoldUnitPrice(itemID, maxAgeDays, itemName)
  local id = tonumber(itemID)
  if not DS.db then return nil end
  local idx = EnsureSoldIndex()
  local cutoff = time() - (tonumber(maxAgeDays) or 30) * 86400
  local bestAt, bestUnit = 0, nil
  if id then
    local e = idx.byID[id]
    if e and e.at >= cutoff and e.at >= bestAt then
      bestAt, bestUnit = e.at, e.unit
    end
  end
  local wantName = ExtractAuctionItemName(itemName, nil)
  if not bestUnit and next(idx.byName) ~= nil then
    if not wantName and id and DS.GetItemInfo then
      local info = DS.GetItemInfo(id)
      wantName = info and ExtractAuctionItemName(info.itemName, nil) or nil
    end
    if wantName then
      local en = idx.byName[wantName]
      if en and en.at >= cutoff and en.at >= bestAt then
        bestAt, bestUnit = en.at, en.unit
        if id and en.inc and not en.inc.itemID then
          en.inc.itemID = id
          idx.byID[id] = { at = en.at, unit = en.unit }
        end
      end
    end
  end
  return bestUnit
end

-- 查询自己手动指定价或最近 7 天内自己实际挂单价（优先手动价 -> 成交价 -> 挂单价）
function DS.VerifiedItemPrice(itemID, itemName)
  local id = tonumber(itemID)
  if not id or not DS.db then return nil, nil end
  local mp = DS.db.manualPrices and tonumber(DS.db.manualPrices[id]) or nil
  if mp and mp > 0 then
    return math.floor(mp + 0.5), "manual"
  end
  local sold = DS.LastSoldUnitPrice(id, 30, itemName)
  if sold and sold > 0 then
    return sold, "sold"
  end
  local rk = (GetRealmName and GetRealmName()) or "default"
  local posted = DS.db.ahPosted and DS.db.ahPosted[rk] and DS.db.ahPosted[rk][id]
  if type(posted) == "table" and tonumber(posted.price) and tonumber(posted.price) > 0 then
    if time() - (tonumber(posted.at) or 0) <= 7 * 86400 then
      return math.floor(tonumber(posted.price) + 0.5), "posted"
    end
  end
  return nil, nil
end

function DS.SetManualPrice(itemID, copper)
  local id = tonumber(itemID)
  if not id or not DS.db then return false end
  DS.db.manualPrices = DS.db.manualPrices or {}
  local c = tonumber(copper)
  if c and c > 0 then
    DS.db.manualPrices[id] = math.floor(c + 0.5)
  else
    DS.db.manualPrices[id] = nil
  end
  InvalidatePriceCaches(id)
  DS.Refresh()
  return true
end

function DS.CurrentAssetPrice(itemID)
  local id = tonumber(itemID)
  if not id then
    return nil, nil
  end
  local now = time()
  local cached = assetPriceCache[id]
  if cached and (now - cached.at) < ASSET_PRICE_TTL then
    return cached.price or nil, cached.src
  end
  -- 优先级 1：手动价 / 真实成交价 / 自己实际挂单价（最贴近真实可变现价格）
  local vp, vsrc = DS.VerifiedItemPrice(id)
  if vp and vp > 0 then
    assetPriceCache[id] = { price = vp, src = vsrc, at = now }
    return vp, vsrc
  end
  local settings = DS.db and DS.db.settings
  local byAuction = not settings or settings.lootByAuction ~= false
  if byAuction then
    local auc = rawget(_G, "Auctionator")
    if type(auc) == "table" and type(auc.API) == "table" and type(auc.API.v1) == "table"
      and type(auc.API.v1.GetAuctionPriceByItemID) == "function" then
      local ok, p = pcall(auc.API.v1.GetAuctionPriceByItemID, ADDON, id)
      if ok and type(p) == "number" and p > 0 then
        local outP = math.floor(p + 0.5)
        assetPriceCache[id] = { price = outP, src = "auctionator", at = now }
        return outP, "auctionator"
      end
    end
    local gph = rawget(_G, "GoldPerHour")
    if type(gph) == "table" and type(gph.GetPrice) == "function" then
      local ok, p, from = pcall(gph.GetPrice, id)
      if ok and type(p) == "number" and p > 0 then
        local outP = math.floor(p + 0.5)
        local outS = (type(from) == "string" and from) or "auction"
        assetPriceCache[id] = { price = outP, src = outS, at = now }
        return outP, outS
      end
    end
    local tsm = rawget(_G, "TSM_API")
    if type(tsm) == "table" and type(tsm.ToItemString) == "function" and type(tsm.GetCustomPriceValue) == "function" then
      local okS, itemStr = pcall(tsm.ToItemString, "item:" .. tostring(id))
      if okS and type(itemStr) == "string" then
        for _, key in ipairs({ "DBMinBuyout", "DBMarket" }) do
          local okP, p = pcall(tsm.GetCustomPriceValue, key, itemStr)
          if okP and type(p) == "number" and p > 0 then
            local outP = math.floor(p + 0.5)
            assetPriceCache[id] = { price = outP, src = "tsm", at = now }
            return outP, "tsm"
          end
        end
      end
    end
    local builtin = DS.BuiltinAHPrice(id)
    if builtin and builtin > 0 then
      assetPriceCache[id] = { price = builtin, src = "ch_ah", at = now }
      return builtin, "ch_ah"
    end
  end
  local sell = DS.VendorPrice(id)
  if sell and sell > 0 then
    assetPriceCache[id] = { price = sell, src = "vendor", at = now }
    return sell, "vendor"
  end
  assetPriceCache[id] = { price = false, src = nil, at = now }
  return nil, nil
end

-- 查询某物品当前在银行与邮箱的实时库存数量（返回 bankCount, mailCount）
function DS.StorageItemCounts(itemID, allChars)
  local id = tonumber(itemID)
  if not id then
    return 0, 0
  end
  local bankTot, mailTot = 0, 0
  local function addFrom(charData)
    if type(charData) ~= "table" then return end
    if type(charData.bank) == "table" and type(charData.bank.items) == "table" then
      bankTot = bankTot + (tonumber(charData.bank.items[id]) or 0)
    end
    if type(charData.mail) == "table" and type(charData.mail.items) == "table" then
      mailTot = mailTot + (tonumber(charData.mail.items[id]) or 0)
    end
  end
  if allChars and DS.db and type(DS.db.chars) == "table" then
    for _, charData in pairs(DS.db.chars) do
      addFrom(charData)
    end
  else
    addFrom(DS.data)
  end
  return bankTot, mailTot
end

-- 查询某物品当前在银行的实时库存数量（allChars 为真时汇总全账号银行）
function DS.BankItemCount(itemID, allChars)
  local b = DS.StorageItemCounts(itemID, allChars)
  return b
end

-- 检测银行/邮箱内单价 >= bankAlertMinGold（默认 5G）的高价值物品是否出现大幅升值/贬值（默认 ±20%）
function DS.CheckBankPriceAlerts(silent)
  local data = DS.data
  if not data then
    return 0
  end
  local merged = {}
  if type(data.bank) == "table" and type(data.bank.items) == "table" then
    for sid, qty in pairs(data.bank.items) do
      local id, cnt = tonumber(sid), tonumber(qty) or 0
      if id and cnt > 0 then
        merged[id] = (merged[id] or 0) + cnt
      end
    end
  end
  if type(data.mail) == "table" and type(data.mail.items) == "table" then
    for sid, qty in pairs(data.mail.items) do
      local id, cnt = tonumber(sid), tonumber(qty) or 0
      if id and cnt > 0 then
        merged[id] = (merged[id] or 0) + cnt
      end
    end
  end
  data.bankPriceSnap = data.bankPriceSnap or {}
  local s = DS.db and DS.db.settings or DEFAULT_SETTINGS
  local minCopper = math.max(10000, (tonumber(s.bankAlertMinGold) or 5) * 10000)
  local pctThresh = math.max(5, tonumber(s.bankAlertPct) or 20)
  local now = time()
  local alerts = 0
  -- 1. 已不在银行/邮箱的物品（卖掉或已消耗，如 5G 买的正义宝珠做了十字军），立即清理旧基准，
  --    防止日后新掉落放回仓库时继续拿陈年买入价误报贬值
  for sid in pairs(data.bankPriceSnap) do
    local id = tonumber(sid)
    if not id or not merged[id] then
      data.bankPriceSnap[sid] = nil
    end
  end
  -- 2. 基准超过 7 天未变动时自动滚动更新为当前市价，避免陈年旧价永久挂着提醒
  local snapMaxAge = 7 * 86400
  for id, cnt in pairs(merged) do
    local curr = DS.CurrentAssetPrice(id)
    if curr and curr > 0 then
      local snap = data.bankPriceSnap[id]
      if type(snap) ~= "table" or not tonumber(snap.price) or snap.price <= 0 then
        if curr >= minCopper then
          data.bankPriceSnap[id] = { price = curr, at = now }
        end
      elseif snap.at and (now - snap.at) >= snapMaxAge then
        data.bankPriceSnap[id] = { price = curr, at = now }
      elseif snap.price >= minCopper or curr >= minCopper then
        local base = snap.price
        local pct = ((curr - base) / base) * 100
        if math.abs(pct) >= pctThresh and math.abs(curr - base) >= 10000 then
          alerts = alerts + 1
          local recentlyAlerted = snap.alertedAt and (now - snap.alertedAt) < 86400
          if not silent and snap.alertedPrice ~= curr and not recentlyAlerted then
            snap.alertedPrice = curr
            snap.alertedAt = now
            local isRise = pct > 0
            local col = isRise and "|cff4cd964" or "|cffff5c5c"
            local verb = isRise and "大幅升值" or "大幅贬值"
            local sign = isRise and "+" or ""
            DS.Print(string.format("%s[银行物价] %s %s %s%.0f%%|r：%s -> %s（库存 %d 件，总值 %s）",
              col, DS.ItemName(id), verb, sign, pct, DS.Money(base), DS.Money(curr), cnt, DS.Money(curr * cnt)))
          end
        end
      end
    end
  end
  return alerts
end

-- 扫描并更新银行库存快照（打开银行或银行格子变动时自动调用）
function DS.ScanBank(silent, overrideCounts)
  local data = DS.data
  if not data then
    return nil
  end
  if not overrideCounts and not FrameShown("BankFrame") then
    return data.bank
  end
  local counts = type(overrideCounts) == "table" and overrideCounts or ScanBankItemCounts()
  data.bank = { items = counts, updatedAt = time() }
  InvalidatePriceCaches()
  DS.CheckBankPriceAlerts(silent)
  if DS.RecordAssetSnapshot then
    DS.RecordAssetSnapshot(time(), true)
  end
  DS.Refresh()
  return data.bank
end

-- 扫描并更新邮箱附件物品与待领金币快照（打开邮箱或邮箱刷新时自动调用）
function DS.ScanMail(silent, overrideCounts, overrideGold)
  local data = DS.data
  if not data then
    return nil
  end
  if not overrideCounts and not FrameShown("MailFrame") then
    return data.mail
  end
  local counts, gold = overrideCounts, tonumber(overrideGold) or 0
  if type(counts) ~= "table" then
    counts, gold = ScanMailItems()
  end
  data.mail = { items = counts, gold = gold, updatedAt = time() }
  InvalidatePriceCaches()
  DS.CheckBankPriceAlerts(silent)
  if DS.RecordAssetSnapshot then
    DS.RecordAssetSnapshot(time(), true)
  end
  DS.Refresh()
  return data.mail
end

-- 重设银行/邮箱物品基准价（传 itemID 重设单个，不传则重设全部）
function DS.ResetBankBaseline(itemID)
  local data = DS.data
  if not data then
    return 0
  end
  data.bankPriceSnap = data.bankPriceSnap or {}
  local now = time()
  local n = 0
  if itemID then
    local id = tonumber(itemID)
    local p = id and DS.CurrentAssetPrice(id)
    if id and p and p > 0 then
      data.bankPriceSnap[id] = { price = p, at = now }
      n = 1
    end
  else
    local seen = {}
    local function resetFrom(tbl)
      if type(tbl) ~= "table" then return end
      for sid, qty in pairs(tbl) do
        local id = tonumber(sid)
        if id and not seen[id] and (tonumber(qty) or 0) > 0 then
          seen[id] = true
          local p = DS.CurrentAssetPrice(id)
          if p and p > 0 then
            data.bankPriceSnap[id] = { price = p, at = now }
            n = n + 1
          end
        end
      end
    end
    resetFrom(type(data.bank) == "table" and data.bank.items or nil)
    resetFrom(type(data.mail) == "table" and data.mail.items or nil)
  end
  DS.Refresh()
  return n
end

-- 汇总银行、背包与邮箱的材料总价值、高价值/波动监控清单与总资产价值
function DS.BankCharList()
  local out = {}
  local chars = (DS.db and type(DS.db.chars) == "table") and DS.db.chars or {}
  local curKey = DS.CharKey and DS.CharKey() or nil
  for k, charData in pairs(chars) do
    if type(charData) == "table" then
      local short = DS.DisplayCharName(k)
      local isCur = (charData == DS.data) or (curKey and k == curKey)
      local cash = 0
      if isCur and GetMoneySafe then
        cash = GetMoneySafe() or 0
      else
        local latestDay = nil
        for dk, l in pairs(type(charData.ledger) == "table" and charData.ledger or {}) do
          if type(l) == "table" and tonumber(l.lastMoney) and (not latestDay or dk > latestDay) then
            latestDay = dk
            cash = tonumber(l.lastMoney) or 0
          end
        end
      end
      out[#out + 1] = { key = k, name = short, isCur = isCur, cash = cash }
    end
  end
  table.sort(out, function(a, b)
    if a.isCur ~= b.isCur then return a.isCur end
    if a.cash ~= b.cash then return a.cash > b.cash end
    return a.name < b.name
  end)
  return out
end

function DS.BankSummary(allChars, overrideBagCounts, filterCharKey)
  local now = time()
  local useCache = (overrideBagCounts == nil)
  local cacheKey = (filterCharKey and ("f:" .. filterCharKey)) or (allChars and "all" or "self")
  if useCache then
    local cached = bankSummaryCache[cacheKey]
    if cached and (now - cached.at) < BANK_SUMMARY_TTL then
      return cached.val
    end
  end
  local s = DS.db and DS.db.settings or DEFAULT_SETTINGS
  local minCopper = math.max(10000, (tonumber(s.bankAlertMinGold) or 5) * 10000)
  local pctThresh = math.max(5, tonumber(s.bankAlertPct) or 20)
  local bankItems, mailItems, bagItems = {}, {}, {}
  local itemOwners = {}
  local mailGold, cashGold = 0, 0
  local snapMap = {}
  local updatedAt = nil
  local function addOwner(id, charName, loc, cnt)
    if not id or not charName or cnt <= 0 then return end
    itemOwners[id] = itemOwners[id] or {}
    local o = itemOwners[id][charName]
    if not o then
      o = { char = charName, bank = 0, bag = 0, mail = 0, total = 0 }
      itemOwners[id][charName] = o
    end
    o[loc] = (o[loc] or 0) + cnt
    o.total = (o.total or 0) + cnt
  end
  local function shortName(charKey)
    if type(charKey) ~= "string" or charKey == "" then
      local cur = DS.CharKey and DS.CharKey() or ""
      return DS.DisplayCharName(cur)
    end
    return DS.DisplayCharName(charKey)
  end
  local function latestLedgerMoney(charData)
    if charData == DS.data then
      local cur = GetMoneySafe()
      if cur ~= nil and cur > 0 then return cur end
      if DS.lastMoney and DS.lastMoney > 0 then return DS.lastMoney end
    end
    local latestDay, latestMoney = nil, 0
    for dayKey, l in pairs((type(charData) == "table" and type(charData.ledger) == "table") and charData.ledger or {}) do
      if type(l) == "table" and tonumber(l.lastMoney) and (not latestDay or dayKey > latestDay) then
        latestDay = dayKey
        latestMoney = tonumber(l.lastMoney) or 0
      end
    end
    if latestMoney > 0 then
      return latestMoney
    end
    if charData == DS.data then
      local cur = GetMoneySafe()
      if cur ~= nil then return cur end
    end
    return 0
  end
  local function mergeChar(charData, charKey)
    if type(charData) ~= "table" then return end
    local who = shortName(charKey)
    cashGold = cashGold + latestLedgerMoney(charData)
    if charData == DS.data then
      local curBag = type(overrideBagCounts) == "table" and overrideBagCounts or ScanBagItemCounts(true)
      for id, cnt in pairs(curBag) do
        local q = tonumber(cnt) or 0
        if q > 0 then
          bagItems[id] = (bagItems[id] or 0) + q
          addOwner(id, who, "bag", q)
        end
      end
    elseif type(charData.bag) == "table" and type(charData.bag.items) == "table" then
      for sid, q in pairs(charData.bag.items) do
        local id, cnt = tonumber(sid), tonumber(q) or 0
        if id and cnt > 0 then
          bagItems[id] = (bagItems[id] or 0) + cnt
          addOwner(id, who, "bag", cnt)
        end
      end
    end
    local b = charData.bank
    if type(b) == "table" and type(b.items) == "table" then
      if b.updatedAt and (not updatedAt or b.updatedAt > updatedAt) then
        updatedAt = b.updatedAt
      end
      for sid, q in pairs(b.items) do
        local id, cnt = tonumber(sid), tonumber(q) or 0
        if id and cnt > 0 then
          local info = DS.GetItemInfo(id)
          local bind = info and info.bindType
          if bind ~= 1 and bind ~= 4 then
            bankItems[id] = (bankItems[id] or 0) + cnt
            addOwner(id, who, "bank", cnt)
          end
        end
      end
    end
    local m = charData.mail
    if type(m) == "table" then
      mailGold = mailGold + (tonumber(m.gold) or 0)
      if m.updatedAt and (not updatedAt or m.updatedAt > updatedAt) then
        updatedAt = m.updatedAt
      end
      if type(m.items) == "table" then
        for sid, q in pairs(m.items) do
          local id, cnt = tonumber(sid), tonumber(q) or 0
          if id and cnt > 0 then
            mailItems[id] = (mailItems[id] or 0) + cnt
            addOwner(id, who, "mail", cnt)
          end
        end
      end
    end
    if type(charData.bankPriceSnap) == "table" then
      for sid, sp in pairs(charData.bankPriceSnap) do
        local id = tonumber(sid)
        if id and type(sp) == "table" and not snapMap[id] then
          snapMap[id] = sp
        end
      end
    end
  end
  if filterCharKey and DS.db and type(DS.db.chars) == "table" and DS.db.chars[filterCharKey] then
    mergeChar(DS.db.chars[filterCharKey], filterCharKey)
  elseif allChars and DS.db and type(DS.db.chars) == "table" then
    for ck, charData in pairs(DS.db.chars) do
      mergeChar(charData, ck)
    end
  else
    mergeChar(DS.data, DS.CharKey and DS.CharKey() or nil)
  end

  local allStoredIds = {}
  for id in pairs(bankItems) do allStoredIds[id] = true end
  for id in pairs(mailItems) do allStoredIds[id] = true end

  -- 统一可出售物品估值：
  --   1. 拾绑(BoP=1)/任务物品(4)取消价值统计（返回 0）；灵魂绑定物品在扫描阶段已 skipBound 过滤
  --   2. 非材料类物品若拍卖价扣 5% 手续费后相对商店价利润过小（不好卖），自动按商店收购价保守估值
  local function SellableUnitPrice(id, isMat)
    local info = DS.GetItemInfo(id)
    local bind = info and info.bindType
    if bind == 1 or bind == 4 then
      return 0, nil
    end
    local p, src = DS.CurrentAssetPrice(id)
    local v = DS.VendorPrice and DS.VendorPrice(id) or 0
    if not p or p <= 0 then
      return v, v > 0 and "vendor" or nil
    end
    if src ~= "vendor" and v > 0 and not isMat then
      local netAH = p * 0.95
      if netAH <= v * 1.35 or (netAH - v) < 10000 then
        return v, "vendor"
      end
    end
    return p, src
  end

  local matCosts = (DS.data and type(DS.data.matCosts) == "table") and DS.data.matCosts or nil
  local bankMatTotal, mailMatTotal = 0, 0
  local bankAllTotal, mailItemsTotal, alertCount = 0, 0, 0
  local list = {}
  for id in pairs(allStoredIds) do
    local bCnt = bankItems[id] or 0
    local mCnt = mailItems[id] or 0
    local cnt = bCnt + mCnt
    local isMat = DS.IsMaterialItem(id)
    local p, src = SellableUnitPrice(id, isMat)
    if p and p > 0 and cnt > 0 then
      local bTot = math.floor(p * bCnt + 0.5)
      local mTot = math.floor(p * mCnt + 0.5)
      local tot = bTot + mTot
      local countable = isMat or (tot >= minCopper)
      if countable then
        bankAllTotal = bankAllTotal + bTot
        mailItemsTotal = mailItemsTotal + mTot
      end
      if isMat then
        bankMatTotal = bankMatTotal + bTot
        mailMatTotal = mailMatTotal + mTot
      end
      local avgCost = DS.AvgBuyCost and DS.AvgBuyCost(id) or nil
      local hasCost = avgCost ~= nil and avgCost > 0
      local sp = snapMap[id]
      local base = hasCost and avgCost or ((sp and tonumber(sp.price) and sp.price > 0) and sp.price or p)
      local diff = p - base
      local pct = base > 0 and (diff / base) * 100 or 0
      local isAlert = (base >= minCopper or p >= minCopper) and math.abs(pct) >= pctThresh and math.abs(diff) >= 10000
      if isAlert then
        alertCount = alertCount + 1
      end
      if countable or isAlert then
        list[#list + 1] = {
          id = id,
          count = cnt,
          bankCount = bCnt,
          mailCount = mCnt,
          unitPrice = p,
          totalPrice = tot,
          basePrice = base,
          hasCost = hasCost,
          diff = diff,
          pct = pct,
          isAlert = isAlert,
          isHigh = p >= minCopper or tot >= minCopper,
          isMat = isMat,
          sourceLabel = (DS.PRICE_LABEL and src and DS.PRICE_LABEL[src]) or "估价",
        }
      end
    end
  end
  table.sort(list, function(a, b)
    if a.isAlert ~= b.isAlert then return a.isAlert end
    if a.totalPrice ~= b.totalPrice then return a.totalPrice > b.totalPrice end
    return a.id < b.id
  end)

  local bagMatTotal, bagAllTotal = 0, 0
  for id, cnt in pairs(bagItems) do
    if cnt > 0 then
      local isMat = DS.IsMaterialItem(id)
      local p = SellableUnitPrice(id, isMat)
      if p and p > 0 then
        local tot = math.floor(p * cnt + 0.5)
        if isMat then
          bagMatTotal = bagMatTotal + tot
          bagAllTotal = bagAllTotal + tot
        elseif tot >= minCopper then
          bagAllTotal = bagAllTotal + tot
        end
      end
    end
  end

  local mailAllTotal = mailItemsTotal + mailGold
  local totalAssetsValue = cashGold + bankAllTotal + bagAllTotal + mailAllTotal

  -- 计算全位置（银行+背包+邮箱）价值 Top 5 物品及角色分布
  local allIdsForTop = {}
  for id in pairs(bankItems) do allIdsForTop[id] = true end
  for id in pairs(bagItems) do allIdsForTop[id] = true end
  for id in pairs(mailItems) do allIdsForTop[id] = true end
  local topAll = {}
  for id in pairs(allIdsForTop) do
    local bCnt = bankItems[id] or 0
    local bgCnt = bagItems[id] or 0
    local mCnt = mailItems[id] or 0
    local cnt = bCnt + bgCnt + mCnt
    if cnt > 0 then
      local isMat = DS.IsMaterialItem(id)
      local p = SellableUnitPrice(id, isMat)
      if p and p > 0 then
        local tot = math.floor(p * cnt + 0.5)
        if isMat or tot >= minCopper then
          local owners = {}
          for _, o in pairs(itemOwners[id] or {}) do
            owners[#owners + 1] = o
          end
          table.sort(owners, function(a, b) return (a.total or 0) > (b.total or 0) end)
          topAll[#topAll + 1] = {
            id = id,
            count = cnt,
            unitPrice = p,
            totalPrice = tot,
            owners = owners,
          }
        end
      end
    end
  end
  table.sort(topAll, function(a, b)
    if a.totalPrice ~= b.totalPrice then return a.totalPrice > b.totalPrice end
    return a.id < b.id
  end)
  local top5 = {}
  for i = 1, math.min(5, #topAll) do
    top5[i] = topAll[i]
  end

  local result = {
    bankMatTotal = bankMatTotal,
    bagMatTotal = bagMatTotal,
    mailMatTotal = mailMatTotal,
    totalMatValue = bankMatTotal + bagMatTotal + mailMatTotal,
    bankAllTotal = bankAllTotal,
    bagAllTotal = bagAllTotal,
    mailAllTotal = mailAllTotal,
    mailGold = mailGold,
    cashGold = cashGold,
    totalAssetsValue = totalAssetsValue,
    alertCount = alertCount,
    items = list,
    top5 = top5,
    updatedAt = updatedAt,
  }
  if useCache then
    bankSummaryCache[cacheKey] = { val = result, at = now }
  end
  return result
end

-- 供浮动窗口(HUD)直接读取的总价值金币数（现金 + 银行 + 背包物品 + 邮箱）
function DS.TotalAssetsValue(allChars)
  local bs = DS.BankSummary(allChars)
  return bs and bs.totalAssetsValue or 0
end

local ASSET_SNAP_KEEP_DAYS = 90

-- 每日总资产快照：每天首次上线或下线（及银行/邮箱扫描后）记录或更新当日全账号总资产
function DS.RecordAssetSnapshot(now, force)
  if not DS.db then
    return nil
  end
  now = now or time()
  DS.db.assetSnapshots = DS.db.assetSnapshots or {}
  local snaps = DS.db.assetSnapshots
  local day = date("%Y-%m-%d", now)
  if not force and snaps[day] then
    return snaps[day]
  end
  local bs = DS.BankSummary(true)
  local total = (bs and bs.totalAssetsValue) or 0
  local cash = (bs and bs.cashGold) or 0
  local items = math.max(0, total - cash)
  local prevSnap = snaps[day]
  -- 防止下线/切图过渡态漏算现金覆盖掉当天已有正常快照
  if total <= 0 then
    return prevSnap
  end
  if prevSnap and (tonumber(prevSnap.cash) or 0) >= 10000 and cash == 0 then
    return prevSnap
  end
  snaps[day] = {
    day = day,
    total = cash + items,
    cash = cash,
    items = items,
    at = now,
  }
  -- 清理超过 90 天的旧快照，控制存档体积
  local cutoffDay = date("%Y-%m-%d", now - ASSET_SNAP_KEEP_DAYS * 86400)
  for k in pairs(snaps) do
    if type(k) == "string" and k < cutoffDay then
      snaps[k] = nil
    end
  end
  return snaps[day]
end

-- 全面自检并清理历史脏数据（旧版 GetMoney() 临时返回 0 造成的缺现金快照 / cash=0 假快照 / 陈年银行基准）
function DS.AuditAndCleanOldData(silent)
  if not DS.db then
    return 0, 0
  end
  local snaps = DS.db.assetSnapshots
  local fixedSnaps, removedSnaps, cleanedBank, cleanedBogus, markedInternal = 0, 0, 0, 0, 0
  if type(snaps) == "table" then
    local chars = (type(DS.db.chars) == "table" and DS.db.chars) or {}
    local toRemove = {}
    for day, snap in pairs(snaps) do
      if type(day) == "string" and type(snap) == "table" then
        local sCash = tonumber(snap.cash) or 0
        local sItems = tonumber(snap.items) or 0
        local sTotal = tonumber(snap.total) or (sCash + sItems)
        if sItems <= 0 and sTotal > sCash then
          sItems = sTotal - sCash
        end
        -- 汇总该日所有角色在台账中记录的真实余额（至少有台账记录的角色才累加）
        local ledgerCash, ledgerCount = 0, 0
        for _, cd in pairs(chars) do
          local l = type(cd) == "table" and type(cd.ledger) == "table" and cd.ledger[day]
          if type(l) == "table" and tonumber(l.lastMoney) and tonumber(l.lastMoney) > 0 then
            ledgerCash = ledgerCash + tonumber(l.lastMoney)
            ledgerCount = ledgerCount + 1
          end
        end
        if sCash == 0 and sTotal > 0 then
          if ledgerCash > 0 then
            snap.cash = ledgerCash
            snap.items = sItems
            snap.total = ledgerCash + sItems
            fixedSnaps = fixedSnaps + 1
          else
            toRemove[#toRemove + 1] = day
          end
        elseif ledgerCount > 0 and ledgerCash > sCash + 10000 then
          -- 历史快照明显漏算了某个角色的现金余额（例如下线瞬间读到了 0），按真实台账之和回填校正
          snap.cash = ledgerCash
          snap.items = sItems
          snap.total = ledgerCash + sItems
          fixedSnaps = fixedSnaps + 1
        elseif sTotal ~= sCash + sItems then
          snap.items = sItems
          snap.total = sCash + sItems
          fixedSnaps = fixedSnaps + 1
        end
      end
    end
    for _, day in ipairs(toRemove) do
      snaps[day] = nil
      removedSnaps = removedSnaps + 1
    end
  end
  -- 清理所有角色中已不在银行/邮箱的陈年涨跌基准
  if type(DS.db.chars) == "table" then
    for _, cd in pairs(DS.db.chars) do
      if type(cd) == "table" and type(cd.bankPriceSnap) == "table" then
        local stored = {}
        if type(cd.bank) == "table" and type(cd.bank.items) == "table" then
          for sid, q in pairs(cd.bank.items) do
            local id = tonumber(sid)
            if id and (tonumber(q) or 0) > 0 then stored[id] = true end
          end
        end
        if type(cd.mail) == "table" and type(cd.mail.items) == "table" then
          for sid, q in pairs(cd.mail.items) do
            local id = tonumber(sid)
            if id and (tonumber(q) or 0) > 0 then stored[id] = true end
          end
        end
        for sid in pairs(cd.bankPriceSnap) do
          local id = tonumber(sid)
          if not id or not stored[id] then
            cd.bankPriceSnap[sid] = nil
            cleanedBank = cleanedBank + 1
          end
        end
      end
    end
  end
  -- 清理旧版（v2.4.12 前）GetMoney()=0 切图读条造成的对称假扣/假拾取脏流水，并补标账号内小号互转
  if type(DS.db.chars) == "table" then
    for _, cd in pairs(DS.db.chars) do
      if type(cd) == "table" then
        local exps = type(cd.expenses) == "table" and cd.expenses or nil
        local incs = type(cd.incomes) == "table" and cd.incomes or nil
        if exps then
          local rmExp, rmInc = {}, {}
          local firstIncAt = (incs and incs[1] and tonumber(incs[1].at)) or math.huge
          -- 情况 A：5 分钟内同金额成对出现的无来源假扣（other >= 50金）与假拾取（loot）
          if incs then
            for ei, ex in ipairs(exps) do
              local eAmt = tonumber(ex.amount) or 0
              local eAt = tonumber(ex.at) or 0
              if ex.kind == "other" and (ex.detail == "其他花费" or ex.detail == nil)
                and (tonumber(ex.count) or 1) == 1 and eAmt >= 500000 and eAt > 0 then
                local bestII, bestDt = nil, nil
                for ii, inc in ipairs(incs) do
                  if not rmInc[ii] and inc.kind == "loot" and (inc.detail == "拾取金币" or inc.detail == nil) then
                    local iAmt = tonumber(inc.amount) or 0
                    local dt = math.abs((tonumber(inc.at) or 0) - eAt)
                    if dt <= 300 and math.abs(iAmt - eAmt) <= 100 then
                      if not bestDt or dt < bestDt then
                        bestII, bestDt = ii, dt
                      end
                    end
                  end
                end
                if bestII then
                  rmExp[ei] = true
                  rmInc[bestII] = true
                  local inc = incs[bestII]
                  local iAmt = tonumber(inc.amount) or eAmt
                  local eDay = DS.PeriodKey(eAt, "day")
                  local iDay = DS.PeriodKey(inc.at, "day")
                  if type(cd.ledger) == "table" then
                    local le = cd.ledger[eDay]
                    if type(le) == "table" then
                      NormalizeLedgerDay(le)
                      le.expense = math.max(0, (le.expense or 0) - eAmt)
                      le.loot = (le.loot or 0) + eAmt
                      le.net = (le.income or 0) - le.expense
                    end
                    local li = cd.ledger[iDay]
                    if type(li) == "table" then
                      NormalizeLedgerDay(li)
                      li.income = math.max(0, (li.income or 0) - iAmt)
                      li.loot = (li.loot or 0) - iAmt
                      li.net = li.income - (li.expense or 0)
                    end
                  end
                  cleanedBogus = cleanedBogus + 1
                end
              end
            end
          end
          -- 情况 B：早期 incomes 已被旧 500 条上限挤掉，但当日台账 loot 渠道实证存在等额反向假拾取冲正（如 12-04 ±515G；安全跳过 12-11 -600G 真实支出）
          for ei, ex in ipairs(exps) do
            if not rmExp[ei] then
              local eAmt = tonumber(ex.amount) or 0
              local eAt = tonumber(ex.at) or 0
              if ex.kind == "other" and (ex.detail == "其他花费" or ex.detail == nil)
                and (tonumber(ex.count) or 1) == 1 and eAmt >= 1000000 and eAt > 0 and eAt < firstIncAt then
                local dk = DS.PeriodKey(eAt, "day")
                local l = type(cd.ledger) == "table" and cd.ledger[dk] or nil
                if type(l) == "table" then
                  NormalizeLedgerDay(l)
                  local dayOtherOut = 0
                  for ej, ox in ipairs(exps) do
                    if not rmExp[ej] and ox.at and DS.PeriodKey(ox.at, "day") == dk
                      and (ox.kind == "other" or ox.kind == "trainer" or ox.kind == "taxi") then
                      dayOtherOut = dayOtherOut + (tonumber(ox.amount) or 0)
                    end
                  end
                  local impliedLootIn = (tonumber(l.loot) or 0) + dayOtherOut
                  if (l.income or 0) >= eAmt and (l.expense or 0) >= eAmt and impliedLootIn >= eAmt * 0.9 then
                    rmExp[ei] = true
                    l.income = math.max(0, (l.income or 0) - eAmt)
                    l.expense = math.max(0, (l.expense or 0) - eAmt)
                    l.net = l.income - l.expense
                    cleanedBogus = cleanedBogus + 1
                  end
                end
              end
            end
          end
          if next(rmExp) then
            for i = #exps, 1, -1 do
              if rmExp[i] then table.remove(exps, i) end
            end
          end
          if incs and next(rmInc) then
            for i = #incs, 1, -1 do
              if rmInc[i] then table.remove(incs, i) end
            end
          end
        end
      end
    end
  end
  if DS.MarkHistoricalInternalTransfers then
    markedInternal = DS.MarkHistoricalInternalTransfers() or 0
    internalTransferDirty = false
    internalOffsetCache = {}
  end
  InvalidateSoldIndex()
  InvalidatePriceCaches()
  InvalidateBuyCostCache()
  -- 刷新一条准确的今日快照
  if DS.ready and DS.data then
    DS.RecordAssetSnapshot(time(), true)
  end
  if not silent and (fixedSnaps > 0 or removedSnaps > 0 or cleanedBank > 0 or cleanedBogus > 0 or markedInternal > 0) then
    DS.Print(string.format("已自动清理旧版异常数据：清除假0冲正流水 %d 组、识别号内互转 %d 笔、校正快照 %d 天、移除假快照 %d 天、清理失效银行基准 %d 项。",
      cleanedBogus, markedInternal, fixedSnaps, removedSnaps, cleanedBank))
  end
  return fixedSnaps, removedSnaps, cleanedBank, cleanedBogus, markedInternal
end

-- 查询最近 days 天（默认 7 天，支持 30 天）的全账号净值趋势及涨跌对比
function DS.AssetTrend(days, now)
  days = (tonumber(days) == 30) and 30 or 7
  now = now or time()
  local snaps = (DS.db and DS.db.assetSnapshots) or {}
  local todayKey = date("%Y-%m-%d", now)
  local liveTotal, liveCash
  if DS.ready and DS.data then
    local bs = DS.BankSummary(true)
    liveTotal = bs and bs.totalAssetsValue or nil
    liveCash = bs and bs.cashGold or nil
  end
  local points = {}
  local firstValid, lastValid, prevValid = nil, nil, nil
  local minVal, maxVal = nil, nil
  for i = days - 1, 0, -1 do
    local t = now - i * 86400
    local key = date("%Y-%m-%d", t)
    local label = date("%m-%d", t)
    local snap = snaps[key]
    local val, cash, items, hasData = nil, 0, 0, false
    if snap then
      val = tonumber(snap.total) or 0
      cash = tonumber(snap.cash) or 0
      items = tonumber(snap.items) or math.max(0, val - cash)
      hasData = true
    end
    if key == todayKey and liveTotal ~= nil then
      -- 同步更新实时总资产、现金与物品，确保悬停中「现金 + 物品 = 总资产」分毫不差
      val = liveTotal
      cash = liveCash or cash
      items = math.max(0, val - cash)
      hasData = true
    end
    local deltaPrev = nil
    if hasData then
      if prevValid then
        deltaPrev = val - prevValid.total
      end
      if not firstValid then
        firstValid = { day = key, total = val }
      end
      lastValid = { day = key, total = val }
      prevValid = { day = key, total = val }
      if not minVal or val < minVal then minVal = val end
      if not maxVal or val > maxVal then maxVal = val end
    end
    points[#points + 1] = {
      day = key,
      label = label,
      total = val or 0,
      cash = cash,
      items = items,
      hasData = hasData,
      deltaPrev = deltaPrev,
    }
  end
  local latest = (lastValid and lastValid.total) or liveTotal or 0
  local base = (firstValid and firstValid.total) or latest
  local delta = latest - base
  local deltaPct = (base > 0 and firstValid and lastValid and firstValid.day ~= lastValid.day) and (delta * 100 / base) or nil
  return {
    days = days,
    points = points,
    latest = latest,
    base = base,
    delta = delta,
    deltaPct = deltaPct,
    minVal = minVal or 0,
    maxVal = maxVal or 0,
    hasHistory = firstValid ~= nil and lastValid ~= nil and firstValid.day ~= lastValid.day,
  }
end

-- 一件东西的 NPC 商人收购价（铜），没有返回 nil
function DS.VendorPrice(itemID)
  local info = DS.GetItemInfo(itemID)
  local sell = tonumber(info and info.sellPrice)
  if sell and sell > 0 then
    return sell
  end
  return nil
end

-- 一趟拾到的所有东西按商人收购价折算的总价值（铜）：打到时就算进单趟效率，卖店时不再重复算
function DS.VendorLootValue(rec)
  if not rec then
    return 0
  end
  if rec.vendorLoot ~= nil then
    return rec.vendorLoot
  end
  local sum = 0
  for k, v in pairs(rec.items or {}) do
    local itemID, count
    if type(v) == "table" then
      itemID, count = v[1], tonumber(v[2]) or 0
    else
      itemID, count = k, tonumber(v) or 0
    end
    if itemID and count > 0 then
      local p = DS.VendorPrice(itemID)
      if p then
        sum = sum + p * count
      end
    end
  end
  return math.floor(sum + 0.5)
end

-- 一趟的几个数：用时、首领、物品件数、直接拾取金币(coin)、任务金币(quest)、
-- 掉落物商人收购价(vendorLoot)、单趟产出(yield = coin + quest + vendorLoot，用于计算每小时效率)、
-- 现金收入(real = coin + quest)、拾取估价(loot，仅作参考)和每小时效率(perHour)
--   卖店/交易/AH 不计入单趟效率，防止一次性卖存货拉爆每小时或重复计算
function DS.Figures(rec, seconds)
  if not rec then
    return nil
  end
  local loot = rec.loot
  if loot == nil then
    loot = DS.ValueItems(rec)
  end
  local vendorLoot = DS.VendorLootValue(rec)
  local secs = seconds or rec.secs or 0
  local coin, quest = rec.coin or 0, rec.quest or 0
  local real = coin + quest
  local yield = real + vendorLoot
  local estTotal = real + loot
  local short = DS.IsShort(secs)
  return {
    secs = secs, bosses = rec.bosses or 0, items = DS.ItemCount(rec),
    coin = coin, quest = quest, vendor = 0, repair = 0, vendorLoot = vendorLoot, loot = loot,
    real = real,
    yield = yield,
    total = real,
    estTotal = estTotal,
    short = short,
    perHour = (not short and secs > 0) and yield * 3600 / secs or 0,
    estPerHour = (not short and secs > 0) and estTotal * 3600 / secs or 0,
  }
end

-- ---------------------------------------------------------------------------
-- 时段：日、周（周一到周日）、月
-- ---------------------------------------------------------------------------

local WEEKDAYS = { "周日", "周一", "周二", "周三", "周四", "周五", "周六" }
local PERIOD_KIND = { today = "day", week = "week", month = "month" }

-- 某个时刻所在那一天的零点过了半天（中午 12 点，避开夏令时换时间的那一刻）
local function NoonOf(at)
  local d = date("*t", at)
  return time({ year = d.year, month = d.month, day = d.day, hour = 12, min = 0, sec = 0 })
end

-- 一个时刻算在哪个时段里。kind 是 "day"、"week"、"month"。
-- 返回时段的钥匙：日和周都是 “年-月-日”（周用周一那天的日期代表），月是 “年-月”
-- 按小时粒度缓存（同一自然小时内必然属于同一天/同一周/同一月），大幅消除高频 date() 与表分配
local periodKeyCache, periodKeyCount = {}, 0
function DS.PeriodKey(at, kind)
  at = tonumber(at) or time()
  kind = kind or "day"
  local hBucket = math.floor(at / 3600)
  local cKey = kind .. ":" .. hBucket
  local hit = periodKeyCache[cKey]
  if hit then
    return hit
  end
  local out
  if kind == "day" then
    out = date("%Y-%m-%d", at)
  elseif kind == "month" then
    out = date("%Y-%m", at)
  else
    -- wday：1 是周日。往回退到这一周的周一
    local back = (date("*t", at).wday + 5) % 7
    local m = date("*t", NoonOf(at) - back * 86400)
    out = string.format("%04d-%02d-%02d", m.year, m.month, m.day)
  end
  if periodKeyCount >= 2048 then
    periodKeyCache, periodKeyCount = {}, 0
  end
  periodKeyCache[cKey] = out
  periodKeyCount = periodKeyCount + 1
  return out
end

-- 时段从什么时候开始（用来排序）
local function PeriodStart(key, kind)
  local y, m, d = key:match("^(%d+)-(%d+)-(%d+)$")
  if kind == "month" then
    y, m = key:match("^(%d+)-(%d+)$")
    d = 1
  end
  return time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12, min = 0, sec = 0 })
end

-- 时段的名字：日 “11-29 周日”，周 “11-23 ~ 11-29”，月 “2026-11”
local function PeriodName(key, kind, startAt)
  if kind == "month" then
    return key
  end
  local short = key:sub(6)
  if kind == "day" then
    return string.format("%s %s", short, WEEKDAYS[date("*t", startAt).wday] or "")
  end
  local e = date("*t", startAt + 6 * 86400)
  return string.format("%s ~ %02d-%02d", short, e.month, e.day)
end

-- 按时段汇总（kind 是 "day"、"week"、"month"），新的排前面。每一项：
--   { key, name, count, secs, coin, quest, loot, total, bosses, items, partial,
--     short（太短的有几趟）, rated, rateSecs, ratedTotal, perHour（每小时只按不太短的趟算） }
-- 正在计时的那一趟算进它所在的时段（partial 为真）；现在这个时段就算没有记录也列一行
-- 按时段汇总（kind 是 "day"、"week"、"month"），新的排前面。allChars 为真时汇总账号下全部角色
function DS.Periods(kind, now, allChars)
  now = now or time()
  local data = DS.data or {}
  local by, order = {}, {}
  local function row(key)
    local r = by[key]
    if not r then
      local startAt = PeriodStart(key, kind)
      r = { key = key, name = PeriodName(key, kind, startAt), start = startAt, count = 0, secs = 0, coin = 0, quest = 0,
        vendor = 0, repair = 0, vendorLoot = 0, loot = 0, bosses = 0, items = 0, partial = false, short = 0, rated = 0, rateSecs = 0,
        ratedYield = 0, ratedReal = 0, ratedTotal = 0,
        ledgerIncome = 0, ledgerExpense = 0, ledgerNet = 0, hasLedger = false }
      by[key] = r
      order[#order + 1] = r
    end
    return r
  end
  -- 次数、用时、钱都是全部加起来；每小时按单趟产出（coin + quest + vendorLoot）算，不受卖存货影响
  local function add(r, f)
    r.count, r.secs = r.count + 1, r.secs + f.secs
    r.coin, r.quest = r.coin + f.coin, r.quest + f.quest
    r.vendorLoot = r.vendorLoot + (f.vendorLoot or 0)
    r.loot = r.loot + f.loot
    r.bosses, r.items = r.bosses + f.bosses, r.items + f.items
    if f.short then
      r.short = r.short + 1
    else
      r.rated, r.rateSecs = r.rated + 1, r.rateSecs + f.secs
      r.ratedYield = r.ratedYield + (f.yield or f.real)
      r.ratedReal = r.ratedReal + f.real
      r.ratedTotal = r.ratedTotal + f.estTotal
    end
  end
  local function addArchived(r, d)
    if not d then return end
    r.count = r.count + (d.count or 0)
    r.secs = r.secs + (d.secs or 0)
    r.coin = r.coin + (d.coin or 0)
    r.quest = r.quest + (d.quest or 0)
    r.vendorLoot = r.vendorLoot + (d.vendorLoot or 0)
    r.loot = r.loot + (d.loot or 0)
    r.bosses = r.bosses + (d.bosses or 0)
    r.items = r.items + (d.items or 0)
    r.short = r.short + (d.short or 0)
    r.rated = r.rated + (d.rated or 0)
    r.rateSecs = r.rateSecs + (d.rateSecs or 0)
    r.ratedYield = r.ratedYield + (d.ratedYield or 0)
    r.ratedReal = r.ratedReal + (d.ratedReal or 0)
    r.ratedTotal = r.ratedTotal + (d.ratedTotal or 0)
  end
  local function dayKeyToPeriod(dayKey)
    if kind == "day" then return dayKey end
    local y, m, dd = dayKey:match("^(%d+)-(%d+)-(%d+)$")
    if not y then return dayKey end
    local ts = time({ year = tonumber(y), month = tonumber(m), day = tonumber(dd), hour = 12 })
    return DS.PeriodKey(ts, kind)
  end
  local function addLedger(r, l)
    if type(l) ~= "table" then return end
    NormalizeLedgerDay(l)
    r.hasLedger = true
    r.ledgerIncome = (r.ledgerIncome or 0) + (tonumber(l.income) or 0)
    r.ledgerExpense = (r.ledgerExpense or 0) + (tonumber(l.expense) or 0)
    r.ledgerNet = (r.ledgerNet or 0) + (tonumber(l.net) or ((tonumber(l.income) or 0) - (tonumber(l.expense) or 0)))
  end
  if allChars and DS.db and type(DS.db.chars) == "table" then
    for _, charData in pairs(DS.db.chars) do
      if type(charData) == "table" then
        for _, rec in ipairs(charData.runs or {}) do
          add(row(DS.PeriodKey(rec.at, kind)), DS.Figures(rec))
        end
        for dayKey, d in pairs(charData.archivedDays or {}) do
          if (d.count or 0) > 0 then
            addArchived(row(dayKeyToPeriod(dayKey)), d)
          end
        end
        for dayKey, l in pairs(charData.ledger or {}) do
          if type(l) == "table" and ((tonumber(l.income) or 0) > 0 or (tonumber(l.expense) or 0) > 0 or (tonumber(l.net) or 0) ~= 0) then
            addLedger(row(dayKeyToPeriod(dayKey)), l)
          end
        end
      end
    end
  else
    for _, rec in ipairs(data.runs or {}) do
      add(row(DS.PeriodKey(rec.at, kind)), DS.Figures(rec))
    end
    for dayKey, d in pairs(data.archivedDays or {}) do
      if (d.count or 0) > 0 then
        addArchived(row(dayKeyToPeriod(dayKey)), d)
      end
    end
    for dayKey, l in pairs(data.ledger or {}) do
      if type(l) == "table" and ((tonumber(l.income) or 0) > 0 or (tonumber(l.expense) or 0) > 0 or (tonumber(l.net) or 0) ~= 0) then
        addLedger(row(dayKeyToPeriod(dayKey)), l)
      end
    end
  end
  local run = data.current
  if run then
    local r = row(DS.PeriodKey(run.startedAt, kind))
    add(r, DS.Figures(run, DS.Elapsed(run)))
    r.partial = true
  end
  row(DS.PeriodKey(now, kind))
  table.sort(order, function(a, b)
    return a.start > b.start
  end)
  local internalMap = allChars and DS.CalcInternalOffsetsByPeriod(kind) or nil
  for _, r in ipairs(order) do
    if internalMap and r.hasLedger then
      local off = internalMap[r.key] or 0
      if off > 0 then
        local deduct = math.min(r.ledgerIncome or 0, r.ledgerExpense or 0, off)
        if deduct > 0 then
          r.ledgerIncome = (r.ledgerIncome or 0) - deduct
          r.ledgerExpense = (r.ledgerExpense or 0) - deduct
          r.internalOffset = deduct
        end
      end
    end
    r.real = r.coin + r.quest
    r.yield = r.real + r.vendorLoot
    r.total = r.real
    r.estTotal = r.real + r.loot
    r.perHour = r.rateSecs > 0 and r.ratedYield * 3600 / r.rateSecs or 0
    r.estPerHour = r.rateSecs > 0 and r.ratedTotal * 3600 / r.rateSecs or 0
  end
  return order
end

-- 将超过 keepDays（默认 90）天的零散明细压缩为按天统计（data.archivedDays），保留高价值物品完整记录
function DS.ArchiveOldRecords(keepDays, now, allChars)
  keepDays = math.max(1, tonumber(keepDays) or ARCHIVE_KEEP_DAYS)
  now = now or time()
  local cutoff = now - keepDays * 86400
  local cutoffDay = DS.PeriodKey(cutoff, "day")
  local valuableCopper = (tonumber(DS.db and DS.db.settings and DS.db.settings.valuableGold) or 50) * 10000
  local keepThreshold = math.min(valuableCopper, 5 * 10000) -- 至少保留 >=5金 的高价值物品记录

  local targets = {}
  if allChars and DS.db and type(DS.db.chars) == "table" then
    for _, cd in pairs(DS.db.chars) do
      if type(cd) == "table" then
        targets[#targets + 1] = cd
      end
    end
  elseif DS.data then
    targets[1] = DS.data
  end

  local runsArchived, rowsArchived, keptValuables = 0, 0, 0
  local archivedDaysTouched = {}

  for _, cd in ipairs(targets) do
    cd.archivedDays = cd.archivedDays or {}
    local function ensureDay(dayKey)
      local d = cd.archivedDays[dayKey]
      if not d then
        d = { count = 0, secs = 0, coin = 0, quest = 0, vendorLoot = 0, loot = 0, bosses = 0, items = 0,
          short = 0, rated = 0, rateSecs = 0, ratedYield = 0, ratedReal = 0, ratedTotal = 0,
          income = 0, expense = 0 }
        cd.archivedDays[dayKey] = d
      end
      archivedDaysTouched[dayKey] = true
      return d
    end

    -- 1. 归档旧副本记录 runs -> archivedDays
    if type(cd.runs) == "table" and #cd.runs > 0 then
      local keptRuns = {}
      for _, rec in ipairs(cd.runs) do
        local at = tonumber(rec.at or rec.endAt or rec.startedAt) or now
        if at < cutoff then
          local dayKey = DS.PeriodKey(at, "day")
          local d = ensureDay(dayKey)
          local f = DS.Figures(rec)
          if f then
            d.count = d.count + 1
            d.secs = d.secs + f.secs
            d.coin = d.coin + f.coin
            d.quest = d.quest + f.quest
            d.vendorLoot = d.vendorLoot + (f.vendorLoot or 0)
            d.loot = d.loot + f.loot
            d.bosses = d.bosses + f.bosses
            d.items = d.items + f.items
            if f.short then
              d.short = d.short + 1
            else
              d.rated = d.rated + 1
              d.rateSecs = d.rateSecs + f.secs
              d.ratedYield = d.ratedYield + (f.yield or f.real)
              d.ratedReal = d.ratedReal + f.real
              d.ratedTotal = d.ratedTotal + f.estTotal
            end
          end
          runsArchived = runsArchived + 1
        else
          keptRuns[#keptRuns + 1] = rec
        end
      end
      cd.runs = keptRuns
    end

    -- 2. 归档零散收入/花费/交易/野外Farm（高价值物品完整保留）
    local function isHighValueEntry(row)
      if not row then return false end
      local amt = math.abs(tonumber(row.amount or row.copper or row.value or 0) or 0)
      if row.itemID and amt >= keepThreshold then
        return true
      end
      if type(row.items) == "table" and next(row.items) ~= nil and amt >= keepThreshold then
        return true
      end
      return false
    end

    if type(cd.incomes) == "table" and #cd.incomes > 0 then
      local kept = {}
      for _, row in ipairs(cd.incomes) do
        local at = tonumber(row.at) or now
        if at < cutoff and not isHighValueEntry(row) then
          local d = ensureDay(DS.PeriodKey(at, "day"))
          d.income = d.income + (tonumber(row.amount) or 0)
          rowsArchived = rowsArchived + 1
        else
          if at < cutoff then keptValuables = keptValuables + 1 end
          kept[#kept + 1] = row
        end
      end
      cd.incomes = kept
    end

    if type(cd.expenses) == "table" and #cd.expenses > 0 then
      local kept = {}
      for _, row in ipairs(cd.expenses) do
        local at = tonumber(row.at) or now
        if at < cutoff and not isHighValueEntry(row) then
          local d = ensureDay(DS.PeriodKey(at, "day"))
          d.expense = d.expense + math.abs(tonumber(row.amount) or 0)
          rowsArchived = rowsArchived + 1
        else
          if at < cutoff then keptValuables = keptValuables + 1 end
          kept[#kept + 1] = row
        end
      end
      cd.expenses = kept
    end

    if type(cd.trades) == "table" and #cd.trades > 0 then
      local kept = {}
      for _, row in ipairs(cd.trades) do
        local at = tonumber(row.at) or now
        if at < cutoff and not isHighValueEntry(row) then
          rowsArchived = rowsArchived + 1
        else
          if at < cutoff then keptValuables = keptValuables + 1 end
          kept[#kept + 1] = row
        end
      end
      cd.trades = kept
    end

    if type(cd.farms) == "table" and #cd.farms > 0 then
      local kept = {}
      for _, row in ipairs(cd.farms) do
        local at = tonumber(row.at or row.endAt or row.startedAt) or now
        if at < cutoff then
          rowsArchived = rowsArchived + 1
        else
          kept[#kept + 1] = row
        end
      end
      cd.farms = kept
    end

    -- 3. 超期 buyQueue 先确保累计成本已入 matCosts 后压缩（不丢失加权平均成本）
    if type(cd.buyQueue) == "table" and #cd.buyQueue > 0 then
      cd.matCosts = cd.matCosts or {}
      local kept = {}
      for _, lot in ipairs(cd.buyQueue) do
        local at = tonumber(lot.at) or now
        local qty = tonumber(lot.qty) or 0
        if at < cutoff or qty <= 0 then
          local id = tonumber(lot.itemID)
          local unit = tonumber(lot.unit) or 0
          if id and qty > 0 and unit > 0 then
            local prev = cd.matCosts[id]
            local prevSpent = prev and (tonumber(prev.totalSpent) or ((tonumber(prev.unit) or 0) * (tonumber(prev.totalQty) or 1))) or 0
            local prevQty = prev and (tonumber(prev.totalQty) or 1) or 0
            if not prev or not prev.totalQty then
              -- 旧格式未累计过，从零累加或合并
              prevSpent = prev and (tonumber(prev.unit) or 0) or 0
              prevQty = prev and 1 or 0
            end
            local newQty = prevQty + qty
            local newSpent = prevSpent + unit * qty
            cd.matCosts[id] = {
              unit = math.floor(newSpent / newQty + 0.5),
              totalSpent = newSpent,
              totalQty = newQty,
              name = lot.name or (prev and prev.name),
              at = at,
            }
          end
          rowsArchived = rowsArchived + 1
        else
          kept[#kept + 1] = lot
        end
      end
      cd.buyQueue = kept
    end

    -- 4. 清理超期旧按天台账（已超 keepDays）
    if type(cd.ledger) == "table" then
      for dayKey, l in pairs(cd.ledger) do
        if type(dayKey) == "string" and dayKey < cutoffDay then
          local d = ensureDay(dayKey)
          if d.income == 0 and d.expense == 0 and type(l) == "table" then
            d.income = tonumber(l.income) or math.max(0, tonumber(l.net) or 0)
            d.expense = tonumber(l.expense) or math.max(0, -(tonumber(l.net) or 0))
          end
          cd.ledger[dayKey] = nil
          rowsArchived = rowsArchived + 1
        end
      end
    end

    keptValuables = keptValuables + (type(cd.valuables) == "table" and #cd.valuables or 0)
  end

  local daysCount = 0
  for _ in pairs(archivedDaysTouched) do daysCount = daysCount + 1 end
  return {
    runsArchived = runsArchived,
    rowsArchived = rowsArchived,
    totalArchived = runsArchived + rowsArchived,
    keptValuables = keptValuables,
    daysArchived = daysCount,
  }
end

-- 几组汇总。which 是 "run"（这一趟）、"today"（今天）、"week"（本周，周一算起）、"month"（本月）、
-- "dungeon"（当前这个副本的所有记录）、"all"（全部）
-- 返回 { secs, bosses, items, coin, quest, loot, total, count, partial, short, rated, rateSecs, ratedTotal, perHour }，
-- partial 为真表示这里面还包含着一趟没打完的；
-- perHour（每小时）只按不太短的趟算：rated 是这样的趟数，rateSecs 是它们的用时，ratedTotal 是它们的预估收益
-- 通用跨角色列表收集（allChars 为真时汇总全部角色并附带短角色名 char）
local function CollectCharList(allChars, fieldName)
  local out = {}
  local function push(list, charName)
    for _, rec in ipairs(list or {}) do
      if type(rec) == "table" then
        if charName then
          local copy = {}
          for k, v in pairs(rec) do copy[k] = v end
          copy.char = charName
          out[#out + 1] = copy
        else
          out[#out + 1] = rec
        end
      end
    end
  end
  if allChars and DS.db and type(DS.db.chars) == "table" then
    for key, charData in pairs(DS.db.chars) do
      if type(charData) == "table" then
        local shortChar = DS.DisplayCharName(key)
        push(charData[fieldName], shortChar)
      end
    end
    table.sort(out, function(a, b)
      return (a.at or 0) < (b.at or 0)
    end)
  else
    push(DS.data and DS.data[fieldName], nil)
  end
  return out
end

function DS.AllRuns(allChars)
  return CollectCharList(allChars, "runs")
end

-- 查询高价值掉落条目是否属于团本交易购入（先看自身 paid，再匹配同角色 raidLoot 与 trades）
function DS.FindValuableTradePaid(charData, v)
  if type(v) ~= "table" then return nil, nil end
  if tonumber(v.paid) and tonumber(v.paid) > 0 then
    return tonumber(v.paid), v.partner
  end
  if type(charData) ~= "table" then return nil, nil end
  local itemID = tonumber(v.item)
  local vAt = tonumber(v.at) or 0
  if not itemID or itemID <= 0 then return nil, nil end
  local maxGap = 4 * 3600
  local bestPaid, bestPartner, bestDiff = nil, nil, maxGap + 1
  for _, rl in ipairs(charData.raidLoot or {}) do
    if tonumber(rl.id) == itemID and (tonumber(rl.paid) or 0) > 0 then
      local diff = math.abs((tonumber(rl.at) or 0) - vAt)
      if diff <= maxGap and diff < bestDiff then
        bestDiff = diff
        bestPaid = tonumber(rl.paid)
        bestPartner = rl.partner
      end
    end
  end
  if bestPaid then
    return bestPaid, bestPartner
  end
  local needle = "|Hitem:" .. tostring(itemID) .. ":"
  for _, tr in ipairs(charData.trades or {}) do
    local gm = tonumber(tr.giveMoney) or 0
    local tm = tonumber(tr.takeMoney) or 0
    local netPaid = gm - tm
    if netPaid > 0 and type(tr.takeItems) == "table" then
      local matched = false
      for _, s in ipairs(tr.takeItems) do
        if tostring(s):find(needle, 1, true) then
          matched = true
          break
        end
      end
      if matched then
        local diff = math.abs((tonumber(tr.at) or 0) - vAt)
        if diff <= maxGap and diff < bestDiff then
          bestDiff = diff
          bestPaid = netPaid
          bestPartner = tr.target
        end
      end
    end
  end
  return bestPaid, bestPartner
end

function DS.AllValuables(allChars)
  local out = {}
  local function appendFrom(charData, charName)
    if type(charData) ~= "table" then return end
    for _, v in ipairs(charData.valuables or {}) do
      local paid, partner = DS.FindValuableTradePaid(charData, v)
      local vp, vsrc = nil, nil
      if not (paid and paid > 0) then
        local vname = DS.ItemName and DS.ItemName(v.item) or nil
        vp, vsrc = DS.VerifiedItemPrice(v.item, vname)
      end
      if charName or (paid and paid > 0 and not v.paid) or (vp and vp > 0) then
        local copy = {}
        for k, val in pairs(v) do copy[k] = val end
        copy.raw = v
        if charName then copy.char = charName end
        if paid and paid > 0 then
          copy.paid = paid
          copy.partner = partner
          copy.from = "trade"
        elseif vp and vp > 0 then
          copy.price = vp
          copy.v = math.floor(vp * (tonumber(v.n) or 1) + 0.5)
          copy.from = vsrc
        end
        out[#out + 1] = copy
      else
        out[#out + 1] = v
      end
    end
  end
  if allChars and DS.db and type(DS.db.chars) == "table" then
    for key, charData in pairs(DS.db.chars) do
      if type(charData) == "table" then
        local short = DS.DisplayCharName(key)
        appendFrom(charData, short)
      end
    end
    table.sort(out, function(a, b)
      return (a.at or 0) < (b.at or 0)
    end)
  else
    appendFrom(DS.data, nil)
  end
  return out
end

function DS.AllFarms(allChars)
  return CollectCharList(allChars, "farms")
end

function DS.Totals(which, now, allChars)
  which = which or "run"
  now = now or time()
  local data = DS.data or {}
  local run = data.current
  local runs = allChars and DS.AllRuns(true) or (data.runs or {})
  -- “这个副本”：正在打的那个；没在打就看最后一次打完的是哪个
  local last = runs[#runs]
  local group = run and DS.Group(run.name) or (last and DS.Group(last.name)) or nil
  local periodKind = PERIOD_KIND[which]
  local periodNow = periodKind and DS.PeriodKey(now, periodKind) or nil
  local t = { which = which, secs = 0, bosses = 0, items = 0, coin = 0, quest = 0, vendor = 0, repair = 0, vendorLoot = 0, loot = 0,
    real = 0, yield = 0, total = 0, estTotal = 0, perHour = 0, estPerHour = 0, count = 0, partial = false,
    short = 0, rated = 0, rateSecs = 0, ratedYield = 0, ratedReal = 0, ratedTotal = 0 }
  local function add(f)
    t.secs = t.secs + f.secs
    t.bosses = t.bosses + f.bosses
    t.items = t.items + f.items
    t.coin = t.coin + f.coin
    t.quest = t.quest + f.quest
    t.vendorLoot = t.vendorLoot + (f.vendorLoot or 0)
    t.loot = t.loot + f.loot
    t.count = t.count + 1
    -- 每小时只算不太短的趟（按打到时的保底产出 yield 计算）
    if f.short then
      t.short = t.short + 1
    else
      t.rated, t.rateSecs = t.rated + 1, t.rateSecs + f.secs
      t.ratedYield = t.ratedYield + (f.yield or f.real)
      t.ratedReal = t.ratedReal + f.real
      t.ratedTotal = t.ratedTotal + f.estTotal
    end
  end
  local function wanted(rec)
    if which == "run" or which == "all" then
      return true
    end
    if periodKind then
      -- 记录的时刻在 at 里；正在计时的那一趟在 startedAt 里
      return DS.PeriodKey(rec.at or rec.startedAt, periodKind) == periodNow
    end
    -- “dungeon”
    return group ~= nil and DS.Group(rec.name) == group
  end
  if which == "run" then
    -- 这一趟：正在计时的副本；否则看正在进行的野外 Farm；都没在计时就看最近打完的一趟（副本或野外 Farm）
    local farm = data.farm
    local lastFarm = DS.lastFarm or ((data.farms or {})[#(data.farms or {})])
    if run then
      add(DS.Figures(run, DS.Elapsed(run)))
      t.partial = true
    elseif farm then
      add(DS.Figures(farm, math.max(0, now - (farm.startedAt or now))))
      t.partial = true
      t.isFarm = true
    elseif last and lastFarm then
      local lt = last.endAt or last.at or 0
      local ft = lastFarm.endAt or lastFarm.at or 0
      if ft > lt then
        add(DS.Figures(lastFarm))
        t.isFarm = true
      else
        add(DS.Figures(last))
      end
    elseif last then
      add(DS.Figures(last))
    elseif lastFarm then
      add(DS.Figures(lastFarm))
      t.isFarm = true
    end
  else
    for _, rec in ipairs(runs) do
      if wanted(rec) then
        add(DS.Figures(rec))
      end
    end
    if which == "all" then
      local sources = {}
      if allChars and DS.db and type(DS.db.chars) == "table" then
        for _, cd in pairs(DS.db.chars) do
          if type(cd) == "table" and type(cd.archivedDays) == "table" then
            sources[#sources + 1] = cd.archivedDays
          end
        end
      elseif type(data.archivedDays) == "table" then
        sources[1] = data.archivedDays
      end
      for _, arch in ipairs(sources) do
        for _, d in pairs(arch) do
          t.secs = t.secs + (d.secs or 0)
          t.bosses = t.bosses + (d.bosses or 0)
          t.items = t.items + (d.items or 0)
          t.coin = t.coin + (d.coin or 0)
          t.quest = t.quest + (d.quest or 0)
          t.vendorLoot = t.vendorLoot + (d.vendorLoot or 0)
          t.loot = t.loot + (d.loot or 0)
          t.count = t.count + (d.count or 0)
          t.short = t.short + (d.short or 0)
          t.rated = t.rated + (d.rated or 0)
          t.rateSecs = t.rateSecs + (d.rateSecs or 0)
          t.ratedYield = t.ratedYield + (d.ratedYield or 0)
          t.ratedReal = t.ratedReal + (d.ratedReal or 0)
          t.ratedTotal = t.ratedTotal + (d.ratedTotal or 0)
        end
      end
    end
    if run and wanted(run) then
      add(DS.Figures(run, DS.Elapsed(run)))
      t.partial = true
    end
  end
  t.real = t.coin + t.quest
  t.yield = t.real + t.vendorLoot
  t.total = t.real
  t.estTotal = t.real + t.loot
  if which == "run" and t.isFarm and t.secs >= 60 and t.rateSecs == 0 then
    t.perHour = t.yield * 3600 / t.secs
    t.estPerHour = t.estTotal * 3600 / t.secs
  else
    t.perHour = t.rateSecs > 0 and t.ratedYield * 3600 / t.rateSecs or 0
    t.estPerHour = t.rateSecs > 0 and t.ratedTotal * 3600 / t.rateSecs or 0
  end
  return t
end

-- ---------------------------------------------------------------------------
-- 高价值掉落：一件就值很多钱的东西，单独记下来
-- ---------------------------------------------------------------------------
-- 判断“值多少钱”用拍卖行的最低一口价（扣过手续费），没有就用保守估价（见 DS.ItemPrice）。
-- 和“等价物”不一样：等价物宁可少算，挂得少的东西按商人价算；可稀罕的值钱东西恰恰挂得少，
-- 按保守估价永远够不上“高价值”，所以这里看一口价
local MAX_VALUABLES = 500

-- 不依赖 GoldPerHour 时，直接兼容读取 Auctionator / TSM 的标准价格接口（扣 5% 拍卖行手续费）
local function DirectAuctionPrice(itemID)
  local auc = rawget(_G, "Auctionator")
  if type(auc) == "table" and type(auc.API) == "table" and type(auc.API.v1) == "table"
    and type(auc.API.v1.GetAuctionPriceByItemID) == "function" then
    local ok, p = pcall(auc.API.v1.GetAuctionPriceByItemID, ADDON, itemID)
    if ok and type(p) == "number" and p > 0 then
      return math.floor(p * 0.95 + 0.5), "auctionator"
    end
  end
  local tsm = rawget(_G, "TSM_API")
  if type(tsm) == "table" and type(tsm.ToItemString) == "function" and type(tsm.GetCustomPriceValue) == "function" then
    local okS, itemStr = pcall(tsm.ToItemString, "item:" .. tostring(itemID))
    if okS and type(itemStr) == "string" then
      for _, key in ipairs({ "DBMinBuyout", "DBMarket" }) do
        local okP, p = pcall(tsm.GetCustomPriceValue, key, itemStr)
        if okP and type(p) == "number" and p > 0 then
          return math.floor(p * 0.95 + 0.5), "tsm"
        end
      end
    end
  end
  local builtin = DS.BuiltinAHPrice(itemID)
  if builtin and builtin > 0 then
    return math.floor(builtin * 0.95 + 0.5), "ch_ah"
  end
  return nil, nil
end

-- 一件东西真实估价（铜）：优先手动价 -> 自己真实成交价 -> 自己实际挂单价 -> 拍卖行当前价（不专挑高价）-> 商人保底价
function DS.MarketPrice(itemID)
  if DS.marketCache[itemID] ~= nil then
    return DS.marketCache[itemID] or nil
  end
  local vp, vsrc = DS.VerifiedItemPrice(itemID)
  if vp and vp > 0 then
    DS.marketCache[itemID] = vp
    DS.marketFrom[itemID] = vsrc
    return vp
  end
  local settings = DS.db and DS.db.settings
  local byAuction = not settings or settings.lootByAuction ~= false
  local price, source
  if byAuction then
    price, source = DirectAuctionPrice(itemID)
  end
  if not price and byAuction then
    local gph = rawget(_G, "GoldPerHour")
    if type(gph) == "table" and type(gph.GetNetPrice) == "function" then
      local ok, p, from = pcall(gph.GetNetPrice, itemID)
      if ok and type(p) == "number" and p > 0 then
        price, source = p, type(from) == "string" and from or "auction"
      end
    end
  end
  if not price then
    local sell = DS.VendorPrice(itemID)
    if sell and sell > 0 then
      price, source = sell, "vendor"
    end
  end
  DS.marketCache[itemID] = price or false
  DS.marketFrom[itemID] = source
  return price
end

-- 门槛（铜）：一件东西的估价超过它才算高价值
function DS.ValuableLine()
  return math.max(1, tonumber(DS.db and DS.db.settings.valuableGold) or 50) * 10000
end

-- 判断一件物品是否达到“高价值掉落”标准：估价超过门槛，或开启了“紫装默认高价值”且品质 >= 4（史诗/传说）
function DS.IsValuableItem(itemID, line)
  line = line or DS.ValuableLine()
  local price = DS.MarketPrice(itemID)
  if price and price > line then
    return true, price, DS.marketFrom[itemID]
  end
  if not DS.db or DS.db.settings.epicValuable ~= false then
    local info = DS.GetItemInfo(itemID)
    if info and info.quality and info.quality >= 4 then
      return true, (price or info.sellPrice or 0), "epic"
    end
  end
  return false
end

-- 这一趟拾到的东西里，一件估价就超过门槛（或紫装）的：{ { item, n, price, v, from }, ... }，值钱的排前面。
-- 第二个返回值是一共值多少（铜）
function DS.ValuablesIn(run)
  local out, total = {}, 0
  if not run then
    return out, 0
  end
  local line = DS.ValuableLine()
  for itemID, count in pairs(run.items or {}) do
    local ok, price, from = DS.IsValuableItem(itemID, line)
    if ok then
      local v = math.floor((price or 0) * count + 0.5)
      out[#out + 1] = { item = itemID, n = count, price = price or 0, v = v, from = from }
      total = total + v
    end
  end
  table.sort(out, function(x, y)
    if x.v ~= y.v then
      return x.v > y.v
    end
    return x.item < y.item
  end)
  return out, total
end

-- 把这一趟的高价值掉落记进存档（新的排在后面）。at 是这一趟开始的时刻。返回和 DS.ValuablesIn 一样
function DS.RecordValuables(run, at)
  local list, total = DS.ValuablesIn(run)
  local data = DS.data
  if not data or #list == 0 then
    return list, total
  end
  data.valuables = data.valuables or {}
  run.valuablesRecorded = run.valuablesRecorded or {}
  for _, it in ipairs(list) do
    local prevN = run.valuablesRecorded[it.item] or 0
    local addN = it.n - prevN
    if addN > 0 then
      run.valuablesRecorded[it.item] = it.n
      local addV = math.floor(it.price * addN + 0.5)
      local rec = { at = at, name = run.name, item = it.item, n = addN, price = it.price, v = addV, from = it.from or DS.marketFrom[it.item] }
      local paid, partner = DS.FindValuableTradePaid(data, rec)
      if paid and paid > 0 then
        rec.paid = paid
        rec.partner = partner
        rec.from = "trade"
      end
      data.valuables[#data.valuables + 1] = rec
    end
  end
  while #data.valuables > MAX_VALUABLES do
    table.remove(data.valuables, 1)
  end
  return list, total
end

-- 合并历史记录中相近的同一副本记录（用于把之前拆开统计的同 CD 记录统一成一条）
function DS.MergeSameCDRuns(maxGapMins)
  local data = DS.data
  if not data or type(data.runs) ~= "table" or #data.runs < 2 then
    return 0
  end
  local maxGap = math.max(1, tonumber(maxGapMins) or tonumber(DS.db and DS.db.settings and DS.db.settings.resetMinutes) or 30) * 60
  local merged = 0
  local out = { data.runs[1] }
  for i = 2, #data.runs do
    local cur = data.runs[i]
    local prev = out[#out]
    local prevEnd = prev.endAt or ((prev.at or 0) + (prev.secs or 0))
    local gap = (cur.at or 0) - prevEnd
    local sameCDTag = prev.cdFirstAt and cur.cdFirstAt and prev.cdFirstAt == cur.cdFirstAt
    local sameInstance = prev.name == cur.name and prev.type == cur.type and (prev.diff or "") == (cur.diff or "")
    -- 若两趟记录中都击杀了同一个有名首领（物理上不可能存在于同一 CD），严禁合并
    local bossConflict = false
    if sameInstance and type(prev.bossNames) == "table" and type(cur.bossNames) == "table" then
      local prevBosses = {}
      for _, bn in ipairs(prev.bossNames) do
        if Text(bn) and bn ~= "" and bn ~= "首领" then prevBosses[bn] = true end
      end
      for _, bn in ipairs(cur.bossNames) do
        if Text(bn) and bn ~= "" and bn ~= "首领" and prevBosses[bn] then
          bossConflict = true
          break
        end
      end
    end
    if sameInstance and not bossConflict and (sameCDTag or (gap >= -60 and gap <= maxGap)) then
      prev.secs = (prev.secs or 0) + (cur.secs or 0)
      prev.endAt = math.max(prevEnd, cur.endAt or ((cur.at or 0) + (cur.secs or 0)))
      prev.coin = (prev.coin or 0) + (cur.coin or 0)
      prev.quest = (prev.quest or 0) + (cur.quest or 0)
      prev.vendorLoot = (prev.vendorLoot or 0) + (cur.vendorLoot or 0)
      prev.bosses = (prev.bosses or 0) + (cur.bosses or 0)
      if type(cur.bossNames) == "table" then
        prev.bossNames = prev.bossNames or {}
        for _, bn in ipairs(cur.bossNames) do
          prev.bossNames[#prev.bossNames + 1] = bn
        end
      end
      if type(cur.bossKills) == "table" then
        prev.bossKills = prev.bossKills or {}
        for _, bk in ipairs(cur.bossKills) do
          prev.bossKills[#prev.bossKills + 1] = bk
        end
      end
      if type(cur.group) == "table" and #cur.group > 0 then
        prev.group = MergeGroupList(prev.group, cur.group)
      end
      local itemMap = {}
      local function addItems(arr)
        for _, it in ipairs(arr or {}) do
          if type(it) == "table" and it[1] and (tonumber(it[2]) or 0) > 0 then
            itemMap[it[1]] = (itemMap[it[1]] or 0) + (tonumber(it[2]) or 0)
          end
        end
      end
      addItems(prev.items)
      addItems(cur.items)
      local loot, items, unpriced = DS.ValueItems({ items = itemMap })
      prev.items, prev.loot, prev.unpriced = items, loot, unpriced
      prev.itemCount = DS.ItemCount(prev)
      if cur.valuables then
        prev.valuables = (prev.valuables or 0) + cur.valuables
        prev.valuableGold = (prev.valuableGold or 0) + (cur.valuableGold or 0)
      end
      merged = merged + 1
    else
      out[#out + 1] = cur
    end
  end
  if merged > 0 then
    data.runs = out
    DS.last = out[#out]
    DS.Refresh()
  end
  return merged
end

-- 升级到有“高价值掉落”的版本以前打的那些记录里也有值钱的东西：按现在的价补记一次（只补一回）
function DS.BackfillValuables()
  local data = DS.data
  if not data or data.valuablesDone then
    return 0
  end
  data.valuablesDone = true
  data.valuables = data.valuables or {}
  local n, line = 0, DS.ValuableLine()
  for _, rec in ipairs(data.runs or {}) do
    for _, item in ipairs(rec.items or {}) do
      local count = tonumber(item[2]) or 0
      local price = item[1] and DS.MarketPrice(item[1]) or nil
      if price and price > line and count > 0 then
        data.valuables[#data.valuables + 1] = { at = rec.at, name = rec.name, item = item[1], n = count, price = price,
          v = math.floor(price * count + 0.5), from = DS.marketFrom[item[1]], old = true }
        n = n + 1
      end
    end
  end
  table.sort(data.valuables, function(x, y)
    return x.at < y.at
  end)
  return n
end

-- 某一组数字（这一趟、今天、这个副本……）里的高价值掉落：几件、一共值多少（铜）。
-- 正在打的那一趟按它到现在拾到的东西算；这一组里一件也没有，就是 0, 0
function DS.ValuableTotal(which, now)
  which = which or "run"
  now = now or time()
  local data = DS.data or {}
  local run = data.current
  local runs = data.runs or {}
  local last = runs[#runs]
  if which == "run" then
    if run then
      local list, total = DS.ValuablesIn(run)
      return #list, total
    end
    return (last and last.valuables) or 0, (last and last.valuableGold) or 0
  end
  local group = run and DS.Group(run.name) or (last and DS.Group(last.name)) or nil
  local periodKind = PERIOD_KIND[which]
  local periodNow = periodKind and DS.PeriodKey(now, periodKind) or nil
  local function wanted(rec)
    if which == "all" then
      return true
    end
    if periodKind then
      return DS.PeriodKey(rec.at or rec.startedAt, periodKind) == periodNow
    end
    return group ~= nil and DS.Group(rec.name) == group
  end
  local n, total = 0, 0
  for _, v in ipairs(data.valuables or {}) do
    if wanted(v) then
      n, total = n + 1, total + (v.v or 0)
    end
  end
  if run and wanted(run) then
    local list, sum = DS.ValuablesIn(run)
    n, total = n + #list, total + sum
  end
  return n, total
end

-- 每组汇总的名字
DS.SCOPE_LABEL = { run = "本次", today = "今天", week = "本周", month = "本月", dungeon = "这个副本", all = "合计" }
DS.SCOPE_ORDER = { "run", "today", "week", "month", "dungeon", "all" }

-- 一件东西值多少钱（铜）：优先手动价 / 真实成交价 / 自己挂单价，次选拍卖行当前价，最后商人保底价
function DS.ItemPrice(itemID)
  if DS.priceCache[itemID] ~= nil then
    return DS.priceCache[itemID] or nil
  end
  local vp, vsrc = DS.VerifiedItemPrice(itemID)
  if vp and vp > 0 then
    DS.priceCache[itemID] = vp
    DS.priceSource[itemID] = vsrc
    return vp
  end
  local price, source
  local settings = DS.db and DS.db.settings
  local byAuction = not settings or settings.lootByAuction ~= false
  if byAuction then
    price, source = DirectAuctionPrice(itemID)
  end
  if not price and byAuction then
    local gph = rawget(_G, "GoldPerHour")
    local sale = type(gph) == "table" and (type(gph.GetSalePrice) == "function" and gph.GetSalePrice or gph.GetNetPrice) or nil
    if type(sale) == "function" then
      local ok, p, from = pcall(sale, itemID)
      if ok and type(p) == "number" and p > 0 then
        price, source = p, type(from) == "string" and from or nil
      end
    end
  end
  local sell = DS.VendorPrice(itemID)
  if sell and sell > 0 and (not price or price < sell) then
    price, source = sell, "vendor"
  end
  DS.priceCache[itemID] = price or false
  DS.priceSource[itemID] = source
  return price
end

-- 统一的「每小时收益」展示口径：开启拍卖估价时优先使用含掉落估价的 estPerHour，否则回退保底 perHour
function DS.DisplayPerHour(obj)
  if not obj then return 0 end
  local byAuction = not (DS.db and DS.db.settings and DS.db.settings.lootByAuction == false)
  if byAuction and (tonumber(obj.estPerHour) or 0) > 0 then
    return tonumber(obj.estPerHour) or 0
  end
  return tonumber(obj.perHour) or 0
end

DS.pendingItems = {}

function DS.ItemName(itemID)
  local id = tonumber(itemID)
  if not id then
    return "物品" .. tostring(itemID)
  end
  local info = DS.GetItemInfo(id)
  if info and info.itemLink then
    DS.pendingItems[id] = nil
    return info.itemLink
  end
  if info and info.itemName then
    DS.pendingItems[id] = nil
    return info.itemName
  end
  if type(C_Item) == "table" and type(C_Item.GetItemNameByID) == "function" then
    local ok, n = pcall(C_Item.GetItemNameByID, id)
    if ok and Text(n) and n ~= "" and n ~= tostring(id) then
      DS.pendingItems[id] = nil
      return n
    end
  end
  DS.pendingItems[id] = true
  if type(C_Item) == "table" and type(C_Item.RequestLoadItemDataByID) == "function" then
    pcall(C_Item.RequestLoadItemDataByID, id)
  end
  return "物品" .. tostring(id)
end

-- 将历史文本中的“物品12810”替换为真实物品名称（若客户端已缓存）
function DS.ResolveItemText(text)
  if type(text) ~= "string" or not text:find("物品%d+") then
    return text
  end
  return (text:gsub("物品(%d+)", function(idStr)
    local id = tonumber(idStr)
    return id and DS.ItemName(id) or ("物品" .. idStr)
  end))
end

-- 价钱是按什么算的（/chgs diag 里写给人看的）
DS.PRICE_LABEL = { manual = "手动价", sold = "成交价", posted = "挂单价", auction = "拍卖行", auctionator = "拍卖行", tsm = "TSM", ch_ah = "内置扫描", vendor = "商人", epic = "紫装", trade = "交易价" }

-- 返回当前“拾取参考”的估价来源说明，避免玩家误解
function DS.TouchAuctionSeen(nowTime)
  if not DS.db then
    return
  end
  DS.db.ahLastSeenAt = nowTime or time()
  DS.priceCache = {}
  DS.marketCache = {}
  DS.Refresh()
end

-- 检测本地拍卖行(AH)价格数据是否长时间未更新
function DS.AuctionDataStatus(now)
  now = now or time()
  local s = DS.db and DS.db.settings
  if s and s.lootByAuction == false then
    return { stale = false, disabled = true }
  end
  local staleDays = math.max(1, tonumber(s and s.ahStaleDays) or 3)
  local gph = rawget(_G, "GoldPerHour")
  local auc = rawget(_G, "Auctionator")
  local tsm = rawget(_G, "TSM_API")
  local hasBuiltin = DS.HasBuiltinAHPrices()
  local hasSource = (type(gph) == "table" and type(gph.GetNetPrice) == "function")
    or (type(auc) == "table" and type(auc.API) == "table")
    or (type(tsm) == "table" and type(tsm.GetCustomPriceValue) == "function")
    or hasBuiltin

  -- 优先读取 Auctionator 数据库的样本价格天数（若存在）
  local minAucAge = nil
  if type(auc) == "table" and type(auc.Database) == "table" and type(auc.Database.GetPriceAge) == "function" then
    for _, sampleID in ipairs({ 14047, 4338, 2589, 12363, 22449, 43016 }) do
      local ok, age = pcall(auc.Database.GetPriceAge, auc.Database, sampleID)
      if ok and type(age) == "number" and age >= 0 then
        if not minAucAge or age < minAucAge then
          minAucAge = age
        end
      end
    end
  end

  local seenAt = DS.db and (tonumber(DS.db.ahLastScanAt) or tonumber(DS.db.ahLastSeenAt)) or nil
  local seenDays = seenAt and math.floor((now - seenAt) / 86400) or nil
  -- 若两者都有，以较新的为准；若只有其一则看该项
  local effectiveDays = nil
  if seenDays and minAucAge then
    effectiveDays = math.min(seenDays, math.floor(minAucAge))
  elseif seenDays then
    effectiveDays = seenDays
  elseif minAucAge then
    effectiveDays = math.floor(minAucAge)
  end

  if hasSource and effectiveDays and effectiveDays >= staleDays then
    return { stale = true, days = effectiveDays, hasSource = true }
  end
  return { stale = false, days = effectiveDays, hasSource = hasSource }
end

function DS.PriceSourceStatus()
  if DS.db and DS.db.settings and DS.db.settings.lootByAuction == false then
    return "估价来源：已关闭拍卖行估价，仅按 NPC 商人收购价计算（不计入真实收入）"
  end
  local gph = rawget(_G, "GoldPerHour")
  if type(gph) == "table" and type(gph.GetNetPrice) == "function" then
    return "估价来源：打金计算器 / 拍卖行扫描数据（扣 5% 手续费，仅供参考）"
  end
  local auc = rawget(_G, "Auctionator")
  local tsm = rawget(_G, "TSM_API")
  if (type(auc) == "table" and type(auc.API) == "table") or (type(tsm) == "table" and type(tsm.GetCustomPriceValue) == "function") then
    return "估价来源：Auctionator / TSM 本地拍卖行扫描数据（需定期扫拍卖行，仅供参考）"
  end
  if DS.HasBuiltinAHPrices() then
    local cnt, scanAt = DS.BuiltinAHStats()
    local timeStr = scanAt and date("%m-%d %H:%M", scanAt) or "近期"
    return string.format("估价来源：CH账本内置扫描（已缓存 %d 种背包/银行物品，更新于 %s，扣 5%% 手续费）", cnt, timeStr)
  end
  return "未检测到 Auctionator / TSM 等拍卖行插件，当前仅按 NPC 商人保底价估算（可在拍卖行点「统计总价值」）"
end

-- 精简版估价来源短标签（用于悬停提示紧凑展示，避免长句刷屏）
function DS.PriceSourceBadge()
  if DS.db and DS.db.settings and DS.db.settings.lootByAuction == false then
    return "商人保底价"
  end
  local gph = rawget(_G, "GoldPerHour")
  if type(gph) == "table" and type(gph.GetNetPrice) == "function" then
    return "AH扫描价"
  end
  local auc = rawget(_G, "Auctionator")
  local tsm = rawget(_G, "TSM_API")
  if (type(auc) == "table" and type(auc.API) == "table") or (type(tsm) == "table" and type(tsm.GetCustomPriceValue) == "function") then
    return "AH扫描价"
  end
  if DS.HasBuiltinAHPrices() then
    return "内置扫价"
  end
  return "商人保底价"
end

-- 这一趟（或者记进历史的某一次）拾到的东西里最值钱的几样各值多少、按什么价算的。
-- 给 /chgs diag 用：等价物的数看着不对时，一眼能看出是哪一样东西撑起来的
-- what：“这一趟”还是“上一趟”。返回 { 一行字, ... }，什么都没拾到就是空表
function DS.LootLines(rec, what)
  local lines = {}
  if not rec then
    return lines
  end
  local loot, top, unpriced
  if rec.loot ~= nil then
    loot, top, unpriced = rec.loot, rec.items or {}, rec.unpriced or 0
  else
    loot, top, unpriced = DS.ValueItems(rec)
  end
  if (loot or 0) <= 0 and (unpriced or 0) <= 0 then
    return lines
  end
  local tail = unpriced > 0 and string.format("，还有 %d 件没有价格", unpriced) or ""
  lines[1] = string.format("%s拾取估价 %s%s，最值钱的几样：", what or "", DS.Money(loot or 0), tail)
  for i, item in ipairs(top) do
    if i > 5 then
      lines[#lines + 1] = string.format("  ……另外 %d 样", #top - 5)
      break
    end
    DS.ItemPrice(item[1]) -- 取一次价，来源就记下了
    local each = math.floor(item[3] / item[2] + 0.5)
    lines[#lines + 1] = string.format("  %s%s  %s（每个 %s，按%s）", DS.ItemName(item[1]),
      item[2] > 1 and string.format(" ×%d", item[2]) or "", DS.Money(item[3]), DS.Money(each), DS.PRICE_LABEL[DS.priceSource[item[1]]] or "估价")
  end
  return lines
end

-- 这次拾到的东西一共值多少。返回 铜币数, 最值钱的几样 { { 物品编号, 数量, 值多少 }, ... }, 没有价格的件数
function DS.ValueItems(run)
  local total, unpriced, list = 0, 0, {}
  for itemID, count in pairs(run.items or {}) do
    local price = DS.ItemPrice(itemID)
    if price then
      total = total + price * count
      list[#list + 1] = { id = itemID, n = count, v = price * count }
    else
      unpriced = unpriced + count
    end
  end
  table.sort(list, function(x, y)
    if x.v ~= y.v then
      return x.v > y.v
    end
    return x.id < y.id
  end)
  local top = {}
  for i = 1, math.min(10, #list) do
    top[i] = { list[i].id, list[i].n, math.floor(list[i].v + 0.5) }
  end
  return math.floor(total + 0.5), top, unpriced
end

-- ---------------------------------------------------------------------------
-- 首领
-- ---------------------------------------------------------------------------
-- 击杀在这个客户端的副本里数不了（战斗日志里没有敌人的死亡，UNIT_DIED 事件也不发），所以只记首领：
-- 首领单位（boss1 到 boss5）出现的时候记下时刻和名字，服务器报告打赢了（ENCOUNTER_END）算一次；
-- 首领单位死的时候有的客户端会发 UNIT_DIED（带着单位标签 boss 几），也当一条线索

-- 同一场首领战可能来两条消息：首领单位死了、服务器报告打赢了。隔着不到这么多秒的算同一场
local BOSS_MERGE = 10

-- 这趟用的几张表（旧版本的存档里正在计时的那一趟没有后两张）
local function BossTables(run)
  run.bossSeen, run.bossAt, run.bossName = run.bossSeen or {}, run.bossAt or {}, run.bossName or {}
  run.bossCombatAt, run.bossCombatMono, run.bossUnitKilled = run.bossCombatAt or {}, run.bossCombatMono or {}, run.bossUnitKilled or {}
  run.bossNames, run.bossDone, run.bossKills = run.bossNames or {}, run.bossDone or {}, run.bossKills or {}
  run.bossMinPct, run.bossHpSeen = run.bossMinPct or {}, run.bossHpSeen or {}
end

local function NowBossMono()
  if type(GetTime) == "function" then
    local ok, t = pcall(GetTime)
    if ok and tonumber(t) then
      return tonumber(t)
    end
  end
  return time()
end

-- 判断首领是否已血量归零或确认死亡（返回 "dead" / "alive" / nil），严格避开 secret 值与假死机制
local function BossHealthState(unit)
  if type(UnitIsFeignDeath) == "function" then
    local okF, fd = pcall(UnitIsFeignDeath, unit)
    if okF and DS.Usable(fd) and fd == true then
      return "alive"
    end
  end
  if type(UnitIsDead) == "function" then
    local okD, dead = pcall(UnitIsDead, unit)
    if okD and DS.Usable(dead) and dead == true then
      return "dead"
    end
  end
  if type(UnitHealth) == "function" then
    local okH, hp = pcall(UnitHealth, unit)
    if okH and DS.Usable(hp) and tonumber(hp) ~= nil then
      if tonumber(hp) <= 0 then
        return "dead"
      end
      return "alive"
    end
  end
  return nil
end

DS.MIN_BOSS_FIGHT_SECS = 10
DS.BOSS_KILL_MAX_HP_PCT = 20
DS.BOSS_DROP_WINDOW_SECS = 180
DS.BOSS_WIPE_GUARD_SECS = 6
DS.MAX_BOSS_KILLS = 500

-- 已知团本名称关键词（用于兼容历史旧数据归类“团本/五人本”）
DS.RAID_NAME_PATTERNS = {
  "熔火之心", "黑翼之巢", "奥妮克希亚", "祖尔格拉布", "安其拉", "纳克萨玛斯",
  "卡拉赞", "格鲁尔", "玛瑟里顿", "毒蛇神殿", "风暴要塞", "海加尔", "黑暗神殿", "太阳之井", "祖阿曼",
  "黑曜石", "永恒之眼", "奥杜尔", "十字军", "冰冠堡垒", "红玉圣殿", "阿尔卡冯",
  "Molten Core", "Blackwing Lair", "Onyxia", "Zul'Gurub", "Ahn'Qiraj", "Naxxramas",
  "Karazhan", "Gruul", "Magtheridon", "Serpentshrine", "Tempest Keep", "Hyjal", "Black Temple", "Sunwell",
  "Ulduar", "Icecrown", "Obsidian", "Eye of Eternity",
}

function DS.IsRaidDungeonName(name)
  if not Text(name) or name == "" then
    return false
  end
  for _, pat in ipairs(DS.RAID_NAME_PATTERNS) do
    if name:find(pat, 1, true) then
      return true
    end
  end
  return false
end

-- 记录存活期间见过的最低血量比例（%）：仅在 hp > 0 时采样，避免死亡/脱战瞬间 0 血覆盖真实最低血量
local function SampleBossHealth(run, unit, key)
  if type(UnitHealth) ~= "function" or type(UnitHealthMax) ~= "function" then
    return nil
  end
  local okH, hp = pcall(UnitHealth, unit)
  local okM, hpMax = pcall(UnitHealthMax, unit)
  if okH and okM and DS.Usable(hp) and DS.Usable(hpMax) then
    local nHp, nMax = tonumber(hp), tonumber(hpMax)
    if nHp and nMax and nMax > 0 and nHp > 0 then
      local pct = math.max(0, math.min(100, nHp * 100 / nMax))
      run.bossHpSeen[key] = true
      run.bossMinPct[key] = math.min(run.bossMinPct[key] or 100, pct)
      return pct
    end
  end
  return nil
end

-- 只有亲眼见到 Boss 存活血量确实降到阈值（<=20%）以下，才认定为真实击杀（防止高血量脱战/闪现/重置误判）
local function IsBossHpLowEnough(run, key)
  if not run or not run.bossHpSeen or not run.bossHpSeen[key] then
    return false
  end
  return (run.bossMinPct and run.bossMinPct[key] or 100) <= (DS.BOSS_KILL_MAX_HP_PCT or 20)
end

local function UnitInCombatSafe(unit)
  if type(UnitAffectingCombat) == "function" then
    local ok, inC = pcall(UnitAffectingCombat, unit)
    if ok and DS.Usable(inC) and type(inC) == "boolean" then
      return inC
    end
  end
  return nil
end

-- 这一场打了多久：优先从进战斗开始算（优先高精度单调钟），没有进战斗时间戳再回退 bossAt
local function BossFight(run, unit)
  local nowWall = time()
  local nowMono = NowBossMono()
  if unit then
    if run.bossCombatMono and run.bossCombatMono[unit] and nowMono >= run.bossCombatMono[unit] then
      return math.max(0, math.floor(nowMono - run.bossCombatMono[unit] + 0.5))
    end
    local at = (run.bossCombatAt and run.bossCombatAt[unit]) or (run.bossAt and run.bossAt[unit]) or nil
    return at and math.max(0, nowWall - at) or nil
  end
  local bestMono, bestWall
  for i = 1, 5 do
    local u = "boss" .. i
    local m = run.bossCombatMono and run.bossCombatMono[u]
    if m and nowMono >= m and (not bestMono or m < bestMono) then bestMono = m end
    local w = (run.bossCombatAt and run.bossCombatAt[u]) or (run.bossAt and run.bossAt[u])
    if w and (not bestWall or w < bestWall) then bestWall = w end
  end
  if bestMono then
    return math.max(0, math.floor(nowMono - bestMono + 0.5))
  end
  return bestWall and math.max(0, nowWall - bestWall) or nil
end

-- 这一场结束了：首领单位忘掉，下一次开打重新记
local function ForgetBosses(run)
  for i = 1, 5 do
    local unit = "boss" .. i
    run.bossSeen[unit], run.bossAt[unit], run.bossName[unit] = nil, nil, nil
    if run.bossCombatAt then run.bossCombatAt[unit] = nil end
    if run.bossCombatMono then run.bossCombatMono[unit] = nil end
    if run.bossUnitKilled then run.bossUnitKilled[unit] = nil end
    if run.bossMinPct then run.bossMinPct[unit] = nil end
    if run.bossHpSeen then run.bossHpSeen[unit] = nil end
  end
end

local function BossRecordKey(run, bossName)
  local grp = (run and run.name and DS.Group(run.name)) or "副本"
  return grp .. "::" .. tostring(bossName)
end

function DS.GetBossRecord(dungeonName, bossName)
  if not DS.db or type(DS.db.bossRecords) ~= "table" or not Text(bossName) then
    return nil
  end
  local grp = DS.Group(dungeonName or "")
  return DS.db.bossRecords[grp .. "::" .. bossName]
end

function DS.BossRecordsList(query)
  local out = {}
  local recs = DS.db and DS.db.bossRecords
  if type(recs) ~= "table" then
    return out
  end
  local q = query and DS.Trim(query):lower() or ""
  for _, r in pairs(recs) do
    if type(r) == "table" and r.boss and r.best then
      if q == "" or tostring(r.dungeon or ""):lower():find(q, 1, true) or tostring(r.boss):lower():find(q, 1, true) then
        out[#out + 1] = {
          dungeon = r.dungeon or "副本",
          boss = r.boss,
          best = tonumber(r.best) or 0,
          last = tonumber(r.last) or tonumber(r.best) or 0,
          kills = tonumber(r.kills) or 1,
          bestAt = tonumber(r.bestAt) or 0,
        }
      end
    end
  end
  table.sort(out, function(a, b)
    if a.dungeon ~= b.dungeon then return a.dungeon < b.dungeon end
    if a.best ~= b.best then return a.best < b.best end
    return a.boss < b.boss
  end)
  return out
end

local KNOWN_BOSS_NAMES = {
  -- 怒焰裂谷 / 哀嚎洞穴 / 死亡矿井 / 影牙城堡 / 黑暗深渊 / 监狱 / 诺莫瑞根
  ["奥格弗拉什"] = true, ["饥饿者塔拉加曼"] = true, ["祈求者耶戈什"] = true, ["巴扎兰"] = true,
  ["考布莱恩"] = true, ["安娜科德拉"] = true, ["克雷什"] = true, ["皮萨斯"] = true, ["瑟芬迪斯"] = true, ["永生者沃尔丹"] = true, ["吞噬者穆坦努斯"] = true,
  ["拉克佐"] = true, ["斯尼德"] = true, ["基尔尼格"] = true, ["重拳先生"] = true, ["曲奇"] = true, ["绿皮队长"] = true, ["艾德温·范克里夫"] = true,
  ["雷希戈尔"] = true, ["屠夫拉佐克劳"] = true, ["席瓦莱恩男爵"] = true, ["指挥官斯普林瓦尔"] = true, ["盲眼守卫奥杜"] = true, ["吞噬者芬鲁斯"] = true, ["狼王南杜斯"] = true, ["大法师阿鲁高"] = true,
  ["加摩拉"] = true, ["萨利·麦奎尔"] = true, ["格里哈斯特"] = true, ["洛吉斯"] = true, ["阿奎尼斯男爵"] = true, ["梦游者克尔里斯"] = true, ["阿库麦尔"] = true,
  ["迪菲亚囚犯"] = false, ["塔格尔"] = true, ["卡姆·深怒"] = true, ["哈姆霍克"] = true, ["巴基尔·斯瑞德"] = true, ["迪克斯特·瓦德"] = true,
  ["粘性辐射尘"] = true, ["格鲁比斯"] = true, ["电刑器6000型"] = true, ["群体打击者9-60"] = true, ["麦克尼尔·瑟玛普拉格"] = true,
  -- 剃刀沼泽 / 剃刀高地 / 血色修道院 / 奥达曼 / 祖尔法拉克 / 玛拉顿 / 沉没的神庙
  ["鲁古格"] = true, ["亡语者贾格巴"] = true, ["阿格姆"] = true, ["主宰拉姆塔斯"] = true, ["卡尔加·刺肋"] = true,
  ["图特卡什"] = true, ["火眼莫德雷斯"] = true, ["暴食者"] = true, ["鲁特维尔·翻腾者"] = true, ["寒冰之王亚门纳尔"] = true,
  ["审讯员韦沙斯"] = true, ["血法师萨尔诺斯"] = true, ["驯犬者洛克希"] = true, ["奥法师杜安"] = true, ["赫洛德"] = true, ["血色指挥官莫格莱尼"] = true, ["大检察官怀特迈恩"] = true,
  ["鲁维罗什"] = true, ["艾隆纳亚"] = true, ["黑曜石哨兵"] = true, ["远古石卫士"] = true, ["加加恩·火锤"] = true, ["格瑞姆洛克"] = true, ["阿扎达斯"] = true,
  ["安图苏尔"] = true, ["殉教者塞卡"] = true, ["水占师维蕾萨"] = true, ["加兹瑞拉"] = true, ["巫医祖穆拉恩"] = true, ["耐克鲁姆"] = true, ["暗影祭司塞瑟斯"] = true, ["乌克兹·沙顶"] = true,
  ["诺克赛恩"] = true, ["锐刺鞭笞者"] = true, ["维利塔恩"] = true, ["被诅咒的塞雷布拉斯"] = true, ["兰斯利德"] = true, ["工匠吉兹洛克"] = true, ["洛特格里普"] = true, ["瑟莱德丝公主"] = true,
  ["预言者迦玛兰"] = true, ["可悲的奥戈姆"] = true, ["哈卡的化身"] = true, ["摩弗拉斯"] = true, ["德拉维沃尔"] = true, ["哈札斯"] = true, ["蕾尔塔"] = true, ["伊兰尼库斯的阴影"] = true,
  -- 黑石深渊 / 黑石塔 / 厄运之槌 / 通灵学院 / 斯坦索姆
  ["洛考尔"] = true, ["贝尔加"] = true, ["审讯官格斯塔恩"] = true, ["驯犬者格雷布玛尔"] = true, ["高阶审讯官格斯塔恩"] = true,
  ["控火师罗格雷恩"] = true, ["弗诺斯·达克维尔"] = true, ["伊森迪奥斯"] = true, ["安格弗将军"] = true, ["傀儡统帅阿格曼奇"] = true, ["霍尔雷·黑须"] = true, ["普拉格"] = true, ["雷布里·斯库比格特"] = true, ["弗莱拉斯大使"] = true, ["玛格姆斯"] = true, ["达格兰·索瑞森大帝"] = true,
  ["欧莫克大王"] = true, ["指挥官沃恩"] = true, ["烟网蛛后"] = true, ["乌洛克"] = true, ["军需官兹格雷斯"] = true, ["哈雷肯"] = true, ["奴役者基兹鲁尔"] = true, ["维姆萨拉克"] = true,
  ["烈焰卫士艾博希尔"] = true, ["索拉卡·火冠"] = true, ["大酋长雷德·黑手"] = true, ["比斯巨兽"] = true, ["达基萨斯将军"] = true, ["杰德"] = true,
  ["海多斯博恩"] = true, ["蕾瑟塔蒂丝"] = true, ["奥兹恩"] = true, ["瑟雷姆·刺蹄"] = true, ["卡雷迪斯镇长"] = true, ["伊琳娜·暗木"] = true, ["特迪斯·扭木"] = true, ["伊莫塔尔"] = true, ["托塞德林王子"] = true,
  ["卫兵摩尔达"] = true, ["卫兵芬古斯"] = true, ["卫兵斯里基克"] = true, ["践踏者克雷格"] = true, ["克罗卡斯"] = true, ["戈多克大王"] = true,
  ["传令官基尔图诺斯"] = true, ["詹迪斯·巴罗夫"] = true, ["血骨傀儡"] = true, ["马杜克·布莱克波尔"] = true, ["维克图斯"] = true, ["莱斯·霜语"] = true, ["讲师玛丽希亚"] = true,
  ["瑟尔林·卡斯迪诺夫教授"] = true, ["博学者普克尔特"] = true, ["拉文尼亚"] = true, ["阿雷克斯·巴罗夫领主"] = true, ["黑暗院长加丁"] = true,
  ["艾兹拉·格里姆"] = true, ["残忍的提米"] = true, ["狂热的玛洛尔"] = true, ["巴瑟拉斯镇长"] = true,
  ["弗雷斯特恩"] = true, ["不可宽恕者"] = true, ["悲惨的提米"] = true, ["炮手威利"] = true, ["档案管理员加尔福特"] = true, ["巴纳扎尔"] = true, ["安娜丝塔丽男爵夫人"] = true, ["奈鲁布恩坎"] = true, ["苍白的玛勒基"] = true, ["治安官巴瑟拉斯"] = true, ["吞咽者拉姆斯登"] = true, ["瑞文戴尔男爵"] = true,
  -- 经典团本：熔火之心 / 奥妮克希亚 / 黑翼之巢 / 祖尔格拉布 / 安其拉废墟 / 安其拉神殿 / 纳克萨玛斯
  ["鲁西弗隆"] = true, ["玛格曼达"] = true, ["基赫纳斯"] = true, ["加尔"] = true, ["迦顿男爵"] = true, ["沙斯拉尔"] = true, ["萨弗隆先驱者"] = true, ["焚化者古雷曼格"] = true, ["管理者埃克索图斯"] = true, ["拉格纳罗斯"] = true,
  ["奥妮克希亚"] = true,
  ["狂野的拉佐格尔"] = true, ["堕落的瓦拉斯塔兹"] = true, ["勒什雷尔"] = true, ["费尔默"] = true, ["埃博诺克"] = true, ["弗莱格尔"] = true, ["克洛玛古斯"] = true, ["奈法利安"] = true,
  ["高阶祭司耶克里克"] = true, ["高阶祭司温诺希斯"] = true, ["高阶祭司玛尔里"] = true, ["血领主曼多基尔"] = true, ["加兹兰卡"] = true, ["高阶祭司塞卡尔"] = true, ["高阶祭司娅尔罗"] = true, ["妖术师金度"] = true, ["哈卡"] = true,
  ["库林纳克斯"] = true, ["拉贾克斯将军"] = true, ["莫阿姆"] = true, ["吞咽者布鲁"] = true, ["狩猎者阿亚米斯"] = true, ["无疤者奥斯里安"] = true,
  ["预言者斯克拉姆"] = true, ["沙尔图拉"] = true, ["顽强的范克瑞斯"] = true, ["维希度斯"] = true, ["哈霍兰公主"] = true, ["奥罗"] = true, ["克苏恩"] = true,
  ["阿努布雷坎"] = true, ["黑女巫法琳娜"] = true, ["迈克斯纳"] = true, ["瘟疫使者诺斯"] = true, ["肮脏的希尔盖"] = true, ["洛欧塞布"] = true,
  ["教官拉苏维奥斯"] = true, ["收割者戈提克"] = true, ["帕奇维克"] = true, ["格罗布鲁斯"] = true, ["格拉斯"] = true, ["塔迪乌斯"] = true, ["萨菲隆"] = true, ["克尔苏加德"] = true,
}

local function RecordBossKillTime(run, name, fight, now)
  if not Text(name) or name == "" or name == "首领" or not fight or fight < (DS.MIN_BOSS_FIGHT_SECS or 10) then
    return false, nil, false
  end
  DS.db = DS.db or {}
  DS.db.bossRecords = DS.db.bossRecords or {}
  local key = BossRecordKey(run, name)
  local prev = DS.db.bossRecords[key]
  local isRecord = false
  local oldBest = prev and tonumber(prev.best) or nil

  if not prev then
    DS.db.bossRecords[key] = {
      dungeon = (run and run.name and DS.Group(run.name)) or "副本",
      boss = name,
      best = fight,
      last = fight,
      kills = 1,
      bestAt = now,
    }
    return false, nil, true
  end

  prev.last = fight
  prev.kills = (tonumber(prev.kills) or 0) + 1
  if oldBest and fight < oldBest then
    isRecord = true
    prev.best = fight
    prev.bestAt = now
  end
  return isRecord, oldBest, false
end

local function AnnounceBossRecord(dispName, fight, isRec, oldBest, isFirst)
  if isRec and oldBest and fight then
    local msg = string.format("★ 恭喜！刷新首领纪录！%s：%s（原纪录 %s，快了 %s）",
      dispName, DS.Clock(fight), DS.Clock(oldBest), DS.Clock(oldBest - fight))
    DS.Print("|cffffd100" .. msg .. "|r")
    if DS.db and DS.db.settings and DS.db.settings.soundAlert ~= false and type(PlaySound) == "function" then
      local kit = (type(SOUNDKIT) == "table" and (SOUNDKIT.RAID_WARNING or SOUNDKIT.IG_MAINMENU_OPEN)) or 8959
      pcall(PlaySound, kit)
    end
    local rwf = rawget(_G, "RaidWarningFrame")
    local addMsg = rawget(_G, "RaidNotice_AddMessage")
    if rwf and type(addMsg) == "function" then
      pcall(addMsg, rwf, msg, { r = 1, g = 0.82, b = 0.15 })
    end
  elseif isFirst and fight then
    DS.Print(string.format("%s 已建立首个最佳击杀纪录：%s", dispName, DS.Clock(fight)))
  elseif oldBest and fight then
    DS.Print(string.format("%s 当前最快纪录：%s", dispName, DS.Clock(oldBest)))
  end
end

-- 记一次首领击杀。按名字认首领。不知道名字的那条（只有单位标签）在 bossNames 里先记成“首领”，
-- 等知道名字的那条来了再补上
function DS.AttachBossDrop(run, itemID, qty, link, nowTime, looter, isRaidOther, fromCorpseOrRoll)
  if not run or not itemID or not qty or qty <= 0 then
    return
  end
  local entry = run.lastBossKillEntry
  local killAt = run.lastBossKillAt
  if not entry or not killAt or (nowTime - killAt) > (DS.BOSS_DROP_WINDOW_SECS or 180) then
    return
  end
  local name, itemLink, quality
  if C_Item and type(C_Item.GetItemInfo) == "function" then
    local ok, n, l, q = pcall(C_Item.GetItemInfo, link or itemID)
    if ok then name, itemLink, quality = n, l, q end
  elseif type(GetItemInfo) == "function" then
    local ok, n, l, q = pcall(GetItemInfo, link or itemID)
    if ok then name, itemLink, quality = n, l, q end
  end
  -- 过滤纯灰色垃圾（quality == 0）；团本非本人拾取或摸尸预览过滤白装杂物（仅记绿/蓝/紫/橙及以上）
  if quality == 0 then
    return
  end
  if (isRaidOther or (fromCorpseOrRoll and run.type == "raid")) and quality ~= nil and quality < 2 then
    return
  end
  entry.drops = entry.drops or {}
  for _, d in ipairs(entry.drops) do
    if d.id == itemID then
      -- 如果该物品之前已通过摸尸体/Roll点预记录且尚未归属拾取者，实际分配到人时补全拾取者而不重复翻倍数量
      if not fromCorpseOrRoll and d.pendingAssign then
        d.pendingAssign = nil
        if looter and looter ~= "" then d.looter = looter end
        if not d.link and (link or itemLink) then d.link = link or itemLink end
        if not d.quality and quality then d.quality = quality end
        DS.Refresh()
        return
      end
      -- 如果再次摸同一个尸体/Roll点，不重复累加
      if fromCorpseOrRoll and d.pendingAssign then
        return
      end
      d.qty = (d.qty or 1) + qty
      if looter and looter ~= "" and not d.looter then d.looter = looter end
      if not d.link and (link or itemLink) then d.link = link or itemLink end
      DS.Refresh()
      return
    end
  end
  entry.drops[#entry.drops + 1] = {
    id = itemID,
    link = link or itemLink,
    name = name or (DS.ItemName and DS.ItemName(itemID)) or ("物品#" .. tostring(itemID)),
    qty = qty,
    quality = quality,
    looter = (looter and looter ~= "") and looter or nil,
    pendingAssign = fromCorpseOrRoll and true or nil,
  }
  DS.Refresh()
end

-- 摸尸体/打开拾取窗时记录 Boss 掉落（即使本人未获得拾取权或未分到装备也能完整记录）
function DS.OnLootOpened()
  if DS.CaptureFarmMob then
    DS.CaptureFarmMob("target")
    DS.CaptureFarmMob("mouseover")
  end
  if DS.OnDropWatchLootOpened then
    DS.OnDropWatchLootOpened()
  end
  local run = DS.data and DS.data.current
  if not run or not run.inside or not run.lastBossKillEntry or not run.lastBossKillAt then
    return
  end
  local nowTime = time()
  if (nowTime - run.lastBossKillAt) > (DS.BOSS_DROP_WINDOW_SECS or 180) then
    return
  end
  if type(GetNumLootItems) ~= "function" then
    return
  end
  local okN, numSlots = pcall(GetNumLootItems)
  if not okN or not tonumber(numSlots) or numSlots <= 0 then
    return
  end
  run.bossSeenLootSlots = run.bossSeenLootSlots or {}
  local targetGuid = ""
  if type(UnitGUID) == "function" then
    local okG, g = pcall(UnitGUID, "target")
    if okG and DS.Usable(g) and type(g) == "string" then
      targetGuid = g
    end
  end
  for slot = 1, numSlots do
    local okL, link = pcall(GetLootSlotLink, slot)
    if okL and Text(link) then
      local itemID = tonumber(link:match("|Hitem:(%-?%d+)"))
      if itemID then
        local qty, quality = 1, nil
        if type(GetLootSlotInfo) == "function" then
          local okI, _, _, lQty, _, lQual = pcall(GetLootSlotInfo, slot)
          if okI then
            if tonumber(lQty) and tonumber(lQty) > 0 then qty = tonumber(lQty) end
            if tonumber(lQual) then quality = tonumber(lQual) end
          end
        end
        local srcGuid = targetGuid
        if type(GetLootSourceInfo) == "function" then
          local okS, sGuid = pcall(GetLootSourceInfo, slot)
          if okS and DS.Usable(sGuid) and type(sGuid) == "string" and sGuid ~= "" then
            srcGuid = sGuid
          end
        end
        local dedupKey = tostring(run.lastBossKillAt) .. ":" .. srcGuid .. ":" .. tostring(itemID)
        if not run.bossSeenLootSlots[dedupKey] then
          run.bossSeenLootSlots[dedupKey] = true
          if quality == nil or quality >= (run.type == "raid" and 2 or 1) then
            DS.AttachBossDrop(run, itemID, qty, link, nowTime, nil, false, true)
          end
        end
      end
    end
  end
end

-- 队伍/团队弹 Roll 点框时自动记录 Boss 掉落（无需本人赢取）
function DS.OnStartLootRoll(rollID)
  local run = DS.data and DS.data.current
  if not run or not run.inside or not run.lastBossKillEntry or not run.lastBossKillAt then
    return
  end
  local nowTime = time()
  if (nowTime - run.lastBossKillAt) > (DS.BOSS_DROP_WINDOW_SECS or 180) then
    return
  end
  if not DS.Usable(rollID) or type(GetLootRollItemLink) ~= "function" then
    return
  end
  run.bossSeenRolls = run.bossSeenRolls or {}
  if run.bossSeenRolls[rollID] then
    return
  end
  local okL, link = pcall(GetLootRollItemLink, rollID)
  if not okL or not Text(link) then
    return
  end
  local itemID = tonumber(link:match("|Hitem:(%-?%d+)"))
  if not itemID then
    return
  end
  local qty, quality = 1, nil
  if type(GetLootRollItemInfo) == "function" then
    local okI, _, _, count, qual = pcall(GetLootRollItemInfo, rollID)
    if okI then
      if tonumber(count) and tonumber(count) > 0 then qty = tonumber(count) end
      if tonumber(qual) then quality = tonumber(qual) end
    end
  end
  run.bossSeenRolls[rollID] = true
  if quality == nil or quality >= (run.type == "raid" and 2 or 1) then
    DS.AttachBossDrop(run, itemID, qty, link, nowTime, nil, false, true)
  end
end

function DS.BossKillList(allChars)
  local list = {}
  local seen = {}
  local totalDrops = 0
  local minSecs = DS.MIN_BOSS_FIGHT_SECS or 10
  local function CollectChar(charData, charLabel)
    if type(charData) ~= "table" then return end
    for _, e in ipairs(charData.bossKillLog or {}) do
      if type(e) == "table" and (tonumber(e.secs) or 0) >= minSecs then
        local key = tostring(e.at or 0) .. "::" .. tostring(e.boss or "") .. "::" .. tostring(charLabel or "")
        seen[key] = true
        local dCount = type(e.drops) == "table" and #e.drops or 0
        totalDrops = totalDrops + dCount
        local iType = e.instanceType or (DS.IsRaidDungeonName(e.dungeon) and "raid" or "party")
        list[#list + 1] = {
          at = e.at or 0,
          dungeon = e.dungeon or "副本",
          boss = e.boss or "首领",
          secs = e.secs or 0,
          isRecord = e.isRecord == true,
          best = e.best,
          drops = e.drops or {},
          instanceType = iType,
          char = charLabel,
          raw = e,
        }
      end
    end
    -- 兼容回溯历史副本记录中的有效 Boss 击杀（>=10秒）
    for _, r in ipairs(charData.runs or {}) do
      if type(r) == "table" and type(r.bossKills) == "table" then
        local rType = r.type or (DS.IsRaidDungeonName(r.name) and "raid" or "party")
        for _, bk in ipairs(r.bossKills) do
          if type(bk) == "table" and (tonumber(bk.secs) or 0) >= minSecs then
            local key = tostring(bk.at or 0) .. "::" .. tostring(bk.name or "") .. "::" .. tostring(charLabel or "")
            if not seen[key] then
              seen[key] = true
              list[#list + 1] = {
                at = bk.at or r.at or 0,
                dungeon = r.name or "副本",
                boss = bk.name or "首领",
                secs = bk.secs or 0,
                isRecord = bk.isRecord == true,
                best = nil,
                drops = bk.drops or {},
                instanceType = rType,
                char = charLabel,
                raw = bk,
                parentRun = r,
              }
            end
          end
        end
      end
    end
  end
  if allChars and DS.db and type(DS.db.chars) == "table" then
    for k, cd in pairs(DS.db.chars) do
      local shortName = DS.DisplayCharName(k)
      CollectChar(cd, shortName)
    end
  elseif DS.data then
    CollectChar(DS.data, nil)
  end
  table.sort(list, function(a, b) return (a.at or 0) > (b.at or 0) end)
  return list, #list, totalDrops
end

function DS.DeleteBossKill(entry)
  if not entry then return false end
  local raw = entry.raw or entry
  local list = DS.data and DS.data.bossKillLog
  if type(list) == "table" then
    for i = #list, 1, -1 do
      if list[i] == raw then
        if DS.RecordTombstone then DS.RecordTombstone("bossKill", raw, DS.key) end
        table.remove(list, i)
        DS.Refresh()
        return true
      end
    end
  end
  if entry.parentRun and type(entry.parentRun.bossKills) == "table" then
    local bks = entry.parentRun.bossKills
    for i = #bks, 1, -1 do
      if bks[i] == raw then
        table.remove(bks, i)
        DS.Refresh()
        return true
      end
    end
  end
  return false
end

local function NoteBossKill(run, name, fight)
  -- 低于 10 秒的击杀一律视为无效（常见于脱战、隐身、重置），绝不记录、不播报、不刷新纪录
  if not fight or fight < (DS.MIN_BOSS_FIGHT_SECS or 10) then
    return
  end
  local named = Text(name) and name ~= ""
  -- 若处于续接（reopen）状态，却真实击杀了上一趟已死过的首领：100% 是新 CD，先无损拆出新趟再继续记本次击杀
  if named and run.reopenSnap and type(run.reopenSnap.prevBossDone) == "table" and run.reopenSnap.prevBossDone[name] then
    DS.SplitReopenedRun(run, name)
  end
  if named and run.bossDone[name] then
    return
  end
  local now = time()
  local lastNamed = run.lastName ~= nil
  if run.lastBossAt and now - run.lastBossAt <= BOSS_MERGE then
    -- 10 秒内刚记过一场。只有一条知道名字、另一条不知道：说的是同一场（首领单位死了 + 服务器报告打赢了）。
    -- 这一条知道名字、上一条不知道：把名字补上。两条都知道名字、名字又不一样：那是真的连着打了两个，照记
    if named ~= lastNamed then
      if named then
        run.bossNames[#run.bossNames] = name
        run.lastName, run.bossDone[name] = name, true
        local lastKill = run.bossKills and run.bossKills[#run.bossKills]
        if lastKill and lastKill.name == "首领" then
          local useFight = lastKill.secs or fight
          lastKill.name = name
          local isRec, oldBest, isFirst = RecordBossKillTime(run, name, useFight, now)
          lastKill.isRecord = isRec
          if run.lastBossKillEntry and run.lastBossKillEntry.boss == "首领" then
            run.lastBossKillEntry.boss = name
            run.lastBossKillEntry.isRecord = isRec
            local br = DS.GetBossRecord(run.name, name)
            run.lastBossKillEntry.best = br and br.best or useFight
          end
          AnnounceBossRecord(name, useFight, isRec, oldBest, isFirst)
        end
      end
      return
    end
    if not named then
      return
    end
  end
  run.bosses = run.bosses + 1
  local dispName = named and name or "首领"
  run.bossNames[#run.bossNames + 1] = dispName
  if named then
    run.bossDone[name] = true
  end
  run.lastName, run.lastBossAt = named and name or nil, now

  local isRec, oldBest, isFirst = false, nil, false
  if named and fight then
    isRec, oldBest, isFirst = RecordBossKillTime(run, name, fight, now)
  end
  local recObj = named and DS.GetBossRecord(run.name, name) or nil
  local bestSecs = (recObj and tonumber(recObj.best)) or fight
  local drops = {}
  run.bossKills = run.bossKills or {}
  run.bossKills[#run.bossKills + 1] = {
    name = dispName,
    secs = fight,
    at = now,
    isRecord = isRec,
    drops = drops,
  }
  if DS.data then
    DS.data.bossKillLog = DS.data.bossKillLog or {}
    local logEntry = {
      at = now,
      dungeon = run.name or "副本",
      boss = dispName,
      secs = fight,
      isRecord = isRec,
      best = bestSecs,
      drops = drops,
      instanceType = run.type or (DS.IsRaidDungeonName(run.name) and "raid" or "party"),
    }
    DS.data.bossKillLog[#DS.data.bossKillLog + 1] = logEntry
    while #DS.data.bossKillLog > (DS.MAX_BOSS_KILLS or 500) do
      table.remove(DS.data.bossKillLog, 1)
    end
    run.lastBossKillEntry = logEntry
    run.lastBossKillAt = now
  end

  DS.Print("击杀首领：" .. dispName .. (fight and string.format("（用了 %s）", DS.Clock(fight)) or ""))
  if named and fight then
    AnnounceBossRecord(dispName, fight, isRec, oldBest, isFirst)
  end
  DS.Refresh()
end

-- 判断是否刚刚灭团/重置（防止灭团脱战瞬间触发任何兜底误判）
local function InWipeGuard(run)
  return run and run.lastWipeAt and (time() - run.lastWipeAt) <= (DS.BOSS_WIPE_GUARD_SECS or 6)
end

-- 安全读取单位明确死亡状态（区分“真实死亡”与“消失/切阶段导致的 nil”）
local function IsUnitExplicitlyDead(unit)
  if type(UnitIsFeignDeath) == "function" then
    local okF, fd = pcall(UnitIsFeignDeath, unit)
    if okF and DS.Usable(fd) and fd == true then return false end
  end
  if type(UnitIsDead) == "function" then
    local okD, dead = pcall(UnitIsDead, unit)
    if okD and DS.Usable(dead) and dead == true then return true end
  end
  return false
end

-- 注意：无限服 / 12.0 客户端已将 COMBAT_LOG_EVENT_UNFILTERED 设为暴雪 UI 专用，禁止注册或调用 CombatLogGetCurrentEventInfo。
-- 首领击杀完全依赖权威事件 ENCOUNTER_START / ENCOUNTER_END（校验 arg5 success==1）+ UNIT_DIED + 血条/明确死亡校验。

-- UNIT_DIED：一个单位死了。若当前有权威 ENCOUNTER_START 则交由 ENCOUNTER_END 结算；否则要求明确死亡 + 低血量 + >= 10s
function DS.OnUnitDied(tag, guid)
  local run = DS.data and DS.data.current
  if not run or not run.inside then
    return
  end
  if (run.encounterStart and run.encounterStart.active) or InWipeGuard(run) then
    return
  end
  local unit = Text(tag) and tag:match("^boss%d+$") or nil
  if not unit then
    return
  end
  local started = (run.bossCombatAt and run.bossCombatAt[unit]) or (run.bossAt and run.bossAt[unit])
  if not started then
    return
  end
  BossTables(run)
  local hpState = BossHealthState(unit)
  -- 必须明确是 dead，不能接受 nil（Boss 消失/脱战时 hpState 为 nil）
  if hpState ~= "dead" or not IsUnitExplicitlyDead(unit) then
    return
  end
  if not IsBossHpLowEnough(run, unit) then
    return
  end
  local fight = BossFight(run, unit)
  if not fight or fight < (DS.MIN_BOSS_FIGHT_SECS or 10) then
    return
  end
  if run.bossUnitKilled[unit] then
    return
  end
  run.bossUnitKilled[unit] = true
  NoteBossKill(run, run.bossName and run.bossName[unit] or nil, fight)
end

-- 首领在客户端里是 boss1 到 boss5 这几个单位。只从真正进战斗起算开战时间；有 ENCOUNTER_START 时交由 ENCOUNTER_END 结算
function DS.ScanBosses()
  local run = DS.data and DS.data.current
  if not run or not run.inside then
    return
  end
  BossTables(run)
  local hasEncounter = run.encounterStart and run.encounterStart.active
  for i = 1, 5 do
    local unit = "boss" .. i
    local ok, exists = pcall(UnitExists, unit)
    if not ok or not DS.Usable(exists) then
      exists = false
    end
    if exists then
      local okN, name = pcall(UnitName, unit)
      if okN and Text(name) and name ~= "" then
        run.bossName[unit] = name
      end
      local hpState = BossHealthState(unit)
      if hpState == "dead" then
        -- 有权威 ENCOUNTER_START 时不靠血条轮询提前结算，避免多目标/切阶段误判
        if not hasEncounter and not InWipeGuard(run) and IsUnitExplicitlyDead(unit)
          and (run.bossCombatAt[unit] or run.bossAt[unit]) and not run.bossUnitKilled[unit] then
          local fight = BossFight(run, unit)
          if fight and fight >= (DS.MIN_BOSS_FIGHT_SECS or 10) and IsBossHpLowEnough(run, unit) then
            run.bossUnitKilled[unit] = true
            NoteBossKill(run, run.bossName and run.bossName[unit] or nil, fight)
          end
        end
      else
        SampleBossHealth(run, unit, unit)
        if run.reopenSnap and Text(name) and name ~= "" and type(run.reopenSnap.prevBossDone) == "table" and run.reopenSnap.prevBossDone[name] then
          local maxHP = type(UnitHealthMax) == "function" and select(2, pcall(UnitHealthMax, unit)) or nil
          local curHP = type(UnitHealth) == "function" and select(2, pcall(UnitHealth, unit)) or nil
          if DS.Usable(maxHP) and DS.Usable(curHP) and tonumber(maxHP) and tonumber(curHP) and maxHP > 0 and (curHP / maxHP) >= 0.90 then
            DS.SplitReopenedRun(run, name)
          end
        end
        local inCombat = UnitInCombatSafe(unit)
        if inCombat == false then
          -- 明确未进战斗（开怪前或拉脱重置）：清掉开战计时，绝不误计
          run.bossCombatAt[unit] = nil
          run.bossCombatMono[unit] = nil
          run.bossUnitKilled[unit] = nil
          run.bossSeen[unit] = nil
          run.bossAt[unit] = nil
          run.bossMinPct[unit] = nil
          run.bossHpSeen[unit] = nil
        else
          -- 明确进战斗(true)，或客户端不支持/secret(nil)时兜底记录
          if not run.bossSeen[unit] then
            run.bossSeen[unit] = true
            run.bossAt[unit] = time()
          end
          if not run.bossCombatAt[unit] then
            run.bossCombatAt[unit] = time()
            run.bossCombatMono[unit] = NowBossMono()
          end
        end
      end
    else
      -- 这个位置上没有首领了（脱战消失、灭团回位、切阶段）：绝对不按击杀结算，直接清除等待下次开战
      run.bossSeen[unit], run.bossAt[unit], run.bossName[unit] = nil, nil, nil
      run.bossCombatAt[unit], run.bossCombatMono[unit], run.bossUnitKilled[unit] = nil, nil, nil
      run.bossMinPct[unit], run.bossHpSeen[unit] = nil, nil
    end
  end
end

-- 服务器权威事件：首领战开始（DBM 同款高精度开战计时基准）
function DS.OnEncounterStart(encounterID, name)
  local run = DS.data and DS.data.current
  if not run or not run.inside then
    return
  end
  BossTables(run)
  if Text(name) and name ~= "" and run.reopenSnap and type(run.reopenSnap.prevBossDone) == "table" and run.reopenSnap.prevBossDone[name] then
    DS.SplitReopenedRun(run, name)
  end
  run.encounterStart = {
    id = DS.Usable(encounterID) and tonumber(encounterID) or nil,
    name = Text(name) and name or nil,
    at = time(),
    mono = NowBossMono(),
    active = true,
  }
end

-- 玩家进/出战斗与目标切换时兜底捕捉 5 人本无 boss1..5 框体的首领
local function IsWorldBossTarget(unit, name)
  if type(UnitExists) ~= "function" then
    return false
  end
  local okE, exists = pcall(UnitExists, unit)
  if not okE or not DS.Usable(exists) or exists ~= true then
    return false
  end
  if type(UnitIsPlayer) == "function" then
    local okP, isP = pcall(UnitIsPlayer, unit)
    if okP and DS.Usable(isP) and isP == true then
      return false
    end
  end
  if type(UnitIsEnemy) == "function" then
    local okEn, isEn = pcall(UnitIsEnemy, "player", unit)
    if okEn and DS.Usable(isEn) and isEn ~= true then
      return false
    end
  end
  if type(UnitClassification) == "function" then
    local okC, cls = pcall(UnitClassification, unit)
    if okC and DS.Usable(cls) and cls == "worldboss" then
      return true
    end
  end
  if type(UnitLevel) == "function" then
    local okL, lvl = pcall(UnitLevel, unit)
    if okL and DS.Usable(lvl) and tonumber(lvl) == -1 then
      return true
    end
  end
  return Text(name) and KNOWN_BOSS_NAMES[name] == true or false
end

function DS.ScanTargetBoss()
  local run = DS.data and DS.data.current
  if not run or not run.inside then
    return
  end
  BossTables(run)
  if type(UnitName) ~= "function" then
    return
  end
  local okN, name = pcall(UnitName, "target")
  if not okN or not Text(name) or name == "" then
    return
  end
  if not IsWorldBossTarget("target", name) then
    return
  end
  run.targetBossStart = run.targetBossStart or {}
  local tKey = "t:" .. name
  local hpState = BossHealthState("target")
  if hpState == "dead" then
    -- 有权威 ENCOUNTER_START 或处于灭团保护期时，绝不通过目标扫描结算
    if (run.encounterStart and run.encounterStart.active) or InWipeGuard(run) then
      return
    end
    local rec = run.targetBossStart[name]
    if rec and not run.bossDone[name] and IsUnitExplicitlyDead("target") then
      local nowMono = NowBossMono()
      local fight
      if rec.mono and nowMono >= rec.mono then
        fight = math.max(0, math.floor(nowMono - rec.mono + 0.5))
      else
        fight = math.max(0, time() - (rec.at or time()))
      end
      -- 必须同时满足：明确死亡 + 战斗时长 >= 10 秒 + 曾亲眼观测到 Boss 存活血量降到 <= 20%
      if fight >= (DS.MIN_BOSS_FIGHT_SECS or 10) and IsBossHpLowEnough(run, tKey) then
        run.targetBossStart[name] = nil
        run.bossMinPct[tKey], run.bossHpSeen[tKey] = nil, nil
        NoteBossKill(run, name, fight)
      else
        run.targetBossStart[name] = nil
      end
    end
    return
  end
  SampleBossHealth(run, "target", tKey)
  -- 若处于续接（reopen）状态，在副本内看到上一趟已真实死亡的首领仍以 >=90% 血量存活敌对出现：100% 是新 CD！
  if hpState ~= "dead" and run.reopenSnap and type(run.reopenSnap.prevBossDone) == "table" and run.reopenSnap.prevBossDone[name] then
    local maxHP = type(UnitHealthMax) == "function" and select(2, pcall(UnitHealthMax, "target")) or nil
    local curHP = type(UnitHealth) == "function" and select(2, pcall(UnitHealth, "target")) or nil
    if DS.Usable(maxHP) and DS.Usable(curHP) and tonumber(maxHP) and tonumber(curHP) and maxHP > 0 and (curHP / maxHP) >= 0.90 then
      DS.SplitReopenedRun(run, name)
    end
  end
  local playerCombat = UnitInCombatSafe("player") == true
  local targetCombat = UnitInCombatSafe("target")
  if (playerCombat or targetCombat == true) and targetCombat ~= false then
    if not run.targetBossStart[name] then
      run.targetBossStart[name] = {
        at = run.playerCombatAt or time(),
        mono = run.playerCombatMono or NowBossMono(),
      }
    end
  end
end

function DS.OnPlayerCombatStart()
  local run = DS.data and DS.data.current
  if not run or not run.inside then
    return
  end
  run.playerCombatAt = time()
  run.playerCombatMono = NowBossMono()
  DS.ScanBosses()
  DS.ScanTargetBoss()
end

function DS.OnPlayerCombatEnd()
  local run = DS.data and DS.data.current
  if run and run.inside then
    DS.ScanTargetBoss()
    run.playerCombatAt = nil
    run.playerCombatMono = nil
    run.targetBossStart = nil
  end
  if DS.OnDropWatchTarget then
    DS.OnDropWatchTarget()
  end
end

-- 服务器权威事件：首领战结束（参数顺序为 encounterID, encounterName, difficultyID, groupSize, success）
-- 只有 success == 1（或 true）才是真实击杀；success == 0 代表灭团/脱战/重置，严格清零不计击杀！
function DS.OnEncounterEnd(encounterID, name, success)
  local run = DS.data and DS.data.current
  if not run or not run.inside then
    return
  end
  BossTables(run)
  local isWin = DS.Usable(success) and (success == 1 or success == true)
  if not isWin then
    -- 灭团 / 拉脱 / 重置：标记灭团保护窗口并彻底重置所有 Boss 计时，绝不误记击杀
    run.lastWipeAt = time()
    run.encounterStart = nil
    run.targetBossStart = nil
    ForgetBosses(run)
    return
  end
  -- DBM 优先级：优先用服务器 ENCOUNTER_START -> ENCOUNTER_END 的高精度单调钟差值
  local fight
  local nowMono = NowBossMono()
  if run.encounterStart then
    if run.encounterStart.mono and nowMono >= run.encounterStart.mono then
      fight = math.max(0, math.floor(nowMono - run.encounterStart.mono + 0.5))
    elseif run.encounterStart.at then
      fight = math.max(0, time() - run.encounterStart.at)
    end
  end
  if not fight then
    fight = BossFight(run, nil)
  end
  run.encounterStart = nil
  run.targetBossStart = nil
  NoteBossKill(run, name, fight)
  ForgetBosses(run)
end

-- ---------------------------------------------------------------------------
-- 爆本提示
-- ---------------------------------------------------------------------------

local BLOCK_WORDS = {
  "instances recently", "too many instances",
  "进入副本次数", "进入副本的次数", "短时间内进入副本",
  "副本过多", "副本過多", "进入副本过多",
}
local lastBlocked = 0

function DS.IsBlockedMessage(text)
  -- 消息内容有时是 secret：不碰
  if not Text(text) or text == "" then
    return false
  end
  for _, gname in ipairs({ "ERR_TOO_MANY_INSTANCES", "TRANSFER_ABORT_TOO_MANY_INSTANCES", "ERR_INSTANCE_LIMIT" }) do
    local exact = rawget(_G, gname)
    if type(exact) == "string" and exact ~= "" and text:find(exact, 1, true) then
      return true
    end
  end
  local low = text:lower()
  for _, word in ipairs(BLOCK_WORDS) do
    if text:find(word, 1, true) or low:find(word, 1, true) then
      return true
    end
  end
  if (text:find("进入副本", 1, true) or text:find("進入副本", 1, true))
    and (text:find("次数过多", 1, true) or text:find("次數過多", 1, true) or text:find("上限", 1, true)) then
    return true
  end
  return false
end

function DS.OnBlocked()
  local now = time()
  if now - lastBlocked < 5 then
    return
  end
  lastBlocked = now
  local data = DS.data
  if not data then
    return
  end
  local zone = ZoneText(GetRealZoneText)
  local sub = ZoneText(GetSubZoneText)
  local where = zone
  if sub ~= "" and sub ~= zone then
    where = zone .. "·" .. sub
  end
  local group = DS.LastGroup()
  data.blocked[#data.blocked + 1] = { at = now, where = where, group = group }
  while #data.blocked > 20 do
    table.remove(data.blocked, 1)
  end
  local s = DS.db and DS.db.settings
  local winSec = math.max(60, (tonumber(s and s.window) or 60) * 60)
  local fallbackUntil = now + math.min(1800, winSec)
  local text = string.format("进不了副本（爆本了），%s，在%s。", date("%H:%M", now), where)
  if s and s.lockGlobal then
    local gSt = DS.GlobalLockStatus(now)
    local untilT = (gSt.nextAt and gSt.nextAt > now) and gSt.nextAt or fallbackUntil
    if DS.db then
      DS.db.lockBlockedUntil = untilT
      DS.db.lockBlockedAt = now
      DS.db.lockBlockedUsed = gSt.used or 0
      DS.db.lockBlockedReason = group or where
    end
    text = text .. string.format("按现在的规则（全本共享 %d 分钟 %d 次）已记 %d 次，", s.window, gSt.limit, gSt.used)
    text = text .. string.format("已标为受限，预计 %s 可再进（还有 %s）", ClockText(untilT), DS.Clock(untilT - now))
    if (gSt.used or 0) < (gSt.limit or 2) then
      text = text .. "（可能存在其他设备或未开插件时的进本记录）。"
    else
      text = text .. "。"
    end
  elseif group then
    local status = DS.LockStatus(group, now)
    local untilT = (status.nextAt and status.nextAt > now) and status.nextAt or fallbackUntil
    if DS.db then
      DS.db.lockBlockedUntil = untilT
      DS.db.lockBlockedReason = group
    end
    text = text .. string.format("最近进的是%s：按规则（%d 分钟内 %d 次）已记 %d 次，", group, DS.db.settings.window, status.limit, status.used)
    text = text .. string.format("已标为受限，预计 %s 可再进（还有 %s）", ClockText(untilT), DS.Clock(untilT - now))
    if (status.used or 0) < (status.limit or 1) then
      text = text .. "（可能存在其他设备或未开插件时的进本记录）。"
    else
      text = text .. "。"
    end
  else
    if DS.db then
      DS.db.lockBlockedUntil = fallbackUntil
      DS.db.lockBlockedReason = where
    end
    text = text .. string.format("未查到最近进本记录，已先标为受限至 %s（还有 %s）。", ClockText(fallbackUntil), DS.Clock(fallbackUntil - now))
  end
  DS.Print(text)
  DS.Refresh()
end

-- 服务器说“某某副本已重置”（英文是 “… has been reset”）：这个副本自动重置了。
-- 把时刻记下来，面板上这个副本那一行就变成“已重置”。是这句话返回 true
function DS.OnResetMessage(text)
  if not DS.ready or not Text(text) then
    return false
  end
  local msg = tostring(text)
  for _, bad in ipairs({ "无法重置", "無法重置", "不能重置", "重置失败", "cannot be reset", "could not be reset", "Cannot reset" }) do
    if msg:find(bad, 1, true) then
      return false
    end
  end
  local name = msg:match("^(.-)%s*已被重置") or msg:match("^(.-)%s*已經重置") or msg:match("^(.-)%s*已被重設")
    or msg:match("^(.-)%s*已重置") or msg:match("^(.-)%s+has been reset")
  if not name then
    return false
  end
  name = DS.Trim(name)
  if name == "" then
    return false
  end
  local data = DS.data or DS.Data()
  local now = time()
  data.resetAt = data.resetAt or {}
  local isAll = name:find("所有副本", 1, true) or name:find("全部副本", 1, true) or name:lower():find("all instances", 1, true)
  if isAll then
    data.resetAt["*"] = now
    data.activeCD = {}
    DS.cdRoster = {}
    DS.leftGroupInside = false
    local lastGrp = DS.LastGroup and DS.LastGroup() or nil
    if lastGrp and DS.RecordResetEvent then
      DS.RecordResetEvent(lastGrp, now)
    end
  else
    local group = DS.Group(name)
    data.resetAt[group] = now
    if DS.RecordResetEvent then
      DS.RecordResetEvent(group, now)
    end
    if type(data.activeCD) == "table" then
      data.activeCD[group] = nil
    end
    if DS.cdRoster then
      DS.cdRoster[group] = nil
    end
  end
  if data.current and DS.Finish then
    local curGrp = DS.Group(data.current.name)
    if isAll or curGrp == DS.Group(name) then
      if data.current.inside then
        Sync(data.current, now)
        data.current.inside = false
        data.current.outsideSince = now
        data.current.leftWorldAt = nil
      end
      DS.Finish(data.current, false, true)
    end
  end
  DS.Refresh()
  return true
end

function DS.OnMessage(text)
  if DS.OnResetMessage(text) then
    return
  end
  if DS.ready and Text(text) then
    local msg = tostring(text)
    if (type(ERR_TRADE_COMPLETE) == "string" and msg == ERR_TRADE_COMPLETE)
      or msg:find("交易完成", 1, true) or msg:find("Trade complete", 1, true) then
      DS.CommitPendingTrade()
      return
    end
    local soldName = msg:match("拍卖成功：(.+)$") or msg:match("拍卖成功:%s*(.+)$") or msg:match("Your auction of (.+) has sold%.?$")
    if soldName and soldName ~= "" then
      local cnt, costSum = DS.FindPendingCraft(soldName)
      if cnt > 0 and costSum > 0 then
        local unitAvg = math.floor(costSum / cnt + 0.5)
        DS.Print(string.format("[%s] 已拍出（待结算制造成本 %s），前往邮箱取款时自动核算本次差价。", StripBrackets(soldName) or soldName, DS.Money(unitAvg)))
      end
      return
    end
  end
  if DS.ready and DS.IsBlockedMessage(text) then
    DS.OnBlocked()
  end
end

-- 醒目提示：聊天栏 + 屏幕中央团队警告文字 +（可选）提示音
function DS.Alert(msg, r, g, b, withSound)
  DS.Print(msg)
  local s = DS.db and DS.db.settings
  if s and s.lockWarn ~= false then
    local rwf = rawget(_G, "RaidWarningFrame")
    local addMsg = rawget(_G, "RaidNotice_AddMessage")
    if rwf and type(addMsg) == "function" then
      pcall(addMsg, rwf, "[CH账本] " .. msg, { r = r or 1, g = g or 0.82, b = b or 0.15 })
    end
  end
  if withSound and s and s.soundAlert ~= false and type(PlaySound) == "function" then
    local kit = (type(SOUNDKIT) == "table" and (SOUNDKIT.RAID_WARNING or SOUNDKIT.IG_MAINMENU_OPEN)) or 8959
    pcall(PlaySound, kit)
  end
end

-- 全本共享名额监视：用尽时预警、释放前提前提醒、释放时提醒。第一次观察只记基线不提醒
function DS.WatchGlobalLock(now)
  local s = DS.db and DS.db.settings
  if not (s and s.lockGlobal and DS.GlobalLockStatus) then
    DS.lockWatch = nil
    return
  end
  local g = DS.GlobalLockStatus(now)
  if not g then
    return
  end
  local used, limit = g.used or 0, g.limit or 2
  local w = DS.lockWatch
  local leadFor = w and w.leadFor
  if w then
    if used >= limit and w.used < limit then
      local tail = g.nextAt and string.format("最早 %s 释放1次", date("%H:%M", g.nextAt)) or string.format("出本后 %d 分钟才释放", s.window)
      DS.Alert(string.format("全本共享名额已用完（%d/%d），%s；重进当前进度不受影响。", used, limit, tail), 1, 0.35, 0.3, false)
    elseif used == limit - 1 and used > w.used and limit > 1 then
      DS.Print(string.format("全本共享已用 %d/%d，还能再进 1 个新进度。", used, limit))
    end
    if w.blocked and not g.blocked then
      DS.Alert(string.format("全本共享名额已释放，现在可以进新副本了（已用 %d/%d）。", used, limit), 0.3, 1, 0.3, true)
      leadFor = nil
    end
  end
  local lead = math.max(0, tonumber(s.releaseLead) or 1) * 60
  if g.blocked and g.nextAt and lead > 0 and g.nextAt - now <= lead and g.nextAt > now and leadFor ~= g.nextAt then
    if w then
      DS.Alert(string.format("全本共享将在 %s 后（%s）释放1次名额，可以准备进本了。", DS.Clock(g.nextAt - now), date("%H:%M", g.nextAt)), 1, 0.82, 0.15, false)
    end
    leadFor = g.nextAt
  end
  DS.lockWatch = { used = used, blocked = g.blocked and true or false, leadFor = leadFor }
end

-- ---------------------------------------------------------------------------
-- 每秒一次
-- ---------------------------------------------------------------------------

function DS.Tick()
  if not DS.ready then
    return
  end
  -- 余额恢复不一定触发 PLAYER_MONEY。这里只结束等待，不抢先覆盖基准，避免吞掉第一笔真实拾取
  if zoneMoneyPending and (GetMoneySafe() or 0) > 0 then
    zoneMoneyPending = false
  end
  local now = time()
  if craftReportBatch and (now - craftReportBatch.lastAt) >= 3 then
    FlushCraftReport()
  end
  if DS.TickDropWatches then
    DS.TickDropWatches(now)
  end
  if not DS._lastGoalTick or (now - DS._lastGoalTick) >= 2 then
    DS._lastGoalTick = now
    if DS.EvaluateGoals then pcall(DS.EvaluateGoals, false) end
    if DS.EvaluateOfficialGoals then pcall(DS.EvaluateOfficialGoals, false) end
  end
  local inCombatNow = type(InCombatLockdown) == "function" and InCombatLockdown()
  if not inCombatNow and DS.EvaluateEndlessGoals and (not DS._lastEndlessTick or (now - DS._lastEndlessTick) >= 15) then
    DS._lastEndlessTick = now
    pcall(DS.EvaluateEndlessGoals, false)
  end
  -- 副本位置兜底轮询：刚上线 API 延迟就绪、或当前认为在副本外但客户端实际已在副本内时立即补检
  if not DS.manual then
    local curRun = DS.data and DS.data.current
    if DS.zonePending then
      DS.CheckZone()
    elseif not (curRun and curRun.inside) then
      local okI, inInst, itype = pcall(IsInInstance)
      if okI and inInst and (not Text(itype) or DS.IsInstanceType(itype)) then
        DS.CheckZone()
      end
    end
  end
  local run = DS.data and DS.data.current
  if run then
    if run.inside then
      Sync(run, now)
      DS.ScanBosses()
    elseif not DS.manual and run.outsideSince then
      -- 已活着回到主城（炉石/传送/开门回城）时立即解除跑尸缓冲，按正常结算时长尽快入账
      if run.corpseRun and not IsPlayerDeadOrGhost() and IsInCapitalCity() then
        run.corpseRun = nil
        local grp = DS.IsInstanceType(run.type) and DS.Group(run.name) or nil
        if grp and DS.data and type(DS.data.activeCD) == "table" and DS.data.activeCD[grp] then
          DS.data.activeCD[grp].corpseRun = nil
          DS.data.activeCD[grp].cityServiceAt = now
        end
      end
      local wait = run.corpseRun and math.max(CORPSE_FINALIZE, DS.db.settings.finalize) or DS.db.settings.finalize
      if now - run.outsideSince >= wait then
        DS.Finish(run)
      end
    end
  end
  local farm = DS.data and DS.data.farm
  if farm then
    local curZone = ZoneText(GetRealZoneText)
    farm.zones = farm.zones or { [farm.name or "野外区域"] = true }
    if curZone ~= "" and farm.name and farm.name ~= "野外区域" then
      if farm.zones[curZone] or (DS.AreLinkedFarmZones and DS.AreLinkedFarmZones(farm.zones, curZone)) then
        farm.zoneLeftAt = nil
      else
        farm.zoneLeftAt = farm.zoneLeftAt or now
      end
    end
    local idleLimit = math.max(30, tonumber(DS.db and DS.db.settings and DS.db.settings.farmIdle) or 300)
    if (farm.zoneLeftAt and (now - farm.zoneLeftAt >= 45))
      or (now - (farm.lastLootAt or farm.startedAt or now) >= idleLimit) then
      DS.FinishFarm(false)
    else
      farm.secs = math.max(0, now - (farm.startedAt or now))
    end
  end
  DS.WatchGlobalLock(now)
  for group, at in pairs(DS.alerted) do
    if now >= at then
      DS.alerted[group] = nil
      if DS.db.settings.lockGlobal then
        -- 全本共享模式下由 WatchGlobalLock 统一提醒，这里不再重复播报
      elseif not (run and DS.Group(run.name) == group) then -- 人已经在这个副本里了就不用提醒
        DS.Print(string.format("%s 过了计时窗口，现在可以再进了。", group))
        if DS.db.settings.soundAlert ~= false and type(PlaySound) == "function" then
          local kit = (type(SOUNDKIT) == "table" and (SOUNDKIT.RAID_WARNING or SOUNDKIT.IG_MAINMENU_OPEN)) or 8959
          pcall(PlaySound, kit)
        end
      end
    end
  end
  if DS.data then
    DS.PurgeEntries(now) -- 过了很久的进本记录不再留着
  end
  DS.TickAHScan(now)
  DS.RefreshTick()
end

-- ---------------------------------------------------------------------------
-- 给玩家看的汇总
-- ---------------------------------------------------------------------------

-- 打完一趟在聊天栏报的那一句：现金收入与按保底产出算的每小时效率；拾取估价只做参考
function DS.RunLine(rec)
  local coin, quest = rec.coin or 0, rec.quest or 0
  local vendorLoot = DS.VendorLootValue(rec)
  local loot = rec.loot or 0
  local real = coin + quest
  local yield = real + vendorLoot
  local parts = { string.format("%s 用时 %s", RunTitle(rec), DS.Clock(rec.secs)),
    string.format("收入 %s", DS.Money(real, true)) }
  local fromParts = { string.format("拾取 %s", DS.Money(coin, true)) }
  if quest ~= 0 then
    fromParts[#fromParts + 1] = string.format("任务 %s", DS.Money(quest, true))
  end
  local from = table.concat(fromParts, "，")
  if DS.IsShort(rec.secs) then
    parts[#parts + 1] = string.format("（%s）", from)
    parts[#parts + 1] = string.format("不到 %d 分钟，不计入平均用时和每小时", tonumber(DS.db.settings.shortMinutes) or 3)
  elseif rec.secs > 0 then
    parts[#parts + 1] = string.format("%s/小时（%s）", DS.Gold(yield * 3600 / rec.secs), from)
  else
    parts[#parts + 1] = string.format("（%s）", from)
  end
  if loot > 0 then
    parts[#parts + 1] = string.format("拾取参考 %s", DS.Money(loot, true))
  end
  if (rec.bosses or 0) > 0 then
    parts[#parts + 1] = string.format("首领 %d", rec.bosses)
  end
  if (rec.valuables or 0) > 0 then
    parts[#parts + 1] = string.format("高价值掉落 %d 件（%s）", rec.valuables, DS.Gold(rec.valuableGold or 0))
  end
  return table.concat(parts, "，") .. "。"
end

-- 按副本汇总，次数多的排前面。共用爆本计时的几个分区合成一行。
function DS.Summary(allChars)
  local by, order = {}, {}
  local runs = allChars and DS.AllRuns(true) or ((DS.data and DS.data.runs) or {})
  for i = #runs, 1, -1 do
    local r = runs[i]
    local group = DS.Group(r.name)
    local key = r.type .. ":" .. group
    local s = by[key]
    if not s then
      s = { name = group, type = r.type, count = 0, secs = 0, coin = 0, quest = 0, vendor = 0, repair = 0, vendorLoot = 0, loot = 0,
        bosses = 0, items = 0, best = nil, bestAt = nil, last = r.at,
        short = 0, rated = 0, rateSecs = 0, ratedYield = 0, ratedReal = 0, ratedTotal = 0 }
      by[key] = s
      order[#order + 1] = s
    end
    local rReal = (r.coin or 0) + (r.quest or 0)
    local rVendorLoot = DS.VendorLootValue(r)
    local rYield = rReal + rVendorLoot
    s.count = s.count + 1
    s.secs = s.secs + (r.secs or 0)
    s.coin = s.coin + (r.coin or 0)
    s.quest = s.quest + (r.quest or 0)
    s.vendorLoot = s.vendorLoot + rVendorLoot
    s.loot = s.loot + (r.loot or 0)
    s.bosses = s.bosses + (r.bosses or 0)
    s.items = s.items + DS.ItemCount(r)
    -- 平均用时、最快一次、每小时只算不太短的趟
    if DS.IsShort(r.secs) then
      s.short = s.short + 1
    else
      s.rated, s.rateSecs = s.rated + 1, s.rateSecs + (r.secs or 0)
      s.ratedYield = s.ratedYield + rYield
      s.ratedReal = s.ratedReal + rReal
      s.ratedTotal = s.ratedTotal + rReal + (r.loot or 0)
      if not s.best or (r.secs or 0) < s.best then
        s.best, s.bestAt = r.secs or 0, r.at
      end
    end
  end
  table.sort(order, function(x, y)
    if x.count ~= y.count then
      return x.count > y.count
    end
    return x.last > y.last
  end)
  for _, s in ipairs(order) do
    s.real = s.coin + s.quest
    s.yield = s.real + s.vendorLoot
    s.total = s.real
    s.estTotal = s.real + s.loot
    s.avg = s.rated > 0 and s.rateSecs / s.rated or nil
    s.perHour = s.rateSecs > 0 and s.ratedYield * 3600 / s.rateSecs or 0
    s.estPerHour = s.rateSecs > 0 and s.ratedTotal * 3600 / s.rateSecs or 0
  end
  return order
end

-- 现在还在计时窗口里的副本，最早能进的那个排前面
-- onlyBusy 为真时只要正在冷却的（现在进不了、或者再进一次就要等的）。
-- 常驻面板用这个：窗口早就过了的副本不在上面占地方。
-- 只列副本：野外区域（贫瘠之地这种）老版本记过的、以后误记的，都不在这里
function DS.LockList(onlyBusy)
  local out = {}
  local now = time()
  local s = DS.db and DS.db.settings
  if s and s.lockGlobal then
    local gSt = DS.GlobalLockStatus(now)
    if gSt and ((gSt.used or 0) > 0 or (gSt.usedResets or 0) > 0 or gSt.serverBlocked) then
      out[#out + 1] = gSt
      if onlyBusy then
        return out
      end
      for _, sl in ipairs(gSt.activeSlots or {}) do
        out[#out + 1] = sl
      end
      return out
    elseif onlyBusy then
      return out
    end
  end
  for group in pairs((DS.data and DS.data.entries) or {}) do
    local status = DS.LockStatus(group, now)
    if status.last and status.dungeon and (not onlyBusy or status.used > 0) then
      out[#out + 1] = status
    end
  end
  table.sort(out, function(x, y)
    local nx, ny = x.nextAt or 0, y.nextAt or 0
    if nx ~= ny then
      return nx < ny
    end
    return x.group < y.group
  end)
  return out
end

-- 一行爆本状态的文字，带颜色
function DS.LockText(status, now)
  now = now or time()
  if status.resetMode then
    local text = string.format("%s  %d 分钟内已重置 %d/%d 次", DS.Cut(status.group, 14), DS.db.settings.window, status.usedResets or 0, status.limit)
    if (status.usedResets or 0) == 0 then
      text = text .. string.format("  |cff33dd33还可重置 %d 次|r", status.limit)
    elseif status.blocked and status.nextAt then
      text = text .. string.format("  |cffff5050%s 后可再重置（%s）|r", DS.Clock(status.nextAt - now), ClockText(status.nextAt))
    elseif status.nextAt then
      text = text .. string.format("  |cff33dd33还可重置|r  |cff888888%s 后空出一次|r", DS.Clock(status.nextAt - now))
    end
    return text
  end
  local text = string.format("%s  %d 分钟内已进 %d/%d 次", DS.Cut(status.group, 14), DS.db.settings.window, status.used, status.limit)
  if status.used == 0 then
    text = text .. "  |cff33dd33现在可以进|r"
    if status.last then
      text = text .. string.format("  |cff888888上一回 %s 进的|r", ClockText(status.last))
    end
  elseif status.blocked and status.nextAt then
    text = text .. string.format("  |cffff5050%s 后能再进（%s）|r", DS.Clock(status.nextAt - now), ClockText(status.nextAt))
  else
    text = text .. string.format("  |cff33dd33现在可以进|r  |cff888888%s 后空出一次|r", DS.Clock(status.nextAt - now))
  end
  return text
end

function DS.BumpDataRev()
  DS._dataRev = (DS._dataRev or 1) + 1
  return DS._dataRev
end

function DS.RefreshNow()
  DS.BumpDataRev()
  DS._refreshPending = false
  if DS.UI and DS.UI.Refresh then
    DS.UI.Refresh(false)
  end
end

function DS.RefreshTick()
  if DS.UI and DS.UI.Refresh then
    DS.UI.Refresh(true)
  end
end

function DS.Refresh()
  DS.BumpDataRev()
  if not (DS.UI and DS.UI.Refresh) then
    return
  end
  if C_Timer and C_Timer.After then
    if DS._refreshPending then
      return
    end
    DS._refreshPending = true
    local delay = (type(InCombatLockdown) == "function" and InCombatLockdown()) and 0.25 or 0.06
    C_Timer.After(delay, function()
      DS._refreshPending = false
      if DS.UI and DS.UI.Refresh then
        DS.UI.Refresh(false)
      end
    end)
  else
    DS.UI.Refresh(false)
  end
end

local SYNC_SCHEMA = 1
local SYNC_TOMBSTONE_KEEP_DAYS = 90
local SYNC_TOMBSTONE_MAX = 2000

local function SafeSyncStr(v)
  if v == nil then return "" end
  local s = tostring(v)
  s = s:gsub("[:\r\n|]", "_")
  return s
end

local function GenDeviceId()
  local seed = (time() or 0) + math.floor((GetTime and GetTime() or 0) * 1000)
  local a = (seed * 1103515245 + 12345) % 0x1000000
  local b = math.random(0, 0xFFFF)
  return string.format("d_%06x%04x", a, b)
end

-- 生成跨设备幂等的内容指纹 uid（两台电脑已有同一条旧记录时生成相同的 uid，天然去重）
function DS.MakeRecordUID(kind, rec, charKey)
  if type(rec) ~= "table" then return nil end
  local cs = SafeSyncStr(DS.CleanCharShortName and DS.CleanCharShortName(charKey) or charKey or "")
  local at = tostring(math.floor(tonumber(rec.at) or 0))
  if kind == "run" then
    return string.format("r:%s:%s:%s:%s", cs, at, tostring(math.floor(tonumber(rec.secs) or 0)), SafeSyncStr(rec.name))
  elseif kind == "income" then
    return string.format("i:%s:%s:%s:%s", cs, at, tostring(math.floor(tonumber(rec.amount) or 0)), SafeSyncStr(rec.kind))
  elseif kind == "expense" then
    return string.format("e:%s:%s:%s:%s", cs, at, tostring(math.floor(tonumber(rec.amount) or 0)), SafeSyncStr(rec.kind))
  elseif kind == "trade" then
    return string.format("t:%s:%s:%s:%s:%s", cs, at,
      tostring(math.floor(tonumber(rec.takeMoney) or 0)),
      tostring(math.floor(tonumber(rec.giveMoney) or 0)),
      SafeSyncStr(rec.target))
  elseif kind == "valuable" then
    return string.format("v:%s:%s:%s:%s", cs, at, tostring(tonumber(rec.item) or 0), tostring(tonumber(rec.n) or 1))
  elseif kind == "farm" then
    return string.format("f:%s:%s:%s:%s", cs, at, tostring(math.floor(tonumber(rec.secs) or 0)), SafeSyncStr(rec.zone))
  elseif kind == "bossKill" then
    return string.format("b:%s:%s:%s", cs, at, SafeSyncStr(rec.boss or rec.name))
  end
  return string.format("x:%s:%s:%s", cs, SafeSyncStr(kind), at)
end

-- 为单条记录分配本表内唯一的 uid（同秒完全相同记录自动加 #2/#3 序号）
function DS.AssignRecordUID(kind, rec, charKey, list)
  if type(rec) ~= "table" then return nil end
  if type(rec.uid) == "string" and rec.uid ~= "" then return rec.uid end
  local base = DS.MakeRecordUID(kind, rec, charKey)
  if not base then return nil end
  local cand = base
  if type(list) == "table" then
    local used = {}
    for _, it in ipairs(list) do
      if type(it) == "table" and it ~= rec and type(it.uid) == "string" then
        used[it.uid] = true
      end
    end
    local idx = 2
    while used[cand] do
      cand = base .. "#" .. tostring(idx)
      idx = idx + 1
    end
  end
  rec.uid = cand
  return cand
end

local SYNC_TABLES = {
  { field = "runs",        kind = "run" },
  { field = "incomes",     kind = "income" },
  { field = "expenses",    kind = "expense" },
  { field = "trades",      kind = "trade" },
  { field = "valuables",   kind = "valuable" },
  { field = "farms",       kind = "farm" },
  { field = "bossKillLog", kind = "bossKill" },
}

local function PruneTombstones(sync)
  local tb = sync and sync.tombstones
  if type(tb) ~= "table" then return end
  local count = 0
  local arr = {}
  local cutoff = (time() or 0) - SYNC_TOMBSTONE_KEEP_DAYS * 86400
  for uid, meta in pairs(tb) do
    count = count + 1
    arr[count] = { uid = uid, at = type(meta) == "table" and (tonumber(meta.at) or 0) or 0 }
  end
  if count <= SYNC_TOMBSTONE_MAX then
    for _, it in ipairs(arr) do
      if it.at > 0 and it.at < cutoff then
        tb[it.uid] = nil
      end
    end
    return
  end
  table.sort(arr, function(a, b) return a.at < b.at end)
  local drop = count - SYNC_TOMBSTONE_MAX
  for i = 1, drop do
    tb[arr[i].uid] = nil
  end
end

-- 递增本地修订号并更新 HEAD 游标（类 Git commit 计数）
function DS.TouchSync(reason, charKey)
  if not DS.db then return end
  local s = DS.db.sync
  if type(s) ~= "table" then
    s = { schema = SYNC_SCHEMA, deviceId = GenDeviceId(), rev = 0, updatedAt = 0, head = "", tombstones = {}, charMeta = {} }
    DS.db.sync = s
  end
  local now = time() or 0
  s.rev = (tonumber(s.rev) or 0) + 1
  s.updatedAt = now
  s.head = tostring(s.deviceId) .. ":" .. tostring(s.rev)
  if charKey and charKey ~= "" then
    s.charMeta = type(s.charMeta) == "table" and s.charMeta or {}
    local cm = s.charMeta[charKey]
    if type(cm) ~= "table" then cm = {}; s.charMeta[charKey] = cm end
    cm.updatedAt = now
    if reason == "bank" then cm.bankAt = now end
    if reason == "raid" then cm.raidAt = now end
  end
  if reason == "settings" then
    s.settingsAt = now
  end
  return s.head
end

-- 删除记录前写入墓碑，确保未来多端同步时不会“僵尸复活”
function DS.RecordTombstone(kind, rec, charKey)
  if not DS.db or type(rec) ~= "table" then return nil end
  local s = DS.db.sync
  if type(s) ~= "table" then
    DS.EnsureSyncMeta(false)
    s = DS.db.sync
  end
  local uid = rec.uid or DS.MakeRecordUID(kind, rec, charKey)
  if not uid or uid == "" then return nil end
  s.tombstones = type(s.tombstones) == "table" and s.tombstones or {}
  s.tombstones[uid] = { at = time() or 0, kind = kind, dev = s.deviceId }
  PruneTombstones(s)
  DS.TouchSync("delete:" .. tostring(kind), charKey)
  return uid
end

-- 初始化 db.sync 元数据并无损给全账号历史记录补齐唯一 uid
function DS.EnsureSyncMeta(forceScan)
  if not DS.db then return 0 end
  local s = DS.db.sync
  local isNew = false
  if type(s) ~= "table" then
    s = {}
    DS.db.sync = s
    isNew = true
  end
  s.schema = SYNC_SCHEMA
  if type(s.deviceId) ~= "string" or s.deviceId == "" then
    s.deviceId = GenDeviceId()
    isNew = true
  end
  s.rev = tonumber(s.rev) or 0
  s.updatedAt = tonumber(s.updatedAt) or 0
  if type(s.head) ~= "string" or s.head == "" then
    s.head = tostring(s.deviceId) .. ":" .. tostring(s.rev)
  end
  if type(s.tombstones) ~= "table" then s.tombstones = {} end
  if type(s.charMeta) ~= "table" then s.charMeta = {} end

  local fixed = 0
  if isNew or forceScan or s.uidVer ~= 1 then
    local chars = DS.db.chars
    if type(chars) == "table" then
      for ck, cd in pairs(chars) do
        if type(cd) == "table" then
          for _, def in ipairs(SYNC_TABLES) do
            local arr = cd[def.field]
            if type(arr) == "table" then
              local used = {}
              for _, it in ipairs(arr) do
                if type(it) == "table" and type(it.uid) == "string" and it.uid ~= "" then
                  used[it.uid] = true
                end
              end
              for _, it in ipairs(arr) do
                if type(it) == "table" and (type(it.uid) ~= "string" or it.uid == "") then
                  local base = DS.MakeRecordUID(def.kind, it, ck)
                  if base then
                    local cand, idx = base, 2
                    while used[cand] do
                      cand = base .. "#" .. tostring(idx)
                      idx = idx + 1
                    end
                    it.uid = cand
                    used[cand] = true
                    fixed = fixed + 1
                  end
                end
              end
            end
          end
        end
      end
    end
    s.uidVer = 1
    if isNew or fixed > 0 then
      DS.TouchSync("migrate", nil)
    end
  end
  return fixed
end

-- 返回当前存档类 Git 同步状态摘要
function DS.SyncStatus()
  if not DS.db then return nil end
  local s = DS.db.sync
  if type(s) ~= "table" then return nil end
  local counts = { runs = 0, incomes = 0, expenses = 0, trades = 0, valuables = 0, farms = 0, bossKills = 0 }
  for _, cd in pairs(DS.db.chars or {}) do
    if type(cd) == "table" then
      counts.runs = counts.runs + #(cd.runs or {})
      counts.incomes = counts.incomes + #(cd.incomes or {})
      counts.expenses = counts.expenses + #(cd.expenses or {})
      counts.trades = counts.trades + #(cd.trades or {})
      counts.valuables = counts.valuables + #(cd.valuables or {})
      counts.farms = counts.farms + #(cd.farms or {})
      counts.bossKills = counts.bossKills + #(cd.bossKillLog or {})
    end
  end
  local tCount = 0
  for _ in pairs(s.tombstones or {}) do tCount = tCount + 1 end
  return {
    schema = s.schema or 1,
    deviceId = s.deviceId or "?",
    rev = s.rev or 0,
    head = s.head or "?",
    updatedAt = s.updatedAt or 0,
    counts = counts,
    tombstones = tCount,
  }
end

-- ---------------------------------------------------------------------------
-- 事件
-- ---------------------------------------------------------------------------

-- 不要注册 ADDON_ACTION_BLOCKED / ADDON_ACTION_FORBIDDEN（“插件导致界面行为失效”那两个事件）：
-- 它们只给暴雪的界面，插件一注册，游戏就判这个插件违规，弹的正是“已被禁用”那个弹窗。
-- v0.4.0 到 v0.5.0 拿它们当诊断，结果自己成了报错源
events = CreateFrame("Frame")
for _, name in ipairs({
  "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_MONEY", "CHAT_MSG_LOOT",
  "CHAT_MSG_SYSTEM", "UI_ERROR_MESSAGE", "UI_INFO_MESSAGE", "PLAYER_LEAVING_WORLD", "PLAYER_REGEN_ENABLED",
  "QUEST_TURNED_IN", "GET_ITEM_INFO_RECEIVED", "PLAYER_DEAD", "GROUP_ROSTER_UPDATE",
  "MERCHANT_SHOW", "MERCHANT_CLOSED", "BAG_UPDATE_DELAYED",
  "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED",
  "MAIL_SHOW", "MAIL_INBOX_UPDATE", "MAIL_CLOSED",
  "TRADE_SHOW", "TRADE_PLAYER_ITEM_CHANGED", "TRADE_TARGET_ITEM_CHANGED", "TRADE_MONEY_CHANGED", "TRADE_ACCEPT_UPDATE", "TRADE_CLOSED",
}) do
  events:RegisterEvent(name)
end
-- 这两个在有的版本里没有，注册不上也不碍事
for _, name in ipairs({
  "INSTANCE_ENCOUNTER_ENGAGE_UNIT", "ENCOUNTER_START", "ENCOUNTER_END",
  "LOOT_OPENED", "START_LOOT_ROLL",
  "PLAYER_REGEN_DISABLED", "PLAYER_TARGET_CHANGED",
  "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "AUCTION_ITEM_LIST_UPDATE",
  "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED",
  "TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE", "TRADE_SKILL_CLOSE", "TRADE_SKILL_DATA_SOURCE_CHANGED", "TRADE_SKILL_LIST_UPDATE",
  "CRAFT_SHOW", "CRAFT_UPDATE", "CRAFT_CLOSE",
  "PLAYER_LOGOUT", "UPDATE_INSTANCE_INFO",
}) do
  pcall(events.RegisterEvent, events, name)
end
-- UNIT_DIED：首领单位死的时候带着单位标签来一条（Forever、12.0 起的客户端才有这个事件）。
-- 老客户端注册不上，不算错，首领靠 ENCOUNTER_END 也记得上
pcall(events.RegisterEvent, events, "UNIT_DIED")
pcall(events.RegisterEvent, events, "PARTY_KILL")

-- 高频单位事件（UNIT_HEALTH / UNIT_SPELLCAST_*）使用引擎级 RegisterUnitEvent 精准过滤，
-- 彻底避免 40 人团本与主城人群中每秒数百次全屏单位事件导致的掉帧
do
  local function OnUnitSpellEvent(_, event, arg1, _, arg3)
    if not DS.ready then return end
    if event == "UNIT_SPELLCAST_START" then
      if DS.Usable(arg1) and arg1 == "player" then
        DS.OnDisenchantCastStart()
      end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
      if DS.Usable(arg1) and arg1 == "player" and DS.Usable(arg3) and tonumber(arg3) == 13262 then
        DS.OnDisenchantCastSucceeded(time())
      end
    end
  end
  local function OnUnitHealthEvent(_, _, arg1)
    if not DS.ready then return end
    if DS.Usable(arg1) and type(arg1) == "string" then
      if arg1 == "target" then
        DS.ScanTargetBoss()
        if DS.OnDropWatchTarget then
          DS.OnDropWatchTarget()
        end
      elseif arg1:match("^boss%d+$") then
        DS.ScanBosses()
      end
    end
  end
  local spellFrame = CreateFrame("Frame")
  if type(spellFrame.RegisterUnitEvent) == "function" then
    pcall(spellFrame.RegisterUnitEvent, spellFrame, "UNIT_SPELLCAST_START", "player")
    pcall(spellFrame.RegisterUnitEvent, spellFrame, "UNIT_SPELLCAST_SUCCEEDED", "player")
    spellFrame:SetScript("OnEvent", DS.Try("施法事件", OnUnitSpellEvent))
    local hpHandler = DS.Try("血量事件", OnUnitHealthEvent)
    for _, pair in ipairs({ { "target", "boss1" }, { "boss2", "boss3" }, { "boss4", "boss5" } }) do
      local hf = CreateFrame("Frame")
      pcall(hf.RegisterUnitEvent, hf, "UNIT_HEALTH", pair[1], pair[2])
      hf:SetScript("OnEvent", hpHandler)
    end
  else
    pcall(events.RegisterEvent, events, "UNIT_HEALTH")
    pcall(events.RegisterEvent, events, "UNIT_SPELLCAST_START")
    pcall(events.RegisterEvent, events, "UNIT_SPELLCAST_SUCCEEDED")
  end
end

events:SetScript("OnEvent", DS.Try("事件", function(_, event, arg1, arg2, arg3, arg4, arg5)
  if event == "ADDON_LOADED" then
    if arg1 == ADDON then
      DS.OnLoaded()
    end
  elseif not DS.ready then
    return
  elseif event == "PLAYER_LOGIN" then
    DS.OnLogin()
    if type(RequestRaidInfo) == "function" then pcall(RequestRaidInfo) end
  elseif event == "UPDATE_INSTANCE_INFO" then
    if DS.UpdateRaidCDs then DS.UpdateRaidCDs() end
  elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
    if event == "PLAYER_ENTERING_WORLD" then
      DS.enteredWorld = true
      DS.moneySettleUntil = time() + 3
      -- 晚就绪兜底：若登录早期服务器名尚未返回，进入世界后一旦读到完整「角色名 - 服务器名」立即切换并触发全字段无损迁移
      if DS.ready and DS.CharKey and DS.SplitCharKey then
        local newKey = DS.CharKey()
        local nm, rm = DS.SplitCharKey(newKey)
        if newKey ~= DS.key and nm and nm ~= "" and nm ~= "?" and rm and rm ~= "" then
          DS.key = newKey
          DS.data = DS.Data()
        end
      end
      if arg1 == true or arg2 == true then
        DS.zonePending = true
      end
      DS.CheckZone()
      if C_Timer and C_Timer.After then
        for _, delay in ipairs({ 0.5, 1.5, 3.0 }) do
          C_Timer.After(delay, function()
            if DS.ready and not DS.manual then
              local cur = DS.data and DS.data.current
              if DS.zonePending or not (cur and cur.inside) then
                local okI, inInst, itype = pcall(IsInInstance)
                if okI and inInst and (not Text(itype) or DS.IsInstanceType(itype)) then
                  DS.CheckZone()
                end
              end
            end
            if delay == 1.5 and DS.ready then
              if DS.EvaluateAllGoals then pcall(DS.EvaluateAllGoals, true) end
              if DS.UI and DS.UI.RefreshGoalHUD then pcall(DS.UI.RefreshGoalHUD) end
            end
          end)
        end
      end
    else
      DS.CheckZone()
    end
  elseif event == "PLAYER_REGEN_ENABLED" then
    -- 出战斗了。检查刚刚击杀的目标首领并补上战斗中限制的面板布局刷新
    DS.OnPlayerCombatEnd()
    DS._lastEndlessTick = 0
    DS.Refresh()
  elseif event == "QUEST_TURNED_IN" then
    -- 三个参数：任务编号、给的经验、给的钱（铜）
    DS.OnQuestTurnedIn(arg1, arg2, arg3)
  elseif event == "GET_ITEM_INFO_RECEIVED" then
    -- 这件东西的资料到了（名字、商人收购价）：刚才没取到价或名字的，重新取一次并刷新界面
    local itemID = DS.Usable(arg1) and tonumber(arg1) or nil
    if itemID and (DS.priceCache[itemID] == false or DS.pendingItems[itemID]) then
      DS.priceCache[itemID], DS.priceSource[itemID], DS.marketCache[itemID], DS.marketFrom[itemID] = nil, nil, nil, nil
      DS.pendingItems[itemID] = nil
      DS.Refresh()
    end
  elseif event == "PLAYER_MONEY" then
    DS.OnMoney()
  elseif event == "CHAT_MSG_LOOT" then
    DS.OnLoot(arg1)
  elseif event == "UI_ERROR_MESSAGE" or event == "UI_INFO_MESSAGE" then
    -- 现代客户端(含无限服 12.x)中 UI_INFO_MESSAGE 的 arg1 是数字 errorType，arg2 才是“交易完成。”等文本
    DS.OnMessage(Text(arg2) and arg2 or arg1)
  elseif event == "CHAT_MSG_SYSTEM" then
    DS.OnMessage(arg1)
  elseif event == "UNIT_DIED" then
    -- 两个参数：单位标签、编号（编号是 secret，OnUnitDied 里只看单位标签）
    DS.OnUnitDied(arg1, arg2)
  elseif event == "PARTY_KILL" then
    if DS.OnDropWatchPartyKill then
      DS.OnDropWatchPartyKill(arg1, arg2)
    end
  elseif event == "UPDATE_MOUSEOVER_UNIT" then
    if DS.OnDropWatchMouseover then
      DS.OnDropWatchMouseover()
    end
  elseif event == "INSTANCE_ENCOUNTER_ENGAGE_UNIT" then
    DS.ScanBosses()
  elseif event == "LOOT_OPENED" then
    DS.OnLootOpened()
  elseif event == "START_LOOT_ROLL" then
    DS.OnStartLootRoll(arg1)
  elseif event == "ENCOUNTER_START" then
    DS.OnEncounterStart(arg1, arg2)
    DS.ScanBosses()
  elseif event == "PLAYER_REGEN_DISABLED" then
    DS.OnPlayerCombatStart()
  elseif event == "PLAYER_TARGET_CHANGED" then
    DS.ScanTargetBoss()
    if DS.CaptureFarmMob then
      DS.CaptureFarmMob("target")
    end
    if DS.OnDropWatchTarget then
      DS.OnDropWatchTarget()
    end
  elseif event == "UNIT_HEALTH" then
    if DS.Usable(arg1) and type(arg1) == "string" then
      if arg1:match("^boss%d+$") then
        DS.ScanBosses()
      elseif arg1 == "target" then
        DS.ScanTargetBoss()
        if DS.OnDropWatchTarget then
          DS.OnDropWatchTarget()
        end
      end
    end
  elseif event == "ENCOUNTER_END" then
    -- ENCOUNTER_END 参数为 encounterID(arg1), encounterName(arg2), difficultyID(arg3), groupSize(arg4), success(arg5)
    DS.OnEncounterEnd(arg1, arg2, arg5)
  elseif event == "UNIT_SPELLCAST_START" then
    if DS.Usable(arg1) and arg1 == "player" then
      DS.OnDisenchantCastStart()
    end
  elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
    if DS.Usable(arg1) and arg1 == "player" and DS.Usable(arg3) and tonumber(arg3) == 13262 then
      DS.OnDisenchantCastSucceeded(time())
    end
  elseif event == "PLAYER_DEAD" then
    DS.OnPlayerDead()
  elseif event == "GROUP_ROSTER_UPDATE" then
    DS.OnGroupChanged()
  elseif event == "MERCHANT_SHOW" then
    DS.ResetMerchantSnap()
  elseif event == "BAG_UPDATE_DELAYED" then
    DS.OnBagUpdateDelayed()
  elseif event == "MERCHANT_CLOSED" then
    DS.CloseMerchantSnap()
  elseif event == "BANKFRAME_OPENED" or event == "PLAYERBANKSLOTS_CHANGED" then
    DS.ScanBank()
  elseif event == "BANKFRAME_CLOSED" then
    DS.Refresh()
  elseif event == "MAIL_SHOW" or event == "MAIL_INBOX_UPDATE" then
    DS.lastMailAt = time()
    DS.ScanMail(event == "MAIL_INBOX_UPDATE")
  elseif event == "MAIL_CLOSED" then
    DS.lastMailAt = time()
    DS.Refresh()
  elseif event == "AUCTION_HOUSE_SHOW" then
    DS.TouchAuctionSeen(time())
    if DS.UI and DS.UI.UpdateAuctionHelper then
      DS.UI.UpdateAuctionHelper()
    end
  elseif event == "AUCTION_HOUSE_CLOSED" then
    DS.StopAHScan(false)
    if DS.UI and DS.UI.HideAuctionHelper then
      DS.UI.HideAuctionHelper()
    end
  elseif event == "AUCTION_ITEM_LIST_UPDATE" or event == "COMMODITY_SEARCH_RESULTS_UPDATED"
    or event == "ITEM_SEARCH_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
    DS.OnAuctionEvent(event, arg1)
    DS.TouchAuctionSeen(time())
  elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_UPDATE"
    or event == "TRADE_SKILL_DATA_SOURCE_CHANGED" or event == "TRADE_SKILL_LIST_UPDATE" then
    local isShow = (event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_DATA_SOURCE_CHANGED")
    if isShow then
      DS.tsScanPendingAutoShow = true
    end
    if not DS.tsScanScheduled then
      DS.tsScanScheduled = true
      local runScan = function()
        DS.tsScanScheduled = false
        local autoShow = DS.tsScanPendingAutoShow
        DS.tsScanPendingAutoShow = false
        if not DS.ready then return end
        DS.ScanTradeSkillCosts()
        if DS.UI and DS.UI.UpdateTradeSkillHelper then
          DS.UI.UpdateTradeSkillHelper(autoShow)
        end
      end
      if C_Timer and C_Timer.After then
        C_Timer.After(isShow and 0.15 or 0.25, runScan)
      else
        runScan()
      end
    end
  elseif event == "CRAFT_SHOW" or event == "CRAFT_UPDATE" then
    local isShow = (event == "CRAFT_SHOW")
    if isShow then
      DS.craftScanPendingAutoShow = true
    end
    if not DS.craftScanScheduled then
      DS.craftScanScheduled = true
      local runCraft = function()
        DS.craftScanScheduled = false
        local autoShow = DS.craftScanPendingAutoShow
        DS.craftScanPendingAutoShow = false
        if not DS.ready then return end
        local n = DS.ScanCraftCosts()
        if DS.UI and DS.UI.UpdateTradeSkillHelper and (autoShow and n > 0) then
          DS.UI.UpdateTradeSkillHelper(true)
        end
      end
      if C_Timer and C_Timer.After then
        C_Timer.After(isShow and 0.15 or 0.25, runCraft)
      else
        runCraft()
      end
    end
  elseif event == "TRADE_SKILL_CLOSE" or event == "CRAFT_CLOSE" then
    DS.activeTradeRecipes = nil
    DS.activeTradeProf = nil
    if DS.UI and DS.UI.HideTradeSkillHelper then
      DS.UI.HideTradeSkillHelper()
    end
  elseif event == "TRADE_SHOW" then
    DS.UpdateTradeSnapshot(true)
  elseif event == "TRADE_PLAYER_ITEM_CHANGED" or event == "TRADE_TARGET_ITEM_CHANGED"
    or event == "TRADE_MONEY_CHANGED" or event == "TRADE_ACCEPT_UPDATE" then
    DS.UpdateTradeSnapshot(false)
  elseif event == "TRADE_CLOSED" then
    -- 交易关闭时物品格已被客户端清空，不可再覆盖 DS.pendingTrade；只刷新时间戳等待 UI_INFO_MESSAGE(交易完成) 提交
    if DS.pendingTrade then
      DS.pendingTrade.at = time()
    end
  elseif event == "PLAYER_LEAVING_WORLD" or event == "PLAYER_LOGOUT" then
    DS.OnLeaving()
  end
end))

if C_Timer and C_Timer.NewTicker then
  C_Timer.NewTicker(1, DS.Try("每秒", DS.Tick))
end

-- ---------------------------------------------------------------------------
-- 命令
-- ---------------------------------------------------------------------------

local HELP = {
  "/chgs  打开或关闭窗口",
  "/chgs hud [常驻|副本内|隐藏]  面板的显示方式，默认常驻；不带参数是轮着切",
  "/chgs rule [次数 [分钟]]  爆本规则：同一个副本几分钟内最多进几次。不带数字是查看，默认 5 次 60 分钟",
  "/chgs autoreset [分钟]  副本进去以后多久自动重置，默认 30 分钟。面板上“副本计时”每一行按它倒着数",
  "/chgs share 关键词  名字里带这个词的副本共用一个爆本计时（默认只有“血色修道院”）",
  "/chgs merge  合并历史记录中相近的同 CD 副本记录",
  "/chgs drop [物品名|物品ID|物品链接|toggle]  打开掉落监控或快速添加监控物品",
  "/chgs archive [天数]  将超过指定天数（默认 90 天）的零散历史压缩为按天统计并保留高价值记录",
  "/chgs craft  打开配方制造实时利润榜",
  "/chgs gph  打开副本与野外 GPH 效率对比榜",
  "/chgs center  将面板和主窗口重置到屏幕中央",
  "/chgs cd  在聊天栏列出各副本的爆本计时",
  "/chgs last  上一次的统计",
  "/chgs start [副本名] / stop  没有自动开始计时时手动开始、结束",
  "/chgs announce  打完后要不要在聊天栏报一次",
  "/chgs raids  团队副本的进本次数算不算爆本",
  "/chgs short [分钟]  不到这么多分钟的一趟算“太短”：不计入平均用时、最快一次和每小时。默认 3；0 是都算",
  "/chgs valuable [金]  一件东西估价超过这么多金的记进“高价值掉落”，默认 50。清单在主窗口的页签里",
  "/chgs reset 确认  清空这个角色的历史记录、爆本计时和高价值掉落",
  "/chgs diag  最近的出错记录；这一趟拾到的东西各值多少、按什么价算的",
}

function DS.Slash(input)
  if not DS.ready then
    DS.OnLoaded()
    if not DS.ready then
      return
    end
  end
  DS.data = DS.data or DS.Data()
  local cmd, rest = tostring(input or ""):match("^(%S*)%s*(.-)$")
  cmd = (cmd or ""):lower()
  rest = DS.Trim(rest or "")
  local s = DS.db.settings
  if cmd == "" then
    DS.UI.Toggle()
  elseif cmd == "help" or cmd == "?" then
    for _, line in ipairs(HELP) do
      DS.Print(line)
    end
  elseif cmd == "hud" then
    -- /chgs hud            常驻 → 只在副本里 → 不显示，轮着切
    -- /chgs hud 常驻       直接指定：常驻、副本内、隐藏（英文也认：always / instance / off）
    local modes = { "always", "instance", "off" }
    local names = { instance = "只在副本里显示", always = "一直显示（常驻）", off = "不显示" }
    local words = { ["常驻"] = "always", ["一直"] = "always", always = "always", ["副本内"] = "instance", instance = "instance",
      ["隐藏"] = "off", ["不显示"] = "off", off = "off" }
    if rest ~= "" then
      local want = words[rest:lower()] or words[rest]
      if not want then
        DS.Print("不认识：" .. rest .. "。可以填：常驻、副本内、隐藏。")
        return
      end
      s.hud = want
    else
      for i, mode in ipairs(modes) do
        if mode == s.hud then
          s.hud = modes[i % 3 + 1]
          break
        end
      end
    end
    s.hudSet = true -- 玩家自己选的，以后改默认值也不动它
    DS.Print("面板：" .. (names[s.hud] or s.hud) .. "。点面板打开主窗口，可以拖着走。")
    DS.Refresh()
  elseif cmd == "rule" then
    local countLG, minutesLG = rest:match("^(%d+)[lL][gG]%s+(%d+)$")
    local countRG, minutesRG = rest:match("^(%d+)[rR][gG]%s+(%d+)$")
    local countG, minutesG = rest:match("^(%d+)[gG]%s+(%d+)$")
    local countR, minutesR = rest:match("^(%d+)[rR]%s+(%d+)$")
    local count, minutes = rest:match("^(%d+)%s+(%d+)$")
    if rest == "" then
      if s.lockGlobal then
        local modeDesc = s.lockByReset and string.format("最多重置 %d 次", s.limit)
          or (s.lockByLeave and string.format("出本起算 %d 次", s.limit) or string.format("最多进 %d 次", s.limit))
        DS.Print(string.format("现在的爆本规则（全账号/全副本共享）：%d 分钟内%s。改：/chgs rule 2lg 60 或 /chgs rule 5g 60", s.window, modeDesc))
      elseif s.lockByReset then
        DS.Print(string.format("现在的爆本规则：同一个副本 %d 分钟内最多重置 %d 次。改：/chgs rule 次数 分钟 或 /chgs rule 2lg 60", s.window, s.limit))
      else
        DS.Print(string.format("现在的爆本规则：同一个副本 %d 分钟内最多进 %d 次。改：/chgs rule 次数 分钟（或 /chgs rule 5g 60）", s.window, s.limit))
      end
    elseif rest == "infinite" or rest == "无限" then
      s.limit = 2
      s.window = 60
      s.lockByLeave = true
      s.lockByReset = false
      s.lockGlobal = true
      s.ruleSet = true
      DS.Print("爆本规则改成（无限服实测规则）：全本共享 60 分钟 2 次，从最终离开/重置时刻起算。")
      DS.Refresh()
    elseif rest == "classic" or rest == "怀旧" then
      s.limit = 5
      s.window = 60
      s.lockByLeave = false
      s.lockByReset = false
      s.lockGlobal = true
      s.ruleSet = true
      DS.Print("爆本规则改成（怀旧服通用规则）：全本共享 60 分钟 5 次，从进本时刻起算。")
      DS.Refresh()
    elseif countLG then
      s.limit = math.max(1, tonumber(countLG))
      s.window = math.max(1, tonumber(minutesLG))
      s.lockByLeave = true
      s.lockByReset = false
      s.lockGlobal = true
      s.ruleSet = true
      DS.Print(string.format("爆本规则改成（无限服实测规则）：全本共享 %d 分钟 %d 次，从最终离开/重置时刻起算。", s.window, s.limit))
      DS.Refresh()
    elseif countRG then
      s.limit = math.max(1, tonumber(countRG))
      s.window = math.max(1, tonumber(minutesRG))
      s.lockByReset = true
      s.lockByLeave = false
      s.lockGlobal = true
      s.ruleSet = true
      DS.Print(string.format("爆本规则改成（全号全本共享）：%d 分钟内最多重置 %d 次。", s.window, s.limit))
      DS.Refresh()
    elseif countG then
      s.limit = math.max(1, tonumber(countG))
      s.window = math.max(1, tonumber(minutesG))
      s.lockByLeave = false
      s.lockByReset = false
      s.lockGlobal = true
      s.ruleSet = true
      DS.Print(string.format("爆本规则改成（全号全本共享）：%d 分钟内最多进 %d 次（进本起算）。", s.window, s.limit))
      DS.Refresh()
    elseif countR then
      s.limit = math.max(1, tonumber(countR))
      s.window = math.max(1, tonumber(minutesR))
      s.lockByReset = true
      s.lockByLeave = false
      s.ruleSet = true
      DS.Print(string.format("爆本规则改成：%d 分钟内最多重置 %d 次（按重置次数计算）。", s.window, s.limit))
      DS.Refresh()
    elseif count then
      s.limit = math.max(1, tonumber(count))
      s.window = math.max(1, tonumber(minutes))
      s.lockByReset = false
      s.lockByLeave = false
      s.lockGlobal = false
      s.ruleSet = true -- 自己改过，以后默认值变了也不动它
      DS.Print(string.format("爆本规则改成：同一个副本 %d 分钟内最多进 %d 次。", s.window, s.limit))
      DS.Refresh()
    else
      DS.Print("用法：/chgs rule 次数 分钟（如 /chgs rule 5 60），或 /chgs rule 2g 60（无限服全本共享2次进本起算）。")
    end
  elseif cmd == "share" then
    if rest == "" then
      local words = {}
      for _, word in ipairs(s.shares) do
        words[#words + 1] = word
      end
      DS.Print("共用爆本计时的关键词：" .. (#words > 0 and table.concat(words, "、") or "没有") .. "。用法：/chgs share 关键词（再输一次取消）")
    else
      for i, word in ipairs(s.shares) do
        if word == rest then
          table.remove(s.shares, i)
          DS.Print(string.format("名字里带“%s”的副本不再共用爆本计时。", rest))
          DS.Refresh()
          return
        end
      end
      s.shares[#s.shares + 1] = rest
      DS.Print(string.format("以后名字里带“%s”的副本共用一个爆本计时。", rest))
      DS.Refresh()
    end
  elseif cmd == "cd" then
    local list = DS.LockList()
    if #list == 0 then
      DS.Print("还没有进过副本的记录。进本时会自动记下时间。")
    end
    for _, status in ipairs(list) do
      local plain = DS.LockText(status):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
      DS.Print(plain)
    end
  elseif cmd == "last" then
    local rec = DS.last or (DS.data.runs[#DS.data.runs])
    if rec then
      DS.Print("上一次：" .. DS.RunLine(rec) .. string.format("（%s）", date("%m-%d %H:%M", rec.at)))
    else
      DS.Print("还没有打完过一次副本。")
    end
  elseif cmd == "start" then
    DS.ManualStart(rest)
  elseif cmd == "stop" then
    local run = DS.data.current
    DS.manual = false
    if run then
      DS.FinishNow(run, time(), false, false)
    else
      DS.Print("现在没有在计时。")
    end
  elseif cmd == "goal" or cmd == "挑战" then
    if DS.GoalSlash then
      DS.GoalSlash(rest)
    end
  elseif cmd == "drop" then
    local run = DS.data.current
    if run then
      DS.data.current = nil
      DS.manual = false
          DS.Print(string.format("这一次（%s）没有记，丢弃了。", RunTitle(run)))
      DS.Refresh()
    end
  elseif cmd == "announce" then
    s.announce = not s.announce
    DS.Print(s.announce and "打完后会在聊天栏报一次。" or "打完后不在聊天栏报了。")
  elseif cmd == "raids" then
    s.countRaids = not s.countRaids
    DS.Print(s.countRaids and "团队副本的进本次数也记入爆本计时。" or "团队副本的进本次数不记入爆本计时。")
  elseif cmd == "reset" then
    if rest == "确认" then
      local keepMoney = (DS.lastMoney and DS.lastMoney > 0) and DS.lastMoney or KnownLedgerMoney()
      DS.data.runs, DS.data.entries, DS.data.resetLog, DS.data.blocked, DS.data.resetAt, DS.data.activeCD = {}, {}, {}, {}, {}, {}
      DS.cdRoster, DS.leftGroupInside = {}, false
      DS.ClearServerBlock()
      DS.data.valuables = {}
      DS.data.ledger = {}
      DS.data.incomes = {}
      DS.data.expenses = {}
      DS.data.matCosts = {}
      DS.data.craftQueue = {}
      DS.data.buyQueue = {}
      DS.data.trades = {}
      DS.data.raidLoot = {}
      DS.data.farms = {}
      DS.data.farm = nil
      DS.data.soldToday = nil
      DS.data.soldByDay = {}
      DS.data.ignoredUnsold = {}
      DS.data.bank = { items = {}, updatedAt = nil }
      DS.data.mail = { items = {}, gold = 0, updatedAt = nil }
      DS.data.bankPriceSnap = {}
      DS.last = nil
      DS.lastFarm = nil
      -- 清空记录后包里现有现金只作总资产与基准余额，绝不计为今日收入
      local cur = GetMoneySafe()
      if (cur == nil or cur == 0) and keepMoney and keepMoney > 0 then
        DS.lastMoney = keepMoney
        zoneMoneyPending = true
      else
        DS.lastMoney = cur
        zoneMoneyPending = false
      end
      local nowReset = time()
      local l = DS.LedgerDay(DS.PeriodKey(nowReset, "day"), true)
      if l then
        l.startMoney = DS.lastMoney
        l.lastMoney = DS.lastMoney
        l.income, l.expense, l.net = 0, 0, 0
        l.loot, l.quest, l.vendor, l.repair, l.mail, l.trade = 0, 0, 0, 0, 0, 0
      end
      DS.Print("这个角色的副本历史记录、爆本计时、高价值掉落和背包台账已经清空（背包现有金币仅保留为资产基准，不计入收入）。")
      DS.Refresh()
    else
      DS.Print("这会清空这个角色的全部历史记录、爆本计时和高价值掉落。确定的话输入 /chgs reset 确认")
    end
  elseif cmd == "farm" then
    if DS.data.farm then
      DS.FinishFarm(false)
    else
      DS.Print("当前没有正在进行的野外 Farm 统计（在野外拾取金币或物品会自动开始）。")
    end
  elseif cmd == "clean" then
    local f, rm, cb, bogus, markInt = DS.AuditAndCleanOldData(false)
    if (f or 0) == 0 and (rm or 0) == 0 and (cb or 0) == 0 and (bogus or 0) == 0 and (markInt or 0) == 0 then
      DS.Print("自检完成：没有发现异常流水、资产快照或失效银行基准。")
    end
    DS.Refresh()
  elseif cmd == "price" then
    local clearName = rest:match("^clear%s+(.+)$")
    if clearName then
      local cid = tonumber(clearName:match("|Hitem:(%d+)")) or tonumber(clearName)
      if not cid and DS.data and type(DS.data.valuables) == "table" then
        for _, v in ipairs(DS.data.valuables) do
          if (DS.ItemName(v.item) or ""):find(clearName, 1, true) then cid = tonumber(v.item); break end
        end
      end
      if cid then
        DS.SetManualPrice(cid, nil)
        DS.Print("已清除 " .. DS.ItemName(cid) .. " 的手动估价，恢复按成交价/挂单价/拍卖行当前价计算。")
      else
        DS.Print("未找到要清除的物品：" .. tostring(clearName))
      end
      return
    end
    local target, goldStr = rest:match("^(.-)%s+(%d+%.?%d*)$")
    if not target or target == "" then
      DS.Print("用法：/chgs price 物品名或ID 金币（如 /chgs price 骨火 354）；清除用 /chgs price clear 物品名")
      return
    end
    local id = tonumber(target:match("|Hitem:(%d+)")) or tonumber(target)
    if not id then
      local t = DS.Trim(target)
      for _, tbl in ipairs({ DS.data and DS.data.valuables or {}, DS.data and DS.data.incomes or {} }) do
        for _, rec in ipairs(tbl) do
          local cand = tonumber(rec.item or rec.itemID)
          if cand then
            local nm = DS.ItemName(cand) or ""
            if nm:find(t, 1, true) then id = cand; break end
          end
        end
        if id then break end
      end
    end
    if not id then
      DS.Print("未找到物品：" .. tostring(target) .. "，可拖入物品链接或直接填物品ID（如 /chgs price 1168 354）。")
      return
    end
    local gold = tonumber(goldStr) or 0
    DS.SetManualPrice(id, math.floor(gold * 10000 + 0.5))
    DS.Print(string.format("已将 %s 的参考估价设为 %s（优先级高于拍卖行扫描价）。", DS.ItemName(id), DS.Money(math.floor(gold * 10000 + 0.5))))
  elseif cmd == "scan" then
    DS.StartAHScan()
  elseif cmd == "boss" then
    local recs = DS.db and DS.db.bossRecords
    local list = {}
    if type(recs) == "table" then
      for _, r in pairs(recs) do
        list[#list + 1] = r
      end
    end
    table.sort(list, function(a, b)
      if (a.dungeon or "") ~= (b.dungeon or "") then return (a.dungeon or "") < (b.dungeon or "") end
      return (a.best or 0) < (b.best or 0)
    end)
    if #list == 0 then
      DS.Print("还没有首领击倒时长纪录。")
    else
      DS.Print(string.format("首领最快击倒纪录（共 %d 个）：", #list))
      for _, r in ipairs(list) do
        DS.Print(string.format("  [%s] %s：最快 %s（上次 %s，累计 %d 次）",
          r.dungeon or "副本", r.boss or "首领", DS.Clock(r.best or 0), DS.Clock(r.last or 0), r.kills or 1))
      end
    end
  elseif cmd == "autoreset" then
    -- 副本进去以后多久自动重置：面板上“副本计时”每一行按它倒着数
    local minutes = tonumber(rest)
    if minutes then
      s.resetMinutes = math.max(1, minutes)
      DS.Print(string.format("副本自动重置的时间改成 %d 分钟。", s.resetMinutes))
      DS.Refresh()
    else
      DS.Print(string.format("现在按 %d 分钟算（服务器自带的插件也是这么算的）。改：/chgs autoreset 分钟", tonumber(s.resetMinutes) or 30))
    end
  elseif cmd == "short" then
    -- 不到多少分钟的一趟算“太短”：不计入平均用时、最快一次和每小时
    local minutes = tonumber(rest)
    if minutes then
      s.shortMinutes = math.max(0, minutes)
      DS.Print(s.shortMinutes > 0 and string.format("以后不到 %d 分钟的不计入平均用时、最快一次和每小时。", s.shortMinutes)
        or "以后每一趟都计入平均用时、最快一次和每小时。")
      DS.Refresh()
    else
      local current = tonumber(s.shortMinutes) or 3
      DS.Print(current > 0 and string.format("现在不到 %d 分钟的算“太短”：不计入平均用时、最快一次和每小时（次数和钱的总数照算）。改：/chgs short 分钟，/chgs short 0 是都算", current)
        or "现在每一趟都计入平均用时和每小时。改：/chgs short 分钟")
    end
  elseif cmd == "valuable" then
    -- 一件东西的估价超过多少金，记进“高价值掉落”
    local gold = tonumber(rest)
    if gold then
      s.valuableGold = math.max(1, gold)
      DS.Print(string.format("以后一件东西估价超过 %d 金的，记进“高价值掉落”。", s.valuableGold))
      DS.Refresh()
    else
      local n, total = 0, 0
      for _, v in ipairs(DS.data.valuables or {}) do
        n, total = n + 1, total + (v.v or 0)
      end
      DS.Print(string.format("现在一件东西估价超过 %d 金的记进“高价值掉落”，一共记了 %d 件，预估 %s。清单在主窗口的“高价值掉落”页签里。改：/chgs valuable 金",
        tonumber(s.valuableGold) or 50, n, DS.Money(total)))
    end
  elseif cmd == "merge" then
    local n = DS.MergeSameCDRuns(tonumber(rest))
    DS.Print(n > 0 and string.format("已合并 %d 条相近的同副本记录。", n) or "没有发现需要合并的相近同副本记录。")
  elseif cmd == "archive" then
    local days = tonumber(rest) or ARCHIVE_KEEP_DAYS
    local res = DS.ArchiveOldRecords and DS.ArchiveOldRecords(days, time(), true)
    if res and res.totalArchived > 0 then
      DS.Print(string.format("归档清理完成：压缩 %d 天前的 %d 条历史记录（含 %d 次副本、%d 条流水），保留 %d 条高价值记录。",
        days, res.totalArchived, res.runsArchived, res.rowsArchived, res.keptValuables))
      DS.Refresh()
    else
      DS.Print(string.format("没有超过 %d 天的零散历史记录需要归档。", days))
    end
  elseif cmd == "bank" then
    if DS.UI and DS.UI.ShowBank then
      DS.UI.ShowBank()
    end
  elseif cmd == "craft" then
    if DS.UI and DS.UI.ShowCraftProfit then
      DS.UI.ShowCraftProfit()
    end
  elseif cmd == "gph" then
    if DS.UI and DS.UI.ShowGphRanking then
      DS.UI.ShowGphRanking()
    end
  elseif cmd == "sold" then
    local qName, qCount = rest:match("^(.-)%s+(%d+)$")
    local target = qName or rest
    local qty = tonumber(qCount) or 1
    local id = DS.ResolveUnsoldItemID(target)
    if id then
      DS.NoteSoldItem(id, qty)
      DS.Refresh()
      DS.Print(string.format("已手动核销 %s ×%d（不再计入未卖出预估）。", DS.ItemName(id), qty))
    else
      DS.Print("未找到匹配的未卖出物品。用法：/chgs sold <物品ID或名称> [数量]")
    end
  elseif cmd == "ignore" then
    if rest == "clear" then
      DS.data.ignoredUnsold = {}
      DS.Refresh()
      DS.Print("已清空未卖出物品的忽略估价列表。")
    elseif rest == "list" or rest == "" then
      local n = 0
      for id in pairs(DS.data.ignoredUnsold or {}) do
        n = n + 1
        DS.Print("  忽略估价：" .. DS.ItemName(id) .. "（ID " .. tostring(id) .. "）")
      end
      if n == 0 then
        DS.Print("当前没有被忽略估价的物品。用法：/chgs ignore <物品ID或名称>（再输一次取消；/chgs ignore clear 清空）")
      end
    else
      local id = DS.ResolveUnsoldItemID(rest)
      if id then
        local on = DS.IgnoreUnsoldItem(id)
        DS.Print((on and "已忽略未卖出估价：" or "已恢复未卖出估价：") .. DS.ItemName(id))
      else
        DS.Print("未找到匹配物品。用法：/chgs ignore <物品ID或名称>")
      end
    end
  elseif cmd == "center" or cmd == "pos" then
    if DS.UI and DS.UI.ResetPos then
      DS.UI.ResetPos()
    end
    DS.Print("面板和主窗口位置已重置到屏幕中央，并设为常驻显示。")
  elseif cmd == "diag" then
    DS.Print(string.format("版本 %s，角色 %s，记录 %d 条", DS.VERSION, DS.key or "?", #DS.data.runs))
    local bag = DS.BagLedger("today")
    if bag.hasData then
      DS.Print(string.format("今日收入 %s，今日花费 %s（净变化 %s；拾取 %s，任务 %s，卖店 %s，修理 %s，邮件/AH %s，交易 %s）",
        DS.Money(bag.income, true), DS.Money(bag.expense), DS.Money(bag.net, true),
        DS.Money(bag.loot, true), DS.Money(bag.quest, true), DS.Money(bag.vendor, true),
        DS.Money(bag.repair, true), DS.Money(bag.mail, true), DS.Money(bag.trade, true)))
    end
    local live = DS.data.current
    for _, line in ipairs(DS.LootLines(live or DS.last or DS.data.runs[#DS.data.runs], live and "这一趟" or "上一趟")) do
      DS.Print(line)
    end
    for _, line in ipairs(errors) do
      DS.Print(line)
    end
  elseif cmd == "goal" or cmd == "挑战" then
    if DS.GoalSlash then
      DS.GoalSlash(rest)
    end
  elseif cmd == "drop" then
    local sub = DS.Trim(rest or "")
    if sub == "" then
      if DS.UI and DS.UI.ToggleDropWatch then
        DS.UI.ToggleDropWatch()
      end
    elseif sub == "toggle" or sub == "hud" then
      local s = DS.db and DS.db.settings
      if s then
        s.dropWatchShow = not (s.dropWatchShow ~= false)
        if DS.UI and DS.UI.RefreshDropWatchHUD then DS.UI.RefreshDropWatchHUD() end
        DS.Print("掉落追踪悬浮卡：" .. (s.dropWatchShow and "已显示" or "已隐藏"))
      end
    else
      local arg = sub:match("^add%s+(.+)$") or sub
      local entry, err = DS.AddDropWatch(arg)
      if entry then
        DS.Print("已添加掉落监控：" .. (entry.name or tostring(entry.itemID or "?")) .. "（悬浮卡已开启）")
        if DS.UI and DS.UI.RefreshDropWatchHUD then DS.UI.RefreshDropWatchHUD() end
        if DS.UI and DS.UI.RefreshDropWatch then DS.UI.RefreshDropWatch() end
      else
        DS.Print("添加掉落监控失败：" .. (err or "请输入物品名、物品ID或物品链接"))
      end
    end
  elseif cmd == "sync" then
    if rest == "check" or rest == "fix" then
      local fixed = DS.EnsureSyncMeta and DS.EnsureSyncMeta(true) or 0
      DS.Print(string.format("同步校验完成：已补齐 %d 条缺失 uid 的历史记录。", fixed))
    end
    local st = DS.SyncStatus and DS.SyncStatus() or nil
    if st then
      DS.Print(string.format("同步状态：设备 %s | HEAD %s | 更新于 %s",
        st.deviceId, st.head, st.updatedAt > 0 and date("%Y-%m-%d %H:%M:%S", st.updatedAt) or "未记录"))
      DS.Print(string.format("本地记录：副本 %d · 收入 %d · 支出 %d · 交易 %d · 掉落 %d · 野外 %d · 首领 %d | 墓碑 %d",
        st.counts.runs, st.counts.incomes, st.counts.expenses, st.counts.trades,
        st.counts.valuables, st.counts.farms, st.counts.bossKills, st.tombstones))
    else
      DS.Print("同步元数据尚未初始化。")
    end
    if #errors == 0 then
      DS.Print("没有出过错。")
    end
  else
    DS.Print("不认识这个命令：" .. cmd .. "。输入 /chgs help 查看全部命令。")
  end
end

-- 手动开始：自动计时不灵的时候用。人在副本里就按这个副本算（和自动计时一样记难度、分区编号）；
-- 不在副本里就用所在区域的名字；都没有就叫“副本”。name 是自己起的名字（/chgs start 名字）
function DS.ManualStart(name)
  local run = DS.data.current
  if run then
    DS.FinishNow(run, time(), false, false)
  end
  local info = Where()
  local inInstance = info ~= nil
  local zone = DS.Trim(ZoneText(GetRealZoneText))
  if not info then
    -- 类型记成 none：按副本汇总、爆本计时都知道它不是副本
    info = { name = (zone ~= "" and zone) or "副本", type = "none", diff = "" }
  end
  if name ~= "" then
    info.name = name
  end
  DS.manual = true
  if inInstance then
    -- 在副本里手动开始：和自动开始一样，算一次进本（爆本要算）
    Begin(info, false)
  else
    -- 在副本外面手动开始（比如给自己计时，看打个野外的点收益多少）：不算进本，也不进爆本计时
    -- （爆本计时是给副本用的，把“贫瘠之地”列进去只会碍事）
    Begin(info, false, true)
    DS.Print(string.format("开始计时：%s（手动）。", RunTitle(DS.data.current)))
  end
  DS.data.current.manual = true
  DS.Refresh()
end

SLASH_CHGOLDSTATS1 = "/chgs"
SlashCmdList.CHGOLDSTATS = DS.Try("命令", function(msg)
  DS.Slash(msg)
end)

-- ---------------------------------------------------------------------------
-- 附魔成本计算与拍卖行采购辅助（内置经典/无限服常用附魔配方与材料）
-- ---------------------------------------------------------------------------
DS.ENCHANT_RECIPES = {
  { id = 20034, name = "附魔武器 - 十字军", mats = { { 14344, 4 }, { 12811, 2 } } },
  { id = 20030, name = "附魔武器 - 灼热武器", mats = { { 11177, 4 }, { 7078, 1 } } },
  { id = 20029, name = "附魔武器 - 冰寒", mats = { { 11177, 4 }, { 7080, 1 }, { 7082, 1 }, { 13467, 1 } } },
  { id = 23800, name = "附魔武器 - 敏捷", mats = { { 14344, 6 }, { 16203, 6 }, { 16204, 4 }, { 7082, 2 } } },
  { id = 27837, name = "附魔双手武器 - 强效敏捷", mats = { { 14344, 10 }, { 16203, 6 }, { 16204, 14 }, { 7082, 4 } } },
  { id = 22749, name = "附魔武器 - 法术能量", mats = { { 14344, 4 }, { 16203, 12 }, { 7078, 4 }, { 7080, 4 }, { 7082, 4 }, { 13926, 2 } } },
  { id = 22750, name = "附魔武器 - 治疗能量", mats = { { 14344, 4 }, { 16203, 8 }, { 12803, 6 }, { 7080, 6 }, { 12811, 1 } } },
  { id = 23803, name = "附魔武器 - 强效智力", mats = { { 14344, 15 }, { 16203, 12 }, { 16204, 20 } } },
  { id = 23804, name = "附魔武器 - 强效精神", mats = { { 14344, 10 }, { 16203, 8 }, { 16204, 15 } } },
  { id = 20025, name = "附魔胸甲 - 强效属性", mats = { { 14344, 4 }, { 16204, 15 }, { 16203, 10 } } },
  { id = 20026, name = "附魔胸甲 - 极效生命", mats = { { 16204, 6 }, { 14343, 1 } } },
  { id = 20028, name = "附魔胸甲 - 极效法力", mats = { { 16203, 3 }, { 14343, 1 } } },
  { id = 20010, name = "附魔护腕 - 超强力量", mats = { { 16203, 6 }, { 16204, 6 } } },
  { id = 20011, name = "附魔护腕 - 超强耐力", mats = { { 16204, 15 } } },
  { id = 20008, name = "附魔护腕 - 强效智力", mats = { { 16203, 3 } } },
  { id = 23802, name = "附魔护腕 - 治疗能量", mats = { { 14344, 2 }, { 16203, 4 }, { 16204, 20 }, { 12803, 6 } } },
  { id = 23801, name = "附魔护腕 - 法力回复", mats = { { 16204, 16 }, { 16203, 4 }, { 7080, 2 } } },
  { id = 13890, name = "附魔靴子 - 初级速度", mats = { { 11177, 1 }, { 7909, 1 } } },
  { id = 20020, name = "附魔靴子 - 强效耐力", mats = { { 16204, 10 } } },
  { id = 20023, name = "附魔靴子 - 强效敏捷", mats = { { 16203, 8 } } },
  { id = 25080, name = "附魔手套 - 超强敏捷", mats = { { 20725, 3 }, { 14344, 3 }, { 7082, 3 } } },
  { id = 25078, name = "附魔手套 - 火焰能量", mats = { { 20725, 2 }, { 14344, 10 }, { 7078, 4 } } },
  { id = 25073, name = "附魔手套 - 暗影能量", mats = { { 20725, 2 }, { 14344, 10 }, { 12808, 6 } } },
  { id = 25074, name = "附魔手套 - 冰霜能量", mats = { { 20725, 2 }, { 14344, 10 }, { 7080, 4 } } },
  { id = 25079, name = "附魔手套 - 治疗能量", mats = { { 20725, 3 }, { 14344, 8 }, { 12811, 1 } } },
  { id = 20013, name = "附魔手套 - 强效力量", mats = { { 16203, 4 }, { 16204, 4 } } },
  { id = 20012, name = "附魔手套 - 强效敏捷", mats = { { 16202, 1 }, { 16204, 1 } } },
  { id = 13947, name = "附魔手套 - 骑乘速度", mats = { { 11084, 2 }, { 11176, 3 } } },
  { id = 25086, name = "附魔披风 - 狡诈", mats = { { 20725, 4 }, { 14344, 8 }, { 12753, 2 } } },
  { id = 20014, name = "附魔披风 - 强效抗性", mats = { { 16202, 2 }, { 12809, 1 }, { 7078, 1 }, { 7080, 1 }, { 7076, 1 }, { 7082, 1 } } },
  { id = 13882, name = "附魔披风 - 次级敏捷", mats = { { 11174, 2 } } },
  { id = 20017, name = "附魔盾牌 - 强效耐力", mats = { { 16204, 10 } } },
}

function DS.FindEnchantRecipe(nameOrLink, spellID)
  local sid = tonumber(spellID)
  if sid then
    for _, r in ipairs(DS.ENCHANT_RECIPES) do
      if r.id == sid then return r end
    end
  end
  if not Text(nameOrLink) or nameOrLink == "" then return nil end
  local plain = tostring(nameOrLink):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h%[(.-)%]|h", "%1")
  plain = DS.Trim(plain:gsub("^公式：", ""):gsub("^Formula:%s*", ""))
  if plain == "" then return nil end
  for _, r in ipairs(DS.ENCHANT_RECIPES) do
    if r.name == plain or plain:find(r.name, 1, true) then
      return r
    end
  end
  return nil
end

function DS.CalcEnchantCost(recipe)
  if not recipe or type(recipe.mats) ~= "table" then return nil end
  local bag = DS.BagCounts and DS.BagCounts() or {}
  local mats, totalCost, missingCost, allReady = {}, 0, 0, true
  for _, m in ipairs(recipe.mats) do
    local id, req = m[1], m[2]
    local unit = (DS.CurrentAssetPrice and DS.CurrentAssetPrice(id)) or (DS.ItemPrice and DS.ItemPrice(id)) or 0
    local have = bag[id] or 0
    local need = math.max(0, req - have)
    if need > 0 then allReady = false end
    local sub = unit * req
    totalCost = totalCost + sub
    missingCost = missingCost + unit * need
    mats[#mats + 1] = {
      id = id,
      name = DS.ItemName and DS.ItemName(id) or ("物品" .. id),
      req = req,
      have = have,
      need = need,
      unit = unit,
      sub = sub,
    }
  end
  return {
    recipe = recipe,
    mats = mats,
    totalCost = totalCost,
    missingCost = missingCost,
    allReady = allReady,
  }
end

-- ---------------------------------------------------------------------------
-- 满级角色团本 CD 自动采集与全账号汇总
-- ---------------------------------------------------------------------------
function DS.UpdateRaidCDs()
  if not DS.ready or not DS.data then return end
  local now = time()
  if type(UnitLevel) == "function" then
    local okL, lvl = pcall(UnitLevel, "player")
    if okL and DS.Usable(lvl) and tonumber(lvl) then
      DS.data.level = tonumber(lvl)
    end
  end
  if type(UnitClass) == "function" then
    local okC, _, cls = pcall(UnitClass, "player")
    if okC and Text(cls) then
      DS.data.class = cls
    end
  end
  if type(GetNumSavedInstances) ~= "function" or type(GetSavedInstanceInfo) ~= "function" then
    return
  end
  local okN, count = pcall(GetNumSavedInstances)
  if not okN or not tonumber(count) then return end
  local list = {}
  for i = 1, tonumber(count) do
    local okI, name, id, reset, _, locked, _, _, isRaid, _, diffName, numEnc, progress = pcall(GetSavedInstanceInfo, i)
    if okI and Text(name) and name ~= "" and isRaid and locked and tonumber(reset) and tonumber(reset) > 0 then
      list[#list + 1] = {
        name = name,
        id = tonumber(id),
        expiresAt = now + tonumber(reset),
        progress = tonumber(progress) or 0,
        total = tonumber(numEnc) or 0,
        diff = Text(diffName) and diffName or "",
      }
    end
  end
  DS.data.raidCDs = list
  DS.data.raidCDUpdatedAt = now
end

function DS.AllRaidCDs(now)
  now = now or time()
  local out = {}
  local chars = (DS.db and type(DS.db.chars) == "table") and DS.db.chars or {}
  if not next(chars) and DS.data then
    chars = { [DS.CharKey and DS.CharKey() or "当前角色"] = DS.data }
  end
  local curKey = DS.CharKey and DS.CharKey() or nil
  for k, cd in pairs(chars) do
    if type(cd) == "table" then
      local lvl = tonumber(cd.level) or 0
      local active = {}
      for _, r in ipairs(type(cd.raidCDs) == "table" and cd.raidCDs or {}) do
        if type(r) == "table" and (tonumber(r.expiresAt) or 0) > now then
          active[#active + 1] = r
        end
      end
      if lvl >= 60 or #active > 0 then
        local short = DS.DisplayCharName(k)
        out[#out + 1] = {
          key = k,
          name = short,
          level = lvl,
          class = cd.class,
          isCur = (cd == DS.data) or (curKey and k == curKey),
          cds = active,
          updatedAt = cd.raidCDUpdatedAt,
        }
      end
    end
  end
  table.sort(out, function(a, b)
    if a.isCur ~= b.isCur then return a.isCur end
    if #a.cds ~= #b.cds then return #a.cds > #b.cds end
    return a.name < b.name
  end)
  return out
end

-- ---------------------------------------------------------------------------
-- 物品掉落率统计（Drop Watch）：支持任意物品自由添加监控、多源击杀去重、掉率与每小时效率
-- ---------------------------------------------------------------------------

local dwSeenKills = {}      -- [去重键] = 记录时间戳（10 分钟窗口防重复计数）
local dwAliveHostile = {}   -- [guid或名字] = 最近看到活着的敌对单位时间（防止选中/鼠标滑过旧尸体误计）
local dwPartyKillActive = false -- 若客户端触发过 PARTY_KILL，则作为权威主计数源
local dwLastHostileName     -- 最近交战或选中的敌对怪物名称
local dwLastHostileAt = 0   -- 最近记录敌对怪物名的时间戳
local dwLastLootMobName     -- 最近拾取的尸体怪物名称
local dwLastLootMobAt = 0
local dwLootItemMob = {}    -- [itemID] = { name = 怪物名, at = 时间戳 }（LOOT_OPENED 精确绑定掉落怪）

local function DWPruneSeen(now)
  for k, t in pairs(dwSeenKills) do
    if (now - (t or 0)) > 600 then
      dwSeenKills[k] = nil
    end
  end
  for k, t in pairs(dwAliveHostile) do
    if (now - (t or 0)) > 180 then
      dwAliveHostile[k] = nil
    end
  end
end

local function DWCleanMobName(raw)
  if not Text(raw) then return nil end
  local s = DS.Trim(raw)
  if s == "" or s == UNKNOWNOBJECT then return nil end
  return s
end

local function DWSplitFilter(filterStr)
  local out = {}
  local s = DS.Trim(tostring(filterStr or ""))
  if s == "" then return out end
  s = s:gsub("、", ","):gsub("，", ","):gsub(";", ","):gsub("；", ",")
  for part in s:gmatch("[^,]+") do
    local p = DS.Trim(part)
    if p ~= "" then
      out[#out + 1] = p
    end
  end
  return out
end

local function DWMobMatches(entry, mobName)
  local filters = DWSplitFilter(entry.mobFilter)
  if #filters == 0 then
    return true
  end
  if not Text(mobName) or mobName == "" then
    return false
  end
  for _, f in ipairs(filters) do
    if mobName:find(f, 1, true) then
      return true
    end
  end
  return false
end

local function DWRecordMob(entry, mobName)
  local m = DWCleanMobName(mobName)
  if not m then return end
  entry.mobs = type(entry.mobs) == "table" and entry.mobs or {}
  for _, ex in ipairs(entry.mobs) do
    if ex == m then return end
  end
  if #entry.mobs < 8 then
    entry.mobs[#entry.mobs + 1] = m
  end
end

local function DWRecordMobDrop(entry, mobName, qty)
  local m = DWCleanMobName(mobName)
  if not m then return end
  DWRecordMob(entry, m)
  entry.mobDrops = type(entry.mobDrops) == "table" and entry.mobDrops or {}
  entry.mobDrops[m] = (tonumber(entry.mobDrops[m]) or 0) + (tonumber(qty) or 1)
end

-- 输出按掉落数降序排列的怪物来源摘要（如：裂盾刺客×3、黑石斥候×2）
function DS.FormatDropWatchMobs(entry, maxCount)
  if not entry then return "" end
  local md = type(entry.mobDrops) == "table" and entry.mobDrops or nil
  local arr = {}
  if md then
    for nm, cnt in pairs(md) do
      if type(nm) == "string" and nm ~= "" and (tonumber(cnt) or 0) > 0 then
        arr[#arr + 1] = { name = nm, cnt = tonumber(cnt) or 0 }
      end
    end
  end
  if #arr > 0 then
    table.sort(arr, function(a, b)
      if a.cnt ~= b.cnt then return a.cnt > b.cnt end
      return a.name < b.name
    end)
    local out = {}
    local lim = maxCount and math.min(maxCount, #arr) or #arr
    for i = 1, lim do
      out[#out + 1] = string.format("%s×%d", arr[i].name, arr[i].cnt)
    end
    if maxCount and #arr > maxCount then
      out[#out + 1] = "…"
    end
    return table.concat(out, "、")
  end
  if type(entry.mobs) == "table" and #entry.mobs > 0 then
    local out = {}
    local lim = maxCount and math.min(maxCount, #entry.mobs) or #entry.mobs
    for i = 1, lim do
      out[#out + 1] = entry.mobs[i]
    end
    return table.concat(out, "、")
  end
  return ""
end

function DS.DropWatchList()
  if not DS.db then return {} end
  if type(DS.db.dropWatches) ~= "table" then
    DS.db.dropWatches = {}
  end
  return DS.db.dropWatches
end

local function DWBelongsToCurrentChar(e)
  if not e then return false end
  if not e.char or e.char == "" or not DS.key or DS.key == "" then return true end
  return e.char == DS.key
end

function DS.HasActiveDropWatch()
  local list = DS.DropWatchList()
  for _, e in ipairs(list) do
    if e and not e.paused and DWBelongsToCurrentChar(e) then
      return true
    end
  end
  return false
end

local function DWResolveItemInput(input)
  local raw = DS.Trim(tostring(input or ""))
  if raw == "" then return nil, nil, nil end
  local linkID = tonumber(raw:match("|Hitem:(%-?%d+)"))
  local linkName = raw:match("|h%[(.-)%]|h")
  local pureID = tonumber(raw)
  local id = linkID or pureID
  local name = linkName
  local icon = nil
  if id then
    local info = DS.GetItemInfo and DS.GetItemInfo(id)
    if info then
      if (not name or name == "") and Text(info.name) then name = info.name end
      if Text(info.icon) or type(info.icon) == "number" then icon = info.icon end
    end
    if not icon and type(C_Item) == "table" and type(C_Item.GetItemIconByID) == "function" then
      local ok, ic = pcall(C_Item.GetItemIconByID, id)
      if ok and DS.Usable(ic) then icon = ic end
    end
    if not icon and type(GetItemIcon) == "function" then
      local ok, ic = pcall(GetItemIcon, id)
      if ok and DS.Usable(ic) then icon = ic end
    end
    if not name or name == "" then
      name = "物品 #" .. tostring(id)
    end
    return id, name, icon
  end
  -- 纯物品名称输入：尝试从本地缓存/背包/链接查询 ID
  local cleanName = raw:gsub("^%[", ""):gsub("%]$", "")
  if cleanName == "" then return nil, nil, nil end
  if type(C_Item) == "table" and type(C_Item.GetItemInfo) == "function" then
    local ok, n, lnk, _, _, _, _, _, _, _, tex = pcall(C_Item.GetItemInfo, cleanName)
    if ok and Text(n) then
      name = n
      if Text(lnk) then id = tonumber(lnk:match("|Hitem:(%-?%d+)")) end
      if DS.Usable(tex) then icon = tex end
    end
  elseif type(GetItemInfo) == "function" then
    local ok, n, lnk, _, _, _, _, _, _, _, tex = pcall(GetItemInfo, cleanName)
    if ok and Text(n) then
      name = n
      if Text(lnk) then id = tonumber(lnk:match("|Hitem:(%-?%d+)")) end
      if DS.Usable(tex) then icon = tex end
    end
  end
  return id, (name or cleanName), icon
end

function DS.AddDropWatch(input, mobFilter)
  local id, name, icon = DWResolveItemInput(input)
  if not id and (not name or name == "") then
    return nil, "请输入有效的物品名称、物品 ID 或 Shift+点击物品链接"
  end
  local list = DS.DropWatchList()
  for _, e in ipairs(list) do
    if (id and e.itemID and tonumber(e.itemID) == tonumber(id)) or (not id and e.name == name) then
      e.showCard = true
      if mobFilter and DS.Trim(mobFilter) ~= "" then
        e.mobFilter = DS.Trim(mobFilter)
      end
      if DS.db and DS.db.settings then DS.db.settings.dropWatchShow = true end
      return e
    end
  end
  local now = time()
  local entry = {
    id = "dw_" .. tostring(now) .. "_" .. tostring(math.random(100, 999)),
    itemID = id,
    name = name,
    icon = icon,
    kills = 0,
    drops = 0,
    elapsed = 0,
    paused = false,
    startedAt = now,
    lastActiveAt = now,
    mobs = {},
    mobFilter = DS.Trim(tostring(mobFilter or "")),
    showCard = true,
    char = DS.key,
  }
  list[#list + 1] = entry
  if DS.db and DS.db.settings then DS.db.settings.dropWatchShow = true end
  return entry
end

function DS.FindDropWatch(id)
  for i, e in ipairs(DS.DropWatchList()) do
    if e and e.id == id then return e, i end
  end
  return nil, nil
end

function DS.RemoveDropWatch(id)
  local list = DS.DropWatchList()
  for i = #list, 1, -1 do
    if list[i] and list[i].id == id then
      table.remove(list, i)
      return true
    end
  end
  return false
end

function DS.ResetDropWatch(id)
  local e = DS.FindDropWatch(id)
  if not e then return false end
  local now = time()
  e.kills = 0
  e.drops = 0
  e.elapsed = 0
  e.startedAt = now
  e.lastActiveAt = now
  e.mobs = {}
  e.mobDrops = {}
  e.questDoneNotified = nil
  return true
end

function DS.ToggleDropWatchPause(id)
  local e = DS.FindDropWatch(id)
  if not e then return nil end
  local now = time()
  e.paused = not e.paused
  e.lastActiveAt = now
  e.manualStopAt = e.paused and now or nil
  return e.paused
end

function DS.ToggleDropWatchCard(id)
  local e = DS.FindDropWatch(id)
  if not e then return nil end
  e.showCard = (e.showCard == false) and true or false
  e.manualStopAt = (e.showCard == false) and time() or nil
  return e.showCard
end

function DS.SetDropWatchFilter(id, mobFilter)
  local e = DS.FindDropWatch(id)
  if not e then return false end
  e.mobFilter = DS.Trim(tostring(mobFilter or ""))
  return true
end

function DS.AdjustDropWatch(id, killDelta, dropDelta)
  local e = DS.FindDropWatch(id)
  if not e then return false end
  if killDelta and killDelta ~= 0 then
    e.kills = math.max(0, (tonumber(e.kills) or 0) + killDelta)
  end
  if dropDelta and dropDelta ~= 0 then
    e.drops = math.max(0, (tonumber(e.drops) or 0) + dropDelta)
  end
  return true
end

function DS.DropWatchHUDList(showAllChars)
  local out = {}
  if DS.db and DS.db.settings and DS.db.settings.dropWatchShow == false then
    return out
  end
  for _, e in ipairs(DS.DropWatchList()) do
    if e and e.showCard ~= false and (showAllChars or DWBelongsToCurrentChar(e)) then
      out[#out + 1] = e
    end
  end
  return out
end

function DS.DropWatchStats(e)
  local kills = math.max(0, tonumber(e and e.kills) or 0)
  local drops = math.max(0, tonumber(e and e.drops) or 0)
  local elapsed = math.max(0, tonumber(e and e.elapsed) or 0)
  local rate = kills > 0 and (drops / kills * 100) or 0
  local perHour = elapsed > 0 and (drops / (elapsed / 3600)) or 0
  return kills, drops, elapsed, rate, perHour
end

-- 查询某监控物品当前的背包与银行库存数量（实时读背包 API + 银行缓存兜底）
function DS.DropWatchStock(itemID)
  local id = tonumber(itemID)
  if not id then return 0, 0, 0 end
  local bagCnt, bankCnt = 0, 0
  local fn = (type(C_Item) == "table" and type(C_Item.GetItemCount) == "function" and C_Item.GetItemCount)
    or (type(GetItemCount) == "function" and GetItemCount)
  if fn then
    local ok1, b = pcall(fn, id, false)
    if ok1 and tonumber(b) then bagCnt = math.max(0, math.floor(tonumber(b))) end
    local ok2, t = pcall(fn, id, true)
    if ok2 and tonumber(t) then
      local diff = math.floor(tonumber(t)) - bagCnt
      if diff > 0 then bankCnt = diff end
    end
  end
  if bankCnt == 0 and DS.data and type(DS.data.bank) == "table" and type(DS.data.bank.items) == "table" then
    local cached = tonumber(DS.data.bank.items[tostring(id)] or DS.data.bank.items[id]) or 0
    if cached > 0 then bankCnt = math.floor(cached) end
  end
  return bagCnt, bankCnt, bagCnt + bankCnt
end

-- 查询任务日志中是否存在包含该物品名的任务目标（兼容 C_QuestLog 与旧版 API，带 3 秒轻量缓存）
local dwQuestCache, dwQuestCacheAt, dwQuestCacheValid = {}, 0, false
local function DWScanQuestObjectives()
  local now = time()
  if dwQuestCacheValid and (now - dwQuestCacheAt) < 3 then
    return dwQuestCache
  end
  dwQuestCacheAt = now
  dwQuestCacheValid = true
  local res = {}
  local function addObj(qTitle, text, fulfilled, required, finished)
    if not Text(text) or text == "" then return end
    local f, r = tonumber(fulfilled), tonumber(required)
    if (not f or not r) then
      local mf, mr = text:match("(%d+)%s*/%s*(%d+)")
      if mf and mr then f, r = tonumber(mf), tonumber(mr) end
    end
    if f and r and r > 0 then
      res[#res + 1] = {
        questTitle = Text(qTitle) and qTitle or "",
        text = text,
        fulfilled = f,
        required = r,
        finished = (finished == true) or (f >= r),
      }
    end
  end
  if type(C_QuestLog) == "table" and type(C_QuestLog.GetNumQuestLogEntries) == "function" then
    local okN, num = pcall(C_QuestLog.GetNumQuestLogEntries)
    if okN and tonumber(num) then
      for i = 1, num do
        local okI, info = pcall(C_QuestLog.GetInfo, i)
        if okI and type(info) == "table" and not info.isHeader and info.questID then
          local okO, objs = pcall(C_QuestLog.GetQuestObjectives, info.questID)
          if okO and type(objs) == "table" then
            for _, o in ipairs(objs) do
              if type(o) == "table" then
                addObj(info.title, o.text, o.numFulfilled, o.numRequired, o.finished)
              end
            end
          end
        end
      end
    end
  elseif type(GetNumQuestLogEntries) == "function" and type(GetQuestLogLeaderBoard) == "function" then
    local okN, num = pcall(GetNumQuestLogEntries)
    if okN and tonumber(num) then
      for i = 1, num do
        local okT, title, _, _, isHeader = pcall(GetQuestLogTitle, i)
        if okT and not isHeader then
          local okL, numObj = pcall(GetNumQuestLeaderBoards, i)
          if okL and tonumber(numObj) then
            for j = 1, numObj do
              local okO, text, _, finished = pcall(GetQuestLogLeaderBoard, j, i)
              if okO then addObj(title, text, nil, nil, finished) end
            end
          end
        end
      end
    end
  end
  dwQuestCache = res
  return res
end

function DS.DropWatchQuestInfo(itemName)
  local nm = DS.Trim(tostring(itemName or ""))
  if nm == "" then return nil end
  for _, o in ipairs(DWScanQuestObjectives()) do
    if o.text and o.text:find(nm, 1, true) then
      return o
    end
  end
  return nil
end

function DS.CheckDropWatchQuestDone(e)
  if not e or e.paused or not e.name then return end
  local q = DS.DropWatchQuestInfo(e.name)
  if not q then return end
  if q.finished then
    if not e.questDoneNotified then
      e.questDoneNotified = true
      local msg = string.format("任务物品已齐：%s（%d/%d）· 可点击 [停] 停止监控",
        tostring(e.name), q.fulfilled, q.required)
      DS.Print("|cff34d399" .. msg .. "|r" .. (q.questTitle ~= "" and ("  [" .. q.questTitle .. "]") or ""))
      if UIErrorsFrame and type(UIErrorsFrame.AddMessage) == "function" then
        pcall(UIErrorsFrame.AddMessage, UIErrorsFrame, msg, 0.2, 1.0, 0.55, 1.0)
      end
      if (not DS.db or not DS.db.settings or DS.db.settings.soundAlert ~= false) and type(PlaySound) == "function" then
        pcall(PlaySound, 8959, "Master")
      end
    end
  else
    -- 任务进度未满时允许下次满额再次提醒
    e.questDoneNotified = nil
  end
end

local function DWCountKill(guid, mobName, now)
  if not DS.HasActiveDropWatch() then return end
  now = now or time()
  DWPruneSeen(now)
  local cleanName = DWCleanMobName(mobName)
  local key
  if Text(guid) and guid ~= "" then
    key = "g:" .. guid
  elseif cleanName then
    key = "n:" .. cleanName .. ":" .. tostring(math.floor(now / 3))
  else
    key = "u:" .. tostring(math.floor(now / 2))
  end
  if dwSeenKills[key] then
    return
  end
  dwSeenKills[key] = now
  if cleanName then
    dwLastHostileName = cleanName
    dwLastHostileAt = now
  end
  local changed = false
  for _, e in ipairs(DS.DropWatchList()) do
    if e and not e.paused and DWBelongsToCurrentChar(e) then
      if DWMobMatches(e, cleanName) then
        e.kills = (tonumber(e.kills) or 0) + 1
        if cleanName then DWRecordMob(e, cleanName) end
        changed = true
      end
    end
  end
  if changed and DS.UI then
    if DS.UI.RefreshDropWatchHUD then DS.UI.RefreshDropWatchHUD() end
    if DS.UI.RefreshDropWatch then DS.UI.RefreshDropWatch() end
  end
end

local function DWIsCritter(unit)
  if type(UnitCreatureType) ~= "function" then return false end
  local ok, ct = pcall(UnitCreatureType, unit)
  if ok and Text(ct) then
    return ct == "Critter" or ct == "小动物" or ct == "非战斗宠物" or ct == "Non-combat Pet"
  end
  return false
end

local function DWCheckUnitKill(unit)
  if not DS.HasActiveDropWatch() or unit ~= "target" then return end
  local now = time()
  DWPruneSeen(now)
  local okE, exists = pcall(UnitExists, unit)
  if not okE or not DS.Usable(exists) or not exists then return end
  local okP, isPlayer = pcall(UnitIsPlayer, unit)
  if okP and DS.Usable(isPlayer) and isPlayer then return end
  if DWIsCritter(unit) then return end
  local okA, canAtk = pcall(UnitCanAttack, "player", unit)
  if not (okA and DS.Usable(canAtk) and canAtk) then return end
  local okN, rawName = pcall(UnitName, unit)
  local mobName = (okN and DWCleanMobName(rawName)) or nil
  local guid = nil
  if type(UnitGUID) == "function" then
    local okG, g = pcall(UnitGUID, unit)
    if okG and DS.Usable(g) and type(g) == "string" and g ~= "" then
      guid = g
    end
  end
  local aliveKey = guid or mobName
  local okD, isDead = pcall(UnitIsDead, unit)
  local dead = okD and DS.Usable(isDead) and isDead
  if not dead then
    -- 仅记录“亲眼见过它是活着的敌对怪”
    if aliveKey then dwAliveHostile[aliveKey] = now end
    if mobName then
      dwLastHostileName = mobName
      dwLastHostileAt = now
    end
    return
  end
  -- 已死亡：若客户端支持 PARTY_KILL 且已触发过，交由 PARTY_KILL 统一计数防重
  if dwPartyKillActive then return end
  -- 必须确认此前亲眼见过它是活着的敌对怪，严禁把地上早已躺着的旧尸体算成击杀！
  if not aliveKey or not dwAliveHostile[aliveKey] then
    return
  end
  dwAliveHostile[aliveKey] = nil
  DWCountKill(guid, mobName, now)
end

function DS.OnDropWatchTarget()
  DWCheckUnitKill("target")
end

function DS.OnDropWatchMouseover()
  -- 故意留空：鼠标滑过地上旧尸体绝不应计为击杀
end

function DS.OnDropWatchPartyKill(_, targetGUID)
  if not DS.HasActiveDropWatch() then return end
  dwPartyKillActive = true
  local g = (DS.Usable(targetGUID) and type(targetGUID) == "string" and targetGUID ~= "") and targetGUID or nil
  local mobName = (time() - (dwLastHostileAt or 0) <= 6) and dwLastHostileName or nil
  DWCountKill(g, mobName, time())
end

local function DWHasAnyCharDropWatch()
  local list = DS.DropWatchList()
  for _, e in ipairs(list) do
    if e and DWBelongsToCurrentChar(e) then
      return true
    end
  end
  return false
end

-- 判断该怪物是否曾是此监控条目的已知掉落怪 / 过滤怪
local function DWMobWasMonitored(e, mobName)
  local m = DWCleanMobName(mobName)
  if not e or not m then return false end
  -- 1. 优先匹配曾经实际掉落过该物品的怪（最精准）
  local hasDropMobs = false
  if type(e.mobDrops) == "table" then
    for nm, cnt in pairs(e.mobDrops) do
      if type(nm) == "string" and nm ~= "" and (tonumber(cnt) or 0) > 0 then
        hasDropMobs = true
        if nm == m then return true end
      end
    end
  end
  -- 2. 匹配用户明确填写的过滤怪
  local filters = DWSplitFilter(e.mobFilter)
  if #filters > 0 then
    return DWMobMatches(e, m)
  end
  -- 3. 尚未记录过实际掉落来源时，兜底匹配曾经击杀记录过的怪
  if not hasDropMobs and type(e.mobs) == "table" then
    for _, nm in ipairs(e.mobs) do
      if nm == m then return true end
    end
  end
  return false
end

-- 判断条目是否允许自动唤醒（排除任务已收集齐、以及 15 秒内刚刚手动关闭/暂停防误弹）
local function DWCanAutoWake(e, now)
  if not e or not DWBelongsToCurrentChar(e) then return false end
  local hudOff = DS.db and DS.db.settings and DS.db.settings.dropWatchShow == false
  if not e.paused and e.showCard ~= false and not hudOff then
    return false
  end
  local stopAt = tonumber(e.manualStopAt) or 0
  if stopAt > 0 and (now - stopAt) < 15 then
    return false
  end
  if e.name and DS.DropWatchQuestInfo then
    local q = DS.DropWatchQuestInfo(e.name)
    if q and q.finished then
      return false
    end
  end
  return true
end

-- 拾取已知监控怪或目标物品时，自动恢复继续统计并显示悬浮卡
local function DWAutoWakeForLoot(mobName, lootItemIDs, now)
  local list = DS.DropWatchList()
  if #list == 0 then return false end
  now = now or time()
  local wokeNames = {}
  local anyWoke = false
  for _, e in ipairs(list) do
    if DWCanAutoWake(e, now) then
      local hit = (mobName and DWMobWasMonitored(e, mobName)) or false
      if not hit and type(lootItemIDs) == "table" and e.itemID and lootItemIDs[tonumber(e.itemID)] then
        hit = true
      end
      if hit then
        e.paused = false
        e.showCard = true
        e.lastActiveAt = now
        e.manualStopAt = nil
        if DS.db and DS.db.settings and DS.db.settings.dropWatchShow == false then
          DS.db.settings.dropWatchShow = true
        end
        wokeNames[#wokeNames + 1] = tostring(e.name or "物品")
        anyWoke = true
      end
    end
  end
  if anyWoke then
    local who = mobName and ("拾取「" .. mobName .. "」") or "拾取目标物品"
    DS.Print("|cff34d399检测到" .. who .. "，已自动显示并继续掉落监控：|r" .. table.concat(wokeNames, "、"))
    if DS.UI then
      if DS.UI.RefreshDropWatchHUD then DS.UI.RefreshDropWatchHUD() end
      if DS.UI.dropWatchFrame and DS.UI.dropWatchFrame:IsShown() and DS.UI.RefreshDropWatch then
        DS.UI.RefreshDropWatch()
      end
    end
  end
  return anyWoke
end

function DS.OnDropWatchLootOpened()
  if not DWHasAnyCharDropWatch() then return end
  local now = time()
  DWPruneSeen(now)
  local okN, numSlots = pcall(GetNumLootItems)
  if not okN or not tonumber(numSlots) or numSlots <= 0 then return end
  -- 优先从 target 提取尸体怪物名（右键摸尸体时游戏自动选中）；次选 mouseover（自动拾取瞬间鼠标正指着尸体）
  local function readDeadUnitName(u)
    local okE, ex = pcall(UnitExists, u)
    if not okE or not DS.Usable(ex) or not ex then return nil, nil end
    local okP, isP = pcall(UnitIsPlayer, u)
    if okP and DS.Usable(isP) and isP then return nil, nil end
    if DWIsCritter(u) then return nil, nil end
    local okD, isD = pcall(UnitIsDead, u)
    if not (okD and DS.Usable(isD) and isD) then return nil, nil end
    local nm, g = nil, nil
    local okNm, rawNm = pcall(UnitName, u)
    if okNm then nm = DWCleanMobName(rawNm) end
    if type(UnitGUID) == "function" then
      local okG, rawG = pcall(UnitGUID, u)
      if okG and DS.Usable(rawG) and type(rawG) == "string" and rawG ~= "" then g = rawG end
    end
    return nm, g
  end
  local mobName, targetGuid = readDeadUnitName("target")
  if not mobName then
    local mNm, mGuid = readDeadUnitName("mouseover")
    if mNm then mobName = mNm end
    if not targetGuid and mGuid then targetGuid = mGuid end
  end
  local lootItemIDs = {}
  for slot = 1, numSlots do
    local okL, lnk = pcall(GetLootSlotLink, slot)
    if okL and Text(lnk) then
      local lid = tonumber(lnk:match("|Hitem:(%-?%d+)"))
      if lid then
        lootItemIDs[lid] = true
        if mobName then
          dwLootItemMob[lid] = { name = mobName, at = now }
        end
      end
    end
  end
  if mobName then
    dwLastLootMobName = mobName
    dwLastLootMobAt = now
  end
  -- 发现拾取监控过掉落的怪（或直接掉出监控物品）时，自动开启显示并继续监控
  DWAutoWakeForLoot(mobName, lootItemIDs, now)
  if not DS.HasActiveDropWatch() then return end
  -- 若客户端已启用权威 PARTY_KILL 事件，拾取窗不再重复累加击杀（只更新最近拾取怪物名供掉落归属）
  if dwPartyKillActive then return end
  local seenInLoot = {}
  local foundSource = false
  if type(GetLootSourceInfo) == "function" then
    for slot = 1, numSlots do
      local okS, srcGuid = pcall(GetLootSourceInfo, slot)
      if okS and DS.Usable(srcGuid) and type(srcGuid) == "string" and srcGuid ~= "" then
        if srcGuid:match("^Creature%-") or srcGuid:match("^Vehicle%-") then
          foundSource = true
          if not seenInLoot[srcGuid] then
            seenInLoot[srcGuid] = true
            DWCountKill(srcGuid, mobName or ((now - (dwLastHostileAt or 0) <= 6) and dwLastHostileName or nil), now)
          end
        end
      end
    end
  end
  if not foundSource and targetGuid then
    DWCountKill(targetGuid, mobName, now)
  end
end

function DS.OnDropWatchLoot(itemID, qty, itemLink, nowTime)
  local list = DS.DropWatchList()
  if #list == 0 then return end
  local now = nowTime or time()
  local id = tonumber(itemID)
  local n = tonumber(qty) or 1
  if n <= 0 then return end
  local linkName = Text(itemLink) and itemLink:match("|h%[(.-)%]|h") or nil
  local info = id and DS.GetItemInfo and DS.GetItemInfo(id) or nil
  local itemName = linkName or (info and Text(info.name) and info.name) or nil
  local boundMob = id and dwLootItemMob[id] or nil
  local mobName = (boundMob and (now - (boundMob.at or 0) <= 10) and boundMob.name)
    or ((now - (dwLastLootMobAt or 0) <= 8) and dwLastLootMobName)
    or ((now - (dwLastHostileAt or 0) <= 8) and dwLastHostileName)
    or nil
  -- 兜底：若快速自动拾取跳过/晚于 LOOT_OPENED，直接拾取到已监控物品时同样自动唤醒
  if id then
    DWAutoWakeForLoot(mobName, { [id] = true }, now)
  end
  local changed = false
  for _, e in ipairs(list) do
    if e and not e.paused and DWBelongsToCurrentChar(e) then
      local matched = false
      if id and e.itemID and tonumber(e.itemID) == id then
        matched = true
        if itemName and (not e.name or e.name:match("^物品 #")) then e.name = itemName end
        if not e.icon and info and DS.Usable(info.icon) then e.icon = info.icon end
      elseif (not e.itemID) and itemName and e.name == itemName then
        matched = true
        if id then e.itemID = id end
        if not e.icon and info and DS.Usable(info.icon) then e.icon = info.icon end
      end
      if matched then
        local filters = DWSplitFilter(e.mobFilter)
        if #filters == 0 or (not mobName) or DWMobMatches(e, mobName) then
          e.drops = (tonumber(e.drops) or 0) + n
          if mobName then DWRecordMobDrop(e, mobName, n) end
          DS.CheckDropWatchQuestDone(e)
          changed = true
        end
      end
    end
  end
  if changed and DS.UI then
    if DS.UI.RefreshDropWatchHUD then DS.UI.RefreshDropWatchHUD() end
    if DS.UI.RefreshDropWatch then DS.UI.RefreshDropWatch() end
  end
end

function DS.TickDropWatches(now)
  local list = DS.DropWatchList()
  if #list == 0 then return end
  now = now or time()
  local anyRunning = false
  for _, e in ipairs(list) do
    if e and not e.paused and DWBelongsToCurrentChar(e) then
      local last = tonumber(e.lastActiveAt) or now
      local dt = math.max(0, math.min(5, now - last))
      e.elapsed = (tonumber(e.elapsed) or 0) + dt
      e.lastActiveAt = now
      DS.CheckDropWatchQuestDone(e)
      anyRunning = true
    elseif e then
      e.lastActiveAt = now
    end
  end
  if anyRunning and DS.UI then
    if DS.UI.dropWatchFrame and DS.UI.dropWatchFrame:IsShown() and DS.UI.RefreshDropWatch then
      DS.UI.RefreshDropWatch()
    end
  end
end

-- ---------------------------------------------------------------------------
-- 挑战目标监控引擎（支持网页下发、小助手口令秒开、实时进度与达成庆贺）
-- ---------------------------------------------------------------------------
local function GoalTodayStr()
  return date("%Y-%m-%d")
end

local function GoalNotify(text)
  if RaidNotice_AddMessage and RaidWarningFrame then
    pcall(RaidNotice_AddMessage, RaidWarningFrame, text, { r = 1, g = 0.85, b = 0.32 })
  elseif UIErrorsFrame and UIErrorsFrame.AddMessage then
    pcall(UIErrorsFrame.AddMessage, UIErrorsFrame, text, 1, 0.85, 0.32, 1.0, 4.0)
  end
  if PlaySound then
    local ok = pcall(PlaySound, 8959)
    if not ok then pcall(PlaySound, "LEVELUP") end
  end
end

local function GoalEnsureDB()
  if not DS.db then return {} end
  if type(DS.db.goals) ~= "table" then DS.db.goals = {} end
  return DS.db.goals
end

function DS.GoalList(mode)
  local list = GoalEnsureDB()
  local today = GoalTodayStr()
  local out = {}
  mode = mode or "hud"
  for _, g in ipairs(list) do
    if type(g) == "table" and g.id then
      if mode == "hud" then
        if (not g.hidden) and ((g.day == today) or (not g.done)) then
          out[#out + 1] = g
        end
      elseif mode == "active" then
        if not g.done then out[#out + 1] = g end
      elseif mode == "done" then
        if g.done then out[#out + 1] = g end
      else
        out[#out + 1] = g
      end
    end
  end
  if mode == "hud" and DS.db and type(DS.db.officialGoals) == "table" and DS.OFFICIAL_CHALLENGES then
    for _, def in ipairs(DS.OFFICIAL_CHALLENGES) do
      local st = DS.db.officialGoals[def.id]
      if type(st) == "table" and st.pinned ~= false and (st.status == "active" or (st.status == "done" and st.doneAt and date("%Y-%m-%d", st.doneAt) == today)) then
        if def.mode == "daily" then
          local doneDays = tonumber(st.doneDays) or tonumber(st.current) or 0
          out[#out + 1] = {
            id = def.id,
            kind = def.kind,
            target = def.dailyTarget or 1,
            current = tonumber(st.todayVal) or 0,
            title = string.format("[官%d/%d天] %s", doneDays, def.days, def.name),
            day = today,
            done = (st.status == "done"),
            todayDone = (st.todayDone == true),
            doneAt = st.doneAt or 0,
            collapsed = st.collapsed and true or false,
            isOfficial = true,
          }
        else
          out[#out + 1] = {
            id = def.id,
            kind = def.kind,
            target = def.target,
            current = tonumber(st.current) or 0,
            title = "[官] " .. def.name,
            day = st.startDay or today,
            done = (st.status == "done"),
            doneAt = st.doneAt or 0,
            collapsed = st.collapsed and true or false,
            isOfficial = true,
          }
        end
      end
    end
  end
  if mode == "hud" and DS.db and type(DS.db.endlessGoals) == "table" and DS.ENDLESS_CHALLENGES then
    for _, def in ipairs(DS.ENDLESS_CHALLENGES) do
      local st = DS.db.endlessGoals[def.id]
      if type(st) == "table" and st.pinned then
        local totalDays = tonumber(st.totalDays) or 0
        out[#out + 1] = {
          id = def.id,
          kind = def.kind,
          target = def.dailyTarget,
          current = tonumber(st.todayVal) or 0,
          title = string.format("[打卡·%d天] %s", totalDays, def.name),
          day = today,
          done = st.todayDone and true or false,
          doneAt = 0,
          collapsed = st.collapsed and true or false,
          isEndless = true,
        }
      end
    end
  end
  if mode ~= "hud" then
    table.sort(out, function(a, b)
      local ad = a.done and 1 or 0
      local bd = b.done and 1 or 0
      if ad ~= bd then return ad < bd end
      return (tonumber(a.createdAt) or 0) > (tonumber(b.createdAt) or 0)
    end)
  end
  return out
end

function DS.GoalStats()
  local list = GoalEnsureDB()
  local today = GoalTodayStr()
  local st = { total = 0, active = 0, done = 0, todayTotal = 0, todayDone = 0 }
  for _, g in ipairs(list) do
    if type(g) == "table" and g.id then
      st.total = st.total + 1
      if g.done then st.done = st.done + 1 else st.active = st.active + 1 end
      if g.day == today then
        st.todayTotal = st.todayTotal + 1
        if g.done then st.todayDone = st.todayDone + 1 end
      end
    end
  end
  return st
end

function DS.ToggleGoalPin(id)
  local list = GoalEnsureDB()
  for _, g in ipairs(list) do
    if g and g.id == id then
      g.hidden = not g.hidden
      break
    end
  end
  if DS.UI and DS.UI.RefreshGoalHUD then pcall(DS.UI.RefreshGoalHUD) end
  if DS.UI and DS.UI.RefreshGoalPanel then pcall(DS.UI.RefreshGoalPanel) end
end

function DS.ClearDoneGoals()
  local list = GoalEnsureDB()
  local removed = 0
  for i = #list, 1, -1 do
    if list[i] and list[i].done then
      table.remove(list, i)
      removed = removed + 1
    end
  end
  if DS.UI and DS.UI.RefreshGoalHUD then pcall(DS.UI.RefreshGoalHUD) end
  if DS.UI and DS.UI.RefreshGoalPanel then pcall(DS.UI.RefreshGoalPanel) end
  return removed
end

function DS.AddGoal(id, kind, rawVal, filterName, title)
  local list = GoalEnsureDB()
  kind = tostring(kind or "income"):lower()
  if kind ~= "income" and kind ~= "net" and kind ~= "runs" and kind ~= "drop" then
    return nil, "不支持的目标类型"
  end
  local num = tonumber(rawVal) or 0
  if num <= 0 then
    return nil, "目标数值必须大于 0"
  end
  local target = num
  if (kind == "income" or kind == "net") and num < 10000 then
    -- 口令传入 100 表示 100 金，自动换算为铜币
    target = math.floor(num * 10000 + 0.5)
  end
  local flt = DS.Trim(tostring(filterName or ""))
  if flt == "-" then flt = "" end
  local today = GoalTodayStr()
  id = DS.Trim(tostring(id or ""))
  if id == "" then
    id = string.format("l%d", time() % 1000000)
  end
  if not title or DS.Trim(tostring(title)) == "" then
    if kind == "income" then
      title = string.format("今日收入 %d 金", math.floor(target / 10000 + 0.5))
    elseif kind == "net" then
      title = string.format("今日净赚 %d 金", math.floor(target / 10000 + 0.5))
    elseif kind == "runs" then
      title = flt ~= "" and string.format("今日刷 %s %d 次", flt, target) or string.format("今日刷本 %d 次", target)
    else
      title = string.format("刷齐 %d 个%s", target, flt ~= "" and flt or "物品")
    end
  end

  local found
  for _, g in ipairs(list) do
    if type(g) == "table" and g.id == id then
      found = g
      break
    end
  end
  local now = time()
  if found then
    found.kind = kind
    found.target = target
    found.filter = flt
    found.title = DS.Trim(tostring(title))
    found.hidden = false
    found.day = found.day or today
  else
    local startBag = 0
    if kind == "drop" and flt ~= "" and DS.DropWatchStock then
      local b, bk = DS.DropWatchStock(nil, flt)
      startBag = (b or 0) + (bk or 0)
    end
    found = {
      id = id,
      kind = kind,
      target = target,
      filter = flt,
      title = DS.Trim(tostring(title)),
      day = today,
      current = 0,
      startBag = startBag,
      done = false,
      doneAt = 0,
      collapsed = false,
      hidden = false,
      createdAt = now,
    }
    list[#list + 1] = found
  end
  if kind == "drop" and flt ~= "" and DS.AddDropWatch then
    pcall(DS.AddDropWatch, flt)
  end
  DS.BumpDataRev()
  DS.EvaluateGoals(true)
  DS.Print("|cfff5c542[挑战]|r 已开启目标：" .. found.title)
  if DS.UI and DS.UI.RefreshGoalHUD then pcall(DS.UI.RefreshGoalHUD) end
  if DS.UI and DS.UI.RefreshGoalPanel then pcall(DS.UI.RefreshGoalPanel) end
  return found
end

function DS.RemoveGoal(id)
  local list = GoalEnsureDB()
  for i = #list, 1, -1 do
    if list[i] and list[i].id == id then
      table.remove(list, i)
    end
  end
  DS.BumpDataRev()
  if DS.UI and DS.UI.RefreshGoalHUD then pcall(DS.UI.RefreshGoalHUD) end
  if DS.UI and DS.UI.RefreshGoalPanel then pcall(DS.UI.RefreshGoalPanel) end
end

function DS.ToggleGoalCollapse(id)
  local list = GoalEnsureDB()
  for _, g in ipairs(list) do
    if g and g.id == id then
      g.collapsed = not g.collapsed
      break
    end
  end
  if DS.db and type(DS.db.officialGoals) == "table" and DS.db.officialGoals[id] then
    DS.db.officialGoals[id].collapsed = not DS.db.officialGoals[id].collapsed
  end
  if DS.db and type(DS.db.endlessGoals) == "table" and DS.db.endlessGoals[id] then
    DS.db.endlessGoals[id].collapsed = not DS.db.endlessGoals[id].collapsed
  end
  if DS.UI and DS.UI.RefreshGoalHUD then pcall(DS.UI.RefreshGoalHUD) end
end

function DS.HideGoal(id)
  local list = GoalEnsureDB()
  for _, g in ipairs(list) do
    if g and g.id == id then
      g.hidden = true
      break
    end
  end
  if DS.db and type(DS.db.officialGoals) == "table" and DS.db.officialGoals[id] then
    DS.db.officialGoals[id].pinned = false
  end
  if DS.db and type(DS.db.endlessGoals) == "table" and DS.db.endlessGoals[id] then
    DS.db.endlessGoals[id].pinned = false
  end
  if DS.UI and DS.UI.RefreshGoalHUD then pcall(DS.UI.RefreshGoalHUD) end
  if DS.UI and DS.UI.RefreshGoalPanel then pcall(DS.UI.RefreshGoalPanel) end
end

function DS.FormatGoalProgress(g)
  if not g then return "" end
  local cur = tonumber(g.current) or 0
  local tgt = tonumber(g.target) or 1
  if g.kind == "income" or g.kind == "net" then
    return string.format("%s / %s", DS.Money(cur), DS.Money(tgt))
  end
  local unit = "件"
  if g.kind == "runs" or g.kind == "farms" then unit = "次"
  elseif g.kind == "bosses" then unit = "个" end
  return string.format("%d / %d %s", cur, tgt, unit)
end

local function GoalCalcCurrent(g)
  local today = g.day or GoalTodayStr()
  if g.kind == "income" or g.kind == "net" then
    local inc, exp = 0, 0
    if DS.db and type(DS.db.chars) == "table" then
      for _, cd in pairs(DS.db.chars) do
        if type(cd) == "table" and type(cd.ledger) == "table" and type(cd.ledger[today]) == "table" then
          inc = inc + (tonumber(cd.ledger[today].income) or 0)
          exp = exp + (tonumber(cd.ledger[today].expense) or 0)
        end
      end
    end
    return (g.kind == "income") and inc or (inc - exp)
  elseif g.kind == "runs" then
    local flt = (g.filter or ""):lower()
    local cnt = 0
    if DS.db and type(DS.db.chars) == "table" then
      for _, cd in pairs(DS.db.chars) do
        if type(cd) == "table" and type(cd.runs) == "table" then
          for _, r in ipairs(cd.runs) do
            if type(r) == "table" and r.at and date("%Y-%m-%d", r.at) == today then
              local nm = tostring(r.name or ""):lower()
              if flt == "" or nm:find(flt, 1, true) then
                cnt = cnt + 1
              end
            end
          end
        end
      end
    end
    return cnt
  elseif g.kind == "drop" then
    local flt = tostring(g.filter or "")
    local fltLow = flt:lower()
    local cur = tonumber(g.current) or 0
    local looted = tonumber(g.looted) or 0
    local watchDrops = 0
    local totalStock = 0
    local curMatchedID = nil
    if flt ~= "" then
      -- 1. 全角色匹配掉落监控累计（不限当前角色）
      if DS.DropWatchList then
        for _, e in ipairs(DS.DropWatchList()) do
          if e and ((e.name and tostring(e.name):lower():find(fltLow, 1, true)) or tostring(e.itemID or "") == flt) then
            watchDrops = watchDrops + (tonumber(e.drops) or 0)
            if not curMatchedID and e.itemID then curMatchedID = tonumber(e.itemID) end
          end
        end
      end
      -- 2. 当前角色实时背包 + 银行库存
      local curBag, curBank = 0, 0
      if DS.DropWatchStock then
        local qID = tonumber(flt) or curMatchedID
        curBag, curBank = DS.DropWatchStock(qID, flt)
      end
      totalStock = (curBag or 0) + (curBank or 0)
      -- 3. 其他角色已记录的银行/邮箱/背包库存总和
      if DS.db and type(DS.db.chars) == "table" then
        for ck, cd in pairs(DS.db.chars) do
          if ck ~= DS.key and type(cd) == "table" then
            for _, boxKey in ipairs({ "bank", "mail", "bags" }) do
              local box = cd[boxKey]
              if type(box) == "table" and type(box.items) == "table" then
                for iidKey, qtyVal in pairs(box.items) do
                  local iid = tonumber(iidKey)
                  local qty = tonumber(qtyVal) or 0
                  if iid and qty > 0 then
                    local nm = (DS.ItemName and DS.ItemName(iid)) or ""
                    if tostring(iid) == flt or (nm ~= "" and nm:lower():find(fltLow, 1, true)) then
                      totalStock = totalStock + qty
                    end
                  end
                end
              end
            end
          end
        end
      end
    end
    return math.max(cur, looted, watchDrops, totalStock)
  end
  return tonumber(g.current) or 0
end

function DS.OnGoalLoot(itemID, qty, itemLink)
  local list = GoalEnsureDB()
  if #list == 0 then return end
  local id = tonumber(itemID)
  local n = tonumber(qty) or 1
  if not id or n <= 0 then return end
  local linkName = Text(itemLink) and itemLink:match("|h%[(.-)%]|h") or nil
  local info = (DS.GetItemInfo and DS.GetItemInfo(id)) or nil
  local itemName = linkName or (info and Text(info.name) and info.name) or (DS.ItemName and DS.ItemName(id)) or ""
  local nameLow = tostring(itemName):lower()
  local idStr = tostring(id)
  local hit = false
  for _, g in ipairs(list) do
    if type(g) == "table" and not g.done and g.kind == "drop" then
      local flt = DS.Trim(tostring(g.filter or ""))
      local fltLow = flt:lower()
      if flt ~= "" and (flt == idStr or (nameLow ~= "" and nameLow:find(fltLow, 1, true))) then
        g.looted = (tonumber(g.looted) or 0) + n
        hit = true
      end
    end
  end
  if hit and DS.EvaluateGoals then
    DS.BumpDataRev()
    DS.EvaluateGoals(false)
  end
end

function DS.EvaluateAllGoals(silent)
  DS.BumpDataRev()
  if DS.EvaluateGoals then pcall(DS.EvaluateGoals, silent) end
  if DS.EvaluateOfficialGoals then pcall(DS.EvaluateOfficialGoals, silent) end
  if DS.EvaluateEndlessGoals then pcall(DS.EvaluateEndlessGoals, silent) end
  if DS.UI and DS.UI.RefreshGoalHUD then pcall(DS.UI.RefreshGoalHUD) end
end

function DS.EvaluateGoals(silent)
  local list = GoalEnsureDB()
  if #list == 0 then return end
  local rev = DS._dataRev or 0
  local today = GoalTodayStr()
  if not silent and DS._evalGoalRev == rev and DS._evalGoalDay == today then
    return
  end
  DS._evalGoalRev, DS._evalGoalDay = rev, today
  local changed = false
  for _, g in ipairs(list) do
    if type(g) == "table" and not g.done then
      local val = GoalCalcCurrent(g)
      if val ~= (tonumber(g.current) or 0) then
        g.current = val
        changed = true
      end
      if val >= (tonumber(g.target) or 1) then
        g.done = true
        g.doneAt = time()
        changed = true
        if not silent then
          local msg = "✦ 挑战达成：" .. (g.title or "目标完成") .. "！"
          DS.Print("|cff34d399" .. msg .. "|r")
          GoalNotify(msg)
        end
      end
    end
  end
  if changed and DS.UI then
    if DS.UI.RefreshGoalHUD then pcall(DS.UI.RefreshGoalHUD) end
    if DS.UI.RefreshGoalPanel then pcall(DS.UI.RefreshGoalPanel) end
  end
end

function DS.GoalSlash(rest)
  local sub = DS.Trim(rest or "")
  if sub == "" then
    if DS.UI and DS.UI.OpenGoalsTab then
      DS.UI.OpenGoalsTab()
      return
    end
    sub = "list"
  end
  if sub == "list" then
    local list = DS.GoalList("all")
    if #list == 0 then
      DS.Print("当前没有进行中的挑战。示例：/chgs goal 100g  或  /chgs 挑战 100金")
      return
    end
    for _, g in ipairs(list) do
      local st = g.done and "|cff34d399[已达成]|r" or "|cfff5c542[进行中]|r"
      DS.Print(string.format("%s %s：%s", st, g.title or "挑战", DS.FormatGoalProgress(g)))
    end
    if DS.UI and DS.UI.RefreshGoalHUD then pcall(DS.UI.RefreshGoalHUD) end
    return
  end
  if sub == "clear" then
    DS.db.goals = {}
    DS.Print("已清空挑战目标。")
    if DS.UI and DS.UI.RefreshGoalHUD then pcall(DS.UI.RefreshGoalHUD) end
    return
  end
  if sub == "show" then
    if DS.db and DS.db.settings then DS.db.settings.goalHudShow = true end
    for _, g in ipairs(GoalEnsureDB()) do g.hidden = false end
    if DS.UI and DS.UI.RefreshGoalHUD then pcall(DS.UI.RefreshGoalHUD) end
    if DS.UI and DS.UI.RefreshGoalPanel then pcall(DS.UI.RefreshGoalPanel) end
    DS.Print("挑战进度条已显示。")
    return
  end
  if sub == "hide" then
    if DS.db and DS.db.settings then DS.db.settings.goalHudShow = false end
    if DS.UI and DS.UI.RefreshGoalHUD then pcall(DS.UI.RefreshGoalHUD) end
    if DS.UI and DS.UI.RefreshGoalPanel then pcall(DS.UI.RefreshGoalPanel) end
    DS.Print("挑战进度条已隐藏（/chgs goal show 或主窗口「挑战」页可重新开启）。")
    return
  end
  local id, kind, val, flt, title = sub:match("^add%s+(%S+)%s+(%S+)%s+(%S+)%s+(%S+)%s*(.*)$")
  if id and kind and val then
    local g, err = DS.AddGoal(id, kind, val, flt, title)
    if not g then DS.Print("添加挑战失败：" .. (err or "参数无效")) end
    return
  end
  local goldNum = sub:match("^(%d+)%s*[gG金]$")
  if goldNum then
    DS.AddGoal(nil, "income", tonumber(goldNum), "-", "今日收入 " .. goldNum .. " 金")
    return
  end
  DS.Print("挑战命令：/chgs goal 100g | list | show | hide | clear")
end

-- ---------------------------------------------------------------------------
-- CH 收支账本 官方挑战与荣誉称号系统（8 项 3~7 天挑战 + 成就 + 可佩戴称号）
-- ---------------------------------------------------------------------------
DS.OFFICIAL_CHALLENGES = {
  { id = "off_gold_3d", mode = "daily", name = "三日掘金", desc = "连续 3 天，每日全号总收入达到 100 金", days = 3, kind = "income", dailyTarget = 1000000, target = 3, quality = 3, achName = "掘金新锐", title = "地精学徒", icon = "Interface\\Icons\\INV_Misc_Coin_02" },
  { id = "off_runs_3d", mode = "daily", name = "三日副本狂潮", desc = "连续 3 天，每日全号通关任意副本 5 次", days = 3, kind = "runs", dailyTarget = 5, target = 3, quality = 3, achName = "钥匙在手", title = "副本永动机", icon = "Interface\\Icons\\INV_Misc_Key_14" },
  { id = "off_net_5d", mode = "daily", name = "铁公鸡的艺术", desc = "连续 5 天，每日全号扣除花费净赚 100 金", days = 5, kind = "net", dailyTarget = 1000000, target = 5, quality = 4, achName = "守财有道", title = "精算大师", icon = "Interface\\Icons\\INV_Misc_Bag_10" },
  { id = "off_farm_5d", mode = "daily", name = "荒野寻宝人", desc = "连续 5 天，每日全号野外刷金 4 次", days = 5, kind = "farms", dailyTarget = 4, target = 5, quality = 3, achName = "大地眷顾", title = "荒野行者", icon = "Interface\\Icons\\INV_Misc_Herb_07" },
  { id = "off_gold_7d", mode = "daily", name = "周度淘金王", desc = "连续 7 天，每日全号总收入达到 150 金", days = 7, kind = "income", dailyTarget = 1500000, target = 7, quality = 4, achName = "千金之约", title = "艾泽拉斯大亨", icon = "Interface\\Icons\\INV_Misc_Coin_17" },
  { id = "off_boss_7d", mode = "total", name = "首领收割者", desc = "7 天内全号累计击杀副本首领 60 个", days = 7, kind = "bosses", target = 60, quality = 4, achName = "首领克星", title = "屠王猎手", icon = "Interface\\Icons\\INV_Misc_Bone_Skull_02" },
  { id = "off_runs_7d", mode = "daily", name = "一周爆本达人", desc = "连续 7 天，每日全号通关任意副本 5 次", days = 7, kind = "runs", dailyTarget = 5, target = 7, quality = 5, achName = "爆本之王", title = "无尽远征者", icon = "Interface\\Icons\\INV_Misc_Map_01" },
  { id = "off_drop_7d", mode = "total", name = "欧皇降临", desc = "7 天内全号累计收获高价值掉落 5 件", days = 7, kind = "drops", target = 5, quality = 5, achName = "欧气冲天", title = "天选欧皇", icon = "Interface\\Icons\\INV_Misc_Gem_01" },
}

-- 精确日期偏移工具（使用当日中午时间戳避开夏令时与跨月跨年边界）
function DS.AddDaysStr(dk, offsetDays)
  if type(dk) ~= "string" then return nil end
  local y, m, d = string.match(dk, "^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
  if not y then return nil end
  local ts = time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12 })
  if not ts then return nil end
  return date("%Y-%m-%d", ts + (tonumber(offsetDays) or 0) * 86400)
end

-- 按日汇总官方挑战全账号指标（income / net / runs / farms）
local function OffCalcDailyMap(kind, startDay, endDay)
  local byDay = {}
  if not DS.db or type(DS.db.chars) ~= "table" or not startDay or not endDay then
    return byDay
  end
  if kind == "income" or kind == "net" then
    local incMap, expMap = {}, {}
    for _, cd in pairs(DS.db.chars) do
      if type(cd) == "table" and type(cd.ledger) == "table" then
        for dk, lv in pairs(cd.ledger) do
          if type(dk) == "string" and dk >= startDay and dk <= endDay and type(lv) == "table" then
            incMap[dk] = (incMap[dk] or 0) + (tonumber(lv.income) or 0)
            expMap[dk] = (expMap[dk] or 0) + (tonumber(lv.expense) or 0)
          end
        end
      end
    end
    for dk, iv in pairs(incMap) do
      byDay[dk] = (kind == "income") and iv or (iv - (expMap[dk] or 0))
    end
    if kind == "net" then
      for dk, ev in pairs(expMap) do
        if byDay[dk] == nil then byDay[dk] = -ev end
      end
    end
  elseif kind == "runs" then
    for _, cd in pairs(DS.db.chars) do
      if type(cd) == "table" and type(cd.runs) == "table" then
        for _, r in ipairs(cd.runs) do
          if type(r) == "table" and r.at then
            local dk = (DS.PeriodKey and DS.PeriodKey(r.at, "day")) or date("%Y-%m-%d", r.at)
            if dk >= startDay and dk <= endDay then
              byDay[dk] = (byDay[dk] or 0) + 1
            end
          end
        end
      end
    end
  elseif kind == "farms" then
    for _, cd in pairs(DS.db.chars) do
      if type(cd) == "table" and type(cd.farms) == "table" then
        for _, f in ipairs(cd.farms) do
          if type(f) == "table" and f.at then
            local dk = (DS.PeriodKey and DS.PeriodKey(f.at, "day")) or date("%Y-%m-%d", f.at)
            if dk >= startDay and dk <= endDay then
              byDay[dk] = (byDay[dk] or 0) + 1
            end
          end
        end
      end
    end
  end
  return byDay
end

-- 按连续 N 天每日达标模式评估官方挑战（全账号所有角色共同累计）
function DS.CalcOfficialDaily(def, startDay, today)
  local res = {
    doneDays = 0,
    todayVal = 0,
    todayDone = false,
    broken = false,
    failDayIdx = nil,
    failDay = nil,
    curDayIdx = 1,
  }
  if not DS.db or type(DS.db.chars) ~= "table" or not def or not startDay then
    return res
  end
  local days = math.max(1, tonumber(def.days) or 1)
  local dailyTgt = tonumber(def.dailyTarget) or 1
  local endDay = DS.AddDaysStr(startDay, days - 1) or startDay
  local byDay = OffCalcDailyMap(def.kind, startDay, endDay)

  local streakOpen = true
  for i = 0, days - 1 do
    local dk = DS.AddDaysStr(startDay, i)
    local val = (dk and byDay[dk]) or 0
    if dk == today then
      res.curDayIdx = i + 1
      res.todayVal = val
      res.todayDone = (val >= dailyTgt)
    end
    if streakOpen then
      if dk and dk < today then
        if val >= dailyTgt then
          res.doneDays = res.doneDays + 1
        else
          res.broken = true
          res.failDayIdx = i + 1
          res.failDay = dk
          streakOpen = false
        end
      elseif dk == today then
        if val >= dailyTgt then
          res.doneDays = res.doneDays + 1
        else
          streakOpen = false
        end
      else
        streakOpen = false
      end
    end
  end
  if today > endDay then
    res.curDayIdx = days
  end
  return res
end

DS.QUALITY_HEX = {
  [3] = "|cff60a5fa", -- 稀有蓝
  [4] = "|cffc084fc", -- 史诗紫
  [5] = "|cfffb923c", -- 传说橙
  [6] = "|cffffe066", -- 神话圣金
}

local function OffEnsureDB()
  if not DS.db then return {}, {} end
  if type(DS.db.officialGoals) ~= "table" then DS.db.officialGoals = {} end
  if type(DS.db.achievements) ~= "table" then DS.db.achievements = {} end
  return DS.db.officialGoals, DS.db.achievements
end

local function OffFindDef(id)
  for _, d in ipairs(DS.OFFICIAL_CHALLENGES) do
    if d.id == id then return d end
  end
  return nil
end

local function OffCalcProgress(def, startDay, endDay)
  if not DS.db or type(DS.db.chars) ~= "table" then return 0 end
  local kind = def.kind
  local val = 0
  if kind == "income" or kind == "net" then
    local inc, exp = 0, 0
    for _, cd in pairs(DS.db.chars) do
      if type(cd) == "table" and type(cd.ledger) == "table" then
        for dk, lv in pairs(cd.ledger) do
          if type(dk) == "string" and dk >= startDay and dk <= endDay and type(lv) == "table" then
            inc = inc + (tonumber(lv.income) or 0)
            exp = exp + (tonumber(lv.expense) or 0)
          end
        end
      end
    end
    return (kind == "income") and inc or (inc - exp)
  elseif kind == "runs" then
    for _, cd in pairs(DS.db.chars) do
      if type(cd) == "table" and type(cd.runs) == "table" then
        for _, r in ipairs(cd.runs) do
          if type(r) == "table" and r.at then
            local ds = date("%Y-%m-%d", r.at)
            if ds >= startDay and ds <= endDay then val = val + 1 end
          end
        end
      end
    end
  elseif kind == "farms" then
    for _, cd in pairs(DS.db.chars) do
      if type(cd) == "table" and type(cd.farms) == "table" then
        for _, f in ipairs(cd.farms) do
          if type(f) == "table" and f.at then
            local ds = date("%Y-%m-%d", f.at)
            if ds >= startDay and ds <= endDay then val = val + 1 end
          end
        end
      end
    end
  elseif kind == "bosses" then
    local byRuns, byLog = 0, 0
    for _, cd in pairs(DS.db.chars) do
      if type(cd) == "table" then
        if type(cd.runs) == "table" then
          for _, r in ipairs(cd.runs) do
            if type(r) == "table" and r.at then
              local ds = date("%Y-%m-%d", r.at)
              if ds >= startDay and ds <= endDay then byRuns = byRuns + (tonumber(r.bosses) or 0) end
            end
          end
        end
        if type(cd.bossKillLog) == "table" then
          for _, b in ipairs(cd.bossKillLog) do
            if type(b) == "table" and b.at then
              local ds = date("%Y-%m-%d", b.at)
              if ds >= startDay and ds <= endDay then byLog = byLog + 1 end
            end
          end
        end
      end
    end
    val = math.max(byRuns, byLog)
  elseif kind == "drops" then
    for _, cd in pairs(DS.db.chars) do
      if type(cd) == "table" and type(cd.valuables) == "table" then
        for _, v in ipairs(cd.valuables) do
          if type(v) == "table" and v.at then
            local ds = date("%Y-%m-%d", v.at)
            if ds >= startDay and ds <= endDay then val = val + (tonumber(v.n) or 1) end
          end
        end
      end
    end
  end
  return val
end

-- 接取官方挑战时智能回溯起始日期，把今天与近期已达标/累计数据统计进去
function DS.ResolveOfficialStartDay(def, today)
  local days = math.max(1, tonumber(def and def.days) or 1)
  if not def or not today then
    return today, today, 0
  end
  if def.mode == "daily" then
    local minDay = DS.AddDaysStr(today, -(days - 1)) or today
    local byDay = OffCalcDailyMap(def.kind, minDay, today)
    local dailyTgt = tonumber(def.dailyTarget) or 1
    local backDays = 0
    for offset = 1, days - 1 do
      local dk = DS.AddDaysStr(today, -offset)
      if dk and (byDay[dk] or 0) >= dailyTgt then
        backDays = offset
      else
        break
      end
    end
    local startDay = (backDays > 0 and DS.AddDaysStr(today, -backDays)) or today
    local endDay = DS.AddDaysStr(startDay, days - 1) or today
    return startDay, endDay, backDays
  else
    local tgt = tonumber(def.target) or 1
    for offset = 0, days - 1 do
      local candStart = DS.AddDaysStr(today, -offset)
      if candStart and OffCalcProgress(def, candStart, today) >= tgt then
        local endDay = DS.AddDaysStr(candStart, days - 1) or today
        return candStart, endDay, offset
      end
    end
    local maxBack = math.floor((days - 1) / 2)
    local bestBack = 0
    local bestVal = OffCalcProgress(def, today, today)
    for offset = 1, maxBack do
      local candStart = DS.AddDaysStr(today, -offset)
      if candStart then
        local v = OffCalcProgress(def, candStart, today)
        if v > bestVal then
          bestVal = v
          bestBack = offset
        end
      end
    end
    local startDay = (bestBack > 0 and DS.AddDaysStr(today, -bestBack)) or today
    local endDay = DS.AddDaysStr(startDay, days - 1) or today
    return startDay, endDay, bestBack
  end
end

function DS.StartOfficialGoal(id)
  local def = OffFindDef(id)
  if not def then return false end
  local og, ach = OffEnsureDB()
  if ach[id] then
    DS.Print("|cff34d399[成就]|r 你已达成过该官方挑战，可直接佩戴称号【" .. def.title .. "】。")
    return true
  end
  local now = time()
  local today = GoalTodayStr()
  local startDay, endDay, backDays = DS.ResolveOfficialStartDay(def, today)
  og[id] = {
    id = id,
    status = "active",
    startedAt = now,
    startDay = startDay,
    endDay = endDay,
    current = 0,
    doneAt = 0,
    pinned = true,
    collapsed = false,
  }
  DS.BumpDataRev()
  DS.EvaluateOfficialGoals(false)
  local st = og[id]
  local qCol = DS.QUALITY_HEX[def.quality] or "|cfff5c542"
  if st and st.status == "done" then
    DS.Print(string.format("|cfff5c542[官方挑战]|r 已接受 %s%s|r，已自动计入近期达标记录并直接完成挑战！",
      qCol, def.name))
  else
    local extra = ""
    if st then
      if def.mode == "daily" then
        local tv = tonumber(st.todayVal) or 0
        local tText = DS.FormatGoalProgress({ kind = def.kind, current = tv, target = def.dailyTarget or 1 })
        if backDays > 0 and tv > 0 then
          extra = string.format("（已计入近期连续 %d 天，今日 %s）", backDays, tText)
        elseif backDays > 0 then
          extra = string.format("（已计入近期连续 %d 天）", backDays)
        elseif tv > 0 then
          extra = string.format("（已计入今日进度 %s）", tText)
        end
      else
        local cv = tonumber(st.current) or 0
        if cv > 0 then
          local scope = (backDays > 0) and string.format("近 %d 天", backDays + 1) or "今日"
          local pText = DS.FormatGoalProgress({ kind = def.kind, current = cv, target = def.target or 1 })
          extra = string.format("（已计入%s进度 %s）", scope, pText)
        end
      end
    end
    DS.Print(string.format("|cfff5c542[官方挑战]|r 已接受 %s%s|r（限 %d 天，至 %s，奖励称号【%s】）%s",
      qCol, def.name, def.days, string.sub(endDay, 6), def.title, extra))
  end
  if DS.UI and DS.UI.RefreshGoalHUD then pcall(DS.UI.RefreshGoalHUD) end
  if DS.UI and DS.UI.RefreshGoalPanel then pcall(DS.UI.RefreshGoalPanel) end
  if DS.UI and DS.UI.RefreshMain then pcall(DS.UI.RefreshMain) end
  return true
end

function DS.AbandonOfficialGoal(id)
  local og = OffEnsureDB()
  if og[id] and og[id].status == "active" then
    og[id] = nil
    DS.BumpDataRev()
    DS.Print("|cfff5c542[官方挑战]|r 已放弃该挑战，可随时重新接取。")
  end
  if DS.UI and DS.UI.RefreshGoalHUD then pcall(DS.UI.RefreshGoalHUD) end
  if DS.UI and DS.UI.RefreshGoalPanel then pcall(DS.UI.RefreshGoalPanel) end
end

function DS.ToggleOfficialPin(id)
  local og = OffEnsureDB()
  if og[id] then
    og[id].pinned = (og[id].pinned == false)
  end
  if DS.UI and DS.UI.RefreshGoalHUD then pcall(DS.UI.RefreshGoalHUD) end
  if DS.UI and DS.UI.RefreshGoalPanel then pcall(DS.UI.RefreshGoalPanel) end
end

-- ---------------------------------------------------------------------------
-- 长期无限累计打卡挑战（30 天起步 · 30 ~ 3650 天九档阶梯称号，破后无限累加）
-- ---------------------------------------------------------------------------
DS.ENDLESS_CHALLENGES = {
  {
    id = "end_gold_100",
    name = "每日百金打卡",
    desc = "单日全号总收入达到 100 金即完成当日打卡，累计无限延续",
    kind = "income",
    dailyTarget = 1000000,
    unit = "金",
    icon = "Interface\\Icons\\INV_Misc_Coin_02",
    tiers = {
      { days = 30,   quality = 3, achName = "百金月行", title = "百金打卡者" },
      { days = 60,   quality = 4, achName = "双月鎏金", title = "鎏金常客" },
      { days = 100,  quality = 4, achName = "百日淘金", title = "百日掘金王" },
      { days = 180,  quality = 5, achName = "半年金脉", title = "艾泽拉斯金主" },
      { days = 365,  quality = 5, achName = "岁末金库", title = "周年财富传奇" },
      { days = 730,  quality = 5, achName = "双年宝藏", title = "双载黄金领主" },
      { days = 1095, quality = 6, achName = "三载金河", title = "三载商海霸主" },
      { days = 1825, quality = 6, achName = "五载圣库", title = "五载点金圣手" },
      { days = 3650, quality = 6, achName = "十载永恒", title = "十载永恒财神" },
    },
  },
  {
    id = "end_net_50",
    name = "每日净赚打卡",
    desc = "单日全号净盈余（扣除修装与采购）达到 50 金即完成当日打卡",
    kind = "net",
    dailyTarget = 500000,
    unit = "金",
    icon = "Interface\\Icons\\INV_Misc_Bag_10",
    tiers = {
      { days = 30,   quality = 3, achName = "月度盈余", title = "稳健掌柜" },
      { days = 60,   quality = 4, achName = "聚宝双月", title = "聚宝能手" },
      { days = 100,  quality = 4, achName = "百日盈亏", title = "百日精算师" },
      { days = 180,  quality = 5, achName = "铁律半年", title = "铁律大财阀" },
      { days = 365,  quality = 5, achName = "周年金算", title = "周年守财神" },
      { days = 730,  quality = 5, achName = "双年银库", title = "双载金算尊者" },
      { days = 1095, quality = 6, achName = "三载节流", title = "三载铁算宗师" },
      { days = 1825, quality = 6, achName = "五载盈仓", title = "五载聚宝帝君" },
      { days = 3650, quality = 6, achName = "十载不朽", title = "十载不朽金库" },
    },
  },
  {
    id = "end_runs_3",
    name = "每日三本打卡",
    desc = "单日全号通关任意副本达到 3 次即完成当日打卡",
    kind = "runs",
    dailyTarget = 3,
    unit = "次",
    icon = "Interface\\Icons\\INV_Misc_Key_14",
    tiers = {
      { days = 30,   quality = 3, achName = "月行地下城", title = "副本常青树" },
      { days = 60,   quality = 4, achName = "铁脚劳模", title = "地下城劳模" },
      { days = 100,  quality = 4, achName = "百日清本", title = "百日刷本狂魔" },
      { days = 180,  quality = 5, achName = "半年秘境", title = "秘境主宰" },
      { days = 365,  quality = 5, achName = "远征周年", title = "周年远征军" },
      { days = 730,  quality = 5, achName = "双年征途", title = "双载秘境战神" },
      { days = 1095, quality = 6, achName = "三载破军", title = "三载副本统帅" },
      { days = 1825, quality = 6, achName = "五载无双", title = "五载远征传奇" },
      { days = 3650, quality = 6, achName = "十载征战", title = "十载永恒征伐者" },
    },
  },
  {
    id = "end_farm_2",
    name = "每日野外打卡",
    desc = "单日全号完成野外刷金记录达到 2 次即完成当日打卡",
    kind = "farms",
    dailyTarget = 2,
    unit = "次",
    icon = "Interface\\Icons\\INV_Misc_Herb_07",
    tiers = {
      { days = 30,   quality = 3, achName = "荒野月度", title = "荒野拓荒者" },
      { days = 60,   quality = 4, achName = "旷野寻踪", title = "旷野寻宝王" },
      { days = 100,  quality = 4, achName = "百日拾荒", title = "百日拾荒宗师" },
      { days = 180,  quality = 5, achName = "游侠半年", title = "艾泽拉斯游侠" },
      { days = 365,  quality = 5, achName = "大地周年", title = "大地之子" },
      { days = 730,  quality = 5, achName = "双年行者", title = "双载荒野领主" },
      { days = 1095, quality = 6, achName = "三载巡游", title = "三载旷野圣徒" },
      { days = 1825, quality = 6, achName = "五载苍穹", title = "五载自然守护者" },
      { days = 3650, quality = 6, achName = "十载山海", title = "十载大地主宰" },
    },
  },
}

local function EndEnsureDB()
  if not DS.db then return {}, {} end
  if type(DS.db.endlessGoals) ~= "table" then DS.db.endlessGoals = {} end
  if type(DS.db.achievements) ~= "table" then DS.db.achievements = {} end
  return DS.db.endlessGoals, DS.db.achievements
end

local END_MONTH_DAYS = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
local function EndPrevDay(dk)
  if type(dk) ~= "string" then return nil end
  local ys, ms, ds = string.match(dk, "^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
  if not ys then return nil end
  local y, m, d = tonumber(ys), tonumber(ms), tonumber(ds)
  if not y or not m or not d then return nil end
  d = d - 1
  if d < 1 then
    m = m - 1
    if m < 1 then
      m = 12
      y = y - 1
    end
    d = END_MONTH_DAYS[m] or 30
    if m == 2 and ((y % 4 == 0 and y % 100 ~= 0) or (y % 400 == 0)) then
      d = 29
    end
  end
  return string.format("%04d-%02d-%02d", y, m, d)
end

local function EndCalcDayStats()
  local byDayInc, byDayExp, byDayRuns, byDayFarms = {}, {}, {}, {}
  if not DS.db or type(DS.db.chars) ~= "table" then
    return byDayInc, byDayExp, byDayRuns, byDayFarms
  end
  for _, cd in pairs(DS.db.chars) do
    if type(cd) == "table" then
      if type(cd.ledger) == "table" then
        for dk, lv in pairs(cd.ledger) do
          if type(dk) == "string" and type(lv) == "table" then
            byDayInc[dk] = (byDayInc[dk] or 0) + (tonumber(lv.income) or 0)
            byDayExp[dk] = (byDayExp[dk] or 0) + (tonumber(lv.expense) or 0)
          end
        end
      end
      if type(cd.runs) == "table" then
        for _, r in ipairs(cd.runs) do
          if type(r) == "table" and r.at then
            local dk = DS.PeriodKey(r.at, "day")
            byDayRuns[dk] = (byDayRuns[dk] or 0) + 1
          end
        end
      end
      if type(cd.farms) == "table" then
        for _, f in ipairs(cd.farms) do
          if type(f) == "table" and f.at then
            local dk = DS.PeriodKey(f.at, "day")
            byDayFarms[dk] = (byDayFarms[dk] or 0) + 1
          end
        end
      end
    end
  end
  return byDayInc, byDayExp, byDayRuns, byDayFarms
end

local function EndFindAnyDef(id)
  for _, d in ipairs(DS.OFFICIAL_CHALLENGES) do
    if d.id == id then return d end
  end
  if type(id) == "string" and DS.ENDLESS_CHALLENGES then
    local tid, dstr = string.match(id, "^([^:]+):(%d+)$")
    local td = tonumber(dstr)
    if tid and td then
      for _, ed in ipairs(DS.ENDLESS_CHALLENGES) do
        if ed.id == tid then
          for _, t in ipairs(ed.tiers) do
            if t.days == td then
              return {
                id = id,
                trackId = ed.id,
                days = t.days,
                quality = t.quality,
                achName = t.achName,
                title = t.title,
                icon = ed.icon,
                desc = string.format("%s累计达标 %d 天", ed.name, t.days),
                isEndless = true,
              }
            end
          end
        end
      end
    end
  end
  return nil
end

function DS.AllAchievementsCatalog()
  local out = {}
  for _, d in ipairs(DS.OFFICIAL_CHALLENGES or {}) do
    out[#out + 1] = {
      id = d.id,
      group = "short",
      achName = d.achName,
      title = d.title,
      quality = d.quality,
      icon = d.icon,
      desc = d.desc,
      days = d.days,
    }
  end
  for _, ed in ipairs(DS.ENDLESS_CHALLENGES or {}) do
    for _, t in ipairs(ed.tiers or {}) do
      out[#out + 1] = {
        id = ed.id .. ":" .. tostring(t.days),
        group = "endless",
        trackId = ed.id,
        achName = t.achName,
        title = t.title,
        quality = t.quality,
        icon = ed.icon,
        desc = string.format("%s累计达标 %d 天", ed.name, t.days),
        days = t.days,
      }
    end
  end
  return out
end

function DS.ToggleEndlessPin(id)
  local eg = EndEnsureDB()
  if not eg[id] then
    eg[id] = { id = id, days = {}, totalDays = 0, streak = 0, bestStreak = 0, todayVal = 0, todayDone = false, pinned = true, collapsed = false }
  else
    eg[id].pinned = not eg[id].pinned
  end
  if DS.UI and DS.UI.RefreshGoalHUD then pcall(DS.UI.RefreshGoalHUD) end
  if DS.UI and DS.UI.RefreshGoalPanel then pcall(DS.UI.RefreshGoalPanel) end
end

function DS.EvaluateEndlessGoals(silent)
  local eg, ach = EndEnsureDB()
  local today = GoalTodayStr()
  local rev = DS._dataRev or 0
  if not silent and DS._evalEndRev == rev and DS._evalEndDay == today then
    return
  end
  DS._evalEndRev, DS._evalEndDay = rev, today
  local byDayInc, byDayExp, byDayRuns, byDayFarms = EndCalcDayStats()
  local changed = false
  local unlockedNew = false
  for _, def in ipairs(DS.ENDLESS_CHALLENGES or {}) do
    local st = eg[def.id]
    if type(st) ~= "table" then
      st = { id = def.id, days = {}, totalDays = 0, streak = 0, bestStreak = 0, todayVal = 0, todayDone = false, pinned = false, collapsed = false }
      eg[def.id] = st
    end
    if type(st.days) ~= "table" then st.days = {} end

    -- 汇总所有历史与今日达标日期（days 集合只增不减）
    local dayMap = {}
    if def.kind == "income" then
      for dk, inc in pairs(byDayInc) do
        dayMap[dk] = inc
        if inc >= def.dailyTarget and not st.days[dk] then st.days[dk] = true; changed = true end
      end
    elseif def.kind == "net" then
      for dk, inc in pairs(byDayInc) do
        local net = inc - (byDayExp[dk] or 0)
        dayMap[dk] = net
        if net >= def.dailyTarget and not st.days[dk] then st.days[dk] = true; changed = true end
      end
    elseif def.kind == "runs" then
      for dk, cnt in pairs(byDayRuns) do
        dayMap[dk] = cnt
        if cnt >= def.dailyTarget and not st.days[dk] then st.days[dk] = true; changed = true end
      end
    elseif def.kind == "farms" then
      for dk, cnt in pairs(byDayFarms) do
        dayMap[dk] = cnt
        if cnt >= def.dailyTarget and not st.days[dk] then st.days[dk] = true; changed = true end
      end
    end

    local sortedDays = {}
    for dk, v in pairs(st.days) do
      if v and type(dk) == "string" then sortedDays[#sortedDays + 1] = dk end
    end
    table.sort(sortedDays)
    local totalDays = #sortedDays

    -- 计算当前连胜（截至今天；若今天未达标但昨天达标则保留昨日连胜）
    local streak = 0
    local cursor = st.days[today] and today or EndPrevDay(today)
    local guard = 0
    while cursor and st.days[cursor] and guard < 5000 do
      streak = streak + 1
      cursor = EndPrevDay(cursor)
      guard = guard + 1
    end

    -- 计算历史最长连胜
    local best, run = 0, 0
    local prevD = nil
    for _, dk in ipairs(sortedDays) do
      if prevD and EndPrevDay(dk) == prevD then
        run = run + 1
      else
        run = 1
      end
      if run > best then best = run end
      prevD = dk
    end
    if (tonumber(st.bestStreak) or 0) > best then best = tonumber(st.bestStreak) end

    local todayVal = dayMap[today] or 0
    local todayDone = (st.days[today] == true)
    if st.totalDays ~= totalDays or st.streak ~= streak or st.bestStreak ~= best or st.todayVal ~= todayVal or st.todayDone ~= todayDone then
      st.totalDays = totalDays
      st.streak = streak
      st.bestStreak = best
      st.todayVal = todayVal
      st.todayDone = todayDone
      changed = true
    end

    -- 检查五档里程碑称号解锁
    local nowTs = time()
    for _, t in ipairs(def.tiers or {}) do
      local achId = def.id .. ":" .. tostring(t.days)
      if totalDays >= t.days and not ach[achId] then
        ach[achId] = {
          id = achId,
          trackId = def.id,
          days = t.days,
          achName = t.achName,
          title = t.title,
          quality = t.quality,
          unlockedAt = nowTs,
        }
        if not DS.db.equippedTitle then
          DS.db.equippedTitle = achId
        end
        changed = true
        unlockedNew = true
        if not silent then
          local qCol = DS.QUALITY_HEX[t.quality] or "|cfff5c542"
          local msg = string.format("★ 打卡里程碑解锁：【%s】（累计 %d 天）获得荣誉称号 %s【%s】|r！", t.achName, t.days, qCol, t.title)
          DS.Print("|cff34d399" .. msg)
          GoalNotify(string.format("★ 打卡达成 %d 天：%s · 称号【%s】", t.days, t.achName, t.title))
        end
      end
    end
  end

  if changed and DS.UI then
    if DS.UI.RefreshGoalHUD then pcall(DS.UI.RefreshGoalHUD) end
    if DS.UI.RefreshGoalPanel then pcall(DS.UI.RefreshGoalPanel) end
    if unlockedNew and DS.UI.RefreshMain then pcall(DS.UI.RefreshMain) end
  end
end

function DS.EquipTitle(id)
  local _, ach = OffEnsureDB()
  if not id or id == "" then
    DS.db.equippedTitle = nil
    DS.Print("|cfff5c542[称号]|r 已卸下当前荣誉称号。")
  elseif ach[id] then
    local def = EndFindAnyDef(id)
    DS.db.equippedTitle = id
    local tName = (def and def.title) or ach[id].title or ""
    local qCol = DS.QUALITY_HEX[(def and def.quality) or ach[id].quality or 4] or "|cfff5c542"
    DS.Print(string.format("|cfff5c542[称号]|r 已佩戴荣誉称号：%s【%s】|r", qCol, tName))
  end
  DS.BumpDataRev()
  if DS.UI and DS.UI.RefreshMain then pcall(DS.UI.RefreshMain) end
  if DS.UI and DS.UI.RefreshGoalPanel then pcall(DS.UI.RefreshGoalPanel) end
end

function DS.GetEquippedTitle()
  if not DS.db or not DS.db.equippedTitle then return nil end
  local id = DS.db.equippedTitle
  local _, ach = OffEnsureDB()
  if not ach[id] then return nil end
  local def = EndFindAnyDef(id)
  return {
    id = id,
    title = (def and def.title) or ach[id].title or "",
    achName = (def and def.achName) or ach[id].achName or "",
    quality = (def and def.quality) or ach[id].quality or 4,
  }
end

function DS.OfficialGoalStats()
  local og, ach = OffEnsureDB()
  local shortUnlocked, active = 0, 0
  for _, def in ipairs(DS.OFFICIAL_CHALLENGES) do
    if ach[def.id] then shortUnlocked = shortUnlocked + 1 end
    local st = og[def.id]
    if st and st.status == "active" then active = active + 1 end
  end
  local endlessTotal, endlessUnlocked = 0, 0
  for _, ed in ipairs(DS.ENDLESS_CHALLENGES or {}) do
    for _, t in ipairs(ed.tiers or {}) do
      endlessTotal = endlessTotal + 1
      if ach[ed.id .. ":" .. tostring(t.days)] then
        endlessUnlocked = endlessUnlocked + 1
      end
    end
  end
  local shortTotal = #DS.OFFICIAL_CHALLENGES
  return {
    total = shortTotal + endlessTotal,
    unlocked = shortUnlocked + endlessUnlocked,
    shortTotal = shortTotal,
    shortUnlocked = shortUnlocked,
    endlessTotal = endlessTotal,
    endlessUnlocked = endlessUnlocked,
    active = active,
  }
end

function DS.EvaluateOfficialGoals(silent)
  local og, ach = OffEnsureDB()
  local today = GoalTodayStr()
  local rev = DS._dataRev or 0
  if not silent and DS._evalOffRev == rev and DS._evalOffDay == today then
    return
  end
  DS._evalOffRev, DS._evalOffDay = rev, today
  local changed = false
  for _, def in ipairs(DS.OFFICIAL_CHALLENGES) do
    local st = og[def.id]
    if st and st.status == "active" then
      if def.mode == "daily" then
        local r = DS.CalcOfficialDaily(def, st.startDay or today, today)
        if st.doneDays ~= r.doneDays or st.todayVal ~= r.todayVal or st.todayDone ~= r.todayDone or (tonumber(st.current) or 0) ~= r.doneDays then
          st.doneDays = r.doneDays
          st.todayVal = r.todayVal
          st.todayDone = r.todayDone
          st.current = r.doneDays
          changed = true
        end
        if r.doneDays >= def.days and not r.broken then
          st.status = "done"
          st.doneAt = time()
          st.failReason = nil
          ach[def.id] = {
            id = def.id,
            achName = def.achName,
            title = def.title,
            quality = def.quality,
            unlockedAt = st.doneAt,
          }
          if not DS.db.equippedTitle then
            DS.db.equippedTitle = def.id
          end
          changed = true
          if not silent then
            local qCol = DS.QUALITY_HEX[def.quality] or "|cfff5c542"
            local msg = string.format("★ 成就解锁：【%s】获得荣誉称号 %s【%s】|r！", def.achName, qCol, def.title)
            DS.Print("|cff34d399" .. msg)
            GoalNotify(string.format("★ 成就解锁：%s · 称号【%s】", def.achName, def.title))
          end
        elseif r.broken or today > (st.endDay or today) then
          st.status = "expired"
          if r.broken then
            st.failReason = string.format("第%d天(%s)未达标", r.failDayIdx or 1, string.sub(r.failDay or "", 6))
          else
            st.failReason = "已逾期"
          end
          changed = true
          if not silent then
            DS.Print(string.format("|cffff6b6b[官方挑战]|r %s %s，已中断，可随时重新接取。", def.name, st.failReason))
          end
        elseif r.todayDone and st.lastNotifiedDay ~= today then
          st.lastNotifiedDay = today
          changed = true
          if not silent then
            DS.Print(string.format("|cff34d399[官方挑战]|r %s 今日任务已达标（已连续完成 %d/%d 天），明天继续加油！", def.name, r.doneDays, def.days))
          end
        end
      else
        local cur = OffCalcProgress(def, st.startDay or today, st.endDay or today)
        if cur ~= (tonumber(st.current) or 0) then
          st.current = cur
          changed = true
        end
        if cur >= def.target then
          st.status = "done"
          st.doneAt = time()
          ach[def.id] = {
            id = def.id,
            achName = def.achName,
            title = def.title,
            quality = def.quality,
            unlockedAt = st.doneAt,
          }
          if not DS.db.equippedTitle then
            DS.db.equippedTitle = def.id
          end
          changed = true
          if not silent then
            local qCol = DS.QUALITY_HEX[def.quality] or "|cfff5c542"
            local msg = string.format("★ 成就解锁：【%s】获得荣誉称号 %s【%s】|r！", def.achName, qCol, def.title)
            DS.Print("|cff34d399" .. msg)
            GoalNotify(string.format("★ 成就解锁：%s · 称号【%s】", def.achName, def.title))
          end
        elseif today > (st.endDay or today) then
          st.status = "expired"
          st.failReason = "已逾期"
          changed = true
        end
      end
    end
  end
  if changed and DS.UI then
    if DS.UI.RefreshGoalHUD then pcall(DS.UI.RefreshGoalHUD) end
    if DS.UI.RefreshGoalPanel then pcall(DS.UI.RefreshGoalPanel) end
    if DS.UI.RefreshMain then pcall(DS.UI.RefreshMain) end
  end
end
