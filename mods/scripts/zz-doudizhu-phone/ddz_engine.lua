-- 欢乐斗地主 核心规则与智能出牌引擎 (ViceHook 0.36.0+)
-- 支持完整国标斗地主牌型：单张、对子、三不带、三带一、三带一对、顺子、连对、飞机不带、飞机带单、飞机带对、四带二单、四带两对、炸弹、王炸

local M = {}

M.RANK_LABEL = {
  [3] = "3", [4] = "4", [5] = "5", [6] = "6", [7] = "7",
  [8] = "8", [9] = "9", [10] = "10", [11] = "J", [12] = "Q",
  [13] = "K", [14] = "A", [15] = "2", [16] = "王", [17] = "王",
}

M.SUIT_SYM = {
  [1] = "♠", -- 黑桃
  [2] = "♥", -- 红桃
  [3] = "♣", -- 梅花
  [4] = "♦", -- 方片
  [5] = "小", -- 小王
  [6] = "大", -- 大王
}

M.TYPE_NAME = {
  rocket         = "王炸",
  bomb           = "炸弹",
  single         = "单张",
  pair           = "对子",
  triple         = "三不带",
  triple_one     = "三带一",
  triple_pair    = "三带一对",
  straight       = "顺子",
  pair_straight  = "连对",
  plane          = "飞机",
  plane_single   = "飞机带单",
  plane_pair     = "飞机带对",
  four_two       = "四带二",
  four_two_pairs = "四带两对",
}

function M.is_red(card)
  return card.suit == 2 or card.suit == 4 or card.rank == 17
end

-- 生成并洗混 54 张标准扑克牌
function M.new_shuffled_deck(seed)
  if seed then math.randomseed(seed) end
  local deck = {}
  local id = 1
  for r = 3, 15 do
    for s = 1, 4 do
      deck[#deck + 1] = { id = id, rank = r, suit = s }
      id = id + 1
    end
  end
  deck[#deck + 1] = { id = 53, rank = 16, suit = 5 } -- 小王
  deck[#deck + 1] = { id = 54, rank = 17, suit = 6 } -- 大王

  for i = #deck, 2, -1 do
    local j = math.random(1, i)
    deck[i], deck[j] = deck[j], deck[i]
  end
  return deck
end

-- 手牌从大到小排序（符合斗地主经典左边大牌、右边小牌习惯）
function M.sort_hand(cards)
  table.sort(cards, function(a, b)
    if a.rank ~= b.rank then return a.rank > b.rank end
    return a.suit < b.suit
  end)
end

-- 出牌展示排序：主牌型在前（四张/三张/对子），带牌在后，同组从大到小或顺子从小到大
function M.sort_played_cards(cards, info)
  local copy = {}
  for i = 1, #cards do copy[i] = cards[i] end
  local counts = {}
  for _, c in ipairs(copy) do
    counts[c.rank] = (counts[c.rank] or 0) + 1
  end
  local asc = info and (info.type == "straight" or info.type == "pair_straight"
    or info.type == "plane" or info.type == "plane_single" or info.type == "plane_pair")
  table.sort(copy, function(a, b)
    local ca, cb = counts[a.rank], counts[b.rank]
    if ca ~= cb then return ca > cb end
    if a.rank ~= b.rank then
      if asc then return a.rank < b.rank else return a.rank > b.rank end
    end
    return a.suit < b.suit
  end)
  return copy
end

local function is_consecutive(arr)
  for i = 2, #arr do
    if arr[i] ~= arr[i - 1] + 1 then return false end
  end
  return true
end

-- 统计手牌点数分布
local function count_ranks(cards)
  local cnt = {}
  local distinct = {}
  for _, c in ipairs(cards) do
    if not cnt[c.rank] then
      cnt[c.rank] = 0
      distinct[#distinct + 1] = c.rank
    end
    cnt[c.rank] = cnt[c.rank] + 1
  end
  table.sort(distinct)
  return cnt, distinct
end

-- 核心牌型识别器：传入牌数组，返回 { type=..., main=..., len=..., bomb=... } 或 nil
function M.classify(cards)
  local n = cards and #cards or 0
  if n == 0 then return nil end

  local cnt, distinct = count_ranks(cards)
  local u = #distinct

  if n == 1 then
    return { type = "single", main = cards[1].rank, len = 1 }
  end

  if n == 2 then
    if cnt[16] == 1 and cnt[17] == 1 then
      return { type = "rocket", main = 17, len = 2, is_bomb = true }
    end
    if u == 1 then
      return { type = "pair", main = distinct[1], len = 2 }
    end
    return nil
  end

  if n == 3 then
    if u == 1 then
      return { type = "triple", main = distinct[1], len = 3 }
    end
    return nil
  end

  if n == 4 then
    if u == 1 then
      return { type = "bomb", main = distinct[1], len = 4, is_bomb = true }
    end
    for _, r in ipairs(distinct) do
      if cnt[r] == 3 then
        return { type = "triple_one", main = r, len = 4 }
      end
    end
    return nil
  end

  if n == 5 then
    local r3, r2 = nil, nil
    for _, r in ipairs(distinct) do
      if cnt[r] == 3 then r3 = r elseif cnt[r] == 2 then r2 = r end
    end
    if r3 and r2 then
      return { type = "triple_pair", main = r3, len = 5 }
    end
  end

  -- 顺子 (5..12 张单牌连续，最高到 A=14，不含 2 和大小王)
  if n >= 5 and u == n and distinct[u] <= 14 and is_consecutive(distinct) then
    return { type = "straight", main = distinct[u], len = n, chain = n }
  end

  -- 连对 (3对及以上，即 6..20 张偶数，最高到 A=14)
  if n >= 6 and n % 2 == 0 and u == n / 2 and distinct[u] <= 14 and is_consecutive(distinct) then
    local all_pairs = true
    for _, r in ipairs(distinct) do
      if cnt[r] ~= 2 then all_pairs = false; break end
    end
    if all_pairs then
      return { type = "pair_straight", main = distinct[u], len = n, chain = u }
    end
  end

  -- 四带二单 (6 张) / 四带两对 (8 张)
  if n == 6 then
    for _, r in ipairs(distinct) do
      if cnt[r] == 4 then
        return { type = "four_two", main = r, len = 6 }
      end
    end
  elseif n == 8 then
    local r4 = nil
    local pair_cnt = 0
    for _, r in ipairs(distinct) do
      if cnt[r] == 4 then
        if not r4 or r > r4 then
          if r4 then pair_cnt = pair_cnt + 2 end
          r4 = r
        else
          pair_cnt = pair_cnt + 2
        end
      elseif cnt[r] == 2 then
        pair_cnt = pair_cnt + 1
      end
    end
    if r4 and pair_cnt == 2 then
      -- 注意：如果两个四张（如 33334444），优先判断是否也是飞机带单(4+4=8张)？333+444带3,4共8张，飞机带单或四带两对皆合法，取四带两对即可
      return { type = "four_two_pairs", main = r4, len = 8 }
    end
  end

  -- 飞机系列（连续 2 个或以上的三张，点数 <= 14）
  local triples = {}
  for _, r in ipairs(distinct) do
    if r <= 14 and cnt[r] >= 3 then
      triples[#triples + 1] = r
    end
  end

  if #triples >= 2 then
    -- 枚举所有长度 k >= 2 的连续三张子串（从大到小优先匹配）
    for k = #triples, 2, -1 do
      if n == 3 * k or n == 4 * k or n == 5 * k then
        for start_i = #triples - k + 1, 1, -1 do
          local sub = {}
          for j = 0, k - 1 do sub[#sub + 1] = triples[start_i + j] end
          if is_consecutive(sub) then
            if n == 3 * k then
              return { type = "plane", main = sub[k], len = n, chain = k }
            elseif n == 4 * k then
              -- 飞机带 k 张单牌（防止带出一对王炸的极端情况也属于单牌合法）
              return { type = "plane_single", main = sub[k], len = n, chain = k }
            elseif n == 5 * k then
              -- 检查剩余 2*k 张牌是否恰好能凑成 k 对
              local used = {}
              for _, tr in ipairs(sub) do used[tr] = 3 end
              local rem_pairs = 0
              local ok_pairs = true
              for _, r in ipairs(distinct) do
                local left = cnt[r] - (used[r] or 0)
                if left > 0 then
                  if left % 2 == 0 then
                    rem_pairs = rem_pairs + (left / 2)
                  else
                    ok_pairs = false
                    break
                  end
                end
              end
              if ok_pairs and rem_pairs == k then
                return { type = "plane_pair", main = sub[k], len = n, chain = k }
              end
            end
          end
        end
      end
    end
  end

  return nil
end

-- 判断 cand 牌型能否管上 target 牌型
function M.can_beat(cand, target)
  if not cand then return false end
  if not target then return true end
  if cand.type == "rocket" then return true end
  if target.type == "rocket" then return false end
  if cand.type == "bomb" then
    if target.type ~= "bomb" then return true end
    return cand.main > target.main
  end
  if target.type == "bomb" then return false end
  if cand.type ~= target.type or cand.len ~= target.len then return false end
  if cand.chain ~= target.chain then return false end
  return cand.main > target.main
end

-- 按点数分组手牌：by_rank[r] = { card1, card2, ... }
local function group_by_rank(hand)
  local by_rank = {}
  local ranks = {}
  for _, c in ipairs(hand) do
    if not by_rank[c.rank] then
      by_rank[c.rank] = {}
      ranks[#ranks + 1] = c.rank
    end
    local g = by_rank[c.rank]
    g[#g + 1] = c
  end
  table.sort(ranks) -- 从小到大 3 -> 17
  return by_rank, ranks
end

local function pick_n(list, n, out)
  out = out or {}
  for i = 1, n do out[#out + 1] = list[i] end
  return out
end

-- 从手牌中挑出 k 张最小的附带单牌（尽量不拆炸弹、三张、对子和王）
local function pick_kickers_single(by_rank, ranks, exclude_map, k)
  local picked = {}
  -- 优先级：单张非王 -> 对子拆单 -> 三张拆单 -> 单王(非双王) -> 其它
  local has_rocket = (by_rank[16] and #by_rank[16] == 1 and by_rank[17] and #by_rank[17] == 1)
  local passes = {
    function(r, left) return left == 1 and r <= 15 end,
    function(r, left) return left == 1 and not has_rocket end,
    function(r, left) return left == 2 and r <= 14 end,
    function(r, left) return left == 3 and r <= 14 end,
    function(r, left) return left >= 1 and left < 4 end,
  }
  local used_cnt = {}
  for r, v in pairs(exclude_map) do used_cnt[r] = v end

  for _, pred in ipairs(passes) do
    for _, r in ipairs(ranks) do
      if #picked >= k then return picked end
      local total = #by_rank[r]
      local u = used_cnt[r] or 0
      local left = total - u
      if left > 0 and pred(r, left) then
        picked[#picked + 1] = by_rank[r][u + 1]
        used_cnt[r] = u + 1
      end
    end
  end
  return (#picked == k) and picked or nil
end

-- 从手牌中挑出 k 对最小的附带对子（尽量不拆炸弹和三张）
local function pick_kickers_pair(by_rank, ranks, exclude_map, k)
  local picked = {}
  local used_cnt = {}
  for r, v in pairs(exclude_map) do used_cnt[r] = v end

  local passes = {
    function(r, left) return left == 2 and r <= 14 end,
    function(r, left) return left == 2 end,
    function(r, left) return left == 3 and r <= 14 end,
    function(r, left) return left == 3 end,
  }
  for _, pred in ipairs(passes) do
    for _, r in ipairs(ranks) do
      if #picked >= 2 * k then return picked end
      local total = #by_rank[r]
      local u = used_cnt[r] or 0
      local left = total - u
      if left >= 2 and pred(r, left) then
        picked[#picked + 1] = by_rank[r][u + 1]
        picked[#picked + 1] = by_rank[r][u + 2]
        used_cnt[r] = u + 2
      end
    end
  end
  return (#picked == 2 * k) and picked or nil
end

-- 生成所有能够管住 target 的候选出牌列表（从小到大排列，第一项即为最优提示）
function M.find_beating_moves(hand, target)
  local moves = {}
  if not hand or #hand == 0 then return moves end
  local by_rank, ranks = group_by_rank(hand)
  local has_rocket = (by_rank[16] and #by_rank[16] == 1 and by_rank[17] and #by_rank[17] == 1)

  -- 如果 target 为空，代表自由首出：生成合理的先手候选（供“提示”按钮与 AI 使用）
  if not target then
    return M.find_opening_moves(hand)
  end

  if target.type == "rocket" then return moves end

  local ttype = target.type
  local tmain = target.main

  local function add_move(cards, info)
    moves[#moves + 1] = { cards = cards, info = info }
  end

  if ttype == "single" then
    -- 先不拆对子/三张/炸弹/双王，再拆对子/三张
    local tiers = {
      function(r, cnt) return cnt == 1 and not (has_rocket and r >= 16) end,
      function(r, cnt) return cnt == 2 end,
      function(r, cnt) return cnt == 3 end,
      function(r, cnt) return cnt == 1 end,
    }
    local added_rank = {}
    for _, pred in ipairs(tiers) do
      for _, r in ipairs(ranks) do
        local cnt = #by_rank[r]
        if r > tmain and not added_rank[r] and cnt < 4 and pred(r, cnt) then
          added_rank[r] = true
          add_move({ by_rank[r][1] }, { type = "single", main = r, len = 1 })
        end
      end
    end

  elseif ttype == "pair" then
    local tiers = {
      function(_, cnt) return cnt == 2 end,
      function(_, cnt) return cnt == 3 end,
    }
    for _, pred in ipairs(tiers) do
      for _, r in ipairs(ranks) do
        local cnt = #by_rank[r]
        if r > tmain and cnt >= 2 and cnt < 4 and pred(r, cnt) then
          add_move({ by_rank[r][1], by_rank[r][2] }, { type = "pair", main = r, len = 2 })
        end
      end
    end

  elseif ttype == "triple" then
    for _, r in ipairs(ranks) do
      if r > tmain and #by_rank[r] == 3 then
        add_move(pick_n(by_rank[r], 3), { type = "triple", main = r, len = 3 })
      end
    end

  elseif ttype == "triple_one" then
    for _, r in ipairs(ranks) do
      if r > tmain and #by_rank[r] == 3 then
        local ks = pick_kickers_single(by_rank, ranks, { [r] = 3 }, 1)
        if ks then
          local cs = pick_n(by_rank[r], 3)
          cs[#cs + 1] = ks[1]
          add_move(cs, { type = "triple_one", main = r, len = 4 })
        end
      end
    end

  elseif ttype == "triple_pair" then
    for _, r in ipairs(ranks) do
      if r > tmain and #by_rank[r] == 3 then
        local kp = pick_kickers_pair(by_rank, ranks, { [r] = 3 }, 1)
        if kp then
          local cs = pick_n(by_rank[r], 3)
          cs[#cs + 1] = kp[1]
          cs[#cs + 1] = kp[2]
          add_move(cs, { type = "triple_pair", main = r, len = 5 })
        end
      end
    end

  elseif ttype == "straight" then
    local k = target.len
    for high = tmain + 1, 14 do
      local low = high - k + 1
      if low >= 3 then
        local ok = true
        for r = low, high do
          if not by_rank[r] or #by_rank[r] == 0 or #by_rank[r] == 4 then
            ok = false; break
          end
        end
        if ok then
          local cs = {}
          for r = low, high do cs[#cs + 1] = by_rank[r][1] end
          add_move(cs, { type = "straight", main = high, len = k, chain = k })
        end
      end
    end

  elseif ttype == "pair_straight" then
    local k = target.chain
    for high = tmain + 1, 14 do
      local low = high - k + 1
      if low >= 3 then
        local ok = true
        for r = low, high do
          if not by_rank[r] or #by_rank[r] < 2 or #by_rank[r] == 4 then
            ok = false; break
          end
        end
        if ok then
          local cs = {}
          for r = low, high do
            cs[#cs + 1] = by_rank[r][1]
            cs[#cs + 1] = by_rank[r][2]
          end
          add_move(cs, { type = "pair_straight", main = high, len = 2 * k, chain = k })
        end
      end
    end

  elseif ttype == "plane" or ttype == "plane_single" or ttype == "plane_pair" then
    local k = target.chain
    for high = tmain + 1, 14 do
      local low = high - k + 1
      if low >= 3 then
        local ok = true
        local ex = {}
        for r = low, high do
          if not by_rank[r] or #by_rank[r] < 3 or #by_rank[r] == 4 then
            ok = false; break
          end
          ex[r] = 3
        end
        if ok then
          local cs = {}
          for r = low, high do pick_n(by_rank[r], 3, cs) end
          if ttype == "plane" then
            add_move(cs, { type = "plane", main = high, len = 3 * k, chain = k })
          elseif ttype == "plane_single" then
            local ks = pick_kickers_single(by_rank, ranks, ex, k)
            if ks then
              for _, kc in ipairs(ks) do cs[#cs + 1] = kc end
              add_move(cs, { type = "plane_single", main = high, len = 4 * k, chain = k })
            end
          elseif ttype == "plane_pair" then
            local kp = pick_kickers_pair(by_rank, ranks, ex, k)
            if kp then
              for _, kc in ipairs(kp) do cs[#cs + 1] = kc end
              add_move(cs, { type = "plane_pair", main = high, len = 5 * k, chain = k })
            end
          end
        end
      end
    end

  elseif ttype == "four_two" then
    for _, r in ipairs(ranks) do
      if r > tmain and #by_rank[r] == 4 then
        local ks = pick_kickers_single(by_rank, ranks, { [r] = 4 }, 2)
        if ks then
          local cs = pick_n(by_rank[r], 4)
          cs[#cs + 1] = ks[1]; cs[#cs + 1] = ks[2]
          add_move(cs, { type = "four_two", main = r, len = 6 })
        end
      end
    end

  elseif ttype == "four_two_pairs" then
    for _, r in ipairs(ranks) do
      if r > tmain and #by_rank[r] == 4 then
        local kp = pick_kickers_pair(by_rank, ranks, { [r] = 4 }, 2)
        if kp then
          local cs = pick_n(by_rank[r], 4)
          for _, kc in ipairs(kp) do cs[#cs + 1] = kc end
          add_move(cs, { type = "four_two_pairs", main = r, len = 8 })
        end
      end
    end
  end

  -- 追加炸弹与王炸
  for _, r in ipairs(ranks) do
    if #by_rank[r] == 4 then
      if ttype ~= "bomb" or r > tmain then
        add_move(pick_n(by_rank[r], 4), { type = "bomb", main = r, len = 4, is_bomb = true })
      end
    end
  end
  if has_rocket then
    add_move({ by_rank[17][1], by_rank[16][1] }, { type = "rocket", main = 17, len = 2, is_bomb = true })
  end

  return moves
end

-- 自由首出时的智能拆牌候选（一手出完 > 飞机 > 顺子/连对 > 三带一/对 > 小对子/小单张 > 炸弹）
function M.find_opening_moves(hand)
  local moves = {}
  if not hand or #hand == 0 then return moves end

  -- 1. 如果整手牌本身就是合法牌型，直接一手走完！
  local all_info = M.classify(hand)
  if all_info then
    local cp = {}
    for i = 1, #hand do cp[i] = hand[i] end
    moves[#moves + 1] = { cards = cp, info = all_info }
    return moves
  end

  local by_rank, ranks = group_by_rank(hand)
  local has_rocket = (by_rank[16] and #by_rank[16] == 1 and by_rank[17] and #by_rank[17] == 1)

  -- 2. 飞机带单 / 带对 / 不带 (点数 <= 13 优先先出)
  for k = 3, 2, -1 do
    for low = 3, 14 - k + 1 do
      local high = low + k - 1
      local ok = true
      local ex = {}
      for r = low, high do
        if not by_rank[r] or #by_rank[r] ~= 3 then ok = false; break end
        ex[r] = 3
      end
      if ok then
        local base = {}
        for r = low, high do pick_n(by_rank[r], 3, base) end
        local kp = pick_kickers_pair(by_rank, ranks, ex, k)
        if kp then
          local cs = {}; for _, c in ipairs(base) do cs[#cs + 1] = c end
          for _, c in ipairs(kp) do cs[#cs + 1] = c end
          moves[#moves + 1] = { cards = cs, info = { type = "plane_pair", main = high, len = 5 * k, chain = k } }
        end
        local ks = pick_kickers_single(by_rank, ranks, ex, k)
        if ks then
          local cs = {}; for _, c in ipairs(base) do cs[#cs + 1] = c end
          for _, c in ipairs(ks) do cs[#cs + 1] = c end
          moves[#moves + 1] = { cards = cs, info = { type = "plane_single", main = high, len = 4 * k, chain = k } }
        end
        moves[#moves + 1] = { cards = base, info = { type = "plane", main = high, len = 3 * k, chain = k } }
      end
    end
  end

  -- 3. 连对 (3 对及以上，不含炸弹)
  for low = 3, 12 do
    local r = low
    while r <= 14 and by_rank[r] and (#by_rank[r] == 2 or #by_rank[r] == 3) do
      r = r + 1
    end
    local k = r - low
    if k >= 3 then
      local cs = {}
      for x = low, r - 1 do
        cs[#cs + 1] = by_rank[x][1]
        cs[#cs + 1] = by_rank[x][2]
      end
      moves[#moves + 1] = { cards = cs, info = { type = "pair_straight", main = r - 1, len = 2 * k, chain = k } }
    end
  end

  -- 4. 顺子 (5 张及以上，尽量串联单张/对子，不拆炸弹和 2)
  for low = 3, 10 do
    local r = low
    local single_gain = 0
    while r <= 14 and by_rank[r] and #by_rank[r] >= 1 and #by_rank[r] < 4 do
      if #by_rank[r] == 1 then single_gain = single_gain + 1 end
      r = r + 1
    end
    local k = r - low
    if k >= 5 and single_gain >= 3 then
      local cs = {}
      for x = low, r - 1 do cs[#cs + 1] = by_rank[x][1] end
      moves[#moves + 1] = { cards = cs, info = { type = "straight", main = r - 1, len = k, chain = k } }
    end
  end

  -- 5. 三带一对 / 三带一 / 三不带 (从小到大，保留 AAA/222 到关键时刻，除非只剩很少牌)
  for _, r in ipairs(ranks) do
    if #by_rank[r] == 3 and (r <= 13 or #hand <= 7) then
      local kp = pick_kickers_pair(by_rank, ranks, { [r] = 3 }, 1)
      if kp and kp[1].rank <= 13 then
        local cs = pick_n(by_rank[r], 3)
        cs[#cs + 1] = kp[1]; cs[#cs + 1] = kp[2]
        moves[#moves + 1] = { cards = cs, info = { type = "triple_pair", main = r, len = 5 } }
      end
      local ks = pick_kickers_single(by_rank, ranks, { [r] = 3 }, 1)
      if ks and ks[1].rank <= 14 then
        local cs = pick_n(by_rank[r], 3)
        cs[#cs + 1] = ks[1]
        moves[#moves + 1] = { cards = cs, info = { type = "triple_one", main = r, len = 4 } }
      end
      moves[#moves + 1] = { cards = pick_n(by_rank[r], 3), info = { type = "triple", main = r, len = 3 } }
    end
  end

  -- 6. 小单张与小对子交替按点数从小到大排布
  local small_units = {}
  for _, r in ipairs(ranks) do
    local cnt = #by_rank[r]
    if cnt == 1 and not (has_rocket and r >= 16) then
      small_units[#small_units + 1] = { rank = r, move = { cards = { by_rank[r][1] }, info = { type = "single", main = r, len = 1 } } }
    elseif cnt == 2 then
      small_units[#small_units + 1] = { rank = r, move = { cards = { by_rank[r][1], by_rank[r][2] }, info = { type = "pair", main = r, len = 2 } } }
    end
  end
  table.sort(small_units, function(a, b) return a.rank < b.rank end)
  for _, u in ipairs(small_units) do
    moves[#moves + 1] = u.move
  end

  -- 7. 兜底：大三张、炸弹、王炸
  for _, r in ipairs(ranks) do
    if #by_rank[r] == 3 then
      moves[#moves + 1] = { cards = pick_n(by_rank[r], 3), info = { type = "triple", main = r, len = 3 } }
    end
  end
  for _, r in ipairs(ranks) do
    if #by_rank[r] == 4 then
      moves[#moves + 1] = { cards = pick_n(by_rank[r], 4), info = { type = "bomb", main = r, len = 4, is_bomb = true } }
    end
  end
  if has_rocket then
    moves[#moves + 1] = { cards = { by_rank[17][1], by_rank[16][1] }, info = { type = "rocket", main = 17, len = 2, is_bomb = true } }
  end
  if #moves == 0 then
    moves[#moves + 1] = { cards = { hand[#hand] }, info = { type = "single", main = hand[#hand].rank, len = 1 } }
  end

  return moves
end

-- 评估手牌叫分强度 -> 返回 0 (不叫), 1, 2, 3
function M.eval_bid(hand, current_high)
  local by_rank, ranks = group_by_rank(hand)
  local score = 0
  if by_rank[17] then score = score + 4 end
  if by_rank[16] then score = score + 3 end
  if by_rank[15] then score = score + (#by_rank[15] * 2) end
  if by_rank[14] then score = score + (#by_rank[14] * 1) end
  for _, r in ipairs(ranks) do
    if #by_rank[r] == 4 then score = score + 5 end
  end
  local want = 0
  if score >= 11 then want = 3
  elseif score >= 8 then want = 2
  elseif score >= 5 then want = 1
  end
  if want > current_high then return want end
  return 0
end

-- 智能 AI 决策：seat (2=下家右电脑, 3=上家左电脑)
-- state: { hands, landlord, last_play, last_seat }
function M.ai_decide(seat, state)
  local hand = state.hands[seat]
  local is_landlord = (seat == state.landlord)
  local target = nil
  if state.last_play and state.last_seat ~= seat then
    target = state.last_play.info
  end

  -- 自由首出
  if not target then
    local enemy_min = 20
    for s = 1, 3 do
      if s ~= seat then
        local same_team = (not is_landlord) and (s ~= state.landlord)
        if not same_team then
          enemy_min = math.min(enemy_min, #state.hands[s])
        end
      end
    end
    local openings = M.find_opening_moves(hand)
    -- 如果对手只剩 1 张牌且我们首出单张，改出最大单张顶住，或者优先出非单张牌型！
    if enemy_min == 1 and #openings > 1 then
      for _, mv in ipairs(openings) do
        if mv.info.type ~= "single" and not mv.info.is_bomb then
          return mv
        end
      end
      -- 若全是单张，顶较大的单张
      for i = #openings, 1, -1 do
        if openings[i].info.type == "single" then
          return openings[i]
        end
      end
    end
    return openings[1]
  end

  -- 跟牌阶段
  local cands = M.find_beating_moves(hand, target)
  if #cands == 0 then return nil end -- 要不起

  -- 如果我能一手出完直接获胜，毫不犹豫直接出！
  for _, mv in ipairs(cands) do
    if #mv.cards == #hand then
      return mv
    end
  end

  local last_is_teammate = (not is_landlord) and (state.last_seat ~= state.landlord)
  local enemy_left = #state.hands[state.landlord]
  if is_landlord then
    enemy_left = math.min(#state.hands[1], #state.hands[seat == 2 and 3 or 2])
  end

  if last_is_teammate then
    -- 队友出的牌：
    local mate_left = #state.hands[state.last_seat]
    -- 队友快走完了（<= 3 张），或者队友出的已经够大了（>= Q 的单/对，或三带/顺子/炸弹），绝不压队友！
    if mate_left <= 3 then return nil end
    if target.is_bomb or target.len >= 3 or target.main >= 12 then
      return nil
    end
    -- 队友出了很小的过牌单张/对子（<= J），顺手帮队友接牌过一手非炸弹且不拆 2/王的牌
    for _, mv in ipairs(cands) do
      if not mv.info.is_bomb and mv.info.main <= 14 then
        return mv
      end
    end
    return nil
  else
    -- 对手（地主或农民敌人）出的牌：尽力管住！
    local best = cands[1]
    if best.info.is_bomb and not target.is_bomb then
      -- 是否交炸弹？当敌人只剩 <= 5 张牌，或者自己炸完只剩 <= 3 张（1 手能走完）时果断炸！否则忍一手留炸弹
      local remain = #hand - #best.cards
      if enemy_left <= 5 or remain <= 3 then
        return best
      end
      return nil
    end
    -- 如果敌人只剩 1 张牌且出单张或下家是单张敌人，顶大牌
    if enemy_left <= 2 and best.info.type == "single" then
      for i = #cands, 1, -1 do
        if not cands[i].info.is_bomb then
          return cands[i]
        end
      end
    end
    -- 普通情况：如果手牌还很多，敌人出的单张已经到 A，自己只有 2 或王，敌人还有 >= 8 张牌时偶尔忍一手留 2
    if best.info.main >= 15 and target.main == 14 and enemy_left >= 10 and #hand >= 10 and math.random() < 0.35 then
      return nil
    end
    return best
  end
end

return M
