-- 无限注德州扑克 (No-Limit Texas Hold'em) 核心比牌与智能博弈引擎 (ViceHook 0.36.0+)
-- 支持完整国际标准德州扑克规则：
--   · 52 张牌（2..A，四种花色），四人桌（露西娅 vs 杰森 / 卡尔 / 劳尔）
--   · 庄家按钮 (BTN)、小盲 (SB)、大盲 (BB) 自动顺时针轮转
--   · 翻牌前 (Pre-Flop) -> 翻牌 (Flop, 3张) -> 转牌 (Turn, 4张) -> 河牌 (River, 5张) -> 摊牌比大小 (Showdown)
--   · 精确 7 选 5 牌力评估器（皇家同花顺、同花顺、四条、葫芦、同花、顺子[含A2345]、三条、两对、一对、高牌，含全部踢脚牌精确比较）
--   · 完整主池 + 多级边池 (Main Pot & Side Pots) 与平分底池 (Split Pot) 结算
--   · 三种不同性格 AI（松凶型 / 紧凶型 / 诡诈偷池型），支持赔率计算、听牌半诈唬与价值下注

local T = {}

-- 德州点数定义：2..14 (14 = A)，与斗地主渲染器无缝兼容：只需映射 15->无，2->'2'
T.RANK_LABEL = {
  [2] = "2", [3] = "3", [4] = "4", [5] = "5", [6] = "6", [7] = "7",
  [8] = "8", [9] = "9", [10] = "10", [11] = "J", [12] = "Q",
  [13] = "K", [14] = "A",
}

T.SUIT_SYM = {
  [1] = "♠",
  [2] = "♥",
  [3] = "♣",
  [4] = "♦",
}

T.CAT_NAME = {
  [9] = "皇家同花顺",
  [8] = "同花顺",
  [7] = "四条 (金刚)",
  [6] = "葫芦 (满堂红)",
  [5] = "同花",
  [4] = "顺子",
  [3] = "三条",
  [2] = "两对",
  [1] = "一对",
  [0] = "高牌",
}

T.STREET_NAME = {
  PREFLOP  = "翻牌前",
  FLOP     = "翻牌圈",
  TURN     = "转牌圈",
  RIVER    = "河牌圈",
  SHOWDOWN = "摊牌结算",
}

function T.is_red(card)
  return card.suit == 2 or card.suit == 4
end

-- 生成并洗混 52 张德州扑克牌 (rank: 2..14, suit: 1..4)
function T.new_shuffled_deck(seed)
  if seed then math.randomseed(seed) end
  local deck = {}
  local id = 1
  for r = 2, 14 do
    for s = 1, 4 do
      deck[#deck + 1] = { id = id, rank = r, suit = s }
      id = id + 1
    end
  end
  for i = #deck, 2, -1 do
    local j = math.random(1, i)
    deck[i], deck[j] = deck[j], deck[i]
  end
  return deck
end

-- 编码 5 张牌比较分数：cat * 16^5 + r1*16^4 + r2*16^3 + r3*16^2 + r4*16 + r5
local function pack_score(cat, r1, r2, r3, r4, r5)
  return (((((cat * 16 + (r1 or 0)) * 16 + (r2 or 0)) * 16 + (r3 or 0)) * 16 + (r4 or 0)) * 16 + (r5 or 0))
end

-- 评估恰好 5 张牌的牌力分数与类别
function T.eval_5(c1, c2, c3, c4, c5)
  local cards = { c1, c2, c3, c4, c5 }
  table.sort(cards, function(a, b) return a.rank > b.rank end)

  local is_flush = (cards[1].suit == cards[2].suit)
    and (cards[2].suit == cards[3].suit)
    and (cards[3].suit == cards[4].suit)
    and (cards[4].suit == cards[5].suit)

  local r1, r2, r3, r4, r5 = cards[1].rank, cards[2].rank, cards[3].rank, cards[4].rank, cards[5].rank

  -- 判断顺子（含 A-5-4-3-2 最小顺子，即 14,5,4,3,2 -> 顺子高牌为 5）
  local is_straight = false
  local st_high = 0
  if r1 == r2 + 1 and r2 == r3 + 1 and r3 == r4 + 1 and r4 == r5 + 1 then
    is_straight = true
    st_high = r1
  elseif r1 == 14 and r2 == 5 and r3 == 4 and r4 == 3 and r5 == 2 then
    is_straight = true
    st_high = 5
  end

  if is_flush and is_straight then
    if st_high == 14 then
      return pack_score(9, 14, 0, 0, 0, 0), 9
    end
    return pack_score(8, st_high, 0, 0, 0, 0), 8
  end

  -- 统计点数频次并按 (频次降序, 点数降序) 排列
  local cnt = {}
  local uniq = {}
  for i = 1, 5 do
    local r = cards[i].rank
    if not cnt[r] then
      cnt[r] = 0
      uniq[#uniq + 1] = r
    end
    cnt[r] = cnt[r] + 1
  end
  table.sort(uniq, function(a, b)
    if cnt[a] ~= cnt[b] then return cnt[a] > cnt[b] end
    return a > b
  end)

  local u = #uniq
  local f1 = cnt[uniq[1]]
  local f2 = cnt[uniq[2]] or 0

  if f1 == 4 then
    -- 四条
    return pack_score(7, uniq[1], uniq[2], 0, 0, 0), 7
  elseif f1 == 3 and f2 == 2 then
    -- 葫芦
    return pack_score(6, uniq[1], uniq[2], 0, 0, 0), 6
  elseif is_flush then
    -- 同花
    return pack_score(5, r1, r2, r3, r4, r5), 5
  elseif is_straight then
    -- 顺子
    return pack_score(4, st_high, 0, 0, 0, 0), 4
  elseif f1 == 3 then
    -- 三条
    return pack_score(3, uniq[1], uniq[2], uniq[3], 0, 0), 3
  elseif f1 == 2 and f2 == 2 then
    -- 两对
    return pack_score(2, uniq[1], uniq[2], uniq[3], 0, 0), 2
  elseif f1 == 2 then
    -- 一对
    return pack_score(1, uniq[1], uniq[2], uniq[3], uniq[4], 0), 1
  else
    -- 高牌
    return pack_score(0, r1, r2, r3, r4, r5), 0
  end
end

-- 从 5..7 张牌（2张手牌 + 3~5张公共牌）中穷举 C(7,5)=21 种组合，找出最大 5 张成牌！
-- 返回: { score = ..., cat = ..., name = ..., best_ids = { [card_id]=true } }
function T.evaluate_best(cards)
  local n = #cards
  if n < 5 then
    -- 翻牌前 2 张底牌快速牌型名预览
    if n == 2 then
      local a, b = cards[1], cards[2]
      if a.rank == b.rank then
        return { score = a.rank, cat = 1, name = "口袋对 " .. T.RANK_LABEL[a.rank] .. T.RANK_LABEL[b.rank], best_ids = {} }
      else
        local hi = math.max(a.rank, b.rank)
        local lo = math.min(a.rank, b.rank)
        local suited = (a.suit == b.suit) and "同花" or "杂色"
        return { score = hi, cat = 0, name = T.RANK_LABEL[hi] .. T.RANK_LABEL[lo] .. " " .. suited, best_ids = {} }
      end
    end
    return { score = 0, cat = 0, name = "等待公共牌", best_ids = {} }
  end

  local best_score = -1
  local best_cat   = 0
  local best_five  = nil

  for i1 = 1, n - 4 do
    for i2 = i1 + 1, n - 3 do
      for i3 = i2 + 1, n - 2 do
        for i4 = i3 + 1, n - 1 do
          for i5 = i4 + 1, n do
            local sc, cat = T.eval_5(cards[i1], cards[i2], cards[i3], cards[i4], cards[i5])
            if sc > best_score then
              best_score = sc
              best_cat   = cat
              best_five  = { cards[i1], cards[i2], cards[i3], cards[i4], cards[i5] }
            end
          end
        end
      end
    end
  end

  local id_map = {}
  if best_five then
    for _, c in ipairs(best_five) do id_map[c.id] = true end
  end
  return {
    score    = best_score,
    cat      = best_cat,
    name     = T.CAT_NAME[best_cat] or "高牌",
    best_ids = id_map,
  }
end

-- 合并手牌与当前已翻开的公共牌进行实时牌力查询
function T.eval_seat_hand(hole, board)
  local all = {}
  for i = 1, #hole  do all[#all + 1] = hole[i]  end
  for i = 1, #board do all[#all + 1] = board[i] end
  return T.evaluate_best(all)
end

-- 计算完整主池 + 边池 (Side Pots) 并将底池精确分配给各池赢家（支持多人平分 Split Pot）
-- players[1..4]: { contrib = 总投入底池额, folded = bool, hole = {c1,c2} }
-- 返回: payouts = { [1]=won1, [2]=won2, [3]=won3, [4]=won4 }, evals = { [s]=eval_res }, best_winner = seat
function T.settle_pots(players, board)
  local payouts = { [1] = 0, [2] = 0, [3] = 0, [4] = 0 }
  local evals   = {}
  local active_cnt = 0
  local sole_survivor = 0

  for s = 1, #players do
    if not players[s].folded and #players[s].hole == 2 then
      active_cnt = active_cnt + 1
      sole_survivor = s
      if #board >= 5 then
        evals[s] = T.eval_seat_hand(players[s].hole, board)
      end
    end
  end

  -- 如果其他人都弃牌，唯一未弃牌者直接通吃全部底池（无需亮牌比大小）
  if active_cnt == 1 then
    local total = 0
    for s = 1, #players do total = total + (players[s].contrib or 0) end
    payouts[sole_survivor] = total
    return payouts, evals, sole_survivor, false
  end

  -- 提取所有不同的投入水位线构建主池与边池
  local levels_map = {}
  local levels = {}
  for s = 1, #players do
    local c = players[s].contrib or 0
    if c > 0 and not levels_map[c] then
      levels_map[c] = true
      levels[#levels + 1] = c
    end
  end
  table.sort(levels)

  local prev_lv = 0
  local top_winner = sole_survivor
  local top_score  = -1

  for _, lv in ipairs(levels) do
    local slice = lv - prev_lv
    if slice > 0 then
      local pot_amt = 0
      local contenders = {}
      for s = 1, #players do
        local c = players[s].contrib or 0
        if c > prev_lv then
          pot_amt = pot_amt + math.min(slice, c - prev_lv)
        end
        if c >= lv and not players[s].folded and evals[s] then
          contenders[#contenders + 1] = s
        end
      end

      if pot_amt > 0 then
        if #contenders == 0 then
          -- 极端兜底：如果高水位超额下注无人跟且本人弃牌，退回未弃牌最高分者
          for s = 1, #players do
            if not players[s].folded and evals[s] then contenders[#contenders + 1] = s end
          end
        end

        local max_sc = -1
        local winners = {}
        for _, s in ipairs(contenders) do
          local sc = evals[s].score
          if sc > max_sc then
            max_sc = sc
            winners = { s }
          elseif sc == max_sc then
            winners[#winners + 1] = s
          end
          if sc > top_score then
            top_score  = sc
            top_winner = s
          end
        end

        if #winners > 0 then
          local share = math.floor(pot_amt / #winners)
          local rem   = pot_amt - share * #winners
          for idx, w_seat in ipairs(winners) do
            payouts[w_seat] = payouts[w_seat] + share + ((idx == 1) and rem or 0)
          end
        end
      end
    end
    prev_lv = lv
  end

  return payouts, evals, top_winner, true
end

-- =========================================================
-- 智能德州扑克 AI 决策系统（翻牌前起手牌力表 + 翻牌后成牌/听牌赔率评估）
-- =========================================================

-- 评估翻牌前 2 张起手牌强度 (0.0 ~ 1.0)
local function eval_preflop_strength(c1, c2)
  local hi = math.max(c1.rank, c2.rank)
  local lo = math.min(c1.rank, c2.rank)
  local suited = (c1.suit == c2.suit)

  if hi == lo then
    -- 口袋对子: 22=0.52 .. AA=0.98
    return 0.50 + ((hi - 2) / 12) * 0.48
  end

  local base = (hi * 1.4 + lo * 0.85) / 31.9 -- ~0.18 .. 0.96
  if suited then base = base + 0.08 end
  local gap = hi - lo
  if gap == 1 then base = base + 0.05
  elseif gap == 2 then base = base + 0.02
  elseif gap >= 5 then base = base - 0.05
  end
  if hi == 14 and lo >= 10 then base = base + 0.12 end
  return math.max(0.08, math.min(0.95, base))
end

-- 检测翻牌/转牌阶段是否有同花听牌 (Flush Draw: 4张同花) 或两头顺子听牌 (OESD)
local function eval_draws(hole, board)
  if #board < 3 or #board >= 5 then return 0 end
  local all = {}
  local suit_cnt = { 0, 0, 0, 0 }
  local rank_map = {}
  for _, c in ipairs(hole)  do all[#all + 1] = c; suit_cnt[c.suit] = suit_cnt[c.suit] + 1; rank_map[c.rank] = true end
  for _, c in ipairs(board) do all[#all + 1] = c; suit_cnt[c.suit] = suit_cnt[c.suit] + 1; rank_map[c.rank] = true end
  if rank_map[14] then rank_map[1] = true end

  local bonus = 0
  for s = 1, 4 do
    if suit_cnt[s] == 4 then bonus = bonus + 0.18; break end
  end
  for start_r = 1, 10 do
    local hit = 0
    for d = 0, 4 do
      if rank_map[start_r + d] then hit = hit + 1 end
    end
    if hit == 4 then bonus = bonus + 0.13; break end
  end
  return bonus
end

-- 评估当前综合胜率信心度 (0.0 ~ 1.0)
local function estimate_strength(hole, board)
  if #board == 0 then
    return eval_preflop_strength(hole[1], hole[2])
  end
  local ev = T.eval_seat_hand(hole, board)
  local cat = ev.cat
  local str = 0.20
  if cat >= 7 then str = 0.99     -- 四条 / 同花顺 / 皇家同花顺
  elseif cat == 6 then str = 0.95 -- 葫芦
  elseif cat == 5 then str = 0.89 -- 同花
  elseif cat == 4 then str = 0.84 -- 顺子
  elseif cat == 3 then str = 0.76 -- 三条
  elseif cat == 2 then str = 0.68 -- 两对
  elseif cat == 1 then
    -- 一对：区分顶对/超对 vs 中小对 vs 公共牌面自带对子
    local board_max = 0
    local board_cnt = {}
    for _, c in ipairs(board) do
      if c.rank > board_max then board_max = c.rank end
      board_cnt[c.rank] = (board_cnt[c.rank] or 0) + 1
    end
    local pair_rank = math.floor(ev.score / (16 ^ 4)) % 16
    if board_cnt[pair_rank] and board_cnt[pair_rank] >= 2 then
      -- 只是公共牌面上的对子，手牌没中对
      local hi_hole = math.max(hole[1].rank, hole[2].rank)
      str = 0.24 + (hi_hole / 14) * 0.14
    elseif pair_rank >= board_max then
      str = 0.58 + (pair_rank / 14) * 0.10 -- 顶对或超对
    else
      str = 0.40 + (pair_rank / 14) * 0.10 -- 中对或底对
    end
  else
    local hi_hole = math.max(hole[1].rank, hole[2].rank)
    str = 0.16 + (hi_hole / 14) * 0.16
  end

  str = math.min(0.99, str + eval_draws(hole, board))
  return str
end

-- AI 座位性格参数：
--   seat 2 (杰森): 紧凶稳健型 (Tight-Aggressive)
--   seat 3 (卡尔): 松浪跟注型 (Loose-Passive / 喜欢看翻牌和诈唬)
--   seat 4 (劳尔): 赌场老狐狸 (高压榨价值 + 精准偷池)
local AI_STYLE = {
  [2] = { loose = 0.00, aggro = 0.06, bluff = 0.08 },
  [3] = { loose = 0.10, aggro = -0.02, bluff = 0.15 },
  [4] = { loose = 0.04, aggro = 0.11, bluff = 0.12 },
}

-- 返回 AI 动作：{ act = "FOLD" | "CHECK" | "CALL" | "RAISE" | "ALLIN", amount = 目标本轮总注额 }
function T.ai_decide(seat, state)
  local p       = state.players[seat]
  local sty     = AI_STYLE[seat] or AI_STYLE[2]
  local to_call = math.max(0, state.cur_bet - p.street_bet)
  local stack   = p.stack
  local pot     = math.max(state.bb, state.pot)
  local str     = estimate_strength(p.hole, state.board)
  local eff_str = str + sty.loose + (math.random() - 0.5) * 0.08

  -- 1. 无需跟注（可免费过牌 CHECK 或主动下注 BET）
  if to_call == 0 then
    local should_bet = (eff_str + sty.aggro >= 0.60) or (math.random() < sty.bluff and #state.board >= 3)
    if should_bet and stack > state.bb then
      -- 根据牌力选择 1/2 池、2/3 池或全下
      local frac = (eff_str >= 0.85) and 0.75 or 0.50
      local bet_add = math.max(state.min_raise, math.floor((pot * frac) / state.sb) * state.sb)
      if bet_add >= stack * 0.75 then
        return { act = "ALLIN", amount = p.street_bet + stack }
      end
      return { act = "RAISE", amount = p.street_bet + math.min(stack, bet_add) }
    end
    return { act = "CHECK", amount = p.street_bet }
  end

  -- 2. 面对别人下注或加注（计算底池赔率 Pot Odds）
  local call_amt = math.min(stack, to_call)
  local pot_odds = call_amt / (pot + call_amt)

  -- 翻牌前大盲/小盲面对平跟或小加注更愿意防守盲注
  local defend_bonus = (#state.board == 0 and call_amt <= state.bb * 2) and 0.14 or 0.0

  if eff_str + defend_bonus < pot_odds * 0.92 and call_amt > state.bb then
    local r_cap = (#state.board == 0) and 1 or 2
    if math.random() < (sty.bluff * 0.25) and state.raises_this_street < r_cap and call_amt <= pot * 0.4 and stack > call_amt * 3 then
      local r_to = state.cur_bet + math.max(state.min_raise, math.floor(pot * 0.6))
      return { act = "RAISE", amount = math.min(p.street_bet + stack, r_to) }
    end
    return { act = "FOLD", amount = p.street_bet }
  end

  -- 强牌价值加注 (RAISE / ALL-IN)：翻牌前若有对手已经加注过 1 次，非超强牌优先平跟进翻牌，避免无意义连环反加拖沓！
  local raise_cap = (#state.board == 0 and eff_str < 0.88) and 1 or 2
  if (eff_str + sty.aggro >= 0.78) and stack > to_call + state.min_raise and state.raises_this_street < raise_cap then
    local raise_extra = math.max(state.min_raise, math.floor((pot + to_call) * 0.65 / state.sb) * state.sb)
    local target_bet  = state.cur_bet + raise_extra
    if target_bet - p.street_bet >= stack * 0.72 or eff_str >= 0.94 and math.random() < 0.35 then
      return { act = "ALLIN", amount = p.street_bet + stack }
    end
    return { act = "RAISE", amount = math.min(p.street_bet + stack, target_bet) }
  end

  -- 跟注 (若跟注额已达自身剩余全部筹码则自动转为 ALL-IN 跟注)
  if to_call >= stack then
    if eff_str + defend_bonus >= pot_odds * 0.85 or stack <= state.bb * 2 then
      return { act = "ALLIN", amount = p.street_bet + stack }
    else
      return { act = "FOLD", amount = p.street_bet }
    end
  end

  return { act = "CALL", amount = p.street_bet + call_amt }
end

return T
