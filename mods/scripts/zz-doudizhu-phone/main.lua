-- 扑克 (罪城扑克俱乐部：经典三人斗地主 + 无限注德州扑克 二合一原生手机 App · ViceHook 0.36.0+)
-- 路径: F:\vodka\mods\scripts\zz-doudizhu-phone\main.lua

local APP     = vh.joaat("doudizhu_card_22")
local OLD_APP = vh.joaat("doudizhu_game_app")
local ICON    = 0x7F76BAFA77B67264
local TITLE   = "扑克"

local function load_local_module(mod_name, file_name)
  local ok, mod = pcall(require, mod_name)
  if ok and type(mod) == "table" then return mod end
  local raw = vh.read_file(file_name)
  if raw and #raw > 0 then
    local fn, err = load(raw, file_name)
    if fn then return fn() end
    vh.log("Poker App: " .. file_name .. " 解析失败: " .. tostring(err))
  end
  return nil
end

local E  = load_local_module("ddz_engine",   "ddz_engine.lua")
local TX = load_local_module("texas_engine", "texas_engine.lua")
if not E or not TX then
  vh.log("Poker App: 核心引擎加载失败")
  return
end

-- 精品赌场视觉配色体系
local C_GOLD       = 0xFFE07DFF
local C_GOLD_MID   = 0xF5B634FF
local C_GOLD_DARK  = 0xC97D0EFF
local C_GOLD_SOFT  = 0xFFE07D26

local C_CASH       = 0x6BFFB8FF
local C_CASH_DARK  = 0x169C5BFF
local C_CASH_SOFT  = 0x6BFFB826

local C_BANK       = 0x7CC4FFFF
local C_BANK_DARK  = 0x2472C8FF
local C_BANK_SOFT  = 0x7CC4FF28

local C_GLASS_DARK = 0x071A14CC
local C_GLASS_VIP  = 0x0B1322D4
local C_GLASS_EDGE = 0xFFFFFF24

local C_CARD_TOP   = 0xFFFFFFFF
local C_CARD_BOT   = 0xF5EFE2FF
local C_CARD_SEL_T = 0xFFFBE6FF
local C_CARD_SEL_B = 0xFFE9A8FF
local C_SUIT_RED   = 0xDC2430FF
local C_SUIT_BLK   = 0x1A202CFF
local C_WHITE      = 0xFFFFFFFF
local C_SUB        = 0xC4DCD0FF
local C_SUB_VIP    = 0xC2D2E8FF
local C_MUTED      = 0x82A696FF

local CURRENCY_ORDER = { "BEANS", "WALLET", "BANK" }

-- 斗地主场次配置
local DDZ_BEAN_TIERS = {
  { base = 100,   tag = "新手场", name = "新手场 · 底注 100 豆",   min_req = 300   },
  { base = 500,   tag = "精英场", name = "精英场 · 底注 500 豆",   min_req = 1500  },
  { base = 2000,  tag = "大师场", name = "大师场 · 底注 2,000 豆", min_req = 6000  },
}
local DDZ_CASH_TIERS = {
  { base = 50,    tag = "街头局", name = "街头散局 · 底注 $50",      min_req = 100    },
  { base = 250,   tag = "地下局", name = "地下牌局 · 底注 $250",     min_req = 500    },
  { base = 1000,  tag = "豪赌局", name = "罪城豪赌 · 底注 $1,000",   min_req = 2000   },
  { base = 5000,  tag = "贵宾厅", name = "至尊贵宾 · 底注 $5,000",   min_req = 10000  },
  { base = 25000, tag = "金库局", name = "私密金库 · 底注 $25,000",  min_req = 50000  },
}

-- 德州扑克盲注与买入配置 (标准 50BB~100BB 深筹码买入)
local TX_BEAN_TIERS = {
  { sb = 50,   bb = 100,  buyin = 5000,   tag = "新手桌", name = "盲注 50/100 · 买入 5,000 豆",     min_req = 1000  },
  { sb = 200,  bb = 400,  buyin = 20000,  tag = "精英桌", name = "盲注 200/400 · 买入 20,000 豆",   min_req = 4000  },
  { sb = 1000, bb = 2000, buyin = 100000, tag = "大师桌", name = "盲注 1k/2k · 买入 10万 豆",       min_req = 20000 },
}
local TX_CASH_TIERS = {
  { sb = 10,   bb = 20,   buyin = 1000,   tag = "街头桌", name = "盲注 $10/$20 · 买入 $1,000",      min_req = 200    },
  { sb = 50,   bb = 100,  buyin = 5000,   tag = "地下桌", name = "盲注 $50/$100 · 买入 $5,000",     min_req = 1000   },
  { sb = 250,  bb = 500,  buyin = 25000,  tag = "豪客桌", name = "盲注 $250/$500 · 买入 $25,000",   min_req = 5000   },
  { sb = 1000, bb = 2000, buyin = 100000, tag = "贵宾桌", name = "盲注 $1k/$2k · 买入 $100,000",    min_req = 20000  },
  { sb = 5000, bb = 10000,buyin = 500000, tag = "金库桌", name = "盲注 $5k/$10k · 买入 $500,000",   min_req = 100000 },
}

local stats = {
  beans     = 10000,
  wins      = 0,
  losses    = 0,
  bean_tier = 1,
  cash_tier = 1,
  currency  = "WALLET", -- "BEANS" | "WALLET" | "BANK"
  cash_net  = 0,
  bank_tab  = 0,
  game_mode = "DDZ",    -- "DDZ" (斗地主) | "TEXAS" (德州扑克)
  tx_wins   = 0,
  tx_hands  = 0,
}

local bridge = {
  ready     = false,
  v2        = false,
  wallet    = 0,
  stash     = 0,
  checking  = -1,
  savings   = -1,
  ack_seq   = 0,
  seq_seed  = (vh.ticks() % 100000) * 100,
  last_poll = 0,
}

local function load_stats()
  local raw = vh.read_file("ddz_save.txt")
  if not raw or #raw == 0 then return end
  local p = {}
  for part in (raw .. "|"):gmatch("([^|]*)|") do p[#p + 1] = part end
  if #p >= 4 then
    stats.beans     = tonumber(p[1]) or 10000
    stats.wins      = tonumber(p[2]) or 0
    stats.losses    = tonumber(p[3]) or 0
    local b4        = tonumber(p[4]) or 1
    stats.bean_tier = math.max(1, math.min(3, (b4 > 10 and 1 or b4)))
    local cur       = p[5] or "BEANS"
    if cur == "CASH" then cur = "WALLET" end
    if cur ~= "BEANS" and cur ~= "WALLET" and cur ~= "BANK" then cur = "BEANS" end
    stats.currency  = cur
    stats.cash_tier = math.max(1, math.min(5, tonumber(p[6]) or 1))
    stats.cash_net  = tonumber(p[7]) or 0
    stats.bank_tab  = math.max(0, tonumber(p[8]) or 0)
    if p[9] == "TEXAS" or p[9] == "DDZ" then stats.game_mode = p[9] end
    stats.tx_wins   = tonumber(p[10]) or 0
    stats.tx_hands  = tonumber(p[11]) or 0
  end
  if stats.beans < 500 then stats.beans = 8000 end
end

local function save_stats()
  local line = table.concat({
    stats.beans,
    stats.wins,
    stats.losses,
    stats.bean_tier,
    stats.currency,
    stats.cash_tier,
    stats.cash_net,
    stats.bank_tab,
    stats.game_mode,
    stats.tx_wins,
    stats.tx_hands,
  }, "|")
  pcall(vh.write_file, "ddz_save.txt", line)
end
load_stats()

local function poll_money_bridge()
  local raw2 = vh.read_file("cash_state2.txt")
  if raw2 and #raw2 > 0 then
    local p = {}
    for part in (raw2 .. "|"):gmatch("([^|]*)|") do p[#p + 1] = part end
    if #p >= 5 then
      local w  = tonumber(p[1]) or 0
      local st = tonumber(p[2]) or 0
      local ck = tonumber(p[3]) or -1
      local sv = tonumber(p[4]) or -1
      local sq = tonumber(p[5]) or 0
      local changed = (not bridge.ready) or (not bridge.v2)
        or (w ~= bridge.wallet) or (ck ~= bridge.checking) or (sv ~= bridge.savings) or (st ~= bridge.stash)
      bridge.ready    = true
      bridge.v2       = true
      bridge.wallet   = math.max(0, w)
      bridge.stash    = math.max(0, st)
      bridge.checking = ck
      bridge.savings  = sv
      bridge.ack_seq  = sq
      return changed
    end
  end
  local raw1 = vh.read_file("cash_state.txt")
  if raw1 and #raw1 > 0 then
    local w_str, s_str = raw1:match("^%s*(-?%d+)%s*|%s*(-?%d+)")
    if w_str then
      local w = math.max(0, tonumber(w_str) or 0)
      local changed = (not bridge.ready) or (w ~= bridge.wallet)
      bridge.ready   = true
      bridge.wallet  = w
      bridge.ack_seq = tonumber(s_str) or 0
      return changed
    end
  end
  return false
end

local function send_bridge_tx(kind, delta)
  delta = math.floor(tonumber(delta) or 0)
  if delta == 0 then return end
  bridge.seq_seed = bridge.seq_seed + 1
  local seq = vh.ticks() * 100 + (bridge.seq_seed % 100)
  if bridge.v2 then
    pcall(vh.write_file, "cash_cmd2.txt", tostring(seq) .. "|" .. tostring(kind) .. "|" .. tostring(delta))
  elseif kind == 0 then
    pcall(vh.write_file, "cash_cmd.txt", tostring(seq) .. "|" .. tostring(delta))
  end
end
poll_money_bridge()

local function get_raw_bank_total()
  local total = 0
  if bridge.checking and bridge.checking > 0 then total = total + bridge.checking end
  if bridge.savings  and bridge.savings  > 0 then total = total + bridge.savings  end
  if bridge.stash    and bridge.stash    > 0 then total = total + bridge.stash    end
  return total
end

local function get_available_funds()
  if stats.currency == "BEANS" then
    return stats.beans
  elseif stats.currency == "WALLET" then
    return bridge.wallet
  else
    local bank_avail = math.max(0, get_raw_bank_total() - stats.bank_tab)
    return bank_avail + bridge.wallet
  end
end

local function fmt_commas(n)
  local sign = (n < 0) and "-" or ""
  local s = tostring(math.floor(math.abs(n)))
  while true do
    local k
    s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
    if k == 0 then break end
  end
  return sign .. s
end

local function fmt_short_money(n, is_beans)
  n = math.floor(tonumber(n) or 0)
  if is_beans then
    if math.abs(n) >= 100000 then return string.format("%.1f万豆", n / 10000) end
    return fmt_commas(n) .. " 豆"
  else
    if n < 0 then return "-$" .. fmt_commas(-n) end
    return "$" .. fmt_commas(n)
  end
end

-- 统一的账户增减结算器（供斗地主与德州扑克共用，返回实际入账/扣款额与账单备注）
local function apply_account_settlement(net_delta, game_tag)
  net_delta = math.floor(tonumber(net_delta) or 0)
  if net_delta == 0 then
    return 0, "平局保本 · 筹码无变动"
  end

  if stats.currency == "BEANS" then
    if net_delta > 0 then
      stats.beans = stats.beans + net_delta
      save_stats()
      return net_delta, "欢乐豆已存入俱乐部账户"
    else
      local loss = math.min(-net_delta, stats.beans)
      stats.beans = math.max(0, stats.beans - loss)
      save_stats()
      return -loss, "欢乐豆已结算扣除"
    end

  elseif stats.currency == "WALLET" then
    poll_money_bridge()
    if net_delta > 0 then
      send_bridge_tx(0, net_delta)
      bridge.wallet  = bridge.wallet + net_delta
      stats.cash_net = stats.cash_net + net_delta
      save_stats()
      vh.notify(game_tag .. "：赢取 +$" .. fmt_commas(net_delta) .. " 已存入随身钱包")
      return net_delta, "奖金已实时存入角色随身钱包"
    else
      local deduct   = math.min(-net_delta, bridge.wallet)
      if deduct > 0 then
        send_bridge_tx(0, -deduct)
        bridge.wallet = math.max(0, bridge.wallet - deduct)
      end
      stats.cash_net = stats.cash_net - deduct
      save_stats()
      vh.notify(game_tag .. "：亏损 -$" .. fmt_commas(deduct) .. " 已从钱包扣除")
      return -deduct, "赌资已从随身钱包扣除"
    end

  else
    poll_money_bridge()
    local has_checking = (bridge.checking and bridge.checking >= 0)
    if net_delta > 0 then
      stats.cash_net = stats.cash_net + net_delta
      local pay_tab  = math.min(stats.bank_tab, net_delta)
      stats.bank_tab = stats.bank_tab - pay_tab
      local to_dep   = net_delta - pay_tab
      local note
      if to_dep > 0 then
        if has_checking then
          send_bridge_tx(2, to_dep)
          bridge.checking = bridge.checking + to_dep
          note = (pay_tab > 0)
            and ("已核销授信 $" .. fmt_commas(pay_tab) .. "，余款 +$" .. fmt_commas(to_dep) .. " 汇入银行")
            or  ("奖金 +$" .. fmt_commas(to_dep) .. " 已电汇存入 BuckMe 银行支票户")
        else
          send_bridge_tx(0, to_dep)
          bridge.wallet = bridge.wallet + to_dep
          note = "当前存档未开支票户，奖金已存入随身钱包"
        end
      else
        note = "奖金已用于核销银行牌桌授信账单"
      end
      save_stats()
      vh.notify(game_tag .. "：净赢 +$" .. fmt_commas(net_delta) .. " (银行电汇结算)")
      return net_delta, note
    else
      local avail       = get_available_funds()
      local loss        = math.min(-net_delta, avail)
      stats.cash_net    = stats.cash_net - loss
      local from_wallet = math.min(loss, bridge.wallet)
      local from_bank   = loss - from_wallet
      if from_wallet > 0 then
        send_bridge_tx(0, -from_wallet)
        bridge.wallet = math.max(0, bridge.wallet - from_wallet)
      end
      if from_bank > 0 then
        stats.bank_tab = stats.bank_tab + from_bank
      end
      save_stats()
      local note = (from_bank > 0 and from_wallet > 0)
        and ("钱包扣 $" .. fmt_commas(from_wallet) .. "，银行额度扣 $" .. fmt_commas(from_bank))
        or  ((from_bank > 0) and ("已从银行账户授信额度划扣 $" .. fmt_commas(from_bank)) or ("已从随身现金划扣 $" .. fmt_commas(from_wallet)))
      vh.notify(game_tag .. "：净亏 -$" .. fmt_commas(loss))
      return -loss, note
    end
  end
end

local function current_ddz_tier()
  if stats.currency == "BEANS" then
    return DDZ_BEAN_TIERS[stats.bean_tier] or DDZ_BEAN_TIERS[1]
  else
    return DDZ_CASH_TIERS[stats.cash_tier] or DDZ_CASH_TIERS[1]
  end
end

local function current_tx_tier()
  if stats.currency == "BEANS" then
    return TX_BEAN_TIERS[stats.bean_tier] or TX_BEAN_TIERS[1]
  else
    return TX_CASH_TIERS[stats.cash_tier] or TX_CASH_TIERS[1]
  end
end

local function get_theme()
  if stats.currency == "BANK" then
    return { acc = C_BANK, dark = C_BANK_DARK, soft = C_BANK_SOFT, sub = C_SUB_VIP, glass = C_GLASS_VIP, vip = true }
  elseif stats.currency == "WALLET" then
    return { acc = C_CASH, dark = C_CASH_DARK, soft = C_CASH_SOFT, sub = C_SUB,     glass = C_GLASS_DARK, vip = false }
  else
    return { acc = C_GOLD, dark = C_GOLD_DARK, soft = C_GOLD_SOFT, sub = C_SUB,     glass = C_GLASS_DARK, vip = false }
  end
end

local SEAT_NAME = { [1] = "露西娅", [2] = "杰森", [3] = "卡尔", [4] = "劳尔" }

-- 全局视图路由： "HUB" (扑克俱乐部总大厅) | "DDZ_BID" | "DDZ_PLAY" | "DDZ_RESULT" | "TX_PLAY" | "TX_SHOWDOWN"
local app_view     = "HUB"
local hub_sel      = 1 -- 1=玩法选择(左右切斗地主/德州，按A直接开局!), 2=开始牌局, 3=结算账户, 4=场次盲注, 5=资产服务/退出
local banner_msg   = ""
local banner_until = 0

local function show_toast(msg, dur_ms)
  banner_msg   = msg
  banner_until = vh.ticks() + (dur_ms or 1800)
end

local function check_funds_before_play(min_req)
  poll_money_bridge()
  if stats.currency == "WALLET" then
    if not bridge.ready then
      show_toast("请按一次键盘 Insert 键连接游戏金钱插件！", 2400)
      return false
    end
    if bridge.wallet < min_req then
      show_toast("随身钱包不足 $" .. fmt_commas(min_req) .. "！可切【银行账户】或调低场次", 2400)
      return false
    end
  elseif stats.currency == "BANK" then
    if not bridge.v2 then
      show_toast("请按一次键盘 Insert 键激活银行账户连接！", 2400)
      return false
    end
    if get_available_funds() < min_req then
      show_toast("银行+钱包可用资金不足 $" .. fmt_commas(min_req) .. "！请调低场次", 2400)
      return false
    end
  else
    if stats.beans < min_req then
      if stats.beans < 1000 then
        stats.beans = 10000
        save_stats()
        show_toast("已自动发放 10,000 破产救济欢乐豆！", 2000)
      else
        show_toast("欢乐豆不足 " .. fmt_commas(min_req) .. "，请调低场次或领救济豆", 2000)
        return false
      end
    end
  end
  return true
end

-- =========================================================================
-- 模块一：三人斗地主状态机与逻辑
-- =========================================================================
local g = {
  hands        = { {}, {}, {} },
  kitty        = {},
  kitty_shown  = false,
  selected     = {},
  hand_cursor  = 1,
  focus_zone   = "HAND",
  act_cursor   = 1,
  bid_cursor   = 4,
  turn         = 1,
  bids_done    = 0,
  high_bid     = 0,
  high_bidder  = 0,
  landlord     = 0,
  mult         = 1,
  bombs_used   = 0,
  play_counts  = { 0, 0, 0 },
  last_play    = nil,
  last_seat    = 0,
  desk_show    = { [1] = nil, [2] = nil, [3] = nil },
  hint_list    = {},
  hint_idx     = 0,
  ai_due_at    = 0,
  player_won   = false,
  delta_amount = 0,
  settle_note  = "",
  is_spring    = false,
  res_cursor   = 1,
}

local function ddz_next_seat(s) return (s % 3) + 1 end
local function ddz_reset_hints() g.hint_list = {}; g.hint_idx = 0 end

local function start_ddz_round()
  local tier = current_ddz_tier()
  if not check_funds_before_play(tier.min_req) then return false end

  local seed = (vh.ticks() % 1000000) + stats.wins * 131 + stats.losses * 97 + math.random(1, 9999)
  local deck = E.new_shuffled_deck(seed)
  g.hands = { {}, {}, {} }
  for i = 1, 51 do
    local s = ((i - 1) % 3) + 1
    g.hands[s][#g.hands[s] + 1] = deck[i]
  end
  g.kitty = { deck[52], deck[53], deck[54] }
  for s = 1, 3 do E.sort_hand(g.hands[s]) end

  g.kitty_shown = false
  g.selected    = {}
  g.hand_cursor = math.max(1, math.floor(#g.hands[1] / 2))
  app_view      = "DDZ_BID"
  g.turn        = math.random(1, 3)
  g.bids_done   = 0
  g.high_bid    = 0
  g.high_bidder = 0
  g.landlord    = 0
  g.mult        = 1
  g.bombs_used  = 0
  g.play_counts = { 0, 0, 0 }
  g.last_play   = nil
  g.last_seat   = 0
  g.desk_show   = { [1] = nil, [2] = nil, [3] = nil }
  g.focus_zone  = "ACTION"
  g.bid_cursor  = 4
  ddz_reset_hints()
  g.ai_due_at   = (g.turn ~= 1) and (vh.ticks() + 650) or 0
  return true
end

local function ddz_crown_landlord(seat, bid_score)
  g.landlord    = seat
  g.mult        = math.max(1, bid_score)
  g.kitty_shown = true
  for _, c in ipairs(g.kitty) do g.hands[seat][#g.hands[seat] + 1] = c end
  E.sort_hand(g.hands[seat])

  app_view      = "DDZ_PLAY"
  g.turn        = seat
  g.last_play   = nil
  g.last_seat   = 0
  g.desk_show   = { [1] = nil, [2] = nil, [3] = nil }
  g.selected    = {}
  g.hand_cursor = math.min(#g.hands[1], math.max(1, g.hand_cursor))
  g.focus_zone  = "HAND"
  g.act_cursor  = 3
  ddz_reset_hints()

  show_toast(SEAT_NAME[seat] .. " 抢得地主！初始倍数 ×" .. g.mult, 1700)
  g.ai_due_at = (seat ~= 1) and (vh.ticks() + 850) or 0
end

local function ddz_apply_bid(seat, score)
  if score > g.high_bid then
    g.high_bid    = score
    g.high_bidder = seat
    g.desk_show[seat] = { kind = "TEXT", text = score .. " 分" }
  else
    score = 0
    g.desk_show[seat] = { kind = "TEXT", text = "不叫" }
  end
  g.bids_done = g.bids_done + 1

  if score == 3 then ddz_crown_landlord(seat, 3); return end
  if g.bids_done >= 3 then
    if g.high_bidder > 0 then
      ddz_crown_landlord(g.high_bidder, g.high_bid)
    else
      start_ddz_round()
      show_toast("无人叫分，重新洗牌发牌", 1500)
    end
    return
  end
  g.turn = ddz_next_seat(seat)
  if g.turn == 1 then g.bid_cursor = 4; g.ai_due_at = 0 else g.ai_due_at = vh.ticks() + 620 end
end

local function ddz_finish_round(winner_seat)
  app_view = "DDZ_RESULT"
  local landlord_won = (winner_seat == g.landlord)
  local spring = false
  if landlord_won then
    local fp = 0
    for s = 1, 3 do if s ~= g.landlord then fp = fp + g.play_counts[s] end end
    if fp == 0 then spring = true end
  else
    if g.play_counts[g.landlord] <= 1 then spring = true end
  end
  g.is_spring = spring
  if spring then g.mult = g.mult * 2 end

  local player_is_ll = (g.landlord == 1)
  g.player_won = (player_is_ll and landlord_won) or ((not player_is_ll) and (not landlord_won))

  local tier  = current_ddz_tier()
  local stake = tier.base * g.mult * (player_is_ll and 2 or 1)
  if g.player_won then stats.wins = stats.wins + 1 else stats.losses = stats.losses + 1 end
  local raw_dt = g.player_won and stake or (-stake)
  g.delta_amount, g.settle_note = apply_account_settlement(raw_dt, "罪城斗地主")
  g.res_cursor = 1
  g.ai_due_at  = 0
end

local function ddz_execute_move(seat, mv)
  if not mv then
    g.desk_show[seat] = { kind = "PASS", text = "不出" }
    g.turn = ddz_next_seat(seat)
    if g.turn == g.last_seat then
      g.last_play = nil; g.last_seat = 0
      g.desk_show = { [1] = nil, [2] = nil, [3] = nil }
    else
      g.desk_show[g.turn] = nil
    end
  else
    local rm = {}
    for _, c in ipairs(mv.cards) do rm[c.id] = true end
    local nh = {}
    for _, c in ipairs(g.hands[seat]) do if not rm[c.id] then nh[#nh + 1] = c end end
    g.hands[seat] = nh
    g.play_counts[seat] = g.play_counts[seat] + 1

    if mv.info.is_bomb then
      g.bombs_used = g.bombs_used + 1
      g.mult = g.mult * 2
      show_toast((mv.info.type == "rocket" and "王炸！！" or "炸弹！") .. " 赌注翻倍 ×" .. g.mult, 1800)
    end

    local sorted_show = E.sort_played_cards(mv.cards, mv.info)
    g.last_play = { cards = sorted_show, info = mv.info }
    g.last_seat = seat
    g.desk_show[seat] = { kind = "CARDS", cards = sorted_show, info = mv.info }

    if seat == 1 then
      g.selected = {}
      if g.hand_cursor > #g.hands[1] then g.hand_cursor = math.max(1, #g.hands[1]) end
    end
    if #g.hands[seat] == 0 then ddz_finish_round(seat); return end
    g.turn = ddz_next_seat(seat)
    g.desk_show[g.turn] = nil
  end

  ddz_reset_hints()
  if g.turn == 1 then
    g.focus_zone = "HAND"; g.act_cursor = 3; g.ai_due_at = 0
    if g.last_play and g.last_seat ~= 1 then
      local cands = E.find_beating_moves(g.hands[1], g.last_play.info)
      if #cands == 0 then
        show_toast("要不起 · 已自动定位【不出】", 1400)
        g.focus_zone = "ACTION"; g.act_cursor = 1
      end
    end
  else
    g.ai_due_at = vh.ticks() + 720
  end
end

local function ddz_trigger_hint()
  local target = (g.last_play and g.last_seat ~= 1) and g.last_play.info or nil
  if #g.hint_list == 0 then g.hint_list = E.find_beating_moves(g.hands[1], target); g.hint_idx = 0 end
  if #g.hint_list == 0 then
    show_toast("没有能管上的牌", 1300)
    g.selected = {}; g.focus_zone = "ACTION"; g.act_cursor = 1
    return
  end
  g.hint_idx = (g.hint_idx % #g.hint_list) + 1
  local pick = g.hint_list[g.hint_idx]
  g.selected = {}
  for _, c in ipairs(pick.cards) do g.selected[c.id] = true end
  show_toast("推荐: " .. (E.TYPE_NAME[pick.info.type] or "可出") .. " · 再按 A 打出", 1300)
  g.focus_zone = "ACTION"; g.act_cursor = 3
end

local function ddz_trigger_play()
  local cs = {}
  for _, c in ipairs(g.hands[1]) do if g.selected[c.id] then cs[#cs + 1] = c end end
  if #cs == 0 then show_toast("请先点选扑克牌，或点【提示】", 1300); g.focus_zone = "HAND"; return end
  local info = E.classify(cs)
  if not info then show_toast("所选牌不符合斗地主牌型规则", 1500); return end
  local target = (g.last_play and g.last_seat ~= 1) and g.last_play.info or nil
  if target and not E.can_beat(info, target) then show_toast("牌点偏小或牌型不匹配，管不上！", 1500); return end
  ddz_execute_move(1, { cards = cs, info = info })
end

local function ddz_trigger_pass()
  if (not g.last_play) or (g.last_seat == 1) then show_toast("本轮由你首出，不能选不出", 1400); return end
  g.selected = {}
  ddz_execute_move(1, nil)
end

-- =========================================================================
-- 模块二：四人无限注德州扑克 (No-Limit Texas Hold'em) 状态机与桌面筹码管理
-- 座位顺时针：1=露西娅(底部玩家), 2=卡尔(左侧), 3=劳尔(顶部), 4=杰森(右侧)
-- =========================================================================
local tx = {
  in_session         = false,
  dealer             = 1,
  sb_seat            = 2,
  bb_seat            = 3,
  sb                 = 50,
  bb                 = 100,
  buyin              = 5000,
  street             = "PREFLOP", -- PREFLOP | FLOP | TURN | RIVER | SHOWDOWN
  deck               = {},
  deck_pos           = 1,
  board              = {},
  pot                = 0,
  cur_bet            = 0,
  min_raise          = 100,
  raises_this_street = 0,
  turn               = 1,
  act_cursor         = 2, -- 1=弃牌, 2=过牌/跟注, 3=加注(上下键调额!), 4=全下 ALL-IN
  raise_to           = 200,
  ai_due_at          = 0,
  runout_due_at      = 0, -- 全员 All-in 时戏剧性逐街翻牌计时器！
  players            = {
    [1] = { stack = 0, hole = {}, street_bet = 0, contrib = 0, folded = false, allin = false, acted = false, tag = "" },
    [2] = { stack = 0, hole = {}, street_bet = 0, contrib = 0, folded = false, allin = false, acted = false, tag = "" },
    [3] = { stack = 0, hole = {}, street_bet = 0, contrib = 0, folded = false, allin = false, acted = false, tag = "" },
    [4] = { stack = 0, hole = {}, street_bet = 0, contrib = 0, folded = false, allin = false, acted = false, acted_st = 0, tag = "" },
  },
  payouts            = { 0, 0, 0, 0 },
  evals              = {},
  winner_seat        = 1,
  was_showdown       = false,
  player_net         = 0,
  settle_note        = "",
  res_cursor         = 1,
}

local function tx_next_seat(s) return (s % 4) + 1 end

local function tx_post_chips(seat, amount)
  local p = tx.players[seat]
  local actual = math.max(0, math.min(p.stack, math.floor(amount)))
  p.stack      = p.stack - actual
  p.street_bet = p.street_bet + actual
  p.contrib    = p.contrib + actual
  tx.pot       = tx.pot + actual
  if p.stack == 0 and actual > 0 then
    p.allin = true
  end
  return actual
end

local function tx_sync_player_raise_bounds()
  local p = tx.players[1]
  local max_to = p.street_bet + p.stack
  local min_to = math.min(max_to, math.max(tx.bb, tx.cur_bet + tx.min_raise))
  if tx.raise_to < min_to then tx.raise_to = min_to end
  if tx.raise_to > max_to then tx.raise_to = max_to end
end

-- 开始一手新的德州扑克牌局
local function start_texas_hand(keep_table)
  local tier = current_tx_tier()
  if not check_funds_before_play(tier.min_req) then return false end

  local avail = get_available_funds()
  local player_stack = math.min(tier.buyin, avail)
  if keep_table and tx.in_session and tx.players[1].stack >= tier.bb * 2 then
    -- 继续沿用上一把桌面筹码（但不能超过玩家真实可用总资金，如果赢超了其实上一把已实时入账到真实账户了！）
    player_stack = math.min(math.max(tx.players[1].stack, math.min(tier.buyin, avail)), avail)
  end

  tx.in_session = true
  tx.sb         = tier.sb
  tx.bb         = tier.bb
  tx.buyin      = tier.buyin

  -- 顺时针移动庄家按钮 (BTN)
  tx.dealer = keep_table and tx_next_seat(tx.dealer) or math.random(1, 4)

  -- 为三位 AI 补充筹码（筹码低于 15BB 时自动重买满筹码）
  for s = 1, 4 do
    local p = tx.players[s]
    if s == 1 then
      p.stack = player_stack
    elseif (not keep_table) or p.stack < tier.bb * 15 then
      p.stack = tier.buyin
    end
    p.hole       = {}
    p.street_bet = 0
    p.contrib    = 0
    p.folded     = false
    p.allin      = false
    p.acted      = false
    p.tag        = ""
  end

  local seed = (vh.ticks() % 1000000) + stats.tx_hands * 173 + math.random(1, 9999)
  tx.deck     = TX.new_shuffled_deck(seed)
  tx.deck_pos = 1
  tx.board    = {}
  tx.pot      = 0
  tx.street   = "PREFLOP"
  tx.raises_this_street = 0
  tx.runout_due_at      = 0

  -- 每人发 2 张底牌
  for _ = 1, 2 do
    for s = 1, 4 do
      tx.players[s].hole[#tx.players[s].hole + 1] = tx.deck[tx.deck_pos]
      tx.deck_pos = tx.deck_pos + 1
    end
  end

  -- 下小盲 (SB) 与 大盲 (BB)
  tx.sb_seat = tx_next_seat(tx.dealer)
  tx.bb_seat = tx_next_seat(tx.sb_seat)
  local sb_paid = tx_post_chips(tx.sb_seat, tx.sb)
  local bb_paid = tx_post_chips(tx.bb_seat, tx.bb)
  tx.players[tx.sb_seat].tag = "小盲 " .. fmt_commas(sb_paid)
  tx.players[tx.bb_seat].tag = "大盲 " .. fmt_commas(bb_paid)

  tx.cur_bet   = math.max(sb_paid, bb_paid)
  tx.min_raise = tx.bb
  tx.turn      = tx_next_seat(tx.bb_seat) -- 枪口位 (UTG) 先行动
  app_view     = "TX_PLAY"
  tx.act_cursor = 2
  tx_sync_player_raise_bounds()

  tx.ai_due_at = (tx.turn ~= 1) and (vh.ticks() + 680) or 0
  return true
end

-- 结算本手德州扑克并实时写入玩家钱包 / 银行账户 / 欢乐豆！
local function tx_finish_hand()
  app_view = "TX_SHOWDOWN"
  tx.ai_due_at     = 0
  tx.runout_due_at = 0

  local payouts, evals, top_winner, was_sd = TX.settle_pots(tx.players, tx.board)
  tx.payouts      = payouts
  tx.evals        = evals
  tx.winner_seat  = top_winner
  tx.was_showdown = was_sd

  for s = 1, 4 do
    tx.players[s].stack = tx.players[s].stack + (payouts[s] or 0)
  end

  stats.tx_hands = stats.tx_hands + 1
  local p1_won   = payouts[1] or 0
  local p1_in    = tx.players[1].contrib or 0
  local net      = p1_won - p1_in

  if p1_won > 0 and (net > 0 or top_winner == 1) then
    stats.tx_wins = stats.tx_wins + 1
    stats.wins    = stats.wins + 1
  elseif net < 0 then
    stats.losses  = stats.losses + 1
  end

  tx.player_net, tx.settle_note = apply_account_settlement(net, "罪城德州扑克")
  save_stats()
  tx.res_cursor = 1
end

-- 推进到下一条街 (FLOP -> TURN -> RIVER -> SHOWDOWN)
local function tx_advance_street()
  for s = 1, 4 do
    tx.players[s].street_bet = 0
    tx.players[s].acted      = false
    if not tx.players[s].folded and not tx.players[s].allin then
      tx.players[s].tag = ""
    end
  end
  tx.cur_bet            = 0
  tx.min_raise          = tx.bb
  tx.raises_this_street = 0

  if tx.street == "PREFLOP" then
    tx.street = "FLOP"
    for _ = 1, 3 do
      tx.board[#tx.board + 1] = tx.deck[tx.deck_pos]
      tx.deck_pos = tx.deck_pos + 1
    end
  elseif tx.street == "FLOP" then
    tx.street = "TURN"
    tx.board[#tx.board + 1] = tx.deck[tx.deck_pos]
    tx.deck_pos = tx.deck_pos + 1
  elseif tx.street == "TURN" then
    tx.street = "RIVER"
    tx.board[#tx.board + 1] = tx.deck[tx.deck_pos]
    tx.deck_pos = tx.deck_pos + 1
  else
    tx_finish_hand()
    return
  end

  -- 统计还能行动（未弃牌且未 All-in）的人数
  local can_act_cnt = 0
  for s = 1, 4 do
    if not tx.players[s].folded and not tx.players[s].allin then
      can_act_cnt = can_act_cnt + 1
    end
  end

  -- 如果少于 2 人可继续下注（例如已全员 All-in），自动进入戏剧性逐街发牌展示！
  if can_act_cnt < 2 then
    tx.turn          = 0
    tx.ai_due_at     = 0
    tx.runout_due_at = vh.ticks() + 850
    return
  end

  -- 翻牌后从庄家左手第一位仍可行动的玩家开始说话
  local cur = tx_next_seat(tx.dealer)
  for _ = 1, 4 do
    if not tx.players[cur].folded and not tx.players[cur].allin then
      tx.turn = cur
      break
    end
    cur = tx_next_seat(cur)
  end

  tx.act_cursor = 2
  tx_sync_player_raise_bounds()
  tx.ai_due_at = (tx.turn ~= 1) and (vh.ticks() + 700) or 0
end

-- 检查当前轮下注是否结束或只剩唯一赢家
local function tx_step_after_action(last_actor)
  local alive = 0
  local can_act = 0
  for s = 1, 4 do
    if not tx.players[s].folded then
      alive = alive + 1
      if not tx.players[s].allin then can_act = can_act + 1 end
    end
  end

  -- 其他 3 人全弃牌：唯一留存者直接收锅！
  if alive <= 1 then
    tx_finish_hand()
    return
  end

  -- 检查所有未弃牌且未 All-in 的玩家是否都已表态且注额齐平
  local all_matched = true
  for s = 1, 4 do
    local p = tx.players[s]
    if not p.folded and not p.allin then
      if (not p.acted) or (p.street_bet < tx.cur_bet) then
        all_matched = false
        break
      end
    end
  end

  if all_matched then
    tx_advance_street()
    return
  end

  -- 轮转到顺时针下一位未弃牌且未 All-in 的玩家
  local cur = tx_next_seat(last_actor)
  for _ = 1, 4 do
    local p = tx.players[cur]
    if not p.folded and not p.allin then
      tx.turn = cur
      break
    end
    cur = tx_next_seat(cur)
  end

  if tx.turn == 1 then
    tx.act_cursor = 2
    tx_sync_player_raise_bounds()
    tx.ai_due_at = 0
  else
    tx.ai_due_at = vh.ticks() + 660
  end
end

-- 执行某个座位的德州扑克动作
local function tx_apply_action(seat, act, target_bet)
  local p       = tx.players[seat]
  local to_call = math.max(0, tx.cur_bet - p.street_bet)

  if act == "FOLD" then
    -- 如果无需跟注却点弃牌，贴心自动转为过牌（玩家若真想弃牌只有面对下注时才弃）
    if to_call == 0 and seat ~= 1 then
      p.acted = true
      p.tag   = "过牌"
    else
      p.folded = true
      p.acted  = true
      p.tag    = "弃牌"
    end

  elseif act == "CHECK" then
    if to_call > 0 then
      local paid = tx_post_chips(seat, to_call)
      p.tag = p.allin and "全下!" or ("跟注 " .. fmt_commas(paid))
    else
      p.tag = "过牌"
    end
    p.acted = true

  elseif act == "CALL" then
    if to_call == 0 then
      p.tag = "过牌"
    else
      local paid = tx_post_chips(seat, to_call)
      p.tag = p.allin and "全下!" or ("跟注 " .. fmt_commas(paid))
    end
    p.acted = true

  elseif act == "RAISE" or act == "ALLIN" then
    local max_to = p.street_bet + p.stack
    local want_to = (act == "ALLIN") and max_to or math.min(max_to, math.max(tx.cur_bet + tx.min_raise, target_bet or max_to))
    local add_chips = want_to - p.street_bet
    tx_post_chips(seat, add_chips)

    if p.street_bet > tx.cur_bet then
      local raise_diff = p.street_bet - tx.cur_bet
      if raise_diff >= tx.min_raise then
        tx.min_raise = raise_diff
      end
      tx.cur_bet = p.street_bet
      tx.raises_this_street = tx.raises_this_street + 1
      -- 有人加注后，其他未弃牌玩家需重新表态
      for s = 1, 4 do
        if s ~= seat and not tx.players[s].folded and not tx.players[s].allin then
          tx.players[s].acted = false
        end
      end
      if seat ~= 1 then
        local st_cn = TX.STREET_NAME[tx.street] or ""
        show_toast(SEAT_NAME[seat] .. " 在" .. st_cn .. "反加至 " .. fmt_commas(p.street_bet) .. "，需补齐注额才发下一张公共牌", 2100)
      end
    end
    p.acted = true
    p.tag   = p.allin and ("全下 " .. fmt_commas(p.street_bet)) or ("加注至 " .. fmt_commas(p.street_bet))
  end

  tx_step_after_action(seat)
end

-- =========================================================================
-- 注册手机桌面图标与高清纹理资产
-- =========================================================================
pcall(vh.phone_app_remove, OLD_APP)
pcall(vh.phone_app_remove, APP)
if not vh.phone_app_add(APP, ICON) then
  vh.log("Poker Phone: 无法添加手机图标")
  return
end
vh.on("phone_slots_reorder", function(_, ev)
  if ev and ev.from == "bilibili" then
    pcall(vh.phone_app_remove, APP)
    pcall(vh.phone_app_add, APP, ICON)
    vh.log("Poker Phone: 已按顺序重排至第 4 列")
  end
end)
vh.phone.selected_app()

local function record(layer_id, draw)
  local id = vh.layer_begin(layer_id)
  draw()
  vh.layer_end()
  return id
end

local logo_tex      = vh.texture("poker_icon_v1.png") or vh.texture("ddz_icon_v1.png")
local netease_tex   = vh.texture("netease_icon_v4.png")
local bili_tex      = vh.texture("bili_icon_v2.png")
local tex_felt      = vh.texture("ddz_table_bg.png")
local tex_vip       = vh.texture("ddz_vip_bg.png")
local tex_card_back = vh.texture("ddz_card_back.png")
local tex_hub_hero  = vh.texture("poker_hub_hero.png") or vh.texture("ddz_lobby_hero_v2.png")
local tex_av        = {
  [1] = vh.texture("av_lucia.png"),
  [2] = vh.texture("av_jason.png"),
  [3] = vh.texture("av_cal.png"),
  [4] = vh.texture("av_raul.png") or vh.texture("av_cal.png"),
}
-- 斗地主 3 人座位头像映射 (1=露西娅, 2=杰森, 3=卡尔)
local tex_av_ddz = {
  [1] = tex_av[1],
  [2] = tex_av[2],
  [3] = tex_av[3],
}

local X_NCM, X_BILI, X_POKER = 0.311, 0.517, 0.723
local TILE_Y, TILE_W, TILE_H = 0.683, 0.166, 0.089

local name_layer = record(nil, function()
  if netease_tex then vh.draw.image(netease_tex, X_NCM,   TILE_Y, TILE_W, TILE_H) end
  if bili_tex    then vh.draw.image(bili_tex,    X_BILI,  TILE_Y, TILE_W, TILE_H) end
  if logo_tex    then vh.draw.image(logo_tex,    X_POKER, TILE_Y, TILE_W, TILE_H) end
  local w = 0.28
  vh.draw.gradient(0.5 - w / 2, 0.804, w, 0.056, 0x20232BD8, 0x20232BD8, false, 0.028)
  vh.draw.gradient(0.5 - w / 2, 0.804, w, 0.056, 0xFFFFFF30, 0xFFFFFF30, false, 0.028, 0.002)
  vh.draw.text(TITLE, 0.5, 0.818, 0.026, 0xF0F2F6FF, 1)
end)

-- =========================================================================
-- 通用高清扑克牌渲染器（同时兼容斗地主 3..17 与德州扑克 2..14！）
-- =========================================================================
local function draw_poker_card(card, x, y, w, h, opts)
  opts = opts or {}
  local is_sel   = opts.selected or false
  local is_cur   = opts.cursor or false
  local compact  = opts.compact or false
  local is_texas = opts.texas or false
  local glow_win = opts.win_glow or false

  vh.draw.gradient(x + 0.005, y + 0.005, w, h, 0x00000070, 0x00000040, false, 0.013)

  local ft = (is_sel or glow_win) and C_CARD_SEL_T or C_CARD_TOP
  local fb = (is_sel or glow_win) and C_CARD_SEL_B or C_CARD_BOT
  vh.draw.gradient(x, y, w, h, ft, fb, false, 0.013)

  if is_cur or glow_win then
    local g1 = glow_win and C_CASH or 0xFFE680FF
    local g2 = glow_win and C_GOLD or 0xFF9018FF
    vh.draw.gradient(x - 0.004, y - 0.0025, w + 0.008, h + 0.005, g1, g2, false, 0.014, 0.0036)
  elseif is_sel then
    vh.draw.gradient(x, y, w, h, 0xE89C1EFF, 0xC87A0EFF, false, 0.013, 0.0022)
  else
    vh.draw.gradient(x, y, w, h, 0xDFD7C8FF, 0xBFB5A2FF, false, 0.013, 0.0014)
  end

  local red = (card.suit == 2 or card.suit == 4 or card.rank == 17)
  local col = red and C_SUIT_RED or C_SUIT_BLK

  if (not is_texas) and card.rank >= 16 then
    local j_top = (card.rank == 17) and "大" or "小"
    if compact then
      vh.draw.text(j_top, x + 0.022, y + 0.006, 0.015, col, 1)
      vh.draw.text("王",  x + 0.022, y + 0.024, 0.015, col, 1)
    else
      vh.draw.text(j_top, x + 0.025, y + 0.008, 0.0175, col, 1)
      vh.draw.text("王",  x + 0.025, y + 0.029, 0.0175, col, 1)
      if opts.full_face and w >= 0.080 then
        vh.draw.text("★", x + w * 0.58, y + h * 0.43, 0.027, red and 0xDC243088 or 0x1A202C77, 1)
      end
    end
  else
    local r_str = is_texas and TX.RANK_LABEL[card.rank] or E.RANK_LABEL[card.rank]
    local s_str = E.SUIT_SYM[card.suit]
    if compact then
      vh.draw.text(r_str, x + 0.022, y + 0.005, (card.rank == 10) and 0.015 or 0.0165, col, 1)
      vh.draw.text(s_str, x + 0.022, y + 0.023, 0.0145, col, 1)
    else
      local rx = (card.rank == 10) and (x + 0.026) or (x + 0.024)
      vh.draw.text(r_str, rx, y + 0.006, (card.rank == 10) and 0.0185 or 0.0205, col, 1)
      vh.draw.text(s_str, x + 0.024, y + 0.028, 0.017, col, 1)
      if opts.full_face and w >= 0.080 then
        vh.draw.text(s_str, x + w * 0.60, y + h * 0.43, 0.029, red and 0xDC24303A or 0x1A202C2E, 1)
      end
    end
  end
end

local function draw_played_group(cards, cx, y, max_span, scale_small)
  local n = #cards
  if n == 0 then return end
  local cw   = scale_small and 0.068 or 0.084
  local ch   = scale_small and 0.062 or 0.078
  local step = scale_small and 0.036 or 0.045
  if n > 1 then
    local need = cw + (n - 1) * step
    if need > max_span then step = (max_span - cw) / (n - 1) end
  end
  local total_w = cw + (n - 1) * step
  local start_x = cx - total_w / 2
  for i, c in ipairs(cards) do
    draw_poker_card(c, start_x + (i - 1) * step, y, cw, ch, { compact = scale_small, full_face = (i == n) })
  end
end

-- =========================================================================
-- 界面绘制器：1. 扑克俱乐部总大厅 | 2. 斗地主牌桌 | 3. 德州扑克四人环形牌桌
-- =========================================================================
local DDZ_SEAT_NAME = { [1] = "露西娅", [2] = "杰森", [3] = "卡尔" }

local function draw_ddz_opponent(seat, x, y, w, th)
  local is_turn = (app_view == "DDZ_BID" or app_view == "DDZ_PLAY") and (g.turn == seat)
  local is_ll   = (g.landlord == seat)
  local cnt     = #g.hands[seat]
  local warn    = (cnt <= 2 and app_view == "DDZ_PLAY")

  local bg = is_turn and 0x18523CE6 or th.glass
  local bd = is_turn and th.acc or (warn and 0xFF5252CC or C_GLASS_EDGE)
  vh.draw.gradient(x, y, w, 0.092, bg, bg, false, 0.018)
  vh.draw.gradient(x, y, w, 0.092, bd, bd, false, 0.018, is_turn and 0.0028 or 0.0014)

  local av = tex_av_ddz[seat]
  if av then vh.draw.image(av, x + 0.018, y + 0.012, 0.096, 0.048) end

  local r_txt = (g.landlord == 0) and "待定" or (is_ll and "★地主" or "农民")
  local r_bg  = (g.landlord == 0) and 0xFFFFFF22 or (is_ll and C_GOLD_MID or 0x249E6BFF)
  local r_fg  = (g.landlord == 0) and th.sub or (is_ll and 0x2A1400FF or C_WHITE)
  vh.draw.gradient(x + 0.016, y + 0.062, 0.100, 0.022, r_bg, r_bg, false, 0.011)
  vh.draw.text(r_txt, x + 0.066, y + 0.064, 0.013, r_fg, 1)

  vh.draw.text(DDZ_SEAT_NAME[seat], x + 0.132, y + 0.013, 0.0185, C_WHITE, 0)
  if is_turn then vh.draw.text("思考中...", x + w - 0.022, y + 0.015, 0.0135, th.acc, 2) end

  if tex_card_back then
    vh.draw.image(tex_card_back, x + 0.132, y + 0.044, 0.042, 0.036)
  else
    vh.draw.gradient(x + 0.132, y + 0.044, 0.042, 0.036, 0xB82830FF, 0x7A1218FF, false, 0.005)
  end
  local c_txt = warn and ("剩 " .. cnt .. " 张!") or ("× " .. cnt .. " 张")
  vh.draw.text(c_txt, x + 0.186, y + 0.052, 0.017, warn and 0xFF6B6BFF or th.sub, 0)
end

local function draw_ddz_player_hand()
  local hand = g.hands[1]
  local n = #hand
  if n == 0 then return end
  local in_hand_focus = (g.focus_zone == "HAND") and (app_view == "DDZ_PLAY")

  if n <= 12 then
    local cw, ch = 0.106, 0.108
    local step = (n > 1) and math.min(0.068, (0.91 - cw) / (n - 1)) or 0.068
    local sx = 0.5 - (cw + (n - 1) * step) / 2
    for i, c in ipairs(hand) do
      local sel = g.selected[c.id] or false
      local cur = in_hand_focus and (i == g.hand_cursor)
      draw_poker_card(c, sx + (i - 1) * step, 0.758 - (sel and 0.025 or 0) - (cur and 0.006 or 0), cw, ch, {
        selected = sel, cursor = cur, full_face = (i == n),
      })
    end
  else
    local top_n = math.ceil(n / 2)
    local bot_n = n - top_n
    local cw, ch = 0.102, 0.094
    local function draw_row(idx_from, count, base_y)
      if count <= 0 then return end
      local step = (count > 1) and math.min(0.078, (0.91 - cw) / (count - 1)) or 0.078
      local sx = 0.5 - (cw + (count - 1) * step) / 2
      for k = 1, count do
        local idx = idx_from + k - 1
        local c   = hand[idx]
        local sel = g.selected[c.id] or false
        local cur = in_hand_focus and (idx == g.hand_cursor)
        draw_poker_card(c, sx + (k - 1) * step, base_y - (sel and 0.021 or 0) - (cur and 0.005 or 0), cw, ch, {
          selected = sel, cursor = cur, full_face = (k == count),
        })
      end
    end
    draw_row(1, top_n, 0.710)
    draw_row(top_n + 1, bot_n, 0.788)
  end
end

-- 绘制德州扑克 AI 席位卡片 (支持摊牌时直接亮出两张底牌与成牌牌型！)
local function draw_tx_ai_seat(seat, x, y, w, th)
  local p       = tx.players[seat]
  local is_turn = (app_view == "TX_PLAY") and (tx.turn == seat)
  local is_win  = (app_view == "TX_SHOWDOWN") and ((tx.payouts[seat] or 0) > 0)
  local is_btn  = (tx.dealer == seat)
  local is_Beans = (stats.currency == "BEANS")

  local bg = is_win and 0x1E5E3CEE or (is_turn and 0x18523CE6 or (p.folded and 0x06120ECC or th.glass))
  local bd = is_win and C_GOLD or (is_turn and th.acc or C_GLASS_EDGE)
  vh.draw.gradient(x, y, w, 0.098, bg, bg, false, 0.016)
  vh.draw.gradient(x, y, w, 0.098, bd, bd, false, 0.016, (is_turn or is_win) and 0.0028 or 0.0012)

  -- 圆形角色头像
  if tex_av[seat] then
    vh.draw.image(tex_av[seat], x + 0.014, y + 0.010, 0.082, 0.041)
  end

  -- 庄家 (D) / 小盲 (SB) / 大盲 (BB) 角标
  local pos_lbl = is_btn and "D 庄" or ((tx.sb_seat == seat and "SB") or (tx.bb_seat == seat and "BB" or ""))
  if pos_lbl ~= "" then
    local pbg = is_btn and C_GOLD_MID or 0xFFFFFF28
    local pfg = is_btn and 0x261200FF or C_WHITE
    vh.draw.gradient(x + 0.014, y + 0.055, 0.082, 0.020, pbg, pbg, false, 0.010)
    vh.draw.text(pos_lbl, x + 0.055, y + 0.056, 0.0125, pfg, 1)
  end

  -- 姓名 + 剩余筹码
  local name_col = p.folded and 0xFFFFFF55 or C_WHITE
  vh.draw.text(SEAT_NAME[seat], x + 0.108, y + 0.010, 0.0165, name_col, 0)
  vh.draw.text(fmt_short_money(p.stack, is_Beans), x + 0.108, y + 0.034, 0.0145, p.folded and 0xFFFFFF44 or th.acc, 0)

  -- 行动标签（直接显示本轮已下注总额，谁欠多少筹码一目了然）或 摊牌牌型
  local act_str = p.tag
  if app_view == "TX_PLAY" and not p.folded and not p.allin and p.street_bet > 0 and p.street_bet < tx.cur_bet then
    act_str = "本轮 " .. fmt_commas(p.street_bet) .. " (差" .. fmt_commas(tx.cur_bet - p.street_bet) .. ")"
  end
  local act_col = p.folded and 0xFFFFFF55 or (p.allin and 0xFF7B7BFF or th.sub)
  if app_view == "TX_SHOWDOWN" and not p.folded and tx.was_showdown and tx.evals[seat] then
    act_str = tx.evals[seat].name
    act_col = is_win and C_GOLD or C_CASH
  elseif is_turn then
    act_str = "思考中..."
    act_col = th.acc
  end
  if act_str ~= "" then
    vh.draw.text(act_str, x + 0.108, y + 0.062, 0.0135, act_col, 0)
  end

  -- 右侧展示 2 张手牌：摊牌且未弃牌时直接亮出真牌，否则盖着两张皇家卡背！
  local cx = x + w - 0.132
  local cy = y + 0.017
  if app_view == "TX_SHOWDOWN" and not p.folded and tx.was_showdown and #p.hole == 2 then
    local b_ids = (tx.evals[seat] and tx.evals[seat].best_ids) or {}
    draw_poker_card(p.hole[1], cx - 0.018, cy, 0.068, 0.064, { compact = true, texas = true, win_glow = is_win and b_ids[p.hole[1].id] })
    draw_poker_card(p.hole[2], cx + 0.044, cy, 0.068, 0.064, { compact = true, texas = true, win_glow = is_win and b_ids[p.hole[2].id] })
  elseif not p.folded and tex_card_back then
    vh.draw.image(tex_card_back, cx + 0.010, cy + 0.004, 0.052, 0.054)
    vh.draw.image(tex_card_back, cx + 0.054, cy + 0.004, 0.052, 0.054)
  end
end

local screen_layer = nil
local function redraw_screen()
  screen_layer = record(screen_layer, function()
    local th = get_theme()
    local is_beans = (stats.currency == "BEANS")
    local is_ddz_mode = (stats.game_mode == "DDZ")

    local bg_tex = (th.vip and tex_vip) and tex_vip or tex_felt
    if bg_tex then
      vh.draw.image(bg_tex, 0, 0, 1, 1)
    else
      vh.draw.gradient(0, 0, 1, 1, 0x0B3A2BFF, 0x051A14FF, false)
    end

    -- =========================================================
    -- 视图 1：罪城扑克俱乐部二合一总大厅 (HUB)
    -- =========================================================
    if app_view == "HUB" then
      if tex_av[1] then
        vh.draw.image(tex_av[1], 0.042, 0.022, 0.096, 0.048)
      elseif logo_tex then
        vh.draw.image(logo_tex, 0.042, 0.022, 0.096, 0.048)
      end

      local total_g = stats.wins + stats.losses
      local wr = (total_g > 0) and math.floor((stats.wins * 100) / total_g + 0.5) or 0
      vh.draw.text("露西娅", 0.155, 0.023, 0.021, C_WHITE, 0)
      vh.draw.text(stats.wins .. "胜 " .. stats.losses .. "负 · 胜率 " .. wr .. "%", 0.155, 0.050, 0.014, th.sub, 0)

      local top_bal = fmt_short_money(get_available_funds(), is_beans)
      vh.draw.gradient(0.555, 0.025, 0.405, 0.044, 0x00000068, 0x00000068, false, 0.022)
      vh.draw.gradient(0.555, 0.025, 0.405, 0.044, th.soft, th.soft, false, 0.022, 0.0018)
      local mode_short = (stats.currency == "BANK" and "银行 ") or (stats.currency == "WALLET" and "钱包 ") or ""
      vh.draw.text(mode_short .. top_bal, 0.757, 0.035, 0.017, th.acc, 1)

      -- 俱乐部主视觉海报 (460x180 -> w=0.90, h=0.176)
      if tex_hub_hero then
        vh.draw.image(tex_hub_hero, 0.05, 0.098, 0.90, 0.176)
      end

      -- 双玩法大型并排选择卡片：【经典斗地主】 VS 【德州扑克】 (Row 1: hub_sel == 1)
      local row1_focus = (hub_sel == 1)
      local modes = {
        { id = "DDZ",   title = "经典斗地主", sub = "三人抢地主 · 炸弹春天", badge = "3人桌" },
        { id = "TEXAS", title = "德州扑克",   sub = "无限注博弈 · 皇家同花顺", badge = "4人桌" },
      }
      for mi, md in ipairs(modes) do
        local mx = (mi == 1) and 0.05 or 0.515
        local mw = 0.435
        local my = 0.288
        local mh = 0.112
        local active = (stats.game_mode == md.id)
        local bg1 = active and (row1_focus and th.acc or th.soft) or th.glass
        local bg2 = active and (row1_focus and th.dark or th.glass) or th.glass
        local bd  = active and (row1_focus and C_WHITE or th.acc) or C_GLASS_EDGE
        vh.draw.gradient(mx, my, mw, mh, bg1, bg2, true, 0.020)
        vh.draw.gradient(mx, my, mw, mh, bd, bd, false, 0.020, (active and row1_focus) and 0.0030 or (active and 0.0022 or 0.0012))

        local dark_fg = active and row1_focus
        local fg_t = dark_fg and (is_beans and 0x261200FF or 0x031F14FF) or (active and th.acc or C_WHITE)
        local fg_s = dark_fg and (is_beans and 0x422100FF or 0x073822FF) or th.sub

        vh.draw.text((active and "● " or "○ ") .. md.title, mx + 0.028, my + 0.018, 0.0205, fg_t, 0)
        vh.draw.text(md.sub, mx + 0.028, my + 0.058, 0.0135, fg_s, 0)

        -- 右上角桌制小胶囊
        vh.draw.gradient(mx + mw - 0.118, my + 0.016, 0.094, 0.024, 0x00000044, 0x00000044, false, 0.012)
        vh.draw.text(md.badge, mx + mw - 0.071, my + 0.019, 0.0125, dark_fg and C_WHITE or th.acc, 1)
      end

      -- 三账户实时资产总览条
      local cards_meta = {
        { id = "BEANS",  name = "欢乐豆",   val = fmt_short_money(stats.beans, true), col = C_GOLD, soft = C_GOLD_SOFT },
        { id = "WALLET", name = "随身钱包", val = bridge.ready and ("$" .. fmt_commas(bridge.wallet)) or "按Insert连接", col = C_CASH, soft = C_CASH_SOFT },
        { id = "BANK",   name = "银行账户", val = bridge.v2 and ("$" .. fmt_commas(math.max(0, get_raw_bank_total() - stats.bank_tab))) or "按Insert激活", col = C_BANK, soft = C_BANK_SOFT },
      }
      for idx_c, cm in ipairs(cards_meta) do
        local cx = 0.05 + (idx_c - 1) * 0.308
        local cw = 0.284
        local cy = 0.414
        local ch = 0.076
        local active = (stats.currency == cm.id)
        vh.draw.gradient(cx, cy, cw, ch, active and cm.soft or th.glass, active and cm.soft or th.glass, false, 0.015)
        vh.draw.gradient(cx, cy, cw, ch, active and cm.col or C_GLASS_EDGE, active and cm.col or C_GLASS_EDGE, false, 0.015, active and 0.0024 or 0.0012)
        vh.draw.text(active and ("● " .. cm.name) or cm.name, cx + cw / 2, cy + 0.011, 0.0138, active and cm.col or th.sub, 1)
        vh.draw.text(cm.val, cx + cw / 2, cy + 0.040, 0.0155, C_WHITE, 1)
      end

      -- [Row 2] 主启动大按钮 (hub_sel == 2)
      local tier = is_ddz_mode and current_ddz_tier() or current_tx_tier()
      local sel2 = (hub_sel == 2)
      local play_title = is_ddz_mode
        and ((stats.currency == "BANK" and "开始斗地主 · 银行贵宾场") or (stats.currency == "WALLET" and "开始斗地主 · 现金赌局") or "开始经典三人斗地主")
        or  ((stats.currency == "BANK" and "上桌德州扑克 · 银行贵宾厅") or (stats.currency == "WALLET" and "上桌德州扑克 · 现金无限注") or "开始无限注德州扑克")
      local play_sub = tier.name
      if sel2 then
        vh.draw.gradient(0.05, 0.506, 0.90, 0.088, th.acc, th.dark, true, 0.022)
        vh.draw.gradient(0.047, 0.5035, 0.906, 0.093, C_WHITE, C_WHITE, false, 0.023, 0.0026)
        local fg2 = is_beans and 0x281400FF or 0x031F14FF
        vh.draw.text("▶   " .. play_title, 0.5, 0.520, 0.022, fg2, 1)
        vh.draw.text(play_sub,             0.5, 0.558, 0.014, fg2, 1)
      else
        vh.draw.gradient(0.05, 0.506, 0.90, 0.088, th.dark, 0x0A2E22EE, true, 0.022)
        vh.draw.gradient(0.05, 0.506, 0.90, 0.088, th.acc, th.acc, false, 0.022, 0.0018)
        vh.draw.text("▶   " .. play_title, 0.5, 0.520, 0.021, C_WHITE, 1)
        vh.draw.text(play_sub,             0.5, 0.558, 0.0138, th.sub, 1)
      end

      -- [Row 3..6] 精致设置项
      local mode_disp = (stats.currency == "BANK" and "◀  银行账户 (BuckMe 支票/储蓄)  ▶")
        or (stats.currency == "WALLET" and "◀  随身钱包 ($ 现金直连)  ▶")
        or "◀  欢乐豆 (休闲积分)  ▶"

      local svc_lbl = is_beans
        and "免费领救济豆 (+10,000 豆)"
        or  ((stats.bank_tab > 0 and bridge.wallet > 0) and ("结清银行授信 (-$" .. fmt_commas(math.min(bridge.wallet, stats.bank_tab)) .. ")") or ("净盈亏 " .. ((stats.cash_net >= 0 and "+$" or "-$") .. fmt_commas(math.abs(stats.cash_net))) .. " · 点此刷新"))

      local rows = {
        { idx = 3, left = "结算账户", right = mode_disp },
        { idx = 4, left = is_ddz_mode and "底注场次" or "盲注级别", right = "◀  " .. tier.name .. "  ▶" },
        { idx = 5, left = "资产账单", right = svc_lbl },
        { idx = 6, left = "离开俱乐部", right = "保存并返回手机桌面" },
      }
      local ry = 0.608
      for _, r in ipairs(rows) do
        local is_s = (hub_sel == r.idx)
        vh.draw.gradient(0.05, ry, 0.90, 0.062, is_s and th.soft or th.glass, is_s and th.soft or th.glass, false, 0.015)
        vh.draw.gradient(0.05, ry, 0.90, 0.062, is_s and th.acc or C_GLASS_EDGE, is_s and th.acc or C_GLASS_EDGE, false, 0.015, is_s and 0.0025 or 0.0012)
        vh.draw.text(r.left,  0.085, ry + 0.019, 0.0165, is_s and th.acc or th.sub, 0)
        vh.draw.text(r.right, 0.915, ry + 0.019, 0.0155, C_WHITE, 2)
        ry = ry + 0.071
      end

      if banner_msg ~= "" and vh.ticks() < banner_until then
        vh.draw.gradient(0.06, 0.898, 0.88, 0.036, 0x000000DF, 0x000000DF, false, 0.018)
        vh.draw.gradient(0.06, 0.898, 0.88, 0.036, th.acc, th.acc, false, 0.018, 0.0015)
        vh.draw.text(banner_msg, 0.5, 0.906, 0.015, th.acc, 1)
      end

      vh.draw.text("上下: 换行   左右: 切玩法/账户/盲注   A: 开局/确认   B: 退出", 0.5, 0.955, 0.014, C_MUTED, 1)
      return
    end

    -- =========================================================
    -- 视图 2：三人斗地主牌桌 (DDZ_BID / DDZ_PLAY / DDZ_RESULT)
    -- =========================================================
    if app_view == "DDZ_BID" or app_view == "DDZ_PLAY" or app_view == "DDZ_RESULT" then
      local tier = current_ddz_tier()
      local acct_tag = (stats.currency == "BANK" and "银行可用") or (stats.currency == "WALLET" and "随身钱包") or "欢乐豆"
      vh.draw.text(acct_tag, 0.038, 0.017, 0.0135, th.sub, 0)
      vh.draw.text(fmt_short_money(get_available_funds(), is_beans), 0.038, 0.045, 0.0185, th.acc, 0)

      vh.draw.gradient(0.320, 0.011, 0.360, 0.080, 0x00000058, 0x00000058, false, 0.014)
      vh.draw.gradient(0.320, 0.011, 0.360, 0.080, th.soft, th.soft, false, 0.014, 0.0015)
      for k = 1, 3 do
        local kx = 0.343 + (k - 1) * 0.112
        if g.kitty_shown and g.kitty[k] then
          draw_poker_card(g.kitty[k], kx, 0.019, 0.090, 0.064, { compact = true })
        elseif tex_card_back then
          vh.draw.image(tex_card_back, kx, 0.019, 0.090, 0.064)
        end
      end

      local cur_stake = tier.base * g.mult * ((g.landlord == 1) and 2 or 1)
      vh.draw.text("斗地主 · 倍数 ×" .. tostring(g.mult), 0.962, 0.017, 0.0135, th.sub, 2)
      vh.draw.text("本注 " .. fmt_short_money(cur_stake, is_beans), 0.962, 0.045, 0.018, th.acc, 2)

      draw_ddz_opponent(3, 0.035, 0.114, 0.448, th)
      draw_ddz_opponent(2, 0.517, 0.114, 0.448, th)

      local function draw_ai_desk(seat, cx, y)
        local d = g.desk_show[seat]
        if not d then return end
        if d.kind == "PASS" or d.kind == "TEXT" then
          local is_p = (d.kind == "PASS")
          vh.draw.gradient(cx - 0.105, y + 0.012, 0.21, 0.038, 0x00000075, 0x00000075, false, 0.019)
          vh.draw.text(d.text, cx, y + 0.020, 0.0185, is_p and th.sub or th.acc, 1)
        elseif d.kind == "CARDS" then
          draw_played_group(d.cards, cx, y, 0.41, true)
          local tn = E.TYPE_NAME[d.info.type] or ""
          if tn ~= "" then vh.draw.text(tn, cx, y + 0.068, 0.0145, d.info.is_bomb and C_GOLD or th.sub, 1) end
        end
      end
      draw_ai_desk(3, 0.26, 0.238)
      draw_ai_desk(2, 0.74, 0.238)

      local d1 = g.desk_show[1]
      if d1 then
        if d1.kind == "PASS" or d1.kind == "TEXT" then
          vh.draw.gradient(0.38, 0.414, 0.24, 0.040, 0x00000078, 0x00000078, false, 0.020)
          vh.draw.text(d1.text, 0.50, 0.423, 0.0195, (d1.kind == "PASS") and th.sub or th.acc, 1)
        elseif d1.kind == "CARDS" then
          draw_played_group(d1.cards, 0.50, 0.390, 0.78, false)
          local tn = E.TYPE_NAME[d1.info.type] or ""
          if tn ~= "" then vh.draw.text(tn, 0.50, 0.476, 0.0155, C_GOLD, 1) end
        end
      elseif app_view == "DDZ_PLAY" and g.turn == 1 then
        local lead = (not g.last_play) or (g.last_seat == 1)
        vh.draw.gradient(0.31, 0.418, 0.38, 0.036, 0x00000055, 0x00000055, false, 0.018)
        vh.draw.text(lead and "轮到你自由首出" or "轮到你跟牌压制", 0.50, 0.426, 0.0175, th.acc, 1)
      end

      if banner_msg ~= "" and vh.ticks() < banner_until then
        vh.draw.gradient(0.08, 0.514, 0.84, 0.038, 0x000000DC, 0x000000DC, false, 0.019)
        vh.draw.text(banner_msg, 0.50, 0.522, 0.0155, th.acc, 1)
      end

      if tex_av[1] then vh.draw.image(tex_av[1], 0.038, 0.564, 0.072, 0.036) end
      local p_is_ll = (g.landlord == 1)
      local p_role  = (g.landlord == 0) and "抢地主" or (p_is_ll and "★地主" or "农民")
      local p_rbg   = (g.landlord == 0) and 0xFFFFFF22 or (p_is_ll and C_GOLD_MID or 0x249E6BFF)
      local p_rfg   = (g.landlord == 0) and th.sub or (p_is_ll and 0x2A1400FF or C_WHITE)
      vh.draw.gradient(0.122, 0.569, 0.112, 0.025, p_rbg, p_rbg, false, 0.012)
      vh.draw.text(p_role, 0.178, 0.572, 0.014, p_rfg, 1)
      vh.draw.text("余 " .. #g.hands[1] .. " 张", 0.250, 0.571, 0.016, C_WHITE, 0)

      local sel_cards = {}
      for _, c in ipairs(g.hands[1]) do if g.selected[c.id] then sel_cards[#sel_cards + 1] = c end end
      if #sel_cards > 0 then
        local s_info = E.classify(sel_cards)
        local pv = s_info and ("● " .. (E.TYPE_NAME[s_info.type] or "可出")) or ("已选 " .. #sel_cards .. " 张 (未成牌型)")
        vh.draw.text(pv, 0.962, 0.571, 0.0155, s_info and C_CASH or 0xFF9478FF, 2)
      end

      if app_view == "DDZ_BID" then
        if g.turn == 1 then
          local bid_btns = {
            { lbl = "不叫", ok = true }, { lbl = "1 分", ok = (g.high_bid < 1) },
            { lbl = "2 分", ok = (g.high_bid < 2) }, { lbl = "3 分", ok = (g.high_bid < 3) },
          }
          for i, b in ipairs(bid_btns) do
            local bx, bw, by, bh = 0.04 + (i - 1) * 0.236, 0.212, 0.614, 0.050
            local cur = (i == g.bid_cursor)
            if not b.ok then
              vh.draw.gradient(bx, by, bw, bh, 0xFFFFFF10, 0xFFFFFF10, false, 0.025)
              vh.draw.text(b.lbl, bx + bw / 2, by + 0.014, 0.0175, 0xFFFFFF38, 1)
            elseif cur then
              vh.draw.gradient(bx, by, bw, bh, C_GOLD, C_GOLD_DARK, true, 0.025)
              vh.draw.gradient(bx - 0.003, by - 0.002, bw + 0.006, bh + 0.004, C_WHITE, C_WHITE, false, 0.026, 0.0026)
              vh.draw.text(b.lbl, bx + bw / 2, by + 0.014, 0.019, 0x2B1500FF, 1)
            else
              vh.draw.gradient(bx, by, bw, bh, th.glass, th.glass, false, 0.025)
              vh.draw.gradient(bx, by, bw, bh, C_GLASS_EDGE, C_GLASS_EDGE, false, 0.025, 0.0015)
              vh.draw.text(b.lbl, bx + bw / 2, by + 0.014, 0.018, C_WHITE, 1)
            end
          end
        else
          vh.draw.gradient(0.22, 0.616, 0.56, 0.046, 0x00000060, 0x00000060, false, 0.023)
          vh.draw.text("等待 " .. DDZ_SEAT_NAME[g.turn] .. " 叫分...", 0.5, 0.628, 0.0175, th.acc, 1)
        end
      elseif app_view == "DDZ_PLAY" then
        if g.turn == 1 then
          local must_lead = (not g.last_play) or (g.last_seat == 1)
          local acts = {
            { lbl = "不出", en = not must_lead, kind = "sub" },
            { lbl = "提示", en = true, kind = "gold" },
            { lbl = "出牌", en = true, kind = "go" },
            { lbl = "重选", en = (#sel_cards > 0), kind = "sub" },
          }
          local in_act = (g.focus_zone == "ACTION")
          for i, a in ipairs(acts) do
            local bx, bw, by, bh = 0.04 + (i - 1) * 0.236, 0.212, 0.612, 0.050
            local cur = in_act and (i == g.act_cursor)
            if not a.en then
              vh.draw.gradient(bx, by, bw, bh, 0xFFFFFF0E, 0xFFFFFF0E, false, 0.025)
              vh.draw.text(a.lbl, bx + bw / 2, by + 0.014, 0.0175, 0xFFFFFF35, 1)
            elseif cur then
              local c1 = (a.kind == "go" and 0x52F29CFF) or C_GOLD
              local c2 = (a.kind == "go" and 0x159E56FF) or C_GOLD_DARK
              local fg = (a.kind == "go" and 0x032211FF) or 0x2B1500FF
              vh.draw.gradient(bx, by, bw, bh, c1, c2, true, 0.025)
              vh.draw.gradient(bx - 0.003, by - 0.002, bw + 0.006, bh + 0.004, C_WHITE, C_WHITE, false, 0.026, 0.0028)
              vh.draw.text(a.lbl, bx + bw / 2, by + 0.014, 0.0195, fg, 1)
            else
              local c1 = (a.kind == "go" and 0x1B7847EE) or (a.kind == "gold" and 0x6E4D12CC or th.glass)
              local c2 = (a.kind == "go" and 0x125431EE) or (a.kind == "gold" and 0x4A330ACC or th.glass)
              vh.draw.gradient(bx, by, bw, bh, c1, c2, false, 0.025)
              vh.draw.gradient(bx, by, bw, bh, C_GLASS_EDGE, C_GLASS_EDGE, false, 0.025, 0.0015)
              vh.draw.text(a.lbl, bx + bw / 2, by + 0.014, 0.018, C_WHITE, 1)
            end
          end
        else
          vh.draw.gradient(0.22, 0.616, 0.56, 0.046, 0x00000060, 0x00000060, false, 0.023)
          vh.draw.text(DDZ_SEAT_NAME[g.turn] .. " 正在出牌...", 0.5, 0.628, 0.0175, th.sub, 1)
        end
      end

      draw_ddz_player_hand()

      if app_view == "DDZ_RESULT" then
        vh.draw.gradient(0, 0, 1, 1, 0x000000B8, 0x000000D8, false)
        local cbg1 = th.vip and 0x101C30FA or 0x0B2E22FA
        local cbg2 = th.vip and 0x080E1AFA or 0x051812FC
        vh.draw.gradient(0.06, 0.21, 0.88, 0.52, cbg1, cbg2, false, 0.032)
        vh.draw.gradient(0.06, 0.21, 0.88, 0.52, g.player_won and th.acc or 0x809C90FF, g.player_won and th.acc or 0x809C90FF, false, 0.032, 0.003)

        local t_str = g.player_won and ((g.landlord == 1) and "★ 地主通杀大胜 ★" or "★ 农民联手获胜 ★") or ((g.landlord == 1) and "地主惜败" or "农民败北")
        vh.draw.text(t_str, 0.5, 0.246, 0.031, g.player_won and th.acc or 0xE0E8E4FF, 1)
        local r_tag = ((g.landlord == 1) and "地主双倍注" or "农民标准注") .. "  ·  总倍数 ×" .. tostring(g.mult) .. (g.is_spring and " (春天×2)" or "")
        vh.draw.text(r_tag, 0.5, 0.302, 0.0165, th.sub, 1)

        vh.draw.gradient(0.11, 0.344, 0.78, 0.156, 0x00000066, 0x00000066, false, 0.020)
        local amt_str = is_beans and (((g.delta_amount >= 0) and "+" or "") .. fmt_commas(g.delta_amount) .. " 欢乐豆")
          or ((g.delta_amount >= 0) and ("+$" .. fmt_commas(g.delta_amount)) or ("-$" .. fmt_commas(-g.delta_amount)))
        vh.draw.text(amt_str, 0.5, 0.364, 0.028, (g.delta_amount >= 0) and th.acc or 0xFF7575FF, 1)
        vh.draw.text(g.settle_note, 0.5, 0.418, 0.0145, C_WHITE, 1)
        vh.draw.text("当前" .. acct_tag .. "余额: " .. fmt_short_money(get_available_funds(), is_beans), 0.5, 0.456, 0.015, th.sub, 1)

        local r_btns = { "再来一局", "返回扑克大厅" }
        for i, lbl in ipairs(r_btns) do
          local bx, bw, by, bh = (i == 1) and 0.11 or 0.52, 0.37, 0.542, 0.058
          local cur = (i == g.res_cursor)
          if cur then
            vh.draw.gradient(bx, by, bw, bh, th.acc, th.dark, true, 0.028)
            vh.draw.text(lbl, bx + bw / 2, by + 0.017, 0.0195, is_beans and 0x281400FF or 0x031F14FF, 1)
          else
            vh.draw.gradient(bx, by, bw, bh, th.glass, th.glass, false, 0.028)
            vh.draw.gradient(bx, by, bw, bh, C_GLASS_EDGE, C_GLASS_EDGE, false, 0.028, 0.0016)
            vh.draw.text(lbl, bx + bw / 2, by + 0.017, 0.019, C_WHITE, 1)
          end
        end
      end

      vh.draw.text("左右: 选牌/按钮   上: 操作栏   A: 确认   B: 清选/返回俱乐部", 0.5, 0.956, 0.014, C_MUTED, 1)
      return
    end

    -- =========================================================
    -- 视图 3：无限注德州扑克四人环形赌桌 (TX_PLAY / TX_SHOWDOWN)
    -- =========================================================
    local acct_tag = (stats.currency == "BANK" and "银行可用") or (stats.currency == "WALLET" and "随身钱包") or "欢乐豆"

    -- 1. 顶栏：左侧账户总余额 + 中央街区阶段胶囊 + 右侧盲注级别
    vh.draw.text(acct_tag, 0.038, 0.017, 0.0135, th.sub, 0)
    vh.draw.text(fmt_short_money(get_available_funds(), is_beans), 0.038, 0.045, 0.018, th.acc, 0)

    local st_name = TX.STREET_NAME[tx.street] or "德州扑克"
    vh.draw.gradient(0.355, 0.022, 0.290, 0.046, 0x00000066, 0x00000066, false, 0.023)
    vh.draw.gradient(0.355, 0.022, 0.290, 0.046, th.soft, th.soft, false, 0.023, 0.0016)
    vh.draw.text("德州 · " .. st_name, 0.50, 0.033, 0.017, th.acc, 1)

    vh.draw.text("盲注级别", 0.962, 0.017, 0.0135, th.sub, 2)
    local bl_str = is_beans and (fmt_commas(tx.sb) .. "/" .. fmt_commas(tx.bb)) or ("$" .. fmt_commas(tx.sb) .. "/$" .. fmt_commas(tx.bb))
    vh.draw.text(bl_str, 0.962, 0.045, 0.017, C_WHITE, 2)

    -- 2. 三位对手环形座位排布：顶部正中=劳尔(seat 3)，左翼=卡尔(seat 2)，右翼=杰森(seat 4)
    draw_tx_ai_seat(3, 0.265, 0.106, 0.470, th)
    draw_tx_ai_seat(2, 0.032, 0.218, 0.450, th)
    draw_tx_ai_seat(4, 0.518, 0.218, 0.450, th)

    -- 3. 赌桌中央：主底池筹码池胶囊 + 5 张公共牌水晶槽 (Board: Flop 3 + Turn 1 + River 1)
    vh.draw.gradient(0.26, 0.336, 0.48, 0.048, 0x00000080, 0x00000080, false, 0.024)
    vh.draw.gradient(0.26, 0.336, 0.48, 0.048, C_GOLD_SOFT, C_GOLD_SOFT, false, 0.024, 0.0018)
    vh.draw.text("底池  " .. fmt_short_money(tx.pot, is_beans), 0.50, 0.347, 0.0205, C_GOLD, 1)

    -- 5 张公共牌区域 (Y = 0.402 .. 0.508)
    local win_best_ids = {}
    if app_view == "TX_SHOWDOWN" and tx.was_showdown and tx.evals[tx.winner_seat] then
      win_best_ids = tx.evals[tx.winner_seat].best_ids or {}
    elseif app_view == "TX_PLAY" and #tx.board >= 3 and not tx.players[1].folded then
      local my_ev = TX.eval_seat_hand(tx.players[1].hole, tx.board)
      win_best_ids = my_ev.best_ids or {}
    end

    local bc_w, bc_h, bc_gap = 0.156, 0.104, 0.176
    local bc_x0 = 0.50 - (bc_w + 4 * bc_gap) / 2
    for idx = 1, 5 do
      local bx = bc_x0 + (idx - 1) * bc_gap
      local by = 0.402
      local c  = tx.board[idx]
      if c then
        draw_poker_card(c, bx, by, bc_w, bc_h, {
          texas     = true,
          full_face = true,
          win_glow  = (win_best_ids[c.id] == true),
        })
      else
        vh.draw.gradient(bx, by, bc_w, bc_h, 0x0000003A, 0x00000055, false, 0.013)
        vh.draw.gradient(bx, by, bc_w, bc_h, 0xFFFFFF1C, 0xFFFFFF10, false, 0.013, 0.0014)
        local slot_hint = (idx <= 3 and "FLOP") or (idx == 4 and "TURN") or "RIVER"
        vh.draw.text(slot_hint, bx + bc_w / 2, by + 0.043, 0.0125, 0xFFFFFF33, 1)
      end
    end

    -- 摊牌胜负战报横幅 或 浮动通知
    if app_view == "TX_SHOWDOWN" then
      local w_name = SEAT_NAME[tx.winner_seat]
      local w_hand = (tx.was_showdown and tx.evals[tx.winner_seat]) and (" · " .. tx.evals[tx.winner_seat].name) or " · 对手弃牌收池"
      local net_s  = is_beans
        and (((tx.player_net >= 0) and "+" or "") .. fmt_commas(tx.player_net) .. " 豆")
        or  ((tx.player_net >= 0) and ("+$" .. fmt_commas(tx.player_net)) or ("-$" .. fmt_commas(-tx.player_net)))
      vh.draw.gradient(0.05, 0.520, 0.90, 0.072, 0x000000DD, 0x000000EE, false, 0.018)
      vh.draw.gradient(0.05, 0.520, 0.90, 0.072, (tx.player_net >= 0) and th.acc or 0xFF7575AA, th.acc, false, 0.018, 0.0020)
      vh.draw.text("★ " .. w_name .. " 赢得底池" .. w_hand .. "   (" .. net_s .. ")", 0.50, 0.529, 0.0175, (tx.player_net >= 0) and th.acc or 0xFF8A8AFF, 1)
      vh.draw.text(tx.settle_note, 0.50, 0.560, 0.0138, th.sub, 1)
    elseif banner_msg ~= "" and vh.ticks() < banner_until then
      vh.draw.gradient(0.08, 0.526, 0.84, 0.038, 0x000000DC, 0x000000DC, false, 0.019)
      vh.draw.text(banner_msg, 0.50, 0.534, 0.0155, th.acc, 1)
    elseif tx.runout_due_at > 0 then
      vh.draw.gradient(0.24, 0.528, 0.52, 0.036, 0x000000AA, 0x000000AA, false, 0.018)
      vh.draw.text("全员 ALL-IN · 正在逐街发牌开奖...", 0.50, 0.536, 0.0155, C_GOLD, 1)
    end

    -- 4. 玩家露西娅信息区 + 2 张大号底牌 + 实时最佳成牌提示仪！ (Y = 0.602 .. 0.785)
    local p1 = tx.players[1]
    vh.draw.gradient(0.04, 0.604, 0.92, 0.176, th.glass, th.glass, false, 0.022)
    vh.draw.gradient(0.04, 0.604, 0.92, 0.176, (tx.turn == 1 and app_view == "TX_PLAY") and th.acc or C_GLASS_EDGE, C_GLASS_EDGE, false, 0.022, (tx.turn == 1 and app_view == "TX_PLAY") and 0.0026 or 0.0014)

    -- 左侧玩家两张大号专属手牌
    if #p1.hole == 2 then
      draw_poker_card(p1.hole[1], 0.072, 0.626, 0.158, 0.132, {
        texas = true, full_face = true, win_glow = (not p1.folded) and (win_best_ids[p1.hole[1].id] == true),
      })
      draw_poker_card(p1.hole[2], 0.246, 0.626, 0.158, 0.132, {
        texas = true, full_face = true, win_glow = (not p1.folded) and (win_best_ids[p1.hole[2].id] == true),
      })
    end

    -- 右侧露西娅个人面板：头像 + 庄盲位置 + 桌面剩余筹码 + 当前成牌强度提示！
    if tex_av[1] then vh.draw.image(tex_av[1], 0.436, 0.622, 0.086, 0.043) end
    local my_pos = (tx.dealer == 1 and " [D 庄家]") or (tx.sb_seat == 1 and " [小盲]") or (tx.bb_seat == 1 and " [大盲]") or ""
    vh.draw.text("露西娅" .. my_pos, 0.536, 0.623, 0.0185, C_WHITE, 0)
    vh.draw.text("桌面筹码: " .. fmt_short_money(p1.stack, is_beans), 0.536, 0.651, 0.0155, th.acc, 0)

    local my_ev = (#p1.hole == 2) and TX.eval_seat_hand(p1.hole, tx.board) or nil
    local hand_badge = p1.folded and "已弃牌观战" or (my_ev and ("当前牌力: " .. my_ev.name) or "")
    vh.draw.gradient(0.436, 0.688, 0.490, 0.036, 0x00000058, 0x00000058, false, 0.014)
    vh.draw.text(hand_badge, 0.681, 0.696, 0.0155, p1.folded and 0xFFFFFF55 or C_GOLD, 1)

    local to_call = math.max(0, tx.cur_bet - p1.street_bet)
    local call_info = (app_view == "TX_SHOWDOWN")
      and ("本手投入 " .. fmt_short_money(p1.contrib, is_beans) .. " · 收回 " .. fmt_short_money(tx.payouts[1] or 0, is_beans))
      or  ((to_call > 0)
            and ("本轮已投 " .. fmt_commas(p1.street_bet) .. " / 最高注 " .. fmt_commas(tx.cur_bet) .. " · 需补 " .. fmt_short_money(math.min(p1.stack, to_call), is_beans))
            or  ("本轮已投: " .. fmt_short_money(p1.street_bet, is_beans) .. " (注额已齐，可过牌)"))
    vh.draw.text(call_info, 0.681, 0.738, 0.0135, th.sub, 1)

    -- 5. 底部四键专业德州操作台 (Y = 0.800 .. 0.924)
    if app_view == "TX_SHOWDOWN" then
      local r_btns = { "继续发下一手", "离开赌桌回大厅" }
      for i, lbl in ipairs(r_btns) do
        local bx, bw, by, bh = (i == 1) and 0.06 or 0.52, 0.42, 0.822, 0.066
        local cur = (i == tx.res_cursor)
        if cur then
          vh.draw.gradient(bx, by, bw, bh, th.acc, th.dark, true, 0.028)
          vh.draw.gradient(bx - 0.003, by - 0.002, bw + 0.006, bh + 0.004, C_WHITE, C_WHITE, false, 0.029, 0.0026)
          vh.draw.text(lbl, bx + bw / 2, by + 0.020, 0.020, is_beans and 0x281400FF or 0x031F14FF, 1)
        else
          vh.draw.gradient(bx, by, bw, bh, th.glass, th.glass, false, 0.028)
          vh.draw.gradient(bx, by, bw, bh, C_GLASS_EDGE, C_GLASS_EDGE, false, 0.028, 0.0015)
          vh.draw.text(lbl, bx + bw / 2, by + 0.020, 0.019, C_WHITE, 1)
        end
      end
      vh.draw.text("左右: 选择   A/×: 确认   B/○: 返回俱乐部总厅", 0.5, 0.955, 0.014, C_MUTED, 1)

    elseif tx.turn == 1 and not p1.folded and not p1.allin then
      tx_sync_player_raise_bounds()
      local can_raise = (p1.stack > to_call)
      local call_lbl  = (to_call == 0) and "过牌" or ((to_call >= p1.stack) and "全下跟注" or "跟注")
      local call_sub  = (to_call == 0) and "免费看牌" or fmt_short_money(math.min(p1.stack, to_call), is_beans)
      local raise_lbl = (tx.cur_bet == 0) and "下注" or "加注 ▲▼"
      local raise_sub = can_raise and ("至 " .. fmt_short_money(tx.raise_to, is_beans)) or "筹码不足"

      local btns = {
        { t = "弃牌",     s = "放弃底池", en = true,      kind = "fold"  },
        { t = call_lbl,   s = call_sub,   en = true,      kind = "call"  },
        { t = raise_lbl,  s = raise_sub,  en = can_raise, kind = "raise" },
        { t = "全下",     s = "ALL-IN",   en = (p1.stack > 0), kind = "allin" },
      }
      for i, b in ipairs(btns) do
        local bx = 0.04 + (i - 1) * 0.236
        local bw = 0.214
        local by = 0.808
        local bh = 0.088
        local cur = (i == tx.act_cursor)
        if not b.en then
          vh.draw.gradient(bx, by, bw, bh, 0xFFFFFF0D, 0xFFFFFF0D, false, 0.020)
          vh.draw.text(b.t, bx + bw / 2, by + 0.018, 0.0175, 0xFFFFFF33, 1)
          vh.draw.text(b.s, bx + bw / 2, by + 0.052, 0.0125, 0xFFFFFF28, 1)
        elseif cur then
          local c1 = (b.kind == "call" and 0x52F29CFF) or (b.kind == "allin" and 0xFF6B6BFF) or (b.kind == "fold" and 0xD0DCE8FF) or C_GOLD
          local c2 = (b.kind == "call" and 0x159E56FF) or (b.kind == "allin" and 0xC4202BFF) or (b.kind == "fold" and 0x8A9BB0FF) or C_GOLD_DARK
          local fg = (b.kind == "allin") and C_WHITE or 0x181408FF
          vh.draw.gradient(bx, by, bw, bh, c1, c2, true, 0.020)
          vh.draw.gradient(bx - 0.003, by - 0.002, bw + 0.006, bh + 0.004, C_WHITE, C_WHITE, false, 0.021, 0.0028)
          vh.draw.text(b.t, bx + bw / 2, by + 0.017, 0.0185, fg, 1)
          vh.draw.text(b.s, bx + bw / 2, by + 0.052, 0.013,  fg, 1)
        else
          local c1 = (b.kind == "call" and 0x1B7847EE) or (b.kind == "allin" and 0x6E1B22DD) or th.glass
          local c2 = (b.kind == "call" and 0x125431EE) or (b.kind == "allin" and 0x4A1016DD) or th.glass
          vh.draw.gradient(bx, by, bw, bh, c1, c2, false, 0.020)
          vh.draw.gradient(bx, by, bw, bh, C_GLASS_EDGE, C_GLASS_EDGE, false, 0.020, 0.0015)
          vh.draw.text(b.t, bx + bw / 2, by + 0.017, 0.018, C_WHITE, 1)
          vh.draw.text(b.s, bx + bw / 2, by + 0.052, 0.0128, th.sub, 1)
        end
      end
      local tx_hint = (tx.act_cursor == 3)
        and "上下键: 增减加注金额   左右: 切按钮   A: 确认加注   B: 退出牌桌"
        or  "左右: 选择动作   (选【加注】可上下键调额)   A: 确认   B: 退出牌桌"
      vh.draw.text(tx_hint, 0.5, 0.955, 0.0138, C_MUTED, 1)

    else
      vh.draw.gradient(0.16, 0.828, 0.68, 0.054, 0x00000068, 0x00000068, false, 0.026)
      local wait_txt = (tx.turn > 1) and ("等待 " .. SEAT_NAME[tx.turn] .. " 下注决策...") or "等待发牌..."
      vh.draw.text(wait_txt, 0.5, 0.844, 0.0175, th.acc, 1)
      vh.draw.text("B/○: 离开牌桌返回扑克俱乐部", 0.5, 0.955, 0.014, C_MUTED, 1)
    end
  end)
end
redraw_screen()

-- =========================================================================
-- 交互输入与双引擎帧驱动循环
-- =========================================================================
local chosen = false
local chosen_at = 0
local other_app_open = false
local up = nil

vh.on("phone_select", function(_, e)
  if e.item == 0xE15DE0A1 then
    if e.focused == APP then
      chosen = true
      other_app_open = false
      chosen_at = vh.ticks()
      poll_money_bridge()
      redraw_screen()
    else
      other_app_open = true
      chosen = false
    end
  end
end)

local prev_pad = { up = false, down = false, left = false, right = false, a = false, b = false }
local banner_was_visible = false

local function ddz_vertical_nav(is_up)
  local n = #g.hands[1]
  if g.focus_zone == "ACTION" then
    if not is_up and n > 0 then
      g.focus_zone = "HAND"
      g.hand_cursor = math.min(n, math.max(1, g.hand_cursor))
    end
    return
  end
  if n <= 12 then
    if is_up then
      g.focus_zone = "ACTION"
      local hs = false
      for _, c in ipairs(g.hands[1]) do if g.selected[c.id] then hs = true; break end end
      g.act_cursor = hs and 3 or 2
    end
  else
    local top_n = math.ceil(n / 2)
    if is_up then
      if g.hand_cursor > top_n then
        g.hand_cursor = math.min(top_n, g.hand_cursor - top_n)
      else
        g.focus_zone = "ACTION"
        local hs = false
        for _, c in ipairs(g.hands[1]) do if g.selected[c.id] then hs = true; break end end
        g.act_cursor = hs and 3 or 2
      end
    else
      if g.hand_cursor <= top_n then
        g.hand_cursor = math.min(n, g.hand_cursor + top_n)
      end
    end
  end
end

local function cycle_currency(dir)
  local idx = 1
  for i, v in ipairs(CURRENCY_ORDER) do if v == stats.currency then idx = i; break end end
  idx = ((idx - 1 + dir) % #CURRENCY_ORDER) + 1
  stats.currency = CURRENCY_ORDER[idx]
  tx.in_session  = false
  poll_money_bridge()
  save_stats()

  if stats.currency == "BANK" then
    show_toast(bridge.v2 and ("已切至【银行账户】贵宾厅 · 可用 $" .. fmt_commas(get_available_funds())) or "已切至【银行账户】· 请按 Insert 激活连接", 2000)
  elseif stats.currency == "WALLET" then
    show_toast("已切至【随身钱包】现金赌桌 · 余额 $" .. fmt_commas(bridge.wallet), 1800)
  else
    show_toast("已切至【欢乐豆】休闲场", 1400)
  end
end

local function step_tier(dir)
  tx.in_session = false
  if stats.currency == "BEANS" then
    stats.bean_tier = ((stats.bean_tier - 1 + dir) % 3) + 1
  else
    stats.cash_tier = ((stats.cash_tier - 1 + dir) % 5) + 1
  end
  save_stats()
end

local function toggle_game_mode()
  stats.game_mode = (stats.game_mode == "DDZ") and "TEXAS" or "DDZ"
  save_stats()
  show_toast((stats.game_mode == "TEXAS") and "已切换玩法：无限注德州扑克 (4人桌)" or "已切换玩法：经典三人斗地主", 1400)
end

local function launch_selected_game()
  if stats.game_mode == "TEXAS" then
    start_texas_hand(false)
  else
    start_ddz_round()
  end
end

vh.on_frame(function()
  local now = vh.ticks()
  local phone_open = vh.phone.is_open()
  local dirty = false

  if chosen and phone_open and (now - bridge.last_poll >= 350) then
    bridge.last_poll = now
    if poll_money_bridge() then dirty = true end
  end

  -- 驱动斗地主 AI
  if chosen and phone_open and g.ai_due_at > 0 and now >= g.ai_due_at then
    g.ai_due_at = 0
    if app_view == "DDZ_BID" and g.turn ~= 1 then
      ddz_apply_bid(g.turn, E.eval_bid(g.hands[g.turn], g.high_bid))
      dirty = true
    elseif app_view == "DDZ_PLAY" and g.turn ~= 1 then
      ddz_execute_move(g.turn, E.ai_decide(g.turn, g))
      dirty = true
    end
  end

  -- 驱动德州扑克 AI 与 All-in 逐街开牌动画
  if chosen and phone_open and app_view == "TX_PLAY" then
    if tx.runout_due_at > 0 and now >= tx.runout_due_at then
      tx.runout_due_at = 0
      tx_advance_street()
      dirty = true
    elseif tx.ai_due_at > 0 and now >= tx.ai_due_at and tx.turn > 1 then
      tx.ai_due_at = 0
      local dec = TX.ai_decide(tx.turn, tx)
      tx_apply_action(tx.turn, dec.act, dec.amount)
      dirty = true
    end
  end

  local banner_vis = (banner_msg ~= "" and now < banner_until)
  if banner_vis ~= banner_was_visible then
    banner_was_visible = banner_vis
    dirty = true
  end

  if chosen and phone_open then
    if vh.block_pad then
      pcall(vh.block_pad, "up", "down", "left", "right", "a", "b")
    end
    local pad = vh.pad and vh.pad() or nil
    local p_up    = (pad and pad.up)    or false
    local p_down  = (pad and pad.down)  or false
    local p_left  = (pad and pad.left)  or false
    local p_right = (pad and pad.right) or false
    local p_a     = (pad and pad.a)     or false
    local p_b     = (pad and pad.b)     or false

    if now - chosen_at > 230 then
      local go_up    = (p_up    and not prev_pad.up)    or vh.key_pressed("UP")
      local go_down  = (p_down  and not prev_pad.down)  or vh.key_pressed("DOWN")
      local go_left  = (p_left  and not prev_pad.left)  or vh.key_pressed("LEFT")
      local go_right = (p_right and not prev_pad.right) or vh.key_pressed("RIGHT")
      local go_a     = (p_a     and not prev_pad.a)     or vh.key_pressed("ENTER") or vh.key_pressed("SPACE")
      local go_b     = (p_b     and not prev_pad.b)     or vh.key_pressed("BACK")  or vh.key_pressed("ESCAPE")

      -- 1. 扑克俱乐部总大厅交互
      if app_view == "HUB" then
        if go_up then
          hub_sel = (hub_sel - 2) % 6 + 1
          dirty = true
        elseif go_down then
          hub_sel = (hub_sel % 6) + 1
          dirty = true
        elseif go_left or go_right then
          local dir = go_right and 1 or -1
          if hub_sel == 1 then
            toggle_game_mode()
            dirty = true
          elseif hub_sel == 3 then
            cycle_currency(dir)
            dirty = true
          elseif hub_sel == 4 or hub_sel == 2 then
            step_tier(dir)
            dirty = true
          end
        elseif go_a then
          if hub_sel == 1 or hub_sel == 2 then
            launch_selected_game()
            dirty = true
          elseif hub_sel == 3 then
            cycle_currency(1)
            dirty = true
          elseif hub_sel == 4 then
            step_tier(1)
            dirty = true
          elseif hub_sel == 5 then
            if stats.currency == "BEANS" then
              if stats.beans < 5000 then
                stats.beans = stats.beans + 10000
                save_stats()
                show_toast("成功领取 10,000 救济欢乐豆！", 1600)
              else
                show_toast("欢乐豆充足 (<5,000 豆时可免费领)", 1600)
              end
            else
              poll_money_bridge()
              if stats.bank_tab > 0 and bridge.wallet > 0 then
                local pay = math.min(bridge.wallet, stats.bank_tab)
                send_bridge_tx(0, -pay)
                bridge.wallet  = math.max(0, bridge.wallet - pay)
                stats.bank_tab = stats.bank_tab - pay
                save_stats()
                show_toast("已用随身现金结清银行授信 $" .. fmt_commas(pay), 1800)
              else
                show_toast("钱包 $" .. fmt_commas(bridge.wallet) .. " · 银行总计 $" .. fmt_commas(get_raw_bank_total()), 1800)
              end
            end
            dirty = true
          elseif hub_sel == 6 then
            chosen = false
            pcall(vh.emit, "custom_phone_app_closed", { app = "poker" })
          end
        elseif go_b then
          chosen = false
          pcall(vh.emit, "custom_phone_app_closed", { app = "poker" })
        end

      -- 2. 斗地主叫分交互
      elseif app_view == "DDZ_BID" then
        if g.turn == 1 then
          if go_left then
            for _ = 1, 4 do
              g.bid_cursor = (g.bid_cursor - 2) % 4 + 1
              local sc = g.bid_cursor - 1
              if sc == 0 or sc > g.high_bid then break end
            end
            dirty = true
          elseif go_right then
            for _ = 1, 4 do
              g.bid_cursor = (g.bid_cursor % 4) + 1
              local sc = g.bid_cursor - 1
              if sc == 0 or sc > g.high_bid then break end
            end
            dirty = true
          elseif go_a then
            local sc = g.bid_cursor - 1
            if sc == 0 or sc > g.high_bid then ddz_apply_bid(1, sc); dirty = true end
          elseif go_b then
            app_view = "HUB"; g.ai_due_at = 0; dirty = true
          end
        elseif go_b then
          app_view = "HUB"; g.ai_due_at = 0; dirty = true
        end

      -- 3. 斗地主出牌交互
      elseif app_view == "DDZ_PLAY" then
        local n = #g.hands[1]
        if go_up then
          if g.turn == 1 then ddz_vertical_nav(true); dirty = true end
        elseif go_down then
          if g.turn == 1 then ddz_vertical_nav(false); dirty = true end
        elseif go_left then
          if g.focus_zone == "ACTION" and g.turn == 1 then g.act_cursor = (g.act_cursor - 2) % 4 + 1
          elseif n > 0 then g.hand_cursor = (g.hand_cursor - 2) % n + 1 end
          dirty = true
        elseif go_right then
          if g.focus_zone == "ACTION" and g.turn == 1 then g.act_cursor = (g.act_cursor % 4) + 1
          elseif n > 0 then g.hand_cursor = (g.hand_cursor % n) + 1 end
          dirty = true
        elseif go_a then
          if g.focus_zone == "HAND" or g.turn ~= 1 then
            local c = g.hands[1][g.hand_cursor]
            if c then
              if g.selected[c.id] then g.selected[c.id] = nil else g.selected[c.id] = true end
              dirty = true
            end
          elseif g.focus_zone == "ACTION" and g.turn == 1 then
            if g.act_cursor == 1 then ddz_trigger_pass()
            elseif g.act_cursor == 2 then ddz_trigger_hint()
            elseif g.act_cursor == 3 then ddz_trigger_play()
            elseif g.act_cursor == 4 then g.selected = {}; g.focus_zone = "HAND"
            end
            dirty = true
          end
        elseif go_b then
          local hs = false
          for _, c in ipairs(g.hands[1]) do if g.selected[c.id] then hs = true; break end end
          if hs then
            g.selected = {}; g.focus_zone = "HAND"; show_toast("已清空选牌", 900)
          else
            app_view = "HUB"; g.ai_due_at = 0
          end
          dirty = true
        end

      elseif app_view == "DDZ_RESULT" then
        if go_left or go_right then
          g.res_cursor = (g.res_cursor == 1) and 2 or 1
          dirty = true
        elseif go_a then
          if g.res_cursor == 1 then
            if not start_ddz_round() then app_view = "HUB" end
          else
            app_view = "HUB"
          end
          dirty = true
        elseif go_b then
          app_view = "HUB"; dirty = true
        end

      -- 4. 德州扑克下注与加注调额交互
      elseif app_view == "TX_PLAY" then
        local p1 = tx.players[1]
        if tx.turn == 1 and not p1.folded and not p1.allin then
          local to_call   = math.max(0, tx.cur_bet - p1.street_bet)
          local can_raise = (p1.stack > to_call)
          if go_left then
            tx.act_cursor = (tx.act_cursor - 2) % 4 + 1
            dirty = true
          elseif go_right then
            tx.act_cursor = (tx.act_cursor % 4) + 1
            dirty = true
          elseif (go_up or go_down) and tx.act_cursor == 3 and can_raise then
            -- 上下键丝滑调整加注额度（按 1 个大盲 BB 或半池档位步进）
            local step = math.max(tx.bb, math.floor(tx.pot / 4 / tx.sb) * tx.sb)
            tx.raise_to = tx.raise_to + (go_up and step or (-step))
            tx_sync_player_raise_bounds()
            dirty = true
          elseif go_a then
            if tx.act_cursor == 1 then
              if to_call == 0 then
                show_toast("当前可免费过牌，无需弃牌！(已为你过牌)", 1400)
                tx_apply_action(1, "CHECK", 0)
              else
                tx_apply_action(1, "FOLD", 0)
              end
            elseif tx.act_cursor == 2 then
              tx_apply_action(1, (to_call == 0) and "CHECK" or "CALL", 0)
            elseif tx.act_cursor == 3 then
              if can_raise then
                tx_sync_player_raise_bounds()
                tx_apply_action(1, "RAISE", tx.raise_to)
              else
                tx_apply_action(1, "ALLIN", 0)
              end
            elseif tx.act_cursor == 4 then
              tx_apply_action(1, "ALLIN", 0)
            end
            dirty = true
          elseif go_b then
            -- 如果本手已投入筹码且尚未摊牌，退回大厅前按弃牌结算已投筹码，防止刷盘作弊
            if p1.contrib > 0 and not p1.folded then
              apply_account_settlement(-p1.contrib, "罪城德州扑克(中途离桌)")
            end
            tx.ai_due_at = 0; tx.runout_due_at = 0
            app_view = "HUB"
            dirty = true
          end
        elseif go_b then
          if p1.contrib > 0 and not p1.folded then
            apply_account_settlement(-p1.contrib, "罪城德州扑克(中途离桌)")
          end
          tx.ai_due_at = 0; tx.runout_due_at = 0
          app_view = "HUB"
          dirty = true
        end

      elseif app_view == "TX_SHOWDOWN" then
        if go_left or go_right then
          tx.res_cursor = (tx.res_cursor == 1) and 2 or 1
          dirty = true
        elseif go_a then
          if tx.res_cursor == 1 then
            if not start_texas_hand(true) then app_view = "HUB" end
          else
            app_view = "HUB"
          end
          dirty = true
        elseif go_b then
          app_view = "HUB"; dirty = true
        end
      end
    end

    prev_pad.up    = p_up
    prev_pad.down  = p_down
    prev_pad.left  = p_left
    prev_pad.right = p_right
    prev_pad.a     = p_a
    prev_pad.b     = p_b
  else
    prev_pad.up, prev_pad.down, prev_pad.left, prev_pad.right, prev_pad.a, prev_pad.b = false, false, false, false, false, false
  end

  if dirty and chosen then
    redraw_screen()
  end

  if not phone_open then
    chosen = false
    other_app_open = false
  end

  -- 桌面三图标与选中名称胶囊统一由 netease-phone 管理，本脚本只在打开扑克界面时接管屏幕！
  local want = (phone_open and chosen) and screen_layer or nil
  if want ~= up then
    if want then
      vh.phone.show(want)
    elseif up ~= nil and not phone_open then
      vh.phone.hide()
    end
    up = want
  end
end)

vh.log("扑克 (经典斗地主 + 无限注德州扑克 二合一手机 App) 已加载")
