-- CH 收支账本 (CHGoldStats)
-- UI.lua：常驻面板（一张小报表，右键有菜单）和主窗口（爆本计时、历史记录、按副本汇总）
--
-- 排版：字大、说明少。主窗口从上到下是
--   顶部状态区（正在计时的，或者上一次的，大字）→ 爆本计时（三列）→ 历史记录 / 按副本汇总

local DS = CHGoldStats
local UI = {}
DS.UI = UI
local function L(s) return (DS.L and DS.L(s)) or s end

local MAIN_W, MAIN_H = 910, 844
local ROWS, ROW_H = 11, 30
local LOCK_ROWS = 4

-- 字号
local FS_TITLE, FS_SECTION, FS_BIG, FS_TIME = 19, 16, 24, 36
local FS_BODY, FS_CELL, FS_SMALL, FS_BTN = 15, 15, 13, 14

-- 配色（深邃暗金仪表盘 + 层次卡片 + 柔和语义色）
local C = {
  bg = { 0.05, 0.06, 0.09, 0.97 },
  headerBg = { 0.08, 0.10, 0.15, 0.98 },
  box = { 0.09, 0.11, 0.16, 0.96 },
  border = { 0.36, 0.43, 0.58, 0.85 },
  accent = { 0.95, 0.78, 0.25, 0.92 }, -- 鎏金高光
  gold = "|cffffd100",
  green = "|cff38e065",
  red = "|cffff5c5c",
  grey = "|cff9aa3b2",
  dim = "|cff687080",
  blue = "|cff7fd0ff",
  cyan = "|cff48e2c2",
  orange = "|cffffa433",
  white = "|cffeceff4",
  header = "|cff94bce8",
  purple = "|cffc488ff",
}

-- 收支分类专属图标与色彩规范（用于列表图标徽章、弹窗与分类占比示意图条）
local INCOME_STYLE = {
  auction = { icon = "Interface\\Icons\\INV_Misc_Coin_17", col = "|cffffcc33", rgb = { 0.96, 0.78, 0.22 }, short = "拍卖" },
  vendor  = { icon = "Interface\\Icons\\INV_Misc_Bag_10",  col = "|cff38e065", rgb = { 0.24, 0.84, 0.44 }, short = "卖店" },
  loot    = { icon = "Interface\\Icons\\INV_Misc_Coin_01", col = "|cffffdf66", rgb = { 0.90, 0.82, 0.36 }, short = "拾取" },
  quest   = { icon = "Interface\\Icons\\INV_Misc_Note_01", col = "|cff66c8ff", rgb = { 0.38, 0.76, 0.98 }, short = "任务" },
  trade   = { icon = "Interface\\Icons\\INV_Misc_Coin_05", col = "|cff48e2c2", rgb = { 0.28, 0.88, 0.76 }, short = "交易" },
  mail    = { icon = "Interface\\Icons\\INV_Letter_15",    col = "|cff94c6ff", rgb = { 0.56, 0.76, 0.98 }, short = "邮箱" },
  other   = { icon = "Interface\\Icons\\INV_Misc_Coin_02", col = "|cffb0b8c8", rgb = { 0.65, 0.70, 0.78 }, short = "其他" },
}
local EXPENSE_STYLE = {
  repair   = { icon = "Interface\\Icons\\Trade_BlackSmithing",    col = "|cffff6b6b", rgb = { 0.94, 0.38, 0.38 }, short = "修装" },
  auction  = { icon = "Interface\\Icons\\INV_Misc_Coin_17",       col = "|cffffa433", rgb = { 0.96, 0.62, 0.22 }, short = "拍卖" },
  merchant = { icon = "Interface\\Icons\\INV_Misc_Bag_08",        col = "|cff6eb2ff", rgb = { 0.42, 0.68, 0.98 }, short = "采购" },
  trainer  = { icon = "Interface\\Icons\\INV_Misc_Book_09",       col = "|cff5ce1e6", rgb = { 0.34, 0.84, 0.90 }, short = "技能" },
  taxi     = { icon = "Interface\\Icons\\Ability_Mount_Wyvern_01", col = "|cff7ed957", rgb = { 0.50, 0.84, 0.38 }, short = "飞行" },
  trade    = { icon = "Interface\\Icons\\INV_Misc_Coin_05",       col = "|cffe07bff", rgb = { 0.86, 0.48, 0.96 }, short = "交易" },
  mail     = { icon = "Interface\\Icons\\INV_Letter_15",          col = "|cffaa99ff", rgb = { 0.66, 0.60, 0.98 }, short = "邮资" },
  other    = { icon = "Interface\\Icons\\INV_Misc_PocketWatch_02", col = "|cffb0b8c8", rgb = { 0.62, 0.68, 0.76 }, short = "其他" },
}
local PALETTE_RGB = {
  { 0.95, 0.78, 0.25 }, { 0.30, 0.74, 0.96 }, { 0.26, 0.84, 0.48 },
  { 0.76, 0.50, 0.96 }, { 0.96, 0.56, 0.26 }, { 0.32, 0.86, 0.76 },
}
local PALETTE_HEX = {
  "|cfff2c740", "|cff4dbdf5", "|cff42d67a",
  "|cffc280f5", "|cfff58f42", "|cff52dbc2",
}

local main, hud, minimapBtn, exportFrame, settingsFrame, unsoldFrame, RefreshUnsoldUI, bankFrame, RefreshBankUI
local exportScope = "today"
local exportAllChars = false
local tab, page = "history", 1
local allChars = false -- 主窗口视角：false 当前角色，true 全部角色
local expenseFilter, incomeFilter = "all", "all" -- 明细筛选
local EXPENSE_FILTERS = { "all", "repair", "auction", "merchant", "trade", "mail", "other" }
local INCOME_FILTERS = { "all", "auction", "trade", "vendor", "quest", "loot", "mail" }
UI.HISTORY_FILTERS = { "all", "today", "week", "party", "raid" }
UI.HISTORY_LABEL = { all = "全部", today = "今天", week = "本周", party = "五人本", raid = "团队本" }
UI.historyFilter = "all"
UI.BOSS_FILTERS = { "all", "raid", "party" }
UI.BOSS_FILTER_LABEL = { all = "全部", raid = "仅团本", party = "五人本" }
UI.bossKillFilter = "all"
UI.mainQuery = ""
local RULE_PRESETS = { { 5, 60, false, true, false }, { 10, 60, false, true, false }, { 3, 60, false, false, false }, { 2, 60, false, true, true }, { 1, 60, false, false, false } }
-- 爆本规则预设（右键菜单、设置窗口共用）：limit, window, 出本起算, 全本共享
UI.RULE_CHOICES = {
  { key = "infinite", label = "无限服：过去60分最多2个进度（出本后释放）", limit = 2, window = 60, leave = true, global = true },
  { key = "classic", label = "怀旧服：全本共享 5次/60分（进本起算）", limit = 5, window = 60, leave = false, global = true },
  { key = "retail", label = "正式服：全本共享 10次/60分", limit = 10, window = 60, leave = false, global = true },
  { key = "strict", label = "严格：同一副本 1次/60分", limit = 1, window = 60, leave = false, global = false },
}
function UI.RuleIs(p)
  local s = DS.db and DS.db.settings
  if not s then return false end
  return s.limit == p.limit and s.window == p.window and (s.lockByLeave == true) == p.leave
    and (s.lockGlobal == true) == p.global and not s.lockByReset
end
function UI.ApplyRule(p)
  local s = DS.db.settings
  s.limit, s.window, s.lockByLeave, s.lockGlobal, s.lockByReset, s.ruleSet = p.limit, p.window, p.leave, p.global, false, true
  DS.lockWatch = nil
  DS.Refresh()
end
local clearArmed = 0
local rows = {}
local B = {} -- 主窗口按钮集合（合表以控制 Lua 5.1 upvalue 数量远低于 60 上限）
local tabButtons = {} -- 七个页签的按钮：[页签名] = 按钮

-- 每一种页签的列：x 是左边缘（列表里的位置），w 是宽度，right 为真时靠右对齐
-- 列表全宽 870（窗口 910 两边各留 20），所有页签右边缘统一对齐 870
local PERIOD_COLS = {
  { x = 0, w = 176, title = "时段" },
  { x = 184, w = 56, title = "次数", right = true },
  { x = 248, w = 154, title = "收入", right = true },
  { x = 410, w = 154, title = "支出", right = true },
  { x = 572, w = 154, title = "净余", right = true },
  { x = 734, w = 136, title = "拾取参考", right = true },
}
local COLS = {
  history = {
    { x = 0, w = 116, title = "时间" },
    { x = 124, w = 220, title = "副本" },
    { x = 352, w = 96, title = "用时", right = true },
    { x = 456, w = 164, title = "收入", right = true },
    { x = 628, w = 156, title = "拾取参考", right = true },
    { x = 792, w = 78, title = "首领", right = true },
  },
  summary = {
    { x = 0, w = 240, title = "副本" },
    { x = 248, w = 70, title = "次数", right = true },
    { x = 326, w = 116, title = "平均用时", right = true },
    { x = 450, w = 106, title = "最快", right = true },
    { x = 564, w = 136, title = "每小时", right = true },
    { x = 708, w = 162, title = "总收入", right = true },
  },
  day = PERIOD_COLS,
  week = PERIOD_COLS,
  month = PERIOD_COLS,
  incomes = {
    { x = 0, w = 116, title = "时间" },
    { x = 124, w = 116, title = "类别" },
    { x = 248, w = 446, title = "明细" },
    { x = 702, w = 168, title = "收入", right = true },
  },
  expenses = {
    { x = 0, w = 116, title = "时间" },
    { x = 124, w = 116, title = "类别" },
    { x = 248, w = 446, title = "明细" },
    { x = 702, w = 168, title = "花费", right = true },
  },
  trades = {
    { x = 0, w = 116, title = "时间" },
    { x = 124, w = 146, title = "对象" },
    { x = 278, w = 416, title = "交易物品" },
    { x = 702, w = 168, title = "净收支", right = true },
  },
  valuables = {
    { x = 0, w = 116, title = "时间" },
    { x = 124, w = 186, title = "来源" },
    { x = 318, w = 300, title = "物品" },
    { x = 626, w = 70, title = "数量", right = true },
    { x = 704, w = 166, title = "参考价 / 支出", right = true },
  },
  auction = {
    { x = 0, w = 246, title = "物品" },
    { x = 254, w = 68, title = "已卖", right = true },
    { x = 330, w = 126, title = "成本", right = true },
    { x = 464, w = 132, title = "实收", right = true },
    { x = 604, w = 132, title = "净盈亏", right = true },
    { x = 744, w = 126, title = "待售", right = true },
  },
  farms = {
    { x = 0, w = 116, title = "时间" },
    { x = 124, w = 216, title = "区域" },
    { x = 348, w = 96, title = "用时", right = true },
    { x = 452, w = 136, title = "直接金币", right = true },
    { x = 596, w = 136, title = "拾取参考", right = true },
    { x = 740, w = 130, title = "每小时", right = true },
  },
  raid = {
    { x = 0, w = 106, title = "时间" },
    { x = 114, w = 146, title = "副本" },
    { x = 268, w = 164, title = "首领" },
    { x = 440, w = 88, title = "用时", right = true },
    { x = 538, w = 332, title = "掉落物品" },
  },
}
-- 按天、按周、按月的页签：页签上的字、列表第一列的标题
local PERIOD_TABS = {
  { key = "day", text = "按天", head = "日期", unit = "天" },
  { key = "week", text = "按周", head = "周（周一起）", unit = "周" },
  { key = "month", text = "按月", head = "月份", unit = "月" },
}
local PERIOD_HEAD = {}
for _, t in ipairs(PERIOD_TABS) do
  PERIOD_HEAD[t.key] = t.head
end

-- ---------------------------------------------------------------------------
-- 小工具
-- ---------------------------------------------------------------------------

local function Panel(name, parent, width, height)
  local frame, ok, created
  ok, created = pcall(CreateFrame, "Frame", name, parent or UIParent, "BackdropTemplate")
  if ok then
    frame = created
  else
    frame = CreateFrame("Frame", name, parent or UIParent)
  end
  frame:SetSize(width, height)
  frame:SetFrameStrata("DIALOG")
  frame:SetClampedToScreen(true)
  local hasBackdrop = false
  if frame.SetBackdrop then
    hasBackdrop = pcall(frame.SetBackdrop, frame, {
      bgFile = "Interface\\Buttons\\WHITE8x8",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      tile = false,
      edgeSize = 12,
      insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    if hasBackdrop then
      pcall(frame.SetBackdropColor, frame, C.bg[1], C.bg[2], C.bg[3], C.bg[4])
      pcall(frame.SetBackdropBorderColor, frame, C.border[1], C.border[2], C.border[3], C.border[4])
    end
  end
  if not hasBackdrop then
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(frame)
    bg:SetColorTexture(C.bg[1], C.bg[2], C.bg[3], C.bg[4])
  end
  -- 1px 顶边柔金高光线，增强暗金仪表盘质感
  local topGlow = frame:CreateTexture(nil, "OVERLAY")
  topGlow:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -3)
  topGlow:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -14, -3)
  topGlow:SetHeight(1)
  topGlow:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 0.55)
  frame:Hide()
  return frame
end

local function Text(parent, size, justifyH)
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  local font, _, flags = GameFontHighlight:GetFont()
  fs:SetFont(font, size or FS_BODY, flags)
  fs.justify = justifyH
  if justifyH then
    fs:SetJustifyH(justifyH)
  else
    fs:SetJustifyH("LEFT")
  end
  pcall(fs.SetWordWrap, fs, false)
  return fs
end

-- 一个汉字大约一个字宽，字母数字大约半个多：这么宽的地方放得下几个字
local function FitChars(width, size)
  return math.max(2, math.floor(width / ((size or FS_BODY) * 0.55)))
end

-- 在窗口左上角坐标系里放一段文字（y 从顶部往下算）。放不下就在省略号处截断
local function AddText(parent, text, x, y, width, height, size, justifyH)
  local fs = Text(parent, size, justifyH)
  fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
  fs:SetWidth(width)
  fs:SetHeight(height)
  fs:SetText(DS.Cut(L(text), FitChars(width, size)))
  return fs
end

-- 换一行字（按这一行的宽度截好）
local function SetText(fs, text)
  fs:SetText(DS.Cut(L(text), FitChars(fs:GetWidth(), select(2, fs:GetFont()))))
end

-- 一块单色的底，铺满 parent。用来做分区底色、斑马纹、按钮的底
local function Shade(parent, r, g, b, a)
  local t = parent:CreateTexture(nil, "BACKGROUND")
  t:SetAllPoints(parent)
  t:SetColorTexture(r, g, b, a)
  return t
end

-- 一块单色的底，比 parent 四边各缩进 inset
local function ShadeInset(parent, inset, r, g, b, a)
  local t = parent:CreateTexture(nil, "BACKGROUND")
  t:SetPoint("TOPLEFT", parent, "TOPLEFT", inset, -inset)
  t:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -inset, inset)
  t:SetColorTexture(r, g, b, a)
  return t
end

-- 细横线（支持自定义颜色）
local function Rule(parent, x, y, width, r, g, b, a)
  local t = parent:CreateTexture(nil, "BORDER")
  t:SetColorTexture(r or C.border[1], g or C.border[2], b or C.border[3], a or 0.45)
  t:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
  t:SetSize(width, 1)
  return t
end

-- 给一个区域画 1px 精致细边框（返回 4 条边，方便按透明度或悬停改色）
local function ThinBorder(parent, r, g, b, a)
  r, g, b, a = r or C.border[1], g or C.border[2], b or C.border[3], a or 0.5
  local edges = {}
  local top = parent:CreateTexture(nil, "BORDER")
  top:SetColorTexture(r, g, b, a)
  top:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
  top:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, 0)
  top:SetHeight(1)
  edges[1] = top

  local bot = parent:CreateTexture(nil, "BORDER")
  bot:SetColorTexture(r, g, b, a)
  bot:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 0, 0)
  bot:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
  bot:SetHeight(1)
  edges[2] = bot

  local left = parent:CreateTexture(nil, "BORDER")
  left:SetColorTexture(r, g, b, a)
  left:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
  left:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 0, 0)
  left:SetWidth(1)
  edges[3] = left

  local right = parent:CreateTexture(nil, "BORDER")
  right:SetColorTexture(r, g, b, a)
  right:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, 0)
  right:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
  right:SetWidth(1)
  edges[4] = right

  return edges
end

local function SetBorderColor(edges, r, g, b, a)
  if not edges then return end
  for i = 1, #edges do
    edges[i]:SetColorTexture(r, g, b, a)
  end
end

-- 页签按钮：选中的那个用金色字 + 暖金底 + 底部 2px 鎏金高亮线，没选中的用白字暗底
local function SetTabButton(b, active)
  b.active = active
  b:SetText((active and C.gold or C.white) .. b.plain .. "|r")
  if b.bg then
    if active then
      b.bg:SetColorTexture(0.18, 0.15, 0.10, 0.96)
    else
      b.bg:SetColorTexture(0.10, 0.12, 0.18, 0.92)
    end
  end
  if b.edges then
    if active then
      SetBorderColor(b.edges, 0.85, 0.70, 0.25, 0.85)
    else
      SetBorderColor(b.edges, 0.26, 0.31, 0.42, 0.60)
    end
  end
  if b.accentBar then
    if active then
      b.accentBar:Show()
    else
      b.accentBar:Hide()
    end
  end
end

function UI.IconTag(path, size)
  local sz = tonumber(size) or 13
  return string.format("|T%s:%d:%d:0:0:64:64:5:59:5:59|t ", path, sz, sz)
end

-- 生成带专属图标与语义色的收支类别徽章（如 "[图标] 修理装备"）
local function KindBadge(kind, isIncome, useShort)
  local tbl = isIncome and INCOME_STYLE or EXPENSE_STYLE
  local st = tbl[kind]
  local fb = tbl.other
  local fullLbl = (isIncome and DS.INCOME_LABEL[kind]) or (not isIncome and DS.EXPENSE_LABEL[kind])
  local lbl = useShort and ((st and st.short) or fullLbl or kind or fb.short) or (fullLbl or (st and st.short) or fb.short)
  local draw = st or fb
  return UI.IconTag(draw.icon, 13) .. draw.col .. L(lbl) .. "|r"
end

-- 去除收支明细列中与类别列重复的冗余前缀（保留物品链接、合并笔数与关键动作）
local function CleanCashDetail(rawText, kind, isIncome, zone)
  local s = tostring(rawText or "")
  if isIncome then
    if kind == "vendor" then
      if s == "商人卖店" then return (zone and zone ~= "") and (C.grey .. zone .. "|r") or C.grey .. "零散杂物|r" end
      s = s:gsub("^卖店%s+", ""):gsub("^商人卖店", "杂物")
    elseif kind == "auction" then
      s = s:gsub("^拍卖行售出%s+", ""):gsub("^拍卖成功：", ""):gsub("^拍卖成功:%s*", "")
    elseif kind == "loot" and s == "拾取金币" then
      return (zone and zone ~= "") and (C.grey .. zone .. "|r") or C.grey .. "怪物掉落|r"
    elseif kind == "quest" and s == "任务金币" then
      return (zone and zone ~= "") and (C.grey .. zone .. "|r") or C.grey .. "任务奖励|r"
    elseif kind == "mail" then
      s = s:gsub("^收到邮件：", "")
    end
  else
    if kind == "repair" then
      if s == "修理装备" then return (zone and zone ~= "") and (C.grey .. zone .. "|r") or C.grey .. "装备维修|r" end
      s = s:gsub("^修理装备", (zone and zone ~= "") and zone or "装备维修")
    elseif kind == "auction" then
      s = s:gsub("^拍卖行购买%s+", "买 "):gsub("^拍卖行上架%s+", C.dim .. "押金|r ")
    elseif kind == "merchant" then
      s = s:gsub("^商人购买%s+", "")
    elseif kind == "other" and s == "其他花费" then
      return (zone and zone ~= "") and (C.grey .. zone .. "（航班/服务）|r") or C.grey .. "航班 / 服务|r"
    end
  end
  return s
end

-- 榜单前三名金/银/铜排名微章
local function RankPrefix(rank)
  if rank == 1 then return "|cffffd100#1|r "
  elseif rank == 2 then return "|cffb8d4ff#2|r "
  elseif rank == 3 then return "|cffffa44d#3|r "
  end
  return string.format("%s#%d|r ", C.dim, rank)
end

local function CoinText(copper)
  local fn = DS.MoneyIcon or DS.Money
  if (tonumber(copper) or 0) < 0 then
    return C.red .. fn(copper, true, 11) .. "|r"
  end
  return C.green .. fn(copper, true, 11) .. "|r"
end

-- 去掉颜色码
local function Strip(text)
  local plain = tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", "")
  plain = plain:gsub("|r", "")
  return plain
end

-- 现代黑金极简按钮（替代暴雪原生暗红方块，带 1px 细边框与悬停鎏金高光）
local function Button(parent, text, width, height, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(width, height)
  b.plain = Strip(text)
  b.bg = ShadeInset(b, 1, 0.10, 0.12, 0.18, 0.92)
  b.edges = ThinBorder(b, 0.28, 0.34, 0.45, 0.65)
  local fs = Text(b, FS_BTN, "CENTER")
  fs:SetPoint("CENTER", 0, 0)
  b.label = fs
  if type(b.SetFontString) == "function" then
    pcall(b.SetFontString, b, fs)
  end
  local origSetText = b.SetText
  b.SetText = function(self, t)
    local cut = DS.Cut(L(t), FitChars(width - 12, FS_BTN))
    if origSetText then
      pcall(origSetText, self, cut)
    end
    fs:SetText(cut)
  end
  b.onHover = function(self, enter)
    if self.active then
      return
    end
    if enter then
      self.bg:SetColorTexture(0.16, 0.19, 0.27, 0.96)
      SetBorderColor(self.edges, 0.85, 0.72, 0.32, 0.85)
    else
      self.bg:SetColorTexture(0.10, 0.12, 0.18, 0.92)
      SetBorderColor(self.edges, 0.28, 0.34, 0.45, 0.65)
    end
  end
  b:SetScript("OnEnter", function(self) self:onHover(true) end)
  b:SetScript("OnLeave", function(self) self:onHover(false) end)
  b:SetText(text)
  b:SetScript("OnClick", DS.Try("按钮", onClick))
  return b
end

-- 页签按钮的辅助在上面已统一定义（含底部 2px 鎏金高亮线）

-- 悬停一个副本的爆本计时时的提示：每一次是几点进的本，最后一行是规则。
-- 主窗口的爆本计时和常驻面板的冷却列表用的是同一个
local function EntryTips(status, settings)
  local tips = {}
  if status.globalMode then
    tips[#tips + 1] = "全账号全五人本共享名额"
    local slots = status.activeSlots or {}
    local byLeave = settings.lockByLeave == true
    if status.serverBlocked and status.nextAt then
      tips[#tips + 1] = C.red .. string.format("服务器已拒绝进本，受限至 %s", date("%H:%M", status.nextAt)) .. "|r"
    end
    if #slots == 0 then
      tips[#tips + 1] = "当前没有正在占用的名额"
    else
      for _, slot in ipairs(slots) do
        local name = (type(slot.name) == "string" and slot.name ~= "") and (" " .. slot.name) or ""
        local who = (type(slot.char) == "string" and slot.char ~= "") and (" · " .. slot.char) or ""
        tips[#tips + 1] = string.format("%s%s%s", slot.group or "?", name, who)
        if byLeave then
          if slot.inside then
            tips[#tips + 1] = string.format("  %s 进本（本内进行中，出本后 %d 分钟释放）", date("%H:%M", slot.at), slot.window or settings.window)
          else
            tips[#tips + 1] = string.format("  %s 进 / %s 出 → %s 释放", date("%H:%M", slot.at), date("%H:%M", slot.leftAt or slot.at), date("%H:%M", slot.expiresAt))
          end
        else
          local tail = slot.expiresAt and date("%H:%M", slot.expiresAt) or "--:--"
          if slot.leftAt then
            tips[#tips + 1] = string.format("  %s 进 / %s 出 → %s 释放（进本起算）", date("%H:%M", slot.at), date("%H:%M", slot.leftAt), tail)
          else
            tips[#tips + 1] = string.format("  %s 进本 → %s 释放（进本起算）", date("%H:%M", slot.at), tail)
          end
        end
      end
    end
    tips[#tips + 1] = byLeave
      and string.format("规则：过去 %d 分钟内全账号最多 %d 个副本进度（出本后 %d 分钟滑出）", settings.window, settings.limit, settings.window)
      or string.format("规则：%d 分钟内全账号最多 %d 个进度（进本后计时）", settings.window, settings.limit)
    return tips
  elseif status.slotRow then
    local byLeave = settings.lockByLeave == true
    if status.char and status.char ~= "" then
      tips[#tips + 1] = "角色：" .. status.char
    end
    if byLeave then
      if status.inside then
        tips[#tips + 1] = string.format("%s 进本，当前仍在副本内", date("%m-%d %H:%M", status.at))
        tips[#tips + 1] = string.format("出本或重置后 %d 分钟释放此名额", status.window or settings.window)
      else
        tips[#tips + 1] = string.format("进本：%s | 出本：%s", date("%H:%M", status.at), date("%H:%M", status.leftAt or status.at))
        tips[#tips + 1] = string.format("释放：%s（共冷却 %d 分钟）", date("%H:%M", status.expiresAt), status.window or settings.window)
      end
    else
      tips[#tips + 1] = status.leftAt
        and string.format("进本：%s | 出本/离线：%s", date("%m-%d %H:%M", status.at), date("%H:%M", status.leftAt))
        or string.format("进本：%s（当前仍在副本内）", date("%m-%d %H:%M", status.at))
      tips[#tips + 1] = string.format("释放：%s（进本后 %d 分钟释放）", date("%H:%M", status.expiresAt), status.window or settings.window)
    end
    tips[#tips + 1] = string.format("规则：占用全本共享名额（%d 分钟内最多 %d 次）", settings.window, settings.limit)
    local grpList = DS.data and DS.data.entries and status.group and DS.data.entries[status.group]
    if type(grpList) == "table" and #grpList >= 2 then
      tips[#tips + 1] = C.dim .. "右键点击：合并为同一个进度（同 CD 误拆纠偏）|r"
    end
    return tips
  end
  for _, e in ipairs(DS.data.entries[status.group] or {}) do
    local name = (type(e.name) == "string" and e.name ~= "") and (" " .. e.name) or ""
    tips[#tips + 1] = string.format("%s 进的%s", date("%m-%d %H:%M", e.at), name)
  end
  tips[#tips + 1] = string.format("规则：%d 分钟内最多进 %d 次", settings.window, settings.limit)
  return tips
end

-- 控件的 tip 是一个字符串数组，一行一项
local function ShowTip(self)
  if not GameTooltip or not self.tip or #self.tip == 0 then
    return
  end
  GameTooltip:SetOwner(self, self.tipAnchor or "ANCHOR_RIGHT")
  GameTooltip:ClearLines()
  for i = 1, #self.tip do
    GameTooltip:AddLine(L(self.tip[i]), 0.9, 0.9, 0.9, true)
  end
  GameTooltip:Show()
end

-- 将未卖出物品清单追加到悬停提示行中（按总价降序，最多显示 maxShown 条）
local function AppendUnsoldLines(lines, unsoldItems, maxShown)
  if not unsoldItems or #unsoldItems == 0 then
    lines[#lines + 1] = C.dim .. "暂无未卖出物品（预计收益 = 净余）|r"
    return
  end
  lines[#lines + 1] = C.header .. string.format("未卖店/待售物品（共 %d 种）：|r", #unsoldItems)
  local limit = maxShown or 15
  local restCount, restTotal = 0, 0
  for i = 1, #unsoldItems do
    local item = unsoldItems[i]
    if i <= limit then
      local name = DS.ItemName(item.id)
      local unitText = DS.Money(item.unitPrice or 0)
      local totalText = DS.Money(item.totalPrice or 0)
      local srcText = item.sourceLabel or "估价"
      if (item.count or 1) > 1 then
        lines[#lines + 1] = string.format("  %s x%d  %s%s|r %s(单价 %s · %s)|r",
          name, item.count, C.gold, totalText, C.dim, unitText, srcText)
      else
        lines[#lines + 1] = string.format("  %s  %s%s|r %s(%s)|r",
          name, C.gold, totalText, C.dim, srcText)
      end
    else
      restCount = restCount + 1
      restTotal = restTotal + (item.totalPrice or 0)
    end
  end
  if restCount > 0 then
    lines[#lines + 1] = string.format("  %s... 其余 %d 种物品合计 %s|r",
      C.dim, restCount, DS.Money(restTotal))
  end
end

local function HideTip()
  if GameTooltip then
    GameTooltip:Hide()
  end
end

-- 给按钮挂悬停提示（放在 ShowTip / HideTip 定义之后）
local function AttachTip(btn, tipOrFn)
  btn:SetScript("OnEnter", DS.Try("按钮提示", function(self)
    if self.onHover then self:onHover(true) end
    self.tip = type(tipOrFn) == "function" and tipOrFn() or tipOrFn
    ShowTip(self)
  end))
  btn:SetScript("OnLeave", DS.Try("按钮提示", function(self)
    if self.onHover then self:onHover(false) end
    HideTip()
  end))
end

-- 可以拖着走，松手时把位置记进设置。lockKey 指定时，该设置为 true 则禁止拖拽防误触
local function MakeDraggable(frame, where, lockKey)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  local function FinishMove(self)
    if not self.isMoving then
      return
    end
    self.isMoving = nil
    self:StopMovingOrSizing()
    if self.SetUserPlaced then
      pcall(self.SetUserPlaced, self, false)
    end
    local point, _, to, x, y = self:GetPoint(1)
    if point and to and type(x) == "number" and type(y) == "number" then
      DS.db.settings[where] = { point = point, to = to, x = x, y = y }
    end
    -- 过一会儿再清掉“拖过”的标记：松开鼠标时紧接着的那次点击不算点
    if C_Timer and C_Timer.After then
      C_Timer.After(0.2, function()
        self.moved = nil
      end)
    else
      self.moved = nil
    end
  end
  frame.finishMove = FinishMove
  frame:SetScript("OnDragStart", function(self)
    if lockKey and DS.db and DS.db.settings[lockKey] then
      return
    end
    self.isMoving = true
    self.moved = true
    HideTip()
    self:StartMoving()
  end)
  frame:SetScript("OnDragStop", FinishMove)
  frame:SetScript("OnMouseUp", FinishMove)
  frame:SetScript("OnHide", FinishMove)
end

local function RestorePos(frame, where, fallbackTo, fallbackX, fallbackY)
  local saved = DS.db.settings[where]
  if type(saved) == "table" and saved.to and type(saved.x) == "number" and type(saved.y) == "number" then
    frame:SetPoint(saved.point or saved.to, UIParent, saved.to, saved.x, saved.y)
  else
    frame:SetPoint(fallbackTo, UIParent, fallbackTo, fallbackX, fallbackY)
  end
  if frame.SetUserPlaced then
    pcall(frame.SetUserPlaced, frame, false)
  end
end


-- ---------------------------------------------------------------------------
-- 常驻面板：一张小报表
-- ---------------------------------------------------------------------------

-- 常驻面板。它要小，不挡画面。是一张小报表，项目名靠左、数值靠右，样子照 KiwiFarm 的面板：
--   第 1 行（绿色）  副本统计:                  今天      右边是时段名，或者正在打的副本
--   第 2 行  用时:                         01:33:16    “本次”那一组时写“本次:”（红的）或“上次:”
--   第 3 行  首领数:                             0
--   第 4 行  金币:                        5g 95s 10c    拾到的钱
--   第 5 行  等价物:                     20g 73s 42c    拾到的东西折算的钱
--   第 6 行  高价值掉落:                 1 件 120.5金    一件估价超过 50 金的掉落；这一组里一件也没有时整行不出现
--   第 7 行  金币/小时:                  17g 16s 70c    不满一分钟先不算；太短的趟（不到 3 分钟）不折算
--   第 8 行  总金币:                     26g 68s 52c    金币 + 任务金币 + 等价物，就是预估收益
--   再往下，最近进过的副本一个一行（副本计时），右边写“说明 + 倒计时”：
--   第 9 行  厄运之槌                 00:29:48 后重置    白的：还有这么久自动重置
--   第 10 行 血色修道院                       已重置    绿的：已经重置了，可以去打了（超过 4 个时最后一行是“还有 N 个副本”）
--   进满了（爆本了）的副本是红的，写“00:10:00 后可进”
-- “任务金币”“获取物品”两行默认不显示。哪几行显示，在右键菜单“设置 → 显示信息”里选。
-- 右键菜单“统计”里能换成：本次、今天（默认）、本周、本月、这个副本、合计。面板的高度随行数变。
-- 左键点面板打开主窗口，右键点面板出菜单
local HUD_ROWS = 19 -- 行数：最多 15 行数字，加最多 4 行副本计时
local MAX_LOCK = 4 -- 面板上最多列几个在爆本计时里的副本
local HUD_FS = 13 -- 默认字号
local HUD_PAD = 4 -- 上下留白
local HUD_EDGE = 8 -- 左右留白

-- 面板的大小跟着字号变：字大一点，行就高一点，面板也宽一点
local function HudMetrics(font)
  font = tonumber(font) or HUD_FS
  return {
    font = font,
    row = font + 2,
    w = 212 + (font - HUD_FS) * 12,
    labelW = math.ceil(font * 5.6),
    titleW = math.ceil(font * 4.5) + 8,
  }
end

-- 面板用的颜色
local KC = {
  title = "|cff33ff33", -- 标题行：绿
  label = "|cffffffff", -- 项目名：白
  timer = "|cffff0000", -- 本次：红
  reset = "|cff33ff33", -- 重置：绿
  gold = "|cffffd100", -- 金
  silver = "|cffc7c7c7", -- 银
  copper = "|cffefa25a", -- 铜
  zero = "|cff9a9a9a", -- 值是 0 的时候：灰一点，让不是 0 的那几行显眼
  warn = "|cffff9900", -- 提醒：橙（只剩 1 次名额）
}

-- 报表的行，从上到下。key 用在设置里（不显示哪一行）
local HUD_LINES = {
  { "title", "标题" }, { "time", "本次用时" }, { "locks", "副本计时" }, { "bosses", "首领数" }, { "items", "获取物品" },
  { "coin", "直接金币" }, { "quest", "任务金币" }, { "vendor", "卖店/修装" }, { "real", "收入" },
  { "expense", "花费" }, { "hour", "每小时" }, { "bag", "净盈余" }, { "expected", "预计收益" }, { "totalAssets", "总资产" }, { "loot", "拾取参考" }, { "valuables", "高价值" },
}

-- 钱写成“0g 0s 0c”，字母带颜色（和参考的面板一样）；是 0 的时候整体是灰的，让不是 0 的那几行显眼。
-- 负数（花出去的比捡到的多）是红的，前面带负号
local function MoneyText(copper)
  copper = math.floor((tonumber(copper) or 0) + 0.5)
  local fn = DS.MoneyIcon or DS.Money
  if copper == 0 then
    return KC.zero .. fn(0, false, 10) .. "|r"
  end
  if copper < 0 then
    return KC.timer .. fn(copper, false, 10) .. "|r"
  end
  return KC.label .. fn(copper, false, 10) .. "|r"
end

-- 面板计时：不足 1 小时省略 00:（如 15:33），超过 1 小时显示 H:MM:SS，更清爽
local function HudClock(secs)
  secs = math.max(0, math.floor(tonumber(secs) or 0))
  local h = math.floor(secs / 3600)
  local m = math.floor(secs / 60) % 60
  local s = secs % 60
  if h > 0 then
    return string.format("%d:%02d:%02d", h, m, s)
  end
  return string.format("%02d:%02d", m, s)
end

-- 面板的三种显示方式，和它们在菜单里的叫法（最下面已经有一项“隐藏”，这里就不重名）
local HUD_NAMES = { instance = "副本内", always = "常驻", off = "不显示" }

-- 战斗中：WoW 不允许插件在这时候改界面的大小和位置。离线测试的环境里没有这个函数，那就当作不在战斗中
local function InCombat()
  local ok, locked = pcall(InCombatLockdown)
  return ok and locked == true
end

-- 按字号排一遍：面板的宽、每一行两列的位置和大小。项目名靠左，数值靠右，中间不重叠。
-- 标题行的两列和别的行不一样（见 HudMetrics）
local function LayoutHud()
  local m = HudMetrics(DS.db.settings.hudFont)
  hud.metrics = m
  hud:SetWidth(m.w)
  local font, _, flags = GameFontHighlight:GetFont()
  for i = 1, HUD_ROWS do
    local y = HUD_PAD + (i - 1) * m.row
    local label, value = hud.label[i], hud.value[i]
    local labelW = i == 1 and m.titleW or m.labelW
    local vx = HUD_EDGE + labelW
    label:ClearAllPoints()
    label:SetPoint("TOPLEFT", hud, "TOPLEFT", HUD_EDGE, -y)
    label:SetSize(labelW, m.row)
    value:ClearAllPoints()
    value:SetPoint("TOPLEFT", hud, "TOPLEFT", vx, -y)
    value:SetSize(m.w - vx - HUD_EDGE, m.row)
    label:SetFont(font, m.font, flags)
    value:SetFont(font, m.font, flags)
  end
  UI.ApplyHudScale()
end

-- 常驻面板整体缩放（0.7 ~ 1.5），不影响字号与布局计算
function UI.ApplyHudScale()
  if not hud or not DS.db then
    return
  end
  local sc = tonumber(DS.db.settings.hudScale) or 1
  sc = math.max(0.7, math.min(1.5, sc))
  if hud.SetScale then
    pcall(hud.SetScale, hud, sc)
  end
end

local function ApplyHudAlpha(hover)
  if not hud or not DS.db then
    return
  end
  local a = tonumber(DS.db.settings.hudAlpha)
  if a == nil then
    a = 0.82
  end
  if hud.SetBackdropColor and hud.hasBackdrop then
    pcall(hud.SetBackdropColor, hud, 0.06, 0.07, 0.10, a)
  elseif hud.bgTex then
    hud.bgTex:SetColorTexture(0.06, 0.07, 0.10, a)
  end
  if hud.edges then
    if a <= 0.01 and not hover then
      SetBorderColor(hud.edges, 0, 0, 0, 0) -- 0% 无底色时隐藏边框，保持纯文字透明风
    elseif hover then
      SetBorderColor(hud.edges, C.accent[1], C.accent[2], C.accent[3], 0.75) -- 悬停时鎏金微亮
    else
      SetBorderColor(hud.edges, C.border[1], C.border[2], C.border[3], math.min(0.55, a * 0.7))
    end
  end
  if hud.titleRule then
    hud.titleRule:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], a <= 0.01 and 0 or 0.35)
  end
end

-- 常驻面板悬停速览：精简呈现今日核心收支与资产构成
-- 将银行/背包/邮箱总价值前 5 的物品及所在角色分布追加到悬停提示
local function AppendTop5AssetsLines(lines, bs)
  local top5 = bs and bs.top5
  if type(top5) ~= "table" or #top5 == 0 then
    return
  end
  lines[#lines + 1] = C.header .. "当前价值前 5 物品（含角色分布）：|r"
  for i, it in ipairs(top5) do
    local ownerParts = {}
    for _, o in ipairs(it.owners or {}) do
      local locParts = {}
      if (o.bank or 0) > 0 then locParts[#locParts + 1] = "银×" .. o.bank end
      if (o.bag or 0) > 0 then locParts[#locParts + 1] = "包×" .. o.bag end
      if (o.mail or 0) > 0 then locParts[#locParts + 1] = "邮×" .. o.mail end
      local locStr = table.concat(locParts, " ")
      ownerParts[#ownerParts + 1] = string.format("%s(%s)", o.char or "?", locStr)
    end
    local ownerText = #ownerParts > 0 and ("  " .. C.dim .. table.concat(ownerParts, " · ") .. "|r") or ""
    lines[#lines + 1] = string.format("  %d. %s ×%d  %s%s|r%s",
      i, DS.ItemName(it.id), it.count or 0, C.gold, DS.Money(it.totalPrice or 0), ownerText)
  end
end

local function HudHoverLines()
  local now = time()
  local bag = DS.BagLedger("today", now)
  local realNet = bag.net or ((bag.income or 0) - (bag.expense or 0))
  local expUnsold, unsoldItems = DS.UnsoldLootDetails("today", now)
  local expTotal = realNet + (expUnsold or 0)
  local lines = {
    C.gold .. "今日速览|r",
    string.format("收入 %s%s|r  ·  花费 %s-%s|r  ·  净余 %s",
      C.green, DS.Money(bag.income or 0, true), C.red, DS.Money(bag.expense or 0), CoinText(realNet)),
  }
  if (expUnsold or 0) >= 50 then
    lines[#lines + 1] = string.format("预计收益 %s %s(含未售 %s)|r", CoinText(expTotal), C.dim, DS.Money(expUnsold))
  end
  if DS.BankSummary then
    local bs = DS.BankSummary(false)
    lines[#lines + 1] = string.format("角色资产 %s %s(现 %s · 银 %s · 包/邮 %s)|r",
      CoinText(bs.totalAssetsValue or 0), C.dim, DS.Gold(bs.cashGold or 0), DS.Gold(bs.bankAllTotal or 0),
      DS.Gold((bs.bagAllTotal or 0) + (bs.mailAllTotal or 0)))
    AppendTop5AssetsLines(lines, bs)
  end
  if unsoldItems and #unsoldItems > 0 then
    AppendUnsoldLines(lines, unsoldItems, 5)
  end
  local ah = DS.AuctionDataStatus and DS.AuctionDataStatus(now)
  if ah and ah.stale then
    lines[#lines + 1] = string.format("|cffffaa33AH 物价 %d 天未更新，建议前往扫描|r", ah.days or 3)
  end
  lines[#lines + 1] = C.dim .. "左键主窗口  ·  右键菜单" .. (DS.db.settings.hudLocked and " (已锁定)" or "  ·  可拖动") .. "|r"
  return lines
end

local function EnsureHud()
  if hud or not DS.db then
    return
  end
  -- 不用 Panel()：它会画一圈边框，这块面板只要一层半透明的深色底
  local ok, created = pcall(CreateFrame, "Frame", "CHGoldStatsHUD", UIParent, "BackdropTemplate")
  hud = ok and created or CreateFrame("Frame", "CHGoldStatsHUD", UIParent)
  hud:SetFrameStrata("DIALOG")
  hud:SetClampedToScreen(true)
  local backdrop = false
  if hud.SetBackdrop then
    backdrop = pcall(hud.SetBackdrop, hud, { bgFile = "Interface\\Buttons\\WHITE8x8", tile = false })
    if backdrop then
      hud.hasBackdrop = true
    end
  end
  if not backdrop then
    local bg = hud:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(hud)
    hud.bgTex = bg
  end
  hud.edges = ThinBorder(hud, C.border[1], C.border[2], C.border[3], 0.5)
  hud.titleRule = hud:CreateTexture(nil, "BORDER")
  hud.titleRule:SetHeight(1)
  hud.titleRule:Hide()
  ApplyHudAlpha()
  hud.label, hud.value = {}, {}
  for i = 1, HUD_ROWS do
    hud.label[i] = Text(hud, HUD_FS)
    hud.label[i]:SetJustifyH("LEFT") -- 显式左对齐，避免客户端默认居中
    hud.value[i] = Text(hud, HUD_FS, "RIGHT")
  end
  -- 先按最大的高度建出来，刷新的时候再按实际的行数收
  hud:SetHeight(HUD_ROWS * (HUD_FS + 2) + 2 * HUD_PAD)
  RestorePos(hud, "hudPos", "BOTTOM", 0, 250)
  LayoutHud()
  MakeDraggable(hud, "hudPos", "hudLocked")
  -- 左键点一下：打开主窗口。右键：菜单；悬停显示今日收支速览并点亮微边框
  hud:SetScript("OnMouseUp", DS.Try("小面板", function(self, button)
    if self.finishMove then
      self:finishMove()
    end
    if button == "RightButton" then
      UI.ShowHudMenu()
    elseif button == "LeftButton" and not self.moved then
      UI.Toggle()
    end
  end))
  hud:SetScript("OnEnter", DS.Try("小面板提示", function(self)
    ApplyHudAlpha(true)
    self.tip = HudHoverLines()
    ShowTip(self)
  end))
  hud:SetScript("OnLeave", DS.Try("小面板提示", function()
    ApplyHudAlpha(false)
    HideTip()
  end))
  hud:Hide()
end

-- 小地图快捷按钮（带原生圆形金边与高光，无 Minimap 的离线环境自动跳过）
local function PlaceMinimapBtn()
  if not minimapBtn or not Minimap then
    return
  end
  local angle = math.rad(tonumber(DS.db and DS.db.settings.minimapAngle) or 220)
  local r = (Minimap:GetWidth() or 140) / 2 + 8
  minimapBtn:ClearAllPoints()
  minimapBtn:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * r, math.sin(angle) * r)
end

local function EnsureMinimapBtn()
  if minimapBtn or not Minimap or not DS.db then
    return
  end
  local b = CreateFrame("Button", "CHGoldStatsMinimapButton", Minimap)
  b:SetSize(31, 31)
  b:SetFrameStrata("MEDIUM")
  b:SetFrameLevel(8)
  b:EnableMouse(true)
  if b.RegisterForClicks then
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  end
  b:RegisterForDrag("LeftButton")
  if b.SetHighlightTexture then
    pcall(b.SetHighlightTexture, b, "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  end
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetSize(20, 20)
  bg:SetPoint("CENTER", 0, 0)
  if bg.SetTexture then
    pcall(bg.SetTexture, bg, "Interface\\AddOns\\CHGoldStats\\icon")
    if bg.SetTexCoord then
      pcall(bg.SetTexCoord, bg, 0.08, 0.92, 0.08, 0.92)
    end
  else
    bg:SetColorTexture(0.08, 0.09, 0.14, 0.92)
  end
  local ring = b:CreateTexture(nil, "OVERLAY")
  ring:SetSize(53, 53)
  ring:SetPoint("TOPLEFT", 0, 0)
  if ring.SetTexture then
    pcall(ring.SetTexture, ring, "Interface\\Minimap\\MiniMap-TrackingBorder")
  end
  b:SetScript("OnDragStart", function(self)
    self.dragging = true
    self:SetScript("OnUpdate", function()
      if not GetCursorPosition or not Minimap.GetCenter then
        return
      end
      local cx, cy = Minimap:GetCenter()
      local scale = Minimap:GetEffectiveScale() or 1
      local mx, my = GetCursorPosition()
      local deg = math.deg(math.atan2(my / scale - cy, mx / scale - cx))
      DS.db.settings.minimapAngle = deg
      PlaceMinimapBtn()
    end)
  end)
  local function StopMinimapDrag(self)
    self:SetScript("OnUpdate", nil)
    if C_Timer and C_Timer.After then
      C_Timer.After(0.15, function()
        self.dragging = nil
      end)
    else
      self.dragging = nil
    end
  end
  b:SetScript("OnDragStop", StopMinimapDrag)
  b:SetScript("OnMouseUp", StopMinimapDrag)
  b:SetScript("OnHide", StopMinimapDrag)
  b:SetScript("OnClick", DS.Try("小地图按钮", function(self, button)
    if self.dragging then
      return
    end
    if button == "RightButton" then
      DS.db.settings.hud = DS.db.settings.hud == "off" and "always" or "off"
      DS.db.settings.hudSet = true
      DS.Refresh()
    else
      UI.Toggle()
    end
  end))
  b:SetScript("OnEnter", DS.Try("小地图提示", function(self)
    local bag = DS.BagLedger("today")
    self.tip = {
      C.gold .. "CH 收支账本 [/chgs]|r",
      string.format("今日收入 %s%s|r  ·  今日花费 %s%s|r", C.green, DS.Money(bag.income or 0, true), C.red, DS.Money(bag.expense or 0)),
      C.dim .. "左键开关主窗口  ·  右键显示/隐藏面板  ·  拖动改位置|r",
    }
    ShowTip(self)
  end))
  b:SetScript("OnLeave", DS.Try("小地图提示", HideTip))
  minimapBtn = b
  PlaceMinimapBtn()
end

local function UpdateMinimapBtn()
  EnsureMinimapBtn()
  if not minimapBtn or not DS.db then
    return
  end
  if DS.db.settings.minimapBtn == false then
    minimapBtn:Hide()
  else
    minimapBtn:Show()
  end
end


-- 面板的高度会随行数变。面板默认锚在屏幕底边，所以长高、变矮时都是上边在动，下边留在原地。
-- 玩家把它拖到了靠上或者居中的位置时就不一样了：那时候锚点是从上边算的，长高会把下边往下推。
-- 所以改成锚到下边：先把现在的左边缘和下边缘量出来，再换锚点、改高度，最后按量出来的数放回去。
-- 战斗中不改（游戏的限制）；脱战的时候会补上
local function ResizeHud(height)
  if hud.isMoving then
    return
  end
  if hud:GetHeight() == height then
    return
  end
  if InCombat() then
    return
  end
  local point = hud:GetPoint(1)
  if point == "BOTTOM" or point == "BOTTOMLEFT" or point == "BOTTOMRIGHT" then
    hud:SetHeight(height)
    return
  end
  local left, bottom, width = hud:GetLeft(), hud:GetBottom(), hud:GetWidth()
  if not left or not bottom then
    hud:SetHeight(height)
    return
  end
  local sc = (hud.GetScale and hud:GetScale()) or 1
  if sc <= 0 then sc = 1 end
  hud:ClearAllPoints()
  local centerX = (left + width / 2) - (UIParent:GetWidth() / 2) / sc
  hud:SetPoint("BOTTOM", UIParent, "BOTTOM", centerX, bottom)
  hud:SetHeight(height)
  DS.db.settings.hudPos = { point = "BOTTOM", to = "BOTTOM", x = centerX, y = bottom }
end

-- 面板显示的是哪一组数字：本次、今天、这个副本、合计
function UI.HudScope()
  local key = DS.db.settings.hudScope
  for _, k in ipairs(DS.SCOPE_ORDER) do
    if k == key then
      return k
    end
  end
  return "run"
end

-- 这一行显示不显示（设置里可以关掉某几行；标题行总是显示）
local function LineShown(key)
  if key == "title" then
    return true
  end
  local hidden = DS.db.settings.hudHidden
  if not hidden then
    return true
  end
  if key == "real" and hidden.total then
    return false
  end
  return not hidden[key]
end

-- 参考价用淡灰色显示，避免和真实金币混淆
local function RefMoneyText(copper)
  copper = math.floor((tonumber(copper) or 0) + 0.5)
  local fn = DS.MoneyIcon or DS.Money
  return KC.zero .. fn(copper, false, 10) .. "|r"
end

-- 报表每一行的内容：项目名（带颜色）、值（带颜色）。没有内容的行是 nil
local function HudCells(scope, run, now)
  local t = DS.Totals(scope, now)
  local runs = DS.data.runs or {}
  local last = runs[#runs]
  local farm = DS.data.farm
  local lastFarm = DS.lastFarm or ((DS.data.farms or {})[#(DS.data.farms or {})])
  -- 标题右边写哪个副本（若正在野外 Farm 或最近一次为野外 Farm，则写野外区域名）
  local dungeon = run and DS.RunTitle(run)
    or (farm and ("野外·" .. (farm.name or "野外区域")))
    or (t.isFarm and lastFarm and ("野外·" .. (lastFarm.name or "野外区域")))
    or (last and DS.RunTitle(last))
    or nil
  local titleRight = dungeon or "还没打过副本"
  -- 今天、本周、本月、合计说的不是一个副本：标题右边写时段（每个副本一行的“副本计时”照样有，它说的是最近进过的副本）
  local periodName = DS.SCOPE_LABEL[scope]
  if scope ~= "run" and scope ~= "dungeon" and periodName then
    titleRight = periodName
  end
  local function label(text)
    return KC.label .. L(text) .. ":|r"
  end
  local function refLabel(text)
    return KC.zero .. L(text) .. ":|r"
  end
  local function plain(n)
    return (n > 0 and KC.label or KC.zero) .. tostring(n) .. "|r"
  end
  -- “本次”那一行：正在计时的时候是红的；没在计时的时候说的是上一次打完的那一趟，写“上次”
  local activeTimer = (run ~= nil) or (farm ~= nil)
  local timeName = "用时"
  if scope == "run" then
    timeName = activeTimer and "本次" or "上次"
  end
  -- 收支统计随右键菜单“统计”时段联动：run 看本次/上次，dungeon 看当前副本，today/week/month/all 看对应台账周期
  local isLedgerScope = (scope == "today" or scope == "week" or scope == "month" or scope == "all")
  local bagScope = isLedgerScope and scope or "today"
  local scopePrefix
  if scope == "run" then
    scopePrefix = activeTimer and "本次" or "上次"
  elseif scope == "dungeon" then
    scopePrefix = "副本"
  elseif scope == "week" then
    scopePrefix = "本周"
  elseif scope == "month" then
    scopePrefix = "本月"
  elseif scope == "all" then
    scopePrefix = "累计"
  else
    scopePrefix = "今日"
  end
  local bag = DS.BagLedger(bagScope, now)
  local scopeIncome, scopeExpense, bagNet, expTotal, vendorNet
  if isLedgerScope then
    scopeIncome = bag.hasData and (bag.income or 0) or math.max(0, t.real)
    scopeExpense = bag.hasData and (bag.expense or 0) or 0
    bagNet = bag.hasData and bag.net or 0
    expTotal = DS.ExpectedIncome(bagScope, now)
    vendorNet = (bag.vendor or 0) + (bag.repair or 0)
  else
    scopeIncome = math.max(0, (t.coin or 0) + (t.quest or 0) + math.max(0, t.vendor or 0))
    scopeExpense = math.abs(math.min(0, t.repair or 0))
    bagNet = scopeIncome - scopeExpense
    expTotal = bagNet + (t.loot or 0)
    vendorNet = (t.vendor or 0) + (t.repair or 0)
  end
  local bagCell = { label("净盈余"), MoneyText(bagNet) }
  local expectedCell = { label("预计收益"), MoneyText(expTotal) }
  local valuableN, valuableTotal = DS.ValuableTotal(scope, now)
  local function hasSilver(v) return math.abs(tonumber(v) or 0) >= 50 end
  local sameCoin = math.floor((math.abs(t.coin or 0) + 50) / 100) == math.floor((math.abs(scopeIncome or 0) + 50) / 100)
  local sameBag = math.floor(((bagNet or 0) + 50) / 100) == math.floor(((scopeIncome or 0) + 50) / 100)
  local sameExp = math.floor(((expTotal or 0) + 50) / 100) == math.floor(((bagNet or 0) + 50) / 100)
  local cells = {
    title = { UI.IconTag("Interface\\AddOns\\CHGoldStats\\icon", 13) .. KC.title .. "CH账本|r", KC.title .. titleRight .. "|r" },
    time = (activeTimer or (t.secs or 0) > 0) and { label(timeName), (activeTimer and scope == "run") and (KC.timer .. HudClock(t.secs) .. "|r") or (KC.label .. HudClock(t.secs) .. "|r") } or nil,
    bosses = (t.bosses or 0) > 0 and { label("首领数"), plain(t.bosses) } or nil,
    items = (t.items or 0) > 0 and { label("物品数"), plain(t.items) } or nil,
    coin = (hasSilver(t.coin) and not sameCoin) and { label("直接金币"), MoneyText(t.coin) } or nil,
    quest = hasSilver(t.quest) and { label("任务金币"), MoneyText(t.quest) } or nil,
    vendor = hasSilver(vendorNet) and { label("卖店/修装"), MoneyText(vendorNet) } or nil,
    real = { label(scopePrefix .. "收入"), MoneyText(scopeIncome) },
    expense = hasSilver(scopeExpense) and { label(scopePrefix .. "花费"), MoneyText(-scopeExpense) } or nil,
    hour = (t.secs >= 60 and hasSilver(DS.DisplayPerHour and DS.DisplayPerHour(t) or t.perHour)) and { label("每小时"), MoneyText(DS.DisplayPerHour and DS.DisplayPerHour(t) or t.perHour) } or nil,
    bag = (not sameBag) and bagCell or nil,
    expected = (not sameExp) and expectedCell or nil,
    totalAssets = { label("总资产"), MoneyText(DS.TotalAssetsValue and DS.TotalAssetsValue(false) or 0) },
    loot = hasSilver(t.loot) and { refLabel("拾取参考"), RefMoneyText(t.loot) } or nil,
    valuables = valuableN > 0 and { refLabel("高价值"), KC.gold .. string.format("%d件 %s", valuableN, DS.Gold(valuableTotal)) .. "|r" } or nil,
  }
  -- 还什么都没有（没在打、一条记录也没有）：除标题外都先不显示，面板只留一行
  if not run and not last and not farm and not lastFarm then
    for key in pairs(cells) do
      if key ~= "title" then
        cells[key] = nil
      end
    end
  end
  return cells
end

-- 最近这段时间进过的副本，每个一行：名字 | 这个副本现在怎么样。最快能再进的排前面。
--   红的   “00:10:00 后可进”   进满了（爆本了），还要等多久才能再进
--   白的   “00:29:48 后重置”   还有多久自动重置（从这一轮的第一次进本算起，默认 30 分钟）
--   绿的“已重置” 副本已经重置了，可以去打了（服务器说过“已重置”，或者时间早过了）
-- 最多列 MAX_LOCK 个，多出来的并在最后一行
local function LockRows(now)
  local rows = {}
  local list = DS.LockList(true) or {} -- 这个窗口里进过的副本
  local m = hud and hud.metrics or HudMetrics(HUD_FS)
  for i, st in ipairs(list) do
    if i == MAX_LOCK and #list > MAX_LOCK then
      rows[#rows + 1] = { KC.label .. "还有|r", KC.label .. string.format("%d 个副本|r", #list - MAX_LOCK + 1) }
      break
    end
    -- 右边写“说明 + 倒计时”：不用记颜色是什么意思
    local value
    if st.globalMode then
      if st.blocked and st.nextAt then
        value = KC.timer .. HudClock(st.nextAt - now) .. " 后可进|r"
      elseif st.nextAt then
        local remain = math.max(0, (st.limit or 0) - (st.used or 0))
        value = (remain <= 1 and KC.warn or KC.reset) .. string.format("剩%d次 %s释", remain, DS.Clock(math.max(0, st.nextAt - now))) .. "|r"
      elseif (st.used or 0) > 0 then
        local remain = math.max(0, (st.limit or 0) - (st.used or 0))
        value = (remain <= 1 and KC.warn or KC.reset) .. string.format("剩%d/%d名额", remain, st.limit or 0) .. "|r"
      else
        value = KC.reset .. "可进|r"
      end
    elseif st.blocked and st.nextAt then
      value = KC.timer .. HudClock(st.nextAt - now) .. " 后可进|r" -- 红的：进满了，还要等多久才能再进
    elseif st.resetLeft and st.resetLeft > 0 then
      value = KC.label .. HudClock(st.resetLeft) .. " 后重置|r" -- 白的：还有多久自动重置
    else
      value = KC.reset .. "已重置|r"
    end
    -- 名字不带冒号（6 个字的名字带冒号就放不进项目名那一列了），按那一列的宽度截断，免得压到右边的时间上
    rows[#rows + 1] = { KC.label .. DS.Cut(st.group, m.labelW / m.font) .. "|r", value }
  end
  return rows
end

-- ---------------------------------------------------------------------------
-- 面板的右键菜单
-- ---------------------------------------------------------------------------

-- 点了以后菜单怎么收：Refresh = 刷新菜单但不关（勾选项、单选项用），CloseAll = 关掉
local function KeepOpen()
  return MenuResponse.Refresh
end

-- 菜单项点了以后要“干活”的（开始、结束、打开窗口、重置、隐藏……）：不在点击函数里直接做，
-- 挪到下一帧再做。点菜单项时，插件的代码是在暴雪菜单的点击过程里被执行的，在这种环境里做的事
-- 游戏有时会判违规（“已被禁用”那个弹窗，v0.5 点“开始”“结束”时就弹过）。挪到计时器里做，
-- 就和每秒刷新、事件处理是同一种环境，那边从来没弹过。
-- 勾选项、单选项不挪：它们只是改个设置，而且菜单要马上按新设置重画
local function Later(fn)
  C_Timer.After(0, DS.Try("菜单", fn))
end

-- 设置 → 显示信息：报表的每一行一个开关（标题行总是显示）
local function FillShowLines(menu)
  for i = 2, #HUD_LINES do
    local key, name = HUD_LINES[i][1], HUD_LINES[i][2]
    menu:CreateCheckbox(name, function()
      return LineShown(key)
    end, function()
      local hidden = DS.db.settings.hudHidden
      if key == "real" then
        hidden.total = nil
      end
      hidden[key] = not hidden[key] or nil
      DS.db.settings.hudHiddenSet = true -- 记住玩家自己的显示选择，重载和升级都不再覆盖
      DS.Refresh()
      return KeepOpen()
    end)
  end
end

-- 设置 → 通知
local function FillNotice(menu)
  menu:CreateCheckbox("打完后在聊天栏报结果", function()
    return DS.db.settings.announce == true
  end, function()
    DS.db.settings.announce = not DS.db.settings.announce
    return KeepOpen()
  end)
  menu:CreateCheckbox("爆本解除时播放提示音", function()
    return DS.db.settings.soundAlert ~= false
  end, function()
    DS.db.settings.soundAlert = DS.db.settings.soundAlert == false and true or false
    return KeepOpen()
  end)
  menu:CreateCheckbox("名额用尽/释放时屏幕中央提醒", function()
    return DS.db.settings.lockWarn ~= false
  end, function()
    DS.db.settings.lockWarn = DS.db.settings.lockWarn == false and true or false
    return KeepOpen()
  end)
  menu:CreateDivider()
  for _, m in ipairs({ 0, 1, 3, 5 }) do
    menu:CreateRadio(m == 0 and "释放前不提前提醒" or string.format("释放前 %d 分钟提醒", m), function()
      return (tonumber(DS.db.settings.releaseLead) or 1) == m
    end, function()
      DS.db.settings.releaseLead = m
      return KeepOpen()
    end)
  end
end

-- 设置 → 外观：面板什么时候显示、锁定、透明度、小地图按钮、字的大小
local ALPHA_CHOICES = {
  { 0, "背景无底色 (0%)" },
  { 0.5, "背景半透明 (50%)" },
  { 0.82, "背景深色 (82%)" },
  { 0.95, "背景不透明 (95%)" },
}

local function FillLook(menu)
  for _, mode in ipairs({ "always", "instance", "off" }) do
    menu:CreateRadio(HUD_NAMES[mode], function()
      return DS.db.settings.hud == mode
    end, function()
      DS.db.settings.hud, DS.db.settings.hudSet = mode, true
      DS.Refresh()
      return KeepOpen()
    end)
  end
  menu:CreateDivider()
  menu:CreateCheckbox("锁定面板位置", function()
    return DS.db.settings.hudLocked == true
  end, function()
    DS.db.settings.hudLocked = not DS.db.settings.hudLocked
    return KeepOpen()
  end)
  menu:CreateCheckbox("显示小地图按钮", function()
    return DS.db.settings.minimapBtn ~= false
  end, function()
    DS.db.settings.minimapBtn = DS.db.settings.minimapBtn == false and true or false
    UpdateMinimapBtn()
    return KeepOpen()
  end)
  menu:CreateDivider()
  for _, pair in ipairs(ALPHA_CHOICES) do
    local val, label = pair[1], pair[2]
    menu:CreateRadio(label, function()
      local cur = tonumber(DS.db.settings.hudAlpha)
      if cur == nil then cur = 0.82 end
      return math.abs(cur - val) < 0.02
    end, function()
      DS.db.settings.hudAlpha = val
      ApplyHudAlpha()
      return KeepOpen()
    end)
  end
  menu:CreateDivider()
  for _, size in ipairs({ 12, 13, 14, 15, 16 }) do
    menu:CreateRadio(size .. " 号字", function()
      return (DS.db.settings.hudFont or HUD_FS) == size
    end, function()
      -- 设置马上改（菜单按它重画，新字号那项变成选中）；面板重排挪到下一帧
      DS.db.settings.hudFont = size
      Later(UI.RebuildHud)
      return KeepOpen()
    end)
  end
  menu:CreateDivider()
  for _, sc in ipairs({ 0.8, 0.9, 1, 1.1, 1.25 }) do
    menu:CreateRadio(string.format("面板缩放 %d%%", math.floor(sc * 100 + 0.5)), function()
      return math.abs((tonumber(DS.db.settings.hudScale) or 1) - sc) < 0.01
    end, function()
      DS.db.settings.hudScale = sc
      UI.ApplyHudScale()
      return KeepOpen()
    end)
  end
end

-- 设置 → 物品价格：“拾取参考”按什么价折算 + 高价值紫装开关
local function FillPrices(menu)
  menu:CreateCheckbox("拾到的东西按拍卖行价折算", function()
    return DS.db.settings.lootByAuction ~= false
  end, function()
    DS.db.settings.lootByAuction = DS.db.settings.lootByAuction == false and true or false
    DS.priceCache, DS.priceSource, DS.marketCache, DS.marketFrom = {}, {}, {}, {}
    DS.Refresh()
    return KeepOpen()
  end)
  menu:CreateCheckbox("紫色品质默认记入高价值掉落", function()
    return DS.db.settings.epicValuable ~= false
  end, function()
    DS.db.settings.epicValuable = DS.db.settings.epicValuable == false and true or false
    DS.Refresh()
    return KeepOpen()
  end)
end

-- 设置 → 其他
local function FillOther(menu)
  menu:CreateCheckbox("自动切换周期（进本本次/出本今日）", function()
    return DS.db.settings.autoSwitchScope == true
  end, function()
    local nextVal = not DS.db.settings.autoSwitchScope
    DS.db.settings.autoSwitchScope = nextVal
    if nextVal then
      local run = DS.data and DS.data.current
      DS.ApplyAutoSwitchScope(run and run.inside == true)
    end
    DS.Refresh()
    return KeepOpen()
  end)
  menu:CreateCheckbox("野外Farm自动统计（非副本拾取触发）", function()
    return DS.db.settings.farmEnabled ~= false
  end, function()
    DS.db.settings.farmEnabled = DS.db.settings.farmEnabled == false and true or false
    return KeepOpen()
  end)
  for _, sec in ipairs({ 180, 300, 600 }) do
    menu:CreateRadio(string.format("野外超时停止：%d 分钟", sec / 60), function()
      return (tonumber(DS.db.settings.farmIdle) or 300) == sec
    end, function()
      DS.db.settings.farmIdle = sec
      return KeepOpen()
    end)
  end
  menu:CreateButton("可视化设置…", function()
    Later(UI.ShowSettings)
    return MenuResponse.CloseAll
  end)
  menu:CreateButton("爆本规则…", function()
    Later(function()
      DS.Print(string.format("现在的规则：%d 分钟内最多进 %d 次。改：/chgs rule 次数 分钟，例如 /chgs rule 5 60", DS.db.settings.window, DS.db.settings.limit))
    end)
    return MenuResponse.CloseAll
  end)
  menu:CreateButton("诊断信息（/chgs diag）", function()
    Later(function()
      DS.Slash("diag")
    end)
    return MenuResponse.CloseAll
  end)
end

-- 设置：五个子菜单
local function FillRules(menu)
  for _, p in ipairs(UI.RULE_CHOICES) do
    menu:CreateRadio(p.label, function()
      return UI.RuleIs(p)
    end, function()
      UI.ApplyRule(p)
      return KeepOpen()
    end)
  end
end

local function FillSettings(menu)
  FillShowLines(menu:CreateButton("显示信息"))
  FillRules(menu:CreateButton("爆本规则"))
  FillPrices(menu:CreateButton("物品价格"))
  FillNotice(menu:CreateButton("通知"))
  FillLook(menu:CreateButton("外观"))
  FillOther(menu:CreateButton("其他"))
end

-- 右键菜单：精简清晰，去掉无用的开始/结束和意义不明的重置
local function MenuReady()
  return type(MenuUtil) == "table" and type(MenuUtil.CreateContextMenu) == "function"
end

function UI.ShowHudMenu()
  if not DS.db or not hud then
    return
  end
  if not MenuReady() and LoadAddOn then
    pcall(LoadAddOn, "Blizzard_Menu")
  end
  if not MenuReady() then
    UI.ShowSettings()
    return
  end
  MenuUtil.CreateContextMenu(hud, function(_, root)
    root:CreateTitle("CH 收支账本")
    local st = DS.db.settings
    if st.lockGlobal and DS.GlobalLockStatus then
      local g = DS.GlobalLockStatus(time())
      if g then
        local remain = math.max(0, (g.limit or 2) - (g.used or 0))
        if g.blocked and g.nextAt then
          root:CreateTitle(string.format("已爆本 · %s 可进", date("%H:%M", g.nextAt)))
        elseif g.blocked then
          root:CreateTitle("名额已满 · 出本后冷却")
        else
          root:CreateTitle(string.format("共享名额 %d/%d · 剩 %d 次", g.used or 0, g.limit or 2, remain))
        end
      end
    end
    root:CreateButton("打开主账本", function()
      Later(UI.Show)
      return MenuResponse.CloseAll
    end)
    root:CreateButton("资产监控", function()
      Later(UI.ShowBank)
      return MenuResponse.CloseAll
    end)
    root:CreateButton("团本 CD", function()
      Later(UI.ShowRaidCDs)
      return MenuResponse.CloseAll
    end)
    root:CreateDivider()
    -- 扁平二级菜单：统计周期、显示项目、爆本规则直接提至一级，消除三四层嵌套
    local stat = root:CreateButton("统计周期")
    for _, key in ipairs(DS.SCOPE_ORDER) do
      stat:CreateRadio(DS.SCOPE_LABEL[key], function()
        return UI.HudScope() == key
      end, function()
        DS.db.settings.hudScope, DS.db.settings.hudScopeSet = key, true
        DS.Refresh()
        return KeepOpen()
      end)
    end
    stat:CreateDivider()
    stat:CreateCheckbox("进出本自动切换周期", function()
      return DS.db.settings.autoSwitchScope == true
    end, function()
      local nextVal = not DS.db.settings.autoSwitchScope
      DS.db.settings.autoSwitchScope = nextVal
      if nextVal then
        local run = DS.data and DS.data.current
        DS.ApplyAutoSwitchScope(run and run.inside == true)
      end
      DS.Refresh()
      return KeepOpen()
    end)
    FillShowLines(root:CreateButton("显示项目"))
    FillRules(root:CreateButton("爆本规则"))
    if DS.data and DS.data.current and DS.IsInstanceType(DS.data.current.type) then
      local fix = root:CreateButton("进度纠偏")
      fix:CreateButton("记为新进度 (+1次)", function()
        Later(DS.MarkCurrentAsNewEntry)
        return MenuResponse.CloseAll
      end)
      fix:CreateButton("合并至旧进度 (-1次)", function()
        Later(DS.MergeCurrentToPrevEntry)
        return MenuResponse.CloseAll
      end)
    end
    root:CreateDivider()
    root:CreateCheckbox("锁定面板位置", function()
      return DS.db.settings.hudLocked == true
    end, function()
      DS.db.settings.hudLocked = not DS.db.settings.hudLocked
      return KeepOpen()
    end)
    root:CreateButton("插件设置…", function()
      Later(UI.ShowSettings)
      return MenuResponse.CloseAll
    end)
    root:CreateButton("隐藏面板", function()
      Later(function()
        DS.db.settings.hud, DS.db.settings.hudSet = "off", true
        DS.Refresh()
        DS.Print("面板已隐藏，可点击小地图图标或输入 /chgs hud 重新开启。")
      end)
      return MenuResponse.CloseAll
    end)
  end)
end

-- 字号改了：面板要在下一次刷新时按新字号重排。战斗中游戏不让改大小和位置，那就等脱战
local hudDirty = false

function UI.RebuildHud()
  hudDirty = true
  DS.Refresh()
end

local function HasDynamicTimerActive(now)
  local data = DS.data
  if not data then return false end
  if data.current or data.farm then return true end
  local s = DS.db and DS.db.settings
  if s and s.lockGlobal and DS.GlobalLockStatus then
    local g = DS.GlobalLockStatus(now)
    if g and (g.used or 0) > 0 then return true end
  end
  if type(data.activeCD) == "table" and next(data.activeCD) ~= nil then
    return true
  end
  return false
end

function UI.UpdateHud(isTick)
  if not hud then
    return
  end
  if hudDirty and not InCombat() then
    LayoutHud()
    hudDirty = false
    UI._lastHudRev = nil
  end
  local s = DS.db.settings
  local run = DS.data and DS.data.current
  if not (s.hud == "always" or (s.hud == "instance" and run)) then
    hud:Hide()
    return
  end
  local now = time()
  local curRev = DS._dataRev or 0
  if isTick and hud:IsShown() and UI._lastHudRev == curRev and not HasDynamicTimerActive(now) then
    return
  end
  UI._lastHudRev = curRev
  hud:Show()
  local m = hud.metrics
  local cells = HudCells(UI.HudScope(), run, now)
  -- 把要显示的行从上往下排；用不到的行藏起来
  local n = 0
  for i = 1, #HUD_LINES do
    local key = HUD_LINES[i][1]
    local cell = cells[key]
    if cell and LineShown(key) then
      n = n + 1
      local lblTxt = cell[1]
      local valTxt = DS.Cut(cell[2], FitChars(hud.value[n]:GetWidth(), m.font))
      if hud.label[n]._lastTxt ~= lblTxt then
        hud.label[n]._lastTxt = lblTxt
        hud.label[n]:SetText(lblTxt)
      end
      if hud.value[n]._lastTxt ~= valTxt then
        hud.value[n]._lastTxt = valTxt
        hud.value[n]:SetText(valTxt)
      end
      hud.label[n]:Show()
      hud.value[n]:Show()
    end
  end
  -- 副本计时：每个在爆本计时里的副本一行，排在数字的下面
  if LineShown("locks") then
    for _, row in ipairs(LockRows(now)) do
      if n < HUD_ROWS then
        n = n + 1
        if hud.label[n]._lastTxt ~= row[1] then
          hud.label[n]._lastTxt = row[1]
          hud.label[n]:SetText(row[1])
        end
        if hud.value[n]._lastTxt ~= row[2] then
          hud.value[n]._lastTxt = row[2]
          hud.value[n]:SetText(row[2])
        end
        hud.label[n]:Show()
        hud.value[n]:Show()
      end
    end
  end
  for i = n + 1, HUD_ROWS do
    hud.label[i]:Hide()
    hud.value[i]:Hide()
  end
  if hud.titleRule then
    local ruleSig = (n >= 2) and (tostring(m.w) .. ":" .. tostring(m.row)) or "hide"
    if hud.titleRule._sig ~= ruleSig then
      hud.titleRule._sig = ruleSig
      if n >= 2 then
        hud.titleRule:ClearAllPoints()
        hud.titleRule:SetPoint("TOPLEFT", hud, "TOPLEFT", HUD_EDGE, -(HUD_PAD + m.row))
        hud.titleRule:SetSize(m.w - 2 * HUD_EDGE, 1)
        hud.titleRule:Show()
      else
        hud.titleRule:Hide()
      end
    end
  end
  ResizeHud(n * m.row + 2 * HUD_PAD)
end
-- ---------------------------------------------------------------------------
-- 主窗口：列表
-- ---------------------------------------------------------------------------

-- 第 index 条记录，新的排前面
local function RunAt(index)
  local runs = DS.data.runs
  return runs[#runs - index + 1]
end

-- 真实收入怎么来的，写成一句：“拾取 a，任务 b，卖店 c，修理 d”
local function RealPartsLine(coin, quest, vendor, repair)
  local parts = { string.format("拾取 %s", DS.Money(coin or 0, true)) }
  if (quest or 0) ~= 0 then
    parts[#parts + 1] = string.format("任务 %s", DS.Money(quest, true))
  end
  if (vendor or 0) ~= 0 then
    parts[#parts + 1] = string.format("卖店 %s", DS.Money(vendor, true))
  end
  if (repair or 0) ~= 0 then
    parts[#parts + 1] = string.format("修理 %s", DS.Money(repair, true))
  end
  return table.concat(parts, "，")
end

-- 参考价（灰字，不与真实金币混淆）
local function RefCoinText(copper)
  copper = tonumber(copper) or 0
  if copper == 0 then
    return C.dim .. "—|r"
  end
  local fn = DS.MoneyIcon or DS.Money
  return C.grey .. fn(copper, true, 10) .. "|r"
end

local function PriceBadgeTag()
  local b = DS.PriceSourceBadge and DS.PriceSourceBadge() or "估价"
  return C.dim .. "[" .. L(b) .. "]|r"
end

local function HistoryTip(rec)
  local f = DS.Figures(rec)
  local who = rec.char and (" · " .. C.blue .. rec.char .. "|r") or ""
  local lines = { C.gold .. DS.RunTitle(rec) .. "|r  " .. C.dim .. date("%Y-%m-%d %H:%M", rec.at) .. "|r" .. who }
  local entTag = (rec.entries or 1) > 1 and string.format(" · 进本 %d 次", rec.entries) or ""
  if f.short then
    lines[#lines + 1] = string.format("用时 %s%s  ·  收入 %s%s|r %s(短趟不计均速)|r",
      DS.Clock(rec.secs), entTag, C.green, DS.Money(f.real, true), C.dim)
  else
    local dispPh = DS.DisplayPerHour and DS.DisplayPerHour(f) or (f.perHour or 0)
    local basePh = f.perHour or 0
    local phTxt = rec.secs > 0 and DS.Gold(dispPh) or "-"
    if rec.secs > 0 and (f.estPerHour or 0) > basePh + 100 and (DS.DisplayPerHour and dispPh == f.estPerHour) then
      lines[#lines + 1] = string.format("用时 %s%s  ·  收入 %s%s|r  ·  预估 %s%s/h|r %s(保底 %s/h)|r",
        DS.Clock(rec.secs), entTag, C.green, DS.Money(f.real, true), C.gold, phTxt, C.dim, DS.Gold(basePh))
    else
      lines[#lines + 1] = string.format("用时 %s%s  ·  收入 %s%s|r  ·  效率 %s%s/h|r",
        DS.Clock(rec.secs), entTag, C.green, DS.Money(f.real, true), C.gold, phTxt)
    end
  end
  lines[#lines + 1] = C.dim .. "构成：|r" .. RealPartsLine(f.coin, f.quest, f.vendor, f.repair)
  if (rec.valuables or 0) > 0 then
    lines[#lines + 1] = string.format("%s◆ 高价值 %d 件|r  %s", C.purple, rec.valuables, DS.Money(rec.valuableGold or 0, true))
  end
  if type(rec.bossKills) == "table" and #rec.bossKills > 0 then
    lines[#lines + 1] = string.format("%s首领 (%d)|r  ·  拾取 %d 件", C.header, rec.bosses or #rec.bossKills, f.items)
    for _, bk in ipairs(rec.bossKills) do
      local timeStr = bk.secs and DS.Clock(bk.secs) or "--"
      local bestRec = DS.GetBossRecord and DS.GetBossRecord(rec.name, bk.name)
      local bestStr = (bestRec and bestRec.best and not bk.isRecord) and (C.dim .. " (最快 " .. DS.Clock(bestRec.best) .. ")|r") or ""
      local tag = bk.isRecord and (" " .. C.gold .. "★新纪录|r") or ""
      lines[#lines + 1] = string.format("  · %s  %s%s|r%s%s", bk.name or "首领", C.gold, timeStr, tag, bestStr)
    end
  else
    local bosses = table.concat(rec.bossNames or {}, "、")
    lines[#lines + 1] = string.format("首领 %d%s  ·  拾取 %d 件", rec.bosses or 0, bosses ~= "" and ("：" .. bosses) or "", f.items)
  end
  if type(rec.group) == "table" and #rec.group > 0 then
    local maxShowM = math.min(#rec.group, 6)
    local mParts = {}
    for idx = 1, maxShowM do
      local m = rec.group[idx]
      local hex = DS.ClassHex and DS.ClassHex(m.class) or C.white
      local clsLbl = DS.ClassLabel and DS.ClassLabel(m.class) or ""
      mParts[#mParts + 1] = string.format("%s%s|r%s", hex, m.name or "?", clsLbl ~= "" and (C.dim .. "(" .. clsLbl .. ")|r") or "")
    end
    local more = #rec.group > maxShowM and (C.dim .. string.format(" 等%d人|r", #rec.group)) or ""
    lines[#lines + 1] = string.format("%s队友 (%d)|r：%s%s", C.header, #rec.group, table.concat(mParts, "、"), more)
  end
  if (rec.loot or 0) > 0 or (rec.unpriced or 0) > 0 then
    local unp = (rec.unpriced or 0) > 0 and string.format(" · 未定价 %d件", rec.unpriced) or ""
    lines[#lines + 1] = string.format("%s拾取参考|r %s %s%s", C.header, DS.Money(rec.loot or 0), PriceBadgeTag(), C.dim .. unp .. "|r")
    local maxShow = math.min(#(rec.items or {}), 10)
    for idx = 1, maxShow do
      local item = rec.items[idx]
      lines[#lines + 1] = string.format("  %s%s ×%d  %s%s|r", DS.ItemIconTag(item[1], 13), DS.ItemName(item[1]), item[2], C.grey, DS.Money(item[3]))
    end
    if #(rec.items or {}) > maxShow then
      lines[#lines + 1] = C.dim .. string.format("  … 另有 %d 种物品（点击本行查看完整清单）|r", #rec.items - maxShow)
    end
  end
  return lines
end

local function SummaryTip(s)
  local lines = { C.gold .. DS.RunTitle(s) .. "|r  ·  " .. string.format("累计 %d 次", s.count) }
  if s.avg then
    lines[#lines + 1] = string.format("总用时 %s  ·  平均 %s  ·  最快 %s%s|r", DS.Clock(s.secs), DS.Clock(s.avg), C.gold, DS.Clock(s.best))
  else
    lines[#lines + 1] = string.format("总用时 %s", DS.Clock(s.secs))
  end
  if s.bestAt then
    lines[#lines + 1] = C.dim .. "最快纪录于 " .. date("%m-%d %H:%M", s.bestAt) .. (s.short > 0 and string.format("（已过滤 %d 趟短记录）", s.short) or "") .. "|r"
  end
  local dispSPh = DS.DisplayPerHour and DS.DisplayPerHour(s) or (s.perHour or 0)
  if s.rateSecs > 0 and (s.estPerHour or 0) > (s.perHour or 0) + 100 and (DS.DisplayPerHour and dispSPh == s.estPerHour) then
    lines[#lines + 1] = string.format("真实收入 %s%s|r  ·  预估 %s%s/h|r %s(保底 %s/h)|r",
      C.green, DS.Money(s.real, true), C.gold, DS.Gold(dispSPh), C.dim, DS.Gold(s.perHour or 0))
  else
    lines[#lines + 1] = string.format("真实收入 %s%s|r  ·  效率 %s%s/h|r",
      C.green, DS.Money(s.real, true), C.gold, s.rateSecs > 0 and DS.Gold(dispSPh) or "-")
  end
  lines[#lines + 1] = C.dim .. "构成：|r" .. RealPartsLine(s.coin, s.quest, s.vendor, s.repair)
  if (s.loot or 0) > 0 then
    lines[#lines + 1] = string.format("拾取参考 %s %s", DS.Money(s.loot, true), PriceBadgeTag())
  end
  lines[#lines + 1] = string.format("累计首领 %d  ·  拾取 %d 件", s.bosses, s.items)
  lines[#lines + 1] = C.dim .. "左键点击：按该副本筛选历史趟次|r"
  return lines
end

local function PeriodTip(r, kind)
  local lines = { C.gold .. r.name .. "|r  ·  " .. string.format("副本 %d 次", r.count) }
  if (r.count or 0) > 0 then
    local dispRPh = DS.DisplayPerHour and DS.DisplayPerHour(r) or (r.perHour or 0)
    lines[#lines + 1] = string.format("副本用时 %s（平均 %s · %s/h）",
      DS.Clock(r.secs), DS.Clock(r.secs / r.count), r.rateSecs > 0 and DS.Gold(dispRPh) or "-")
    lines[#lines + 1] = C.dim .. "副本构成：|r" .. RealPartsLine(r.coin, r.quest, r.vendor, r.repair)
  end
  if kind == "day" and r.hasLedger then
    lines[#lines + 1] = string.format("当日总账：收入 %s+%s|r  ·  支出 %s-%s|r  ·  净余 %s",
      C.green, DS.Money(r.ledgerIncome or 0), C.red, DS.Money(r.ledgerExpense or 0), CoinText(r.ledgerNet or 0))
  end
  if (r.loot or 0) > 0 then
    lines[#lines + 1] = string.format("拾取参考 %s %s", DS.Money(r.loot, true), PriceBadgeTag())
  end
  if (r.bosses or 0) > 0 or (r.items or 0) > 0 then
    lines[#lines + 1] = string.format("首领 %d  ·  拾取 %d 件%s", r.bosses, r.items, r.partial and (C.orange .. "（含进行中）|r") or "")
  end
  if kind == "day" then
    lines[#lines + 1] = C.dim .. "左键点击：查看当日完整收支、Farm 与副本账单|r"
  end
  return lines
end

local function SetRowBar(row, col, ratio, r, g, b, a)
  if not row.bar then
    return
  end
  if not col or not ratio or ratio <= 0 then
    row.bar:Hide()
    return
  end
  local w = math.max(2, math.floor(col.w * math.min(1, ratio) + 0.5))
  row.bar:ClearAllPoints()
  -- 贴在金额列底部的 2px 精致进度条，清晰对比不遮文字
  row.bar:SetPoint("BOTTOMRIGHT", row, "BOTTOMLEFT", col.x + col.w, 2)
  row.bar:SetSize(w, 2)
  row.bar:SetColorTexture(r, g, b, math.min(0.85, (a or 0.5) * 4))
  row.bar:Show()
end

local function FillHistory(row, rec)
  local f = DS.Figures(rec)
  row.cells[1]:SetText(C.grey .. date("%m-%d %H:%M", rec.at) .. "|r")
  local dIcon = (rec.type == "raid")
    and UI.IconTag("Interface\\Icons\\INV_Helmet_06", 13)
    or UI.IconTag("Interface\\Icons\\INV_Misc_Map_01", 13)
  local valBadge = (rec.valuables or 0) > 0 and (" " .. C.purple .. "◆|r") or ""
  SetText(row.cells[2], dIcon .. DS.RunTitle(rec) .. valBadge)
  row.cells[3]:SetText(DS.Clock(rec.secs))
  SetText(row.cells[4], CoinText(f.real))
  SetText(row.cells[5], RefCoinText(f.loot))
  local bCnt = rec.bosses or 0
  local hasNewRec = false
  if type(rec.bossKills) == "table" then
    for _, bk in ipairs(rec.bossKills) do
      if bk.isRecord then hasNewRec = true; break end
    end
  end
  local recStar = hasNewRec and (C.gold .. "★|r") or ""
  row.cells[6]:SetText(bCnt > 0 and (recStar .. "|TInterface\\TargetingFrame\\UI-TargetingFrame-Skull:12:12:0:0|t" .. tostring(bCnt)) or (C.dim .. "0|r"))
  row.tip = HistoryTip(rec)
  row.tip[#row.tip + 1] = C.dim .. "左键：查看本趟明细  ·  Shift+右键：删除|r"
  row.record, row.recordKind = rec, "run"
  SetRowBar(row, nil)
  row:Show()
end

local function FillSummary(row, s, maxReal)
  local dIcon = (s.type == "raid")
    and UI.IconTag("Interface\\Icons\\INV_Helmet_06", 13)
    or UI.IconTag("Interface\\Icons\\INV_Misc_Key_14", 13)
  SetText(row.cells[1], dIcon .. s.name .. (s.type == "raid" and (C.purple .. " [团]|r") or ""))
  row.cells[2]:SetText(tostring(s.count))
  row.cells[3]:SetText(s.avg and DS.Clock(s.avg) or (C.dim .. "--|r"))
  row.cells[4]:SetText(s.best and (C.gold .. DS.Clock(s.best) .. "|r") or (C.dim .. "--|r"))
  local dispSPh = DS.DisplayPerHour and DS.DisplayPerHour(s) or (s.perHour or 0)
  row.cells[5]:SetText(s.rateSecs > 0 and (C.white .. DS.Gold(dispSPh) .. C.dim .. "/h|r") or (C.dim .. "-|r"))
  SetText(row.cells[6], CoinText(s.real))
  row.tip = SummaryTip(s)
  row.record, row.recordKind = s, "summary"
  if maxReal and maxReal > 0 and (s.real or 0) > 0 then
    SetRowBar(row, COLS.summary[6], s.real / maxReal, 0.24, 0.80, 0.42, 0.16)
  else
    SetRowBar(row, nil)
  end
  row:Show()
end

local function FillPeriod(row, r, kind, maxReal)
  local incV = r.hasLedger and (r.ledgerIncome or 0) or (r.real or 0)
  local expV = r.hasLedger and (r.ledgerExpense or 0) or 0
  local netV = r.hasLedger and (r.ledgerNet or 0) or (r.real or 0)
  local arrow = (kind == "day") and (C.gold .. " >|r") or ""
  SetText(row.cells[1], r.name .. (r.partial and (C.orange .. " ●|r") or "") .. arrow)
  row.cells[2]:SetText((r.count or 0) > 0 and tostring(r.count) or (C.dim .. "0|r"))
  SetText(row.cells[3], incV > 0 and CoinText(incV) or (C.dim .. "0银|r"))
  SetText(row.cells[4], expV > 0 and CoinText(-expV) or (C.dim .. "0银|r"))
  SetText(row.cells[5], CoinText(netV))
  SetText(row.cells[6], RefCoinText(r.loot))
  row.tip = PeriodTip(r, kind)
  if kind == "day" then
    row.record, row.recordKind = r, "periodDay"
  else
    row.record, row.recordKind = nil, nil
  end
  if maxReal and maxReal > 0 and incV > 0 then
    SetRowBar(row, PERIOD_COLS[3], incV / maxReal, 0.22, 0.78, 0.36, 0.16)
  else
    SetRowBar(row, nil)
  end
  row:Show()
end

-- 花费明细的一行和它的提示
local function ExpenseTip(ex)
  local label = DS.EXPENSE_LABEL[ex.kind] or "其他花费"
  local lines = { KindBadge(ex.kind, false) .. "  " .. C.dim .. date("%Y-%m-%d %H:%M:%S", ex.at) .. (ex.char and (" · " .. ex.char) or "") .. (ex.zone and (" · " .. ex.zone) or "") .. "|r" }
  if type(ex.sub) == "table" and #ex.sub > 0 then
    lines[#lines + 1] = C.header .. string.format("合并明细（%d 笔）：|r", ex.count or #ex.sub)
    for _, it in ipairs(ex.sub) do
      local cnt = (it.count or 1) > 1 and string.format(" ×%d", it.count) or ""
      lines[#lines + 1] = string.format("  · %s%s   %s-%s|r", DS.ResolveItemText(it.text or label), cnt, C.red, DS.Money(it.amount or 0))
    end
  else
    lines[#lines + 1] = DS.ResolveItemText(ex.detail or label)
  end
  lines[#lines + 1] = string.format("花费：%s-%s|r", C.red, DS.Money(ex.amount or 0))
  if ex.grouped then
    lines[#lines + 1] = C.dim .. "按日小额汇总 · 点击顶部「今日收支」可逐笔查看或删除|r"
  elseif ex.char then
    lines[#lines + 1] = C.dim .. "切回「当前角色」后可 Shift+右键 删除|r"
  else
    lines[#lines + 1] = C.dim .. "左键物品看属性  ·  Shift+右键：删除并修正台账|r"
  end
  return lines
end

local function FillExpense(row, ex, maxAmt)
  local label = DS.EXPENSE_LABEL[ex.kind] or "其他花费"
  row.cells[1]:SetText(C.grey .. date("%m-%d %H:%M", ex.at) .. "|r")
  SetText(row.cells[2], KindBadge(ex.kind, false))
  local rawDetail = DS.ResolveItemText(ex.detail or label)
  local text = CleanCashDetail(rawDetail, ex.kind, false, ex.zone)
  if ex.grouped then
    text = C.header .. "[汇总]|r " .. text
  end
  if ex.char then
    text = C.dim .. "[" .. ex.char .. "]|r " .. text
  end
  row.cells[3]:SetText(text)
  SetText(row.cells[4], CoinText(-(ex.amount or 0)))
  row.tip = ExpenseTip(ex)
  row.record, row.recordKind = ex, "expense"
  if maxAmt and maxAmt > 0 and (ex.amount or 0) > 0 then
    SetRowBar(row, COLS.expenses[4], ex.amount / maxAmt, 0.90, 0.30, 0.32, 0.16)
  else
    SetRowBar(row, nil)
  end
  row:Show()
end

-- 收入明细的一行和它的提示
local function IncomeTip(inc)
  local label = DS.INCOME_LABEL[inc.kind] or "其他收入"
  local lines = { KindBadge(inc.kind, true) .. "  " .. C.dim .. date("%Y-%m-%d %H:%M:%S", inc.at) .. (inc.char and (" · " .. inc.char) or "") .. (inc.zone and (" · " .. inc.zone) or "") .. "|r" }
  if type(inc.sub) == "table" and #inc.sub > 0 then
    lines[#lines + 1] = C.header .. string.format("合并明细（%d 笔）：|r", inc.count or #inc.sub)
    for _, it in ipairs(inc.sub) do
      local cnt = (it.count or 1) > 1 and string.format(" ×%d", it.count) or ""
      lines[#lines + 1] = string.format("  · %s%s   %s+%s|r", DS.ResolveItemText(it.text or label), cnt, C.green, DS.Money(it.amount or 0))
    end
  else
    lines[#lines + 1] = DS.ResolveItemText(inc.detail or label)
  end
  lines[#lines + 1] = string.format("收入：%s%s|r", C.green, DS.Money(inc.amount or 0, true))
  if inc.crafted or inc.resale then
    local cost = tonumber(inc.cost) or 0
    local profit = tonumber(inc.profit) or ((inc.amount or 0) - cost)
    local rate = cost > 0 and string.format(" (%+.1f%%)", profit * 100 / cost) or ""
    local costTitle = inc.costSource == "resale" and "买入成本" or (inc.costSource == "mixed" and "综合成本" or "制造成本")
    lines[#lines + 1] = string.format("%s：%s  ·  净利：%s%s%s|r",
      costTitle, DS.Money(cost), profit >= 0 and C.green or C.red, DS.Money(profit, true), rate)
    if type(inc.mats) == "table" and #inc.mats > 0 then
      lines[#lines + 1] = C.dim .. "材料构成：|r"
      for _, m in ipairs(inc.mats) do
        local srcStr = m.src and (" [" .. m.src .. "]") or ""
        lines[#lines + 1] = string.format("  · %s ×%d  %s%s", DS.ResolveItemText(m.name or "材料"), m.count or 1, DS.Money((m.unit or 0) * (m.count or 1)), srcStr)
      end
    end
  end
  if inc.grouped then
    lines[#lines + 1] = C.dim .. "按日小额汇总 · 点击顶部「今日收支」可逐笔查看或删除|r"
  elseif inc.char then
    lines[#lines + 1] = C.dim .. "切回「当前角色」后可 Shift+右键 删除|r"
  else
    lines[#lines + 1] = C.dim .. "左键物品看属性  ·  Shift+右键：删除并修正台账|r"
  end
  return lines
end

local function FillIncome(row, inc, maxAmt)
  local label = DS.INCOME_LABEL[inc.kind] or "其他收入"
  row.cells[1]:SetText(C.grey .. date("%m-%d %H:%M", inc.at) .. "|r")
  SetText(row.cells[2], KindBadge(inc.kind, true))
  local rawDetail = DS.ResolveItemText(inc.detail or label)
  local text = CleanCashDetail(rawDetail, inc.kind, true, inc.zone)
  if inc.grouped then
    text = C.header .. "[汇总]|r " .. text
  end
  if inc.crafted or inc.resale then
    local p = tonumber(inc.profit) or ((inc.amount or 0) - (inc.cost or 0))
    local pColor = p >= 0 and C.green or C.red
    text = text .. string.format("  %s(成本 %s · %s%s|r%s)|r", C.dim, DS.Money(inc.cost or 0), pColor, DS.Money(p, true), C.dim)
  end
  if inc.char then
    text = C.dim .. "[" .. inc.char .. "]|r " .. text
  end
  row.cells[3]:SetText(text)
  SetText(row.cells[4], CoinText(inc.amount or 0))
  row.tip = IncomeTip(inc)
  row.record, row.recordKind = inc, "income"
  if maxAmt and maxAmt > 0 and (inc.amount or 0) > 0 then
    SetRowBar(row, COLS.incomes[4], inc.amount / maxAmt, 0.24, 0.82, 0.40, 0.16)
  else
    SetRowBar(row, nil)
  end
  row:Show()
end

-- 玩家交易的一行和它的提示
local function TradeItemsText(tr)
  local parts = {}
  if tr.takeItems and #tr.takeItems > 0 then
    parts[#parts + 1] = C.green .. "← 收|r " .. table.concat(tr.takeItems, " ")
  end
  if tr.giveItems and #tr.giveItems > 0 then
    parts[#parts + 1] = C.orange .. "→ 出|r " .. table.concat(tr.giveItems, " ")
  end
  if #parts == 0 then
    return C.dim .. "纯金币当面交易|r"
  end
  return table.concat(parts, "   ")
end

-- 从文本中提取全部物品链接（优先完整着色链接，其次裸 item:ID）
local function ExtractItemLinks(raw)
  local links = {}
  if type(raw) ~= "string" or raw == "" then return links end
  local resolved = DS.ResolveItemText and DS.ResolveItemText(raw) or raw
  for l in string.gmatch(resolved, "(|c%x+|Hitem:[^|]+|h%[.-%]|h|r)") do
    links[#links + 1] = l
  end
  if #links == 0 then
    for l in string.gmatch(resolved, "(|Hitem:[^|]+|h%[.-%]|h)") do
      links[#links + 1] = l
    end
  end
  if #links == 0 then
    for l in string.gmatch(resolved, "(item:%d+)") do
      links[#links + 1] = l
    end
  end
  return links
end

local function TradeTip(tr)
  local lines = { UI.IconTag("Interface\\Icons\\INV_Misc_Coin_05", 13) .. C.gold .. (tr.target or "未知玩家") .. "|r  " .. C.dim .. date("%Y-%m-%d %H:%M", tr.at) .. (tr.zone and (" · " .. tr.zone) or "") .. "|r" }
  local gm, tm = tr.giveMoney or 0, tr.takeMoney or 0
  if tm > 0 then lines[#lines + 1] = C.green .. "← 收到金币：+" .. DS.Money(tm) .. "|r" end
  if gm > 0 then lines[#lines + 1] = C.red .. "→ 给出金币：-" .. DS.Money(gm) .. "|r" end
  local hasItems = false
  if tr.takeItems and #tr.takeItems > 0 then
    hasItems = true
    lines[#lines + 1] = "← 收到物品：" .. table.concat(tr.takeItems, "、")
  end
  if tr.giveItems and #tr.giveItems > 0 then
    hasItems = true
    lines[#lines + 1] = "→ 给出物品：" .. table.concat(tr.giveItems, "、")
  end
  local hintParts = {}
  if hasItems then hintParts[#hintParts + 1] = "左键：查看物品属性" end
  if not tr.char then hintParts[#hintParts + 1] = "Shift + 右键：删除此条交易" end
  if #hintParts > 0 then
    lines[#lines + 1] = C.dim .. table.concat(hintParts, "  ·  ") .. "|r"
  end
  return lines
end

local function FillTrade(row, tr, maxAmt)
  row.cells[1]:SetText(C.grey .. date("%m-%d %H:%M", tr.at) .. "|r")
  local who = UI.IconTag("Interface\\Icons\\INV_Misc_Coin_05", 12) .. (tr.target or "未知玩家")
  if tr.char then
    who = C.dim .. "[" .. tr.char .. "]|r " .. who
  end
  SetText(row.cells[2], who)
  row.cells[3]:SetText(TradeItemsText(tr))
  local net = (tr.takeMoney or 0) - (tr.giveMoney or 0)
  if net ~= 0 then
    SetText(row.cells[4], CoinText(net))
  else
    SetText(row.cells[4], C.dim .. "物品互换|r")
  end
  row.tip = TradeTip(tr)
  row.record, row.recordKind = tr, "trade"
  local absNet = math.abs(net)
  if maxAmt and maxAmt > 0 and absNet > 0 then
    if net > 0 then
      SetRowBar(row, COLS.trades[4], absNet / maxAmt, 0.25, 0.80, 0.35, 0.16)
    else
      SetRowBar(row, COLS.trades[4], absNet / maxAmt, 0.85, 0.25, 0.25, 0.16)
    end
  else
    SetRowBar(row, nil)
  end
  row:Show()
end

-- 高价值掉落的一行和它的提示
local function ValuableTip(v)
  local lines = { DS.ItemIconTag(v.item, 15) .. DS.ItemName(v.item) .. "  " .. C.dim .. date("%Y-%m-%d %H:%M", v.at) .. (v.char and (" · " .. v.char) or "") .. "|r" }
  if (tonumber(v.paid) or 0) > 0 then
    local pt = (type(v.partner) == "string" and v.partner ~= "") and (" · 交易对象 " .. v.partner) or ""
    lines[#lines + 1] = string.format("来源：%s（团本交易 ×%d%s）", v.name or "团队副本", v.n or 1, pt)
    lines[#lines + 1] = string.format("实际支出：%s-%s|r", C.red, DS.Money(tonumber(v.paid)))
  else
    local srcLabel = DS.PRICE_LABEL[v.from] or "估价"
    lines[#lines + 1] = string.format("来源：%s  ·  数量 ×%d", v.name or "副本", v.n or 1)
    if v.from == "sold" then
      lines[#lines + 1] = string.format("实际成交：%s%s|r（合计 %s）", C.green, DS.Money(v.price or 0), DS.Money(v.v or 0))
    elseif v.from == "posted" or v.from == "manual" then
      lines[#lines + 1] = string.format("%s：%s%s|r（合计 %s）", srcLabel, C.gold, DS.Money(v.price or 0), DS.Money(v.v or 0))
    else
      lines[#lines + 1] = string.format("参考估价：%s%s|r [%s]", C.gold, DS.Money(v.v or 0), srcLabel)
    end
  end
  lines[#lines + 1] = C.dim .. "左键：查看物品属性  ·  Shift+右键：删除|r"
  return lines
end

local function FillValuables(row, v, maxVal)
  row.cells[1]:SetText(C.grey .. date("%m-%d %H:%M", v.at) .. "|r")
  SetText(row.cells[2], UI.IconTag("Interface\\Icons\\INV_Misc_Map_01", 12) .. (v.name or ""))
  row.cells[3]:SetText(DS.ItemIconTag(v.item, 16) .. DS.ItemName(v.item))
  row.cells[4]:SetText(tostring(v.n or 1))
  local paid = tonumber(v.paid) or 0
  local amt = paid > 0 and paid or (v.v or 0)
  if paid > 0 then
    SetText(row.cells[5], CoinText(-paid))
  else
    local badge = v.from == "sold" and (C.green .. "√ |r") or (v.from == "posted" and (C.gold .. "· |r") or "")
    SetText(row.cells[5], badge .. CoinText(v.v or 0))
  end
  row.tip = ValuableTip(v)
  row.record, row.recordKind = v, "valuable"
  if maxVal and maxVal > 0 and amt > 0 then
    if paid > 0 then
      SetRowBar(row, COLS.valuables[5], amt / maxVal, 0.90, 0.30, 0.32, 0.16)
    else
      SetRowBar(row, COLS.valuables[5], amt / maxVal, 0.76, 0.52, 0.98, 0.16)
    end
  else
    SetRowBar(row, nil)
  end
  row:Show()
end

local function AuctionItemTip(item)
  local lines = { C.gold .. (item.name or "拍卖行物品") .. "|r" }
  if (item.lastAt or 0) > 0 then
    lines[#lines + 1] = C.dim .. "最近更新：" .. date("%Y-%m-%d %H:%M", item.lastAt) .. "|r"
  end
  if item.soldCount > 0 then
    lines[#lines + 1] = string.format("已售 %d 件  ·  实收 %s%s|r", item.soldCount, C.green, DS.Money(item.soldAmount, true))
    if item.craftedCount > 0 then
      local avgCost = math.floor(item.craftCost / item.craftedCount + 0.5)
      local avgProfit = math.floor(item.profit / item.craftedCount + 0.5)
      local rate = item.craftCost > 0 and string.format(" (%+.1f%%)", item.profit * 100 / item.craftCost) or ""
      lines[#lines + 1] = string.format("成本 %s (%s/件)  ·  净利 %s%s%s|r (%s/件)",
        DS.Money(item.craftCost), DS.Money(avgCost),
        item.profit >= 0 and C.green or C.red, DS.Money(item.profit, true), rate, DS.Money(avgProfit, true))
    end
  end
  if item.pendingCount > 0 then
    lines[#lines + 1] = string.format("待售库存：%d 件（成本 %s）", item.pendingCount, DS.Money(item.pendingCost))
    lines[#lines + 1] = C.dim .. (item.itemID and "左键：看物品属性  ·  Shift+右键：清空待售|r" or "Shift+右键：清空待售记录|r")
  elseif item.itemID then
    lines[#lines + 1] = C.dim .. "左键：查看物品属性|r"
  end
  return lines
end

local function FillAuctionItem(row, item, maxProfit)
  local disp = item.itemID and (DS.ItemIconTag(item.itemID, 15) .. DS.ItemName(item.itemID)) or (item.name or "")
  if item.dayKey and (item.lastAt or 0) > 0 then
    disp = C.dim .. date("%m-%d", item.lastAt) .. "|r " .. disp
  end
  row.cells[1]:SetText(disp)
  row.cells[2]:SetText(item.soldCount > 0 and (item.soldCount .. " 件") or (C.dim .. "-|r"))
  SetText(row.cells[3], item.craftCost > 0 and DS.MoneyIcon(item.craftCost, false, 10) or (C.dim .. "—|r"))
  SetText(row.cells[4], item.soldAmount > 0 and CoinText(item.soldAmount) or (C.dim .. "-|r"))
  if item.craftedCount > 0 then
    SetText(row.cells[5], CoinText(item.profit))
  else
    SetText(row.cells[5], C.dim .. "-|r")
  end
  if item.pendingCount > 0 then
    SetText(row.cells[6], C.orange .. string.format("%d件|r %s", item.pendingCount, DS.Money(item.pendingCost)))
  else
    SetText(row.cells[6], C.dim .. "0|r")
  end
  row.tip = AuctionItemTip(item)
  row.record, row.recordKind = item, (item.pendingCount > 0 and not allChars) and "craftPending" or "auctionItem"
  if maxProfit and maxProfit > 0 and item.profit ~= 0 then
    local absP = math.abs(item.profit)
    if item.profit > 0 then
      SetRowBar(row, COLS.auction[5], absP / maxProfit, 0.25, 0.80, 0.35, 0.16)
    else
      SetRowBar(row, COLS.auction[5], absP / maxProfit, 0.85, 0.25, 0.25, 0.16)
    end
  else
    SetRowBar(row, nil)
  end
  row:Show()
end

local function FarmTip(rec)
  local lines = { UI.IconTag("Interface\\Icons\\INV_Misc_Herb_07", 13) .. C.gold .. (rec.name or "野外区域") .. "|r  " .. C.dim .. date("%Y-%m-%d %H:%M", rec.at or 0) .. (rec.char and (" · " .. rec.char) or "") .. "|r" }
  if type(rec.zones) == "table" and #rec.zones > 1 then
    lines[#lines + 1] = C.blue .. "关联区域：|r" .. C.grey .. table.concat(rec.zones, " · ") .. "|r"
  end
  if rec.mobTag and rec.mobTag ~= "" then
    lines[#lines + 1] = C.blue .. "主要目标：|r" .. C.grey .. rec.mobTag .. "|r"
  end
  lines[#lines + 1] = string.format("用时 %s  ·  拾取 %d 件", DS.Clock(rec.secs or 0), rec.itemCount or DS.ItemCount(rec))
  lines[#lines + 1] = string.format("直接金币 %s%s|r  ·  物品参考 %s%s|r", C.green, DS.Money(rec.coin or 0, true), C.gold, DS.Money(rec.loot or 0))
  local maxShow = math.min(#(rec.items or {}), 10)
  for idx = 1, maxShow do
    local item = rec.items[idx]
    lines[#lines + 1] = string.format("  %s%s%s  %s%s|r", DS.ItemIconTag(item[1], 13), DS.ItemName(item[1]), item[2] > 1 and (" ×" .. item[2]) or "", C.grey, DS.Money(item[3]))
  end
  lines[#lines + 1] = C.dim .. "Shift + 右键：删除此条野外记录|r"
  return lines
end

local function FillFarm(row, rec, maxAmt)
  local perHour = (not DS.IsShort(rec.secs) and (rec.secs or 0) > 0) and (((rec.coin or 0) + (rec.loot or 0)) * 3600 / rec.secs) or 0
  row.cells[1]:SetText(C.grey .. date("%m-%d %H:%M", rec.at or 0) .. "|r")
  SetText(row.cells[2], UI.IconTag("Interface\\Icons\\INV_Misc_Herb_07", 13) .. (rec.name or "野外区域"))
  row.cells[3]:SetText(DS.Clock(rec.secs or 0))
  SetText(row.cells[4], CoinText(rec.coin or 0))
  SetText(row.cells[5], RefCoinText(rec.loot or 0))
  SetText(row.cells[6], perHour > 0 and (C.gold .. DS.Gold(perHour) .. C.dim .. "/h|r") or (C.dim .. "-|r"))
  row.tip = FarmTip(rec)
  row.record, row.recordKind = rec, "farm"
  if maxAmt and maxAmt > 0 and ((rec.coin or 0) + (rec.loot or 0)) > 0 then
    SetRowBar(row, COLS.farms[5], ((rec.coin or 0) + (rec.loot or 0)) / maxAmt, 0.25, 0.80, 0.35, 0.16)
  else
    SetRowBar(row, nil)
  end
  row:Show()
end

local raidPricePopup
function UI.RaidPricePopup()
  return raidPricePopup
end

function UI.OpenRaidPricePopup(item)
  if not item then
    return nil
  end
  local raw = item.raw or item
  if not raidPricePopup then
    local f = Panel("CHGoldStatsRaidPricePopup", main or UIParent, 330, 152)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetPoint("CENTER", main or UIParent, "CENTER", 0, 20)
    MakeDraggable(f)
    Rule(f, 16, 36, 298, C.accent[1], C.accent[2], C.accent[3], 0.45)
    f.title = AddText(f, C.gold .. L("设置 G 团入手价格"), 16, 12, 240, 20, FS_SECTION)
    Button(f, "X", 20, 20, function() f:Hide() end):SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -10)
    f.itemText = AddText(f, "", 16, 44, 298, 20, FS_CELL)
    AddText(f, C.grey .. "输入价格（纯数字默认金，如 500 或 500金20银）：", 16, 68, 298, 18, FS_SMALL)

    local box = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    box:SetSize(286, 24)
    box:SetPoint("TOPLEFT", f, "TOPLEFT", 22, -90)
    box:SetAutoFocus(true)
    if box.SetMaxLetters then box:SetMaxLetters(24) end
    f.editBox = box

    local function CommitPrice()
      local target = f.targetEntry
      if not target then return end
      local txt = DS.Trim(box:GetText() or "")
      if txt == "" then
        DS.SetRaidLootPrice(target, 0)
        f:Hide()
        return
      end
      local copper = DS.ParseGoldInput(txt)
      if copper == nil then
        DS.Print("价格格式无法识别，请输入例如 500、500.5 或 500金20银。")
        return
      end
      DS.SetRaidLootPrice(target, copper)
      f:Hide()
    end

    box:SetScript("OnEnterPressed", CommitPrice)
    box:SetScript("OnEscapePressed", function() f:Hide() end)

    local bOk = Button(f, "确定", 80, 22, CommitPrice)
    bOk:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 18, 12)
    local bClear = Button(f, "清空价格", 86, 22, function()
      if f.targetEntry then
        DS.SetRaidLootPrice(f.targetEntry, 0)
      end
      f:Hide()
    end)
    bClear:SetPoint("LEFT", bOk, "RIGHT", 10, 0)
    local bCancel = Button(f, "取消", 72, 22, function() f:Hide() end)
    bCancel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -18, 12)
    raidPricePopup = f
  end
  raidPricePopup.targetEntry = raw
  local dispName = (raw.link and raw.link ~= "" and raw.link) or raw.name or "团本物品"
  raidPricePopup.itemText:SetText(string.format("%s ×%d  (%s)", dispName, raw.qty or 1, raw.raid or "团队副本"))
  local curPaid = tonumber(raw.paid) or 0
  if curPaid > 0 then
    local g = curPaid / 10000
    if curPaid % 10000 == 0 then
      raidPricePopup.editBox:SetText(tostring(math.floor(g)))
    else
      raidPricePopup.editBox:SetText(string.format("%.2f", g))
    end
  else
    raidPricePopup.editBox:SetText("")
  end
  raidPricePopup:Show()
  if raidPricePopup.editBox.SetFocus then
    raidPricePopup.editBox:SetFocus()
  end
  if raidPricePopup.editBox.HighlightText then
    raidPricePopup.editBox:HighlightText()
  end
  return raidPricePopup
end

local function RaidLootTip(item)
  local bossName = item.boss or "首领"
  local dungeonName = item.dungeon or "副本"
  local recBadge = item.isRecord and (C.gold .. " ★ 新纪录|r") or ""
  local typeTag = item.instanceType == "raid" and (C.purple .. "[团本] |r") or ""
  local lines = {
    typeTag .. C.gold .. bossName .. "|r" .. recBadge,
    string.format("%s副本：|r%s   %s时间：|r%s", C.dim, dungeonName, C.dim, date("%m-%d %H:%M", item.at or 0)),
    string.format("%s击杀用时：|r%s%s|r", C.dim, item.isRecord and C.gold or C.white, DS.Clock(item.secs or 0)),
  }
  local br = DS.GetBossRecord and DS.GetBossRecord(dungeonName, bossName)
  local bestSecs = (br and tonumber(br.best)) or tonumber(item.best)
  if bestSecs and bestSecs >= 10 then
    lines[#lines + 1] = string.format("%s历史最快：|r%s%s|r", C.dim, C.green, DS.Clock(bestSecs))
  end
  local drops = item.drops or {}
  if #drops > 0 then
    lines[#lines + 1] = C.header .. string.format("掉落物品（%d 件）：|r", #drops)
    for _, d in ipairs(drops) do
      local disp = d.link or d.name or (d.id and DS.ItemName(d.id)) or "未知物品"
      local qtyStr = (d.qty or 1) > 1 and (" ×" .. d.qty) or ""
      local looterStr = (d.looter and d.looter ~= "") and (C.dim .. " · " .. d.looter .. "|r") or ""
      local refStr = ""
      if d.id and DS.CurrentAssetPrice then
        local ref = DS.CurrentAssetPrice(d.id)
        if ref and ref > 0 then
          refStr = C.dim .. "  (" .. DS.Money(ref * (d.qty or 1)) .. ")|r"
        end
      end
      lines[#lines + 1] = "  " .. DS.ItemIconTag(d.id or d.link, 14) .. disp .. qtyStr .. looterStr .. refStr
    end
  else
    lines[#lines + 1] = C.grey .. "掉落物品：暂无记录（击杀后 3 分钟内自动记录团队掉落）|r"
  end
  if #drops > 0 then
    lines[#lines + 1] = C.dim .. "左键点击：查看掉落装备属性（多件可连点切换）  ·  Shift+右键：删除记录|r"
  else
    lines[#lines + 1] = C.dim .. "Shift+右键：删除记录|r"
  end
  return lines
end

local function FillRaidLoot(row, item, maxSecs)
  row.cells[1]:SetText(C.grey .. date("%m-%d %H:%M", item.at or 0) .. "|r")
  local dungLabel = item.dungeon or "副本"
  if item.char then dungLabel = item.char .. "·" .. dungLabel end
  local raidPrefix = item.instanceType == "raid" and (C.purple .. "[团]|r") or ""
  row.cells[2]:SetText(raidPrefix .. DS.Cut(dungLabel, item.instanceType == "raid" and 11 or 14))
  local bossText = DS.Cut(item.boss or "首领", 16)
  row.cells[3]:SetText((item.isRecord and C.gold or C.white) .. bossText .. "|r")
  local timeStr = DS.Clock(item.secs or 0)
  if item.isRecord then
    row.cells[4]:SetText(C.gold .. "★ " .. timeStr .. "|r")
  else
    row.cells[4]:SetText(C.green .. timeStr .. "|r")
  end
  local drops = item.drops or {}
  if #drops > 0 then
    local parts = {}
    local limit = math.min(#drops, 2)
    for idx = 1, limit do
      local d = drops[idx]
      local disp = d.link or d.name or (d.id and DS.ItemName(d.id)) or "物品"
      local q = (d.qty or 1) > 1 and ("×" .. d.qty) or ""
      parts[#parts + 1] = DS.ItemIconTag(d.id or d.link, 14) .. disp .. q
    end
    local dropStr = table.concat(parts, " ")
    if #drops > limit then
      dropStr = dropStr .. C.dim .. string.format(" 等%d件|r", #drops)
    end
    row.cells[5]:SetText(dropStr)
  else
    row.cells[5]:SetText(C.grey .. "暂无掉落|r")
  end
  row.cells[6]:SetText("")
  row.tip = RaidLootTip(item)
  row.record, row.recordKind = item, "bossKill"
  if maxSecs and maxSecs > 0 and (item.secs or 0) > 0 then
    SetRowBar(row, COLS.raid[4], (item.secs or 0) / maxSecs, 0.25, 0.72, 0.95, 0.16)
  else
    SetRowBar(row, nil)
  end
  row:Show()
end

-- 切换页签：列的位置和标题跟着换（表头与数据列共用同一套坐标/宽度）
local function ApplyColLayout(fs, parent, col)
  fs:ClearAllPoints()
  fs:SetPoint("LEFT", parent, "LEFT", col and col.x or 0, 0)
  fs:SetWidth(col and col.w or 0.01)
  if fs.SetJustifyH then
    fs:SetJustifyH(col and col.right and "RIGHT" or "LEFT")
  end
end

UI.listSort = { col = nil, asc = false }
UI.lastPeriodTab = "day"

local function MatchQuery(q, ...)
  for i = 1, select("#", ...) do
    local s = select(i, ...)
    if type(s) == "string" and s ~= "" then
      if string.lower(Strip(s)):find(q, 1, true) then
        return true
      end
    end
  end
  return false
end

local function FilterMainList(tName, srcList)
  local list = srcList or {}
  local out = list
  if tName == "history" and UI.historyFilter ~= "all" then
    local hf = UI.historyFilter
    local now = time()
    local minAt = 0
    if hf == "today" and DS.DayStart then
      minAt = DS.DayStart(now)
    elseif hf == "week" and DS.WeekStart then
      minAt = DS.WeekStart(now)
    end
    out = {}
    for _, rec in ipairs(list) do
      local ok = false
      if hf == "today" or hf == "week" then
        ok = (rec.at or 0) >= minAt
      elseif hf == "party" then
        ok = (rec.type == "party" or rec.type == nil)
      elseif hf == "raid" then
        ok = (rec.type == "raid")
      end
      if ok then
        out[#out + 1] = rec
      end
    end
  elseif tName == "raid" and UI.bossKillFilter ~= "all" then
    local bf = UI.bossKillFilter
    out = {}
    for _, rec in ipairs(list) do
      local isRaid = rec.instanceType == "raid"
      if (bf == "raid" and isRaid) or (bf == "party" and not isRaid) then
        out[#out + 1] = rec
      end
    end
  end
  local q = string.lower(DS.Trim(UI.mainQuery or ""))
  if q == "" then
    return out
  end
  local matched = {}
  for _, item in ipairs(out) do
    local hit = false
    if tName == "history" then
      hit = MatchQuery(q, item.name)
      if not hit and type(item.bossNames) == "table" then
        for _, bn in ipairs(item.bossNames) do
          if MatchQuery(q, bn) then hit = true break end
        end
      end
      if not hit and type(item.items) == "table" and DS.ItemName then
        for id in pairs(item.items) do
          if MatchQuery(q, DS.ItemName(id)) then hit = true break end
        end
      end
      if not hit and type(item.group) == "table" then
        for _, m in ipairs(item.group) do
          if type(m) == "table" and MatchQuery(q, m.name, DS.ClassLabel and DS.ClassLabel(m.class) or m.class) then
            hit = true
            break
          end
        end
      end
    elseif tName == "summary" then
      hit = MatchQuery(q, item.name)
    elseif tName == "incomes" then
      hit = MatchQuery(q, DS.ResolveItemText(item.detail), item.zone, DS.INCOME_LABEL and DS.INCOME_LABEL[item.kind])
    elseif tName == "expenses" then
      hit = MatchQuery(q, DS.ResolveItemText(item.detail), item.zone, DS.EXPENSE_LABEL and DS.EXPENSE_LABEL[item.kind])
    elseif tName == "trades" then
      hit = MatchQuery(q, item.partner, TradeItemsText(item))
    elseif tName == "valuables" then
      local iname = item.item and DS.ItemName and DS.ItemName(item.item) or ""
      hit = MatchQuery(q, item.name, iname, item.item)
    elseif tName == "auction" then
      local iname = item.id and DS.ItemName and DS.ItemName(item.id) or ""
      hit = MatchQuery(q, item.name, iname)
    elseif tName == "farms" then
      hit = MatchQuery(q, item.name)
    elseif tName == "raid" then
      hit = MatchQuery(q, item.dungeon, item.boss, item.char)
      if not hit and type(item.drops) == "table" then
        for _, d in ipairs(item.drops) do
          if MatchQuery(q, d.name, d.link) then
            hit = true
            break
          end
        end
      end
    else
      hit = MatchQuery(q, item.label)
    end
    if hit then
      matched[#matched + 1] = item
    end
  end
  return matched
end

local function RefreshMainHeaderLabels()
  if not main or not main.headers then return end
  local cols = COLS[tab]
  local sc, asc = UI.listSort.col, UI.listSort.asc
  for i = 1, 6 do
    local col = cols[i]
    local title = col and ((i == 1 and PERIOD_HEAD[tab]) or col.title) or ""
    local arrow = (col and sc == i) and (asc and "↑" or "↓") or ""
    main.headers[i]:SetText(title ~= "" and (C.header .. L(title) .. arrow .. "|r") or "")
    if main.headerBtns and main.headerBtns[i] then
      local hb = main.headerBtns[i]
      hb:ClearAllPoints()
      hb:SetPoint("LEFT", main.headerBar, "LEFT", col and col.x or 0, 0)
      hb:SetSize(col and col.w or 0.01, ROW_H)
      hb:SetShown(col ~= nil)
    end
  end
end

function UI.SortByColumn(colIdx)
  local cols = COLS[tab]
  if not cols or not cols[colIdx] then return false end
  if UI.listSort.col == colIdx then
    UI.listSort.asc = not UI.listSort.asc
  else
    UI.listSort.col = colIdx
    UI.listSort.asc = false
  end
  page = 1
  RefreshMainHeaderLabels()
  UI.RefreshMain()
  return true
end

local function MainColValue(tName, colIdx, item)
  if not item then return 0 end
  if tName == "history" then
    local f = DS.Figures(item)
    if colIdx == 1 then return item.at or 0
    elseif colIdx == 2 then return tostring(item.name or "")
    elseif colIdx == 3 then return f and f.secs or 0
    elseif colIdx == 4 then return f and f.real or 0
    elseif colIdx == 5 then return f and f.loot or 0
    else return f and f.bosses or 0 end
  elseif tName == "summary" then
    if colIdx == 1 then return tostring(item.name or "")
    elseif colIdx == 2 then return item.count or 0
    elseif colIdx == 3 then return item.avg or 0
    elseif colIdx == 4 then return item.fastest or 0
    elseif colIdx == 5 then return DS.DisplayPerHour and DS.DisplayPerHour(item) or (item.perHour or 0)
    else return item.real or 0 end
  elseif tName == "incomes" then
    if colIdx == 1 then return item.at or 0
    elseif colIdx == 2 then return tostring(item.kind or "")
    elseif colIdx == 3 then return tostring(item.detail or "")
    else return item.amount or 0 end
  elseif tName == "expenses" then
    if colIdx == 1 then return item.at or 0
    elseif colIdx == 2 then return tostring(item.kind or "")
    elseif colIdx == 3 then return tostring(item.detail or "")
    else return math.abs(item.amount or 0) end
  elseif tName == "trades" then
    if colIdx == 1 then return item.at or 0
    elseif colIdx == 2 then return tostring(item.target or "")
    elseif colIdx == 3 then return (#(item.giveItems or {}) + #(item.takeItems or {}))
    else return (item.takeMoney or 0) - (item.giveMoney or 0) end
  elseif tName == "valuables" then
    if colIdx == 1 then return item.at or 0
    elseif colIdx == 2 then return tostring(item.name or "")
    elseif colIdx == 3 then return tostring(DS.ItemName(item.item) or "")
    elseif colIdx == 4 then return item.n or 1
    else return item.v or 0 end
  elseif tName == "auction" then
    if colIdx == 1 then return tostring(item.name or "")
    elseif colIdx == 2 then return item.soldCount or 0
    elseif colIdx == 3 then return item.craftCost or 0
    elseif colIdx == 4 then return item.soldAmount or 0
    elseif colIdx == 5 then return item.profit or 0
    else return item.pendingCost or 0 end
  elseif tName == "farms" then
    local tot = (item.coin or 0) + (item.loot or 0)
    local ph = (item.secs or 0) > 0 and (tot * 3600 / item.secs) or 0
    if colIdx == 1 then return item.at or 0
    elseif colIdx == 2 then return tostring(item.name or "")
    elseif colIdx == 3 then return item.secs or 0
    elseif colIdx == 4 then return item.coin or 0
    elseif colIdx == 5 then return tot
    else return ph end
  elseif tName == "raid" then
    if colIdx == 1 then return item.at or 0
    elseif colIdx == 2 then return tostring(item.dungeon or "")
    elseif colIdx == 3 then return tostring(item.boss or "")
    elseif colIdx == 4 then return item.secs or 0
    else return #(item.drops or {}) end
  else
    -- day / week / month
    if colIdx == 1 then return item.start or 0
    elseif colIdx == 2 then return item.count or 0
    elseif colIdx == 3 then return item.secs or 0
    elseif colIdx == 4 then return item.real or 0
    elseif colIdx == 5 then return DS.DisplayPerHour and DS.DisplayPerHour(item) or (item.perHour or 0)
    else return item.loot or 0 end
  end
end

local function ApplyMainListSort(tName, srcList, reverseDefault)
  local sc = UI.listSort.col
  if not sc then
    if not reverseDefault then return srcList end
    local rev = {}
    for i = #srcList, 1, -1 do rev[#rev + 1] = srcList[i] end
    return rev
  end
  local copy = {}
  for i = 1, #srcList do copy[i] = srcList[i] end
  local asc = UI.listSort.asc
  table.sort(copy, function(a, b)
    local va, vb = MainColValue(tName, sc, a), MainColValue(tName, sc, b)
    if type(va) ~= type(vb) then va, vb = tostring(va), tostring(vb) end
    if va == vb then return false end
    if asc then return va < vb else return va > vb end
  end)
  return copy
end

local function ApplyTab()
  UI.listSort.col, UI.listSort.asc = nil, false
  if tab == "day" or tab == "week" or tab == "month" then
    UI.lastPeriodTab = tab
  end
  local isGoals = (tab == "goals")
  if not isGoals then
    local cols = COLS[tab]
    for i = 1, 6 do
      local col = cols[i]
      local head = main.headers[i]
      if main.headerBtns and main.headerBtns[i] then
        head:ClearAllPoints()
        head:SetAllPoints(main.headerBtns[i])
        head:SetJustifyH(col and col.right and "RIGHT" or "LEFT")
      else
        ApplyColLayout(head, main.headerBar, col)
      end
      for r = 1, ROWS do
        local cell = rows[r].cells[i]
        ApplyColLayout(cell, rows[r], col)
        if not col then
          cell:SetText("")
        end
      end
    end
    RefreshMainHeaderLabels()
  end
  if main.headerBar then main.headerBar:SetShown(not isGoals) end
  if main.listRule then main.listRule:SetShown(not isGoals) end
  if main.searchBox then main.searchBox:SetShown(not isGoals) end
  if main.count then main.count:SetShown(not isGoals) end
  if main.breakdownBox and isGoals then main.breakdownBox:Hide() end
  if main.emptyState and isGoals then main.emptyState:Hide() end
  for r = 1, ROWS do
    if isGoals then rows[r]:Hide() end
  end
  if B.prev then B.prev:SetShown(not isGoals) end
  if B.next then B.next:SetShown(not isGoals) end
  if main.pageText then main.pageText:SetShown(not isGoals) end
  if B.filter and isGoals then B.filter:Hide() end
  if main.goalPanel then main.goalPanel:SetShown(isGoals) end

  local isPeriod = (tab == "day" or tab == "week" or tab == "month")
  for key, b in pairs(tabButtons) do
    SetTabButton(b, key == tab)
  end
  if B.tabPeriod then
    SetTabButton(B.tabPeriod, isPeriod)
  end
  for _, pk in ipairs({ "day", "week", "month" }) do
    if tabButtons[pk] then
      tabButtons[pk]:SetShown(isPeriod)
    end
  end
  page = 1
end

-- 收支展示聚合：大笔（>= bigCashGold 金，默认 10 金）单独列出；小额按「日期 + 类别 + 角色」分类合并统计
local function GroupCashEntries(list, isIncome)
  local thresh = math.max(1, (tonumber(DS.db and DS.db.settings and DS.db.settings.bigCashGold) or 10)) * 10000
  local labels = isIncome and DS.INCOME_LABEL or DS.EXPENSE_LABEL
  local out, buckets = {}, {}
  for _, rec in ipairs(list or {}) do
    local amt = math.abs(tonumber(rec.amount) or 0)
    if amt >= thresh then
      out[#out + 1] = rec
    else
      local dayStr = date("%Y-%m-%d", rec.at or 0)
      local kind = rec.kind or "other"
      local who = rec.char or ""
      local key = dayStr .. "|" .. kind .. "|" .. who
      local b = buckets[key]
      if not b then
        local label = (labels and labels[kind]) or (isIncome and "其他收入" or "其他花费")
        b = {
          at = rec.at or 0,
          amount = 0,
          kind = kind,
          char = rec.char,
          count = 0,
          sub = {},
          grouped = true,
          label = label,
          detail = label,
        }
        buckets[key] = b
        out[#out + 1] = b
      end
      b.amount = b.amount + (tonumber(rec.amount) or 0)
      if (rec.at or 0) > (b.at or 0) then
        b.at = rec.at
      end
      local n = math.max(1, tonumber(rec.count) or 1)
      b.count = b.count + n
      if #b.sub < 30 then
        b.sub[#b.sub + 1] = {
          text = rec.detail or b.label,
          count = n,
          amount = tonumber(rec.amount) or 0,
        }
      end
      b.detail = string.format("%s · 汇总（%d 笔）", b.label, b.count)
    end
  end
  table.sort(out, function(a, b)
    return (a.at or 0) < (b.at or 0)
  end)
  return out
end

-- 更新工具栏中央的「分类占比迷你示意图条」（直观呈现收入/花费/副本/周期构成，悬停展示完整比例明细）
local function UpdateBreakdownBar(title, items, isCountVal)
  local box = main and main.breakdownBox
  if not box then return end
  local sum = 0
  local valid = {}
  for _, it in ipairs(items or {}) do
    local v = tonumber(it.val) or 0
    if v > 0 then
      sum = sum + v
      valid[#valid + 1] = it
    end
  end
  if sum <= 0 or #valid == 0 then
    box.tip = nil
    box:Hide()
    return
  end
  table.sort(valid, function(a, b) return (a.val or 0) > (b.val or 0) end)
  for idx, it in ipairs(valid) do
    local pIdx = ((idx - 1) % #PALETTE_RGB) + 1
    it._rgb = it.rgb or PALETTE_RGB[pIdx]
    it._col = it.col or PALETTE_HEX[pIdx]
  end
  local barW = 104
  local xOff = 0
  local maxSegs = math.min(6, #valid)
  local shownSum = 0
  for idx = 1, maxSegs do
    shownSum = shownSum + (valid[idx].val or 0)
  end
  if shownSum <= 0 then shownSum = sum end
  for idx = 1, 6 do
    local seg = box.segs[idx]
    if idx <= maxSegs then
      local it = valid[idx]
      local rgb = it._rgb
      local w = (idx == maxSegs) and (barW - xOff) or math.floor(barW * (it.val / shownSum) + 0.5)
      if w < 2 then w = 2 end
      if xOff + w > barW then w = math.max(0, barW - xOff) end
      seg:ClearAllPoints()
      seg:SetPoint("LEFT", box.track, "LEFT", xOff, 0)
      seg:SetWidth(math.max(1, (w > 2 and idx < maxSegs) and (w - 1) or w))
      seg:SetColorTexture(rgb[1], rgb[2], rgb[3], 0.95)
      seg:SetShown(w > 0)
      xOff = xOff + w
    else
      seg:Hide()
    end
  end
  local top = valid[1]
  local topPct = math.floor(top.val * 100 / sum + 0.5)
  SetText(box.label, string.format("%s■|r %s %s%d%%|r", top._col, top.short or top.name or "", C.white, topPct))
  local tips = { C.gold .. (title or "构成占比") .. "|r" }
  for idx = 1, math.min(8, #valid) do
    local it = valid[idx]
    local pct = it.val * 100 / sum
    local ico = it.icon and UI.IconTag(it.icon, 12) or ""
    local valTxt = isCountVal and (tostring(it.val) .. " 次") or DS.Money(it.val)
    tips[#tips + 1] = string.format("  %s■|r %s%s：%s%s|r %s(%.1f%%)|r", it._col, ico, it.name or it.short or "项目", C.white, valTxt, C.dim, pct)
  end
  box.tip = tips
  box:Show()
end

local EMPTY_HINTS = {
  history   = "暂无副本记录 · 进本打怪后自动统计",
  summary   = "暂无副本汇总 · 完成至少一趟副本后生成",
  day       = "暂无每日记录",
  week      = "暂无每周记录",
  month     = "暂无每月记录",
  incomes   = "暂无匹配收入明细",
  expenses  = "暂无匹配花费明细",
  trades    = "暂无玩家当面交易记录",
  valuables = "暂无高价值或紫装掉落记录",
  auction   = "暂无制造 / 倒卖拍卖记录",
  farms     = "暂无野外 Farm 记录 · 野外打怪拾取自动计时",
  raid      = "暂无首领击杀与掉落记录",
}

local function RefreshList()
  if tab == "goals" then
    if UI.RefreshGoalPanel then pcall(UI.RefreshGoalPanel) end
    return
  end
  local data = DS.data
  local total
  if tab == "history" then
    local rawRuns = DS.AllRuns and DS.AllRuns(allChars) or (data.runs or {})
    local isFiltered = (UI.historyFilter ~= "all") or (DS.Trim(UI.mainQuery or "") ~= "")
    local srcForBar = isFiltered and FilterMainList("history", rawRuns) or rawRuns
    do
      local byDung = {}
      for _, r in ipairs(srcForBar) do
        local rl = math.max(0, (r.coin or 0) + (r.quest or 0) + (r.vendor or 0) - (r.repair or 0))
        if rl > 0 and r.name then
          byDung[r.name] = (byDung[r.name] or 0) + rl
        end
      end
      local barItems = {}
      for nm, val in pairs(byDung) do
        barItems[#barItems + 1] = { name = nm, short = DS.Cut(nm, 5), val = val }
      end
      UpdateBreakdownBar("各副本真实收入占比", barItems)
    end
    if isFiltered then
      local filtered = srcForBar
      total = #filtered
      page = math.max(1, math.min(page, math.ceil(total / ROWS)))
      local list = ApplyMainListSort("history", filtered, true)
      local sumReal, sumSecs = 0, 0
      for _, rec in ipairs(filtered) do
        sumReal = sumReal + (rec.coin or 0) + (rec.quest or 0) + (rec.vendor or 0) - (rec.repair or 0)
        sumSecs = sumSecs + (rec.secs or 0)
      end
      for i = 1, ROWS do
        local rec = list[(page - 1) * ROWS + i]
        rows[i].tip = nil
        if rec then
          FillHistory(rows[i], rec)
        else
          rows[i]:Hide()
        end
      end
      main.count:SetText(string.format("%d 次 · %s · %s", total, DS.Clock(sumSecs), DS.Money(sumReal, true)))
    else
      total = #rawRuns
      page = math.max(1, math.min(page, math.ceil(total / ROWS)))
      local list = ApplyMainListSort("history", rawRuns, true)
      for i = 1, ROWS do
        local rec = list[(page - 1) * ROWS + i]
        rows[i].tip = nil
        if rec then
          FillHistory(rows[i], rec)
        else
          rows[i]:Hide()
        end
      end
      local t = DS.Totals("all", time(), allChars)
      main.count:SetText(string.format("%d 次  ·  %s", total, DS.Money(t.real, true)))
    end
  elseif tab == "summary" then
    local list = ApplyMainListSort("summary", FilterMainList("summary", DS.Summary(allChars)), false)
    total = #list
    page = math.max(1, math.min(page, math.ceil(total / ROWS)))
    local maxReal = 0
    local barItems = {}
    for idx, s in ipairs(list) do
      if (s.real or 0) > maxReal then maxReal = s.real end
      if (s.real or 0) > 0 then
        local pal = PALETTE_RGB[((idx - 1) % #PALETTE_RGB) + 1]
        barItems[#barItems + 1] = { name = s.name, short = DS.Cut(s.name, 5), val = s.real, rgb = pal }
      end
    end
    UpdateBreakdownBar("各副本累计收入占比", barItems)
    for i = 1, ROWS do
      local item = list[(page - 1) * ROWS + i]
      rows[i].tip = nil
      if item then
        FillSummary(rows[i], item, maxReal)
      else
        rows[i]:Hide()
      end
    end
    local t = DS.Totals("all", time(), allChars)
    main.count:SetText(string.format("%d 个副本  ·  %s", total, DS.Money(t.real, true)))
  elseif tab == "incomes" then
    local filteredRaw = FilterMainList("incomes", DS.AllIncomes(allChars, incomeFilter))
    do
      local byK = {}
      for _, inc in ipairs(filteredRaw) do
        local k = inc.kind or "other"
        byK[k] = (byK[k] or 0) + math.max(0, inc.amount or 0)
      end
      local barItems = {}
      for k, val in pairs(byK) do
        local st = INCOME_STYLE[k] or INCOME_STYLE.other
        barItems[#barItems + 1] = { name = DS.INCOME_LABEL[k] or st.short, short = st.short, val = val, rgb = st.rgb, col = st.col, icon = st.icon }
      end
      UpdateBreakdownBar("收入来源构成占比", barItems)
    end
    local rawList = GroupCashEntries(filteredRaw, true)
    local sum, maxAmt = 0, 0
    for _, inc in ipairs(rawList) do
      local amt = inc.amount or 0
      sum = sum + amt
      if amt > maxAmt then maxAmt = amt end
    end
    local list = ApplyMainListSort("incomes", rawList, true)
    total = #list
    page = math.max(1, math.min(page, math.ceil(total / ROWS)))
    for i = 1, ROWS do
      local item = list[(page - 1) * ROWS + i]
      rows[i].tip, rows[i].record, rows[i].recordKind = nil, nil, nil
      if item then
        FillIncome(rows[i], item, maxAmt)
      else
        rows[i]:Hide()
      end
    end
    main.count:SetText(string.format("%d 项  ·  %s+%s|r", total, C.green, DS.Money(sum)))
  elseif tab == "expenses" then
    local filteredRaw = FilterMainList("expenses", DS.AllExpenses(allChars, expenseFilter))
    do
      local byK = {}
      for _, ex in ipairs(filteredRaw) do
        local k = ex.kind or "other"
        byK[k] = (byK[k] or 0) + math.max(0, ex.amount or 0)
      end
      local barItems = {}
      for k, val in pairs(byK) do
        local st = EXPENSE_STYLE[k] or EXPENSE_STYLE.other
        barItems[#barItems + 1] = { name = DS.EXPENSE_LABEL[k] or st.short, short = st.short, val = val, rgb = st.rgb, col = st.col, icon = st.icon }
      end
      UpdateBreakdownBar("花费去向构成占比", barItems)
    end
    local rawList = GroupCashEntries(filteredRaw, false)
    local sum, maxAmt = 0, 0
    for _, ex in ipairs(rawList) do
      local amt = ex.amount or 0
      sum = sum + amt
      if amt > maxAmt then maxAmt = amt end
    end
    local list = ApplyMainListSort("expenses", rawList, true)
    total = #list
    page = math.max(1, math.min(page, math.ceil(total / ROWS)))
    for i = 1, ROWS do
      local item = list[(page - 1) * ROWS + i]
      rows[i].tip, rows[i].record, rows[i].recordKind = nil, nil, nil
      if item then
        FillExpense(rows[i], item, maxAmt)
      else
        rows[i]:Hide()
      end
    end
    main.count:SetText(string.format("%d 项  ·  %s-%s|r", total, C.red, DS.Money(sum)))
  elseif tab == "trades" then
    local rawList = FilterMainList("trades", DS.AllTrades(allChars))
    local sumNet, maxAmt, sumIn, sumOut = 0, 0, 0, 0
    for _, tr in ipairs(rawList) do
      sumIn = sumIn + (tr.takeMoney or 0)
      sumOut = sumOut + (tr.giveMoney or 0)
      local net = (tr.takeMoney or 0) - (tr.giveMoney or 0)
      sumNet = sumNet + net
      local a = math.abs(net)
      if a > maxAmt then maxAmt = a end
    end
    UpdateBreakdownBar("玩家交易收支结构", {
      { name = "收到金币", short = "收到", val = sumIn, rgb = { 0.24, 0.84, 0.44 }, col = C.green },
      { name = "给出金币", short = "付出", val = sumOut, rgb = { 0.92, 0.34, 0.36 }, col = C.red },
    })
    local list = ApplyMainListSort("trades", rawList, false)
    total = #list
    page = math.max(1, math.min(page, math.ceil(total / ROWS)))
    for i = 1, ROWS do
      local item = list[(page - 1) * ROWS + i]
      rows[i].tip, rows[i].record, rows[i].recordKind = nil, nil, nil
      if item then
        FillTrade(rows[i], item, maxAmt)
      else
        rows[i]:Hide()
      end
    end
    main.count:SetText(string.format("%d 笔  ·  净 %s", total, DS.Money(sumNet, true)))
  elseif tab == "valuables" then
    local rawList = FilterMainList("valuables", DS.AllValuables and DS.AllValuables(allChars) or (data.valuables or {}))
    local sum, paidSum, maxVal = 0, 0, 0
    local bySrc = {}
    for _, v in ipairs(rawList) do
      local paid = tonumber(v.paid) or 0
      if paid > 0 then
        paidSum = paidSum + paid
        if paid > maxVal then maxVal = paid end
      else
        local vv = v.v or 0
        sum = sum + vv
        if vv > maxVal then maxVal = vv end
        local src = v.name or "其他"
        bySrc[src] = (bySrc[src] or 0) + vv
      end
    end
    local barItems = {}
    for nm, val in pairs(bySrc) do
      barItems[#barItems + 1] = { name = nm, short = DS.Cut(nm, 5), val = val }
    end
    UpdateBreakdownBar("高价值掉落来源占比", barItems)
    local list = ApplyMainListSort("valuables", rawList, true)
    total = #list
    page = math.max(1, math.min(page, math.ceil(total / ROWS)))
    for i = 1, ROWS do
      local item = list[(page - 1) * ROWS + i]
      rows[i].tip, rows[i].record, rows[i].recordKind = nil, nil, nil
      if item then
        FillValuables(rows[i], item, maxVal)
      else
        rows[i]:Hide()
      end
    end
    if paidSum > 0 then
      main.count:SetText(string.format("%d件 · 参考 %s · 支出 %s-%s|r", total, DS.Money(sum), C.red, DS.Money(paidSum)))
    else
      main.count:SetText(string.format("%d 件  ·  参考 %s", total, DS.Money(sum)))
    end
  elseif tab == "auction" then
    local sortBy = (DS.db and DS.db.settings and DS.db.settings.auctionSort) or "amount"
    local st = DS.AuctionTradeStats("all", time(), allChars, sortBy)
    local list = ApplyMainListSort("auction", FilterMainList("auction", st.byItem or {}), false)
    total = #list
    page = math.max(1, math.min(page, math.ceil(total / ROWS)))
    local maxProfit, sumCost, sumPosProfit = 0, 0, 0
    for _, it in ipairs(list) do
      local ap = math.abs(it.profit or 0)
      if ap > maxProfit then maxProfit = ap end
      sumCost = sumCost + math.max(0, it.craftCost or 0)
      if (it.profit or 0) > 0 then sumPosProfit = sumPosProfit + it.profit end
    end
    UpdateBreakdownBar("制造与倒卖收益结构", {
      { name = "净赚利润", short = "净利", val = sumPosProfit, rgb = { 0.24, 0.84, 0.44 }, col = C.green },
      { name = "投入成本", short = "成本", val = sumCost, rgb = { 0.36, 0.72, 0.96 }, col = C.blue },
    })
    for i = 1, ROWS do
      local item = list[(page - 1) * ROWS + i]
      rows[i].tip, rows[i].record, rows[i].recordKind = nil, nil, nil
      if item then
        FillAuctionItem(rows[i], item, maxProfit)
      else
        rows[i]:Hide()
      end
    end
    main.count:SetText(string.format("%s %s · 待售 %d件", st.craftProfit >= 0 and "净盈" or "净亏", DS.Money(math.abs(st.craftProfit)), st.pendingCount))
  elseif tab == "farms" then
    local rawList = FilterMainList("farms", DS.AllFarms and DS.AllFarms(allChars) or ((DS.data and DS.data.farms) or {}))
    local sumVal, maxVal, sumCoin, sumLoot = 0, 0, 0, 0
    for _, f in ipairs(rawList) do
      sumCoin = sumCoin + (f.coin or 0)
      sumLoot = sumLoot + (f.loot or 0)
      local v = (f.coin or 0) + (f.loot or 0)
      sumVal = sumVal + v
      if v > maxVal then maxVal = v end
    end
    UpdateBreakdownBar("野外收益构成", {
      { name = "直接金币", short = "金币", val = sumCoin, rgb = { 0.95, 0.78, 0.25 }, col = C.gold },
      { name = "物品参考", short = "物品", val = sumLoot, rgb = { 0.24, 0.84, 0.44 }, col = C.green },
    })
    local list = ApplyMainListSort("farms", rawList, true)
    total = #list
    page = math.max(1, math.min(page, math.ceil(total / ROWS)))
    for i = 1, ROWS do
      local item = list[(page - 1) * ROWS + i]
      rows[i].tip, rows[i].record, rows[i].recordKind = nil, nil, nil
      if item then
        FillFarm(rows[i], item, maxVal)
      else
        rows[i]:Hide()
      end
    end
    main.count:SetText(string.format("%d 次  ·  合计 %s", total, DS.Money(sumVal)))
  elseif tab == "raid" then
    local rawList = DS.BossKillList(allChars)
    rawList = FilterMainList("raid", rawList)
    local maxSecs, dropSum = 0, 0
    local byDung = {}
    for _, it in ipairs(rawList) do
      if (it.secs or 0) > maxSecs then maxSecs = it.secs end
      dropSum = dropSum + #(it.drops or {})
      local dn = it.dungeon or "副本"
      byDung[dn] = (byDung[dn] or 0) + 1
    end
    local barItems = {}
    for nm, cnt in pairs(byDung) do
      barItems[#barItems + 1] = { name = nm, short = DS.Cut(nm, 5), val = cnt }
    end
    UpdateBreakdownBar("首领击杀副本分布", barItems, true)
    local list = ApplyMainListSort("raid", rawList, false)
    total = #list
    page = math.max(1, math.min(page, math.ceil(total / ROWS)))
    for i = 1, ROWS do
      local item = list[(page - 1) * ROWS + i]
      rows[i].tip, rows[i].record, rows[i].recordKind = nil, nil, nil
      if item then
        FillRaidLoot(rows[i], item, maxSecs)
      else
        rows[i]:Hide()
      end
    end
    main.count:SetText(string.format("%d 次击杀 · %d 件掉落", total, dropSum))
  else
    local rawList = FilterMainList(tab, DS.Periods(tab, time(), allChars))
    local sumReal, maxReal, sumInc, sumExp = 0, 0, 0, 0
    for _, r in ipairs(rawList) do
      local incV = r.hasLedger and (r.ledgerIncome or 0) or math.max(0, r.real or 0)
      local expV = r.hasLedger and (r.ledgerExpense or 0) or 0
      local netV = r.hasLedger and (r.ledgerNet or 0) or (r.real or 0)
      sumInc = sumInc + incV
      sumExp = sumExp + expV
      sumReal = sumReal + netV
      if incV > maxReal then maxReal = incV end
    end
    UpdateBreakdownBar("周期总收支对比", {
      { name = "累计收入", short = "收入", val = sumInc, rgb = { 0.24, 0.84, 0.44 }, col = C.green },
      { name = "累计支出", short = "支出", val = sumExp, rgb = { 0.92, 0.34, 0.36 }, col = C.red },
    })
    local list = ApplyMainListSort(tab, rawList, false)
    total = #list
    page = math.max(1, math.min(page, math.ceil(total / ROWS)))
    for i = 1, ROWS do
      local item = list[(page - 1) * ROWS + i]
      rows[i].tip, rows[i].record, rows[i].recordKind = nil, nil, nil
      if item then
        FillPeriod(rows[i], item, tab, maxReal)
      else
        rows[i]:Hide()
      end
    end
    local unit = tab == "day" and "天" or (tab == "week" and "周" or "月")
    main.count:SetText(string.format("%d %s  ·  净 %s", total, unit, DS.Money(sumReal, true)))
  end
  if main.emptyState then
    if total == 0 then
      local q = DS.Trim(UI.mainQuery or "")
      local msg = (q ~= "") and string.format("未找到包含「%s」的记录", DS.Cut(q, 12)) or (EMPTY_HINTS[tab] or "暂无记录")
      main.emptyState:SetText(UI.IconTag("Interface\\Icons\\INV_Misc_PocketWatch_01", 14) .. C.dim .. L(msg) .. "|r")
      main.emptyState:Show()
    else
      main.emptyState:Hide()
    end
  end
  local totalPages = math.max(1, math.ceil(total / ROWS))
  main.pageText:SetText(string.format("%d / %d", page, totalPages))
  if B.prev and B.prev.SetEnabled then
    pcall(B.prev.SetEnabled, B.prev, page > 1)
  end
  if B.next and B.next.SetEnabled then
    pcall(B.next.SetEnabled, B.next, page < totalPages)
  end
end

-- ---------------------------------------------------------------------------
-- 主窗口：顶部状态区和爆本计时
-- ---------------------------------------------------------------------------

-- 顶部那一块：正在计时的，或者上一次的
local function RefreshTop(run)
  local now = time()
  local s = DS.db.settings
  -- 右边的大字是真实收入（拾取 + 任务 + 卖店 + 修理），下面一行直显每小时效率、拾取参考与首领数
  local function Info(f, bosses)
    local parts = {}
    local dispPh = DS.DisplayPerHour and DS.DisplayPerHour(f) or (f.perHour or 0)
    if (f.secs or 0) >= 60 and dispPh > 0 then
      parts[#parts + 1] = C.gold .. DS.Gold(dispPh) .. "/h|r"
    end
    if (f.loot or 0) > 0 then
      parts[#parts + 1] = C.grey .. "参考 " .. DS.MoneyIcon(f.loot, false, 10) .. "|r"
    elseif (f.coin or 0) > 0 then
      parts[#parts + 1] = C.grey .. "拾取 " .. DS.MoneyIcon(f.coin or 0, false, 10) .. "|r"
    end
    parts[#parts + 1] = string.format("|TInterface\\TargetingFrame\\UI-TargetingFrame-Skull:12:12:0:0|t %s%d|r", C.gold, bosses or 0)
    return table.concat(parts, "  ")
  end
  if run then
    local f = DS.Figures(run, DS.Elapsed(run))
    main.topName:SetText(DS.Cut(UI.IconTag("Interface\\Icons\\INV_Misc_Map_01", 13) .. DS.RunTitle(run) .. (run.entries > 1 and string.format(" · #%d", run.entries) or ""), FitChars(main.topName:GetWidth(), FS_SECTION)))
    local waiting = (not run.inside) and run.outsideSince and math.max(0, s.finalize - (now - run.outsideSince)) or nil
    if run.inside then
      main.topState:SetText(C.green .. "● 计时中 >|r")
    elseif run.corpseRun then
      main.topState:SetText(C.orange .. "● 跑尸中 >|r")
    else
      main.topState:SetText(C.orange .. string.format("● %ds结算 >|r", waiting or 0))
    end
    if main.topAccent then
      if run.inside then
        main.topAccent:SetColorTexture(0.22, 0.86, 0.42, 0.95)
      else
        main.topAccent:SetColorTexture(1.00, 0.62, 0.14, 0.95)
      end
    end
    if main.topTopBar then
      if run.inside then
        main.topTopBar:SetColorTexture(0.22, 0.86, 0.42, 0.85)
      else
        main.topTopBar:SetColorTexture(1.00, 0.62, 0.14, 0.85)
      end
    end
    main.topTime:SetText(C.gold .. DS.Clock(f.secs) .. "|r")
    main.topCoin:SetText(CoinText(f.real))
    main.topInfo:SetText(Info(f, run.bosses))
    if main.topCard then
      main.topCard.tip = {
        C.gold .. DS.RunTitle(run) .. "|r " .. C.green .. "（进行中）|r",
        string.format("用时 %s  ·  收入 %s+%s|r  ·  参考 %s+%s|r", DS.Clock(f.secs), C.green, DS.Money(f.real), C.gold, DS.Money(f.loot or 0)),
        string.format("预估效率 %s/h  ·  保底 %s/h  ·  首领 %d",
          (f.secs or 0) >= 60 and DS.Gold(DS.DisplayPerHour and DS.DisplayPerHour(f) or f.perHour) or "--",
          (f.secs or 0) >= 60 and DS.Gold(f.perHour or 0) or "--",
          run.bosses or 0),
        C.dim .. "点击查看本次副本收支、掉落与首领明细|r",
      }
    end
  else
    local rec = DS.last or DS.data.runs[#DS.data.runs]
    if rec then
      local f = DS.Figures(rec)
      main.topName:SetText(DS.Cut(UI.IconTag("Interface\\Icons\\INV_Misc_Map_01", 13) .. DS.RunTitle(rec) .. " " .. C.dim .. date("%H:%M", rec.at) .. "|r", FitChars(main.topName:GetWidth(), FS_BODY)))
      main.topState:SetText(C.blue .. "● 已结束 >|r")
      if main.topAccent then
        main.topAccent:SetColorTexture(0.42, 0.72, 0.98, 0.85)
      end
      if main.topTopBar then
        main.topTopBar:SetColorTexture(0.42, 0.72, 0.98, 0.75)
      end
      main.topTime:SetText(C.gold .. DS.Clock(rec.secs) .. "|r")
      main.topCoin:SetText(CoinText(f.real))
      main.topInfo:SetText(Info(f, rec.bosses))
      if main.topCard then
        main.topCard.tip = {
          C.gold .. DS.RunTitle(rec) .. "|r " .. C.dim .. date("%m-%d %H:%M", rec.at) .. "|r",
          string.format("用时 %s  ·  收入 %s+%s|r  ·  参考 %s+%s|r", DS.Clock(rec.secs), C.green, DS.Money(f.real), C.gold, DS.Money(f.loot or 0)),
          string.format("预估效率 %s/h  ·  保底 %s/h  ·  首领 %d",
            (rec.secs or 0) >= 60 and DS.Gold(DS.DisplayPerHour and DS.DisplayPerHour(f) or f.perHour) or "--",
            (rec.secs or 0) >= 60 and DS.Gold(f.perHour or 0) or "--",
            rec.bosses or 0),
          C.dim .. "点击查看该趟收支、掉落与首领明细|r",
        }
      end
    else
      main.topName:SetText(UI.IconTag("Interface\\Icons\\INV_Misc_Map_01", 13) .. C.grey .. "暂无副本记录|r")
      main.topState:SetText(C.dim .. "待机|r")
      if main.topAccent then
        main.topAccent:SetColorTexture(0.40, 0.44, 0.52, 0.55)
      end
      if main.topTopBar then
        main.topTopBar:SetColorTexture(0.36, 0.42, 0.54, 0.50)
      end
      main.topTime:SetText(C.dim .. "--:--|r")
      main.topCoin:SetText("")
      main.topInfo:SetText(C.dim .. "进本自动开始计时|r")
      if main.topCard then
        main.topCard.tip = { "进本自动开始计时，完成后可点击查看收支与掉落" }
      end
    end
  end
end

-- 爆本计时那几行：副本 / 倒计时 / 几点能进
local function RefreshLock()
  local list = DS.LockList()
  local now = time()
  local s = DS.db.settings
  local gAll = s.lockGlobal and DS.GlobalLockStatus(now) or nil
  if gAll and #list == 0 then
    list = { gAll }
  end
  -- 表头：全本共享模式下三列的含义不同
  if main.lockHead then
    if gAll then
      main.lockHead[1]:SetText(C.header .. "名额 / 副本|r")
      main.lockHead[2]:SetText(C.header .. "状态|r")
      main.lockHead[3]:SetText(C.header .. "释放时间|r")
    else
      main.lockHead[1]:SetText(C.header .. "副本|r")
      main.lockHead[2]:SetText(C.header .. "倒计时|r")
      main.lockHead[3]:SetText(C.header .. "几点能进|r")
    end
  end
  -- 名额可视化冷却胶囊槽（每个名额独立底槽 + 实时冷却进度填充）
  local sb = main.slotBar
  if sb then
    if gAll then
      local limit = math.min(5, math.max(1, gAll.limit or 2))
      local slots = gAll.activeSlots or {}
      local pillW = limit <= 2 and 44 or (limit == 3 and 32 or 24)
      local pillGap = 5
      local winSec = math.max(60, (tonumber(s.window) or 60) * 60)
      for i = 1, 5 do
        local trk = sb.tracks and sb.tracks[i]
        local trkBg = sb.trackBgs and sb.trackBgs[i]
        local p = sb.pips[i]
        local cap = sb.caps and sb.caps[i]
        if i <= limit then
          local xOff = (i - 1) * (pillW + pillGap)
          if trk then
            trk:ClearAllPoints()
            trk:SetPoint("LEFT", sb, "LEFT", xOff, 0)
            trk:SetSize(pillW, 12)
            trk:Show()
          end
          local innerW = pillW - 2
          local slot = slots[i]
          if gAll.serverBlocked and not slot then
            -- 服务器已明确拒本但本地记录未凑满（如存在其他设备/旧进度）：统一标红表示已满受限，不再亮绿格误导
            if trkBg then trkBg:SetColorTexture(0.28, 0.12, 0.14, 0.90) end
            p:SetSize(innerW, 8)
            p:SetColorTexture(0.92, 0.34, 0.34, 0.92)
            if cap then cap:Hide() end
          elseif not slot then
            if trkBg then trkBg:SetColorTexture(0.10, 0.24, 0.16, 0.85) end
            p:SetSize(innerW, 8)
            p:SetColorTexture(0.24, 0.84, 0.44, 0.95)
            if cap then cap:Hide() end
          elseif slot.inside then
            if trkBg then trkBg:SetColorTexture(0.28, 0.22, 0.08, 0.85) end
            p:SetSize(innerW, 8)
            p:SetColorTexture(0.96, 0.76, 0.20, 0.95)
            if cap then cap:Hide() end
          else
            if trkBg then trkBg:SetColorTexture(0.26, 0.12, 0.14, 0.88) end
            local rem = math.max(0, (slot.expiresAt or now) - now)
            local ratio = math.max(0.08, math.min(1, rem / winSec))
            local fw = math.max(4, math.floor(innerW * ratio + 0.5))
            if fw >= innerW - 2 then fw = innerW end
            p:SetSize(fw, 8)
            p:SetColorTexture(0.92, 0.34, 0.34, 0.95)
            if cap then
              if fw < innerW then
                cap:ClearAllPoints()
                cap:SetPoint("LEFT", p, "RIGHT", 0, 0)
                cap:SetSize(2, 8)
                cap:SetColorTexture(1.0, 0.68, 0.68, 0.95)
                cap:Show()
              else
                cap:Hide()
              end
            end
          end
          p:Show()
        else
          if trk then trk:Hide() end
          if cap then cap:Hide() end
          p:Hide()
        end
      end
      local barTotalW = limit * pillW + (limit - 1) * pillGap
      sb.text:ClearAllPoints()
      sb.text:SetPoint("LEFT", sb, "LEFT", barTotalW + 8, 0)
      sb.text:SetWidth(math.max(120, 412 - barTotalW - 8))
      local remain = math.max(0, (gAll.limit or 2) - (gAll.used or 0))
      local msg
      if gAll.serverBlocked and gAll.nextAt then
        msg = string.format("%s● 受限|r %s· %s (%s)|r", C.red, C.grey, DS.Clock(math.max(0, gAll.nextAt - now)), date("%H:%M", gAll.nextAt))
      elseif gAll.blocked and gAll.nextAt then
        msg = string.format("%s● 已爆本|r %s· %s (%s)|r", C.red, C.grey, DS.Clock(math.max(0, gAll.nextAt - now)), date("%H:%M", gAll.nextAt))
      elseif gAll.blocked then
        msg = string.format("%s● 已满|r %s· %s后%d分释放|r", C.red, C.grey, s.lockByLeave and "出本" or "进本", s.window)
      elseif remain == 1 and (gAll.limit or 2) > 1 then
        msg = string.format("%s● 可进 1 次|r", C.orange)
      else
        msg = string.format("%s● 可进 %d 次|r", C.green, remain)
      end
      sb.text:SetText(msg)
      sb.tip = EntryTips(gAll, s)
      sb:Show()
    else
      sb.tip = nil
      sb:Hide()
    end
  end
  -- 统计每个副本+角色的活跃槽位数，>=2 时显示「合并」按钮
  local slotGroupCount = {}
  for _, st in ipairs(list) do
    if st and st.slotRow then
      local gk = tostring(st.charKey or "") .. "::" .. tostring(st.group or "")
      slotGroupCount[gk] = (slotGroupCount[gk] or 0) + 1
    end
  end
  local function LeftMinsStr(targetAt)
    if not targetAt then return "" end
    local mins = math.max(1, math.ceil(math.max(0, targetAt - now) / 60))
    return string.format("%s (%d分)", date("%H:%M", targetAt), mins)
  end
  for i = 1, LOCK_ROWS do
    local line = main.lock[i]
    line.tip = nil
    line.status = nil
    line.accent:Hide()
    if line.progBar then line.progBar:Hide() end
    if line.mergeBtn then line.mergeBtn:Hide() end
    if line.delBtn then line.delBtn:Hide() end
    local status = list[i]
    if i == LOCK_ROWS and #list > LOCK_ROWS then
      line.name:SetText(C.grey .. string.format("… 另有 %d 个冷却记录", #list - LOCK_ROWS + 1))
      line.left:SetText("")
      line.at:SetText("")
      line.tip = { "输入 /chgs cd 查看完整列表" }
    elseif status then
      line.status = status
      line.tip = EntryTips(status, s)
      if status.globalMode then
        line.accent:SetColorTexture(status.blocked and 0.92 or 0.24, status.blocked and 0.32 or 0.84, status.blocked and 0.34 or 0.44, 0.95)
        line.accent:Show()
        if line.progBar then
          local lim = math.max(1, status.limit or 2)
          local ratio = (status.used or 0) > 0 and math.max(0.04, math.min(1, (status.used or 0) / lim)) or 1
          line.progBar:SetWidth(math.max(6, math.floor(638 * ratio)))
          if status.blocked then
            line.progBar:SetColorTexture(0.90, 0.28, 0.28, 0.16)
          elseif (status.used or 0) > 0 then
            line.progBar:SetColorTexture(0.95, 0.75, 0.20, 0.12)
          else
            line.progBar:SetColorTexture(0.22, 0.78, 0.38, 0.10)
          end
          line.progBar:Show()
        end
        if (status.used or 0) == 0 and not status.blocked then
          SetText(line.name, C.green .. "●|r 全本共享 (0/" .. tostring(status.limit or 2) .. ")")
          line.left:SetText(C.green .. string.format("空闲 · 可进 %d 次|r", status.limit or 2))
          line.at:SetText(C.dim .. "随时可进|r")
        else
          local dot = status.blocked and (C.red .. "●|r ") or (C.orange .. "●|r ")
          if status.serverBlocked then
            SetText(line.name, dot .. string.format("全本共享 (受限 · %d/%d)", status.limit or 2, status.limit or 2))
          else
            SetText(line.name, dot .. string.format("全本共享 (%d/%d)", status.used or 0, status.limit or 2))
          end
          if status.blocked and status.nextAt then
            line.left:SetText(C.red .. DS.Clock(math.max(0, status.nextAt - now)) .. "|r")
            line.at:SetText(C.grey .. LeftMinsStr(status.nextAt) .. "|r")
          else
            local remain = math.max(0, (status.limit or 2) - (status.used or 0))
            line.left:SetText(C.green .. string.format("可进 %d 次|r", remain))
            if status.nextAt then
              line.at:SetText(C.grey .. LeftMinsStr(status.nextAt) .. "|r")
            else
              line.at:SetText(C.gold .. "进行中|r")
            end
          end
        end
      elseif status.slotRow then
        local charTag = (status.char and status.char ~= "") and (" · " .. status.char) or ""
        local ico = status.inside and UI.IconTag("Interface\\Icons\\INV_Misc_Map_01", 12) or UI.IconTag("Interface\\Icons\\INV_Misc_Key_14", 12)
        SetText(line.name, "  " .. ico .. C.white .. (status.group or "?") .. "|r" .. C.dim .. charTag .. "|r")
        local gk = tostring(status.charKey or "") .. "::" .. tostring(status.group or "")
        if line.mergeBtn then
          line.mergeBtn:SetShown((slotGroupCount[gk] or 0) >= 2)
        end
        if line.delBtn then
          line.delBtn:Show()
        end
        if status.inside and s.lockByLeave then
          line.left:SetText(C.gold .. date("%H:%M", status.at) .. " 进本|r")
          line.at:SetText(C.gold .. "本内进行中|r")
          if line.progBar then
            line.progBar:SetWidth(528)
            line.progBar:SetColorTexture(0.95, 0.75, 0.20, 0.14)
            line.progBar:Show()
          end
        else
          local rem = math.max(0, (status.expiresAt or now) - now)
          local winSec = math.max(60, (tonumber(s.window) or 60) * 60)
          if status.leftAt then
            line.left:SetText(C.grey .. string.format("%s→%s|r", date("%H:%M", status.at), date("%H:%M", status.leftAt)))
          else
            line.left:SetText(C.gold .. date("%H:%M", status.at) .. " 进本|r")
          end
          line.at:SetText(C.orange .. LeftMinsStr(status.expiresAt) .. "|r")
          if line.progBar then
            local ratio = math.max(0.03, math.min(1, rem / winSec))
            line.progBar:SetWidth(math.max(6, math.floor(528 * ratio)))
            line.progBar:SetColorTexture(0.90, 0.32, 0.32, 0.15)
            line.progBar:Show()
          end
        end
      else
        SetText(line.name, UI.IconTag("Interface\\Icons\\INV_Misc_Key_14", 12) .. (status.group or ""))
        if status.blocked and status.nextAt then
          line.left:SetText(C.red .. DS.Clock(math.max(0, status.nextAt - now)) .. "|r")
          line.at:SetText(C.grey .. LeftMinsStr(status.nextAt) .. "|r")
        elseif status.nextAt then
          line.left:SetText(C.green .. "● 可进|r")
          line.at:SetText(C.grey .. LeftMinsStr(status.nextAt) .. "|r")
        else
          line.left:SetText(C.green .. "● 可进|r")
          line.at:SetText("")
        end
      end
    elseif i == 1 and #list == 0 then
      line.name:SetText(C.green .. "●|r " .. C.grey .. "暂无占用名额，随时可进|r")
      line.left:SetText("")
      line.at:SetText("")
    else
      line.name:SetText("")
      line.left:SetText("")
      line.at:SetText("")
    end
  end
  -- 最近 24 小时内发生过爆本时才提示，避免陈旧记录长期占位
  local last = DS.data.blocked[#DS.data.blocked]
  if last and (now - (last.at or 0)) < 86400 then
    main.blocked:SetText(string.format("%s最近爆本 %s %s|r", C.orange, date("%H:%M", last.at), last.where or ""))
    main.blocked:Show()
  else
    main.blocked:Hide()
  end
end

-- 战报导出弹窗：默认展示「海报级可视化分享卡片」（截图即发群/发帖），一键切换「纯文本」复制文字
local exportViewMode = "poster" -- poster | text

local function BuildPosterRows(map, orderKeys, labelTbl, styleTbl)
  local rows, total = {}, 0
  for _, k in ipairs(orderKeys) do
    local amt = tonumber(map and map[k]) or 0
    if amt > 0 then
      total = total + amt
      local st = styleTbl and styleTbl[k] or nil
      local fb = styleTbl and styleTbl.other or nil
      rows[#rows + 1] = {
        key = k,
        amt = amt,
        label = (st and st.short) or (labelTbl and labelTbl[k]) or k,
        icon = (st and st.icon) or (fb and fb.icon) or nil,
        rgb = (st and st.rgb) or (fb and fb.rgb) or { 0.45, 0.72, 0.96 },
        col = (st and st.col) or (fb and fb.col) or C.blue,
      }
    end
  end
  table.sort(rows, function(a, b) return a.amt > b.amt end)
  return rows, total
end

-- 海报紧凑副标数字格式化：舍弃铜币，≥10金取整，1~10金留1位小数，<1金写银，防止卡片截断
local function PosterShortNum(copper, showPlus)
  copper = tonumber(copper) or 0
  local isNeg = copper < 0
  local absC = math.abs(copper)
  local sign = ""
  if isNeg then
    sign = "-"
  elseif showPlus and absC >= 50 then
    sign = "+"
  end
  local g = absC / 10000
  if g >= 10 then
    return string.format("%s%d", sign, math.floor(g + 0.5))
  elseif g >= 1 then
    local val = math.floor(g * 10 + 0.5) / 10
    if val >= 10 or math.abs(val - math.floor(val)) < 0.01 then
      return string.format("%s%d", sign, math.floor(val + 0.5))
    end
    return string.format("%s%.1f", sign, val)
  end
  local s = math.floor((absC + 50) / 100)
  if s == 0 then return "0" end
  return string.format("%s%d银", sign, s)
end

local function RefreshExportPoster(rd)
  local pf = exportFrame and exportFrame.poster
  if not pf or not rd then return end
  local bd, curRun, ah, fm = rd.bd, rd.run, rd.ah, rd.farm
  pf.title:SetText(C.gold .. string.format("%s收支战报 · %s|r", rd.scopeLabel, rd.periodKey) .. "|r")
  pf.sub:SetText(C.grey .. rd.who .. "|r")
  if pf.badge then
    pf.badge:SetText(C.gold .. "CHGoldStats v" .. tostring(DS.VERSION or "2.6.1") .. "|r")
  end

  -- 1. 净盈余卡片（宽 218，内宽 202，完整展示日常/拍卖/交易三项无截断）
  local net = bd.net or 0
  if pf.kpiNetTop then
    pf.kpiNetTop:SetColorTexture(net >= 0 and 0.24 or 0.92, net >= 0 and 0.84 or 0.34, net >= 0 and 0.44 or 0.36, 0.95)
  end
  pf.kpiNetVal:SetText((net >= 0 and C.green or C.red) .. DS.MoneyIcon(net, true, 12) .. "|r")
  local hasAhTurn = (bd.ahIn or 0) > 0 or (bd.ahOut or 0) > 0
  local hasTrTurn = (bd.tradeIn or 0) > 0 or (bd.tradeOut or 0) > 0
  if hasAhTurn and hasTrTurn then
    pf.kpiNetSub:SetText(string.format("%s日常%s · 拍%s · 交%s|r",
      C.dim, PosterShortNum(bd.dailyNet or 0, false), PosterShortNum(bd.ahNet or 0, false), PosterShortNum(bd.tradeNet or 0, false)))
  elseif hasAhTurn then
    pf.kpiNetSub:SetText(string.format("%s日常 %s金 · 拍卖 %s金|r",
      C.dim, PosterShortNum(bd.dailyNet or 0, true), PosterShortNum(bd.ahNet or 0, true)))
  elseif hasTrTurn then
    pf.kpiNetSub:SetText(string.format("%s日常 %s金 · 交易 %s金|r",
      C.dim, PosterShortNum(bd.dailyNet or 0, true), PosterShortNum(bd.tradeNet or 0, true)))
  else
    pf.kpiNetSub:SetText(string.format("%s收入 +%s · 花费 -%s|r",
      C.dim, PosterShortNum(bd.dailyIn or 0, false), PosterShortNum(bd.dailyOut or 0, false)))
  end

  -- 2. 副本战绩卡片（宽 188，内宽 172）
  if curRun and curRun.count > 0 then
    pf.kpiRunVal:SetText(C.gold .. tostring(curRun.count) .. "|r" .. C.white .. " 次|r")
    local eff = (curRun.rateSecs and curRun.rateSecs > 0) and (DS.Gold(curRun.perHour) .. "/h") or "--"
    pf.kpiRunSub:SetText(string.format("%s用时 %s · %s%s|r", C.dim, DS.Clock(curRun.secs or 0), C.gold, eff))
  else
    pf.kpiRunVal:SetText(C.dim .. "0 次|r")
    pf.kpiRunSub:SetText(C.dim .. rd.scopeLabel .. "暂无副本记录|r")
  end

  -- 3. 野外 Farm / 总资产卡片（宽 178，内宽 162）
  if fm and fm.count > 0 then
    pf.kpiFarmLabel:SetText(UI.IconTag("Interface\\Icons\\INV_Misc_Herb_07", 12) .. C.header .. "野外 Farm|r")
    pf.kpiFarmVal:SetText(C.green .. tostring(fm.count) .. "|r" .. C.white .. " 次|r")
    pf.kpiFarmSub:SetText(string.format("%s金%s · 参考%s金|r", C.dim, PosterShortNum(fm.coin or 0, true), PosterShortNum(fm.loot or 0, false)))
  else
    pf.kpiFarmLabel:SetText(UI.IconTag("Interface\\Icons\\INV_Misc_Bag_10", 12) .. C.header .. (rd.allChars and "全号总资产" or "当前总资产") .. "|r")
    pf.kpiFarmVal:SetText(C.gold .. DS.MoneyIcon(rd.totalAssets or 0, false, 11) .. "|r")
    pf.kpiFarmSub:SetText(C.dim .. "现金+银行+背包+邮箱|r")
  end

  -- 4. 日常收入横向进度条
  local incRows, incSum = BuildPosterRows(bd.incByKind, { "vendor", "quest", "loot", "mail" }, DS.INCOME_LABEL, INCOME_STYLE)
  pf.incTitle:SetText(UI.IconTag("Interface\\Icons\\INV_Misc_Coin_02", 12) .. C.header .. "日常收入|r  " .. C.green .. "+" .. DS.Money(bd.dailyIn or 0) .. "|r")
  local incMax = incRows[1] and incRows[1].amt or 1
  for i = 1, 4 do
    local r = pf.incRows[i]
    local it = incRows[i]
    if it then
      local pct = incSum > 0 and math.floor(it.amt * 100 / incSum + 0.5) or 0
      local w = math.max(4, math.floor(106 * (it.amt / incMax) + 0.5))
      r.name:SetText((it.icon and UI.IconTag(it.icon, 11) or "") .. C.white .. it.label .. "|r")
      r.fill:SetWidth(w)
      r.fill:SetColorTexture(it.rgb[1], it.rgb[2], it.rgb[3], 0.92)
      r.fill:Show()
      r.val:SetText(string.format("%s%s|r %s%d%%|r", C.green, DS.Gold(it.amt), C.dim, pct))
      r:Show()
    else
      r:Hide()
    end
  end
  pf.incEmpty:SetShown(#incRows == 0)

  -- 5. 日常花费横向进度条
  local expRows, expSum = BuildPosterRows(bd.expByKind, { "repair", "merchant", "trainer", "taxi", "mail", "other" }, DS.EXPENSE_LABEL, EXPENSE_STYLE)
  pf.expTitle:SetText(UI.IconTag("Interface\\Icons\\Trade_BlackSmithing", 12) .. C.header .. "日常花费|r  " .. C.red .. "-" .. DS.Money(bd.dailyOut or 0) .. "|r")
  local expMax = expRows[1] and expRows[1].amt or 1
  for i = 1, 5 do
    local r = pf.expRows[i]
    local it = expRows[i]
    if it then
      local pct = expSum > 0 and math.floor(it.amt * 100 / expSum + 0.5) or 0
      local w = math.max(4, math.floor(106 * (it.amt / expMax) + 0.5))
      r.name:SetText((it.icon and UI.IconTag(it.icon, 11) or "") .. C.white .. it.label .. "|r")
      r.fill:SetWidth(w)
      r.fill:SetColorTexture(it.rgb[1], it.rgb[2], it.rgb[3], 0.90)
      r.fill:Show()
      r.val:SetText(string.format("%s%s|r %s%d%%|r", C.red, DS.Gold(it.amt), C.dim, pct))
      r:Show()
    else
      r:Hide()
    end
  end
  pf.expEmpty:SetShown(#expRows == 0)

  -- 6. 拍卖周转对比卡（内宽 274）
  local ahIn, ahOut, ahNet = bd.ahIn or 0, bd.ahOut or 0, bd.ahNet or 0
  local ahTot = math.max(1, ahIn + ahOut)
  pf.ahNet:SetText((ahNet >= 0 and C.green or C.red) .. DS.Money(ahNet, true) .. "|r")
  if ahIn > 0 or ahOut > 0 then
    local wIn = math.max(ahIn > 0 and 4 or 0, math.floor(274 * (ahIn / ahTot) + 0.5))
    local wOut = math.max(0, 274 - wIn)
    pf.ahBarIn:SetWidth(math.max(1, wIn))
    pf.ahBarIn:SetShown(wIn > 0)
    pf.ahBarOut:SetWidth(math.max(1, wOut))
    pf.ahBarOut:SetShown(wOut > 0)
  else
    pf.ahBarIn:SetShown(false)
    pf.ahBarOut:SetShown(false)
  end
  local ahSub
  if ah and ((ah.craftSoldCount or 0) > 0 or (ah.pendingCount or 0) > 0) then
    ahSub = string.format("%s回款+%s金 · 买料-%s金 · 待售%d件|r",
      C.grey, PosterShortNum(ahIn, false), PosterShortNum(ahOut, false), ah.pendingCount or 0)
  else
    ahSub = string.format("%s回款 +%s金 · 买料/押金 -%s金|r",
      C.grey, PosterShortNum(ahIn, false), PosterShortNum(ahOut, false))
  end
  pf.ahSub:SetText(ahSub)

  -- 7. 玩家交易对比卡（内宽 274）
  local trIn, trOut, trNet = bd.tradeIn or 0, bd.tradeOut or 0, bd.tradeNet or 0
  local trTot = math.max(1, trIn + trOut)
  pf.trNet:SetText((trNet >= 0 and C.green or C.red) .. DS.Money(trNet, true) .. "|r")
  if trIn > 0 or trOut > 0 then
    local wIn = math.max(trIn > 0 and 4 or 0, math.floor(274 * (trIn / trTot) + 0.5))
    local wOut = math.max(0, 274 - wIn)
    pf.trBarIn:SetWidth(math.max(1, wIn))
    pf.trBarIn:SetShown(wIn > 0)
    pf.trBarOut:SetWidth(math.max(1, wOut))
    pf.trBarOut:SetShown(wOut > 0)
  else
    pf.trBarIn:SetShown(false)
    pf.trBarOut:SetShown(false)
  end
  pf.trSub:SetText(string.format("%s收金 +%s金 · 支出 -%s金|r",
    C.grey, PosterShortNum(trIn, false), PosterShortNum(trOut, false)))
end

local function RefreshExportBox()
  if not exportFrame then return end
  local rd = DS.ReportData and DS.ReportData(exportAllChars, nil, exportScope) or nil
  local report = DS.TodayReport(exportAllChars, nil, exportScope)
  exportFrame.text = report
  if exportFrame.title then
    local label = exportScope == "week" and "本周收支战报" or (exportScope == "month" and "本月收支战报" or "今日收支战报")
    exportFrame.title:SetText(C.gold .. label .. "|r")
  end
  if exportFrame.scopeBtns then
    for k, btn in pairs(exportFrame.scopeBtns) do
      local txt = k == "today" and "今日" or (k == "week" and "本周" or "本月")
      local active = (k == exportScope)
      btn.plain = txt
      btn:SetText(active and (C.gold .. txt .. "|r") or txt)
      SetTabButton(btn, active)
    end
  end
  if exportFrame.charBtns then
    for k, btn in pairs(exportFrame.charBtns) do
      local txt = (k == "all") and "全账号" or "当前角色"
      local active = (k == "all" and exportAllChars) or (k == "self" and not exportAllChars)
      btn.plain = txt
      btn:SetText(active and (C.gold .. txt .. "|r") or txt)
      SetTabButton(btn, active)
    end
  end
  if exportFrame.modeBtns then
    for k, btn in pairs(exportFrame.modeBtns) do
      local txt = (k == "poster") and "海报图" or "纯文本"
      local active = (k == exportViewMode)
      btn.plain = txt
      btn:SetText(active and (C.gold .. txt .. "|r") or txt)
      SetTabButton(btn, active)
    end
  end
  if exportFrame.poster then
    exportFrame.poster:SetShown(exportViewMode == "poster")
    if exportViewMode == "poster" and rd then
      RefreshExportPoster(rd)
    end
  end
  if exportFrame.boxBg then
    exportFrame.boxBg:SetShown(exportViewMode == "text")
  end
  if exportFrame.hintTxt then
    if exportViewMode == "poster" then
      exportFrame.hintTxt:SetText(C.grey .. "按 Win+Shift+S / 微信截图 直接分享海报  ·  按 ESC 关闭|r")
    else
      exportFrame.hintTxt:SetText(C.grey .. "按 Ctrl+C 复制纯文本，按 ESC 关闭|r")
    end
  end
  if exportFrame.selectAllBtn then
    exportFrame.selectAllBtn:SetText(exportViewMode == "poster" and "复制文本" or "全选文本")
  end
  if exportFrame.box and exportFrame.box.SetText then
    pcall(exportFrame.box.SetText, exportFrame.box, report)
    if exportViewMode == "text" then
      if exportFrame.box.SetFocus then pcall(exportFrame.box.SetFocus, exportFrame.box) end
      if exportFrame.box.HighlightText then
        pcall(exportFrame.box.HighlightText, exportFrame.box)
      end
    end
  end
end

function UI.ShowExport()
  exportAllChars = allChars
  if not exportFrame then
    exportFrame = Panel("CHGoldStatsExportFrame", UIParent, 660, 520)
    exportFrame:SetFrameStrata("FULLSCREEN_DIALOG")
    if exportFrame.SetFrameLevel then pcall(exportFrame.SetFrameLevel, exportFrame, 100) end
    ShadeInset(exportFrame, 3, 0.05, 0.06, 0.09, 0.99)
    exportFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 10)
    MakeDraggable(exportFrame, "exportPos")
    if type(UISpecialFrames) == "table" then
      table.insert(UISpecialFrames, "CHGoldStatsExportFrame")
    end
    local hdr = exportFrame:CreateTexture(nil, "BACKGROUND")
    hdr:SetColorTexture(C.headerBg[1], C.headerBg[2], C.headerBg[3], C.headerBg[4])
    hdr:SetPoint("TOPLEFT", exportFrame, "TOPLEFT", 3, -3)
    hdr:SetPoint("TOPRIGHT", exportFrame, "TOPRIGHT", -3, -3)
    hdr:SetHeight(36)
    Rule(exportFrame, 3, 39, 654, C.accent[1], C.accent[2], C.accent[3], 0.45)
    exportFrame.title = AddText(exportFrame, C.gold .. "今日收支战报|r", 16, 11, 136, 22, FS_SECTION)
    exportFrame.scopeBtns = {}
    for i, item in ipairs({ { "today", "今日" }, { "week", "本周" }, { "month", "本月" } }) do
      local key, label = item[1], item[2]
      local sb = Button(exportFrame, label, 48, 24, function()
        exportScope = key
        RefreshExportBox()
      end)
      sb:SetPoint("TOPLEFT", exportFrame, "TOPLEFT", 158 + (i - 1) * 52, -9)
      exportFrame.scopeBtns[key] = sb
    end
    exportFrame.charBtns = {}
    local btnSelf = Button(exportFrame, "当前角色", 68, 24, function()
      exportAllChars = false
      RefreshExportBox()
    end)
    btnSelf:SetPoint("TOPLEFT", exportFrame, "TOPLEFT", 322, -9)
    exportFrame.charBtns.self = btnSelf
    local btnAll = Button(exportFrame, "全账号", 56, 24, function()
      exportAllChars = true
      RefreshExportBox()
    end)
    btnAll:SetPoint("TOPLEFT", exportFrame, "TOPLEFT", 394, -9)
    exportFrame.charBtns.all = btnAll

    exportFrame.modeBtns = {}
    local btnPoster = Button(exportFrame, "海报图", 58, 24, function()
      exportViewMode = "poster"
      RefreshExportBox()
    end)
    btnPoster:SetPoint("TOPLEFT", exportFrame, "TOPLEFT", 464, -9)
    exportFrame.modeBtns.poster = btnPoster
    local btnText = Button(exportFrame, "纯文本", 58, 24, function()
      exportViewMode = "text"
      RefreshExportBox()
    end)
    btnText:SetPoint("TOPLEFT", exportFrame, "TOPLEFT", 526, -9)
    exportFrame.modeBtns.text = btnText

    local close = Button(exportFrame, "X", 30, 24, function()
      exportFrame:Hide()
    end)
    close:SetPoint("TOPRIGHT", exportFrame, "TOPRIGHT", -12, -9)

    -- 海报级可视化战报卡片（628 × 422）
    local pf = CreateFrame("Frame", nil, exportFrame)
    pf:SetSize(628, 422)
    pf:SetPoint("TOPLEFT", exportFrame, "TOPLEFT", 16, -48)
    Shade(pf, 0.06, 0.08, 0.12, 0.99)
    ThinBorder(pf, C.accent[1], C.accent[2], C.accent[3], 0.65)
    local pTopGlow = pf:CreateTexture(nil, "OVERLAY")
    pTopGlow:SetPoint("TOPLEFT", pf, "TOPLEFT", 1, -1)
    pTopGlow:SetPoint("TOPRIGHT", pf, "TOPRIGHT", -1, -1)
    pTopGlow:SetHeight(2)
    pTopGlow:SetColorTexture(0.96, 0.78, 0.25, 0.95)
    local pLogo = pf:CreateTexture(nil, "ARTWORK")
    pLogo:SetSize(30, 30)
    pLogo:SetPoint("TOPLEFT", pf, "TOPLEFT", 14, -12)
    pcall(pLogo.SetTexture, pLogo, "Interface\\AddOns\\CHGoldStats\\icon")
    pf.title = AddText(pf, "", 52, 10, 390, 22, FS_TITLE)
    pf.sub = AddText(pf, "", 52, 33, 390, 16, FS_SMALL)
    pf.badge = AddText(pf, "", 452, 17, 160, 18, FS_SMALL, "RIGHT")
    Rule(pf, 14, 54, 600, C.accent[1], C.accent[2], C.accent[3], 0.35)

    -- 第一层：3 大核心 KPI 卡片
    local function MakeKpiCard(x, w, r, g, b)
      local c = CreateFrame("Frame", nil, pf)
      c:SetSize(w, 82)
      c:SetPoint("TOPLEFT", pf, "TOPLEFT", x, -64)
      Shade(c, 0.09, 0.11, 0.16, 0.96)
      ThinBorder(c, C.border[1], C.border[2], C.border[3], 0.45)
      local topBar = c:CreateTexture(nil, "OVERLAY")
      topBar:SetPoint("TOPLEFT", c, "TOPLEFT", 1, -1)
      topBar:SetPoint("TOPRIGHT", c, "TOPRIGHT", -1, -1)
      topBar:SetHeight(2)
      topBar:SetColorTexture(r, g, b, 0.92)
      c.topBar = topBar
      return c
    end
    local c1 = MakeKpiCard(14, 218, 0.24, 0.84, 0.44)
    pf.kpiNetTop = c1.topBar
    AddText(c1, UI.IconTag("Interface\\Icons\\INV_Misc_Coin_02", 12) .. C.header .. "实际净盈余|r", 8, 8, 202, 16, FS_SMALL)
    pf.kpiNetVal = AddText(c1, "", 8, 28, 202, 28, FS_BIG)
    pf.kpiNetSub = AddText(c1, "", 8, 60, 202, 16, FS_SMALL - 1)
    if pf.kpiNetSub.SetWordWrap then pcall(pf.kpiNetSub.SetWordWrap, pf.kpiNetSub, false) end

    local c2 = MakeKpiCard(240, 188, 0.96, 0.78, 0.25)
    AddText(c2, UI.IconTag("Interface\\Icons\\INV_Misc_Map_01", 12) .. C.header .. "副本战绩|r", 8, 8, 172, 16, FS_SMALL)
    pf.kpiRunVal = AddText(c2, "", 8, 28, 172, 28, FS_BIG)
    pf.kpiRunSub = AddText(c2, "", 8, 60, 172, 16, FS_SMALL - 1)
    if pf.kpiRunSub.SetWordWrap then pcall(pf.kpiRunSub.SetWordWrap, pf.kpiRunSub, false) end

    local c3 = MakeKpiCard(436, 178, 0.30, 0.74, 0.96)
    pf.kpiFarmLabel = AddText(c3, UI.IconTag("Interface\\Icons\\INV_Misc_Herb_07", 12) .. C.header .. "野外 Farm|r", 8, 8, 162, 16, FS_SMALL)
    pf.kpiFarmVal = AddText(c3, "", 8, 28, 162, 28, FS_BIG)
    pf.kpiFarmSub = AddText(c3, "", 8, 60, 162, 16, FS_SMALL - 1)
    if pf.kpiFarmSub.SetWordWrap then pcall(pf.kpiFarmSub.SetWordWrap, pf.kpiFarmSub, false) end

    -- 第二层：双栏横向进度条构成图
    local function MakeBreakdownPanel(x, w)
      local p = CreateFrame("Frame", nil, pf)
      p:SetSize(w, 152)
      p:SetPoint("TOPLEFT", pf, "TOPLEFT", x, -156)
      Shade(p, 0.08, 0.10, 0.15, 0.94)
      ThinBorder(p, C.border[1], C.border[2], C.border[3], 0.40)
      return p
    end
    local incP = MakeBreakdownPanel(14, 294)
    pf.incTitle = AddText(incP, "", 10, 8, 274, 18, FS_BODY)
    Rule(incP, 10, 28, 274, C.border[1], C.border[2], C.border[3], 0.30)
    pf.incRows = {}
    for i = 1, 4 do
      local r = CreateFrame("Frame", nil, incP)
      r:SetSize(274, 24)
      r:SetPoint("TOPLEFT", incP, "TOPLEFT", 10, -(35 + (i - 1) * 27))
      r.name = AddText(r, "", 0, 3, 58, 18, FS_SMALL)
      local trk = CreateFrame("Frame", nil, r)
      trk:SetSize(106, 10)
      trk:SetPoint("LEFT", r, "LEFT", 60, 0)
      Shade(trk, 0.13, 0.16, 0.22, 0.95)
      r.fill = trk:CreateTexture(nil, "ARTWORK")
      r.fill:SetPoint("LEFT", trk, "LEFT", 0, 0)
      r.fill:SetSize(4, 10)
      r.val = AddText(r, "", 170, 3, 104, 18, FS_SMALL, "RIGHT")
      pf.incRows[i] = r
    end
    pf.incEmpty = AddText(incP, C.dim .. "暂无日常收入记录|r", 10, 76, 274, 20, FS_SMALL, "CENTER")

    local expP = MakeBreakdownPanel(320, 294)
    pf.expTitle = AddText(expP, "", 10, 8, 274, 18, FS_BODY)
    Rule(expP, 10, 28, 274, C.border[1], C.border[2], C.border[3], 0.30)
    pf.expRows = {}
    for i = 1, 5 do
      local r = CreateFrame("Frame", nil, expP)
      r:SetSize(274, 20)
      r:SetPoint("TOPLEFT", expP, "TOPLEFT", 10, -(34 + (i - 1) * 22))
      r.name = AddText(r, "", 0, 1, 58, 18, FS_SMALL)
      local trk = CreateFrame("Frame", nil, r)
      trk:SetSize(106, 8)
      trk:SetPoint("LEFT", r, "LEFT", 60, 0)
      Shade(trk, 0.13, 0.16, 0.22, 0.95)
      r.fill = trk:CreateTexture(nil, "ARTWORK")
      r.fill:SetPoint("LEFT", trk, "LEFT", 0, 0)
      r.fill:SetSize(4, 8)
      r.val = AddText(r, "", 170, 1, 104, 18, FS_SMALL, "RIGHT")
      pf.expRows[i] = r
    end
    pf.expEmpty = AddText(expP, C.dim .. "暂无日常花费记录|r", 10, 76, 274, 20, FS_SMALL, "CENTER")

    -- 第三层：拍卖周转 & 玩家交易双向比例对比双卡
    local function MakeTurnCard(x, titleText, iconPath)
      local t = CreateFrame("Frame", nil, pf)
      t:SetSize(294, 70)
      t:SetPoint("TOPLEFT", pf, "TOPLEFT", x, -318)
      Shade(t, 0.08, 0.10, 0.15, 0.94)
      ThinBorder(t, C.border[1], C.border[2], C.border[3], 0.40)
      AddText(t, UI.IconTag(iconPath, 12) .. C.header .. titleText .. "|r", 10, 8, 130, 18, FS_SMALL)
      local netTxt = AddText(t, "", 144, 8, 140, 18, FS_SMALL, "RIGHT")
      local trk = CreateFrame("Frame", nil, t)
      trk:SetSize(274, 8)
      trk:SetPoint("TOPLEFT", t, "TOPLEFT", 10, -32)
      Shade(trk, 0.13, 0.16, 0.22, 0.95)
      local bIn = trk:CreateTexture(nil, "ARTWORK")
      bIn:SetPoint("LEFT", trk, "LEFT", 0, 0)
      bIn:SetSize(1, 8)
      bIn:SetColorTexture(0.24, 0.84, 0.44, 0.94)
      local bOut = trk:CreateTexture(nil, "ARTWORK")
      bOut:SetPoint("RIGHT", trk, "RIGHT", 0, 0)
      bOut:SetSize(1, 8)
      bOut:SetColorTexture(0.92, 0.34, 0.36, 0.94)
      local subTxt = AddText(t, "", 10, 46, 274, 16, FS_SMALL - 1)
      if subTxt.SetWordWrap then pcall(subTxt.SetWordWrap, subTxt, false) end
      return t, netTxt, bIn, bOut, subTxt
    end
    _, pf.ahNet, pf.ahBarIn, pf.ahBarOut, pf.ahSub = MakeTurnCard(14, "拍卖行周转", "Interface\\Icons\\INV_Misc_Coin_17")
    _, pf.trNet, pf.trBarIn, pf.trBarOut, pf.trSub = MakeTurnCard(320, "玩家当面交易", "Interface\\Icons\\INV_Misc_Coin_05")

    Rule(pf, 14, 396, 600, C.border[1], C.border[2], C.border[3], 0.30)
    AddText(pf, C.dim .. "数据收支严格守恒 · 自动剔除号内互转与假0冲正|r", 14, 401, 330, 16, FS_SMALL)
    AddText(pf, C.gold .. "新手盒子 / 黑盒工坊 搜索「CH 收支账本」|r", 344, 401, 270, 16, FS_SMALL, "RIGHT")
    exportFrame.poster = pf

    -- 纯文本复制模式（保留原功能）
    local boxBg = CreateFrame("Frame", nil, exportFrame)
    boxBg:SetSize(628, 422)
    boxBg:SetPoint("TOPLEFT", exportFrame, "TOPLEFT", 16, -48)
    Shade(boxBg, 0.04, 0.05, 0.08, 0.95)
    ThinBorder(boxBg, C.border[1], C.border[2], C.border[3], 0.5)
    local okE, box = pcall(CreateFrame, "EditBox", nil, boxBg)
    if okE and box then
      box:SetSize(608, 404)
      box:SetPoint("TOPLEFT", boxBg, "TOPLEFT", 10, -9)
      if box.SetMultiLine then pcall(box.SetMultiLine, box, true) end
      if box.SetAutoFocus then pcall(box.SetAutoFocus, box, false) end
      if box.SetFont then
        local font, _, flags = GameFontHighlight:GetFont()
        pcall(box.SetFont, box, font, FS_BODY, flags)
      end
      if box.SetScript then
        pcall(box.SetScript, box, "OnEscapePressed", function()
          exportFrame:Hide()
        end)
      end
      exportFrame.box = box
    end
    exportFrame.boxBg = boxBg

    exportFrame.hintTxt = AddText(exportFrame, C.grey .. "按 Win+Shift+S / 微信截图 直接分享海报  ·  按 ESC 关闭|r", 16, 484, 420, 20, FS_SMALL)
    local selectAll = Button(exportFrame, "复制文本", 92, 26, function()
      if exportViewMode ~= "text" then
        exportViewMode = "text"
        RefreshExportBox()
      end
      if exportFrame.box then
        if exportFrame.box.SetFocus then pcall(exportFrame.box.SetFocus, exportFrame.box) end
        if exportFrame.box.HighlightText then pcall(exportFrame.box.HighlightText, exportFrame.box) end
      end
    end)
    selectAll:SetPoint("BOTTOMRIGHT", exportFrame, "BOTTOMRIGHT", -16, 12)
    exportFrame.selectAllBtn = selectAll
  end
  UI.exportFrame = exportFrame
  RefreshExportBox()
  exportFrame:Show()
  return exportFrame
end

-- 可视化设置窗口：把常用的爆本规则、估值、提醒和面板外观集中到一页，零命令上手
local function RefreshSettingsUI()
  if not settingsFrame or not DS.db then return end
  local s = DS.db.settings
  local c = settingsFrame.ctrls
  local function OnOff(v)
    return v and (C.green .. "开|r") or (C.grey .. "关|r")
  end
  local function Pick(btn, active, text)
    btn.plain = text
    SetTabButton(btn, active)
  end
  for _, p in ipairs(UI.RULE_CHOICES) do
    local b = c["rule_" .. p.key]
    if b then
      Pick(b, UI.RuleIs(p), b.ruleText)
    end
  end
  c.limitVal:SetText(string.format("%s%d次|r", C.gold, s.limit or 0))
  c.windowVal:SetText(string.format("%s%d分|r", C.gold, s.window or 0))
  c.leaveMode:SetText("计时起点：" .. (s.lockByLeave and (C.gold .. "出本|r") or (C.white .. "进本|r")))
  c.globalMode:SetText("范围：" .. (s.lockGlobal and (C.gold .. "全本共享|r") or (C.white .. "单个副本|r")))
  for _, m in ipairs({ 15, 30, 60 }) do
    Pick(c["rst" .. m], (tonumber(s.resetMinutes) or 30) == m, m .. "分钟")
  end
  c.lockWarn:SetText("用尽/释放弹窗：" .. OnOff(s.lockWarn ~= false))
  c.sound:SetText("提示音：" .. OnOff(s.soundAlert ~= false))
  for _, m in ipairs({ 0, 1, 3, 5 }) do
    Pick(c["lead" .. m], (tonumber(s.releaseLead) or 1) == m, m == 0 and "不提前" or (m .. "分钟"))
  end
  c.raids:SetText("团本计爆本：" .. OnOff(s.countRaids))
  c.auction:SetText("按拍卖价估：" .. OnOff(s.lootByAuction ~= false))
  c.announce:SetText("打完播报：" .. OnOff(s.announce ~= false))
  c.epic:SetText("紫装高价值：" .. OnOff(s.epicValuable ~= false))
  c.autoScope:SetText("自动切周期：" .. OnOff(s.autoSwitchScope))
  c.tsHelper:SetText("专业助手：" .. OnOff(s.tradeSkillHelper ~= false))
  if c.craftRep then c.craftRep:SetText("制造播报：" .. OnOff(s.craftReport == true)) end
  local vg = tonumber(s.valuableGold) or 50
  for _, g in ipairs({ 30, 50, 100, 200 }) do
    Pick(c["val" .. g], vg == g, g .. "金")
  end
  c.hudMode:SetText("面板：" .. (HUD_NAMES[s.hud] or s.hud))
  c.hudLock:SetText("位置：" .. (s.hudLocked and (C.green .. "已锁定|r") or (C.grey .. "可拖动|r")))
  c.minimap:SetText("小地图按钮：" .. OnOff(s.minimapBtn ~= false))
  c.itemTip:SetText("物品提示：" .. OnOff(s.itemTooltip ~= false))
  if c.ahBtn then
    c.ahBtn:SetText("AH 扫描按钮：" .. OnOff(s.ahHelperBtn ~= false))
  end
  local sc = tonumber(s.hudScale) or 1
  for _, v in ipairs({ 80, 90, 100, 110, 125 }) do
    Pick(c["scale" .. v], math.abs(sc * 100 - v) < 1, v .. "%")
  end
  local fs = s.hudFont or HUD_FS
  for _, v in ipairs({ 12, 13, 14, 15, 16 }) do
    Pick(c["font" .. v], fs == v, v .. "号")
  end
  local a = tonumber(s.hudAlpha)
  if a == nil then a = 0.82 end
  for _, v in ipairs({ 0, 50, 82, 95 }) do
    Pick(c["alpha" .. v], math.abs(a * 100 - v) < 2, v .. "%")
  end
  if c.clear then
    c.clear:SetText(clearArmed > 0 and time() - clearArmed < 6 and (C.red .. "再点一次确认|r") or (C.red .. "清空历史|r"))
  end
end

local function OpenItemPopup(idOrLink)
  if not idOrLink then return false end
  local rawLink, itemID
  if type(idOrLink) == "number" then
    itemID = idOrLink
    local info = DS.GetItemInfo and DS.GetItemInfo(itemID)
    rawLink = (type(info) == "table" and type(info.link) == "string" and info.link ~= "") and info.link or nil
    if not rawLink and type(GetItemInfo) == "function" then
      local ok, _, l = pcall(GetItemInfo, itemID)
      if ok and type(l) == "string" and l ~= "" then rawLink = l end
    end
    rawLink = rawLink or ("item:" .. tostring(itemID))
  elseif type(idOrLink) == "string" then
    rawLink = idOrLink
    itemID = tonumber(idOrLink:match("item:(%d+)"))
  else
    return false
  end
  if not rawLink or rawLink == "" then return false end
  -- SetItemRef 第 1 参数必须是裸超链接（item:ID:...），不能带 |c...|H...|h|r
  local ref = rawLink:match("|H(item:[^|]+)|h") or rawLink:match("(item:[^|%s]+)") or (itemID and ("item:" .. tostring(itemID))) or rawLink
  local irt = rawget(_G, "ItemRefTooltip")
  if irt and type(irt.SetFrameStrata) == "function" then
    pcall(irt.SetFrameStrata, irt, "TOOLTIP")
  end
  local shown = false
  if type(SetItemRef) == "function" then
    local ok = pcall(SetItemRef, ref, rawLink, "LeftButton")
    if ok and irt and type(irt.IsShown) == "function" and irt:IsShown() then
      shown = true
    end
  end
  -- 兜底：若客户端 SetItemRef 静默未弹出，直接调用 ItemRefTooltip:SetHyperlink
  if not shown and irt and type(irt.SetHyperlink) == "function" then
    if type(ShowUIPanel) == "function" then pcall(ShowUIPanel, irt) end
    if type(irt.SetOwner) == "function" then pcall(irt.SetOwner, irt, UIParent, "ANCHOR_PRESERVE") end
    pcall(irt.SetHyperlink, irt, ref)
    if type(irt.Show) == "function" then pcall(irt.Show, irt) end
  end
  return true
end

-- 统一的二级弹窗容器：强制使用高层级与 99% 不透明深色底，避免叠在主窗口上透出下层文字
local function ModalPanel(name, width, height, title, posKey)
  local f = Panel(name, UIParent, width, height)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  if f.SetFrameLevel then pcall(f.SetFrameLevel, f, 100) end
  ShadeInset(f, 3, 0.05, 0.06, 0.09, 0.99)
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
  MakeDraggable(f, posKey)
  if type(UISpecialFrames) == "table" then
    table.insert(UISpecialFrames, name)
  end
  local hdr = f:CreateTexture(nil, "BACKGROUND")
  hdr:SetColorTexture(C.headerBg[1], C.headerBg[2], C.headerBg[3], C.headerBg[4])
  hdr:SetPoint("TOPLEFT", f, "TOPLEFT", 3, -3)
  hdr:SetPoint("TOPRIGHT", f, "TOPRIGHT", -3, -3)
  hdr:SetHeight(36)
  Rule(f, 3, 39, width - 6, C.accent[1], C.accent[2], C.accent[3], 0.45)
  f.title = AddText(f, title, 16, 11, width - 64, 22, FS_SECTION)
  local close = Button(f, "X", 30, 24, function()
    f:Hide()
  end)
  close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -9)
  return f
end

-- 绑定鼠标滚轮上下翻页（delta > 0 上一页，delta < 0 下一页）
local function BindWheelPaging(frame, onStep)
  if not frame or not frame.EnableMouseWheel then return end
  frame:EnableMouseWheel(true)
  frame:SetScript("OnMouseWheel", DS.Try("滚轮翻页", function(_, delta)
    if (tonumber(delta) or 0) > 0 then
      onStep(-1)
    elseif (tonumber(delta) or 0) < 0 then
      onStep(1)
    end
  end))
end

-- 打开任一二级分析弹窗时自动隐藏其他同类弹窗，避免屏幕叠窗
local function CloseOtherSubModals(keepKey)
  if keepKey ~= "unsold" and unsoldFrame and unsoldFrame:IsShown() then unsoldFrame:Hide() end
  if keepKey ~= "runDetail" and UI.runDetailFrame and UI.runDetailFrame:IsShown() then UI.runDetailFrame:Hide() end
  if keepKey ~= "bank" and bankFrame and bankFrame:IsShown() then bankFrame:Hide() end
  if keepKey ~= "craft" and UI.craftFrame and UI.craftFrame:IsShown() then UI.craftFrame:Hide() end
  if keepKey ~= "gph" and UI.gphFrame and UI.gphFrame:IsShown() then UI.gphFrame:Hide() end
  if keepKey ~= "boss" and UI.bossFrame and UI.bossFrame:IsShown() then UI.bossFrame:Hide() end
  if keepKey ~= "raidcd" and UI.raidCDFrame and UI.raidCDFrame:IsShown() then UI.raidCDFrame:Hide() end
  if keepKey ~= "dropwatch" and UI.dropWatchFrame and UI.dropWatchFrame:IsShown() then UI.dropWatchFrame:Hide() end
end

-- 在分析弹窗（资产 / 配方 / 效率 / 首领纪录 / 团本CD / 掉落监控）标题栏右侧挂载一键互切标签
local function AttachModalNav(frame, activeKey)
  local items = {
    { key = "bank", label = "资产监控", fn = function() UI.ShowBank() end },
    { key = "craft", label = "配方利润", fn = function() UI.ShowCraftProfit() end },
    { key = "gph", label = "效率排行", fn = function() UI.ShowGphRanking() end },
    { key = "boss", label = "首领纪录", fn = function() UI.ShowBossRecords() end },
    { key = "raidcd", label = "团本CD", fn = function() UI.ShowRaidCDs() end },
    { key = "dropwatch", label = "掉落监控", fn = function() UI.ShowDropWatch() end },
  }
  for idx, it in ipairs(items) do
    local isCur = (it.key == activeKey)
    local txt = isCur and (C.gold .. it.label .. "|r") or it.label
    local b = Button(frame, txt, 62, 22, function()
      if not isCur then it.fn() end
    end)
    local rightOff = -44 - (#items - idx) * 65
    b:SetPoint("TOPRIGHT", frame, "TOPRIGHT", rightOff, -10)
    if isCur then
      SetTabButton(b, true)
    end
  end
end

-- 轻量实时搜索框（带放大镜图标、占位符、右侧清空按钮及右键一键秒清）
local function CreateSearchBox(parent, x, y, width, placeholder, onChange)
  local box = CreateFrame("EditBox", nil, parent)
  box:SetSize(width, 22)
  box:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
  ShadeInset(box, 1, 0.04, 0.05, 0.08, 0.94)
  local edges = ThinBorder(box, C.border[1], C.border[2], C.border[3], 0.55)
  local mag = box:CreateTexture(nil, "ARTWORK")
  mag:SetSize(12, 12)
  mag:SetPoint("LEFT", box, "LEFT", 6, 0)
  pcall(mag.SetTexture, mag, "Interface\\Common\\UI-Searchbox-Icon")
  if mag.SetVertexColor then
    pcall(mag.SetVertexColor, mag, 0.68, 0.76, 0.90, 0.85)
  end
  if box.SetAutoFocus then box:SetAutoFocus(false) end
  if box.SetMaxLetters then box:SetMaxLetters(40) end
  if box.SetTextInsets then box:SetTextInsets(21, 22, 0, 0) end
  if box.SetFontObject and _G.GameFontHighlightSmall then
    pcall(box.SetFontObject, box, _G.GameFontHighlightSmall)
  elseif box.SetFont then
    pcall(box.SetFont, box, STANDARD_TEXT_FONT or "Fonts\\ARKai_T.ttf", FS_SMALL, "")
  end
  local ph = AddText(box, C.dim .. (placeholder or "搜索...") .. "|r", 21, 2, width - 42, 18, FS_SMALL)
  local function clearNow()
    box:SetText("")
    if box.ClearFocus then box:ClearFocus() end
    ph:Show()
    if onChange then onChange("") end
  end
  local clr = Button(box, "×", 18, 18, clearNow)
  clr:SetPoint("RIGHT", box, "RIGHT", -2, 0)
  clr:Hide()
  local function syncText()
    local val = DS.Trim(box:GetText() or "")
    ph:SetShown(val == "")
    clr:SetShown(val ~= "")
    if onChange then onChange(val) end
  end
  box:SetScript("OnEditFocusGained", function()
    SetBorderColor(edges, C.accent[1], C.accent[2], C.accent[3], 0.90)
  end)
  box:SetScript("OnEditFocusLost", function()
    SetBorderColor(edges, C.border[1], C.border[2], C.border[3], 0.55)
  end)
  box:SetScript("OnMouseUp", function(_, button)
    if button == "RightButton" then
      clearNow()
    end
  end)
  box:SetScript("OnTextChanged", DS.Try("搜索输入", function()
    syncText()
  end))
  box:SetScript("OnEscapePressed", function(self)
    if self.ClearFocus then self:ClearFocus() end
  end)
  box:SetScript("OnEnterPressed", function(self)
    if self.ClearFocus then self:ClearFocus() end
  end)
  box.SetQuery = function(_, q)
    box:SetText(q or "")
    syncText()
  end
  return box
end

-- 二级弹窗可点击排序表头
local function MakeSortHeader(parent, title, x, y, w, right, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, 20)
  b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
  local fs = Text(b, FS_SMALL, right and "RIGHT" or "LEFT")
  fs:SetAllPoints(b)
  b.baseTitle = title
  b.fs = fs
  b.UpdateArrow = function(self, active, asc)
    local arr = active and (asc and "↑" or "↓") or ""
    self.fs:SetText(C.header .. L(self.baseTitle) .. arr .. "|r")
  end
  b:UpdateArrow(false, false)
  b:SetScript("OnClick", DS.Try("表头排序", function()
    if onClick then onClick() end
  end))
  return b
end

function UI.ShowSettings()
  if not settingsFrame then
    local W, H = 660, 576
    settingsFrame = ModalPanel("CHGoldStatsSettingsFrame", W, H, C.gold .. "CH 收支账本 · 设置|r  " .. C.dim .. "v" .. tostring(DS.VERSION or "") .. "|r", "settingsPos")

    local c = {}
    settingsFrame.ctrls = c
    local function PutBtn(key, text, x, y, w, fn, tip)
      local b = Button(settingsFrame, text, w, 24, function()
        fn()
        RefreshSettingsUI()
        DS.Refresh()
      end)
      b:SetPoint("TOPLEFT", settingsFrame, "TOPLEFT", x, -y)
      c[key] = b
      if tip then
        AttachTip(b, tip)
      end
      return b
    end
    local function Section(text, x, y, w)
      AddText(settingsFrame, C.gold .. text .. "|r", x, y, w, 20, FS_SMALL)
      Rule(settingsFrame, x, y + 20, w, C.accent[1], C.accent[2], C.accent[3], 0.30)
    end
    local function Label(text, x, y, w)
      AddText(settingsFrame, C.grey .. text .. "|r", x, y + 4, w, 18, FS_SMALL)
    end
    local s = function() return DS.db.settings end

    -- 左栏：爆本规则 + 提醒
    local LX, LW = 18, 300
    Section(UI.IconTag("Interface\\Icons\\INV_Misc_PocketWatch_01", 13) .. "爆本规则", LX, 50, LW)
    local short = {
      infinite = "无限服 过去60分最多2进度(出本算)",
      classic = "怀旧服 全本共享5次/60分(进本算)",
      retail = "正式服 全本共享10次/60分",
      strict = "严格 同副本1次/60分",
    }
    for i, p in ipairs(UI.RULE_CHOICES) do
      local b = PutBtn("rule_" .. p.key, "", LX, 76 + (i - 1) * 28, LW, function()
        UI.ApplyRule(p)
      end, { C.gold .. p.label .. "|r", "点击立即生效，倒计时与提醒按新规则重新计算" })
      b.ruleText = short[p.key] or p.label
    end
    c.rule1r, c.rule5, c.rule10, c.rule1 = c.rule_infinite, c.rule_classic, c.rule_retail, c.rule_strict

    Label("次数", LX, 192, 36)
    PutBtn("limitDec", "-", LX + 40, 192, 26, function()
      s().limit = math.max(1, (s().limit or 1) - 1); s().ruleSet = true; DS.lockWatch = nil
    end)
    c.limitVal = AddText(settingsFrame, "", LX + 68, 196, 54, 18, FS_SMALL, "CENTER")
    PutBtn("limitInc", "+", LX + 124, 192, 26, function()
      s().limit = math.min(30, (s().limit or 1) + 1); s().ruleSet = true; DS.lockWatch = nil
    end)
    Label("时间窗", LX + 158, 192, 50)
    PutBtn("windowDec", "-", LX + 206, 192, 26, function()
      s().window = math.max(10, (s().window or 60) - 10); s().ruleSet = true; DS.lockWatch = nil
    end)
    c.windowVal = AddText(settingsFrame, "", LX + 234, 196, 38, 18, FS_SMALL, "CENTER")
    PutBtn("windowInc", "+", LX + 274, 192, 26, function()
      s().window = math.min(240, (s().window or 60) + 10); s().ruleSet = true; DS.lockWatch = nil
    end)
    PutBtn("leaveMode", "", LX, 222, 148, function()
      s().lockByLeave = not s().lockByLeave; s().lockByReset = false; s().ruleSet = true; DS.lockWatch = nil
    end, { C.gold .. "计时起点|r", "出本：从最终离开/重置副本的时刻起算（无限服实测）", "进本：从进入副本的时刻起算（怀旧/正式服）" })
    PutBtn("globalMode", "", LX + 152, 222, 148, function()
      s().lockGlobal = not s().lockGlobal; s().ruleSet = true; DS.lockWatch = nil
    end, { C.gold .. "限制范围|r", "全本共享：全账号所有五人本共用名额（无限服）", "单个副本：每个副本各自计数" })

    Label("自动重置倒计时：", LX, 254, 110)
    for i, m in ipairs({ 15, 30, 60 }) do
      PutBtn("rst" .. m, "", LX + 114 + (i - 1) * 62, 254, 58, function()
        s().resetMinutes = m
      end)
    end

    Section(UI.IconTag("Interface\\Icons\\INV_Misc_Bell_01", 13) .. "爆本提醒", LX, 290, LW)
    PutBtn("lockWarn", "", LX, 316, 172, function()
      s().lockWarn = s().lockWarn == false and true or false
    end, { C.gold .. "屏幕中央醒目提醒|r", "名额用完、即将释放、已释放时在屏幕中央弹出团队警告文字" })
    PutBtn("sound", "", LX + 176, 316, 124, function()
      s().soundAlert = s().soundAlert == false and true or false
    end)
    Label("释放前提醒：", LX, 346, 80)
    for i, m in ipairs({ 0, 1, 3, 5 }) do
      PutBtn("lead" .. m, "", LX + 82 + (i - 1) * 55, 346, 51, function()
        s().releaseLead = m
      end)
    end

    -- 右栏：统计 + 面板外观
    local RX, RW = 342, 300
    Section(UI.IconTag("Interface\\Icons\\INV_Misc_Coin_02", 13) .. "统计偏好", RX, 50, RW)
    PutBtn("raids", "", RX, 76, 148, function()
      s().countRaids = not s().countRaids
    end, { C.gold .. "团队副本是否计入爆本|r" })
    PutBtn("auction", "", RX + 152, 76, 148, function()
      s().lootByAuction = s().lootByAuction == false and true or false
      DS.priceCache, DS.priceSource, DS.marketCache, DS.marketFrom = {}, {}, {}, {}
    end, function()
      return {
        C.gold .. "拾取参考估价方式|r",
        DS.PriceSourceStatus(),
        "开启：优先读取 Auctionator / TSM / 打金计算器 拍卖行扫描价",
        "关闭：全部按 NPC 商人收购价保守估算（仅作参考，不计入真实收入）",
      }
    end)
    PutBtn("announce", "", RX, 104, 148, function()
      s().announce = s().announce == false and true or false
    end, { C.gold .. "打完一趟在聊天栏播报收益|r" })
    PutBtn("epic", "", RX + 152, 104, 148, function()
      s().epicValuable = s().epicValuable == false and true or false
    end, { C.gold .. "紫装默认收录|r", "开启后，所有紫色及以上品质掉落均自动记入「高价值掉落」，不受金币阈值限制" })
    PutBtn("autoScope", "", RX, 132, 148, function()
      local nextVal = not s().autoSwitchScope
      s().autoSwitchScope = nextVal
      if nextVal then
        local run = DS.data and DS.data.current
        DS.ApplyAutoSwitchScope(run and run.inside == true)
      end
    end, { C.gold .. "自动切换统计周期|r", "开启后：进入副本自动切换为「本次」，离开副本自动切换为「今日」" })
    PutBtn("tsHelper", "", RX + 152, 132, 148, function()
      s().tradeSkillHelper = s().tradeSkillHelper == false and true or false
      if s().tradeSkillHelper == false and UI.HideTradeSkillHelper then
        UI.HideTradeSkillHelper()
      end
    end, { C.gold .. "专业技能侧边利润小助手|r", "开启后：打开裁缝/炼金/锻造等专业窗口时，自动在右侧展示当前最高利 Top 5 配方" })
    PutBtn("craftRep", "", LX, 376, 148, function()
      s().craftReport = not (s().craftReport == true)
    end, { C.gold .. "制造完成聊天栏提醒|r", "关闭（默认）：搓绷带/药水/做装备时仅后台静默记账，不在聊天栏刷屏", "开启：制造完成后在聊天栏显示记录的制造成本" })
    Label("高价值阈值：", RX, 162, 80)
    for i, g in ipairs({ 30, 50, 100, 200 }) do
      PutBtn("val" .. g, "", RX + 82 + (i - 1) * 55, 162, 51, function()
        s().valuableGold = g
      end)
    end

    Section(UI.IconTag("Interface\\Buttons\\UI-OptionsButton", 13) .. "面板与界面", RX, 198, RW)
    PutBtn("hudMode", "", RX, 224, 148, function()
      DS.Slash("hud")
    end, { C.gold .. "常驻面板显示方式|r", "依次切换：常驻 → 副本内 → 不显示" })
    PutBtn("hudLock", "", RX + 152, 224, 148, function()
      s().hudLocked = not s().hudLocked
    end)
    PutBtn("resetPos", "重置面板位置", RX, 252, 148, function()
      UI.ResetPos()
    end)
    PutBtn("minimap", "", RX + 152, 252, 148, function()
      s().minimapBtn = s().minimapBtn == false and true or false
      UpdateMinimapBtn()
    end)
    Label("缩放：", RX, 282, 40)
    for i, v in ipairs({ 80, 90, 100, 110, 125 }) do
      PutBtn("scale" .. v, "", RX + 42 + (i - 1) * 52, 282, 48, function()
        s().hudScale = v / 100
        UI.ApplyHudScale()
      end)
    end
    Label("字号：", RX, 310, 40)
    for i, v in ipairs({ 12, 13, 14, 15, 16 }) do
      PutBtn("font" .. v, "", RX + 42 + (i - 1) * 52, 310, 48, function()
        s().hudFont = v
        UI.RebuildHud()
      end)
    end
    Label("背景：", RX, 338, 40)
    for i, v in ipairs({ 0, 50, 82, 95 }) do
      PutBtn("alpha" .. v, "", RX + 42 + (i - 1) * 65, 338, 61, function()
        s().hudAlpha = v / 100
        ApplyHudAlpha()
      end)
    end
    PutBtn("itemTip", "", RX, 368, 148, function()
      s().itemTooltip = s().itemTooltip == false and true or false
    end, { C.gold .. "物品鼠标提示信息|r", "关闭后不再在物品提示框底部追加「CH账本 库存 / 制造 / 均价 / 附魔」" })
    PutBtn("ahBtn", "", RX + 152, 368, 148, function()
      s().ahHelperBtn = s().ahHelperBtn == false and true or false
      if s().ahHelperBtn == false and UI.HideAuctionHelper then
        UI.HideAuctionHelper()
      elseif UI.UpdateAuctionHelper then
        UI.UpdateAuctionHelper()
      end
    end, { C.gold .. "拍卖行「统计总价值」扫描按钮|r", "若平时只用 Auctionator 扫描，可关闭此按钮或拖动它避开其他插件" })

    -- 底部：数据维护
    Rule(settingsFrame, 18, 414, W - 36, C.border[1], C.border[2], C.border[3], 0.35)
    AddText(settingsFrame, C.grey .. "存档瘦身：压缩 90 天前零散明细（保留高价值）|r", 18, 428, 380, 20, FS_SMALL)
    PutBtn("archive", "归档清理", W - 18 - 130, 424, 130, function()
      DS.Slash("archive 90")
    end, { C.gold .. "历史明细归档与存档瘦身|r", "将超过 90 天的零散拾取、副本和普通流水压缩为按天统计", "保留全部高价值物品记录，且按天/周/月/合计数据不丢失" })
    AddText(settingsFrame, C.grey .. "危险操作：清空当前角色全部历史与台账|r", 18, 462, 380, 20, FS_SMALL)
    PutBtn("clear", C.red .. "清空历史|r", W - 18 - 130, 458, 130, function()
      if clearArmed > 0 and time() - clearArmed < 6 then
        clearArmed = 0
        DS.Slash("reset 确认")
      else
        clearArmed = time()
        if C_Timer and C_Timer.After then
          C_Timer.After(6, function()
            if clearArmed > 0 and time() - clearArmed >= 6 then
              clearArmed = 0
              RefreshSettingsUI()
            end
          end)
        end
      end
    end, { C.red .. "清空当前角色数据|r", "清空副本记录、爆本计时、高价值掉落与花费明细", "需在 6 秒内连续点击两次确认，防止误删" })

    -- 云端看板与官网（仅同步 SavedVariables）
    Rule(settingsFrame, 18, 492, W - 36, C.accent[1], C.accent[2], C.accent[3], 0.28)
    AddText(settingsFrame, UI.IconTag("Interface\\Icons\\Spell_Nature_AstralRecal", 13) .. C.gold .. "云端同步与官网|r  " .. C.dim .. "看板 / 助手 / 玩家社区|r", 18, 508, 300, 20, FS_SMALL)
    local setUrlBox = CreateFrame("EditBox", "CHGoldStatsSettingsUrlBox", settingsFrame)
    setUrlBox:SetSize(214, 24)
    setUrlBox:SetPoint("TOPLEFT", settingsFrame, "TOPLEFT", 326, -504)
    ShadeInset(setUrlBox, 1, 0.04, 0.05, 0.08, 0.96)
    ThinBorder(setUrlBox, C.accent[1], C.accent[2], C.accent[3], 0.45)
    if setUrlBox.SetAutoFocus then setUrlBox:SetAutoFocus(false) end
    if setUrlBox.SetTextInsets then setUrlBox:SetTextInsets(8, 8, 0, 0) end
    if setUrlBox.SetFont then pcall(setUrlBox.SetFont, setUrlBox, STANDARD_TEXT_FONT or "Fonts\\ARKai_T.ttf", FS_SMALL, "") end
    if setUrlBox.SetTextColor then pcall(setUrlBox.SetTextColor, setUrlBox, 0.96, 0.80, 0.30, 1) end
    setUrlBox:SetText(UI.CLOUD_URL or "https://wow.gangsdk.com")
    setUrlBox:SetScript("OnTextChanged", function(self, isUser)
      if isUser then
        self:SetText(UI.CLOUD_URL or "https://wow.gangsdk.com")
        if self.HighlightText then self:HighlightText() end
      end
    end)
    setUrlBox:SetScript("OnEditFocusGained", function(self)
      if self.HighlightText then self:HighlightText() end
    end)
    setUrlBox:SetScript("OnMouseDown", function(self)
      if self.SetFocus then self:SetFocus() end
      if self.HighlightText then self:HighlightText() end
    end)
    setUrlBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    AttachTip(setUrlBox, { C.gold .. "官网地址（点击全选）|r", "按 Ctrl+C 复制到浏览器打开，查看云端看板与下载助手" })
    PutBtn("cloudInfo", "查看说明", W - 18 - 94, 504, 94, function()
      UI.ShowCloudInfo()
    end, { C.gold .. "云端看板与电脑助手说明|r", "了解多端同步、自动备份与玩家社区（不读写游戏账号密码）" })

    local flavorLabel = "无限服"
    if DS.ClientFlavor then
      local _, lbl = DS.ClientFlavor()
      if lbl and lbl ~= "" then flavorLabel = lbl end
    end
    AddText(settingsFrame, C.dim .. "当前版本 v" .. tostring(DS.VERSION or "") .. "（" .. flavorLabel .. "） · 官网 wow.gangsdk.com|r", 18, 546, 320, 18, FS_SMALL)
    AddText(settingsFrame, C.grey .. "同系列：" .. C.gold .. "CH战斗文字|r · " .. C.gold .. "CH专业助手|r" .. C.dim .. "（新手盒子/黑盒工坊搜）|r", 344, 546, W - 362, 18, FS_SMALL, "RIGHT")
  end
  RefreshSettingsUI()
  settingsFrame:Show()
  return settingsFrame
end

function UI.RefreshMain()
  if not main or not DS.data then
    return
  end
  local s = DS.db.settings
  -- 顶部标题栏精简提示 + 中间今日收支对比卡片
  do
    local now = time()
    local bag = DS.BagLedger("today", now, allChars)
    local expTotal = DS.ExpectedIncome("today", now, allChars)
    local tag = allChars and "全号今日" or "今日收支"
    local ah = DS.AuctionDataStatus and DS.AuctionDataStatus(now)
    local ahStale = (ah and ah.stale) and true or false
    if main.todayBar then
      local barTxt = ahStale and L(string.format("%s|cffffaa33AH %d天未更新|r", UI.IconTag("Interface\\Icons\\INV_Misc_Coin_17", 12), ah.days or 3)) or ""
      if main.todayBar._lastTxt ~= barTxt then
        main.todayBar._lastTxt = barTxt
        main.todayBar:SetText(barTxt)
      end
    end
    if main.titleText then
      local wantW = ahStale and 242 or 346
      if main.titleText._lastW ~= wantW then
        main.titleText._lastW = wantW
        main.titleText:SetWidth(wantW)
      end
      local eq = DS.GetEquippedTitle and DS.GetEquippedTitle() or nil
      local tTxt
      if eq and eq.title ~= "" then
        local qc = (DS.QUALITY_HEX and DS.QUALITY_HEX[eq.quality]) or C.gold
        tTxt = C.gold .. "CH 收支账本|r " .. qc .. "【" .. eq.title .. "】|r"
      else
        tTxt = C.gold .. "CH 收支账本|r"
      end
      if main.titleText._lastTxt ~= tTxt then
        main.titleText._lastTxt = tTxt
        main.titleText:SetText(tTxt)
      end
    end
    if main.todayCardTitle then
      main.todayCardTitle:SetText(UI.IconTag("Interface\\Icons\\INV_Misc_Coin_02", 13) .. C.header .. L(tag) .. "|r")
    end
    if main.todayCardNet then
      main.todayCardNet:SetText(CoinText(bag.net or 0) .. C.dim .. " >|r")
    end
    if main.todayTopBar then
      if (bag.net or 0) < 0 then
        main.todayTopBar:SetColorTexture(0.92, 0.34, 0.36, 0.85)
      else
        main.todayTopBar:SetColorTexture(0.24, 0.84, 0.44, 0.85)
      end
    end
    local incV = math.max(0, bag.income or 0)
    local expV = math.max(0, bag.expense or 0)
    local maxV = math.max(1, incV, expV)
    local barMaxW = 258
    if main.todayInVal then
      main.todayInVal:SetText(C.green .. DS.MoneyIcon(incV, true, 10) .. "|r")
    end
    if main.todayOutVal then
      main.todayOutVal:SetText(C.red .. DS.MoneyIcon(-expV, true, 10) .. "|r")
    end
    if main.todayInBar then
      main.todayInBar:SetWidth(incV > 0 and math.max(4, math.floor(barMaxW * (incV / maxV))) or 2)
    end
    if main.todayOutBar then
      main.todayOutBar:SetWidth(expV > 0 and math.max(4, math.floor(barMaxW * (expV / maxV))) or 2)
    end
    if main.todayExpVal then
      main.todayExpVal:SetText(string.format("%s含待售预估|r %s", C.dim, CoinText(expTotal)))
    end
  end
  RefreshTop(DS.data.current)
  local bsAllCached = nil
  if main.totalAssetBtn and main.totalAssetVal and DS.BankSummary then
    bsAllCached = DS.BankSummary(allChars) or {}
    local totalAll = bsAllCached.totalAssetsValue or 0
    if main.totalAssetTitle then
      main.totalAssetTitle:SetText(UI.IconTag("Interface\\Icons\\INV_Misc_Bag_10", 13) .. C.header .. (allChars and "全号总资产" or "本号总资产") .. "|r")
    end
    main.totalAssetVal:SetText(C.gold .. DS.MoneyIcon(totalAll, false, 12) .. "|r")
    if main.kpiAssetTrend and DS.AssetTrend then
      local t7 = DS.AssetTrend(7)
      if t7 and t7.hasHistory and t7.deltaPct then
        local up = t7.delta >= 0
        local tc = up and C.green or C.red
        main.kpiAssetTrend:SetText(string.format("%s%s %+.1f%%|r%s >|r", tc, up and "▲" or "▼", t7.deltaPct, C.dim))
      else
        main.kpiAssetTrend:SetText(C.dim .. "详情 >|r")
      end
    end
    do
      local bsAll = bsAllCached
      local cash = math.max(0, bsAll.cashGold or 0)
      local bankV = math.max(0, bsAll.bankAllTotal or 0)
      local bagMailV = math.max(0, (bsAll.bagAllTotal or 0) + (bsAll.mailAllTotal or 0))
      local sum = math.max(1, cash + bankV + bagMailV)
      if main.assetBarSegs then
        local trackW = 258
        -- 严格按下方 3 个图例（现金=金、银行=蓝、包/邮=绿）1:1 真实比例绘制 3 段，第 4 段隐藏
        local vals = { cash, bankV, bagMailV, 0 }
        local activeLast = 0
        for idx = 1, 3 do
          if vals[idx] > 0 then activeLast = idx end
        end
        local xOff = 0
        for idx = 1, 4 do
          local seg = main.assetBarSegs[idx]
          if idx <= 3 and vals[idx] > 0 then
            local w = (idx == activeLast) and (trackW - xOff) or math.floor(trackW * (vals[idx] / sum) + 0.5)
            if w < 2 then w = 2 end
            if xOff + w > trackW then w = math.max(0, trackW - xOff) end
            seg:ClearAllPoints()
            seg:SetPoint("LEFT", main.assetBarTrack, "LEFT", xOff, 0)
            seg:SetWidth(math.max(1, (w > 2 and idx < activeLast) and (w - 1) or w))
            seg:Show()
            xOff = xOff + w
          else
            seg:Hide()
          end
        end
      end
      if main.totalAssetLabel then
        local function ShortG(v)
          v = tonumber(v) or 0
          if math.abs(v) >= 10000 then
            return string.format("%d金", math.floor(v / 10000 + 0.5))
          end
          return DS.Gold(v)
        end
        main.totalAssetLabel:SetText(string.format("%s■|r %s现 %s|r  %s■|r %s银 %s|r  %s■|r %s包/邮 %s|r",
          C.gold, C.gold, ShortG(cash), C.blue, C.blue, ShortG(bankV), C.green, C.green, ShortG(bagMailV)))
      end
    end
  end
  RefreshLock()
  if main.trendBox and main.trendBox.Refresh then
    main.trendBox.Refresh()
  end
  RefreshList()
  if B.hud then
    B.hud:SetText("面板：" .. (HUD_NAMES[s.hud] or s.hud))
  end
  if s.lockGlobal and s.limit == 2 and s.lockByLeave then
    B.rule:SetText(UI.IconTag("Interface\\Icons\\INV_Misc_PocketWatch_02", 12) .. "无限 2次/时")
  elseif s.lockGlobal and s.limit == 5 and not s.lockByLeave and not s.lockByReset then
    B.rule:SetText(UI.IconTag("Interface\\Icons\\INV_Misc_PocketWatch_02", 12) .. "怀旧 5次/时")
  elseif s.lockGlobal and s.limit == 10 and not s.lockByLeave and not s.lockByReset then
    B.rule:SetText(UI.IconTag("Interface\\Icons\\INV_Misc_PocketWatch_02", 12) .. "正式 10次/时")
  elseif s.lockGlobal and not s.lockByLeave and not s.lockByReset then
    B.rule:SetText(UI.IconTag("Interface\\Icons\\INV_Misc_PocketWatch_02", 12) .. string.format("全本 %d分%d次", s.window, s.limit))
  elseif s.lockByLeave then
    B.rule:SetText(UI.IconTag("Interface\\Icons\\INV_Misc_PocketWatch_02", 12) .. string.format("出本 %d分%d次", s.window, s.limit))
  elseif s.lockByReset then
    B.rule:SetText(UI.IconTag("Interface\\Icons\\INV_Misc_PocketWatch_02", 12) .. string.format("重置 %d分%d次", s.window, s.limit))
  else
    B.rule:SetText(UI.IconTag("Interface\\Icons\\INV_Misc_PocketWatch_02", 12) .. string.format("同本 %d分%d次", s.window, s.limit))
  end
  if settingsFrame and settingsFrame:IsShown() then
    RefreshSettingsUI()
  end
  if unsoldFrame and unsoldFrame:IsShown() and RefreshUnsoldUI then
    RefreshUnsoldUI()
  end
  if UI.runDetailFrame and UI.runDetailFrame:IsShown() and UI.RefreshRunDetail then
    UI.RefreshRunDetail()
  end
  if bankFrame and bankFrame:IsShown() and RefreshBankUI then
    RefreshBankUI()
  end
  if B.bank and DS.BankSummary then
    local bs = allChars and bsAllCached or DS.BankSummary(false)
    local ico = UI.IconTag("Interface\\Icons\\INV_Misc_Bag_10", 13)
    if (bs.alertCount or 0) > 0 then
      B.bank:SetText(ico .. string.format("资产·%s%d|r", C.red, bs.alertCount))
    else
      B.bank:SetText(ico .. L("资产监控"))
    end
  end
  if UI.craftFrame and UI.craftFrame:IsShown() and UI.craftFrame.Refresh then
    local now = time()
    if not UI.craftLastAutoRefresh or (now - UI.craftLastAutoRefresh) >= 5 then
      UI.craftLastAutoRefresh = now
      UI.craftFrame.Refresh()
    end
  end
  if UI.gphFrame and UI.gphFrame:IsShown() and UI.gphFrame.Refresh then
    UI.gphFrame.Refresh()
  end
  if B.charScope then
    local scopeIco = allChars and UI.IconTag("Interface\\Icons\\INV_Misc_GroupLooking", 13) or UI.IconTag("Interface\\Icons\\INV_Helmet_03", 13)
    local shortMe = (DS.key and DS.DisplayCharName and DS.DisplayCharName(DS.key)) or "本号"
    B.charScope.plain = scopeIco .. (allChars and L("全号汇总") or ("本号:" .. shortMe))
    SetTabButton(B.charScope, allChars)
  end
  if B.filter then
    if tab == "goals" then
      B.filter:Hide()
    elseif tab == "history" then
      local label = UI.HISTORY_LABEL[UI.historyFilter] or "全部"
      B.filter:SetText("筛选：" .. label)
      B.filter:Show()
    elseif tab == "expenses" then
      local label = expenseFilter == "all" and "全部" or (DS.EXPENSE_LABEL[expenseFilter] or expenseFilter)
      B.filter:SetText("筛选：" .. label)
      B.filter:Show()
    elseif tab == "incomes" then
      local label = incomeFilter == "all" and "全部" or (DS.INCOME_LABEL[incomeFilter] or incomeFilter)
      B.filter:SetText("筛选：" .. label)
      B.filter:Show()
    elseif tab == "raid" then
      local label = UI.BOSS_FILTER_LABEL[UI.bossKillFilter] or "全部"
      B.filter:SetText("筛选：" .. label)
      B.filter:Show()
    elseif tab == "auction" then
      local sortBy = (DS.db and DS.db.settings and DS.db.settings.auctionSort) or "amount"
      B.filter:SetText(sortBy == "time" and "排序：时间" or "排序：总金额")
      B.filter:Show()
    else
      B.filter:Hide()
    end
  end
end

-- ---------------------------------------------------------------------------
-- 主窗口：搭出来
-- ---------------------------------------------------------------------------

-- 纵向位置（窗口顶边往下算，收进表 Y 控制 Lua 5.1 upvalue 数量）
local Y = {
  TOP = 52, H_TOP = 100,
  LOCK_TITLE = 166, LOCK_HEAD = 192,
  LOCK = 214, LOCK_STEP = 28,
  TAB = 358, H_TAB = 30,
  COUNT = 392,
  LIST_HEAD = 414, LIST = 446,
}
Y.BLOCKED = Y.LOCK + LOCK_ROWS * Y.LOCK_STEP + 4
Y.BOTTOM = Y.LIST + ROWS * ROW_H + 14
Y.BOTTOM2 = Y.BOTTOM + Y.H_TAB + 8

-- 今日收支明细弹窗：整合「全部收支 / 收入明细 / 支出明细 / 待售物品」四个页签，支持分类汇总、物品左键看属性、核销与忽略
local unsoldPage = 1
local UNSOLD_ROWS = 10
local unsoldTab = "all" -- all | income | expense | unsold

local function ExtractCashItemID(rec)
  if not rec then return nil end
  if rec.itemID and tonumber(rec.itemID) then return tonumber(rec.itemID) end
  local d = tostring(rec.detail or "")
  local id = d:match("|Hitem:(%d+)")
  return id and tonumber(id) or nil
end

local function CollectDayCash(dayKey)
  local incs, exps = {}, {}
  local incByKind, expByKind = {}, {}
  for _, rec in ipairs(DS.AllIncomes(allChars) or {}) do
    if rec.at and DS.PeriodKey(rec.at, "day") == dayKey then
      incs[#incs + 1] = rec
      local k = rec.kind or "other"
      local amt = tonumber(rec.amount) or 0
      if allChars and rec.internal and rec.internalPairAt and DS.PeriodKey(rec.internalPairAt, "day") == dayKey then
        amt = math.max(0, amt - (tonumber(rec.internalPairAmt) or amt))
      end
      incByKind[k] = (incByKind[k] or 0) + amt
    end
  end
  for _, rec in ipairs(DS.AllExpenses(allChars) or {}) do
    if rec.at and DS.PeriodKey(rec.at, "day") == dayKey then
      exps[#exps + 1] = rec
      local k = rec.kind or "other"
      local amt = tonumber(rec.amount) or 0
      if allChars and rec.internal then
        if rec.internalPairAt and DS.PeriodKey(rec.internalPairAt, "day") == dayKey then
          amt = math.max(0, amt - (tonumber(rec.internalTransferAmt) or amt))
        elseif (tonumber(rec.internalUnpairedAmt) or 0) > 0 then
          amt = math.max(0, amt - tonumber(rec.internalUnpairedAmt))
        end
      end
      expByKind[k] = (expByKind[k] or 0) + amt
    end
  end
  return incs, exps, incByKind, expByKind
end

local function CollectTodayCash(now)
  return CollectDayCash(DS.PeriodKey(now, "day"))
end

local function CollectDaySummaryExtra(dayKey)
  local farmCoin, lootVal, tradeIn, tradeOut = 0, 0, 0, 0
  local dayRuns = {}
  local function addRun(r, charName)
    if r.at and DS.PeriodKey(r.at, "day") == dayKey then
      lootVal = lootVal + (tonumber(r.loot) or 0)
      dayRuns[#dayRuns + 1] = { run = r, char = charName, at = r.at or 0 }
    end
  end
  local function addFarm(f)
    if f.at and DS.PeriodKey(f.at, "day") == dayKey then
      farmCoin = farmCoin + (tonumber(f.coin) or 0)
      lootVal = lootVal + (tonumber(f.loot) or 0)
    end
  end
  local function addTrade(tr)
    if tr.at and DS.PeriodKey(tr.at, "day") == dayKey then
      tradeIn = tradeIn + (tonumber(tr.takeMoney) or 0)
      tradeOut = tradeOut + (tonumber(tr.giveMoney) or 0)
    end
  end
  if allChars and DS.db and type(DS.db.chars) == "table" then
    for ck, cd in pairs(DS.db.chars) do
      if type(cd) == "table" then
        local short = DS.DisplayCharName and DS.DisplayCharName(ck) or ck
        for _, r in ipairs(cd.runs or {}) do addRun(r, short) end
        for _, f in ipairs(cd.farms or {}) do addFarm(f) end
        for _, tr in ipairs(cd.trades or {}) do addTrade(tr) end
      end
    end
  elseif DS.data then
    for _, r in ipairs(DS.data.runs or {}) do addRun(r, nil) end
    for _, f in ipairs(DS.data.farms or {}) do addFarm(f) end
    for _, tr in ipairs(DS.data.trades or {}) do addTrade(tr) end
  end
  table.sort(dayRuns, function(a, b) return a.at > b.at end)
  return farmCoin, lootVal, tradeIn, tradeOut, dayRuns
end

local function CollectDayLedgerTotals(dayKey)
  local inc, exp, net, loot, quest, vendor, repair, mail, trade = 0, 0, 0, 0, 0, 0, 0, 0, 0
  local has = false
  local function add(cd)
    local l = cd and cd.ledger and cd.ledger[dayKey]
    if type(l) == "table" then
      has = true
      inc = inc + (tonumber(l.income) or 0)
      exp = exp + (tonumber(l.expense) or 0)
      net = net + (tonumber(l.net) or ((tonumber(l.income) or 0) - (tonumber(l.expense) or 0)))
      loot = loot + (tonumber(l.loot) or 0)
      quest = quest + (tonumber(l.quest) or 0)
      vendor = vendor + (tonumber(l.vendor) or 0)
      repair = repair + (tonumber(l.repair) or 0)
      mail = mail + (tonumber(l.mail) or 0)
      trade = trade + (tonumber(l.trade) or 0)
    end
  end
  if allChars and DS.db and type(DS.db.chars) == "table" then
    for _, cd in pairs(DS.db.chars) do add(cd) end
    if DS.CalcInternalOffsetsByPeriod then
      local offMap = DS.CalcInternalOffsetsByPeriod("day")
      local off = offMap and offMap[dayKey] or 0
      if off > 0 then
        local deduct = math.min(inc, exp, off)
        inc = inc - deduct
        exp = exp - deduct
      end
    end
  else
    add(DS.data)
  end
  return {
    hasData = has, income = inc, expense = exp, net = net,
    loot = loot, quest = quest, vendor = vendor, repair = repair, mail = mail, trade = trade,
  }
end

local function FormatKindSummary(byKind, labels, prefixSign, color, isIncome)
  local arr, sum = {}, 0
  for k, amt in pairs(byKind or {}) do
    if amt > 0 then
      arr[#arr + 1] = { k = k, amt = amt }
      sum = sum + amt
    end
  end
  if #arr == 0 or sum <= 0 then
    return C.dim .. "暂无明细|r"
  end
  table.sort(arr, function(a, b) return a.amt > b.amt end)
  local styleTbl = isIncome and INCOME_STYLE or EXPENSE_STYLE
  local parts = {}
  for i = 1, math.min(4, #arr) do
    local e = arr[i]
    local st = styleTbl and (styleTbl[e.k] or styleTbl.other) or nil
    local sq = st and (st.col .. "■|r ") or ""
    local lbl = (st and st.short) or (labels and labels[e.k]) or "其他"
    local pct = math.floor(e.amt * 100 / sum + 0.5)
    parts[#parts + 1] = string.format("%s%s %s%s%s|r%s(%d%%)|r", sq, lbl, color, prefixSign, DS.Money(e.amt), C.dim, pct)
  end
  return table.concat(parts, "  ·  ")
end

local function BuildTodayKindLine(byKind, bag, isIncome)
  local hasAny = false
  for _, v in pairs(byKind or {}) do
    if v > 0 then hasAny = true; break end
  end
  if hasAny then
    return FormatKindSummary(byKind, isIncome and DS.INCOME_LABEL or DS.EXPENSE_LABEL, isIncome and "+" or "-", isIncome and C.green or C.red, isIncome)
  end
  -- 兼容老账本仅有汇总字段但无逐笔流水的情况
  local fb = {}
  if isIncome then
    if (bag.loot or 0) > 0 then fb.loot = bag.loot end
    if (bag.quest or 0) > 0 then fb.quest = bag.quest end
    if (bag.vendor or 0) > 0 then fb.vendor = bag.vendor end
    if (bag.mail or 0) > 0 then fb.mail = bag.mail end
    if (bag.trade or 0) > 0 then fb.trade = bag.trade end
  else
    if (bag.repair or 0) > 0 then fb.repair = bag.repair end
  end
  return FormatKindSummary(fb, isIncome and DS.INCOME_LABEL or DS.EXPENSE_LABEL, isIncome and "+" or "-", isIncome and C.green or C.red, isIncome)
end

RefreshUnsoldUI = function()
  if not unsoldFrame or not DS.data then
    return
  end
  local now = time()
  local todayKey = DS.PeriodKey(now, "day")
  local dayKey = UI.dayDetailKey or todayKey
  local isToday = (dayKey == todayKey)
  local bag = isToday and DS.BagLedger("today", now, allChars) or CollectDayLedgerTotals(dayKey)
  local incs, exps, incByKind, expByKind = CollectDayCash(dayKey)
  local farmCoin, dayLootVal, tradeIn, tradeOut, dayRuns = CollectDaySummaryExtra(dayKey)
  local incTotal = bag.hasData and (bag.income or 0) or 0
  local expTotal = bag.hasData and (bag.expense or 0) or 0
  if not bag.hasData then
    for _, r in ipairs(incs) do incTotal = incTotal + (tonumber(r.amount) or 0) end
    for _, r in ipairs(exps) do expTotal = expTotal + (tonumber(r.amount) or 0) end
  end
  local netTotal = incTotal - expTotal
  local unsoldTotal, unsoldItems = 0, {}
  if isToday then
    unsoldTotal, unsoldItems = DS.UnsoldLootDetails("today", now, allChars)
    unsoldItems = unsoldItems or {}
  end

  local titleTag = isToday
    and (allChars and "今日全号收支明细" or "今日收支明细")
    or (dayKey .. (allChars and " 全号收支明细" or " 收支明细"))
  if unsoldFrame.title then
    unsoldFrame.title:SetText(C.gold .. titleTag .. "|r")
  end
  if isToday then
    unsoldFrame.summary:SetText(string.format(
      "收入 %s+%s|r   支出 %s-%s|r   净余 %s   待售预估 %s+%s|r",
      C.green, DS.Money(incTotal),
      C.red, DS.Money(expTotal),
      CoinText(netTotal),
      C.gold, DS.Money(unsoldTotal or 0)))
  else
    unsoldFrame.summary:SetText(string.format(
      "收入 %s+%s|r   支出 %s-%s|r   净余 %s   当日副本 %s%d|r 次",
      C.green, DS.Money(incTotal),
      C.red, DS.Money(expTotal),
      CoinText(netTotal),
      C.gold, #dayRuns))
  end
  if unsoldFrame.kindIn then
    unsoldFrame.kindIn:SetText(C.green .. "▲ |r" .. BuildTodayKindLine(incByKind, bag, true))
  end
  if unsoldFrame.kindOut then
    local extra = {}
    if farmCoin > 0 then extra[#extra + 1] = "Farm +" .. DS.Money(farmCoin) end
    if dayLootVal > 0 then extra[#extra + 1] = "拾取参考 +" .. DS.Money(dayLootVal) end
    if tradeOut > 0 then extra[#extra + 1] = "交易 -" .. DS.Money(tradeOut) end
    local tail = #extra > 0 and ("   " .. C.dim .. "｜" .. table.concat(extra, " · ") .. "|r") or ""
    unsoldFrame.kindOut:SetText(C.red .. "▼ |r" .. BuildTodayKindLine(expByKind, bag, false) .. tail)
  end
  if unsoldFrame.catSegs and unsoldFrame.catTrack then
    local arr, sum = {}, 0
    for k, amt in pairs(incByKind or {}) do
      if amt > 0 then
        local st = INCOME_STYLE[k] or INCOME_STYLE.other
        arr[#arr + 1] = { val = amt, rgb = st.rgb }
        sum = sum + amt
      end
    end
    table.sort(arr, function(a, b) return a.val > b.val end)
    local xOff, maxW = 0, 604
    for idx = 1, 6 do
      local seg = unsoldFrame.catSegs[idx]
      local it = arr[idx]
      if it and sum > 0 then
        local w = (idx == #arr) and (maxW - xOff) or math.floor(maxW * (it.val / sum) + 0.5)
        if w < 4 then w = 4 end
        if xOff + w > maxW then w = math.max(0, maxW - xOff) end
        seg:ClearAllPoints()
        seg:SetPoint("LEFT", unsoldFrame.catTrack, "LEFT", xOff, 0)
        seg:SetWidth(math.max(1, (w > 2 and idx < #arr) and (w - 1) or w))
        seg:SetColorTexture(it.rgb[1], it.rgb[2], it.rgb[3], 0.95)
        seg:SetShown(w > 0)
        xOff = xOff + w
      else
        seg:Hide()
      end
    end
  end

  -- 按收支类型汇总生成「全部收支」视图（逐笔明细仅在「收入明细 / 支出明细」中展示）
  local incGroups, expGroups = {}, {}
  local incGroupMap, expGroupMap = {}, {}
  local incGroupSum, expGroupSum = 0, 0
  for _, rec in ipairs(incs) do
    local k = rec.kind or "other"
    local amt = tonumber(rec.amount) or 0
    local g = incGroupMap[k]
    if not g then
      g = { isIncome = true, kind = k, amount = 0, count = 0, maxAmt = 0, items = {} }
      incGroupMap[k] = g
      incGroups[#incGroups + 1] = g
    end
    g.amount = g.amount + amt
    g.count = g.count + 1
    if amt > g.maxAmt then g.maxAmt = amt end
    g.items[#g.items + 1] = rec
    incGroupSum = incGroupSum + amt
  end
  for _, rec in ipairs(exps) do
    local k = rec.kind or "other"
    local amt = tonumber(rec.amount) or 0
    local g = expGroupMap[k]
    if not g then
      g = { isIncome = false, kind = k, amount = 0, count = 0, maxAmt = 0, items = {} }
      expGroupMap[k] = g
      expGroups[#expGroups + 1] = g
    end
    g.amount = g.amount + amt
    g.count = g.count + 1
    if amt > g.maxAmt then g.maxAmt = amt end
    g.items[#g.items + 1] = rec
    expGroupSum = expGroupSum + amt
  end
  table.sort(incGroups, function(a, b) return (a.amount or 0) > (b.amount or 0) end)
  table.sort(expGroups, function(a, b) return (a.amount or 0) > (b.amount or 0) end)
  local allGrouped = {}
  for _, g in ipairs(incGroups) do
    g.shareTotal = incGroupSum
    allGrouped[#allGrouped + 1] = g
  end
  for _, g in ipairs(expGroups) do
    g.shareTotal = expGroupSum
    allGrouped[#allGrouped + 1] = g
  end

  if unsoldFrame.tabs then
    local tabCounts = {
      all = #allGrouped,
      income = #incs,
      expense = #exps,
      unsold = isToday and #unsoldItems or #dayRuns,
    }
    local tabNames = {
      all = "全部收支",
      income = "收入明细",
      expense = "支出明细",
      unsold = isToday and "待售物品" or "当日副本",
    }
    for _, td in ipairs(unsoldFrame.tabs) do
      local active = (td.key == unsoldTab)
      local txt = string.format("%s (%d)", tabNames[td.key], tabCounts[td.key] or 0)
      td:SetText(active and (C.gold .. txt .. "|r") or txt)
      if td.label and td.label.SetTextColor then
        td.label:SetTextColor(active and 1 or 0.78, active and 0.82 or 0.82, active and 0.18 or 0.88, 1)
      end
      if td.underline then
        td.underline:SetShown(active)
      end
    end
  end

  local list = {}
  if unsoldTab == "unsold" then
    list = isToday and unsoldItems or dayRuns
    if unsoldFrame.tipLine then
      unsoldFrame.tipLine:SetText(isToday
        and (C.dim .. "左键看装备 ·「核销」已卖/自用 ·「忽略」不计预估|r")
        or (C.dim .. "左键点击副本查看该趟收支与掉落|r"))
    end
  elseif unsoldTab == "all" then
    list = allGrouped
    if unsoldFrame.tipLine then
      unsoldFrame.tipLine:SetText(C.dim .. "按收支类型汇总 · 悬停看分类摘要 · 左键点击查看明细列表|r")
    end
  else
    if unsoldTab == "income" then
      for _, rec in ipairs(incs) do
        list[#list + 1] = { isIncome = true, rec = rec, at = rec.at or 0 }
      end
    end
    if unsoldTab == "expense" then
      for _, rec in ipairs(exps) do
        list[#list + 1] = { isIncome = false, rec = rec, at = rec.at or 0 }
      end
    end
    table.sort(list, function(a, b)
      return (a.at or 0) > (b.at or 0)
    end)
    if unsoldFrame.tipLine then
      unsoldFrame.tipLine:SetText(C.dim .. "左键看物品 · 悬停看合并详情 · Shift+右键删单条|r")
    end
  end

  local pages = math.max(1, math.ceil(#list / UNSOLD_ROWS))
  if unsoldPage > pages then unsoldPage = pages end
  if unsoldPage < 1 then unsoldPage = 1 end
  local startIdx = (unsoldPage - 1) * UNSOLD_ROWS
  for i = 1, UNSOLD_ROWS do
    local row = unsoldFrame.rows[i]
    local entry = list[startIdx + i]
    if entry then
      row.tip = nil
      row.dayRun = nil
      row.groupEntry = nil
      if unsoldTab == "unsold" then
        if isToday then
          row.item = entry
          row.cashEntry = nil
          row.time:SetText("")
          row.cat:SetText("")
          row.name:ClearAllPoints()
          row.name:SetPoint("LEFT", row, "LEFT", 0, 0)
          row.name:SetWidth(292)
          local qtyStr = (entry.count or 1) > 1 and (" ×" .. entry.count) or ""
          SetText(row.name, DS.ItemIconTag(entry.id, 15) .. DS.ItemName(entry.id) .. qtyStr)
          row.price:ClearAllPoints()
          row.price:SetPoint("RIGHT", row, "RIGHT", -114, 0)
          row.price:SetWidth(186)
          row.price:SetText(string.format("%s%s|r %s(%s)|r",
            C.gold, DS.Money(entry.totalPrice or 0), C.dim, entry.sourceLabel or "估价"))
          row.btnSold:SetShown(not allChars)
          row.btnIgnore:SetShown(not allChars)
        else
          local r = entry.run
          local f = DS.Figures(r)
          row.item = nil
          row.cashEntry = nil
          row.dayRun = r
          row.time:SetText(C.dim .. date("%H:%M", r.at or now) .. "|r")
          row.cat:SetText(C.blue .. DS.Clock(r.secs or 0) .. "|r")
          row.name:ClearAllPoints()
          row.name:SetPoint("LEFT", row, "LEFT", 128, 0)
          row.name:SetWidth(332)
          local nm = DS.RunTitle(r)
          if entry.char then nm = C.dim .. "[" .. entry.char .. "]|r " .. nm end
          row.name:SetText(nm .. string.format("  %s参考 +%s|r", C.dim, DS.Money(f.loot or 0)))
          row.price:ClearAllPoints()
          row.price:SetPoint("RIGHT", row, "RIGHT", 0, 0)
          row.price:SetWidth(134)
          row.price:SetText(CoinText(f.real or 0))
          row.btnSold:Hide()
          row.btnIgnore:Hide()
        end
      elseif unsoldTab == "all" then
        local isInc = entry.isIncome
        local label = isInc and (DS.INCOME_LABEL[entry.kind] or "其他收入") or (DS.EXPENSE_LABEL[entry.kind] or "其他花费")
        local pct = (entry.shareTotal and entry.shareTotal > 0) and math.floor((entry.amount / entry.shareTotal) * 100 + 0.5) or 0
        row.item = nil
        row.cashEntry = nil
        row.groupEntry = entry
        row.time:SetText(isInc and (C.green .. "▲收入|r") or (C.red .. "▼支出|r"))
        row.cat:SetText(KindBadge(entry.kind, isInc, true))
        row.name:ClearAllPoints()
        row.name:SetPoint("LEFT", row, "LEFT", 128, 0)
        row.name:SetWidth(332)
        local maxSign = isInc and "+" or "-"
        local maxTxt = (entry.maxAmt or 0) > 0 and string.format(" · 最大 %s%s", maxSign, DS.Money(entry.maxAmt)) or ""
        row.name:SetText(string.format("共 %s%d|r 笔 · 占总%s %s%d%%|r%s",
          C.gold, entry.count or 0, isInc and "收入" or "支出", isInc and C.green or C.red, pct, C.dim .. maxTxt .. "|r"))
        row.price:ClearAllPoints()
        row.price:SetPoint("RIGHT", row, "RIGHT", 0, 0)
        row.price:SetWidth(134)
        row.price:SetText(CoinText(isInc and (entry.amount or 0) or -(entry.amount or 0)))

        local sortedItems = {}
        for _, it in ipairs(entry.items or {}) do
          sortedItems[#sortedItems + 1] = it
        end
        table.sort(sortedItems, function(a, b) return (tonumber(a.amount) or 0) > (tonumber(b.amount) or 0) end)
        local tipLines = {
          (isInc and C.green or C.red) .. (isInc and "▲ 收入汇总 · " or "▼ 支出汇总 · ") .. label .. "|r",
          string.format("合计：%s%s%s|r  ·  共 %d 笔  ·  占总%s %d%%",
            isInc and C.green or C.red, maxSign, DS.Money(entry.amount or 0),
            entry.count or 0, isInc and "收入" or "支出", pct),
          " ",
          C.dim .. "金额最大的明细摘要：|r",
        }
        local showN = math.min(6, #sortedItems)
        for idx = 1, showN do
          local it = sortedItems[idx]
          local det = CleanCashDetail(DS.ResolveItemText(it.detail or label), it.kind, isInc, it.zone)
          if it.char then det = "[" .. it.char .. "] " .. det end
          tipLines[#tipLines + 1] = string.format("%s%s|r  %s  %s%s%s|r",
            C.dim, date("%H:%M", it.at or now), det,
            isInc and C.green or C.red, maxSign, DS.Money(tonumber(it.amount) or 0))
        end
        if #sortedItems > showN then
          tipLines[#tipLines + 1] = C.dim .. string.format("… 其余 %d 笔请前往明细列表查看|r", #sortedItems - showN)
        end
        tipLines[#tipLines + 1] = " "
        tipLines[#tipLines + 1] = C.gold .. string.format("左键点击切换至「%s」|r", isInc and "收入明细" or "支出明细")
        row.tip = tipLines
        row.btnSold:Hide()
        row.btnIgnore:Hide()
      else
        local rec = entry.rec
        local isInc = entry.isIncome
        local label = isInc and (DS.INCOME_LABEL[rec.kind] or "其他收入") or (DS.EXPENSE_LABEL[rec.kind] or "其他花费")
        row.item = nil
        row.cashEntry = entry
        row.time:SetText(C.dim .. date("%H:%M", rec.at or now) .. "|r")
        row.cat:SetText(KindBadge(rec.kind, isInc, true))
        row.name:ClearAllPoints()
        row.name:SetPoint("LEFT", row, "LEFT", 128, 0)
        row.name:SetWidth(332)
        local detail = CleanCashDetail(DS.ResolveItemText(rec.detail or label), rec.kind, isInc, rec.zone)
        if rec.char then
          detail = C.dim .. "[" .. rec.char .. "]|r " .. detail
        end
        row.name:SetText(detail)
        row.price:ClearAllPoints()
        row.price:SetPoint("RIGHT", row, "RIGHT", 0, 0)
        row.price:SetWidth(134)
        row.price:SetText(CoinText(isInc and (rec.amount or 0) or -(rec.amount or 0)))
        row.tip = isInc and IncomeTip(rec) or ExpenseTip(rec)
        row.btnSold:Hide()
        row.btnIgnore:Hide()
      end
      row:Show()
    else
      row.item = nil
      row.cashEntry = nil
      row.dayRun = nil
      row.groupEntry = nil
      row.tip = nil
      row:Hide()
    end
  end

  if #list == 0 then
    if unsoldTab == "unsold" then
      unsoldFrame.empty:SetText(isToday and (C.dim .. "暂无未卖出物品（全部已变现或已核销）|r") or (C.dim .. "当日暂无副本记录|r"))
    elseif unsoldTab == "income" then
      unsoldFrame.empty:SetText(C.dim .. "当日暂无收入明细记录|r")
    elseif unsoldTab == "expense" then
      unsoldFrame.empty:SetText(C.dim .. "当日暂无支出明细记录|r")
    else
      unsoldFrame.empty:SetText(C.dim .. "当日暂无收支明细记录|r")
    end
    unsoldFrame.empty:Show()
  else
    unsoldFrame.empty:Hide()
  end
  if unsoldFrame.prevBtn.SetEnabled then unsoldFrame.prevBtn:SetEnabled(unsoldPage > 1) end
  if unsoldFrame.nextBtn.SetEnabled then unsoldFrame.nextBtn:SetEnabled(unsoldPage < pages) end
  unsoldFrame.pageTxt:SetText(string.format("%d/%d", unsoldPage, pages))
  local ignoredCount = 0
  for _ in pairs(DS.data.ignoredUnsold or {}) do
    ignoredCount = ignoredCount + 1
  end
  unsoldFrame.clearIgnore:SetShown(isToday and unsoldTab == "unsold" and ignoredCount > 0 and not allChars)
  if ignoredCount > 0 then
    unsoldFrame.clearIgnore:SetText(string.format("恢复已忽略(%d)", ignoredCount))
  end
end

function UI.ShowDayDetail(dayKey, initialTab)
  UI.dayDetailKey = dayKey
  return UI.ShowUnsold(initialTab or "all", true)
end

function UI.ShowUnsold(initialTab, keepDayKey)
  if initialTab then
    unsoldTab = initialTab
    unsoldPage = 1
  end
  if not keepDayKey then
    UI.dayDetailKey = nil
  end
  if not unsoldFrame then
    unsoldFrame = ModalPanel("CHGoldStatsUnsoldFrame", 640, 484, C.gold .. "今日收支明细|r", "unsoldPos")
    unsoldFrame.summary = AddText(unsoldFrame, "", 18, 44, 604, 20, FS_SMALL)
    local catTrack = CreateFrame("Frame", nil, unsoldFrame)
    catTrack:SetPoint("TOPLEFT", unsoldFrame, "TOPLEFT", 18, -65)
    catTrack:SetSize(604, 5)
    Shade(catTrack, 0.13, 0.15, 0.21, 0.95)
    unsoldFrame.catTrack = catTrack
    unsoldFrame.catSegs = {}
    for sIdx = 1, 6 do
      local seg = catTrack:CreateTexture(nil, "ARTWORK")
      seg:SetHeight(5)
      seg:SetWidth(1)
      seg:Hide()
      unsoldFrame.catSegs[sIdx] = seg
    end
    unsoldFrame.kindIn = AddText(unsoldFrame, "", 18, 73, 604, 18, FS_SMALL)
    unsoldFrame.kindOut = AddText(unsoldFrame, "", 18, 92, 604, 18, FS_SMALL)
    unsoldFrame.tabs = {}
    local tabDefs = {
      { key = "all", text = "全部收支", x = 18 },
      { key = "income", text = "收入明细", x = 148 },
      { key = "expense", text = "支出明细", x = 278 },
      { key = "unsold", text = "待售物品", x = 408 },
    }
    for _, td in ipairs(tabDefs) do
      local tb = Button(unsoldFrame, td.text, 122, 24, function()
        unsoldTab = td.key
        unsoldPage = 1
        RefreshUnsoldUI()
      end)
      tb:SetPoint("TOPLEFT", unsoldFrame, "TOPLEFT", td.x, -116)
      tb.key = td.key
      local ul = tb:CreateTexture(nil, "OVERLAY")
      ul:SetPoint("BOTTOMLEFT", tb, "BOTTOMLEFT", 6, 1)
      ul:SetPoint("BOTTOMRIGHT", tb, "BOTTOMRIGHT", -6, 1)
      ul:SetHeight(2)
      ul:SetColorTexture(1, 0.82, 0.18, 1)
      ul:Hide()
      tb.underline = ul
      unsoldFrame.tabs[#unsoldFrame.tabs + 1] = tb
    end
    unsoldFrame.tipLine = AddText(unsoldFrame, "", 18, 146, 604, 18, FS_SMALL)
    Rule(unsoldFrame, 18, 166, 604, C.border[1], C.border[2], C.border[3], 0.35)
    unsoldFrame.rows = {}
    for i = 1, UNSOLD_ROWS do
      local y = 172 + (i - 1) * 26
      local row = CreateFrame("Frame", nil, unsoldFrame)
      row:SetPoint("TOPLEFT", unsoldFrame, "TOPLEFT", 18, -y)
      row:SetSize(604, 24)
      row:EnableMouse(true)
      row:SetScript("OnEnter", function(self)
        if self.tip then ShowTip(self) end
      end)
      row:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
      end)
      row:SetScript("OnMouseUp", function(_, btn)
        if btn == "LeftButton" then
          if row.item then
            OpenItemPopup(row.item.id)
          elseif row.dayRun then
            UI.ShowRunDetail(row.dayRun, false)
          elseif row.groupEntry then
            unsoldTab = row.groupEntry.isIncome and "income" or "expense"
            unsoldPage = 1
            HideTip()
            RefreshUnsoldUI()
          elseif row.cashEntry and row.cashEntry.rec then
            local id = ExtractCashItemID(row.cashEntry.rec)
            if id then OpenItemPopup(id) end
          end
        elseif btn == "RightButton" and row.cashEntry and row.cashEntry.rec then
          local rec = row.cashEntry.rec
          if rec.char then
            DS.Print("跨角色总览模式下无法直接删除，请先切换为「当前角色」再操作。")
            return
          end
          if not (type(IsShiftKeyDown) == "function" and IsShiftKeyDown()) then
            DS.Print("按住 Shift + 右键可删除该条记录（防止误删）。")
            return
          end
          local ok = row.cashEntry.isIncome and DS.DeleteIncome(rec) or DS.DeleteExpense(rec)
          if ok then
            HideTip()
            DS.Print("已删除该条明细记录，台账已同步修正。")
          end
        end
      end)
      row.time = AddText(row, "", 0, 3, 46, 18, FS_SMALL)
      row.cat = AddText(row, "", 48, 3, 76, 18, FS_SMALL)
      row.name = AddText(row, "", 128, 3, 332, 18, FS_SMALL)
      row.price = AddText(row, "", 466, 3, 134, 18, FS_SMALL, "RIGHT")
      row.btnSold = Button(row, "核销", 48, 20, function()
        if row.item then
          DS.NoteSoldItem(row.item.id, row.item.count or 1)
          DS.Refresh()
        end
      end)
      row.btnSold:SetPoint("RIGHT", row, "RIGHT", -54, 0)
      row.btnIgnore = Button(row, "忽略", 48, 20, function()
        if row.item then
          DS.IgnoreUnsoldItem(row.item.id, true)
        end
      end)
      row.btnIgnore:SetPoint("RIGHT", row, "RIGHT", 0, 0)
      unsoldFrame.rows[i] = row
    end
    unsoldFrame.empty = AddText(unsoldFrame, "", 18, 268, 604, 24, FS_SMALL, "CENTER")
    unsoldFrame.prevBtn = Button(unsoldFrame, "上一页", 64, 24, function()
      unsoldPage = math.max(1, unsoldPage - 1)
      RefreshUnsoldUI()
    end)
    unsoldFrame.prevBtn:SetPoint("BOTTOMLEFT", unsoldFrame, "BOTTOMLEFT", 18, 14)
    unsoldFrame.pageTxt = AddText(unsoldFrame, "1/1", 88, 446, 56, 20, FS_SMALL, "CENTER")
    unsoldFrame.nextBtn = Button(unsoldFrame, "下一页", 64, 24, function()
      unsoldPage = unsoldPage + 1
      RefreshUnsoldUI()
    end)
    unsoldFrame.nextBtn:SetPoint("BOTTOMLEFT", unsoldFrame, "BOTTOMLEFT", 150, 14)
    unsoldFrame.clearIgnore = Button(unsoldFrame, "恢复已忽略", 120, 24, function()
      if DS.data then
        DS.data.ignoredUnsold = {}
        DS.Refresh()
      end
    end)
    unsoldFrame.clearIgnore:SetPoint("BOTTOMRIGHT", unsoldFrame, "BOTTOMRIGHT", -18, 14)
    BindWheelPaging(unsoldFrame, function(step)
      unsoldPage = math.max(1, unsoldPage + step)
      RefreshUnsoldUI()
    end)
  end
  CloseOtherSubModals("unsold")
  RefreshUnsoldUI()
  unsoldFrame:Show()
  return unsoldFrame
end

-- 本次副本收支明细弹窗：点击主窗口右上角「当前/最近副本」卡片弹出
-- 支持 4 个页签：收支流水 / 收入明细 / 支出明细 / 拾取与首领
UI.runDetailState = UI.runDetailState or { tab = "all", page = 1, target = nil, isLive = false }

local function CollectRunCash(target, isLive, now)
  local startAt = target.startedAt or target.at or 0
  local secs = isLive and DS.Elapsed(target) or (target.secs or 0)
  local endAt = isLive and now or (target.endAt or (startAt + secs))
  local runName = target.name or ""
  local vendorWin = math.max(60, tonumber(DS.db and DS.db.settings and DS.db.settings.vendorWindow) or 300)
  local incs, exps = {}, {}
  local incSum, expSum = 0, 0
  local function match(rec)
    local at = tonumber(rec and rec.at) or 0
    if at <= 0 then return false end
    if at >= startAt - 5 and at <= endAt + 15 then
      return true
    end
    if runName ~= "" and rec.zone == runName and at >= startAt - 5 and at <= endAt + vendorWin then
      return true
    end
    return false
  end
  for _, rec in ipairs(DS.data and DS.data.incomes or {}) do
    if match(rec) then
      incs[#incs + 1] = rec
      incSum = incSum + (tonumber(rec.amount) or 0)
    end
  end
  for _, rec in ipairs(DS.data and DS.data.expenses or {}) do
    if match(rec) then
      exps[#exps + 1] = rec
      expSum = expSum + (tonumber(rec.amount) or 0)
    end
  end
  return incs, exps, incSum, expSum, startAt, endAt, secs
end

local function CollectRunLootAndBoss(target, isLive)
  local items = {}
  if isLive then
    for id, cnt in pairs(target.items or {}) do
      local n = tonumber(cnt) or 0
      if n > 0 then
        local unit = (DS.ItemPrice and DS.ItemPrice(id)) or (DS.MarketPrice and DS.MarketPrice(id)) or 0
        items[#items + 1] = {
          kind = "item",
          id = tonumber(id) or id,
          count = n,
          total = unit * n,
          unit = unit,
        }
      end
    end
  else
    for _, it in ipairs(target.items or {}) do
      if type(it) == "table" and it[1] then
        local n = tonumber(it[2]) or 1
        local tot = tonumber(it[3]) or 0
        items[#items + 1] = {
          kind = "item",
          id = tonumber(it[1]) or it[1],
          count = n,
          total = tot,
          unit = n > 0 and math.floor(tot / n + 0.5) or tot,
        }
      end
    end
  end
  table.sort(items, function(a, b)
    if (a.total or 0) ~= (b.total or 0) then
      return (a.total or 0) > (b.total or 0)
    end
    return (a.count or 0) > (b.count or 0)
  end)
  local bosses = {}
  if type(target.bossKills) == "table" and #target.bossKills > 0 then
    for _, bk in ipairs(target.bossKills) do
      bosses[#bosses + 1] = {
        kind = "boss",
        name = bk.name or bk.boss or "首领",
        secs = tonumber(bk.secs) or 0,
        isRecord = bk.isRecord == true,
      }
    end
  elseif type(target.bossNames) == "table" and #target.bossNames > 0 then
    for _, bn in ipairs(target.bossNames) do
      bosses[#bosses + 1] = { kind = "boss", name = tostring(bn), secs = 0, isRecord = false }
    end
  end
  return items, bosses
end

UI.RefreshRunDetail = function()
  local f = UI.runDetailFrame
  local st = UI.runDetailState
  if not f or not DS.data then return end
  local target = st.target
  local isLive = st.isLive and (DS.data.current == target)
  if not target then
    if DS.data.current then
      target = DS.data.current
      isLive = true
    else
      target = DS.last or (DS.data.runs and DS.data.runs[#DS.data.runs]) or nil
      isLive = false
    end
    st.target, st.isLive = target, isLive
  end
  if not target then
    f:Hide()
    return
  end
  local now = time()
  local incs, exps, incSum, expSum, startAt, endAt, secs = CollectRunCash(target, isLive, now)
  local figs = DS.Figures(target, secs)
  local realInc = math.max(figs.real or 0, incSum)
  local net = realInc - expSum
  local gph = secs >= 60 and math.floor(realInc * 3600 / secs + 0.5) or 0
  local lootItems, bossRows = CollectRunLootAndBoss(target, isLive)

  local stateTag = isLive and (C.green .. "（进行中）|r") or (C.dim .. "（已结束）|r")
  if f.title then
    f.title:SetText(C.gold .. DS.RunTitle(target) .. "|r " .. stateTag)
  end
  f.summary:SetText(string.format(
    "用时 %s%s|r   收入 %s+%s|r   支出 %s-%s|r   净余 %s   拾取参考 %s+%s|r",
    C.gold, DS.Clock(secs),
    C.green, DS.Money(realInc),
    C.red, DS.Money(expSum),
    CoinText(net),
    C.gold, DS.Money(figs.loot or 0)))
  local timeSpan = string.format("%s ～ %s", date("%m-%d %H:%M", startAt), isLive and "至今" or date("%H:%M", endAt))
  local detailParts = {
    timeSpan,
    string.format("直接拾取 %s", DS.Money(figs.coin or 0)),
  }
  if (figs.quest or 0) > 0 then
    detailParts[#detailParts + 1] = string.format("任务 %s", DS.Money(figs.quest))
  end
  if gph > 0 then
    detailParts[#detailParts + 1] = string.format("时薪 %s/时", DS.Money(gph))
  end
  detailParts[#detailParts + 1] = string.format("首领 %d", tonumber(target.bosses) or #bossRows)
  f.subSummary:SetText(C.dim .. table.concat(detailParts, "  ·  ") .. "|r")

  if f.tabs then
    local grpList = type(target.group) == "table" and target.group or {}
    local counts = {
      all = #incs + #exps,
      income = #incs,
      expense = #exps,
      loot = #lootItems + #bossRows,
      group = #grpList,
    }
    local names = {
      all = "收支",
      income = "收入",
      expense = "支出",
      loot = "掉落首领",
      group = "队友",
    }
    for _, td in ipairs(f.tabs) do
      local active = (td.key == st.tab)
      local txt = string.format("%s (%d)", names[td.key], counts[td.key] or 0)
      td:SetText(active and (C.gold .. txt .. "|r") or txt)
      if td.label and td.label.SetTextColor then
        td.label:SetTextColor(active and 1 or 0.78, active and 0.82 or 0.82, active and 0.18 or 0.88, 1)
      end
      if td.underline then
        td.underline:SetShown(active)
      end
    end
  end

  local list = {}
  if st.tab == "loot" then
    for _, b in ipairs(bossRows) do list[#list + 1] = b end
    for _, it in ipairs(lootItems) do list[#list + 1] = it end
    f.tipLine:SetText(C.dim .. "首领耗时与拾取估价 · 左键点击物品查看属性|r")
  elseif st.tab == "group" then
    for idx, m in ipairs(type(target.group) == "table" and target.group or {}) do
      list[#list + 1] = { idx = idx, name = m.name or "?", class = m.class }
    end
    f.tipLine:SetText(C.dim .. "本趟共同战斗过的队友（按进本与中途换人自动去重记录）|r")
  else
    if st.tab == "all" or st.tab == "income" then
      for _, rec in ipairs(incs) do
        list[#list + 1] = { isIncome = true, rec = rec, at = rec.at or 0 }
      end
    end
    if st.tab == "all" or st.tab == "expense" then
      for _, rec in ipairs(exps) do
        list[#list + 1] = { isIncome = false, rec = rec, at = rec.at or 0 }
      end
    end
    table.sort(list, function(a, b) return (a.at or 0) > (b.at or 0) end)
    f.tipLine:SetText(C.dim .. "含出本后同轮卖店/修装 · 左键看物品 · Shift+右键删单条|r")
  end

  local pages = math.max(1, math.ceil(#list / UNSOLD_ROWS))
  if st.page > pages then st.page = pages end
  if st.page < 1 then st.page = 1 end
  local startIdx = (st.page - 1) * UNSOLD_ROWS
  for i = 1, UNSOLD_ROWS do
    local row = f.rows[i]
    local entry = list[startIdx + i]
    if entry then
      row.tip, row.itemID, row.cashEntry = nil, nil, nil
      if st.tab == "group" then
        local hex = DS.ClassHex and DS.ClassHex(entry.class) or C.white
        local clsLbl = DS.ClassLabel and DS.ClassLabel(entry.class) or "未知"
        local roleTag = (target.type == "raid") and "团本" or "小队"
        row.time:SetText(C.dim .. ("#" .. tostring(entry.idx)) .. "|r")
        row.cat:SetText(hex .. clsLbl .. "|r")
        row.name:SetText(hex .. tostring(entry.name) .. "|r")
        row.price:SetText(C.grey .. roleTag .. "队友|r")
        row.tip = {
          hex .. tostring(entry.name) .. "|r",
          "职业：" .. hex .. clsLbl .. "|r",
          C.dim .. "（可在主界面「历史」搜索框直接搜队友名或职业）|r",
        }
      elseif st.tab == "loot" then
        if entry.kind == "boss" then
          row.time:SetText("|TInterface\\TargetingFrame\\UI-TargetingFrame-Skull:12:12:0:0|t " .. C.orange .. "首领|r")
          row.cat:SetText(entry.isRecord and (C.gold .. "★新纪录|r") or (C.dim .. "击杀|r"))
          row.name:SetText(C.white .. entry.name .. "|r")
          row.price:SetText((entry.secs or 0) > 0 and (C.gold .. DS.Clock(entry.secs) .. "|r") or (C.dim .. "--:--|r"))
        else
          row.itemID = entry.id
          row.time:SetText(UI.IconTag("Interface\\Icons\\INV_Misc_Bag_10", 12) .. C.blue .. "掉落|r")
          row.cat:SetText(C.dim .. ("×" .. tostring(entry.count or 1)) .. "|r")
          row.name:SetText(DS.ItemIconTag(entry.id, 15) .. DS.ItemName(entry.id))
          row.price:SetText((entry.total or 0) > 0 and (C.gold .. DS.Money(entry.total) .. "|r") or (C.dim .. "无估价|r"))
          row.tip = {
            DS.ItemIconTag(entry.id, 14) .. DS.ItemName(entry.id) .. string.format(" ×%d", entry.count or 1),
            (entry.unit or 0) > 0 and ("参考单价：" .. DS.Money(entry.unit)) or "暂无估价",
            (entry.total or 0) > 0 and ("合计参考：" .. DS.Money(entry.total)) or "",
            C.dim .. "左键点击查看物品属性|r",
          }
        end
      else
        local rec = entry.rec
        local isInc = entry.isIncome
        local label = isInc and (DS.INCOME_LABEL[rec.kind] or "其他收入") or (DS.EXPENSE_LABEL[rec.kind] or "其他花费")
        row.cashEntry = entry
        row.itemID = ExtractCashItemID(rec)
        row.time:SetText(C.dim .. date("%H:%M", rec.at or now) .. "|r")
        row.cat:SetText(KindBadge(rec.kind, isInc, true))
        row.name:SetText(CleanCashDetail(DS.ResolveItemText(rec.detail or label), rec.kind, isInc, rec.zone))
        row.price:SetText(CoinText(isInc and (rec.amount or 0) or -(rec.amount or 0)))
        row.tip = isInc and IncomeTip(rec) or ExpenseTip(rec)
      end
      row:Show()
    else
      row.tip, row.itemID, row.cashEntry = nil, nil, nil
      row:Hide()
    end
  end

  if #list == 0 then
    if st.tab == "loot" then
      f.empty:SetText(C.dim .. "本趟暂无掉落或首领记录|r")
    elseif st.tab == "group" then
      f.empty:SetText(C.dim .. "本趟为单人刷本，或为旧版本未记录队友的历史记录|r")
    elseif st.tab == "income" then
      f.empty:SetText(C.dim .. "本趟时段内暂无逐笔收入记录|r")
    elseif st.tab == "expense" then
      f.empty:SetText(C.dim .. "本趟时段内暂无支出记录|r")
    else
      f.empty:SetText(C.dim .. "本趟时段内暂无逐笔收支记录|r")
    end
    f.empty:Show()
  else
    f.empty:Hide()
  end
  if f.prevBtn.SetEnabled then f.prevBtn:SetEnabled(st.page > 1) end
  if f.nextBtn.SetEnabled then f.nextBtn:SetEnabled(st.page < pages) end
  f.pageTxt:SetText(string.format("%d/%d", st.page, pages))
end

function UI.ShowRunDetail(runOrRec, isLive)
  if not DS.data then return nil end
  local target = runOrRec
  local live = isLive == true
  if not target then
    if DS.data.current then
      target, live = DS.data.current, true
    else
      target, live = DS.last or (DS.data.runs and DS.data.runs[#DS.data.runs]), false
    end
  end
  if not target then
    DS.Print("还没有副本记录可查看。")
    return nil
  end
  UI.runDetailState.target = target
  UI.runDetailState.isLive = live
  UI.runDetailState.tab = "all"
  UI.runDetailState.page = 1
  if not UI.runDetailFrame then
    local f = ModalPanel("CHGoldStatsRunDetailFrame", 640, 486, C.gold .. "本次副本收支|r", "runDetailPos")
    f.summary = AddText(f, "", 18, 44, 604, 20, FS_SMALL)
    f.subSummary = AddText(f, "", 18, 66, 604, 18, FS_SMALL)
    f.tabs = {}
    local defs = {
      { key = "all", text = "收支", x = 18 },
      { key = "income", text = "收入", x = 140 },
      { key = "expense", text = "支出", x = 262 },
      { key = "loot", text = "掉落首领", x = 384 },
      { key = "group", text = "队友", x = 506 },
    }
    for _, td in ipairs(defs) do
      local tb = Button(f, td.text, 114, 24, function()
        UI.runDetailState.tab = td.key
        UI.runDetailState.page = 1
        UI.RefreshRunDetail()
      end)
      tb:SetPoint("TOPLEFT", f, "TOPLEFT", td.x, -92)
      tb.key = td.key
      local ul = tb:CreateTexture(nil, "OVERLAY")
      ul:SetPoint("BOTTOMLEFT", tb, "BOTTOMLEFT", 6, 1)
      ul:SetPoint("BOTTOMRIGHT", tb, "BOTTOMRIGHT", -6, 1)
      ul:SetHeight(2)
      ul:SetColorTexture(1, 0.82, 0.18, 1)
      ul:Hide()
      tb.underline = ul
      f.tabs[#f.tabs + 1] = tb
    end
    f.tipLine = AddText(f, "", 18, 122, 604, 18, FS_SMALL)
    Rule(f, 18, 144, 604, C.border[1], C.border[2], C.border[3], 0.35)
    f.rows = {}
    for i = 1, UNSOLD_ROWS do
      local y = 152 + (i - 1) * 27
      local row = CreateFrame("Frame", nil, f)
      row:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -y)
      row:SetSize(604, 24)
      row:EnableMouse(true)
      row:SetScript("OnEnter", function(self)
        if self.tip then ShowTip(self) end
      end)
      row:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
      end)
      row:SetScript("OnMouseUp", function(_, btn)
        if btn == "LeftButton" then
          if row.itemID then
            OpenItemPopup(row.itemID)
          end
        elseif btn == "RightButton" and row.cashEntry and row.cashEntry.rec then
          local rec = row.cashEntry.rec
          if rec.char then
            DS.Print("跨角色总览模式下无法直接删除，请先切换为「当前角色」再操作。")
            return
          end
          if not (type(IsShiftKeyDown) == "function" and IsShiftKeyDown()) then
            DS.Print("按住 Shift + 右键可删除该条记录（防止误删）。")
            return
          end
          local ok = row.cashEntry.isIncome and DS.DeleteIncome(rec) or DS.DeleteExpense(rec)
          if ok then
            HideTip()
            DS.Print("已删除该条明细记录，台账已同步修正。")
          end
        end
      end)
      row.time = AddText(row, "", 0, 3, 46, 18, FS_SMALL)
      row.cat = AddText(row, "", 48, 3, 76, 18, FS_SMALL)
      row.name = AddText(row, "", 128, 3, 332, 18, FS_SMALL)
      row.price = AddText(row, "", 466, 3, 134, 18, FS_SMALL, "RIGHT")
      f.rows[i] = row
    end
    f.empty = AddText(f, "", 18, 260, 604, 24, FS_SMALL, "CENTER")
    f.prevBtn = Button(f, "上一页", 64, 24, function()
      UI.runDetailState.page = math.max(1, UI.runDetailState.page - 1)
      UI.RefreshRunDetail()
    end)
    f.prevBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 18, 14)
    f.pageTxt = AddText(f, "1/1", 88, 448, 56, 20, FS_SMALL, "CENTER")
    f.nextBtn = Button(f, "下一页", 64, 24, function()
      UI.runDetailState.page = UI.runDetailState.page + 1
      UI.RefreshRunDetail()
    end)
    f.nextBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 150, 14)
    BindWheelPaging(f, function(step)
      UI.runDetailState.page = math.max(1, UI.runDetailState.page + step)
      UI.RefreshRunDetail()
    end)
    UI.runDetailFrame = f
  end
  CloseOtherSubModals("runDetail")
  UI.RefreshRunDetail()
  UI.runDetailFrame:Show()
  return UI.runDetailFrame
end

-- 银行/邮箱高价值物品物价波动与材料总价值监控弹窗
local bankState = { page = 1, filter = "all", query = "", sortCol = nil, sortAsc = false, charKey = nil }
local BANK_ROWS = 10
local BANK_FILTERS = { "all", "alert", "mat" }
local BANK_FILTER_LABEL = { all = "全部", alert = "仅波动", mat = "仅材料" }

RefreshBankUI = function()
  if not bankFrame or not DS.data or not DS.BankSummary then
    return
  end
  local ck = bankState.charKey
  local useAll = (ck == "all") or (ck == nil and allChars)
  local filterKey = (ck and ck ~= "all") and ck or nil
  local bs = DS.BankSummary(useAll, nil, filterKey)
  if bankFrame.charBtn then
    if filterKey then
      local short = DS.DisplayCharName and DS.DisplayCharName(filterKey) or filterKey
      bankFrame.charBtn:SetText("角色：" .. DS.Cut(short, 9))
    elseif useAll then
      bankFrame.charBtn:SetText("角色：全部角色")
    else
      bankFrame.charBtn:SetText("角色：当前角色")
    end
  end
  local itemTotalAll = (bs.bankAllTotal or 0) + (bs.bagAllTotal or 0) + (bs.mailAllTotal or 0)
  bankFrame.summary1:SetText(L(string.format(
    "%s■ 现金|r %s   %s■ 银行|r %s   %s■ 背包|r %s   %s■ 邮箱|r %s   %s总资产|r %s%s|r",
    C.gold, DS.MoneyIcon(bs.cashGold or 0, false, 10),
    C.blue, DS.MoneyIcon(bs.bankAllTotal or 0, false, 10),
    C.green, DS.MoneyIcon(bs.bagAllTotal or 0, false, 10),
    C.purple, DS.MoneyIcon(bs.mailAllTotal or 0, false, 10),
    C.gold, C.gold, DS.MoneyIcon(bs.totalAssetsValue or 0, false, 11))))
  bankFrame.summary3:SetText(L(string.format(
    "材料合计 %s%s|r   物品总值 %s%s|r",
    C.green, DS.MoneyIcon(bs.totalMatValue or 0, false, 10),
    C.white, DS.MoneyIcon(itemTotalAll, false, 10))))
  if bankFrame.assetBarSegs and bankFrame.assetBarTrack then
    local cash = math.max(0, bs.cashGold or 0)
    local bV = math.max(0, bs.bankAllTotal or 0)
    local bgV = math.max(0, bs.bagAllTotal or 0)
    local mV = math.max(0, bs.mailAllTotal or 0)
    local sum = math.max(1, cash + bV + bgV + mV)
    local trackW = 744
    local vals = { cash, bV, bgV, mV }
    local xOff = 0
    for idx = 1, 4 do
      local seg = bankFrame.assetBarSegs[idx]
      local w = math.floor(trackW * (vals[idx] / sum))
      if vals[idx] > 0 and w < 4 then w = 4 end
      if xOff + w > trackW then w = math.max(0, trackW - xOff) end
      seg:ClearAllPoints()
      seg:SetPoint("LEFT", bankFrame.assetBarTrack, "LEFT", xOff, 0)
      seg:SetWidth(math.max(1, w))
      seg:SetShown(w > 0)
      xOff = xOff + w
    end
  end
  local s = DS.db and DS.db.settings or {}
  local minG = tonumber(s.bankAlertMinGold) or 5
  local pctT = tonumber(s.bankAlertPct) or 20
  local updatedText = bs.updatedAt and date("%m-%d %H:%M", bs.updatedAt) or "未扫描"
  local ah = DS.AuctionDataStatus and DS.AuctionDataStatus()
  local ahWarn = (ah and ah.stale) and string.format(" |cffffaa33(AH %d天未更新)|r", ah.days or 3) or ""
  bankFrame.summary2:SetText(L(string.format(
    "阈值 %d金/±%d%% · 更新 %s%s", minG, pctT, updatedText, ahWarn)))

  local qLower = (bankState.query and bankState.query ~= "") and bankState.query:lower() or nil
  local list = {}
  for _, it in ipairs(bs.items or {}) do
    if bankState.filter == "all"
      or (bankState.filter == "alert" and it.isAlert)
      or (bankState.filter == "mat" and it.isMat) then
      if not qLower then
        list[#list + 1] = it
      else
        local nm = (tostring(DS.ItemName(it.id) or "") .. " " .. tostring(it.name or "")):lower()
        if nm:find(qLower, 1, true) then
          list[#list + 1] = it
        end
      end
    end
  end
  if bankState.sortCol then
    local sc, asc = bankState.sortCol, bankState.sortAsc
    table.sort(list, function(a, b)
      local va, vb
      if sc == 1 then va, vb = tostring(DS.ItemName(a.id) or ""), tostring(DS.ItemName(b.id) or "")
      elseif sc == 2 then va, vb = (a.bankCount or 0) + (a.mailCount or 0), (b.bankCount or 0) + (b.mailCount or 0)
      elseif sc == 3 then va, vb = a.unitPrice or 0, b.unitPrice or 0
      elseif sc == 4 then va, vb = a.diff or 0, b.diff or 0
      else va, vb = a.totalPrice or 0, b.totalPrice or 0 end
      if va == vb then return false end
      if asc then return va < vb else return va > vb end
    end)
  end
  if bankFrame.sortHeaders then
    for idx, hb in ipairs(bankFrame.sortHeaders) do
      hb:UpdateArrow(bankState.sortCol == idx, bankState.sortAsc)
    end
  end
  local pages = math.max(1, math.ceil(#list / BANK_ROWS))
  if bankState.page > pages then bankState.page = pages end
  if bankState.page < 1 then bankState.page = 1 end
  local startIdx = (bankState.page - 1) * BANK_ROWS
  for i = 1, BANK_ROWS do
    local row = bankFrame.rows[i]
    local item = list[startIdx + i]
    if item then
      row.item = item
      if row.icon then
        local tex
        if type(C_Item) == "table" and type(C_Item.GetItemIconByID) == "function" then
          local ok, res = pcall(C_Item.GetItemIconByID, item.id)
          if ok and res then tex = res end
        end
        if not tex and type(GetItemIcon) == "function" then
          local ok, res = pcall(GetItemIcon, item.id)
          if ok and res then tex = res end
        end
        if tex then
          row.icon:SetTexture(tex)
          row.icon:Show()
        else
          row.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
          row.icon:Show()
        end
        if row.iconEdges and DS.ItemQualityColor then
          local qr, qg, qb = DS.ItemQualityColor(item.id)
          SetBorderColor(row.iconEdges, qr, qg, qb, 0.90)
        end
      end
      row.name:SetText(DS.ItemName(item.id))
      local bCnt, mCnt = item.bankCount or 0, item.mailCount or 0
      local bankIco = UI.IconTag("Interface\\Icons\\INV_Box_01", 12)
      local mailIco = "|TInterface\\Minimap\\Tracking\\Mailbox:13:13:0:0|t "
      if bCnt > 0 and mCnt > 0 then
        row.qty:SetText(string.format("%s%s%d %s%d|r", bankIco, C.gold, bCnt, mailIco, mCnt))
      elseif mCnt > 0 then
        row.qty:SetText(string.format("%s%s×%d|r", mailIco, C.gold, mCnt))
      else
        row.qty:SetText(string.format("%s%s×%d|r", bankIco, C.gold, bCnt))
      end
      local diff = tonumber(item.diff) or 0
      local pct = tonumber(item.pct)
      local chgStr
      if row.chgBg then row.chgBg:Hide() end
      if math.abs(diff) >= 100 then
        local up = diff > 0
        local col = up and C.green or C.red
        local arrow = up and "▲" or "▼"
        if pct and math.abs(pct) >= 0.5 then
          chgStr = string.format("%s%s %+.1f%%|r", col, arrow, pct)
        else
          chgStr = string.format("%s%s %s|r", col, arrow, DS.MoneyIcon(diff, true, 10))
        end
        if row.chgBg and item.isAlert then
          row.chgBg:SetColorTexture(up and 0.15 or 0.85, up and 0.75 or 0.22, up and 0.30 or 0.25, 0.20)
          row.chgBg:Show()
        end
      elseif item.hasCost then
        chgStr = C.dim .. "持平|r"
      else
        chgStr = C.dim .. "—|r"
      end
      row.unit:SetText(DS.MoneyIcon(item.unitPrice or 0, false, 10))
      row.chg:SetText(chgStr)
      row.total:SetText(C.gold .. DS.MoneyIcon(item.totalPrice or 0, false, 10) .. "|r")
      local tipLines = {
        DS.ItemName(item.id),
        string.format("当前单价：%s%s|r (%s)", C.gold, DS.Money(item.unitPrice or 0), L(item.sourceLabel or "估价")),
      }
      if item.basePrice and item.basePrice > 0 then
        local refName = item.hasCost and "买入成本" or "基准参考价"
        tipLines[#tipLines + 1] = string.format("%s：%s", refName, DS.Money(item.basePrice))
        if math.abs(diff) >= 100 then
          local col = diff > 0 and C.green or C.red
          local verb = diff > 0 and "增值" or "贬值"
          local sign = diff > 0 and "+" or ""
          tipLines[#tipLines + 1] = string.format("%s%s：%s (%s%.1f%%)|r", col, verb, DS.Money(diff, true), sign, item.pct or 0)
        end
      end
      row.tip = tipLines
      row.btnReset:SetShown(not useAll and (not filterKey or filterKey == (DS.CharKey and DS.CharKey())))
      row:Show()
    else
      row.item = nil
      row:Hide()
    end
  end
  bankFrame.empty:SetShown(#list == 0)
  bankFrame.filterBtn:SetText("筛选：" .. (BANK_FILTER_LABEL[bankState.filter] or "全部"))
  bankFrame.minGoldBtn:SetText(string.format("阈值：%d金", minG))
  if bankFrame.prevBtn.SetEnabled then bankFrame.prevBtn:SetEnabled(bankState.page > 1) end
  if bankFrame.nextBtn.SetEnabled then bankFrame.nextBtn:SetEnabled(bankState.page < pages) end
  bankFrame.pageTxt:SetText(string.format("%d/%d", bankState.page, pages))
end

function UI.ShowBank()
  DS.priceCache = {}
  if not bankFrame then
    bankFrame = ModalPanel("CHGoldStatsBankFrame", 780, 496, C.gold .. "资产监控|r", "bankPos")
    AttachModalNav(bankFrame, "bank")
    BindWheelPaging(bankFrame, function(step)
      bankState.page = math.max(1, bankState.page + step)
      RefreshBankUI()
    end)
    bankFrame.summary1 = AddText(bankFrame, "", 18, 44, 744, 18, FS_SMALL)
    bankFrame.assetBarTrack = CreateFrame("Frame", nil, bankFrame)
    bankFrame.assetBarTrack:SetPoint("TOPLEFT", bankFrame, "TOPLEFT", 18, -64)
    bankFrame.assetBarTrack:SetSize(744, 6)
    Shade(bankFrame.assetBarTrack, 0.12, 0.14, 0.20, 0.95)
    bankFrame.assetBarSegs = {}
    local bankSegCols = { { 0.95, 0.78, 0.25 }, { 0.30, 0.72, 0.96 }, { 0.22, 0.82, 0.45 }, { 0.72, 0.45, 0.96 } }
    for sIdx = 1, 4 do
      local seg = bankFrame.assetBarTrack:CreateTexture(nil, "ARTWORK")
      seg:SetHeight(6)
      seg:SetWidth(1)
      seg:SetColorTexture(bankSegCols[sIdx][1], bankSegCols[sIdx][2], bankSegCols[sIdx][3], 0.95)
      seg:Hide()
      bankFrame.assetBarSegs[sIdx] = seg
    end
    bankFrame.summary3 = AddText(bankFrame, "", 18, 72, 356, 16, FS_SMALL)
    bankFrame.summary2 = AddText(bankFrame, "", 18, 90, 356, 18, FS_SMALL)
    bankFrame.searchBox = CreateSearchBox(bankFrame, 378, 86, 152, "搜索物品...", function(q)
      bankState.query = q
      bankState.page = 1
      RefreshBankUI()
    end)
    bankFrame.charBtn = Button(bankFrame, "角色：全部", 132, 22, function()
      local cl = DS.BankCharList and DS.BankCharList() or {}
      local order = { "all" }
      for _, c in ipairs(cl) do
        order[#order + 1] = c.key
      end
      local cur = bankState.charKey or (allChars and "all" or (DS.CharKey and DS.CharKey()) or "all")
      local nextIdx = 1
      for i, k in ipairs(order) do
        if k == cur then
          nextIdx = i % #order + 1
          break
        end
      end
      bankState.charKey = order[nextIdx]
      bankState.page = 1
      RefreshBankUI()
    end)
    bankFrame.charBtn:SetPoint("TOPLEFT", bankFrame, "TOPLEFT", 246, -86)
    AttachTip(bankFrame.charBtn, function()
      local lines = { C.gold .. "按角色筛选资产|r", "点击循环切换：全部角色 / 各个角色" }
      local cl = DS.BankCharList and DS.BankCharList() or {}
      for _, c in ipairs(cl) do
        local tag = c.isCur and (C.green .. " [当前]|r") or ""
        lines[#lines + 1] = string.format("  %s%s：现金 %s%s|r", c.name, tag, C.gold, DS.Money(c.cash or 0))
      end
      return lines
    end)
    bankFrame.minGoldBtn = Button(bankFrame, "阈值：5金", 92, 22, function()
      local s = DS.db and DS.db.settings
      if s then
        local cur = tonumber(s.bankAlertMinGold) or 5
        s.bankAlertMinGold = cur == 5 and 10 or (cur == 10 and 20 or 5)
        DS.Refresh()
      end
    end)
    bankFrame.minGoldBtn:SetPoint("TOPRIGHT", bankFrame, "TOPRIGHT", -136, -86)
    bankFrame.filterBtn = Button(bankFrame, "筛选：全部", 112, 22, function()
      local nextIdx = 1
      for i, k in ipairs(BANK_FILTERS) do
        if k == bankState.filter then
          nextIdx = i % #BANK_FILTERS + 1
          break
        end
      end
      bankState.filter = BANK_FILTERS[nextIdx]
      bankState.page = 1
      RefreshBankUI()
    end)
    bankFrame.filterBtn:SetPoint("TOPRIGHT", bankFrame, "TOPRIGHT", -16, -86)
    Rule(bankFrame, 18, 114, 744, C.border[1], C.border[2], C.border[3], 0.35)
    local function toggleBankSort(col)
      if bankState.sortCol == col then
        bankState.sortAsc = not bankState.sortAsc
      else
        bankState.sortCol = col
        bankState.sortAsc = false
      end
      bankState.page = 1
      RefreshBankUI()
    end
    bankFrame.sortHeaders = {
      MakeSortHeader(bankFrame, "物品", 18, 120, 260, false, function() toggleBankSort(1) end),
      MakeSortHeader(bankFrame, "库存(银/邮)", 282, 120, 82, true, function() toggleBankSort(2) end),
      MakeSortHeader(bankFrame, "当前单价", 368, 120, 112, true, function() toggleBankSort(3) end),
      MakeSortHeader(bankFrame, "增减/波动", 484, 120, 118, true, function() toggleBankSort(4) end),
      MakeSortHeader(bankFrame, "总值", 606, 120, 96, true, function() toggleBankSort(5) end),
    }
    bankFrame.rows = {}
    for i = 1, BANK_ROWS do
      local y = 142 + (i - 1) * 28
      local row = CreateFrame("Frame", nil, bankFrame)
      row:SetPoint("TOPLEFT", bankFrame, "TOPLEFT", 18, -y)
      row:SetSize(744, 24)
      row:EnableMouse(true)
      row:SetScript("OnMouseUp", function(_, btn)
        if btn == "LeftButton" and row.item then
          OpenItemPopup(row.item.id)
        end
      end)
      AttachTip(row, function() return row.tip end)
      Shade(row, 1, 1, 1, i % 2 == 0 and 0.035 or 0)
      local icoBox = CreateFrame("Frame", nil, row)
      icoBox:SetSize(22, 22)
      icoBox:SetPoint("LEFT", row, "LEFT", 0, 0)
      row.icon = icoBox:CreateTexture(nil, "ARTWORK")
      row.icon:SetPoint("TOPLEFT", icoBox, "TOPLEFT", 1, -1)
      row.icon:SetPoint("BOTTOMRIGHT", icoBox, "BOTTOMRIGHT", -1, 1)
      pcall(row.icon.SetTexCoord, row.icon, 0.08, 0.92, 0.08, 0.92)
      row.iconEdges = ThinBorder(icoBox, 0.55, 0.60, 0.70, 0.85)
      row.name = AddText(row, "", 28, 3, 234, 18, FS_SMALL)
      row.qty = AddText(row, "", 264, 3, 84, 18, FS_SMALL, "RIGHT")
      row.unit = AddText(row, "", 352, 3, 110, 18, FS_SMALL, "RIGHT")
      row.chgBg = row:CreateTexture(nil, "BORDER")
      row.chgBg:SetPoint("TOPLEFT", row, "TOPLEFT", 482, -2)
      row.chgBg:SetSize(102, 20)
      row.chgBg:Hide()
      row.chg = AddText(row, "", 466, 3, 118, 18, FS_SMALL, "RIGHT")
      row.total = AddText(row, "", 588, 3, 96, 18, FS_SMALL, "RIGHT")
      row.btnReset = Button(row, "重设", 46, 20, function()
        if row.item and DS.ResetBankBaseline then
          DS.ResetBankBaseline(row.item.id)
        end
      end)
      row.btnReset:SetPoint("RIGHT", row, "RIGHT", 0, 0)
      bankFrame.rows[i] = row
    end
    bankFrame.empty = AddText(bankFrame, C.dim .. "暂无库存记录（打开银行/邮箱自动扫描）", 18, 254, 744, 24, FS_SMALL, "CENTER")
    bankFrame.prevBtn = Button(bankFrame, "上一页", 64, 24, function()
      bankState.page = math.max(1, bankState.page - 1)
      RefreshBankUI()
    end)
    bankFrame.prevBtn:SetPoint("BOTTOMLEFT", bankFrame, "BOTTOMLEFT", 18, 14)
    bankFrame.pageTxt = AddText(bankFrame, "1/1", 88, 460, 56, 20, FS_SMALL, "CENTER")
    bankFrame.nextBtn = Button(bankFrame, "下一页", 64, 24, function()
      bankState.page = bankState.page + 1
      RefreshBankUI()
    end)
    bankFrame.nextBtn:SetPoint("BOTTOMLEFT", bankFrame, "BOTTOMLEFT", 150, 14)
    bankFrame.resetAll = Button(bankFrame, "重设全部基准", 118, 24, function()
      if DS.ResetBankBaseline then
        DS.ResetBankBaseline()
      end
    end)
    bankFrame.resetAll:SetPoint("BOTTOMRIGHT", bankFrame, "BOTTOMRIGHT", -18, 14)
  end
  CloseOtherSubModals("bank")
  RefreshBankUI()
  bankFrame:Show()
  return bankFrame
end

-- 配方制造实时利润榜弹窗（结合缓存配方材料成本与 AH 最新一口价，扣除 5% 手续费）
function UI.ShowCraftProfit()
  local f = UI.craftFrame
  if not f then
    f = ModalPanel("CHGoldStatsCraftProfitFrame", 820, 446, C.gold .. "配方利润榜|r", "craftProfitPos")
    AttachModalNav(f, "craft")
    f.page = 1
    f.onlyProfit = true
    f.onlyKnown = false
    f.query = ""
    f.sortCol = nil
    f.sortAsc = false
    BindWheelPaging(f, function(step)
      f.page = math.max(1, f.page + step)
      f.Refresh()
    end)
    f.summary = AddText(f, "", 18, 48, 300, 20, FS_SMALL)
    f.searchBox = CreateSearchBox(f, 340, 47, 220, "搜索配方...", function(q)
      f.query = q
      f.page = 1
      f.Refresh()
    end)
    f.toggleKnown = Button(f, "全部", 86, 24, function()
      f.onlyKnown = not f.onlyKnown
      f.page = 1
      f.Refresh()
    end)
    f.toggleKnown:SetPoint("TOPRIGHT", f, "TOPRIGHT", -114, -46)
    f.toggleProfit = Button(f, "仅看盈利", 92, 24, function()
      f.onlyProfit = not f.onlyProfit
      f.page = 1
      f.Refresh()
    end)
    f.toggleProfit:SetPoint("TOPRIGHT", f, "TOPRIGHT", -18, -46)
    Rule(f, 18, 76, 784, C.border[1], C.border[2], C.border[3], 0.35)

    local function toggleCraftSort(col)
      if f.sortCol == col then
        f.sortAsc = not f.sortAsc
      else
        f.sortCol = col
        f.sortAsc = false
      end
      f.page = 1
      f.Refresh()
    end
    f.sortHeaders = {
      MakeSortHeader(f, "配方成品", 22, 82, 336, false, function() toggleCraftSort(1) end),
      MakeSortHeader(f, "材料成本", 362, 82, 108, true, function() toggleCraftSort(2) end),
      MakeSortHeader(f, "AH最新价", 476, 82, 108, true, function() toggleCraftSort(3) end),
      MakeSortHeader(f, "扣5%净利", 590, 82, 108, true, function() toggleCraftSort(4) end),
      MakeSortHeader(f, "利润率", 704, 82, 86, true, function() toggleCraftSort(5) end),
    }
    Rule(f, 18, 102, 784, C.border[1], C.border[2], C.border[3], 0.25)

    f.rows = {}
    local CRAFT_ROWS = 10
    for i = 1, CRAFT_ROWS do
      local row = CreateFrame("Frame", nil, f)
      row:SetSize(784, 28)
      row:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -(106 + (i - 1) * 29))
      row:EnableMouse(true)
      row:SetScript("OnMouseUp", function(_, btn)
        if btn == "LeftButton" and row.item then
          OpenItemPopup(row.item.itemID)
        end
      end)
      Shade(row, 1, 1, 1, i % 2 == 0 and 0.04 or 0.015)
      row.bar = row:CreateTexture(nil, "BORDER")
      row.bar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -2)
      row.bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 2)
      row.bar:Hide()
      row.name = AddText(row, "", 4, 4, 336, 20, FS_BODY)
      row.cost = AddText(row, "", 344, 4, 108, 20, FS_BODY, "RIGHT")
      row.sell = AddText(row, "", 458, 4, 108, 20, FS_BODY, "RIGHT")
      row.profit = AddText(row, "", 572, 4, 108, 20, FS_BODY, "RIGHT")
      row.margin = AddText(row, "", 686, 4, 86, 20, FS_BODY, "RIGHT")
      AttachTip(row, function()
        local it = row.item
        if not it then return nil end
        local lines = {
          C.gold .. (DS.ItemName(it.itemID) or it.name or "配方") .. "|r",
          it.prof and (C.grey .. "所属专业：" .. it.prof .. "|r") or nil,
          string.format("材料总成本：%s%s|r", C.gold, DS.Money(it.cost)),
          string.format("AH最新一口价：%s%s|r (%s)", C.gold, DS.Money(it.sellPrice), it.sellSrc or "拍卖行"),
          string.format("扣5%%手续费实收：%s%s|r", C.green, DS.Money(it.netSell)),
          string.format("单件预估净利：%s%s|r (%.1f%%)", it.profit >= 0 and C.green or C.red, DS.Money(it.profit, true), it.margin or 0),
        }
        -- 压缩 nil 占位
        local cleanLines = {}
        for _, ln in ipairs(lines) do
          if ln then cleanLines[#cleanLines + 1] = ln end
        end
        lines = cleanLines
        if type(it.mats) == "table" and #it.mats > 0 then
          lines[#lines + 1] = C.dim .. "所需材料成本明细：|r"
          for _, m in ipairs(it.mats) do
            lines[#lines + 1] = string.format("  %s ×%d = %s (%s)", m.name or DS.ItemName(m.id), m.count or 1, DS.Money((m.unit or 0) * (m.count or 1)), m.src or "估价")
          end
        end
        return lines
      end)
      f.rows[i] = row
    end
    f.empty = AddText(f, C.dim .. "暂无配方数据（打开专业窗口并扫描 AH 后自动计算）", 18, 230, 784, 24, FS_SMALL, "CENTER")
    f.prevBtn = Button(f, "上一页", 64, 24, function()
      f.page = math.max(1, f.page - 1)
      f.Refresh()
    end)
    f.prevBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 18, 12)
    f.pageTxt = AddText(f, "1/1", 88, 408, 60, 20, FS_SMALL, "CENTER")
    f.nextBtn = Button(f, "下一页", 64, 24, function()
      f.page = f.page + 1
      f.Refresh()
    end)
    f.nextBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 154, 12)

    f.Refresh = function()
      if not DS.CraftProfitRanking then return end
      local allList = DS.CraftProfitRanking(false, f.onlyKnown)
      local profCnt = 0
      local rawList = f.onlyProfit and {} or allList
      for _, it in ipairs(allList) do
        if it.profit > 0 then
          profCnt = profCnt + 1
          if f.onlyProfit then rawList[#rawList + 1] = it end
        end
      end
      local qLower = (f.query and f.query ~= "") and f.query:lower() or nil
      local list = {}
      for _, it in ipairs(rawList) do
        if not qLower then
          list[#list + 1] = it
        else
          local nm = tostring(it.name or ""):lower()
          if nm:find(qLower, 1, true) then
            list[#list + 1] = it
          end
        end
      end
      if f.sortCol then
        local sc, asc = f.sortCol, f.sortAsc
        table.sort(list, function(a, b)
          local va, vb
          if sc == 1 then va, vb = tostring(a.name or ""), tostring(b.name or "")
          elseif sc == 2 then va, vb = a.cost or 0, b.cost or 0
          elseif sc == 3 then va, vb = a.sellPrice or 0, b.sellPrice or 0
          elseif sc == 4 then va, vb = a.profit or 0, b.profit or 0
          else va, vb = a.margin or 0, b.margin or 0 end
          if va == vb then return false end
          if asc then return va < vb else return va > vb end
        end)
      end
      for idx, hb in ipairs(f.sortHeaders or {}) do
        hb:UpdateArrow(f.sortCol == idx, f.sortAsc)
      end
      local pages = math.max(1, math.ceil(#list / CRAFT_ROWS))
      if f.page > pages then f.page = pages end
      if f.toggleKnown then
        f.toggleKnown:SetText(f.onlyKnown and "仅已会" or "全部")
      end
      f.toggleProfit:SetText(f.onlyProfit and "仅看盈利" or "全部配方")
      f.summary:SetText(string.format("已缓存 %d 个  盈利 %s%d 个|r", #allList, C.green, profCnt))
      local maxP = 1
      for _, it in ipairs(list) do
        if math.abs(it.profit) > maxP then maxP = math.abs(it.profit) end
      end
      local startIdx = (f.page - 1) * CRAFT_ROWS
      for i = 1, CRAFT_ROWS do
        local row = f.rows[i]
        local it = list[startIdx + i]
        if it then
          row.item = it
          local dispName = DS.ItemName(it.itemID)
          if (not dispName or dispName:find("^物品") or dispName:find("^Item")) and it.name and it.name ~= "" then
            dispName = it.name
          end
          local ico = it.itemID and DS.ItemIconTag(it.itemID, 15) or ""
          SetText(row.name, RankPrefix(startIdx + i) .. ico .. (dispName or it.name or ""))
          row.cost:SetText(DS.Money(it.cost))
          row.sell:SetText(C.gold .. DS.Money(it.sellPrice) .. "|r")
          local pc = it.profit >= 0 and C.green or C.red
          row.profit:SetText(pc .. DS.Money(it.profit, true) .. "|r")
          row.margin:SetText(string.format("%s%.1f%%|r", pc, it.margin or 0))
          local ratio = math.min(1, math.abs(it.profit) / maxP)
          row.bar:SetWidth(math.max(2, math.floor(784 * ratio)))
          if it.profit >= 0 then
            row.bar:SetColorTexture(0.25, 0.80, 0.35, 0.14)
          else
            row.bar:SetColorTexture(0.85, 0.25, 0.25, 0.14)
          end
          row.bar:Show()
          row:Show()
        else
          row.item = nil
          row:Hide()
        end
      end
      f.empty:SetShown(#list == 0)
      f.pageTxt:SetText(string.format("%d / %d", f.page, pages))
    end
    UI.craftFrame = f
  end
  CloseOtherSubModals("craft")
  f.Refresh()
  f:Show()
  return f
end

-- 首领最快纪录榜弹窗（展示各副本 Boss 最快击杀时长、上次时长与击杀次数）
function UI.ShowBossRecords()
  local f = UI.bossFrame
  if not f then
    f = ModalPanel("CHGoldStatsBossRecordsFrame", 720, 446, C.gold .. "首领最快纪录|r", "bossPos")
    AttachModalNav(f, "boss")
    f.query = ""
    f.page = 1
    f.sortCol = nil
    f.sortAsc = false

    f.searchBox = CreateSearchBox(f, 18, 48, 230, "搜索副本或首领名...", function(q)
      if f.query ~= q then
        f.query = q
        f.page = 1
        if f.Refresh then f.Refresh() end
      end
    end)
    f.summary = AddText(f, "", 258, 50, 444, 18, FS_SMALL, "RIGHT")
    Rule(f, 18, 76, 684, C.border[1], C.border[2], C.border[3], 0.35)

    local function toggleSort(col)
      if f.sortCol == col then
        f.sortAsc = not f.sortAsc
      else
        f.sortCol = col
        f.sortAsc = (col == 1 or col == 2 or col == 3)
      end
      f.page = 1
      if f.Refresh then f.Refresh() end
    end
    f.sortHeaders = {
      MakeSortHeader(f, "副本", 22, 82, 160, false, function() toggleSort(1) end),
      MakeSortHeader(f, "首领", 188, 82, 200, false, function() toggleSort(2) end),
      MakeSortHeader(f, "最快击杀", 394, 82, 96, true, function() toggleSort(3) end),
      MakeSortHeader(f, "最近击杀", 496, 82, 96, true, function() toggleSort(4) end),
      MakeSortHeader(f, "击杀数", 598, 82, 100, true, function() toggleSort(5) end),
    }
    Rule(f, 18, 103, 684, C.border[1], C.border[2], C.border[3], 0.30)

    local BOSS_ROWS = 10
    f.rows = {}
    for i = 1, BOSS_ROWS do
      local row = CreateFrame("Frame", nil, f)
      row:SetSize(684, 28)
      row:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -(106 + (i - 1) * 29))
      row:EnableMouse(true)
      Shade(row, 1, 1, 1, i % 2 == 0 and 0.04 or 0.015)
      row.bar = row:CreateTexture(nil, "BORDER")
      row.bar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -2)
      row.bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 2)
      row.bar:Hide()
      row.dungeon = AddText(row, "", 4, 4, 160, 20, FS_SMALL)
      row.boss = AddText(row, "", 170, 4, 200, 20, FS_BODY)
      row.best = AddText(row, "", 376, 4, 96, 20, FS_BODY, "RIGHT")
      row.last = AddText(row, "", 478, 4, 96, 20, FS_BODY, "RIGHT")
      row.kills = AddText(row, "", 580, 4, 100, 20, FS_BODY, "RIGHT")
      AttachTip(row, function()
        local r = row.item
        if not r then return nil end
        local lines = {
          string.format("%s%s|r · %s", C.gold, r.boss, r.dungeon),
          string.format("最快纪录：%s%s|r", C.green, DS.Clock(r.best)),
          string.format("最近击杀：%s（累计击杀 %d 次）", DS.Clock(r.last), r.kills),
        }
        if r.bestAt and r.bestAt > 0 then
          lines[#lines + 1] = C.dim .. "破纪录时间：" .. date("%Y-%m-%d %H:%M", r.bestAt) .. "|r"
        end
        return lines
      end)
      f.rows[i] = row
    end
    f.empty = AddText(f, C.dim .. "暂无首领击杀纪录（在副本击杀任意首领后自动记录）", 18, 220, 684, 24, FS_SMALL, "CENTER")
    f.prevBtn = Button(f, "上一页", 64, 24, function()
      f.page = math.max(1, f.page - 1)
      f.Refresh()
    end)
    f.prevBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 18, 12)
    f.pageTxt = AddText(f, "1/1", 88, 412, 56, 20, FS_SMALL, "CENTER")
    f.nextBtn = Button(f, "下一页", 64, 24, function()
      f.page = f.page + 1
      f.Refresh()
    end)
    f.nextBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 150, 12)
    BindWheelPaging(f, function(step)
      f.page = math.max(1, f.page + step)
      f.Refresh()
    end)

    f.Refresh = function()
      local list = DS.BossRecordsList and DS.BossRecordsList(f.query) or {}
      if f.sortCol then
        local sc, asc = f.sortCol, f.sortAsc
        table.sort(list, function(a, b)
          local va, vb
          if sc == 1 then va, vb = a.dungeon, b.dungeon
          elseif sc == 2 then va, vb = a.boss, b.boss
          elseif sc == 3 then va, vb = a.best, b.best
          elseif sc == 4 then va, vb = a.last, b.last
          else va, vb = a.kills, b.kills end
          if va == vb then return false end
          if asc then return va < vb else return va > vb end
        end)
      end
      for idx, hb in ipairs(f.sortHeaders) do
        hb:UpdateArrow(f.sortCol == idx, f.sortAsc)
      end
      local pages = math.max(1, math.ceil(#list / BOSS_ROWS))
      if f.page > pages then f.page = pages end
      if f.page < 1 then f.page = 1 end
      f.summary:SetText(string.format("已收录 %s%d|r 个首领纪录", C.gold, #list))
      local maxBest = 1
      for _, it in ipairs(list) do
        if (it.best or 0) > maxBest then maxBest = it.best end
      end
      local startIdx = (f.page - 1) * BOSS_ROWS
      for i = 1, BOSS_ROWS do
        local row = f.rows[i]
        local r = list[startIdx + i]
        if r then
          row.item = r
          SetText(row.dungeon, RankPrefix(startIdx + i) .. C.grey .. r.dungeon .. "|r")
          SetText(row.boss, "|TInterface\\TargetingFrame\\UI-TargetingFrame-Skull:12:12:0:0|t " .. r.boss)
          row.best:SetText(C.gold .. "★ " .. DS.Clock(r.best) .. "|r")
          row.last:SetText(C.white .. DS.Clock(r.last) .. "|r")
          row.kills:SetText(C.grey .. tostring(r.kills) .. " 次|r")
          if row.bar then
            local speedRatio = math.max(0.08, 1 - ((r.best or 0) / math.max(1, maxBest * 1.15)))
            row.bar:SetWidth(math.max(8, math.floor(684 * speedRatio)))
            row.bar:SetColorTexture(0.95, 0.78, 0.25, 0.10)
            row.bar:Show()
          end
          row:Show()
        else
          row.item = nil
          if row.bar then row.bar:Hide() end
          row:Hide()
        end
      end
      f.empty:SetShown(#list == 0)
      if f.prevBtn.SetEnabled then f.prevBtn:SetEnabled(f.page > 1) end
      if f.nextBtn.SetEnabled then f.nextBtn:SetEnabled(f.page < pages) end
      f.pageTxt:SetText(string.format("%d/%d", f.page, pages))
    end
    UI.bossFrame = f
  end
  CloseOtherSubModals("boss")
  f.Refresh()
  f:Show()
  return f
end

-- 满级角色团本 CD 总览弹窗
function UI.ShowRaidCDs()
  local f = UI.raidCDFrame
  if not f then
    f = ModalPanel("CHGoldStatsRaidCDFrame", 720, 446, C.gold .. "团本 CD 总览|r", "raidCDPos")
    AttachModalNav(f, "raidcd")
    f.page = 1
    f.summary = AddText(f, "", 18, 48, 560, 18, FS_SMALL)
    local refreshBtn = Button(f, "刷新", 60, 22, function()
      if type(RequestRaidInfo) == "function" then pcall(RequestRaidInfo) end
      if DS.UpdateRaidCDs then DS.UpdateRaidCDs() end
      if f.Refresh then f.Refresh() end
    end)
    refreshBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -18, -46)
    Rule(f, 18, 74, 684, C.border[1], C.border[2], C.border[3], 0.35)
    AddText(f, C.header .. "角色|r", 22, 80, 110, 18, FS_SMALL)
    AddText(f, C.header .. "团本锁定进度|r", 138, 80, 560, 18, FS_SMALL)
    Rule(f, 18, 101, 684, C.border[1], C.border[2], C.border[3], 0.30)

    local CD_ROWS = 10
    f.rows = {}
    for i = 1, CD_ROWS do
      local row = CreateFrame("Frame", nil, f)
      row:SetSize(684, 28)
      row:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -(104 + (i - 1) * 29))
      row:EnableMouse(true)
      Shade(row, 1, 1, 1, i % 2 == 0 and 0.04 or 0.015)
      row.char = AddText(row, "", 4, 4, 110, 20, FS_BODY)
      row.cds = AddText(row, "", 120, 4, 560, 20, FS_SMALL)
      AttachTip(row, function()
        local c = row.item
        if not c then return nil end
        local lines = { string.format("%s%s|r（%d级）", C.gold, c.name, c.level or 60) }
        if #c.cds == 0 then
          lines[#lines + 1] = C.green .. "当前无团本锁定，全部团本可打|r"
        else
          local now = time()
          for _, r in ipairs(c.cds) do
            local left = math.max(0, (r.expiresAt or 0) - now)
            local d = math.floor(left / 86400)
            local h = math.floor((left % 86400) / 3600)
            local m = math.floor((left % 3600) / 60)
            local timeStr = d > 0 and string.format("%d天%d小时", d, h) or string.format("%d小时%d分", h, m)
            lines[#lines + 1] = string.format("  %s (%d/%d) — %s 后重置 (%s)",
              r.name, r.progress or 0, r.total or 0, timeStr, date("%m-%d %H:%M", r.expiresAt))
          end
        end
        if c.updatedAt then
          lines[#lines + 1] = C.dim .. "最后更新：" .. date("%m-%d %H:%M", c.updatedAt) .. "|r"
        end
        return lines
      end)
      f.rows[i] = row
    end
    f.empty = AddText(f, C.dim .. "暂无满级角色记录（登录满级角色后自动采集）", 18, 220, 684, 24, FS_SMALL, "CENTER")
    f.prevBtn = Button(f, "上一页", 64, 24, function()
      f.page = math.max(1, f.page - 1)
      f.Refresh()
    end)
    f.prevBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 18, 12)
    f.pageTxt = AddText(f, "1/1", 88, 412, 56, 20, FS_SMALL, "CENTER")
    f.nextBtn = Button(f, "下一页", 64, 24, function()
      f.page = f.page + 1
      f.Refresh()
    end)
    f.nextBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 150, 12)
    BindWheelPaging(f, function(step)
      f.page = math.max(1, f.page + step)
      f.Refresh()
    end)

    f.Refresh = function()
      local now = time()
      local list = DS.AllRaidCDs and DS.AllRaidCDs(now) or {}
      local pages = math.max(1, math.ceil(#list / CD_ROWS))
      if f.page > pages then f.page = pages end
      if f.page < 1 then f.page = 1 end
      f.summary:SetText(string.format("满级角色 %s%d|r 个", C.gold, #list))
      local startIdx = (f.page - 1) * CD_ROWS
      for i = 1, CD_ROWS do
        local row = f.rows[i]
        local c = list[startIdx + i]
        if c then
          row.item = c
          SetText(row.char, UI.IconTag("Interface\\Icons\\INV_Helmet_03", 12) .. (c.isCur and C.gold or C.white) .. c.name .. "|r")
          if #c.cds == 0 then
            row.cds:SetText(C.green .. "● 全部可打|r")
          else
            local parts = {}
            for _, r in ipairs(c.cds) do
              local left = math.max(0, (r.expiresAt or 0) - now)
              local d = math.floor(left / 86400)
              local h = math.floor((left % 86400) / 3600)
              local tStr = d > 0 and string.format("%dd%dh", d, h) or string.format("%dh", h)
              local full = (tonumber(r.total) or 0) > 0 and (tonumber(r.progress) or 0) >= tonumber(r.total)
              local col = full and C.grey or C.orange
              parts[#parts + 1] = string.format("%s[%s %d/%d·%s]|r", col, r.name, r.progress or 0, r.total or 0, tStr)
            end
            SetText(row.cds, table.concat(parts, "  "))
          end
          row:Show()
        else
          row.item = nil
          row:Hide()
        end
      end
      f.empty:SetShown(#list == 0)
      if f.prevBtn.SetEnabled then f.prevBtn:SetEnabled(f.page > 1) end
      if f.nextBtn.SetEnabled then f.nextBtn:SetEnabled(f.page < pages) end
      f.pageTxt:SetText(string.format("%d/%d", f.page, pages))
    end
    UI.raidCDFrame = f
  end
  if DS.UpdateRaidCDs then DS.UpdateRaidCDs() end
  CloseOtherSubModals("raidcd")
  f.Refresh()
  f:Show()
  return f
end

-- 副本与野外 GPH 效率对比榜弹窗
function UI.ShowGphRanking()
  local f = UI.gphFrame
  if not f then
    f = ModalPanel("CHGoldStatsGphFrame", 780, 446, C.gold .. "刷金效率排行|r", "gphRankPos")
    AttachModalNav(f, "gph")
    f.page = 1
    f.allScope = false
    f.sortCol = nil
    f.sortAsc = false
    BindWheelPaging(f, function(step)
      f.page = math.max(1, f.page + step)
      f.Refresh()
    end)
    f.summary = AddText(f, "", 18, 48, 460, 20, FS_SMALL)
    f.scopeBtn = Button(f, "当前角色", 96, 24, function()
      f.allScope = not f.allScope
      f.page = 1
      f.Refresh()
    end)
    f.scopeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -18, -46)
    Rule(f, 18, 76, 744, C.border[1], C.border[2], C.border[3], 0.35)

    local function toggleGphSort(col)
      if f.sortCol == col then
        f.sortAsc = not f.sortAsc
      else
        f.sortCol = col
        f.sortAsc = false
      end
      f.page = 1
      f.Refresh()
    end
    f.sortHeaders = {
      MakeSortHeader(f, "类型", 22, 82, 48, false, function() toggleGphSort(1) end),
      MakeSortHeader(f, "副本 / 野外地图", 74, 82, 246, false, function() toggleGphSort(2) end),
      MakeSortHeader(f, "次数", 324, 82, 48, true, function() toggleGphSort(3) end),
      MakeSortHeader(f, "总用时", 378, 82, 90, true, function() toggleGphSort(4) end),
      MakeSortHeader(f, "保底每小时", 474, 82, 128, true, function() toggleGphSort(5) end),
      MakeSortHeader(f, "预估每小时(含掉落)", 608, 82, 148, true, function() toggleGphSort(6) end),
    }
    Rule(f, 18, 102, 744, C.border[1], C.border[2], C.border[3], 0.25)

    f.rows = {}
    local GPH_ROWS = 10
    for i = 1, GPH_ROWS do
      local row = CreateFrame("Frame", nil, f)
      row:SetSize(744, 28)
      row:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -(106 + (i - 1) * 29))
      row:EnableMouse(true)
      row:SetScript("OnMouseUp", function(_, btn)
        if btn == "LeftButton" and row.item then
          OpenItemPopup(row.item.itemID)
        end
      end)
      Shade(row, 1, 1, 1, i % 2 == 0 and 0.04 or 0.015)
      row.bar = row:CreateTexture(nil, "BORDER")
      row.bar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -2)
      row.bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 2)
      row.bar:Hide()
      row.kind = AddText(row, "", 4, 4, 48, 20, FS_SMALL)
      row.name = AddText(row, "", 56, 4, 246, 20, FS_BODY)
      row.cnt = AddText(row, "", 306, 4, 48, 20, FS_BODY, "RIGHT")
      row.secs = AddText(row, "", 360, 4, 90, 20, FS_BODY, "RIGHT")
      row.gph = AddText(row, "", 456, 4, 128, 20, FS_BODY, "RIGHT")
      row.estGph = AddText(row, "", 590, 4, 148, 20, FS_BODY, "RIGHT")
      AttachTip(row, function()
        local r = row.item
        if not r then return nil end
        local lines = {
          string.format("[%s] %s%s|r", r.kindLabel, C.gold, r.name),
          string.format("累计次数：%d 次   总用时：%s", r.count, DS.Clock(r.secs)),
          string.format("直接金币：%s%s|r   保底总产出：%s%s|r", C.gold, DS.Money(r.real), C.gold, DS.Money(r.yield)),
          string.format("含掉落预估总计：%s%s|r", C.green, DS.Money(r.estTotal)),
          string.format("保底 GPH：%s/小时   预估 GPH：%s/小时", DS.Gold(r.gph), DS.Gold(r.estGph)),
        }
        if type(r.topItems) == "table" and #r.topItems > 0 then
          lines[#lines + 1] = C.dim .. "核心高产物品：|r"
          for _, ti in ipairs(r.topItems) do
            lines[#lines + 1] = string.format("  %s ×%d (约 %s)", DS.ItemName(ti.id), ti.count, DS.Money(ti.value))
          end
        end
        return lines
      end)
      f.rows[i] = row
    end
    f.empty = AddText(f, C.dim .. "暂无副本或野外 Farm 效率数据", 18, 230, 684, 24, FS_SMALL, "CENTER")
    f.prevBtn = Button(f, "上一页", 64, 24, function()
      f.page = math.max(1, f.page - 1)
      f.Refresh()
    end)
    f.prevBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 18, 12)
    f.pageTxt = AddText(f, "1/1", 88, 408, 60, 20, FS_SMALL, "CENTER")
    f.nextBtn = Button(f, "下一页", 64, 24, function()
      f.page = f.page + 1
      f.Refresh()
    end)
    f.nextBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 154, 12)

    f.Refresh = function()
      if not DS.GphRanking then return end
      local list = DS.GphRanking(f.allScope)
      local best = list[1]
      if f.sortCol then
        local sc, asc = f.sortCol, f.sortAsc
        table.sort(list, function(a, b)
          local va, vb
          if sc == 1 then va, vb = tostring(a.kindLabel or ""), tostring(b.kindLabel or "")
          elseif sc == 2 then va, vb = tostring(a.name or ""), tostring(b.name or "")
          elseif sc == 3 then va, vb = a.count or 0, b.count or 0
          elseif sc == 4 then va, vb = a.secs or 0, b.secs or 0
          elseif sc == 5 then va, vb = a.gph or 0, b.gph or 0
          else va, vb = a.estGph or 0, b.estGph or 0 end
          if va == vb then return false end
          if asc then return va < vb else return va > vb end
        end)
      end
      for idx, hb in ipairs(f.sortHeaders or {}) do
        hb:UpdateArrow(f.sortCol == idx, f.sortAsc)
      end
      local pages = math.max(1, math.ceil(#list / GPH_ROWS))
      if f.page > pages then f.page = pages end
      f.scopeBtn:SetText(f.allScope and "全部角色" or "当前角色")
      if best then
        f.summary:SetText(string.format("共 %d 条刷金路线  最高效率：%s%s (%s/小时)|r", #list, C.green, best.name, DS.Gold(best.estGph)))
      else
        f.summary:SetText("共 0 条刷金路线")
      end
      local maxG = 1
      for _, r in ipairs(list) do
        if (r.estGph or 0) > maxG then maxG = r.estGph end
      end
      local startIdx = (f.page - 1) * GPH_ROWS
      for i = 1, GPH_ROWS do
        local row = f.rows[i]
        local r = list[startIdx + i]
        if r then
          row.item = r
          local kIco = (r.kind == "farm") and UI.IconTag("Interface\\Icons\\INV_Misc_Herb_07", 12) or UI.IconTag("Interface\\Icons\\INV_Misc_Map_01", 12)
          row.kind:SetText(kIco .. (r.kind == "farm" and C.green or C.blue) .. r.kindLabel .. "|r")
          SetText(row.name, RankPrefix(startIdx + i) .. (r.name or ""))
          row.cnt:SetText(tostring(r.count))
          row.secs:SetText(DS.Clock(r.secs))
          row.gph:SetText(DS.Gold(r.gph) .. "/h")
          row.estGph:SetText(C.gold .. DS.Gold(r.estGph) .. "/h|r")
          local ratio = math.min(1, (r.estGph or 0) / maxG)
          row.bar:SetWidth(math.max(2, math.floor(784 * ratio)))
          row.bar:SetColorTexture(0.28, 0.78, 0.45, 0.14)
          row.bar:Show()
          row:Show()
        else
          row.item = nil
          row:Hide()
        end
      end
      f.empty:SetShown(#list == 0)
      f.pageTxt:SetText(string.format("%d / %d", f.page, pages))
    end
    UI.gphFrame = f
  end
  CloseOtherSubModals("gph")
  f.Refresh()
  f:Show()
  return f
end



-- 打开专业技能窗口时的轻量侧边小助手（自动附着展示当前最高利 Top 5 配方，关闭专业窗口自动隐藏）
function UI.ShowTradeSkillHelper()
  local f = UI.tsHelperFrame
  if not f then
    f = Panel("CHGoldStatsTradeHelper", UIParent, 290, 214)
    f:SetFrameStrata("DIALOG")
    ShadeInset(f, 2, 0.05, 0.06, 0.09, 0.96)
    MakeDraggable(f, "tsHelperPos")
    f.filterMode = "active"
    f.titleText = AddText(f, C.gold .. "CH账本 · 高利配方 Top 5|r", 10, 8, 168, 18, FS_SMALL)
    f.knownBtn = Button(f, "仅已会", 68, 18, function()
      f.filterMode = (f.filterMode == "active") and "active_all" or (f.filterMode == "active_all" and "all" or "active")
      f.Refresh()
    end)
    f.knownBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -32, -7)
    local close = Button(f, "X", 22, 18, function()
      f:Hide()
    end)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -7)
    Rule(f, 8, 30, 274, C.accent[1], C.accent[2], C.accent[3], 0.35)
    f.rows = {}
    for i = 1, 5 do
      local row = CreateFrame("Button", nil, f)
      row:SetSize(274, 26)
      row:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -(34 + (i - 1) * 28))
      Shade(row, 1, 1, 1, i % 2 == 0 and 0.04 or 0.015)
      row.name = AddText(row, "", 6, 3, 166, 20, FS_SMALL)
      row.profit = AddText(row, "", 174, 3, 94, 20, FS_SMALL, "RIGHT")
      row:SetScript("OnClick", DS.Try("打开利润榜", function()
        UI.ShowCraftProfit()
      end))
      AttachTip(row, function()
        local it = row.item
        if not it then return nil end
        local lines = {
          C.gold .. (DS.ItemName(it.itemID) or it.name or "") .. "|r",
          string.format("材料成本：%s   AH一口价：%s", DS.Money(it.cost), DS.Money(it.sellPrice)),
          string.format("扣5%%手续净利：%s%s (%.1f%%)|r", C.green, DS.Money(it.profit, true), it.margin or 0),
          C.dim .. "点击查看完整配方制造利润榜|r",
        }
        return lines
      end)
      f.rows[i] = row
    end
    f.empty = AddText(f, C.dim .. "暂无已会盈利配方（可点右上切全部）|r", 10, 96, 270, 20, FS_SMALL, "CENTER")
    local moreBtn = Button(f, "查看完整利润榜", 140, 22, function()
      UI.ShowCraftProfit()
    end)
    moreBtn:SetPoint("BOTTOM", f, "BOTTOM", 0, 8)
    f.Refresh = function()
      local anchor = (_G.ProfessionsFrame and _G.ProfessionsFrame:IsShown() and _G.ProfessionsFrame)
        or (_G.TradeSkillFrame and _G.TradeSkillFrame:IsShown() and _G.TradeSkillFrame)
        or (_G.CraftFrame and _G.CraftFrame:IsShown() and _G.CraftFrame)
      if not (DS.db and DS.db.settings and DS.db.settings.tsHelperPos) then
        f:ClearAllPoints()
        if anchor then
          f:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 6, -12)
        else
          f:SetPoint("RIGHT", UIParent, "RIGHT", -24, 60)
        end
      end
      if f.titleText then
        local prof = DS.activeTradeProf
        f.titleText:SetText(C.gold .. (prof and ("CH账本 · " .. prof .. " Top 5") or "CH账本 · 高利配方 Top 5") .. "|r")
      end
      if f.knownBtn then
        local label = f.filterMode == "active" and "仅已会" or (f.filterMode == "active_all" and "本专业" or "全专业")
        f.knownBtn:SetText(label)
      end
      local list = DS.CraftProfitRanking and DS.CraftProfitRanking(true, f.filterMode == "all" and false or f.filterMode) or {}
      for i = 1, 5 do
        local row = f.rows[i]
        local it = list[i]
        if it then
          row.item = it
          -- 必须提取纯名称再截断，绝不能用 DS.Cut 直接截断 |Hitem:...|h|r 超链接导致乱码
          local rawLink = DS.ItemName(it.itemID)
          local pure = (type(rawLink) == "string" and rawLink:match("|h%[(.-)%]|h")) or nil
          if not pure or pure:find("^物品") or pure:find("^Item") then
            pure = it.name or ("物品#" .. tostring(it.itemID or ""))
          end
          local col = (type(rawLink) == "string" and rawLink:match("^(|c%x%x%x%x%x%x%x%x)")) or C.white
          row.name:SetText(string.format("%d. %s%s|r", i, col, DS.Cut(pure, 18)))
          row.profit:SetText(C.green .. DS.Money(it.profit, true) .. "|r")
          row:Show()
        else
          row.item = nil
          row:Hide()
        end
      end
      f.empty:SetShown(#list == 0)
    end
    UI.tsHelperFrame = f
  end
  f.Refresh()
  f:Show()
  return f
end



function UI.UpdateTradeSkillHelper(autoShow)
  if DS.db and DS.db.settings and DS.db.settings.tradeSkillHelper == false then
    if UI.tsHelperFrame then UI.tsHelperFrame:Hide() end
    return
  end
  if autoShow then
    UI.ShowTradeSkillHelper()
  elseif UI.tsHelperFrame and UI.tsHelperFrame:IsShown() and UI.tsHelperFrame.Refresh then
    UI.tsHelperFrame.Refresh()
  end
end

function UI.HideTradeSkillHelper()
  if UI.tsHelperFrame then
    UI.tsHelperFrame:Hide()
  end
end

-- 打开拍卖行时在左上/偏左区域弹出可拖动的「统计总价值」小按钮（避开右上角无限手册等插件按钮）
function UI.ShowAuctionHelper()
  if DS.db and DS.db.settings and DS.db.settings.ahHelperBtn == false then
    if UI.ahHelperBtn then UI.ahHelperBtn:Hide() end
    return nil
  end
  local anchor = rawget(_G, "AuctionHouseFrame") or rawget(_G, "AuctionFrame")
  if not anchor or (type(anchor.IsShown) == "function" and not anchor:IsShown()) then
    return nil
  end
  local btn = UI.ahHelperBtn
  if not btn then
    btn = Button(UIParent, L("统计总价值"), 108, 22, function()
      if DS.StartAHScan then
        DS.StartAHScan()
      end
    end)
    btn:SetFrameStrata("HIGH")
    btn:SetMovable(true)
    btn:SetClampedToScreen(true)
    if btn.RegisterForDrag then
      btn:RegisterForDrag("LeftButton")
      btn:SetScript("OnDragStart", function(self) self:StartMoving() end)
      btn:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        if DS.db and DS.db.settings then
          DS.db.settings.ahBtnPos = { p or "CENTER", rp or "CENTER", math.floor((x or 0) + 0.5), math.floor((y or 0) + 0.5) }
        end
      end)
    end
    btn:SetScript("OnEnter", function(self)
      local st = DS.AHScanState and DS.AHScanState() or {}
      local cnt, scanAt = 0, nil
      if DS.BuiltinAHStats then
        cnt, scanAt = DS.BuiltinAHStats()
      end
      local totalVal = DS.TotalAssetsValue and DS.TotalAssetsValue(false) or 0
      local allOwned = DS.CollectOwnedScanItems and DS.CollectOwnedScanItems(nil, nil, nil, false) or {}
      local missing = DS.CollectOwnedScanItems and DS.CollectOwnedScanItems(nil, nil, nil, true) or {}
      local covered = math.max(0, #allOwned - #missing)
      local lines = {
        C.gold .. L("CH账本 · 轻量物价扫描") .. "|r",
        "自动优先使用 Auctionator / TSM 价格（有价无需重复扫）。",
        string.format("自有可交易：%d 种  ·  已有价：%s%d|r 种  ·  待补扫：%s%d|r 种",
          #allOwned, C.green, covered, #missing > 0 and C.orange or C.green, #missing),
        string.format("内置扫价缓存：%d 种（更新于 %s）", cnt, scanAt and date("%m-%d %H:%M", scanAt) or "未扫描"),
        string.format("当前角色总资产估价：%s%s|r", C.gold, DS.Money(totalVal)),
        C.dim .. "可拖动避开其他插件 · 在「设置」可关闭此按钮|r",
        C.dim .. (st.active and "正在扫描中，点击可停止" or (#missing == 0 and "已全部有价，点击仍可刷新内置扫价" or "点击开始扫描，扫完自动刷新总价值")) .. "|r",
      }
      self.tip = lines
      self.tipAnchor = "ANCHOR_BOTTOMLEFT"
      ShowTip(self)
    end)
    btn:SetScript("OnLeave", HideTip)
    UI.ahHelperBtn = btn
  end
  btn:ClearAllPoints()
  local pos = DS.db and DS.db.settings and DS.db.settings.ahBtnPos
  if type(pos) == "table" and pos[1] and pos[2] then
    btn:SetPoint(pos[1], UIParent, pos[2], pos[3] or 0, pos[4] or 0)
  else
    -- 默认往左避开右上角无限手册/Auctionator 等常用插件按钮
    btn:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", -168, -2)
  end
  local st = DS.AHScanState and DS.AHScanState()
  if st and st.active then
    btn:SetText(string.format(L("扫描 %d/%d"), st.index or 0, st.total or 0))
  else
    btn:SetText(L("统计总价值"))
  end
  btn:Show()
  return btn
end

function UI.UpdateAuctionHelper()
  local anchor = rawget(_G, "AuctionHouseFrame") or rawget(_G, "AuctionFrame")
  if anchor and (type(anchor.IsShown) ~= "function" or anchor:IsShown()) then
    UI.ShowAuctionHelper()
  elseif UI.ahHelperBtn then
    UI.ahHelperBtn:Hide()
  end
end

function UI.HideAuctionHelper()
  if UI.ahHelperBtn then
    UI.ahHelperBtn:Hide()
  end
end

local function BankHoverLines()
  if not DS.BankSummary then
    return { C.gold .. "银行/邮箱资产与材料监控|r" }
  end
  local bs = DS.BankSummary(allChars)
  local lines = {
    C.gold .. "银行 / 背包 / 邮箱资产总值|r",
    string.format("银行材料：%s%s|r   背包材料：%s%s|r   邮箱材料：%s%s|r",
      C.gold, DS.Money(bs.bankMatTotal or 0), C.gold, DS.Money(bs.bagMatTotal or 0), C.gold, DS.Money(bs.mailMatTotal or 0)),
    string.format("现金金币：%s%s|r   材料合计：%s%s|r   总资产：%s%s|r",
      C.gold, DS.Money(bs.cashGold or 0), C.green, DS.Money(bs.totalMatValue or 0), C.gold, DS.Money(bs.totalAssetsValue or 0)),
  }
  AppendTop5AssetsLines(lines, bs)
  lines[#lines + 1] = C.dim .. "点击打开银行物价与库存监控面板|r"
  return lines
end

-- 顶部今日收支概览悬停提示：展示收入/花费/净余关系，以及预计收益中未卖出物品清单与价格
local function TodayBarHoverLines()
  local now = time()
  local bag = DS.BagLedger("today", now, allChars)
  local realNet = bag.net or ((bag.income or 0) - (bag.expense or 0))
  local unsoldTotal, unsoldItems = DS.UnsoldLootDetails("today", now, allChars)
  local expTotal = realNet + (unsoldTotal or 0)
  local _, _, incByKind, expByKind = CollectTodayCash(now)
  local tag = allChars and "今日全账号收支明细" or "今日收支明细"
  local lines = {
    C.gold .. tag .. "|r",
    string.format("收入：%s%s|r   花费：%s-%s|r",
      C.green, DS.Money(bag.income or 0, true), C.red, DS.Money(bag.expense or 0)),
    string.format("  " .. C.dim .. "收入构成：|r%s", BuildTodayKindLine(incByKind, bag, true)),
    string.format("  " .. C.dim .. "支出构成：|r%s", BuildTodayKindLine(expByKind, bag, false)),
    string.format("净余：%s  %s(收入 - 花费)|r", CoinText(realNet), C.dim),
    string.format("未卖店/待售物品预估：%s+%s|r", C.gold, DS.Money(unsoldTotal or 0)),
    string.format("预计收益：%s  %s(净余 + 未卖出物品)|r", CoinText(expTotal), C.dim),
  }
  local ah = DS.AuctionDataStatus and DS.AuctionDataStatus(now)
  if ah and ah.stale then
    lines[#lines + 1] = string.format("|cffffaa33提醒：AH价格数据已 %d 天未更新，请前往拍卖行扫描！|r", ah.days or 3)
  end
  AppendUnsoldLines(lines, unsoldItems, 10)
  lines[#lines + 1] = C.dim .. "左键点击此栏查看今日详细收入、支出与待售物品|r"
  return lines
end

UI.CLOUD_URL = "https://wow.gangsdk.com"

function UI.ShowCloudInfo()
  local f = UI._cloudInfoFrame
  if not f then
    local W, H = 480, 316
    f = ModalPanel("CHGoldStatsCloudInfoFrame", W, H, C.gold .. "CH 收支账本 · 云端看板与官网|r", "cloudInfoPos")
    UI._cloudInfoFrame = f
    AddText(f, C.white .. "配套云端平台已开放，游戏内保持纯本地安全运行：|r", 20, 52, W - 40, 20, FS_SMALL)
    local items = {
      { "手机 / 网页随时看账本", "资产趋势、副本统计、仓库库存与战报多端同步" },
      { "电脑助手自动备份", "仅读写 CHGoldStats.lua 存档，不读账号密码、不注入游戏" },
      { "玩家交流社区", "分享刷金路线、战报晒单、掉落实测与功能建议" },
      { "官方挑战联动", "网页端与游戏内进度互通，轻松打卡解锁称号" },
    }
    for i, it in ipairs(items) do
      local y = 80 + (i - 1) * 34
      local row = CreateFrame("Frame", nil, f)
      row:SetSize(W - 40, 28)
      row:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -y)
      ShadeInset(row, 0, 0.07, 0.09, 0.14, 0.88)
      ThinBorder(row, C.border[1], C.border[2], C.border[3], 0.40)
      AddText(row, C.gold .. "• " .. it[1] .. "|r  " .. C.grey .. it[2] .. "|r", 10, 5, W - 60, 18, FS_SMALL)
    end
    AddText(f, C.dim .. "官网地址（点击输入框自动全选，按 Ctrl+C 复制到浏览器打开）：|r", 20, 224, W - 40, 18, FS_SMALL)
    local urlBox = CreateFrame("EditBox", "CHGoldStatsCloudUrlBox", f)
    urlBox:SetSize(W - 40, 28)
    urlBox:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -245)
    ShadeInset(urlBox, 1, 0.04, 0.05, 0.08, 0.98)
    ThinBorder(urlBox, C.accent[1], C.accent[2], C.accent[3], 0.65)
    if urlBox.SetAutoFocus then urlBox:SetAutoFocus(false) end
    if urlBox.SetTextInsets then urlBox:SetTextInsets(10, 10, 0, 0) end
    if urlBox.SetFont then pcall(urlBox.SetFont, urlBox, STANDARD_TEXT_FONT or "Fonts\\ARKai_T.ttf", FS_NORMAL or 13, "") end
    if urlBox.SetTextColor then pcall(urlBox.SetTextColor, urlBox, 0.98, 0.82, 0.30, 1) end
    urlBox:SetText(UI.CLOUD_URL)
    urlBox:SetScript("OnTextChanged", function(self, isUser)
      if isUser then
        self:SetText(UI.CLOUD_URL)
        if self.HighlightText then self:HighlightText() end
      end
    end)
    urlBox:SetScript("OnEditFocusGained", function(self)
      if self.HighlightText then self:HighlightText() end
    end)
    urlBox:SetScript("OnMouseDown", function(self)
      if self.SetFocus then self:SetFocus() end
      if self.HighlightText then self:HighlightText() end
    end)
    urlBox:SetScript("OnEscapePressed", function(self)
      self:ClearFocus()
      f:Hide()
    end)
    f.urlBox = urlBox

    local btnClose = Button(f, "关闭", 84, 26, function() f:Hide() end)
    btnClose:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 12)
  end
  if f.urlBox then
    f.urlBox:SetText(UI.CLOUD_URL)
  end
  f:Show()
  if f.urlBox then
    if f.urlBox.SetFocus then f.urlBox:SetFocus() end
    if f.urlBox.HighlightText then f.urlBox:HighlightText() end
  end
  return f
end

local function BuildMain()
  main = Panel("CHGoldStatsFrame", UIParent, MAIN_W, MAIN_H)
  if type(UISpecialFrames) == "table" then
    table.insert(UISpecialFrames, "CHGoldStatsFrame")
  end
  RestorePos(main, "mainPos", "CENTER", 0, 40)
  MakeDraggable(main, "mainPos")
  -- 顶部标题栏淡金高光分割线 + 插件图标
  Rule(main, 20, 44, MAIN_W - 40, C.accent[1], C.accent[2], C.accent[3], 0.45)
  do
    local logoBox = CreateFrame("Frame", nil, main)
    logoBox:SetSize(24, 24)
    logoBox:SetPoint("TOPLEFT", main, "TOPLEFT", 20, -13)
    local logoTex = logoBox:CreateTexture(nil, "ARTWORK")
    logoTex:SetPoint("TOPLEFT", logoBox, "TOPLEFT", 1, -1)
    logoTex:SetPoint("BOTTOMRIGHT", logoBox, "BOTTOMRIGHT", -1, 1)
    pcall(logoTex.SetTexture, logoTex, "Interface\\AddOns\\CHGoldStats\\icon")
    pcall(logoTex.SetTexCoord, logoTex, 0.08, 0.92, 0.08, 0.92)
    ThinBorder(logoBox, C.accent[1], C.accent[2], C.accent[3], 0.75)
  end
  main.titleText = AddText(main, C.gold .. "CH 收支账本", 50, 15, 346, 24, FS_TITLE)
  main.todayBar = AddText(main, "", 294, 17, 102, 20, FS_SMALL - 1, "RIGHT")

  -- 顶部全局控制区：云端 / 角色视角 / 团本CD / 战报 / 设置 / 关闭（统一高清图标 + 激活态高光）
  B.cloud = Button(main, UI.IconTag("Interface\\Icons\\Spell_Nature_AstralRecal", 13) .. L("云端"), 74, 26, function()
    UI.ShowCloudInfo()
  end)
  B.cloud:SetPoint("TOPRIGHT", main, "TOPRIGHT", -432, -14)
  AttachTip(B.cloud, {
    C.gold .. "云端看板与官网|r",
    "手机 / 网页随时看账本、电脑助手自动备份",
    "玩家交流社区、官方挑战与成就联动",
    C.dim .. "点击查看详情并复制官网：" .. UI.CLOUD_URL .. "|r",
  })

  B.charScope = Button(main, UI.IconTag("Interface\\Icons\\INV_Helmet_03", 13) .. L("当前角色"), 118, 26, function()
    allChars = not allChars
    if DS.db and DS.db.settings then
      DS.db.settings.allChars = allChars
    end
    page = 1
    UI.RefreshMain()
  end)
  B.charScope:SetPoint("TOPRIGHT", main, "TOPRIGHT", -310, -14)
  AttachTip(B.charScope, function()
    local lines = { C.gold .. "切换统计视角|r", "当前：" .. (allChars and (C.green .. "全号汇总|r") or (C.white .. "当前角色|r")) }
    local cl = DS.BankCharList and DS.BankCharList() or {}
    if #cl > 0 then
      lines[#lines + 1] = C.dim .. "已识别角色：|r"
      for _, c in ipairs(cl) do
        local rm = ""
        if DS.SplitCharKey then
          local _, r = DS.SplitCharKey(c.key)
          rm = r or ""
        end
        local tag = c.isCur and (C.green .. " [当前]|r") or ""
        local rmTxt = (rm ~= "") and (C.dim .. " (" .. rm .. ")|r") or ""
        lines[#lines + 1] = "  " .. tostring(c.name or c.key) .. rmTxt .. tag
      end
    end
    return lines
  end)

  B.raidCD = Button(main, UI.IconTag("Interface\\Icons\\INV_Helmet_06", 13) .. L("团本CD"), 84, 26, function()
    UI.ShowRaidCDs()
  end)
  B.raidCD:SetPoint("TOPRIGHT", main, "TOPRIGHT", -220, -14)
  AttachTip(B.raidCD, { C.gold .. "满级团本 CD|r", "查看全账号满级角色团本锁定与重置倒计时" })

  B.export = Button(main, UI.IconTag("Interface\\Icons\\INV_Misc_Note_02", 13) .. L("战报"), 70, 26, function()
    UI.ShowExport()
  end)
  B.export:SetPoint("TOPRIGHT", main, "TOPRIGHT", -144, -14)
  AttachTip(B.export, { C.gold .. "导出收支战报|r", "一键复制今日 / 本周 / 本月战报" })

  local btnSet = Button(main, "|TInterface\\Buttons\\UI-OptionsButton:13:13:0:0|t " .. L("设置"), 70, 26, function()
    UI.ShowSettings()
  end)
  btnSet:SetPoint("TOPRIGHT", main, "TOPRIGHT", -68, -14)
  AttachTip(btnSet, { C.gold .. "插件设置|r", "爆本规则、高价值阈值、提醒与悬浮面板外观" })
  local close = Button(main, "X", 32, 26, function()
    main:Hide()
  end)
  close:SetPoint("TOPRIGHT", main, "TOPRIGHT", -16, -14)

  -- 卡片通用悬停流光辅助
  local function BindCardHover(card, baseR, baseG, baseB, baseA)
    card:HookScript("OnEnter", function()
      if card.bg then card.bg:SetColorTexture(0.13, 0.16, 0.23, 0.98) end
      if card.edges then SetBorderColor(card.edges, 0.95, 0.80, 0.28, 0.92) end
    end)
    card:HookScript("OnLeave", function()
      if card.bg then card.bg:SetColorTexture(C.box[1], C.box[2], C.box[3], C.box[4]) end
      if card.edges then SetBorderColor(card.edges, baseR, baseG, baseB, baseA) end
    end)
  end

  -- 顶部三张可视化 KPI 卡片（总资产 + 今日收支 + 当前/最近副本）
  -- 卡片 1：总资产（x=20..304, w=284, h=100）
  main.totalAssetBtn = CreateFrame("Button", nil, main)
  main.totalAssetBtn:SetSize(284, Y.H_TOP)
  main.totalAssetBtn:SetPoint("TOPLEFT", main, "TOPLEFT", 20, -Y.TOP)
  main.totalAssetBtn.bg = Shade(main.totalAssetBtn, C.box[1], C.box[2], C.box[3], C.box[4])
  main.totalAssetBtn.edges = ThinBorder(main.totalAssetBtn, C.accent[1], C.accent[2], C.accent[3], 0.45)
  do
    local tb = main.totalAssetBtn:CreateTexture(nil, "OVERLAY")
    tb:SetPoint("TOPLEFT", main.totalAssetBtn, "TOPLEFT", 1, -1)
    tb:SetPoint("TOPRIGHT", main.totalAssetBtn, "TOPRIGHT", -1, -1)
    tb:SetHeight(2)
    tb:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 0.85)
  end
  main.totalAssetTitle = AddText(main.totalAssetBtn, UI.IconTag("Interface\\Icons\\INV_Misc_Bag_10", 13) .. C.header .. "本号总资产|r", 12, 9, 144, 18, FS_SMALL)
  main.kpiAssetTrend = AddText(main.totalAssetBtn, "", 158, 9, 114, 18, FS_SMALL, "RIGHT")
  main.totalAssetVal = AddText(main.totalAssetBtn, "", 12, 31, 260, 28, FS_BIG, "LEFT")
  main.assetBarTrack = CreateFrame("Frame", nil, main.totalAssetBtn)
  main.assetBarTrack:SetPoint("TOPLEFT", main.totalAssetBtn, "TOPLEFT", 12, -64)
  main.assetBarTrack:SetSize(258, 8)
  Shade(main.assetBarTrack, 0.13, 0.15, 0.21, 0.96)
  main.assetBarSegs = {}
  do
    local segCols = { { 0.95, 0.78, 0.25 }, { 0.30, 0.74, 0.96 }, { 0.24, 0.84, 0.46 }, { 0.74, 0.48, 0.96 } }
    for sIdx = 1, 4 do
      local seg = main.assetBarTrack:CreateTexture(nil, "ARTWORK")
      seg:SetHeight(8)
      seg:SetWidth(1)
      seg:SetColorTexture(segCols[sIdx][1], segCols[sIdx][2], segCols[sIdx][3], 0.95)
      seg:Hide()
      main.assetBarSegs[sIdx] = seg
    end
  end
  main.totalAssetLabel = AddText(main.totalAssetBtn, "", 12, 77, 260, 16, FS_SMALL, "LEFT")
  main.totalAssetBtn:SetScript("OnClick", DS.Try("全账号资产", function()
    bankState.charKey = "all"
    bankState.page = 1
    UI.ShowBank()
  end))
  AttachTip(main.totalAssetBtn, function()
    if not DS.BankSummary then return { C.gold .. "全账号总资产|r" } end
    local bs = DS.BankSummary(true)
    local lines = {
      C.gold .. "全账号资产构成|r",
      string.format("%s■|r 现金 %s%s|r   %s■|r 银行 %s%s|r", C.gold, C.gold, DS.Money(bs.cashGold or 0), C.blue, C.gold, DS.Money(bs.bankAllTotal or 0)),
      string.format("%s■|r 背包 %s%s|r   %s■|r 邮箱 %s%s|r", C.green, C.gold, DS.Money(bs.bagAllTotal or 0), C.purple, C.gold, DS.Money(bs.mailAllTotal or 0)),
      string.format("其中材料总值：%s%s|r", C.green, DS.Money(bs.totalMatValue or 0)),
    }
    if DS.AssetTrend then
      local t7 = DS.AssetTrend(7)
      local t30 = DS.AssetTrend(30)
      if t7 and t7.hasHistory then
        local c7 = (t7.delta >= 0) and C.green or C.red
        local p7 = t7.deltaPct and string.format(" (%+.1f%%)", t7.deltaPct) or ""
        lines[#lines + 1] = string.format("近7天：%s%s%s|r", c7, DS.Money(t7.delta, true), p7)
      end
      if t30 and t30.hasHistory then
        local c30 = (t30.delta >= 0) and C.green or C.red
        local p30 = t30.deltaPct and string.format(" (%+.1f%%)", t30.deltaPct) or ""
        lines[#lines + 1] = string.format("近30天：%s%s%s|r", c30, DS.Money(t30.delta, true), p30)
      end
    end
    AppendTop5AssetsLines(lines, bs)
    lines[#lines + 1] = C.dim .. "点击打开资产监控与物价波动清单|r"
    return lines
  end)
  BindCardHover(main.totalAssetBtn, C.accent[1], C.accent[2], C.accent[3], 0.45)

  -- 卡片 2：今日收支双向对比条（x=314..598, w=284, h=100）
  do
    local tc = CreateFrame("Button", nil, main)
    tc:SetSize(284, Y.H_TOP)
    tc:SetPoint("TOPLEFT", main, "TOPLEFT", 314, -Y.TOP)
    tc.bg = Shade(tc, C.box[1], C.box[2], C.box[3], C.box[4])
    tc.edges = ThinBorder(tc, C.border[1], C.border[2], C.border[3], 0.45)
    main.todayTopBar = tc:CreateTexture(nil, "OVERLAY")
    main.todayTopBar:SetPoint("TOPLEFT", tc, "TOPLEFT", 1, -1)
    main.todayTopBar:SetPoint("TOPRIGHT", tc, "TOPRIGHT", -1, -1)
    main.todayTopBar:SetHeight(2)
    main.todayTopBar:SetColorTexture(0.24, 0.84, 0.44, 0.85)
    main.todayCardTitle = AddText(tc, C.header .. "今日收支|r", 12, 9, 118, 18, FS_SMALL)
    main.todayCardNet = AddText(tc, "", 138, 9, 134, 18, FS_SMALL, "RIGHT")
    AddText(tc, C.green .. "▲ 收入|r", 12, 31, 52, 16, FS_SMALL)
    main.todayInVal = AddText(tc, "", 66, 31, 206, 16, FS_SMALL, "RIGHT")
    local inTrk = CreateFrame("Frame", nil, tc)
    inTrk:SetPoint("TOPLEFT", tc, "TOPLEFT", 12, -48)
    inTrk:SetSize(258, 6)
    Shade(inTrk, 0.13, 0.15, 0.21, 0.96)
    main.todayInBar = inTrk:CreateTexture(nil, "ARTWORK")
    main.todayInBar:SetPoint("LEFT", inTrk, "LEFT", 0, 0)
    main.todayInBar:SetSize(4, 6)
    main.todayInBar:SetColorTexture(0.24, 0.84, 0.44, 0.95)
    AddText(tc, C.red .. "▼ 花费|r", 12, 58, 52, 16, FS_SMALL)
    main.todayOutVal = AddText(tc, "", 66, 58, 206, 16, FS_SMALL, "RIGHT")
    local outTrk = CreateFrame("Frame", nil, tc)
    outTrk:SetPoint("TOPLEFT", tc, "TOPLEFT", 12, -75)
    outTrk:SetSize(258, 6)
    Shade(outTrk, 0.13, 0.15, 0.21, 0.96)
    main.todayOutBar = outTrk:CreateTexture(nil, "ARTWORK")
    main.todayOutBar:SetPoint("LEFT", outTrk, "LEFT", 0, 0)
    main.todayOutBar:SetSize(4, 6)
    main.todayOutBar:SetColorTexture(0.92, 0.32, 0.36, 0.95)
    main.todayExpVal = AddText(tc, "", 12, 83, 260, 15, FS_SMALL, "RIGHT")
    tc:SetScript("OnClick", DS.Try("今日收支明细", function() UI.ShowDayDetail(nil, "all") end))
    AttachTip(tc, TodayBarHoverLines)
    BindCardHover(tc, C.border[1], C.border[2], C.border[3], 0.45)
  end

  -- 卡片 3：当前/上一次刷本状态卡片（x=608..890, w=282, h=100，点击弹出本次副本收支明细）
  local top = CreateFrame("Button", nil, main)
  main.topCard = top
  top:SetSize(282, Y.H_TOP)
  top:SetPoint("TOPLEFT", main, "TOPLEFT", 608, -Y.TOP)
  top.bg = Shade(top, C.box[1], C.box[2], C.box[3], C.box[4])
  top.edges = ThinBorder(top, C.border[1], C.border[2], C.border[3], 0.45)
  main.topTopBar = top:CreateTexture(nil, "OVERLAY")
  main.topTopBar:SetPoint("TOPLEFT", top, "TOPLEFT", 1, -1)
  main.topTopBar:SetPoint("TOPRIGHT", top, "TOPRIGHT", -1, -1)
  main.topTopBar:SetHeight(2)
  main.topTopBar:SetColorTexture(0.42, 0.72, 0.98, 0.75)
  top:SetScript("OnClick", DS.Try("本次副本收支", function()
    if DS.data and (DS.data.current or DS.last or (DS.data.runs and #DS.data.runs > 0)) then
      UI.ShowRunDetail()
    elseif tab ~= "history" then
      tab = "history"
      ApplyTab()
      UI.RefreshMain()
    end
  end))
  top:SetScript("OnEnter", DS.Try("副本卡片提示", function(self)
    if self.tip then ShowTip(self) end
  end))
  top:SetScript("OnLeave", DS.Try("副本卡片提示", function()
    HideTip()
  end))
  BindCardHover(top, C.border[1], C.border[2], C.border[3], 0.45)
  main.topAccent = top:CreateTexture(nil, "OVERLAY")
  main.topAccent:SetPoint("TOPLEFT", top, "TOPLEFT", 0, 0)
  main.topAccent:SetPoint("BOTTOMLEFT", top, "BOTTOMLEFT", 0, 0)
  main.topAccent:SetWidth(3)
  main.topAccent:SetColorTexture(0.45, 0.72, 0.98, 0.85)
  main.topName = AddText(top, "", 12, 9, 178, 18, FS_BODY)
  main.topState = AddText(top, "", 192, 9, 80, 18, FS_SMALL, "RIGHT")
  main.topTime = AddText(top, "", 12, 34, 112, 34, 28)
  main.topCoin = AddText(top, "", 128, 38, 144, 26, FS_TITLE, "RIGHT")
  main.topInfo = AddText(top, "", 12, 76, 260, 18, FS_SMALL, "RIGHT")

  -- 爆本计时（左半区 x=20..662，右上角直接归位爆本规则切换按钮）
  AddText(main, UI.IconTag("Interface\\Icons\\INV_Misc_PocketWatch_01", 14) .. C.gold .. "爆本计时", 20, Y.LOCK_TITLE, 96, 22, FS_SECTION)
  B.rule = Button(main, "", 130, 22, function()
    local curLimit, curWin, curReset, curLeave, curGlobal = DS.db.settings.limit, DS.db.settings.window, DS.db.settings.lockByReset == true, DS.db.settings.lockByLeave == true, DS.db.settings.lockGlobal == true
    local nextPreset = RULE_PRESETS[1]
    for i, p in ipairs(RULE_PRESETS) do
      if p[1] == curLimit and p[2] == curWin and (p[3] == true) == curReset and (p[4] == true) == curGlobal and (p[5] == true) == curLeave then
        nextPreset = RULE_PRESETS[i % #RULE_PRESETS + 1]
        break
      end
    end
    DS.db.settings.lockGlobal = nextPreset[4] == true
    local suffix = nextPreset[5] and "lg" or ((nextPreset[3] and nextPreset[4]) and "rg" or (nextPreset[4] and "g" or (nextPreset[3] and "r" or "")))
    DS.Slash(string.format("rule %d%s %d", nextPreset[1], suffix, nextPreset[2]))
  end)
  B.rule:SetPoint("TOPLEFT", main, "TOPLEFT", 532, -(Y.LOCK_TITLE - 2))
  do
    local isForever = DS.IsForeverClient and DS.IsForeverClient()
    local ruleDefaultDesc = isForever
      and "当前默认「无限服」：过去 60 分钟内全账号最多 2 个副本进度（出本后释放）"
      or "当前默认「怀旧服」：过去 60 分钟内全账号最多 5 个副本进度（进本起算）"
    AttachTip(B.rule, {
      C.gold .. "爆本规则预设|r",
      ruleDefaultDesc,
      "可点此在 怀旧5次 / 正式10次 / 无限2次 等预设间切换，或进「设置」微调",
    })
  end

  -- 全本共享名额条：每个名额为带边框底槽 + 实时冷却进度填充的可视化胶囊
  do
    local sb = CreateFrame("Frame", nil, main)
    sb:SetSize(408, 20)
    sb:SetPoint("TOPLEFT", main, "TOPLEFT", 118, -(Y.LOCK_TITLE + 1))
    sb:EnableMouse(true)
    sb.tracks = {}
    sb.trackBgs = {}
    sb.pips = {}
    sb.caps = {}
    for i = 1, 5 do
      local trk = CreateFrame("Frame", nil, sb)
      trk:SetSize(26, 12)
      trk:SetPoint("LEFT", sb, "LEFT", (i - 1) * 30, 0)
      local trkBg = Shade(trk, 0.14, 0.17, 0.24, 0.85)
      trk:Hide()
      sb.tracks[i] = trk
      sb.trackBgs[i] = trkBg
      local p = trk:CreateTexture(nil, "ARTWORK")
      p:SetSize(24, 8)
      p:SetPoint("LEFT", trk, "LEFT", 1, 0)
      p:SetColorTexture(0.3, 0.3, 0.3, 0.6)
      p:Hide()
      sb.pips[i] = p
      local cap = trk:CreateTexture(nil, "OVERLAY")
      cap:SetSize(2, 8)
      cap:Hide()
      sb.caps[i] = cap
    end
    sb.text = Text(sb, FS_SMALL)
    sb.text:SetPoint("LEFT", sb, "LEFT", 64, 0)
    sb.text:SetSize(344, 20)
    sb:SetScript("OnEnter", DS.Try("提示", ShowTip))
    sb:SetScript("OnLeave", DS.Try("提示", HideTip))
    main.slotBar = sb
  end
  Rule(main, 20, Y.LOCK_HEAD + 20, 642, C.border[1], C.border[2], C.border[3], 0.35)
  main.headers = {}
  main.lockHead = {
    AddText(main, C.header .. "副本|r", 28, Y.LOCK_HEAD, 218, 20, FS_SMALL),
    AddText(main, C.header .. "倒计时|r", 252, Y.LOCK_HEAD, 128, 20, FS_SMALL, "RIGHT"),
    AddText(main, C.header .. "几点能进|r", 386, Y.LOCK_HEAD, 162, 20, FS_SMALL, "RIGHT"),
    AddText(main, C.header .. "操作|r", 556, Y.LOCK_HEAD, 102, 20, FS_SMALL, "RIGHT"),
  }
  main.lock = {}
  for i = 1, LOCK_ROWS do
    local line = CreateFrame("Frame", nil, main)
    line:SetSize(642, 26)
    line:SetPoint("TOPLEFT", main, "TOPLEFT", 20, -(Y.LOCK + (i - 1) * Y.LOCK_STEP))
    line:EnableMouse(true)
    Shade(line, 1, 1, 1, i % 2 == 0 and 0.04 or 0)
    line.hl = Shade(line, 1, 0.85, 0.35, 0.10)
    line.hl:Hide()
    line.progBar = line:CreateTexture(nil, "BORDER")
    line.progBar:SetPoint("TOPLEFT", line, "TOPLEFT", 3, -2)
    line.progBar:SetPoint("BOTTOMLEFT", line, "BOTTOMLEFT", 3, 2)
    line.progBar:SetWidth(4)
    line.progBar:Hide()
    line.accent = line:CreateTexture(nil, "OVERLAY")
    line.accent:SetPoint("TOPLEFT", line, "TOPLEFT", 0, 0)
    line.accent:SetPoint("BOTTOMLEFT", line, "BOTTOMLEFT", 0, 0)
    line.accent:SetWidth(3)
    line.accent:SetColorTexture(0.3, 0.8, 0.3, 0.9)
    line.accent:Hide()
    line.name = AddText(line, "", 8, 1, 218, 24, FS_BODY)
    line.left = AddText(line, "", 232, 1, 128, 24, FS_BODY, "RIGHT")
    line.at = AddText(line, "", 366, 1, 162, 24, FS_BODY, "RIGHT")
    line.mergeBtn = Button(line, "合并", 48, 20, function()
      local st = line.status
      if st and st.slotRow and DS.MergeSlotWithPrev then
        DS.MergeSlotWithPrev(st.group, st.at, st.charKey)
      end
    end, { C.gold .. "合并重复进度|r", "把同一副本误拆成 2 条的进度合并为 1 条" })
    line.mergeBtn:ClearAllPoints()
    line.mergeBtn:SetPoint("LEFT", line, "LEFT", 536, 0)
    line.mergeBtn:Hide()
    line.delBtn = Button(line, "删除", 48, 20, function()
      local st = line.status
      if st and st.slotRow and DS.DeleteLockSlot then
        DS.DeleteLockSlot(st.group, st.at, st.charKey)
      end
    end, { C.red .. "删除该条进度|r", "从爆本计时中直接移除这条进本记录" })
    line.delBtn:ClearAllPoints()
    line.delBtn:SetPoint("LEFT", line, "LEFT", 588, 0)
    line.delBtn:Hide()
    line:SetScript("OnEnter", DS.Try("提示", function(self)
      if self.tip then self.hl:Show() end
      ShowTip(self)
    end))
    line:SetScript("OnLeave", DS.Try("提示", function(self)
      self.hl:Hide()
      HideTip()
    end))
    line:SetScript("OnMouseUp", DS.Try("爆本合并", function(self, button)
      if button == "RightButton" and self.status and self.status.slotRow and DS.MergeSlotWithPrev then
        DS.MergeSlotWithPrev(self.status.group, self.status.at, self.status.charKey)
      end
    end))
    main.lock[i] = line
  end
  main.blocked = AddText(main, "", 28, Y.BLOCKED, 498, 20, FS_SMALL)

  -- 右侧净值趋势卡片（x=672..890, y=166..344，带网格参考线、柱顶高光与今日标记）
  do
    local tb = CreateFrame("Frame", nil, main)
    tb:SetSize(218, 178)
    tb:SetPoint("TOPLEFT", main, "TOPLEFT", 672, -Y.LOCK_TITLE)
    tb.bg = ShadeInset(tb, 1, 0.08, 0.10, 0.15, 0.78)
    tb.edges = ThinBorder(tb, C.border[1], C.border[2], C.border[3], 0.45)
    tb.days = 7
    tb.title = AddText(tb, UI.IconTag("Interface\\Icons\\INV_Misc_Coin_17", 13) .. C.gold .. "净值趋势|r", 10, 8, 76, 20, FS_SECTION)
    tb.legend = AddText(tb, C.gold .. "■|r" .. C.dim .. "现 |r" .. C.blue .. "■|r" .. C.dim .. "物 |r" .. C.green .. "■|r" .. C.dim .. "涨|r", 84, 11, 72, 16, FS_SMALL - 1, "LEFT")
    tb.toggleBtn = Button(tb, "近7天", 54, 22, function()
      tb.days = (tb.days == 7) and 30 or 7
      tb.toggleBtn:SetText(tb.days == 7 and "近7天" or "近30天")
      if tb.Refresh then tb.Refresh() end
    end)
    tb.toggleBtn:ClearAllPoints()
    tb.toggleBtn:SetPoint("TOPRIGHT", tb, "TOPRIGHT", -8, -7)
    Rule(tb, 10, 32, 198, C.border[1], C.border[2], C.border[3], 0.30)

    local chartW, chartH = 198, 102
    -- 三条柔和横向网格参考线，增强图表空间坐标感
    for g = 1, 3 do
      local gy = 38 + math.floor(chartH * (g / 4))
      local gl = tb:CreateTexture(nil, "BACKGROUND")
      gl:SetPoint("TOPLEFT", tb, "TOPLEFT", 10, -gy)
      gl:SetSize(chartW, 1)
      gl:SetColorTexture(0.35, 0.42, 0.56, 0.16)
    end
    local baseLine = tb:CreateTexture(nil, "BORDER")
    baseLine:SetPoint("TOPLEFT", tb, "TOPLEFT", 10, -(38 + chartH))
    baseLine:SetSize(chartW, 1)
    baseLine:SetColorTexture(0.42, 0.50, 0.66, 0.35)

    tb.bars = {}
    for i = 1, 30 do
      local bar = CreateFrame("Button", nil, tb)
      bar:SetSize(6, chartH)
      bar:SetPoint("TOPLEFT", tb, "TOPLEFT", 10, -38)
      -- 下段：金色 = 现金；中段：天蓝 = 物品；顶段：翠绿 = 较前日增长（真实占比）；下跌时上方半透明红段 = 回落缺口
      bar.cashFill = bar:CreateTexture(nil, "ARTWORK")
      bar.cashFill:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
      bar.cashFill:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, 0)
      bar.cashFill:SetHeight(2)
      bar.cashFill:SetColorTexture(0.95, 0.78, 0.25, 0.92)
      bar.itemFill = bar:CreateTexture(nil, "ARTWORK")
      bar.itemFill:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 2)
      bar.itemFill:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, 2)
      bar.itemFill:SetHeight(2)
      bar.itemFill:SetColorTexture(0.30, 0.74, 0.96, 0.90)
      bar.dropGhost = bar:CreateTexture(nil, "ARTWORK")
      bar.dropGhost:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 4)
      bar.dropGhost:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, 4)
      bar.dropGhost:SetHeight(2)
      bar.dropGhost:Hide()
      bar.cap = bar:CreateTexture(nil, "OVERLAY")
      bar.cap:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 4)
      bar.cap:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, 4)
      bar.cap:SetHeight(2)
      bar.cap:Hide()
      AttachTip(bar, function()
        local p = bar.point
        if not p then return { C.dim .. "暂无数据|r" } end
        if not p.hasData then
          return { C.gold .. p.day .. "|r", C.dim .. "未登录|r" }
        end
        local tot = math.max(1, tonumber(p.total) or 0)
        local cashV = math.max(0, tonumber(p.cash) or 0)
        local itemV = math.max(0, tonumber(p.items) or 0)
        local cashPct = math.floor(cashV * 100 / tot + 0.5)
        local itemPct = math.max(0, 100 - cashPct)
        local lines = {
          C.gold .. p.day .. (bar.isLatest and "（今日实时）" or "") .. "|r",
          string.format("总资产：%s%s|r", C.white, DS.Money(p.total or 0)),
          string.format("%s■ 现金：%s|r %s(%d%%)|r", C.gold, DS.Money(cashV), C.dim, cashPct),
          string.format("%s■ 物品：%s|r %s(%d%%)|r", C.blue, DS.Money(itemV), C.dim, itemPct),
        }
        if p.deltaPrev ~= nil then
          local up = p.deltaPrev >= 0
          local c = up and C.green or C.red
          local prevTot = tot - p.deltaPrev
          local extra = ""
          if prevTot > 0 and p.deltaPrev ~= 0 then
            local pctPrev = p.deltaPrev * 100 / prevTot
            if p.deltaPrev > 0 then
              local sharePct = p.deltaPrev * 100 / tot
              extra = string.format(" %s(%+.1f%%，占总%.1f%%)|r", C.dim, pctPrev, sharePct)
            else
              extra = string.format(" %s(%+.1f%%)|r", C.dim, pctPrev)
            end
          end
          lines[#lines + 1] = string.format("%s■ 较前日：%s %s|r%s", c, up and "▲" or "▼", DS.Money(p.deltaPrev, true), extra)
        end
        return lines
      end)
      tb.bars[i] = bar
    end

    tb.deltaText = AddText(tb, "", 10, 148, 198, 20, FS_SMALL, "LEFT")

    tb.Refresh = function()
      if not DS.AssetTrend then return end
      local tr = DS.AssetTrend(tb.days)
      local pts = tr.points or {}
      local n = #pts
      local step = n > 0 and (chartW / n) or chartW
      local barW = math.max(3, math.floor(step - (n <= 7 and 6 or 2)))
      local maxVal = math.max(1, tonumber(tr.maxVal) or 1)
      local maxBarH = chartH - 4
      for i = 1, 30 do
        local bar = tb.bars[i]
        local p = pts[i]
        if p and i <= n then
          bar.point = p
          bar.isLatest = (i == n)
          local xOff = 10 + math.floor((i - 1) * step + (step - barW) * 0.5)
          bar:ClearAllPoints()
          bar:SetPoint("TOPLEFT", tb, "TOPLEFT", xOff, -38)
          bar:SetSize(barW, chartH)
          if p.hasData and (tonumber(p.total) or 0) > 0 then
            -- 以 0 为基准按真实总资产比例绘制柱高；上涨时顶段绿块按真实增量占比切分（baseH + gainH == h），下跌时上方以半透明红段显示回落缺口
            local tot = math.max(1, tonumber(p.total) or 0)
            local h = math.max(6, math.floor(maxBarH * math.min(1, tot / maxVal) + 0.5))
            local delta = tonumber(p.deltaPrev)
            local alpha = bar.isLatest and 0.98 or 0.86
            local baseH = h
            local gainH = 0
            if delta and delta > 0 then
              gainH = math.floor(h * math.min(1, delta / tot) + 0.5)
              gainH = math.max(2, math.min(math.max(2, h - 4), gainH))
              baseH = math.max(2, h - gainH)
            end
            local cashV = math.max(0, tonumber(p.cash) or 0)
            local itemV = math.max(0, tonumber(p.items) or 0)
            local partsSum = cashV + itemV
            if partsSum <= 0 then partsSum = tot; cashV = tot end
            local cashH = math.floor(baseH * (cashV / partsSum) + 0.5)
            local itemH = baseH - cashH
            if cashH > 0 then
              bar.cashFill:ClearAllPoints()
              bar.cashFill:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
              bar.cashFill:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, 0)
              bar.cashFill:SetHeight(cashH)
              bar.cashFill:SetColorTexture(0.95, 0.78, 0.25, alpha)
              bar.cashFill:Show()
            else
              bar.cashFill:Hide()
            end
            if itemH > 0 then
              bar.itemFill:ClearAllPoints()
              bar.itemFill:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, cashH)
              bar.itemFill:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, cashH)
              bar.itemFill:SetHeight(itemH)
              bar.itemFill:SetColorTexture(0.30, 0.74, 0.96, alpha)
              bar.itemFill:Show()
            else
              bar.itemFill:Hide()
            end
            if delta and delta > 0 then
              bar.dropGhost:Hide()
              bar.cap:ClearAllPoints()
              bar.cap:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, baseH)
              bar.cap:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, baseH)
              bar.cap:SetHeight(gainH)
              bar.cap:SetColorTexture(0.24, 0.90, 0.48, alpha)
              bar.cap:Show()
            elseif delta and delta < 0 then
              local dropH = math.floor(maxBarH * math.min(1, (-delta) / maxVal) + 0.5)
              dropH = math.min(chartH - h, math.max(2, dropH))
              if dropH > 0 then
                bar.dropGhost:ClearAllPoints()
                bar.dropGhost:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, h)
                bar.dropGhost:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, h)
                bar.dropGhost:SetHeight(dropH)
                bar.dropGhost:SetColorTexture(0.96, 0.34, 0.38, 0.34)
                bar.dropGhost:Show()
              else
                bar.dropGhost:Hide()
              end
              bar.cap:ClearAllPoints()
              bar.cap:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, math.max(0, h - 2))
              bar.cap:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, math.max(0, h - 2))
              bar.cap:SetHeight(2)
              bar.cap:SetColorTexture(0.98, 0.38, 0.40, 0.98)
              bar.cap:Show()
            else
              bar.dropGhost:Hide()
              bar.cap:ClearAllPoints()
              bar.cap:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, math.max(0, h - 2))
              bar.cap:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, math.max(0, h - 2))
              bar.cap:SetHeight(2)
              bar.cap:SetColorTexture(0.75, 0.86, 1.00, 0.92)
              bar.cap:Show()
            end
          else
            bar.cashFill:ClearAllPoints()
            bar.cashFill:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
            bar.cashFill:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, 0)
            bar.cashFill:SetHeight(2)
            bar.cashFill:SetColorTexture(0.32, 0.36, 0.44, 0.30)
            bar.cashFill:Show()
            bar.itemFill:Hide()
            bar.dropGhost:Hide()
            bar.cap:Hide()
          end
          bar:Show()
        else
          bar.point = nil
          bar.isLatest = nil
          bar.cashFill:Hide()
          bar.itemFill:Hide()
          bar.dropGhost:Hide()
          bar.cap:Hide()
          bar:Hide()
        end
      end
      if tr.hasHistory then
        local up = tr.delta >= 0
        local c = up and C.green or C.red
        local pct = tr.deltaPct and string.format(" (%+.1f%%)", tr.deltaPct) or ""
        SetText(tb.deltaText, string.format("%s%s %s%s|r", c, up and "▲" or "▼", DS.Money(tr.delta, true), pct))
      else
        SetText(tb.deltaText, C.dim .. "累计 2 天起显示涨跌|r")
      end
    end
    main.trendBox = tb
  end

  -- 页签：历史记录、按副本、按天、按周、按月、花费明细、高价值掉落。从左边 20 起排到 450；
  -- 右边的合计文字从 456 起、204 宽
  local function AddTab(key, text, width, x)
    local b = Button(main, text, width, Y.H_TAB, function()
      if tab ~= key or (key == "goals" and main.goalPanel and not main.goalPanel:IsShown()) then
        tab = key
        ApplyTab()
        UI.RefreshMain()
      end
    end)
    b:SetPoint("TOPLEFT", main, "TOPLEFT", x, -Y.TAB)
    local bar = b:CreateTexture(nil, "OVERLAY")
    bar:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 0.95)
    bar:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 4, 1)
    bar:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -4, 1)
    bar:SetHeight(2)
    bar:Hide()
    b.accentBar = bar
    tabButtons[key] = b
    return b
  end
  B.tabHistory = AddTab("history", UI.IconTag("Interface\\Icons\\INV_Misc_Map_01", 12) .. L("历史"), 76, 20)
  B.tabSummary = AddTab("summary", UI.IconTag("Interface\\Icons\\INV_Misc_Key_14", 12) .. L("副本"), 76, 99)
  B.tabPeriod = Button(main, UI.IconTag("Interface\\Icons\\INV_Misc_PocketWatch_01", 12) .. L("周期"), 76, Y.H_TAB, function()
    local target = UI.lastPeriodTab or "day"
    if tab ~= target then
      tab = target
      ApplyTab()
      UI.RefreshMain()
    end
  end)
  B.tabPeriod:SetPoint("TOPLEFT", main, "TOPLEFT", 178, -Y.TAB)
  do
    local bar = B.tabPeriod:CreateTexture(nil, "OVERLAY")
    bar:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 0.95)
    bar:SetPoint("BOTTOMLEFT", B.tabPeriod, "BOTTOMLEFT", 4, 1)
    bar:SetPoint("BOTTOMRIGHT", B.tabPeriod, "BOTTOMRIGHT", -4, 1)
    bar:SetHeight(2)
    bar:Hide()
    B.tabPeriod.accentBar = bar
  end
  -- 周期切换胶囊紧贴搜索框右侧（列表正上方同一行，消除跨屏跳跃）
  local function AddPeriodSub(key, text, x)
    local b = Button(main, text, 44, 22, function()
      if tab ~= key then
        tab = key
        ApplyTab()
        UI.RefreshMain()
      end
    end)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", main, "TOPLEFT", x, -(Y.COUNT - 1))
    b:Hide()
    tabButtons[key] = b
    return b
  end
  AddPeriodSub("day", "按天", 238)
  AddPeriodSub("week", "按周", 286)
  AddPeriodSub("month", "按月", 334)

  AddTab("incomes", UI.IconTag("Interface\\Icons\\INV_Misc_Coin_02", 12) .. L("收入"), 76, 257)
  AddTab("expenses", UI.IconTag("Interface\\Icons\\Trade_BlackSmithing", 12) .. L("花费"), 76, 336)
  AddTab("trades", UI.IconTag("Interface\\Icons\\INV_Misc_Coin_05", 12) .. L("交易"), 76, 415)
  AddTab("valuables", UI.IconTag("Interface\\Icons\\INV_Misc_Gem_01", 12) .. L("掉落"), 76, 494)
  AddTab("auction", UI.IconTag("Interface\\Icons\\INV_Misc_Coin_17", 12) .. L("拍卖"), 76, 573)
  AddTab("farms", UI.IconTag("Interface\\Icons\\INV_Misc_Herb_07", 12) .. L("野外"), 76, 652)
  AddTab("raid", UI.IconTag("Interface\\Icons\\INV_Misc_Bone_Skull_02", 12) .. L("首领"), 76, 731)
  AddTab("goals", UI.IconTag("Interface\\Icons\\INV_Misc_Trophy_Argent", 12) .. L("挑战"), 80, 810)
  if UI.BuildGoalPanel then
    main.goalPanel = UI.BuildGoalPanel(main, 20, Y.COUNT - 2, 870, 392)
    if main.goalPanel then main.goalPanel:Hide() end
  end
  main.searchBox = CreateSearchBox(main, 20, Y.COUNT - 1, 210, "搜索名称 / 物品...", function(q)
    if (UI.mainQuery or "") ~= q then
      UI.mainQuery = q
      page = 1
      RefreshList()
    end
  end)
  -- 工具栏中央：自适应当前页签的可视化分类占比迷你示意图条（x=386..610）
  do
    local bb = CreateFrame("Frame", nil, main)
    bb:SetSize(224, 20)
    bb:SetPoint("TOPLEFT", main, "TOPLEFT", 386, -Y.COUNT)
    bb:EnableMouse(true)
    local trk = CreateFrame("Frame", nil, bb)
    trk:SetPoint("LEFT", bb, "LEFT", 0, 0)
    trk:SetSize(104, 8)
    Shade(trk, 0.13, 0.15, 0.21, 0.95)
    bb.track = trk
    bb.segs = {}
    for sIdx = 1, 6 do
      local seg = trk:CreateTexture(nil, "ARTWORK")
      seg:SetHeight(8)
      seg:SetWidth(1)
      seg:Hide()
      bb.segs[sIdx] = seg
    end
    bb.label = AddText(bb, "", 110, 1, 114, 18, FS_SMALL, "LEFT")
    bb:SetScript("OnEnter", DS.Try("构成提示", ShowTip))
    bb:SetScript("OnLeave", DS.Try("构成提示", HideTip))
    bb:Hide()
    main.breakdownBox = bb
  end
  main.count = AddText(main, "", 618, Y.COUNT, MAIN_W - 638, 20, FS_SMALL, "RIGHT")

  -- 列表的表头和行（表头支持左键点击排序）。主窗口支持鼠标滚轮上下翻页
  BindWheelPaging(main, function(step)
    if tab == "goals" then
      if UI.GoalPanelStepPage then UI.GoalPanelStepPage(step) end
      return
    end
    page = math.max(1, page + step)
    UI.RefreshMain()
  end)
  local list = CreateFrame("Frame", nil, main)
  main.headerBar = list
  main.headerBtns = {}
  list:SetSize(MAIN_W - 40, ROW_H)
  list:SetPoint("TOPLEFT", main, "TOPLEFT", 20, -Y.LIST_HEAD)
  for i = 1, 6 do
    local cols = COLS.history
    local hb = CreateFrame("Button", nil, list)
    hb:SetPoint("LEFT", list, "LEFT", cols[i].x, 0)
    hb:SetSize(cols[i].w, ROW_H)
    local colIndex = i
    hb:SetScript("OnClick", DS.Try("点击表头排序", function()
      UI.SortByColumn(colIndex)
    end))
    local fs = Text(hb, FS_SMALL, cols[i].right and "RIGHT" or "LEFT")
    fs:SetAllPoints(hb)
    fs:SetText(C.header .. cols[i].title .. "|r")
    main.headerBtns[i] = hb
    main.headers[i] = fs
  end
  main.listRule = Rule(main, 20, Y.LIST_HEAD + ROW_H - 2, MAIN_W - 40)
  for i = 1, ROWS do
    local row = CreateFrame("Button", nil, main)
    row:SetSize(MAIN_W - 40, ROW_H)
    row:SetPoint("TOPLEFT", main, "TOPLEFT", 20, -(Y.LIST + (i - 1) * ROW_H))
    Shade(row, 1, 1, 1, i % 2 == 0 and 0.035 or 0)
    row.bar = row:CreateTexture(nil, "BORDER")
    row.bar:Hide()
    row.hl = Shade(row, 1, 0.85, 0.35, 0.14)
    row.hl:Hide()
    if row.RegisterForClicks then
      row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end
    row:SetScript("OnClick", DS.Try("记录操作", function(self, button)
      if not self.record or not self.recordKind then
        return
      end
      if button == "LeftButton" and self.recordKind == "run" then
        UI.ShowRunDetail(self.record, false)
        return
      elseif button == "LeftButton" and self.recordKind == "summary" then
        tab = "history"
        UI.historyFilter = "all"
        ApplyTab()
        if main.searchBox and main.searchBox.SetQuery then
          main.searchBox:SetQuery(self.record.name or "")
        else
          UI.mainQuery = self.record.name or ""
        end
        page = 1
        UI.RefreshMain()
        return
      elseif button == "LeftButton" and self.recordKind == "periodDay" then
        UI.ShowDayDetail(self.record.key, "all")
        return
      elseif button == "LeftButton" and self.recordKind == "raidLoot" then
        UI.OpenRaidPricePopup(self.record)
        return
      elseif button == "LeftButton" and self.recordKind == "bossKill" then
        local drops = self.record.drops
        if type(drops) == "table" and #drops > 0 then
          self.dropCycle = ((self.dropCycle or 0) % #drops) + 1
          local d = drops[self.dropCycle]
          if d then
            OpenItemPopup(d.link or d.id)
          end
        end
        return
      elseif button == "LeftButton" and self.recordKind == "valuable" then
        OpenItemPopup(self.record.link or self.record.item)
        return
      elseif button == "LeftButton" and (self.recordKind == "craftPending" or self.recordKind == "auctionItem") then
        OpenItemPopup(self.record.itemID)
        return
      elseif button == "LeftButton" and self.recordKind == "trade" then
        local links = {}
        local function addFromList(arr)
          if type(arr) ~= "table" then return end
          for _, s in ipairs(arr) do
            for _, l in ipairs(ExtractItemLinks(s)) do
              links[#links + 1] = l
            end
          end
        end
        addFromList(self.record.takeItems)
        addFromList(self.record.giveItems)
        if #links > 0 then
          self.dropCycle = ((self.dropCycle or 0) % #links) + 1
          OpenItemPopup(links[self.dropCycle])
        end
        return
      elseif button == "LeftButton" and (self.recordKind == "income" or self.recordKind == "expense") then
        local links = ExtractItemLinks(self.record.detail)
        if #links > 0 then
          self.dropCycle = ((self.dropCycle or 0) % #links) + 1
          OpenItemPopup(links[self.dropCycle])
        end
        return
      end
      if button ~= "RightButton" then
        return
      end
      if self.recordKind == "auctionItem" then
        return
      end
      if self.record.grouped then
        DS.Print("该行为按天合并的小额汇总，请点击顶部「今日收支」卡片逐笔删除。")
        return
      end
      if self.record.char then
        DS.Print("跨角色总览模式下无法直接删除，请先切换为「当前角色」再操作。")
        return
      end
      local shift = type(IsShiftKeyDown) == "function" and IsShiftKeyDown()
      if not shift then
        DS.Print("按住 Shift + 右键可删除该条记录（防止误删）。")
        return
      end
      local ok = false
      if self.recordKind == "run" then
        ok = DS.DeleteRun(self.record)
      elseif self.recordKind == "expense" then
        ok = DS.DeleteExpense(self.record)
      elseif self.recordKind == "income" then
        ok = DS.DeleteIncome(self.record)
      elseif self.recordKind == "trade" then
        ok = DS.DeleteTrade(self.record)
      elseif self.recordKind == "valuable" then
        ok = DS.DeleteValuable(self.record)
      elseif self.recordKind == "craftPending" then
        ok = DS.ClearPendingCraft(self.record.name, self.record.itemID) > 0
      elseif self.recordKind == "farm" then
        ok = DS.DeleteFarm(self.record)
      elseif self.recordKind == "raidLoot" then
        ok = DS.DeleteRaidLoot(self.record.raw or self.record)
      elseif self.recordKind == "bossKill" then
        ok = DS.DeleteBossKill(self.record)
      end
      if ok then
        HideTip()
        DS.Print("已删除该条记录。")
      end
    end))
    row.cells = {}
    for c = 1, 6 do
      row.cells[c] = Text(row, FS_CELL)
      row.cells[c]:SetHeight(ROW_H)
    end
    row:SetScript("OnEnter", DS.Try("提示", function(self)
      self.hl:Show()
      ShowTip(self)
    end))
    row:SetScript("OnLeave", DS.Try("提示", function(self)
      self.hl:Hide()
      HideTip()
    end))
    rows[i] = row
  end
  main.emptyState = AddText(main, "", 20, Y.LIST + 130, MAIN_W - 40, 26, FS_BODY, "CENTER")
  main.emptyState:Hide()

  -- 列表与底部操作栏之间的细分割线
  Rule(main, 20, Y.BOTTOM - 9, MAIN_W - 40, C.border[1], C.border[2], C.border[3], 0.35)

  -- 筛选按钮归位至搜索框右侧（列表正上方）：左键循环切换，右键一键回到「全部」
  B.filter = Button(main, "筛选：全部", 116, 22, function(_, button)
    if button == "RightButton" then
      if tab == "history" then UI.historyFilter = "all"
      elseif tab == "incomes" then incomeFilter = "all"
      elseif tab == "raid" then UI.bossKillFilter = "all"
      elseif tab == "auction" then
        if DS.db and DS.db.settings then DS.db.settings.auctionSort = "amount" end
      else expenseFilter = "all" end
      page = 1
      UI.RefreshMain()
      return
    end
    if tab == "history" then
      local nextIdx = 1
      for i, k in ipairs(UI.HISTORY_FILTERS) do
        if k == UI.historyFilter then
          nextIdx = i % #UI.HISTORY_FILTERS + 1
          break
        end
      end
      UI.historyFilter = UI.HISTORY_FILTERS[nextIdx]
    elseif tab == "incomes" then
      local nextIdx = 1
      for i, k in ipairs(INCOME_FILTERS) do
        if k == incomeFilter then
          nextIdx = i % #INCOME_FILTERS + 1
          break
        end
      end
      incomeFilter = INCOME_FILTERS[nextIdx]
    elseif tab == "raid" then
      local nextIdx = 1
      for i, k in ipairs(UI.BOSS_FILTERS) do
        if k == UI.bossKillFilter then
          nextIdx = i % #UI.BOSS_FILTERS + 1
          break
        end
      end
      UI.bossKillFilter = UI.BOSS_FILTERS[nextIdx]
    elseif tab == "auction" then
      if DS.db and DS.db.settings then
        DS.db.settings.auctionSort = (DS.db.settings.auctionSort == "time") and "amount" or "time"
      end
    else
      local nextIdx = 1
      for i, k in ipairs(EXPENSE_FILTERS) do
        if k == expenseFilter then
          nextIdx = i % #EXPENSE_FILTERS + 1
          break
        end
      end
      expenseFilter = EXPENSE_FILTERS[nextIdx]
    end
    page = 1
    UI.RefreshMain()
  end)
  if B.filter.RegisterForClicks then
    B.filter:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  end
  B.filter:SetPoint("TOPLEFT", main, "TOPLEFT", 238, -(Y.COUNT - 1))
  AttachTip(B.filter, { C.gold .. "快速筛选 / 排序|r", "左键：循环切换类别或时段", "右键：一键重置回「全部」" })
  B.filter:Hide()

  -- 底部栏：左侧翻页 + 精简手势指引，右侧带图标直达五大分析工具（资产 / 配方 / 效率 / 首领纪录 / 掉落监控）
  B.prev = Button(main, "上一页", 70, 28, function()
    page = page - 1
    UI.RefreshMain()
  end)
  B.prev:SetPoint("TOPLEFT", main, "TOPLEFT", 20, -Y.BOTTOM)
  main.pageText = AddText(main, "", 94, Y.BOTTOM + 5, 50, 20, FS_SMALL, "CENTER")
  B.next = Button(main, "下一页", 70, 28, function()
    page = page + 1
    UI.RefreshMain()
  end)
  B.next:SetPoint("TOPLEFT", main, "TOPLEFT", 148, -Y.BOTTOM)
  AddText(main, C.dim .. "滚轮翻页 · 左键详情 · Shift+右键删|r", 226, Y.BOTTOM + 5, 198, 20, FS_SMALL)

  B.bank = Button(main, UI.IconTag("Interface\\Icons\\INV_Misc_Bag_10", 13) .. L("资产监控"), 90, 28, function()
    UI.ShowBank()
  end)
  B.bank:SetPoint("TOPLEFT", main, "TOPLEFT", 428, -Y.BOTTOM)
  AttachTip(B.bank, BankHoverLines)

  B.craftProfit = Button(main, UI.IconTag("Interface\\Icons\\Trade_Alchemy", 13) .. L("配方利润"), 90, 28, function()
    UI.ShowCraftProfit()
  end)
  B.craftProfit:SetPoint("TOPLEFT", main, "TOPLEFT", 522, -Y.BOTTOM)
  AttachTip(B.craftProfit, { C.gold .. "配方制造利润榜|r", "材料成本 vs 拍卖行一口价（扣 5% 手续费净利）" })

  B.gphRank = Button(main, UI.IconTag("Interface\\Icons\\INV_Misc_PocketWatch_01", 13) .. L("效率排行"), 90, 28, function()
    UI.ShowGphRanking()
  end)
  B.gphRank:SetPoint("TOPLEFT", main, "TOPLEFT", 616, -Y.BOTTOM)
  AttachTip(B.gphRank, { C.gold .. "刷金效率排行|r", "横向对比各副本与野外 Farm 每小时收益" })

  B.bossRank = Button(main, "|TInterface\\TargetingFrame\\UI-TargetingFrame-Skull:13:13:0:0|t " .. L("首领纪录"), 90, 28, function()
    UI.ShowBossRecords()
  end)
  B.bossRank:SetPoint("TOPLEFT", main, "TOPLEFT", 710, -Y.BOTTOM)
  AttachTip(B.bossRank, { C.gold .. "首领最快纪录榜|r", "查看全首领最快击杀纪录与累计击杀数" })

  B.dropWatch = Button(main, UI.IconTag("Interface\\Icons\\INV_Misc_Rune_06", 13) .. L("掉落监控"), 90, 28, function()
    UI.ShowDropWatch()
  end)
  B.dropWatch:SetPoint("TOPLEFT", main, "TOPLEFT", 804, -Y.BOTTOM)
  AttachTip(B.dropWatch, { C.gold .. "物品掉落率监控|r", "自定义监控任意物品：实时统计击杀、掉落、掉率与每小时效率" })

  ApplyTab()
end

local function EnsureMain()
  if not UI._allCharsLoaded and DS.db and DS.db.settings then
    UI._allCharsLoaded = true
    if type(DS.db.settings.allChars) == "boolean" then
      allChars = DS.db.settings.allChars
    end
  end
  if not main then
    BuildMain()
  end
end

function UI.Show()
  if not DS.db then
    return
  end
  DS.data = DS.data or DS.Data()
  EnsureMain()
  ApplyTab()
  main:Show()
  UI.RefreshMain()
end

function UI.Hide()
  if main then
    main:Hide()
  end
end

function UI.Toggle()
  if main and main:IsShown() then
    main:Hide()
  else
    UI.Show()
  end
end

function UI.ResetPos()
  if not DS.db then
    return
  end
  DS.db.settings.hudPos = { to = "BOTTOM", x = 0, y = 250 }
  DS.db.settings.mainPos = { to = "CENTER", x = 0, y = 40 }
  DS.db.settings.hud = "always"
  DS.db.settings.hudSet = true
  if hud and not InCombat() then
    hud:ClearAllPoints()
    hud:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 250)
  end
  if main and not InCombat() then
    main:ClearAllPoints()
    main:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
  end
  if DS.db and DS.db.settings then
    DS.db.settings.dropWatchPos = nil
  end
  if _G.CHGoldStatsDropWatchHUD and not InCombat() then
    _G.CHGoldStatsDropWatchHUD:ClearAllPoints()
    _G.CHGoldStatsDropWatchHUD:SetPoint("TOP", UIParent, "TOP", 0, -140)
  end
  if DS.db and DS.db.settings then
    DS.db.settings.goalHudPos = nil
  end
  if _G.CHGoldStatsGoalHUD and not InCombat() then
    _G.CHGoldStatsGoalHUD:ClearAllPoints()
    _G.CHGoldStatsGoalHUD:SetPoint("TOP", UIParent, "TOP", 0, -82)
  end
  DS.Refresh()
end

-- 每秒一次（isTick=true），有别的事件时也会叫（isTick=false）：按需更新小面板和开着的主窗口
function UI.Refresh(isTick)
  if not DS.db then
    return
  end
  if not UI._allCharsLoaded and DS.db.settings then
    UI._allCharsLoaded = true
    if type(DS.db.settings.allChars) == "boolean" then
      allChars = DS.db.settings.allChars
    end
  end
  EnsureHud()
  UI.UpdateHud(isTick)
  if not isTick or not UI._minimapInited then
    UI._minimapInited = true
    pcall(UpdateMinimapBtn)
  end
  if UI.RefreshDropWatchHUD then
    pcall(UI.RefreshDropWatchHUD)
  end
  if UI.RefreshGoalHUD then
    pcall(UI.RefreshGoalHUD)
  end
  if main and main:IsShown() then
    local curRev = DS._dataRev or 0
    local needMain = (not isTick) or (UI._lastMainRev ~= curRev) or HasDynamicTimerActive(time())
    if needMain then
      UI._lastMainRev = curRev
      if tabButtons and tabButtons.goals and DS.GoalStats then
        local gst = DS.GoalStats()
        local ost = DS.OfficialGoalStats and DS.OfficialGoalStats() or { active = 0 }
        local totAct = (gst.active or 0) + (ost.active or 0)
        local gIco = UI.IconTag("Interface\\Icons\\INV_Misc_Trophy_Argent", 12)
        local nextPlain = totAct > 0 and string.format("%s挑战(%d)", gIco, totAct) or (gIco .. L("挑战"))
        if tabButtons.goals.plain ~= nextPlain then
          tabButtons.goals.plain = nextPlain
          SetTabButton(tabButtons.goals, tab == "goals")
        end
      end
      UI.RefreshMain()
    end
  end
  if not isTick and UI.enchantFrame and UI.enchantFrame:IsShown() and UI.enchantFrame.Refresh then
    UI.enchantFrame.Refresh()
  end
end

function UI.ExportFrame()
  return exportFrame
end

function UI.ResetFilters()
  allChars = false
  if DS.db and DS.db.settings then
    DS.db.settings.allChars = false
  end
  expenseFilter = "all"
  incomeFilter = "all"
  UI.historyFilter = "all"
  UI.mainQuery = ""
  if main and main.searchBox and main.searchBox.SetQuery then
    main.searchBox:SetQuery("")
  end
end

-- 给诊断和测试用的
function UI.Main()
  return main
end

function UI.Hud()
  return hud
end

-- 鼠标指向游戏内任意物品时，实时在提示框底部显示银行库存与估价波动
local tooltipHooked = false
local function AppendBankTooltipLine(tooltip, itemID)
  if not tooltip or not itemID or not DS.ready then
    return
  end
  if DS.db and DS.db.settings and DS.db.settings.itemTooltip == false then
    return
  end
  local curPrice = (DS.CurrentAssetPrice and DS.CurrentAssetPrice(itemID)) or (DS.ItemPrice and DS.ItemPrice(itemID)) or nil

  -- 1. 银行 / 邮箱实时库存
  if DS.StorageItemCounts then
    local bankCnt, mailCnt = DS.StorageItemCounts(itemID, allChars)
    if bankCnt > 0 or mailCnt > 0 then
      local parts = {}
      if bankCnt > 0 then parts[#parts + 1] = string.format("银行 ×%d", bankCnt) end
      if mailCnt > 0 then parts[#parts + 1] = string.format("邮箱 ×%d", mailCnt) end
      local cntText = table.concat(parts, "  ")
      local totalCnt = bankCnt + mailCnt
      local msg
      if curPrice and curPrice > 0 then
        msg = string.format("%s%s|r（单价 %s，总值 %s）", C.gold, cntText, DS.Money(curPrice), DS.Money(curPrice * totalCnt))
      else
        msg = string.format("%s%s|r", C.gold, cntText)
      end
      tooltip:AddDoubleLine(L("CH账本 库存："), L(msg), 0.55, 0.72, 0.90, 0.95, 0.95, 0.95)
    end
  end

  -- 2. 配方制造成本 & 扣 5% 手续费 AH 预估净利（在裁缝/专业/拍卖行鼠标指向即看）
  if DS.LiveCraftCost then
    local craftCost = DS.LiveCraftCost(itemID, nil)
    if craftCost and craftCost > 0 then
      if curPrice and curPrice > 0 then
        local netSell = math.floor(curPrice * 0.95 + 0.5)
        local profit = netSell - craftCost
        local pct = profit * 100 / craftCost
        local col = profit >= 0 and C.green or C.red
        local msg = string.format("成本 %s%s|r  AH净利 %s%s (%+.0f%%)|r", C.gold, DS.Money(craftCost), col, DS.Money(profit, true), pct)
        tooltip:AddDoubleLine(L("CH账本 制造："), L(msg), 0.55, 0.72, 0.90, 0.95, 0.95, 0.95)
      else
        tooltip:AddDoubleLine(L("CH账本 制造："), L("成本 ") .. C.gold .. DS.Money(craftCost) .. "|r", 0.55, 0.72, 0.90, 0.95, 0.95, 0.95)
      end
    end
  end

  -- 3. 历史拍卖行买入加权均价 & 浮动盈亏
  if DS.AvgBuyCost then
    local avgBuy = DS.AvgBuyCost(itemID)
    if avgBuy and avgBuy > 0 then
      if curPrice and curPrice > 0 then
        local diff = curPrice - avgBuy
        local col = diff >= 0 and C.green or C.red
        local msg = string.format("买入 %s%s|r  现价 %s (%s%s|r)", C.gold, DS.Money(avgBuy), DS.Money(curPrice), col, DS.Money(diff, true))
        tooltip:AddDoubleLine(L("CH账本 均价："), L(msg), 0.55, 0.72, 0.90, 0.95, 0.95, 0.95)
      else
        tooltip:AddDoubleLine(L("CH账本 均价："), L("买入 ") .. C.gold .. DS.Money(avgBuy) .. "|r", 0.55, 0.72, 0.90, 0.95, 0.95, 0.95)
      end
    end
  end

  -- 4. 附魔配方 / 公式图纸材料价位与总价
  if DS.FindEnchantRecipe and DS.CalcEnchantCost then
    local itemName = DS.ItemName and DS.ItemName(itemID) or nil
    local rec = itemName and DS.FindEnchantRecipe(itemName) or nil
    if rec then
      UI.AppendEnchantTooltip(tooltip, rec)
    end
  end
end

-- 将附魔所需各材料单价、小计与总价追加到提示框
function UI.AppendEnchantTooltip(tooltip, recipe)
  if not tooltip or not recipe or not DS.CalcEnchantCost then return end
  local res = DS.CalcEnchantCost(recipe)
  if not res then return end
  tooltip:AddLine(" ")
  tooltip:AddLine(C.gold .. "CH账本 附魔材料成本：|r", 0.95, 0.80, 0.25)
  for _, m in ipairs(res.mats) do
    local col = m.need == 0 and C.green or C.white
    local left = string.format("  %s%s ×%d|r %s(有%d)|r", col, m.name, m.req, C.grey, m.have)
    local right = m.unit > 0 and (DS.Money(m.unit) .. "/个 · " .. C.gold .. DS.Money(m.sub) .. "|r") or (C.dim .. "暂无市价|r")
    tooltip:AddDoubleLine(left, right, 1, 1, 1, 1, 1, 1)
  end
  local totRight = C.gold .. DS.Money(res.totalCost) .. "|r"
  if res.allReady then
    totRight = totRight .. " " .. C.green .. "(已备齐)|r"
  elseif res.missingCost > 0 then
    totRight = totRight .. string.format(" %s(还需 %s)|r", C.orange, DS.Money(res.missingCost))
  end
  tooltip:AddDoubleLine(C.gold .. "  材料总价：|r", totRight, 1, 1, 1, 1, 1, 1)
end

-- 在拍卖行中一键填入搜索某件附魔材料
local function SearchEnchantMatInAH(matName)
  if not matName or matName == "" then return end
  local ahNew = rawget(_G, "AuctionHouseFrame")
  if ahNew and ahNew.IsShown and ahNew:IsShown() and ahNew.SearchBar then
    local sb = ahNew.SearchBar
    if sb.SearchBox and sb.SearchBox.SetText then
      sb.SearchBox:SetText(matName)
    end
    if sb.StartSearch then
      pcall(sb.StartSearch, sb)
      return
    end
  end
  local bn = rawget(_G, "BrowseName")
  if bn and bn.SetText then
    bn:SetText(matName)
    local searchFn = rawget(_G, "AuctionFrameBrowse_Search")
    if type(searchFn) == "function" then
      pcall(searchFn)
      return
    end
  end
  DS.Print("请先打开拍卖行再点击「搜」，或手动搜索：" .. matName)
end

-- 附魔材料采购助手浮动小窗（点击附魔师发来的配方后常驻显示，拍卖行搜索时保持提示购买）
function UI.ShowEnchantHelper(recipe)
  local f = UI.enchantFrame
  if not f then
    f = Panel("CHGoldStatsEnchantHelper", UIParent, 340, 290)
    f:SetFrameStrata("HIGH")
    ShadeInset(f, 2, 0.06, 0.07, 0.10, 0.96)
    f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -24, -180)
    MakeDraggable(f, "enchantPos")
    AddText(f, C.gold .. "附魔材料采购助手|r", 12, 8, 220, 20, FS_SECTION)
    local close = Button(f, "X", 24, 20, function() f:Hide() end)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -8)
    Rule(f, 10, 32, 320, C.accent[1], C.accent[2], C.accent[3], 0.45)
    f.titleTxt = AddText(f, "", 12, 38, 316, 20, FS_BODY)
    f.totalTxt = AddText(f, "", 12, 58, 316, 18, FS_SMALL)
    Rule(f, 10, 80, 320, C.border[1], C.border[2], C.border[3], 0.35)
    f.rows = {}
    for i = 1, 7 do
      local r = CreateFrame("Frame", nil, f)
      r:SetSize(320, 24)
      r:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -(86 + (i - 1) * 26))
      r:EnableMouse(true)
      r:SetScript("OnMouseUp", function(_, btn)
        if btn == "LeftButton" and r.matID then
          OpenItemPopup(r.matID)
        end
      end)
      r.name = AddText(r, "", 2, 3, 150, 18, FS_SMALL)
      r.qty = AddText(r, "", 154, 3, 52, 18, FS_SMALL, "RIGHT")
      r.cost = AddText(r, "", 208, 3, 72, 18, FS_SMALL, "RIGHT")
      r.btn = Button(r, "搜", 34, 20, function()
        if r.matName then SearchEnchantMatInAH(r.matName) end
      end)
      r.btn:SetPoint("RIGHT", r, "RIGHT", 0, 0)
      f.rows[i] = r
    end
    f.hint = AddText(f, C.dim .. "点击拍卖行「搜」自动填入材料名；买齐后自动变绿|r", 12, 268, 316, 16, FS_SMALL)
    f.Refresh = function()
      local rec = f.recipe
      if not rec or not DS.CalcEnchantCost then return end
      local res = DS.CalcEnchantCost(rec)
      if not res then return end
      SetText(f.titleTxt, C.gold .. rec.name .. "|r")
      if res.allReady then
        f.totalTxt:SetText(string.format("%s材料已全部备齐！|r 总价值 %s%s|r", C.green, C.gold, DS.MoneyIcon(res.totalCost, false, 10)))
      else
        f.totalTxt:SetText(string.format("总价 %s%s|r  还需采购 %s%s|r",
          C.gold, DS.MoneyIcon(res.totalCost, false, 10), C.orange, DS.MoneyIcon(res.missingCost, false, 10)))
      end
      local n = #res.mats
      for i = 1, 7 do
        local row = f.rows[i]
        local m = res.mats[i]
        if m then
          row.matID = m.id
          row.matName = m.name
          local ico = DS.ItemIconTag and DS.ItemIconTag(m.id, 12) or ""
          SetText(row.name, ico .. " " .. m.name)
          row.qty:SetText((m.need == 0 and C.green or C.red) .. string.format("%d/%d|r", m.have, m.req))
          row.cost:SetText(m.unit > 0 and DS.MoneyIcon(m.sub, false, 9) or (C.dim .. "无价|r"))
          row.btn:SetShown(m.need > 0)
          row:Show()
        else
          row.matID = nil
          row.matName = nil
          row:Hide()
        end
      end
      f:SetHeight(math.max(140, 114 + n * 26))
      f.hint:ClearAllPoints()
      f.hint:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 8)
    end
    UI.enchantFrame = f
  end
  if recipe then
    f.recipe = recipe
  end
  if f.recipe then
    f.Refresh()
    f:Show()
  end
  return f
end

UI.AppendItemTooltip = AppendBankTooltipLine

if not tooltipHooked then
  tooltipHooked = true
  local tdp = rawget(_G, "TooltipDataProcessor")
  local enum = rawget(_G, "Enum")
  if type(tdp) == "table" and type(tdp.AddTooltipPostCall) == "function"
    and type(enum) == "table" and type(enum.TooltipDataType) == "table" and enum.TooltipDataType.Item then
    pcall(tdp.AddTooltipPostCall, enum.TooltipDataType.Item, function(tooltip, data)
      if type(data) == "table" and data.id then
        AppendBankTooltipLine(tooltip, tonumber(data.id))
      end
    end)
  elseif GameTooltip and type(GameTooltip.HookScript) == "function" then
    pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetItem", function(tooltip)
      if type(tooltip.GetItem) == "function" then
        local _, link = tooltip:GetItem()
        local id = type(link) == "string" and tonumber(link:match("|Hitem:(%-?%d+)")) or nil
        if id then
          AppendBankTooltipLine(tooltip, id)
        end
      end
    end)
  end
  -- 监听玩家点击聊天栏里的附魔链接(|Henchant:...|h)或公式图纸(|Hitem:...|h[公式：...])
  local irt = rawget(_G, "ItemRefTooltip")
  if irt and type(irt.SetHyperlink) == "function" and type(hooksecurefunc) == "function" then
    pcall(hooksecurefunc, irt, "SetHyperlink", function(tooltip, link)
      if type(link) ~= "string" or not DS.FindEnchantRecipe then return end
      local spellID = link:match("enchant:(%d+)")
      local rec = DS.FindEnchantRecipe(link, spellID)
      if rec then
        if spellID and (not DS.db or not DS.db.settings or DS.db.settings.itemTooltip ~= false) then
          UI.AppendEnchantTooltip(tooltip, rec)
          tooltip:Show()
        end
        UI.ShowEnchantHelper(rec)
      end
    end)
  end
end

-- ---------------------------------------------------------------------------
-- 物品掉落率监控（Drop Watch）：独立悬浮追踪卡片栈 + 极简管理弹窗
-- 使用 do...end 作用域包裹，严控顶层 local 数量不超过 Lua 5.1 上限 200
-- ---------------------------------------------------------------------------
(function()
local DW_CARD_W, DW_CARD_H, DW_CARD_GAP, DW_ROWS = 356, 46, 4, 8
local dwHudRoot, dwBagMenuFrame
local dwHudCards, dwState = {}, { page = 1 }

local function DWFormatClock(secs)
  local s = math.max(0, math.floor(tonumber(secs) or 0))
  local h = math.floor(s / 3600)
  local m = math.floor((s % 3600) / 60)
  local sec = s % 60
  if h > 0 then
    return string.format("%d:%02d:%02d", h, m, sec)
  end
  return string.format("%02d:%02d", m, sec)
end

local function DWRedBtn(parent, text, w, h, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w or 46, h or 20)
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.56, 0.08, 0.08, 0.92)
  b.bg = bg
  local hi = b:CreateTexture(nil, "HIGHLIGHT")
  hi:SetAllPoints()
  hi:SetColorTexture(0.85, 0.22, 0.16, 0.35)
  ThinBorder(b, 0.78, 0.62, 0.28, 0.85)
  local fs = b:CreateFontString(nil, "OVERLAY")
  fs:SetAllPoints()
  fs:SetFont(STANDARD_TEXT_FONT or "Fonts\\ARKai_T.ttf", FS_SMALL, "OUTLINE")
  fs:SetJustifyH("CENTER")
  fs:SetJustifyV("MIDDLE")
  fs:SetTextColor(1, 0.88, 0.38, 1)
  fs:SetText(text)
  b.label = fs
  b:SetScript("OnClick", function()
    if onClick then onClick() end
  end)
  return b
end

local function EnsureDropWatchHUD()
  if dwHudRoot then return dwHudRoot end
  local f = CreateFrame("Frame", "CHGoldStatsDropWatchHUD", UIParent)
  f:SetSize(DW_CARD_W, DW_CARD_H)
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) self:StartMoving() end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint(1)
    if DS.db and DS.db.settings then
      DS.db.settings.dropWatchPos = { point = point or "CENTER", relPoint = relPoint or "CENTER", x = x or 0, y = y or 0 }
    end
  end)
  local pos = DS.db and DS.db.settings and DS.db.settings.dropWatchPos
  if type(pos) == "table" and pos.point then
    f:SetPoint(pos.point, UIParent, pos.relPoint or pos.point, pos.x or 0, pos.y or 0)
  else
    f:SetPoint("TOP", UIParent, "TOP", 0, -140)
  end
  dwHudRoot = f
  return f
end

local function EnsureDWCard(idx)
  if dwHudCards[idx] then return dwHudCards[idx] end
  local root = EnsureDropWatchHUD()
  local card = CreateFrame("Frame", nil, root)
  card:SetSize(DW_CARD_W, DW_CARD_H)
  card:SetPoint("TOPLEFT", root, "TOPLEFT", 0, -((idx - 1) * (DW_CARD_H + DW_CARD_GAP)))
  card:EnableMouse(true)
  card:RegisterForDrag("LeftButton")
  card:SetScript("OnDragStart", function() root:StartMoving() end)
  card:SetScript("OnDragStop", function()
    root:StopMovingOrSizing()
    local point, _, relPoint, x, y = root:GetPoint(1)
    if DS.db and DS.db.settings then
      DS.db.settings.dropWatchPos = { point = point or "CENTER", relPoint = relPoint or "CENTER", x = x or 0, y = y or 0 }
    end
  end)
  ShadeInset(card, 0, 0.055, 0.065, 0.095, 0.90)
  ThinBorder(card, 0.48, 0.50, 0.56, 0.72)

  -- 左侧紧凑大图标（左键点击查看装备属性）
  local iconBtn = CreateFrame("Button", nil, card)
  iconBtn:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -8)
  iconBtn:SetSize(30, 30)
  local iconTex = iconBtn:CreateTexture(nil, "ARTWORK")
  iconTex:SetAllPoints()
  card.iconTex = iconTex
  iconBtn:SetScript("OnClick", function()
    if card.itemID then OpenItemPopup(card.itemID) end
  end)
  card.iconBtn = iconBtn

  -- 第 1 行：物品名 + 耗时（超精简不重复）
  card.titleLine = AddText(card, "", 44, 6, 198, 17, FS_SMALL)

  -- 右侧迷你按钮：收/展、停/续、重、删、×（关闭仅隐藏不删数据）
  card.btnFold = DWRedBtn(card, "收", 20, 17, function()
    if card.entryID then
      local e = DS.FindDropWatch and DS.FindDropWatch(card.entryID)
      if e then
        e.collapsed = not e.collapsed
        UI.RefreshDropWatchHUD()
      end
    end
  end)
  card.btnFold.bg:SetColorTexture(0.14, 0.19, 0.28, 0.92)
  card.btnFold:SetPoint("TOPRIGHT", card, "TOPRIGHT", -94, -6)

  card.btnPause = DWRedBtn(card, "停", 20, 17, function()
    if card.entryID then
      DS.ToggleDropWatchPause(card.entryID)
      UI.RefreshDropWatchHUD()
      if UI.dropWatchFrame and UI.dropWatchFrame:IsShown() then UI.RefreshDropWatch() end
    end
  end)
  card.btnPause:SetPoint("TOPRIGHT", card, "TOPRIGHT", -72, -6)

  card.btnReset = DWRedBtn(card, "重", 20, 17, function()
    if card.entryID then
      DS.ResetDropWatch(card.entryID)
      UI.RefreshDropWatchHUD()
      if UI.dropWatchFrame and UI.dropWatchFrame:IsShown() then UI.RefreshDropWatch() end
    end
  end)
  card.btnReset:SetPoint("TOPRIGHT", card, "TOPRIGHT", -50, -6)

  card.btnDel = DWRedBtn(card, "删", 20, 17, function()
    if card.entryID then
      DS.RemoveDropWatch(card.entryID)
      UI.RefreshDropWatchHUD()
      if UI.dropWatchFrame and UI.dropWatchFrame:IsShown() then UI.RefreshDropWatch() end
    end
  end)
  card.btnDel:SetPoint("TOPRIGHT", card, "TOPRIGHT", -28, -6)

  card.btnClose = DWRedBtn(card, "×", 18, 17, function()
    if card.entryID then
      local e = DS.FindDropWatch and DS.FindDropWatch(card.entryID)
      if e then
        e.showCard = false
        e.manualStopAt = time()
        DS.Print("已隐藏悬浮卡：" .. (e.name or "?") .. "（下次拾取对应怪将自动显示，也可在「掉落监控」手动恢复）")
        UI.RefreshDropWatchHUD()
        if UI.dropWatchFrame and UI.dropWatchFrame:IsShown() then UI.RefreshDropWatch() end
      end
    end
  end)
  card.btnClose.bg:SetColorTexture(0.18, 0.20, 0.26, 0.92)
  card.btnClose.label:SetTextColor(0.85, 0.88, 0.94, 1)
  card.btnClose:SetPoint("TOPRIGHT", card, "TOPRIGHT", -6, -6)

  -- 第 2 行：紧凑数据条（杀 / 掉 / 掉率 / 效率 / 库存）
  card.statLine = AddText(card, "", 44, 25, DW_CARD_W - 50, 16, FS_SMALL)
  -- 第 3 行（仅当捕获到掉落怪时动态展开显示）：掉自: 怪A×3、怪B×2
  card.mobLine = AddText(card, "", 10, 44, DW_CARD_W - 18, 16, FS_SMALL)
  card.mobLine:Hide()

  -- 悬停查看完整怪物列表与快捷提示
  card:SetScript("OnEnter", function(self)
    if not self.entryID then return end
    local e = DS.FindDropWatch and DS.FindDropWatch(self.entryID)
    if not e then return end
    local kills, drops, elapsed, rate, perHour = DS.DropWatchStats(e)
    local bagCnt, bankCnt, totCnt = DS.DropWatchStock and DS.DropWatchStock(e.itemID) or 0, 0, 0
    local lines = {
      C.gold .. tostring(e.name or "物品") .. "|r" .. (e.paused and (C.grey .. " [已暂停]|r") or (C.green .. " [监控中]|r")),
      string.format("击杀：%d   掉落：%d   掉率：%.1f%%   效率：%.1f/小时", kills, drops, rate, perHour),
      string.format("当前库存：背包 %d  ·  银行 %d（共 %d）", bagCnt, bankCnt, totCnt),
      "耗时：" .. DWFormatClock(elapsed),
    }
    local qInfo = DS.DropWatchQuestInfo and DS.DropWatchQuestInfo(e.name) or nil
    if qInfo then
      local qStatus = qInfo.finished and (C.green .. "已齐，可点击「停」停止监控!|r") or (C.gold .. "进行中|r")
      lines[#lines + 1] = string.format("任务：%s（%d/%d %s）",
        qInfo.questTitle ~= "" and qInfo.questTitle or "当前任务", qInfo.fulfilled, qInfo.required, qStatus)
    end
    local mobFull = DS.FormatDropWatchMobs and DS.FormatDropWatchMobs(e) or ""
    if mobFull ~= "" then
      lines[#lines + 1] = "掉落来源：" .. C.gold .. mobFull .. "|r"
    elseif type(e.mobs) == "table" and #e.mobs > 0 then
      lines[#lines + 1] = "目标怪物：" .. table.concat(e.mobs, "、")
    end
    if e.mobFilter and e.mobFilter ~= "" then
      lines[#lines + 1] = "怪物过滤：" .. C.blue .. e.mobFilter .. "|r"
    end
    lines[#lines + 1] = C.dim .. "拖动卡片移动位置 · 右键打开掉落监控管理 · Shift+右键 +1击杀|r"
    self.tip = lines
    ShowTip(self)
  end)
  card:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  card:SetScript("OnMouseUp", function(_, btn)
    if btn == "RightButton" then
      if IsShiftKeyDown and IsShiftKeyDown() and card.entryID then
        DS.AdjustDropWatch(card.entryID, 1, 0)
        UI.RefreshDropWatchHUD()
        if UI.dropWatchFrame and UI.dropWatchFrame:IsShown() then UI.RefreshDropWatch() end
      else
        UI.ShowDropWatch()
      end
    end
  end)

  dwHudCards[idx] = card
  return card
end

function UI.RefreshDropWatchHUD()
  if not DS.ready or not DS.DropWatchHUDList then return end
  local list = DS.DropWatchHUDList()
  if #list == 0 then
    if dwHudRoot then dwHudRoot:Hide() end
    return
  end
  local root = EnsureDropWatchHUD()
  local curY = 0
  for i, e in ipairs(list) do
    local card = EnsureDWCard(i)
    local kills, drops, elapsed, rate, perHour = DS.DropWatchStats(e)
    local nm = tostring(e.name or "物品")
    if e.itemID and DS.ItemName then
      local realName = DS.GetItemInfo and DS.GetItemInfo(e.itemID)
      if realName and realName.name and realName.name ~= "" then
        nm = realName.name
        e.name = nm
      end
    end
    local stMark = e.paused and (C.grey .. "[停]|r ") or ""
    card.entryID = e.id
    card.itemID = e.itemID
    card.btnPause.label:SetText(e.paused and "续" or "停")
    card.btnFold.label:SetText(e.collapsed and "展" or "收")

    local tex = e.icon
    if not tex and e.itemID then
      if type(C_Item) == "table" and type(C_Item.GetItemIconByID) == "function" then
        local ok, ic = pcall(C_Item.GetItemIconByID, e.itemID)
        if ok and DS.Usable(ic) then tex = ic end
      elseif type(GetItemIcon) == "function" then
        local ok, ic = pcall(GetItemIcon, e.itemID)
        if ok and DS.Usable(ic) then tex = ic end
      end
      if tex then e.icon = tex end
    end
    local iconTex = tex or "Interface\\Icons\\INV_Misc_QuestionMark"
    if card._iconTex ~= iconTex then
      card._iconTex = iconTex
      pcall(card.iconTex.SetTexture, card.iconTex, iconTex)
    end

    local bagCnt, bankCnt = DS.DropWatchStock and DS.DropWatchStock(e.itemID) or 0, 0
    local stockTxt
    local qInfo = DS.DropWatchQuestInfo and DS.DropWatchQuestInfo(e.name) or nil
    if qInfo and qInfo.finished then
      stockTxt = "|cff34d399已齐!|r"
    elseif qInfo then
      stockTxt = string.format("|cfffde68a任%d/%d|r", qInfo.fulfilled, qInfo.required)
    elseif bankCnt > 0 then
      stockTxt = string.format("|cff6ee7b7包%d/银%d|r", bagCnt, bankCnt)
    elseif bagCnt > 0 then
      stockTxt = string.format("|cff6ee7b7包%d|r", bagCnt)
    else
      stockTxt = C.dim .. "包0|r"
    end

    local mobSummary = (not e.collapsed and DS.FormatDropWatchMobs) and DS.FormatDropWatchMobs(e, 3) or ""
    local hasMob = (mobSummary ~= "")
    local cardH = e.collapsed and 28 or (hasMob and (DW_CARD_H + 17) or DW_CARD_H)
    local layoutSig = (e.collapsed and "1" or "0") .. "|" .. (hasMob and "1" or "0") .. "|" .. tostring(curY)
    if card._layoutSig ~= layoutSig then
      card._layoutSig = layoutSig
      if e.collapsed then
        card.iconBtn:SetSize(18, 18)
        card.iconBtn:ClearAllPoints()
        card.iconBtn:SetPoint("TOPLEFT", card, "TOPLEFT", 7, -5)
        card.titleLine:ClearAllPoints()
        card.titleLine:SetPoint("TOPLEFT", card, "TOPLEFT", 30, -5)
        card.titleLine:SetSize(256, 17)
        card.statLine:Hide()
        card.mobLine:Hide()
        card.btnPause:Hide()
        card.btnReset:Hide()
        card.btnDel:Hide()
        card.btnFold:ClearAllPoints()
        card.btnFold:SetPoint("TOPRIGHT", card, "TOPRIGHT", -28, -5)
        card.btnClose:ClearAllPoints()
        card.btnClose:SetPoint("TOPRIGHT", card, "TOPRIGHT", -6, -5)
      else
        card.iconBtn:SetSize(30, 30)
        card.iconBtn:ClearAllPoints()
        card.iconBtn:SetPoint("TOPLEFT", card, "TOPLEFT", 8, -8)
        card.titleLine:ClearAllPoints()
        card.titleLine:SetPoint("TOPLEFT", card, "TOPLEFT", 44, -6)
        card.titleLine:SetSize(198, 17)
        card.btnPause:Show()
        card.btnReset:Show()
        card.btnDel:Show()
        card.btnFold:ClearAllPoints()
        card.btnFold:SetPoint("TOPRIGHT", card, "TOPRIGHT", -94, -6)
        card.btnClose:ClearAllPoints()
        card.btnClose:SetPoint("TOPRIGHT", card, "TOPRIGHT", -6, -6)
        card.statLine:Show()
        if hasMob then card.mobLine:Show() else card.mobLine:Hide() end
      end
      card:SetHeight(cardH)
      card:ClearAllPoints()
      card:SetPoint("TOPLEFT", root, "TOPLEFT", 0, -curY)
    end

    if e.collapsed then
      local tTxt = string.format("%s%s%s|r  掉%d  %s", stMark, C.gold, nm, drops, stockTxt)
      if card.titleLine._lastTxt ~= tTxt then
        card.titleLine._lastTxt = tTxt
        card.titleLine:SetText(tTxt)
      end
    else
      local tTxt = string.format("%s%s%s|r  %s%s|r", stMark, C.gold, nm, C.dim, DWFormatClock(elapsed))
      if card.titleLine._lastTxt ~= tTxt then
        card.titleLine._lastTxt = tTxt
        card.titleLine:SetText(tTxt)
      end
      local sTxt = string.format("杀%d 掉%d %s%.1f%%|r |cff60c5ff%.1f/时|r %s", kills, drops, C.gold, rate, perHour, stockTxt)
      if card.statLine._lastTxt ~= sTxt then
        card.statLine._lastTxt = sTxt
        card.statLine:SetText(sTxt)
      end
      if hasMob then
        local mTxt = C.dim .. "掉自: |r" .. C.white .. mobSummary .. "|r"
        if card.mobLine._lastTxt ~= mTxt then
          card.mobLine._lastTxt = mTxt
          card.mobLine:SetText(mTxt)
        end
      end
    end
    curY = curY + cardH + DW_CARD_GAP
    card:Show()
  end
  local rootH = math.max(DW_CARD_H, curY - DW_CARD_GAP)
  if root._lastH ~= rootH then
    root._lastH = rootH
    root:SetSize(DW_CARD_W, rootH)
  end
  for i = #list + 1, #dwHudCards do
    dwHudCards[i]:Hide()
  end
  root:Show()
end

-- 统一处理光标抓着的物品拖放添加（支持背包/银行/拍卖行/装备栏）
local function AcceptCursorDropItem()
  if type(GetCursorInfo) ~= "function" then return false end
  local kind, itemID, itemLink = GetCursorInfo()
  if kind ~= "item" then return false end
  local input = (type(itemLink) == "string" and itemLink ~= "") and itemLink or itemID
  if type(ClearCursor) == "function" then ClearCursor() end
  if not input then return false end
  local mf = UI.dropWatchFrame and UI.dropWatchFrame.mobBox and DS.Trim(UI.dropWatchFrame.mobBox:GetText() or "") or ""
  local e, err = DS.AddDropWatch(input, mf)
  if e then
    DS.Print("|cff34d399已加入掉落监控：|r" .. (e.name or tostring(e.itemID or "?")) .. "（悬浮卡已开启）")
    if UI.dropWatchFrame and UI.dropWatchFrame.mobBox then UI.dropWatchFrame.mobBox:SetText("") end
    UI.RefreshDropWatchHUD()
    UI.RefreshDropWatch()
    return true
  else
    DS.Print(err or "无法识别该物品")
    return false
  end
end

-- 快速从当前背包挑选任意物品加入监控（支持翻页查看全部背包物品，不再限 10 个）
local function RefreshBagPickerPage(mf)
  local items = mf.allItems or {}
  local perPage = 16
  local pages = math.max(1, math.ceil(#items / perPage))
  if (mf.page or 1) > pages then mf.page = pages end
  if (mf.page or 1) < 1 then mf.page = 1 end
  local start = (mf.page - 1) * perPage
  for i = 1, perPage do
    local b = mf.btns[i]
    local it = items[start + i]
    if it then
      b.itemLink = it.link
      b:SetText(DS.ItemIconTag(it.id, 13) .. it.name)
      b:Show()
    else
      b.itemLink = nil
      b:Hide()
    end
  end
  mf.pageTxt:SetText(string.format("%d/%d (%d件)", mf.page, pages, #items))
  if mf.prevBtn.SetEnabled then mf.prevBtn:SetEnabled(mf.page > 1) end
  if mf.nextBtn.SetEnabled then mf.nextBtn:SetEnabled(mf.page < pages) end
end

local function OpenBagPicker(anchor)
  if not dwBagMenuFrame then
    local mf = CreateFrame("Frame", "CHGoldStatsDWBagPicker", UIParent, "BackdropTemplate")
    mf:SetSize(268, 466)
    mf:SetFrameStrata("DIALOG")
    mf:EnableMouse(true)
    mf:SetClampedToScreen(true)
    ShadeInset(mf, 0, 0.06, 0.07, 0.10, 0.97)
    ThinBorder(mf, 0.78, 0.62, 0.28, 0.90)
    AddText(mf, C.gold .. "点击任意背包物品直接监控|r", 12, 8, 220, 18, FS_SMALL)
    local cls = Button(mf, "×", 20, 18, function() mf:Hide() end)
    cls:SetPoint("TOPRIGHT", mf, "TOPRIGHT", -6, -6)
    mf.btns = {}
    for i = 1, 16 do
      local b = Button(mf, "", 244, 22, function(self)
        if self.itemLink then
          local e = DS.AddDropWatch(self.itemLink)
          if e then
            DS.Print("|cff34d399已加入掉落监控：|r" .. (e.name or "?"))
            UI.RefreshDropWatchHUD()
            UI.RefreshDropWatch()
          end
        end
      end)
      b:SetPoint("TOPLEFT", mf, "TOPLEFT", 12, -32 - (i - 1) * 24)
      mf.btns[#mf.btns + 1] = b
    end
    mf.prevBtn = Button(mf, "上一页", 60, 22, function() mf.page = (mf.page or 1) - 1; RefreshBagPickerPage(mf) end)
    mf.prevBtn:SetPoint("BOTTOMLEFT", mf, "BOTTOMLEFT", 12, 10)
    mf.pageTxt = AddText(mf, "1/1", 76, 436, 116, 18, FS_SMALL, "CENTER")
    mf.nextBtn = Button(mf, "下一页", 60, 22, function() mf.page = (mf.page or 1) + 1; RefreshBagPickerPage(mf) end)
    mf.nextBtn:SetPoint("BOTTOMRIGHT", mf, "BOTTOMRIGHT", -12, 10)
    dwBagMenuFrame = mf
  end
  if dwBagMenuFrame:IsShown() then
    dwBagMenuFrame:Hide()
    return
  end
  local seen, items = {}, {}
  local getNumSlots = (type(C_Container) == "table" and C_Container.GetContainerNumSlots) or _G.GetContainerNumSlots
  local getLink = (type(C_Container) == "table" and C_Container.GetContainerItemLink) or _G.GetContainerItemLink
  if type(getNumSlots) == "function" and type(getLink) == "function" then
    for bag = 0, 4 do
      local okS, n = pcall(getNumSlots, bag)
      if okS and tonumber(n) then
        for slot = 1, n do
          local okL, link = pcall(getLink, bag, slot)
          if okL and type(link) == "string" then
            local id = tonumber(link:match("|Hitem:(%-?%d+)"))
            if id and not seen[id] then
              seen[id] = true
              items[#items + 1] = { id = id, link = link, name = link:match("|h%[(.-)%]|h") or ("#" .. id) }
            end
          end
        end
      end
    end
  end
  dwBagMenuFrame.allItems = items
  dwBagMenuFrame.page = 1
  RefreshBagPickerPage(dwBagMenuFrame)
  dwBagMenuFrame:ClearAllPoints()
  dwBagMenuFrame:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -4)
  dwBagMenuFrame:Show()
end

function UI.RefreshDropWatch()
  local f = UI.dropWatchFrame
  if not f then return end
  local rawList = DS.DropWatchList and DS.DropWatchList() or {}
  local list = {}
  for _, e in ipairs(rawList) do
    if e and (allChars or not e.char or e.char == "" or not DS.key or e.char == DS.key) then
      list[#list + 1] = e
    end
  end
  local showAll = not (DS.db and DS.db.settings and DS.db.settings.dropWatchShow == false)
  if f.btnHudToggle then
    f.btnHudToggle:SetText(showAll and ("悬浮卡：" .. C.green .. "开|r") or ("悬浮卡：" .. C.grey .. "关|r"))
  end
  f.summary:SetText(string.format("正在监控 %s%d|r 个物品  ·  %s拖入物品到金色框，或 Shift+左键点任意物品即可秒加|r",
    C.gold, #list, C.dim))

  local pages = math.max(1, math.ceil(#list / DW_ROWS))
  if dwState.page > pages then dwState.page = pages end
  if dwState.page < 1 then dwState.page = 1 end
  local startIdx = (dwState.page - 1) * DW_ROWS

  for i = 1, DW_ROWS do
    local row = f.rows[i]
    local e = list[startIdx + i]
    if e then
      local kills, drops, elapsed, rate, perHour = DS.DropWatchStats(e)
      local bagCnt, bankCnt, totCnt = DS.DropWatchStock and DS.DropWatchStock(e.itemID) or 0, 0, 0
      row.entryID = e.id
      row.itemID = e.itemID
      local iconTag = e.itemID and DS.ItemIconTag(e.itemID, 15) or ""
      local stTag = e.paused and (C.grey .. "[暂停]|r ") or (C.green .. "[运行]|r ")
      row.name:SetText(stTag .. iconTag .. C.gold .. tostring(e.name or "物品") .. "|r" .. string.format(" %s(包%d/银%d)|r", C.dim, bagCnt, bankCnt))
      row.kills:SetText(string.format("%d", kills))
      row.drops:SetText(string.format("%d", drops))
      row.rate:SetText(string.format("%s%.1f%%|r", C.gold, rate))
      row.eff:SetText(string.format("|cff60c5ff%.1f/时|r", perHour))
      row.time:SetText(C.dim .. DWFormatClock(elapsed) .. "|r")
      row.btnCard:SetText((e.showCard == false) and "显示" or (C.green .. "卡开|r"))
      row.btnPause:SetText(e.paused and "继续" or "暂停")
      row.tip = {
        C.gold .. tostring(e.name or "物品") .. "|r",
        string.format("击杀 %d  ·  掉落 %d  ·  掉率 %.1f%%  ·  效率 %.1f/小时", kills, drops, rate, perHour),
        string.format("当前库存：背包 %d  ·  银行 %d（共 %d）", bagCnt, bankCnt, totCnt),
        "耗时：" .. DWFormatClock(elapsed),
        (type(e.mobs) == "table" and #e.mobs > 0) and ("目标怪物：" .. table.concat(e.mobs, "、")) or "目标怪物：自动记录中",
        (e.mobFilter and e.mobFilter ~= "") and ("怪物过滤：" .. e.mobFilter) or "怪物过滤：不限（统计全部击杀与掉落）",
      }
      row:Show()
    else
      row.entryID, row.itemID, row.tip = nil, nil, nil
      row:Hide()
    end
  end
  f.empty:SetShown(#list == 0)
  if f.prevBtn.SetEnabled then f.prevBtn:SetEnabled(dwState.page > 1) end
  if f.nextBtn.SetEnabled then f.nextBtn:SetEnabled(dwState.page < pages) end
  f.pageTxt:SetText(string.format("%d/%d", dwState.page, pages))
end

function UI.ShowDropWatch()
  if not DS.db then return nil end
  if not UI.dropWatchFrame then
    local f = ModalPanel("CHGoldStatsDropWatchFrame", 780, 466, C.gold .. "掉落监控|r", "dropWatchWinPos")
    AttachModalNav(f, "dropwatch")
    f.summary = AddText(f, "", 20, 44, 740, 18, FS_SMALL)

    -- 整窗也接收物品拖放
    f:SetScript("OnReceiveDrag", function() AcceptCursorDropItem() end)
    f:SetScript("OnMouseUp", function(_, btn) if btn == "LeftButton" then AcceptCursorDropItem() end end)

    -- 醒目金色拖放槽（最直观：拖进来或抓着物品点一下就添加！）
    local dropSlot = CreateFrame("Button", "CHGoldStatsDWDropSlot", f)
    dropSlot:SetSize(134, 28)
    dropSlot:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -68)
    ShadeInset(dropSlot, 1, 0.14, 0.11, 0.04, 0.92)
    ThinBorder(dropSlot, 0.96, 0.77, 0.26, 0.95)
    local dsTxt = dropSlot:CreateFontString(nil, "OVERLAY")
    dsTxt:SetAllPoints()
    dsTxt:SetFont(STANDARD_TEXT_FONT or "Fonts\\ARKai_T.ttf", FS_SMALL, "OUTLINE")
    dsTxt:SetJustifyH("CENTER")
    dsTxt:SetJustifyV("MIDDLE")
    dsTxt:SetText(C.gold .. "拖入物品到此处|r")
    dropSlot:SetScript("OnReceiveDrag", function() AcceptCursorDropItem() end)
    dropSlot:SetScript("OnClick", function()
      if not AcceptCursorDropItem() then
        DS.Print("把背包/银行里的任意物品直接拖进金色框即可加入监控！")
      end
    end)
    AttachTip(dropSlot, {
      C.gold .. "拖拽添加监控|r",
      "1. 从背包/银行拖动任意物品到此处松手",
      "2. 或抓着物品左键点一下此框/弹窗空白处",
      "3. 物品不会被消耗或移动，自动安全放回原位",
    })

    -- 手动输入添加条（名称 / ID / 链接）
    local itemBox = CreateFrame("EditBox", "CHGoldStatsDWItemInput", f)
    itemBox:SetSize(166, 26)
    itemBox:SetPoint("TOPLEFT", f, "TOPLEFT", 162, -69)
    ShadeInset(itemBox, 1, 0.04, 0.05, 0.08, 0.96)
    ThinBorder(itemBox, C.border[1], C.border[2], C.border[3], 0.65)
    if itemBox.SetAutoFocus then itemBox:SetAutoFocus(false) end
    if itemBox.SetMaxLetters then itemBox:SetMaxLetters(120) end
    if itemBox.SetTextInsets then itemBox:SetTextInsets(8, 8, 0, 0) end
    if itemBox.SetFont then pcall(itemBox.SetFont, itemBox, STANDARD_TEXT_FONT or "Fonts\\ARKai_T.ttf", FS_SMALL, "") end
    if itemBox.SetTextColor then pcall(itemBox.SetTextColor, itemBox, 1, 1, 1, 1) end
    itemBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    itemBox:SetScript("OnReceiveDrag", function() AcceptCursorDropItem() end)
    f.itemBox = itemBox
    local iph = AddText(itemBox, C.dim .. "输入物品名/ID|r", 8, 5, 150, 16, FS_SMALL)
    itemBox:SetScript("OnTextChanged", function(self) iph:SetShown((self:GetText() or "") == "") end)

    AddText(f, C.dim .. "过滤怪:|r", 336, 74, 46, 18, FS_SMALL)
    local mobBox = CreateFrame("EditBox", nil, f)
    mobBox:SetSize(128, 26)
    mobBox:SetPoint("TOPLEFT", f, "TOPLEFT", 384, -69)
    ShadeInset(mobBox, 1, 0.04, 0.05, 0.08, 0.96)
    ThinBorder(mobBox, C.border[1], C.border[2], C.border[3], 0.65)
    if mobBox.SetAutoFocus then mobBox:SetAutoFocus(false) end
    if mobBox.SetMaxLetters then mobBox:SetMaxLetters(120) end
    if mobBox.SetTextInsets then mobBox:SetTextInsets(8, 8, 0, 0) end
    if mobBox.SetFont then pcall(mobBox.SetFont, mobBox, STANDARD_TEXT_FONT or "Fonts\\ARKai_T.ttf", FS_SMALL, "") end
    if mobBox.SetTextColor then pcall(mobBox.SetTextColor, mobBox, 1, 1, 1, 1) end
    mobBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    f.mobBox = mobBox
    local mph = AddText(mobBox, C.dim .. "留空=自动记录|r", 8, 5, 112, 16, FS_SMALL)
    mobBox:SetScript("OnTextChanged", function(self) mph:SetShown((self:GetText() or "") == "") end)

    local function doAdd()
      local raw = DS.Trim(itemBox:GetText() or "")
      local mf = DS.Trim(mobBox:GetText() or "")
      local entry, err = DS.AddDropWatch(raw, mf)
      if entry then
        itemBox:SetText("")
        mobBox:SetText("")
        if itemBox.ClearFocus then itemBox:ClearFocus() end
        if mobBox.ClearFocus then mobBox:ClearFocus() end
        DS.Print("|cff34d399已加入掉落监控：|r" .. (entry.name or "?"))
        UI.RefreshDropWatchHUD()
        UI.RefreshDropWatch()
      else
        DS.Print(err or "请拖入物品、输入物品名/ID 或 Shift+左键点任意物品")
      end
    end
    itemBox:SetScript("OnEnterPressed", doAdd)
    mobBox:SetScript("OnEnterPressed", doAdd)

    local btnAdd = Button(f, C.gold .. "+ 添加监控|r", 92, 26, doAdd)
    btnAdd:SetPoint("TOPLEFT", f, "TOPLEFT", 522, -69)

    local btnBag = Button(f, "从背包选", 86, 26, function(self) OpenBagPicker(self) end)
    btnBag:SetPoint("TOPLEFT", f, "TOPLEFT", 622, -69)

    -- 快捷控制行
    f.btnHudToggle = Button(f, "悬浮卡：开", 94, 22, function()
      if DS.db and DS.db.settings then
        DS.db.settings.dropWatchShow = not (DS.db.settings.dropWatchShow ~= false)
        UI.RefreshDropWatchHUD()
        UI.RefreshDropWatch()
      end
    end)
    f.btnHudToggle:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -102)

    local btnPauseAll = Button(f, "全部暂停", 74, 22, function()
      local now = time()
      for _, e in ipairs(DS.DropWatchList()) do e.paused = true; e.manualStopAt = now end
      UI.RefreshDropWatchHUD()
      UI.RefreshDropWatch()
    end)
    btnPauseAll:SetPoint("TOPLEFT", f, "TOPLEFT", 122, -102)

    local btnResumeAll = Button(f, "全部继续", 74, 22, function()
      local now = time()
      for _, e in ipairs(DS.DropWatchList()) do e.paused = false; e.lastActiveAt = now; e.manualStopAt = nil end
      UI.RefreshDropWatchHUD()
      UI.RefreshDropWatch()
    end)
    btnResumeAll:SetPoint("TOPLEFT", f, "TOPLEFT", 202, -102)

    local dwHint = (DS.IsForeverClient and DS.IsForeverClient())
      and "提示：无限服无战斗日志，击杀按目标死亡+拾取尸体+组队击杀自动去重统计，可用右侧「+1」微调"
      or "提示：击杀按目标死亡+拾取尸体+组队击杀自动去重统计，可用右侧「+1」微调"
    AddText(f, C.dim .. dwHint .. "|r", 286, 105, 474, 18, FS_SMALL)

    -- 表头
    AddText(f, C.dim .. "状态 / 物品|r", 20, 134, 220, 18, FS_SMALL)
    AddText(f, C.dim .. "击杀|r", 252, 134, 48, 18, FS_SMALL, "RIGHT")
    AddText(f, C.dim .. "掉落|r", 306, 134, 48, 18, FS_SMALL, "RIGHT")
    AddText(f, C.dim .. "掉率|r", 360, 134, 60, 18, FS_SMALL, "RIGHT")
    AddText(f, C.dim .. "效率|r", 426, 134, 72, 18, FS_SMALL, "RIGHT")
    AddText(f, C.dim .. "耗时|r", 502, 134, 62, 18, FS_SMALL, "RIGHT")
    AddText(f, C.dim .. "操作|r", 574, 134, 186, 18, FS_SMALL, "CENTER")
    Rule(f, 20, 154, 740, C.border[1], C.border[2], C.border[3], 0.35)

    f.rows = {}
    for i = 1, DW_ROWS do
      local y = 162 + (i - 1) * 32
      local row = CreateFrame("Frame", nil, f)
      row:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -y)
      row:SetSize(740, 26)
      row:EnableMouse(true)
      row:SetScript("OnEnter", function(self) if self.tip then ShowTip(self) end end)
      row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
      row:SetScript("OnMouseUp", function(_, btn)
        if btn == "LeftButton" and row.itemID then OpenItemPopup(row.itemID) end
      end)
      row.name = AddText(row, "", 0, 4, 232, 18, FS_CELL)
      row.kills = AddText(row, "", 232, 4, 48, 18, FS_CELL, "RIGHT")
      row.drops = AddText(row, "", 286, 4, 48, 18, FS_CELL, "RIGHT")
      row.rate = AddText(row, "", 340, 4, 60, 18, FS_CELL, "RIGHT")
      row.eff = AddText(row, "", 406, 4, 72, 18, FS_CELL, "RIGHT")
      row.time = AddText(row, "", 482, 4, 62, 18, FS_CELL, "RIGHT")

      row.btnCard = Button(row, "卡开", 40, 21, function()
        if row.entryID then DS.ToggleDropWatchCard(row.entryID); UI.RefreshDropWatchHUD(); UI.RefreshDropWatch() end
      end)
      row.btnCard:SetPoint("LEFT", row, "LEFT", 554, 0)

      row.btnPause = Button(row, "暂停", 40, 21, function()
        if row.entryID then DS.ToggleDropWatchPause(row.entryID); UI.RefreshDropWatchHUD(); UI.RefreshDropWatch() end
      end)
      row.btnPause:SetPoint("LEFT", row, "LEFT", 597, 0)

      row.btnPlus = Button(row, "+1", 28, 21, function()
        if row.entryID then DS.AdjustDropWatch(row.entryID, 1, 0); UI.RefreshDropWatchHUD(); UI.RefreshDropWatch() end
      end)
      row.btnPlus:SetPoint("LEFT", row, "LEFT", 640, 0)
      AttachTip(row.btnPlus, { C.gold .. "手动 +1 击杀|r", "若漏计了某次击杀可点此补记" })

      row.btnReset = Button(row, "重置", 36, 21, function()
        if row.entryID then DS.ResetDropWatch(row.entryID); UI.RefreshDropWatchHUD(); UI.RefreshDropWatch() end
      end)
      row.btnReset:SetPoint("LEFT", row, "LEFT", 671, 0)

      row.btnDel = Button(row, C.red .. "删|r", 28, 21, function()
        if row.entryID then DS.RemoveDropWatch(row.entryID); UI.RefreshDropWatchHUD(); UI.RefreshDropWatch() end
      end)
      row.btnDel:SetPoint("LEFT", row, "LEFT", 710, 0)

      f.rows[i] = row
    end

    -- 空列表时的显眼大字拖放引导热区（本身也可直接拖入物品！）
    local emptyBox = CreateFrame("Button", nil, f)
    emptyBox:SetPoint("TOPLEFT", f, "TOPLEFT", 60, -210)
    emptyBox:SetSize(660, 148)
    ShadeInset(emptyBox, 1, 0.10, 0.08, 0.03, 0.86)
    ThinBorder(emptyBox, 0.96, 0.77, 0.26, 0.75)
    local ebTitle = emptyBox:CreateFontString(nil, "OVERLAY")
    ebTitle:SetPoint("TOP", emptyBox, "TOP", 0, -34)
    ebTitle:SetFont(STANDARD_TEXT_FONT or "Fonts\\ARKai_T.ttf", 22, "OUTLINE")
    ebTitle:SetTextColor(1, 0.84, 0.24, 1)
    ebTitle:SetText("把背包里的物品直接拖到这里")
    local ebSub = emptyBox:CreateFontString(nil, "OVERLAY")
    ebSub:SetPoint("TOP", emptyBox, "TOP", 0, -76)
    ebSub:SetFont(STANDARD_TEXT_FONT or "Fonts\\ARKai_T.ttf", 14, "")
    ebSub:SetTextColor(0.92, 0.94, 0.98, 1)
    ebSub:SetText("松手即自动开启掉落率监控  ·  物品不会被消耗或移动")
    local ebTip = emptyBox:CreateFontString(nil, "OVERLAY")
    ebTip:SetPoint("TOP", emptyBox, "TOP", 0, -106)
    ebTip:SetFont(STANDARD_TEXT_FONT or "Fonts\\ARKai_T.ttf", 12, "")
    ebTip:SetTextColor(0.62, 0.68, 0.78, 1)
    ebTip:SetText("也可以：Shift + 左键点击任意物品  /  点击上方「从背包选」  /  输入物品名或 ID")
    emptyBox:SetScript("OnReceiveDrag", function() AcceptCursorDropItem() end)
    emptyBox:SetScript("OnClick", function()
      if not AcceptCursorDropItem() then
        DS.Print("直接把背包/银行里的任意物品拖到中间金色大框里松手即可！")
      end
    end)
    f.empty = emptyBox

    f.prevBtn = Button(f, "上一页", 70, 24, function() dwState.page = dwState.page - 1; UI.RefreshDropWatch() end)
    f.prevBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 20, 14)
    f.pageTxt = AddText(f, "1/1", 96, 434, 52, 20, FS_SMALL, "CENTER")
    f.nextBtn = Button(f, "下一页", 70, 24, function() dwState.page = dwState.page + 1; UI.RefreshDropWatch() end)
    f.nextBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 154, 14)

    -- 双保险拦截 Shift+左键点击物品链接（无需先点输入框，直接秒加！）
    local function handleShiftLink(link)
      if type(link) == "string" and UI.dropWatchFrame and UI.dropWatchFrame:IsShown() then
        if link:find("|Hitem:", 1, true) then
          local e = DS.AddDropWatch(link)
          if e then
            DS.Print("|cff34d399已加入掉落监控：|r" .. (e.name or "?"))
            UI.RefreshDropWatchHUD()
            UI.RefreshDropWatch()
          end
        end
      end
    end
    if type(hooksecurefunc) == "function" then
      if type(ChatEdit_InsertLink) == "function" then
        pcall(hooksecurefunc, "ChatEdit_InsertLink", handleShiftLink)
      end
      if type(HandleModifiedItemClick) == "function" then
        pcall(hooksecurefunc, "HandleModifiedItemClick", function(link)
          if IsShiftKeyDown and IsShiftKeyDown() then handleShiftLink(link) end
        end)
      end
    end

    UI.dropWatchFrame = f
  end
  CloseOtherSubModals("dropwatch")
  UI.dropWatchFrame:Show()
  UI.RefreshDropWatch()
  UI.RefreshDropWatchHUD()
  return UI.dropWatchFrame
end

function UI.ToggleDropWatch()
  if UI.dropWatchFrame and UI.dropWatchFrame:IsShown() then
    UI.dropWatchFrame:Hide()
  else
    UI.ShowDropWatch()
  end
end
end)() -- end Drop Watch closure

-- ---------------------------------------------------------------------------
-- 挑战目标超紧凑悬浮进度条（暗夜鎏金，可拖动、可收起、达成变翡翠绿）
-- ---------------------------------------------------------------------------
;(function()
local GH_W, GH_H, GH_H_MINI, GH_GAP = 180, 42, 22, 3
local ghRoot
local ghCards = {}

local function MiniBtn(parent, txt, w, h, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h)
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.14, 0.16, 0.22, 0.9)
  local hi = b:CreateTexture(nil, "HIGHLIGHT")
  hi:SetAllPoints()
  hi:SetColorTexture(0.96, 0.77, 0.26, 0.28)
  ThinBorder(b, 0.65, 0.56, 0.30, 0.75)
  local fs = b:CreateFontString(nil, "OVERLAY")
  fs:SetAllPoints()
  fs:SetFont(STANDARD_TEXT_FONT or "Fonts\\ARKai_T.ttf", FS_SMALL - 2, "OUTLINE")
  fs:SetJustifyH("CENTER")
  fs:SetJustifyV("MIDDLE")
  fs:SetTextColor(1, 0.9, 0.62, 1)
  fs:SetText(txt)
  b.label = fs
  b:SetScript("OnClick", function() if onClick then onClick() end end)
  return b
end

local function EnsureGoalHUD()
  if ghRoot then return ghRoot end
  local f = CreateFrame("Frame", "CHGoldStatsGoalHUD", UIParent)
  f:SetSize(GH_W, GH_H)
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) self:StartMoving() end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint(1)
    if DS.db and DS.db.settings then
      DS.db.settings.goalHudPos = { point = point or "TOP", relPoint = relPoint or "TOP", x = x or 0, y = y or -82 }
    end
  end)
  local pos = DS.db and DS.db.settings and DS.db.settings.goalHudPos
  if type(pos) == "table" and pos.point then
    f:SetPoint(pos.point, UIParent, pos.relPoint or pos.point, pos.x or 0, pos.y or -82)
  else
    f:SetPoint("TOP", UIParent, "TOP", 0, -82)
  end
  ghRoot = f
  return f
end

local function EnsureGoalCard(idx)
  if ghCards[idx] then return ghCards[idx] end
  local root = EnsureGoalHUD()
  local c = CreateFrame("Frame", nil, root)
  c:SetSize(GH_W, GH_H)
  c:EnableMouse(true)
  c:RegisterForDrag("LeftButton")
  c:SetScript("OnDragStart", function() root:StartMoving() end)
  c:SetScript("OnDragStop", function()
    root:StopMovingOrSizing()
    local point, _, relPoint, x, y = root:GetPoint(1)
    if DS.db and DS.db.settings then
      DS.db.settings.goalHudPos = { point = point or "TOP", relPoint = relPoint or "TOP", x = x or 0, y = y or -82 }
    end
  end)
  ShadeInset(c, 0, 0.055, 0.070, 0.110, 0.92)
  ThinBorder(c, 0.95, 0.77, 0.26, 0.65)

  local title = c:CreateFontString(nil, "OVERLAY")
  title:SetFont(STANDARD_TEXT_FONT or "Fonts\\ARKai_T.ttf", FS_SMALL - 1, "OUTLINE")
  title:SetPoint("TOPLEFT", c, "TOPLEFT", 6, -5)
  title:SetSize(GH_W - 84, 15)
  title:SetJustifyH("LEFT")
  pcall(title.SetWordWrap, title, false)
  title:SetTextColor(1, 0.92, 0.62, 1)
  c.title = title

  local pct = c:CreateFontString(nil, "OVERLAY")
  pct:SetFont(STANDARD_TEXT_FONT or "Fonts\\ARKai_T.ttf", FS_SMALL - 2, "OUTLINE")
  pct:SetPoint("TOPRIGHT", c, "TOPRIGHT", -41, -5)
  pct:SetSize(36, 15)
  pct:SetJustifyH("RIGHT")
  c.pct = pct

  c.btnFold = MiniBtn(c, "收", 16, 14, function()
    if c.goalID and DS.ToggleGoalCollapse then DS.ToggleGoalCollapse(c.goalID) end
  end)
  c.btnFold:SetPoint("TOPRIGHT", c, "TOPRIGHT", -22, -5)

  c.btnHide = MiniBtn(c, "×", 16, 14, function()
    if c.goalID and DS.HideGoal then DS.HideGoal(c.goalID) end
  end)
  c.btnHide:SetPoint("TOPRIGHT", c, "TOPRIGHT", -4, -5)

  c:SetScript("OnMouseUp", function(self, btn)
    if btn == "RightButton" and UI.OpenGoalsTab then
      UI.OpenGoalsTab()
    end
  end)
  c:SetScript("OnEnter", function(self)
    if GameTooltip then
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine("CH 账本 · 挑战进度监控", 1, 0.85, 0.32)
      if self.fullTitle and self.fullTitle ~= "" then
        GameTooltip:AddLine(self.fullTitle, 1, 1, 1, true)
      end
      if self.fullProg and self.fullProg ~= "" then
        GameTooltip:AddLine("当前进度：" .. self.fullProg, 0.45, 0.92, 0.68)
      end
      GameTooltip:AddLine("左键拖动调整位置", 0.85, 0.88, 0.92)
      GameTooltip:AddLine("右键打开主窗口「挑战」管理中心", 0.52, 0.82, 1)
      GameTooltip:Show()
    end
  end)
  c:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

  local barBg = CreateFrame("Frame", nil, c)
  barBg:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 6, 5)
  barBg:SetSize(GH_W - 12, 13)
  local bgTex = barBg:CreateTexture(nil, "BACKGROUND")
  bgTex:SetAllPoints()
  bgTex:SetColorTexture(0.14, 0.16, 0.22, 0.95)
  local fill = barBg:CreateTexture(nil, "ARTWORK")
  fill:SetPoint("TOPLEFT", barBg, "TOPLEFT", 0, 0)
  fill:SetPoint("BOTTOMLEFT", barBg, "BOTTOMLEFT", 0, 0)
  fill:SetWidth(1)
  fill:SetColorTexture(0.96, 0.77, 0.26, 0.92)
  local prog = barBg:CreateFontString(nil, "OVERLAY")
  prog:SetAllPoints()
  prog:SetFont(STANDARD_TEXT_FONT or "Fonts\\ARKai_T.ttf", FS_SMALL - 2, "OUTLINE")
  prog:SetJustifyH("CENTER")
  prog:SetJustifyV("MIDDLE")
  prog:SetTextColor(1, 1, 1, 1)
  c.barBg, c.fill, c.prog = barBg, fill, prog

  ghCards[idx] = c
  return c
end

function UI.OpenGoalsTab()
  if not DS.db then return end
  EnsureMain()
  tab = "goals"
  ApplyTab()
  if not main:IsShown() then
    main:Show()
  end
  UI.RefreshMain()
end

function UI.RefreshGoalHUD()
  if not DS.ready or not DS.GoalList then return end
  if DS.db and DS.db.settings and DS.db.settings.goalHudShow == false then
    if ghRoot then ghRoot:Hide() end
    return
  end
  local list = DS.GoalList("hud")
  if #list == 0 then
    if ghRoot then ghRoot:Hide() end
    return
  end
  local root = EnsureGoalHUD()
  local y = 0
  local shown = math.min(#list, 4)
  for i = 1, shown do
    local g = list[i]
    local c = EnsureGoalCard(i)
    c.goalID = g.id
    local h = g.collapsed and GH_H_MINI or GH_H
    local cur = tonumber(g.current) or 0
    local tgt = math.max(1, tonumber(g.target) or 1)
    local ratio = math.max(0, math.min(1, cur / tgt))
    local pctVal = math.floor(ratio * 100 + 0.5)
    local pText = DS.FormatGoalProgress and DS.FormatGoalProgress(g) or ""
    c.fullTitle = g.title or "目标"
    c.fullProg = pText

    local sig = tostring(g.id or "") .. "|" .. tostring(g.title or "") .. "|" .. tostring(cur) .. "/" .. tostring(tgt)
      .. "|" .. (g.collapsed and "1" or "0") .. "|" .. (g.done and "1" or "0") .. "|" .. (g.todayDone and "1" or "0")
      .. "|" .. tostring(y) .. "|" .. pText
    if c._renderSig ~= sig then
      c._renderSig = sig
      c:ClearAllPoints()
      c:SetPoint("TOPLEFT", root, "TOPLEFT", 0, -y)
      c:SetSize(GH_W, h)

      if g.done then
        c.title:SetTextColor(0.2, 0.85, 0.6, 1)
        c.title:SetText("✓ " .. (g.title or "已达成"))
        c.pct:SetTextColor(0.2, 0.85, 0.6, 1)
        c.pct:SetText("达成")
        c.fill:SetColorTexture(0.12, 0.78, 0.54, 0.92)
      elseif g.todayDone then
        c.title:SetTextColor(0.2, 0.85, 0.6, 1)
        c.title:SetText("✓ " .. (g.title or "目标"))
        c.pct:SetTextColor(0.2, 0.85, 0.6, 1)
        c.pct:SetText("今日✓")
        c.fill:SetColorTexture(0.12, 0.78, 0.54, 0.92)
      else
        c.title:SetTextColor(1, 0.92, 0.62, 1)
        c.title:SetText(g.title or "目标")
        c.pct:SetTextColor(0.95, 0.82, 0.45, 1)
        c.pct:SetText(pctVal .. "%")
        c.fill:SetColorTexture(0.96, 0.77, 0.26, 0.92)
      end

      if g.collapsed then
        c.btnFold.label:SetText("展")
        c.barBg:Hide()
        c.pct:SetText(g.done and "达成" or (g.todayDone and "今日✓" or (pctVal .. "%")))
      else
        c.btnFold.label:SetText("收")
        c.barBg:Show()
        c.fill:SetWidth(math.max(2, (GH_W - 12) * ratio))
        c.prog:SetText((g.done or g.todayDone) and ("✓ " .. pText) or pText)
      end
    end
    y = y + h + GH_GAP
    c:Show()
  end
  for i = shown + 1, #ghCards do
    ghCards[i]:Hide()
  end
  local ghRootH = math.max(GH_H_MINI, y - GH_GAP)
  if root._lastH ~= ghRootH then
    root._lastH = ghRootH
    root:SetSize(GH_W, ghRootH)
  end
  root:Show()
end
end)() -- end Goal HUD closure

-- ---------------------------------------------------------------------------
-- 主窗口专属「挑战任务中心」面板（官方挑战 / 长期打卡 / 我的挑战 / 荣誉成就 四子视图）
-- ---------------------------------------------------------------------------
;(function()
local GP_ROWS, GP_CARD_H, GP_CARD_GAP = 4, 58, 5
local OFF_ROWS, OFF_CARD_H, OFF_CARD_GAP = 4, 74, 8
local END_CARD_H, END_CARD_GAP = 76, 7
local ACH_PER_PAGE = 8
local gpState = { mode = "official", filter = "all", page = 1, offPage = 1, achPage = 1, achFilter = "all", kind = "income" }
local gpFrame, gpCards, offCards, endCards, achCards = nil, {}, {}, {}, {}

local Q_RGB = {
  [3] = { 0.38, 0.65, 0.98 },
  [4] = { 0.75, 0.52, 0.99 },
  [5] = { 0.98, 0.57, 0.24 },
  [6] = { 1.00, 0.88, 0.40 },
}
local Q_HEX = {
  [3] = "|cff60a5fa",
  [4] = "|cffc084fc",
  [5] = "|cfffb923c",
  [6] = "|cffffe066",
}
local Q_NAME = { [3] = "稀有", [4] = "史诗", [5] = "传说", [6] = "神话" }

local KIND_META = {
  income = { label = "今日收入(金)", icon = "Interface\\Icons\\INV_Misc_Coin_02", hint = "输入金币整数，如 100 表示累计进账 100 金", defVal = "100" },
  net    = { label = "今日净赚(金)", icon = "Interface\\Icons\\INV_Misc_Coin_05", hint = "扣除修装/采购后的净盈余目标", defVal = "50" },
  runs   = { label = "今日刷本(次)", icon = "Interface\\Icons\\INV_Misc_Key_14",  hint = "可指定副本名（留空统计全部副本）", defVal = "5" },
  drop   = { label = "物品掉落(件)", icon = "Interface\\Icons\\INV_Misc_Gem_01",  hint = "必填物品名称，自动联动掉落监控统计", defVal = "10" },
}

local function MakeGPBtn(parent, txt, w, h, goldStyle, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h)
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(goldStyle and 0.40 or 0.12, goldStyle and 0.29 or 0.15, goldStyle and 0.06 or 0.22, goldStyle and 0.96 or 0.94)
  b.bg = bg
  local hi = b:CreateTexture(nil, "HIGHLIGHT")
  hi:SetAllPoints()
  hi:SetColorTexture(1, 0.88, 0.42, goldStyle and 0.26 or 0.22)
  b.edges = ThinBorder(b, goldStyle and 1 or 0.42, goldStyle and 0.84 or 0.48, goldStyle and 0.32 or 0.62, goldStyle and 0.95 or 0.82)
  local fs = b:CreateFontString(nil, "OVERLAY")
  fs:SetAllPoints()
  fs:SetFont(STANDARD_TEXT_FONT or "Fonts\\ARKai_T.ttf", goldStyle and FS_SMALL or (FS_SMALL - 1), "")
  fs:SetJustifyH("CENTER")
  fs:SetJustifyV("MIDDLE")
  fs:SetTextColor(goldStyle and 1 or 0.92, goldStyle and 0.96 or 0.94, goldStyle and 0.76 or 0.96, 1)
  fs:SetText(txt)
  b.label = fs
  b:SetScript("OnClick", function() if onClick then onClick() end end)
  return b
end

local function SetGPBtnActive(b, active, greenTone)
  if not b then return end
  if active then
    if greenTone then
      b.bg:SetColorTexture(0.10, 0.38, 0.28, 0.95)
      SetBorderColor(b.edges, 0.22, 0.86, 0.60, 0.95)
      b.label:SetTextColor(0.75, 1, 0.88, 1)
    else
      b.bg:SetColorTexture(0.40, 0.29, 0.06, 0.96)
      SetBorderColor(b.edges, 1, 0.84, 0.32, 0.95)
      b.label:SetTextColor(1, 0.96, 0.76, 1)
    end
  else
    b.bg:SetColorTexture(0.11, 0.13, 0.19, 0.92)
    SetBorderColor(b.edges, 0.36, 0.42, 0.56, 0.65)
    b.label:SetTextColor(0.78, 0.82, 0.88, 1)
  end
end

local function MakeGPInput(parent, w, h, maxChars)
  local box = CreateFrame("Frame", nil, parent)
  box:SetSize(w, h)
  ShadeInset(box, 0, 0.04, 0.05, 0.08, 0.96)
  ThinBorder(box, 0.38, 0.44, 0.58, 0.72)
  local eb = CreateFrame("EditBox", nil, box)
  eb:SetPoint("TOPLEFT", box, "TOPLEFT", 7, -2)
  eb:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -7, 2)
  eb:SetAutoFocus(false)
  eb:SetFont(STANDARD_TEXT_FONT or "Fonts\\ARKai_T.ttf", FS_SMALL, "")
  eb:SetTextColor(0.95, 0.96, 0.98, 1)
  if maxChars then eb:SetMaxLetters(maxChars) end
  eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  box.eb = eb
  return box
end

local function ApplyGPKindUI()
  if not gpFrame then return end
  local meta = KIND_META[gpState.kind] or KIND_META.income
  for k, btn in pairs(gpFrame.kindBtns) do
    SetGPBtnActive(btn, k == gpState.kind)
  end
  gpFrame.kindHint:SetText(C.dim .. meta.hint .. "|r")
  gpFrame.valBox.eb:SetText(meta.defVal)
  local needFlt = (gpState.kind == "runs" or gpState.kind == "drop")
  gpFrame.fltLabel:SetText(needFlt and (gpState.kind == "drop" and "物品:" or "副本:") or "条件:")
  gpFrame.fltBox.eb:Enable()
  if needFlt then
    gpFrame.fltBox.eb:SetText("")
    gpFrame.fltBox:SetAlpha(1)
  else
    gpFrame.fltBox.eb:SetText("")
    gpFrame.fltBox.eb:Disable()
    gpFrame.fltBox:SetAlpha(0.45)
  end
end

function UI.BuildGoalPanel(parent, x, y, w, h)
  if gpFrame then return gpFrame end
  local p = CreateFrame("Frame", nil, parent)
  p:SetSize(w, h)
  p:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)

  -- 1. 顶部三子视图切换与全局控制栏 (y = 0..34)
  local topBar = CreateFrame("Frame", nil, p)
  topBar:SetSize(w, 34)
  topBar:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
  ShadeInset(topBar, 0, 0.075, 0.095, 0.145, 0.96)
  ThinBorder(topBar, 0.95, 0.77, 0.26, 0.42)

  p.modeBtns = {}
  local modes = {
    { "official", "官方挑战", 8,   74 },
    { "endless",  "长期打卡", 86,  74 },
    { "custom",   "我的挑战", 164, 74 },
    { "ach",      "荣誉成就", 242, 74 },
  }
  for _, md in ipairs(modes) do
    local mk, ml, mx, mw = md[1], md[2], md[3], md[4]
    local mb = MakeGPBtn(topBar, ml, mw, 22, false, function()
      gpState.mode = mk
      if mk == "endless" and DS.EvaluateEndlessGoals then pcall(DS.EvaluateEndlessGoals, true) end
      UI.RefreshGoalPanel()
    end)
    mb:SetPoint("TOPLEFT", topBar, "TOPLEFT", mx, -6)
    p.modeBtns[mk] = mb
  end

  p.statsTxt = AddText(topBar, "", 324, 8, 340, 18, FS_SMALL - 1, "LEFT")

  p.hudToggleBtn = MakeGPBtn(topBar, "悬浮条：开", 94, 22, false, function()
    if DS.db and DS.db.settings then
      DS.db.settings.goalHudShow = (DS.db.settings.goalHudShow == false)
    end
    if UI.RefreshGoalHUD then pcall(UI.RefreshGoalHUD) end
    UI.RefreshGoalPanel()
  end)
  p.hudToggleBtn:SetPoint("TOPRIGHT", topBar, "TOPRIGHT", -96, -6)

  p.clearDoneBtn = MakeGPBtn(topBar, "清已达成", 80, 22, false, function()
    if DS.ClearDoneGoals then
      local n = DS.ClearDoneGoals()
      DS.Print(n > 0 and string.format("已清理 %d 条已达成的个人挑战记录。", n) or "当前没有已达成的个人记录可清理。")
    end
  end)
  p.clearDoneBtn:SetPoint("TOPRIGHT", topBar, "TOPRIGHT", -10, -6)

  -- === 子视图 A：官方挑战（3~7 天周期挑战 + 成就称号奖励）===
  local offBox = CreateFrame("Frame", nil, p)
  offBox:SetSize(w, h - 40)
  offBox:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -40)
  p.offBox = offBox

  for i = 1, OFF_ROWS do
    local c = CreateFrame("Frame", nil, offBox)
    c:SetSize(w, OFF_CARD_H)
    c:SetPoint("TOPLEFT", offBox, "TOPLEFT", 0, -((i - 1) * (OFF_CARD_H + OFF_CARD_GAP)))
    c.bg = ShadeInset(c, 0, 0.068, 0.086, 0.135, 0.96)
    c.edges = ThinBorder(c, 0.40, 0.46, 0.62, 0.68)

    local stripe = c:CreateTexture(nil, "OVERLAY")
    stripe:SetPoint("TOPLEFT", c, "TOPLEFT", 1, -1)
    stripe:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 1, 1)
    stripe:SetWidth(4)
    c.stripe = stripe

    local ico = c:CreateTexture(nil, "ARTWORK")
    ico:SetSize(40, 40)
    ico:SetPoint("LEFT", c, "LEFT", 16, 0)
    pcall(ico.SetTexCoord, ico, 0.08, 0.92, 0.08, 0.92)
    c.ico = ico

    c.title = AddText(c, "", 68, 10, 560, 22, FS_BODY, "LEFT")
    c.desc = AddText(c, "", 68, 38, 560, 18, FS_SMALL - 1, "LEFT")

    local barBg = CreateFrame("Frame", nil, c)
    barBg:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 68, 12)
    barBg:SetSize(560, 18)
    Shade(barBg, 0.12, 0.14, 0.21, 0.98)
    local fill = barBg:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", barBg, "TOPLEFT", 0, 0)
    fill:SetPoint("BOTTOMLEFT", barBg, "BOTTOMLEFT", 0, 0)
    fill:SetWidth(2)
    local pTxt = barBg:CreateFontString(nil, "OVERLAY")
    pTxt:SetAllPoints()
    pTxt:SetFont(STANDARD_TEXT_FONT or "Fonts\\ARKai_T.ttf", FS_SMALL - 1, "OUTLINE")
    pTxt:SetJustifyH("CENTER")
    pTxt:SetJustifyV("MIDDLE")
    pTxt:SetTextColor(1, 1, 1, 1)
    c.barBg, c.fill, c.progTxt = barBg, fill, pTxt

    c.rightMeta = AddText(c, "", 642, 42, 214, 18, FS_SMALL - 1, "RIGHT")

    c.btnMain = MakeGPBtn(c, "接受挑战", 104, 26, true, function()
      if not c.defID then return end
      local act = c.btnAction
      if act == "start" and DS.StartOfficialGoal then
        DS.StartOfficialGoal(c.defID)
      elseif act == "equip" and DS.EquipTitle then
        DS.EquipTitle(c.defID)
      elseif act == "unequip" and DS.EquipTitle then
        DS.EquipTitle(nil)
      elseif act == "pin" and DS.ToggleOfficialPin then
        DS.ToggleOfficialPin(c.defID)
      end
    end)
    c.btnMain:SetPoint("TOPRIGHT", c, "TOPRIGHT", -14, -12)

    c.btnSub = MakeGPBtn(c, "放弃", 56, 26, false, function()
      if c.defID and DS.AbandonOfficialGoal then
        DS.AbandonOfficialGoal(c.defID)
      end
    end)
    c.btnSub:SetPoint("TOPRIGHT", c, "TOPRIGHT", -124, -12)
    c.btnSub.label:SetTextColor(1, 0.54, 0.56, 1)

    offCards[i] = c
  end

  -- 官方挑战底部分页
  offBox.prevBtn = MakeGPBtn(offBox, "上一页", 70, 22, false, function()
    gpState.offPage = math.max(1, gpState.offPage - 1)
    UI.RefreshGoalPanel()
  end)
  offBox.prevBtn:SetPoint("BOTTOMLEFT", offBox, "BOTTOMLEFT", 0, 0)
  offBox.pageTxt = AddText(offBox, "1 / 2", 76, 332, 60, 18, FS_SMALL, "CENTER")
  offBox.nextBtn = MakeGPBtn(offBox, "下一页", 70, 22, false, function()
    gpState.offPage = gpState.offPage + 1
    UI.RefreshGoalPanel()
  end)
  offBox.nextBtn:SetPoint("BOTTOMLEFT", offBox, "BOTTOMLEFT", 142, 0)
  AddText(offBox, C.dim .. "全账号所有角色共享接取与进度 · 完成 3~7 天官方挑战永久解锁成就与称号|r", 224, 332, 642, 18, FS_SMALL - 1, "RIGHT")

  -- === 子视图 A2：长期无限累计打卡（30天起步 · 五档阶梯称号）===
  local endBox = CreateFrame("Frame", nil, p)
  endBox:SetSize(w, h - 40)
  endBox:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -40)
  p.endBox = endBox

  for i = 1, 4 do
    local c = CreateFrame("Frame", nil, endBox)
    c:SetSize(w, END_CARD_H)
    c:SetPoint("TOPLEFT", endBox, "TOPLEFT", 0, -((i - 1) * (END_CARD_H + END_CARD_GAP)))
    c.bg = ShadeInset(c, 0, 0.068, 0.086, 0.135, 0.96)
    c.edges = ThinBorder(c, 0.40, 0.46, 0.62, 0.68)

    local stripe = c:CreateTexture(nil, "OVERLAY")
    stripe:SetPoint("TOPLEFT", c, "TOPLEFT", 1, -1)
    stripe:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 1, 1)
    stripe:SetWidth(4)
    c.stripe = stripe

    local ico = c:CreateTexture(nil, "ARTWORK")
    ico:SetSize(40, 40)
    ico:SetPoint("LEFT", c, "LEFT", 14, 0)
    pcall(ico.SetTexCoord, ico, 0.08, 0.92, 0.08, 0.92)
    c.ico = ico

    c.title = AddText(c, "", 64, 7, 560, 20, FS_BODY, "LEFT")

    local barBg = CreateFrame("Frame", nil, c)
    barBg:SetPoint("TOPLEFT", c, "TOPLEFT", 64, -29)
    barBg:SetSize(540, 17)
    Shade(barBg, 0.12, 0.14, 0.21, 0.98)
    local fill = barBg:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", barBg, "TOPLEFT", 0, 0)
    fill:SetPoint("BOTTOMLEFT", barBg, "BOTTOMLEFT", 0, 0)
    fill:SetWidth(2)
    local pTxt = barBg:CreateFontString(nil, "OVERLAY")
    pTxt:SetAllPoints()
    pTxt:SetFont(STANDARD_TEXT_FONT or "Fonts\\ARKai_T.ttf", FS_SMALL - 1, "OUTLINE")
    pTxt:SetJustifyH("CENTER")
    pTxt:SetJustifyV("MIDDLE")
    pTxt:SetTextColor(1, 1, 1, 1)
    c.barBg, c.fill, c.progTxt = barBg, fill, pTxt

    -- 五档里程碑点亮标签（30 / 60 / 100 / 180 / 365）
    c.tierChips = {}
    for ti = 1, 5 do
      local chip = CreateFrame("Frame", nil, c)
      chip:SetSize(103, 18)
      chip:SetPoint("TOPLEFT", c, "TOPLEFT", 64 + (ti - 1) * 109, -51)
      chip.bg = Shade(chip, 0.10, 0.12, 0.18, 0.94)
      chip.edges = ThinBorder(chip, 0.30, 0.35, 0.45, 0.55)
      local fs = chip:CreateFontString(nil, "OVERLAY")
      fs:SetAllPoints()
      fs:SetFont(STANDARD_TEXT_FONT or "Fonts\\ARKai_T.ttf", FS_SMALL - 2, "")
      fs:SetJustifyH("CENTER")
      fs:SetJustifyV("MIDDLE")
      chip.txt = fs
      chip:EnableMouse(true)
      chip:SetScript("OnEnter", function(self)
        if GameTooltip and self.tipTitle then
          GameTooltip:SetOwner(self, "ANCHOR_TOP")
          GameTooltip:SetText(self.tipTitle, 1, 0.9, 0.55)
          if self.tipDesc then GameTooltip:AddLine(self.tipDesc, 0.82, 0.86, 0.92, true) end
          GameTooltip:Show()
        end
      end)
      chip:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
      c.tierChips[ti] = chip
    end

    c.streakTxt = AddText(c, "", 616, 40, 240, 20, FS_SMALL - 1, "RIGHT")

    c.pinBtn = MakeGPBtn(c, "挂悬浮", 72, 24, false, function()
      if c.trackID and DS.ToggleEndlessPin then
        DS.ToggleEndlessPin(c.trackID)
      end
    end)
    c.pinBtn:SetPoint("TOPRIGHT", c, "TOPRIGHT", -12, -10)

    c.eqBtn = MakeGPBtn(c, "佩戴最高", 80, 24, true, function()
      if c.bestAchID and DS.EquipTitle then
        if c.bestEquipped then DS.EquipTitle(nil) else DS.EquipTitle(c.bestAchID) end
      end
    end)
    c.eqBtn:SetPoint("TOPRIGHT", c, "TOPRIGHT", -90, -10)
    c.eqBtn:Hide()

    endCards[i] = c
  end

  AddText(endBox, C.dim .. "全账号所有角色共同累计 · 单日达标永久累加（30天起步，支持至 3650 天并无限延续）|r", 4, 332, w - 8, 18, FS_SMALL - 1, "CENTER")

  -- === 子视图 B：我的挑战（原有自建 + 网页推送）===
  local customBox = CreateFrame("Frame", nil, p)
  customBox:SetSize(w, h - 40)
  customBox:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -40)
  p.customBox = customBox

  local maker = CreateFrame("Frame", nil, customBox)
  maker:SetSize(w, 70)
  maker:SetPoint("TOPLEFT", customBox, "TOPLEFT", 0, 0)
  ShadeInset(maker, 0, 0.08, 0.10, 0.15, 0.96)
  ThinBorder(maker, 0.95, 0.77, 0.26, 0.50)

  AddText(maker, C.gold .. "新建挑战：|r", 12, 9, 76, 20, FS_SMALL, "LEFT")
  p.kindBtns = {}
  local kinds = { { "income", 86 }, { "net", 184 }, { "runs", 282 }, { "drop", 380 } }
  for _, kd in ipairs(kinds) do
    local kk, kx = kd[1], kd[2]
    local kb = MakeGPBtn(maker, KIND_META[kk].label, 94, 22, false, function()
      gpState.kind = kk
      ApplyGPKindUI()
    end)
    kb:SetPoint("TOPLEFT", maker, "TOPLEFT", kx, -8)
    p.kindBtns[kk] = kb
  end
  p.kindHint = AddText(maker, "", 484, 9, 376, 20, FS_SMALL - 1, "RIGHT")

  AddText(maker, "目标:", 12, 41, 42, 20, FS_SMALL, "LEFT")
  p.valBox = MakeGPInput(maker, 82, 24, 9)
  p.valBox:SetPoint("TOPLEFT", maker, "TOPLEFT", 52, -38)

  p.fltLabel = AddText(maker, "条件:", 148, 41, 42, 20, FS_SMALL, "LEFT")
  p.fltBox = MakeGPInput(maker, 186, 24, 28)
  p.fltBox:SetPoint("TOPLEFT", maker, "TOPLEFT", 188, -38)

  AddText(maker, "标题:", 388, 41, 42, 20, FS_SMALL, "LEFT")
  p.titleBox = MakeGPInput(maker, 294, 24, 28)
  p.titleBox:SetPoint("TOPLEFT", maker, "TOPLEFT", 428, -38)

  p.addBtn = MakeGPBtn(maker, "+ 开启挑战", 124, 26, true, function()
    local val = tonumber(DS.Trim(p.valBox.eb:GetText() or "")) or 0
    local flt = DS.Trim(p.fltBox.eb:GetText() or "")
    local ttl = DS.Trim(p.titleBox.eb:GetText() or "")
    if val <= 0 then DS.Print("|cffff5c5c[挑战]|r 请输入大于 0 的目标数值。"); return end
    if gpState.kind == "drop" and flt == "" then DS.Print("|cffff5c5c[挑战]|r 物品掉落挑战必须填写物品名称。"); return end
    local g, err = DS.AddGoal(nil, gpState.kind, val, flt == "" and "-" or flt, ttl)
    if g then
      p.titleBox.eb:SetText("")
      if gpState.kind == "runs" or gpState.kind == "drop" then p.fltBox.eb:SetText("") end
      p.valBox.eb:ClearFocus(); p.fltBox.eb:ClearFocus(); p.titleBox.eb:ClearFocus()
      gpState.page = 1
      UI.RefreshGoalPanel()
    else
      DS.Print("|cffff5c5c[挑战]|r 创建失败：" .. (err or "参数有误"))
    end
  end)
  p.addBtn:SetPoint("TOPRIGHT", maker, "TOPRIGHT", -12, -37)

  for i = 1, GP_ROWS do
    local c = CreateFrame("Frame", nil, customBox)
    c:SetSize(w, GP_CARD_H)
    c:SetPoint("TOPLEFT", customBox, "TOPLEFT", 0, -(76 + (i - 1) * (GP_CARD_H + GP_CARD_GAP)))
    c.bg = ShadeInset(c, 0, 0.068, 0.085, 0.130, 0.94)
    c.edges = ThinBorder(c, 0.35, 0.42, 0.56, 0.60)
    local stripe = c:CreateTexture(nil, "OVERLAY")
    stripe:SetPoint("TOPLEFT", c, "TOPLEFT", 1, -1)
    stripe:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 1, 1)
    stripe:SetWidth(3)
    c.stripe = stripe
    local ico = c:CreateTexture(nil, "ARTWORK")
    ico:SetSize(32, 32)
    ico:SetPoint("LEFT", c, "LEFT", 14, 0)
    pcall(ico.SetTexCoord, ico, 0.08, 0.92, 0.08, 0.92)
    c.ico = ico
    c.title = AddText(c, "", 56, 8, 520, 20, FS_BODY, "LEFT")
    c.pinBtn = MakeGPBtn(c, "悬浮中", 68, 20, false, function()
      if c.goalID and DS.ToggleGoalPin then DS.ToggleGoalPin(c.goalID) end
    end)
    c.pinBtn:SetPoint("TOPRIGHT", c, "TOPRIGHT", -74, -8)
    c.delBtn = MakeGPBtn(c, "删除", 56, 20, false, function()
      if c.goalID and DS.RemoveGoal then DS.RemoveGoal(c.goalID) end
    end)
    c.delBtn:SetPoint("TOPRIGHT", c, "TOPRIGHT", -12, -8)
    c.delBtn.label:SetTextColor(1, 0.48, 0.52, 1)
    local barBg = CreateFrame("Frame", nil, c)
    barBg:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 56, 9)
    barBg:SetSize(560, 17)
    Shade(barBg, 0.12, 0.14, 0.20, 0.98)
    local fill = barBg:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", barBg, "TOPLEFT", 0, 0)
    fill:SetPoint("BOTTOMLEFT", barBg, "BOTTOMLEFT", 0, 0)
    fill:SetWidth(2)
    local pTxt = barBg:CreateFontString(nil, "OVERLAY")
    pTxt:SetAllPoints()
    pTxt:SetFont(STANDARD_TEXT_FONT or "Fonts\\ARKai_T.ttf", FS_SMALL - 1, "OUTLINE")
    pTxt:SetJustifyH("CENTER")
    pTxt:SetJustifyV("MIDDLE")
    pTxt:SetTextColor(1, 1, 1, 1)
    c.barBg, c.fill, c.progTxt = barBg, fill, pTxt
    c.rightInfo = AddText(c, "", 628, 34, 228, 18, FS_SMALL - 1, "RIGHT")
    c:Hide()
    gpCards[i] = c
  end

  customBox.emptyTxt = AddText(customBox, C.dim .. "暂无个人挑战 —— 在上方选一个模板即可开启，或在网页端创建后由小助手自动推送|r", 20, 180, w - 40, 26, FS_BODY, "CENTER")
  customBox.emptyTxt:Hide()

  customBox.prevBtn = MakeGPBtn(customBox, "上一页", 70, 22, false, function()
    gpState.page = math.max(1, gpState.page - 1); UI.RefreshGoalPanel()
  end)
  customBox.prevBtn:SetPoint("BOTTOMLEFT", customBox, "BOTTOMLEFT", 0, 0)
  customBox.pageTxt = AddText(customBox, "1 / 1", 76, 332, 60, 18, FS_SMALL, "CENTER")
  customBox.nextBtn = MakeGPBtn(customBox, "下一页", 70, 22, false, function()
    gpState.page = gpState.page + 1; UI.RefreshGoalPanel()
  end)
  customBox.nextBtn:SetPoint("BOTTOMLEFT", customBox, "BOTTOMLEFT", 142, 0)

  p.filterBtns = {}
  local cFilters = { { "all", "全部", 686 }, { "active", "进行中", 746 }, { "done", "已达成", 810 } }
  for _, fd in ipairs(cFilters) do
    local fk, fl, fx = fd[1], fd[2], fd[3]
    local fb = MakeGPBtn(customBox, fl, 56, 22, false, function()
      gpState.filter = fk; gpState.page = 1; UI.RefreshGoalPanel()
    end)
    fb:SetPoint("BOTTOMLEFT", customBox, "BOTTOMLEFT", fx, 0)
    p.filterBtns[fk] = fb
  end

  -- === 子视图 C：荣誉成就与称号收藏墙 (筛选 + 2列×4行翻页，共 44 枚)===
  local achBox = CreateFrame("Frame", nil, p)
  achBox:SetSize(w, h - 40)
  achBox:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -40)
  p.achBox = achBox

  local curBar = CreateFrame("Frame", nil, achBox)
  curBar:SetSize(w, 38)
  curBar:SetPoint("TOPLEFT", achBox, "TOPLEFT", 0, 0)
  ShadeInset(curBar, 0, 0.08, 0.10, 0.16, 0.96)
  ThinBorder(curBar, 0.95, 0.77, 0.26, 0.55)
  achBox.curTitleTxt = AddText(curBar, "", 14, 9, 470, 20, FS_SMALL, "LEFT")

  achBox.unequipBtn = MakeGPBtn(curBar, "卸下", 56, 22, false, function()
    if DS.EquipTitle then DS.EquipTitle(nil) end
  end)
  achBox.unequipBtn:SetPoint("TOPRIGHT", curBar, "TOPRIGHT", -278, -8)

  achBox.filterBtns = {}
  local aFilters = {
    { "all",     "全部(44)",  -190, 82 },
    { "short",   "3-7天(8)",  -102, 82 },
    { "endless", "打卡(36)",  -10,  86 },
  }
  for _, af in ipairs(aFilters) do
    local fk, fl, fx, fw = af[1], af[2], af[3], af[4]
    local fb = MakeGPBtn(curBar, fl, fw, 22, false, function()
      gpState.achFilter = fk
      gpState.achPage = 1
      UI.RefreshGoalPanel()
    end)
    fb:SetPoint("TOPRIGHT", curBar, "TOPRIGHT", fx, -8)
    achBox.filterBtns[fk] = fb
  end

  local colW, rowH, gapX, gapY = 428, 62, 14, 7
  for i = 1, ACH_PER_PAGE do
    local col = (i - 1) % 2
    local row = math.floor((i - 1) / 2)
    local c = CreateFrame("Frame", nil, achBox)
    c:SetSize(colW, rowH)
    c:SetPoint("TOPLEFT", achBox, "TOPLEFT", col * (colW + gapX), -(45 + row * (rowH + gapY)))
    c.bg = ShadeInset(c, 0, 0.064, 0.080, 0.125, 0.95)
    c.edges = ThinBorder(c, 0.32, 0.38, 0.50, 0.55)
    local stripe = c:CreateTexture(nil, "OVERLAY")
    stripe:SetPoint("TOPLEFT", c, "TOPLEFT", 1, -1)
    stripe:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 1, 1)
    stripe:SetWidth(3)
    c.stripe = stripe
    local ico = c:CreateTexture(nil, "ARTWORK")
    ico:SetSize(36, 36)
    ico:SetPoint("LEFT", c, "LEFT", 12, 0)
    pcall(ico.SetTexCoord, ico, 0.08, 0.92, 0.08, 0.92)
    c.ico = ico
    c.title = AddText(c, "", 56, 10, 272, 20, FS_SMALL, "LEFT")
    c.sub = AddText(c, "", 56, 33, 272, 18, FS_SMALL - 1, "LEFT")
    c.eqBtn = MakeGPBtn(c, "未解锁", 72, 22, false, function()
      if c.defID and c.unlocked and DS.EquipTitle then
        if c.equipped then DS.EquipTitle(nil) else DS.EquipTitle(c.defID) end
      end
    end)
    c.eqBtn:SetPoint("RIGHT", c, "RIGHT", -10, 0)
    achCards[i] = c
  end

  achBox.prevBtn = MakeGPBtn(achBox, "上一页", 70, 22, false, function()
    gpState.achPage = math.max(1, gpState.achPage - 1)
    UI.RefreshGoalPanel()
  end)
  achBox.prevBtn:SetPoint("BOTTOMLEFT", achBox, "BOTTOMLEFT", 0, 0)
  achBox.pageTxt = AddText(achBox, "1 / 6", 76, 332, 60, 18, FS_SMALL, "CENTER")
  achBox.nextBtn = MakeGPBtn(achBox, "下一页", 70, 22, false, function()
    gpState.achPage = gpState.achPage + 1
    UI.RefreshGoalPanel()
  end)
  achBox.nextBtn:SetPoint("BOTTOMLEFT", achBox, "BOTTOMLEFT", 142, 0)
  AddText(achBox, C.dim .. "支持滚轮翻页，点击已解锁成就可一键佩戴至主窗口标题栏与战报海报|r", 224, 332, 642, 18, FS_SMALL - 1, "RIGHT")

  gpFrame = p
  ApplyGPKindUI()
  return p
end

function UI.GoalPanelStepPage(step)
  if gpState.mode == "official" then
    gpState.offPage = math.max(1, gpState.offPage + step)
  elseif gpState.mode == "custom" then
    gpState.page = math.max(1, gpState.page + step)
  elseif gpState.mode == "ach" then
    gpState.achPage = math.max(1, gpState.achPage + step)
  end
  UI.RefreshGoalPanel()
end

function UI.RefreshGoalPanel()
  if not gpFrame or not DS.GoalList then return end
  local gst = DS.GoalStats and DS.GoalStats() or { active = 0, done = 0 }
  local ost = DS.OfficialGoalStats and DS.OfficialGoalStats() or { total = 44, unlocked = 0, shortUnlocked = 0, shortTotal = 8, endlessUnlocked = 0, endlessTotal = 36, active = 0 }
  for mk, mb in pairs(gpFrame.modeBtns) do
    SetGPBtnActive(mb, mk == gpState.mode)
  end
  gpFrame.statsTxt:SetText(string.format("成就 %s%d/%d|r · 进行中 %s%d|r · 个人 %d",
    C.gold, ost.unlocked, ost.total, C.blue, ost.active, gst.active))

  local hudOn = not (DS.db and DS.db.settings and DS.db.settings.goalHudShow == false)
  gpFrame.hudToggleBtn.label:SetText(hudOn and "悬浮条：开" or "悬浮条：关")
  SetGPBtnActive(gpFrame.hudToggleBtn, hudOn)
  gpFrame.clearDoneBtn:SetShown(gpState.mode == "custom")

  gpFrame.offBox:SetShown(gpState.mode == "official")
  gpFrame.endBox:SetShown(gpState.mode == "endless")
  gpFrame.customBox:SetShown(gpState.mode == "custom")
  gpFrame.achBox:SetShown(gpState.mode == "ach")

  if gpState.mode == "official" then
    local defs = DS.OFFICIAL_CHALLENGES or {}
    local og = (DS.db and DS.db.officialGoals) or {}
    local ach = (DS.db and DS.db.achievements) or {}
    local eq = DS.GetEquippedTitle and DS.GetEquippedTitle() or nil
    local pages = math.max(1, math.ceil(#defs / OFF_ROWS))
    gpState.offPage = math.max(1, math.min(gpState.offPage, pages))
    gpFrame.offBox.pageTxt:SetText(string.format("%d / %d", gpState.offPage, pages))
    for i = 1, OFF_ROWS do
      local def = defs[(gpState.offPage - 1) * OFF_ROWS + i]
      local c = offCards[i]
      if def then
        c.defID = def.id
        local st = og[def.id]
        local unlocked = (ach[def.id] ~= nil)
        local rgb = Q_RGB[def.quality] or { 0.95, 0.77, 0.26 }
        local qh = Q_HEX[def.quality] or C.gold
        pcall(c.ico.SetTexture, c.ico, def.icon)
        c.stripe:SetColorTexture(rgb[1], rgb[2], rgb[3], unlocked and 1 or 0.75)
        SetBorderColor(c.edges, rgb[1], rgb[2], rgb[3], unlocked and 0.85 or 0.45)
        local modeTag = (def.mode == "daily") and string.format("连续%d天", def.days) or string.format("%d天累计", def.days)
        c.title:SetText(string.format("%s%s|r  %s[%s]|r  %s奖励称号：【%s】|r",
          qh, def.name, C.dim, modeTag, C.grey, def.title))

        if unlocked then
          c.desc:Hide()
          c.barBg:Show()
          c.fill:SetColorTexture(0.12, 0.78, 0.54, 0.92)
          c.fill:SetWidth(560)
          c.progTxt:SetText("✓ 已达成成就：【" .. def.achName .. "】")
          local ua = ach[def.id].unlockedAt
          c.rightMeta:SetText(C.green .. (ua and ua > 0 and ("达成于 " .. date("%m-%d", ua)) or "已解锁") .. "|r")
          local isEq = (eq and eq.id == def.id)
          c.btnAction = isEq and "unequip" or "equip"
          c.btnMain.label:SetText(isEq and "✓ 佩戴中" or "佩戴称号")
          SetGPBtnActive(c.btnMain, true, isEq)
          c.btnSub:Hide()
        elseif st and st.status == "active" then
          c.desc:Hide()
          c.barBg:Show()
          if def.mode == "daily" then
            local doneDays = tonumber(st.doneDays) or tonumber(st.current) or 0
            local todayVal = tonumber(st.todayVal) or 0
            local dailyTgt = math.max(1, tonumber(def.dailyTarget) or 1)
            local todayDone = (st.todayDone == true)
            local ratio = todayDone and 1 or math.max(0, math.min(1, todayVal / dailyTgt))
            local pct = math.floor(ratio * 100 + 0.5)
            c.fill:SetColorTexture(todayDone and 0.12 or rgb[1], todayDone and 0.78 or rgb[2], todayDone and 0.54 or rgb[3], 0.92)
            c.fill:SetWidth(math.max(3, 560 * ratio))
            local tText = DS.FormatGoalProgress({ kind = def.kind, current = todayVal, target = dailyTgt })
            if todayDone then
              c.progTxt:SetText(string.format("✓ 今日达标 (%d/%d 天)  ·  今日 %s", doneDays, def.days, tText))
            else
              c.progTxt:SetText(string.format("已连续 %d/%d 天  ·  今日 %s (%d%%)", doneDays, def.days, tText, pct))
            end
            local reqTxt = (def.kind == "income" or def.kind == "net")
              and ("每日 ≥ " .. DS.Money(dailyTgt))
              or string.format("每日 ≥ %d 次", dailyTgt)
            c.rightMeta:SetText(C.grey .. reqTxt .. "|r")
          else
            local cur = tonumber(st.current) or 0
            local tgt = math.max(1, tonumber(def.target) or 1)
            local ratio = math.max(0, math.min(1, cur / tgt))
            local pct = math.floor(ratio * 100 + 0.5)
            c.fill:SetColorTexture(rgb[1], rgb[2], rgb[3], 0.92)
            c.fill:SetWidth(math.max(3, 560 * ratio))
            local pText = DS.FormatGoalProgress({ kind = def.kind, current = cur, target = tgt })
            c.progTxt:SetText(string.format("%s  ·  %d%%", pText, pct))
            c.rightMeta:SetText(C.grey .. "截止 " .. (st.endDay and string.sub(st.endDay, 6) or "-") .. "|r")
          end
          c.btnAction = "pin"
          local pinned = (st.pinned ~= false)
          c.btnMain.label:SetText(pinned and "悬浮中" or "已收起")
          SetGPBtnActive(c.btnMain, pinned)
          c.btnSub:Show()
        else
          c.barBg:Hide()
          c.desc:Show()
          local reason = (st and st.failReason and st.failReason ~= "") and st.failReason or "已逾期"
          local extra = (st and st.status == "expired") and (C.red .. "（" .. reason .. "，可重新挑战）|r") or ""
          c.desc:SetText(C.grey .. def.desc .. "  ·  成就：【" .. def.achName .. "】" .. extra .. "|r")
          c.rightMeta:SetText(qh .. (Q_NAME[def.quality] or "稀有") .. "成就|r")
          c.btnAction = "start"
          c.btnMain.label:SetText((st and st.status == "expired") and "重新挑战" or "接受挑战")
          SetGPBtnActive(c.btnMain, true, false)
          c.btnSub:Hide()
        end
        c:Show()
      else
        c:Hide()
      end
    end
  elseif gpState.mode == "endless" then
    local defs = DS.ENDLESS_CHALLENGES or {}
    local eg = (DS.db and DS.db.endlessGoals) or {}
    local ach = (DS.db and DS.db.achievements) or {}
    local eq = DS.GetEquippedTitle and DS.GetEquippedTitle() or nil
    for i = 1, 4 do
      local def = defs[i]
      local c = endCards[i]
      if def and c then
        c.trackID = def.id
        local st = eg[def.id] or {}
        local totalDays = tonumber(st.totalDays) or 0
        local streak = tonumber(st.streak) or 0
        local bestStreak = tonumber(st.bestStreak) or 0
        local todayVal = tonumber(st.todayVal) or 0
        local todayDone = (st.todayDone == true)
        pcall(c.ico.SetTexture, c.ico, def.icon)

        local nextTier, bestTier, nextIdx = nil, nil, nil
        local tiers = def.tiers or {}
        for ti_idx, t in ipairs(tiers) do
          local aid = def.id .. ":" .. tostring(t.days)
          if ach[aid] then
            bestTier = { days = t.days, quality = t.quality, title = t.title, achName = t.achName, id = aid }
          elseif not nextTier then
            nextTier = t
            nextIdx = ti_idx
          end
        end

        if todayDone then
          c.stripe:SetColorTexture(0.16, 0.84, 0.56, 1)
          SetBorderColor(c.edges, 0.16, 0.84, 0.56, 0.78)
        else
          c.stripe:SetColorTexture(0.96, 0.77, 0.26, 0.88)
          SetBorderColor(c.edges, 0.45, 0.50, 0.65, 0.65)
        end

        local todayBadge = todayDone and (C.green .. "[✓ 今日已打卡]|r") or (C.gold .. "[今日待打卡]|r")
        local nextInfo = nextTier
          and string.format("%s下一称号：【%s】(%d天)|r", Q_HEX[nextTier.quality] or C.gold, nextTier.title, nextTier.days)
          or ((Q_HEX[6] or C.gold) .. "★ 已破 3650 天十年巅峰 · 无限累加中|r")
        c.title:SetText(string.format("%s%s|r  %s  %s", C.white, def.name, todayBadge, nextInfo))

        local tgtDays = nextTier and nextTier.days or ((math.floor(totalDays / 365) + 1) * 365)
        local ratio = nextTier and math.max(0, math.min(1, totalDays / math.max(1, tgtDays))) or 1
        local barR = nextTier and (todayDone and 0.12 or 0.96) or 0.12
        local barG = nextTier and (todayDone and 0.78 or 0.77) or 0.84
        local barB = nextTier and (todayDone and 0.54 or 0.26) or 0.56
        c.fill:SetColorTexture(barR, barG, barB, 0.92)
        c.fill:SetWidth(math.max(3, 540 * ratio))
        local todayStr = DS.FormatGoalProgress({ kind = def.kind, current = todayVal, target = def.dailyTarget })
        if nextTier then
          c.progTxt:SetText(string.format("累计 %d / %d 天  ·  今日 %s", totalDays, tgtDays, todayStr))
        else
          c.progTxt:SetText(string.format("累计 %d 天（下一年度纪念 %d 天） · 今日 %s", totalDays, tgtDays, todayStr))
        end

        -- 动态滑动 5 档窗口：覆盖 30 ~ 3650 天全部 9 档
        local anchorIdx = nextIdx or #tiers
        local winStart = math.max(1, math.min(math.max(1, #tiers - 4), anchorIdx - 2))
        for ti = 1, 5 do
          local chip = c.tierChips[ti]
          local t = tiers[winStart + ti - 1]
          if chip and t then
            local aid = def.id .. ":" .. tostring(t.days)
            local unl = (ach[aid] ~= nil)
            local isNext = (nextTier and nextTier.days == t.days)
            local rgb = Q_RGB[t.quality] or { 0.95, 0.77, 0.26 }
            local qh = Q_HEX[t.quality] or C.gold
            chip.tipTitle = string.format("%s%d天 ·【%s】|r", qh, t.days, t.title)
            chip.tipDesc = string.format("成就：%s\n当前累计：%d 天\n状态：%s", t.achName, totalDays, unl and "已解锁（点击右侧按钮佩戴）" or string.format("还差 %d 天达标", math.max(0, t.days - totalDays)))
            if unl then
              chip.bg:SetColorTexture(rgb[1] * 0.24, rgb[2] * 0.24, rgb[3] * 0.24, 0.96)
              SetBorderColor(chip.edges, rgb[1], rgb[2], rgb[3], 0.92)
              chip.txt:SetText(qh .. "✓ " .. t.days .. "天|r")
            elseif isNext then
              chip.bg:SetColorTexture(0.16, 0.19, 0.28, 0.96)
              SetBorderColor(chip.edges, rgb[1], rgb[2], rgb[3], 0.65)
              chip.txt:SetText(C.white .. t.days .. "天·冲击中|r")
            else
              chip.bg:SetColorTexture(0.08, 0.10, 0.14, 0.92)
              SetBorderColor(chip.edges, 0.26, 0.30, 0.40, 0.45)
              chip.txt:SetText(C.dim .. t.days .. "天|r")
            end
            chip:Show()
          elseif chip then
            chip:Hide()
          end
        end

        c.streakTxt:SetText(string.format("连胜 %s%d|r 天  ·  最长 %s%d|r 天", C.gold, streak, C.blue, bestStreak))

        local pinned = (st.pinned == true)
        c.pinBtn.label:SetText(pinned and "悬浮中" or "挂悬浮")
        SetGPBtnActive(c.pinBtn, pinned)

        if bestTier then
          local isEq = (eq and eq.id == bestTier.id)
          c.bestAchID = bestTier.id
          c.bestEquipped = isEq
          c.eqBtn.label:SetText(isEq and "✓ 佩戴中" or "佩戴最高")
          SetGPBtnActive(c.eqBtn, true, isEq)
          c.eqBtn:Show()
        else
          c.bestAchID = nil
          c.eqBtn:Hide()
        end
        c:Show()
      elseif c then
        c:Hide()
      end
    end
  elseif gpState.mode == "custom" then
    for fk, fb in pairs(gpFrame.filterBtns) do SetGPBtnActive(fb, fk == gpState.filter) end
    local list = DS.GoalList(gpState.filter)
    local total = #list
    local pages = math.max(1, math.ceil(total / GP_ROWS))
    gpState.page = math.max(1, math.min(gpState.page, pages))
    gpFrame.customBox.pageTxt:SetText(string.format("%d / %d", gpState.page, pages))
    gpFrame.customBox.emptyTxt:SetShown(total == 0)
    for i = 1, GP_ROWS do
      local g = list[(gpState.page - 1) * GP_ROWS + i]
      local c = gpCards[i]
      if g then
        c.goalID = g.id
        local meta = KIND_META[g.kind] or KIND_META.income
        pcall(c.ico.SetTexture, c.ico, meta.icon)
        local srcTag = g.fromWeb and (C.blue .. "[网页]|r ") or (C.dim .. "[本地]|r ")
        local dayTag = g.day and (C.dim .. "  " .. string.sub(g.day, 6) .. "|r") or ""
        if g.done then
          c.stripe:SetColorTexture(0.16, 0.84, 0.56, 0.95)
          SetBorderColor(c.edges, 0.20, 0.80, 0.56, 0.58)
          c.title:SetText(C.green .. "✓ " .. (g.title or "挑战达成") .. "|r  " .. srcTag .. dayTag)
          c.fill:SetColorTexture(0.12, 0.78, 0.54, 0.92)
          c.rightInfo:SetText(C.green .. "达成于 " .. (g.doneAt and g.doneAt > 0 and date("%H:%M", g.doneAt) or "今日") .. "|r")
        else
          c.stripe:SetColorTexture(0.96, 0.77, 0.26, 0.95)
          SetBorderColor(c.edges, 0.95, 0.77, 0.26, 0.42)
          c.title:SetText(C.gold .. (g.title or "挑战目标") .. "|r  " .. srcTag .. dayTag)
          c.fill:SetColorTexture(0.96, 0.77, 0.26, 0.92)
          local left = math.max(0, (tonumber(g.target) or 0) - (tonumber(g.current) or 0))
          c.rightInfo:SetText(C.grey .. ((g.kind == "income" or g.kind == "net") and ("还差 " .. DS.Money(left)) or string.format("还差 %d %s", left, g.kind == "runs" and "次" or "件")) .. "|r")
        end
        local cur = tonumber(g.current) or 0
        local tgt = math.max(1, tonumber(g.target) or 1)
        local ratio = math.max(0, math.min(1, cur / tgt))
        local pct = math.floor(ratio * 100 + 0.5)
        local pText = DS.FormatGoalProgress and DS.FormatGoalProgress(g) or ""
        c.fill:SetWidth(math.max(2, 560 * ratio))
        c.progTxt:SetText(g.done and ("✓ 已达成 · " .. pText) or string.format("%s  ·  %d%%", pText, pct))
        local pinned = not g.hidden
        c.pinBtn.label:SetText(pinned and "悬浮中" or "已收起")
        SetGPBtnActive(c.pinBtn, pinned)
        c:Show()
      else
        c:Hide()
      end
    end
  else
    local catalog = DS.AllAchievementsCatalog and DS.AllAchievementsCatalog() or {}
    local ach = (DS.db and DS.db.achievements) or {}
    local eq = DS.GetEquippedTitle and DS.GetEquippedTitle() or nil
    if eq then
      local qc = Q_HEX[eq.quality] or C.gold
      gpFrame.achBox.curTitleTxt:SetText(string.format("佩戴中：%s【%s】|r %s（%d/%d）|r", qc, eq.title, C.dim, ost.unlocked, ost.total))
      gpFrame.achBox.unequipBtn:Show()
    else
      gpFrame.achBox.curTitleTxt:SetText(string.format("未佩戴称号 %s（已解锁 %d/%d 项）|r", C.dim, ost.unlocked, ost.total))
      gpFrame.achBox.unequipBtn:Hide()
    end
    for fk, fb in pairs(gpFrame.achBox.filterBtns or {}) do
      SetGPBtnActive(fb, fk == gpState.achFilter)
    end
    local filtered = {}
    for _, item in ipairs(catalog) do
      if gpState.achFilter == "all" or item.group == gpState.achFilter then
        filtered[#filtered + 1] = item
      end
    end
    local pages = math.max(1, math.ceil(#filtered / ACH_PER_PAGE))
    gpState.achPage = math.max(1, math.min(gpState.achPage, pages))
    gpFrame.achBox.pageTxt:SetText(string.format("%d / %d", gpState.achPage, pages))
    for i = 1, ACH_PER_PAGE do
      local def = filtered[(gpState.achPage - 1) * ACH_PER_PAGE + i]
      local c = achCards[i]
      if def and c then
        local a = ach[def.id]
        local unlocked = (a ~= nil)
        local isEq = (eq and eq.id == def.id)
        local rgb = Q_RGB[def.quality] or { 0.95, 0.77, 0.26 }
        local qh = Q_HEX[def.quality] or C.gold
        c.defID, c.unlocked, c.equipped = def.id, unlocked, isEq
        pcall(c.ico.SetTexture, c.ico, def.icon)
        c.ico:SetDesaturated(not unlocked)
        if unlocked then
          c.stripe:SetColorTexture(rgb[1], rgb[2], rgb[3], 1)
          SetBorderColor(c.edges, rgb[1], rgb[2], rgb[3], 0.85)
          c.title:SetText(qh .. "★ " .. def.achName .. "|r " .. C.white .. "【" .. def.title .. "】|r")
          c.sub:SetText(C.green .. "解锁于 " .. (a.unlockedAt and a.unlockedAt > 0 and date("%Y-%m-%d", a.unlockedAt) or "已达成") .. "|r")
          c.eqBtn.label:SetText(isEq and "✓ 佩戴中" or "佩戴")
          SetGPBtnActive(c.eqBtn, true, isEq)
        else
          c.stripe:SetColorTexture(0.28, 0.32, 0.40, 0.55)
          SetBorderColor(c.edges, 0.28, 0.32, 0.40, 0.45)
          c.title:SetText(C.dim .. def.achName .. " · 【" .. def.title .. "】|r")
          c.sub:SetText(C.dim .. def.desc .. "|r")
          c.eqBtn.label:SetText("未解锁")
          SetGPBtnActive(c.eqBtn, false)
        end
        c:Show()
      elseif c then
        c:Hide()
      end
    end
  end
end
end)() -- end Goal Panel closure

UI.Rows = rows
UI.COLS = COLS
UI.TABS = tabButtons
UI.Tab = function()
  return tab
end
UI.ROWS = ROWS
-- 布局核对用的几个数（tools/ds_layout.lua）
UI.SIZE = { MAIN_W = MAIN_W, MAIN_H = MAIN_H, ROW_H = ROW_H, FS_BTN = FS_BTN }
UI.HUD = { ROWS = HUD_ROWS, MAX_LOCK = MAX_LOCK, FS = HUD_FS, PAD = HUD_PAD, EDGE = HUD_EDGE, LINES = HUD_LINES, METRICS = HudMetrics, NAMES = HUD_NAMES }
UI.FONT = { FS_TITLE = FS_TITLE, FS_SECTION = FS_SECTION, FS_BIG = FS_BIG, FS_TIME = FS_TIME, FS_BODY = FS_BODY, FS_CELL = FS_CELL, FS_SMALL = FS_SMALL }
UI.AT = { Y_BOTTOM = Y.BOTTOM, Y_BOTTOM2 = Y.BOTTOM2, H_TAB = Y.H_TAB, LOCK = { Y.LOCK, Y.LOCK_STEP }, Y_BLOCKED = Y.BLOCKED, Y_LOCK_HEAD = Y.LOCK_HEAD,
  Y_LIST_HEAD = Y.LIST_HEAD, Y_LIST = Y.LIST, Y_TAB = Y.TAB, Y_TOP = Y.TOP, H_TOP = Y.H_TOP, Y_LOCK_TITLE = Y.LOCK_TITLE, LOCK_ROWS = LOCK_ROWS }
