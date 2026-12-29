-- 哔哩哔哩 GTA VI 原生手机 App (ViceHook 0.36.0+ · vh.pixels 单纹理无限流 + 白粉统一底栏版)
-- 路径: F:\vodka\mods\scripts\z-bilibili-phone\main.lua

local APP   = vh.joaat("bilibili_tv_app")
local ICON  = 0x7F76BAFA77B67264
local TITLE = "哔哩哔哩"
local FPS   = 30

-- 官方哔哩哔哩经典白粉（日间）色板
local C_BG        = 0xF2F3F5FF -- 页面浅灰底色（衬托纯白卡片）
local C_SURFACE   = 0xFFFFFFFF -- 纯白顶栏 / 视频卡片 / 底部导航坞
local C_ELEVATED  = 0xF4F5F7FF -- 搜索胶囊 / 弹幕输入框浅灰底
local C_DIVIDER   = 0xE5E7EBFF -- 柔和细分割线
local C_TEXT      = 0x18191CFF -- 主标题深炭黑
local C_SUB       = 0x61666DFF -- 次要信息深灰字
local C_MUTED     = 0x9499A0FF -- 辅助提示浅灰字
local C_PINK      = 0xFB7299FF -- B 站品牌樱花粉
local C_PINK_DARK = 0xF25D8EFF -- B 站粉深色渐变
local C_PINK_SOFT = 0xFFEBF1FF -- 樱花粉柔光浅底

local saved_page = (vh.store and tonumber(vh.store.get("page", 1))) or 1
local saved_sel  = (vh.store and tonumber(vh.store.get("sel_feed", 1))) or 1
local saved_vol  = (vh.store and tonumber(vh.store.get("vol", 70))) or 70

local st = {
  mode        = "FEED", -- FEED | LOADING | PLAYING
  title       = "",
  up          = "",
  bvid        = "",
  views       = "",
  pos_sec     = 0,
  dur_sec     = 0,
  paused      = false,
  vol         = saved_vol,
  play_id     = 0,
  base_ms     = 0,
  max_frame   = 0,
  orient      = "L",    -- "L" = 横屏 (320x180), "P" = 竖屏 (216x384 原生圆角遮罩)
  anchor_ms   = 0,
  anchor_tick = 0,
  est_ms      = 0,
  status_msg  = "正在加载热门视频...",
  page        = saved_page,
  query       = "",     -- 当前搜索关键词（空字符串表示热门模式）
  feed        = {},
  sel_feed    = saved_sel, -- 1..6 为视频卡片，0 为顶部搜索框，-1 为右上角「回热门」按钮
  sel_ctrl    = 3,      -- 默认选中中间「暂停/播放」主控键
  stop_ack_ts = "",
  play_ack_ts = "",
  srch_ack_ts = "",
  page_target = nil,
}

local function save_ui_memory()
  if vh.store and st.query == "" then
    pcall(vh.store.set, "page", st.page)
    if st.sel_feed >= 1 then
      pcall(vh.store.set, "sel_feed", st.sel_feed)
    end
    pcall(vh.store.set, "vol", st.vol)
  elseif vh.store then
    pcall(vh.store.set, "vol", st.vol)
  end
end

-- 与首页五栏底栏完全统一风格的纯白底部播放导航坞（无厚重灰框，左右十字键丝滑切换，上下快捷调音量）
local DOCK_ITEMS = {
  { ic = "<",  lbl = "首页",  cmd = "stop",   arg = "" },
  { ic = "«",  lbl = "快退",  cmd = "seek",   arg = "-10" },
  { ic = "❚❚", lbl = "暂停",  cmd = "toggle", arg = "", center = true },
  { ic = "»",  lbl = "快进",  cmd = "seek",   arg = "10" },
  { ic = "-",  lbl = "音量-", cmd = "vol",    arg = "-10" },
  { ic = "+",  lbl = "音量+", cmd = "vol",    arg = "10" },
}

local function fmt_sec(s)
  s = math.max(0, math.floor(tonumber(s) or 0))
  return string.format("%d:%02d", math.floor(s / 60), s % 60)
end

local function clip_utf8(s, max_units)
  if not s then return "" end
  local out, units, i, n = {}, 0, 1, #s
  while i <= n do
    local b = s:byte(i)
    local len = (b < 0x80) and 1 or (b < 0xE0 and 2 or (b < 0xF0 and 3 or 4))
    local w = (len == 1) and 1 or 2
    if units + w > max_units then
      out[#out + 1] = "..."
      break
    end
    out[#out + 1] = s:sub(i, i + len - 1)
    units = units + w
    i = i + len
  end
  return table.concat(out)
end

local function split_utf8_2lines(s, max1, max2)
  if not s or s == "" then return "", "" end
  local l1, l2 = {}, {}
  local u1, u2, i, n = 0, 0, 1, #s
  local on_second = false
  while i <= n do
    local b = s:byte(i)
    local len = (b < 0x80) and 1 or (b < 0xE0 and 2 or (b < 0xF0 and 3 or 4))
    local w = (len == 1) and 1 or 2
    local ch = s:sub(i, i + len - 1)
    if not on_second then
      if u1 + w <= max1 then
        l1[#l1 + 1] = ch
        u1 = u1 + w
        i = i + len
      else
        on_second = true
      end
    else
      if u2 + w > max2 then
        l2[#l2 + 1] = ".."
        break
      end
      l2[#l2 + 1] = ch
      u2 = u2 + w
      i = i + len
    end
  end
  return table.concat(l1), table.concat(l2)
end

local function send_cmd(cmd, arg)
  local ts = tostring(vh.ticks())
  pcall(vh.write_file, "bcmd.txt", ts .. "|" .. cmd .. "|" .. (arg or ""))
  return ts
end

-- 8 槽位 GPU 动态纹理环形缓冲池（横屏 8 槽 + 竖屏 8 槽，总计最多 16 槽，既永不耗尽纹理池，又彻底消除 D3D12 单纹理多帧在途复用阻塞！）
local RING_SIZE = 8
local ring_tex_l = {}
local ring_tex_p = {}
local ring_slot_l = 0
local ring_slot_p = 0
local active_video_tex = nil
local loaded_frame_key = ""

local perf_ticks   = 0
local perf_uploads = 0
local perf_miss    = 0
local perf_last_t  = 0

local function abort_to_feed()
  st.stop_ack_ts = send_cmd("stop", "")
  st.play_ack_ts = ""
  st.mode = "FEED"
  st.paused = false
  st.pos_sec = 0
  active_video_tex = nil
  loaded_frame_key = ""
end

local cover_cache = {}
local function get_cover(fname)
  if not fname or fname == "" then return nil end
  if cover_cache[fname] then return cover_cache[fname] end
  local t = vh.texture(fname)
  if t then cover_cache[fname] = t end
  return t
end

local function poll_feed()
  local raw = vh.read_file("feed.txt")
  if not raw then return false end
  local list = {}
  for line in raw:gmatch("[^\r\n]+") do
    local p = {}
    for part in (line .. "|"):gmatch("([^|]*)|") do p[#p + 1] = part end
    if #p >= 8 and p[2] ~= "" then
      list[#list + 1] = {
        idx    = tonumber(p[1]) or (#list + 1),
        bvid   = p[2],
        cid    = p[3],
        title  = p[4],
        up     = p[5],
        views  = p[6],
        dur    = tonumber(p[7]) or 0,
        cover  = p[8],
        orient = (p[9] == "P") and "P" or "L",
      }
    end
  end
  local changed = (#list ~= #st.feed)
    or (list[1] and st.feed[1] and (st.feed[1].bvid ~= list[1].bvid or st.feed[1].cover ~= list[1].cover))
  if #list > 0 or st.query ~= "" then
    st.feed = list
    if changed and st.page_target and #st.feed > 0 then
      local base_sel = (st.sel_feed >= 1) and st.sel_feed or 1
      local row = math.min(2, math.floor((base_sel - 1) / 2))
      local want = row * 2 + st.page_target + 1
      st.sel_feed = math.max(1, math.min(#st.feed, want))
      st.page_target = nil
      save_ui_memory()
    elseif #st.feed > 0 and st.sel_feed > #st.feed then
      st.sel_feed = #st.feed
      save_ui_memory()
    elseif #st.feed == 0 and st.sel_feed >= 1 then
      st.sel_feed = 0
    end
    return changed
  end
  return false
end

local function poll_pstate(now)
  local raw = vh.read_file("pstate.txt")
  if not raw or #raw == 0 then return false end
  local p = {}
  for part in (raw .. "|"):gmatch("([^|]*)|") do p[#p + 1] = part end
  if #p < 13 then return false end

  local new_mode = p[1]
  local ack_ts   = p[14] or ""

  if st.stop_ack_ts ~= "" then
    if ack_ts == st.stop_ack_ts or new_mode == "FEED" then
      st.stop_ack_ts = ""
    else
      return false
    end
  end

  -- 点进视频瞬间忽略尚未收到 play 指令的旧 FEED 状态，彻底消除点进视频时的闪回首页现象
  if st.play_ack_ts ~= "" then
    if ack_ts == st.play_ack_ts then
      st.play_ack_ts = ""
    elseif new_mode == "FEED" then
      return false
    end
  end

  local changed = false
  local function upd(k, v)
    if st[k] ~= v then st[k] = v; changed = true end
  end

  local new_pos_ms  = tonumber(p[4]) or 0
  local new_paused  = (p[6] == "1")
  local new_play_id = tonumber(p[8]) or 0
  local new_base_ms = tonumber(p[9]) or 0
  local mode_or_id_changed = (new_mode ~= st.mode) or (new_play_id ~= st.play_id) or (new_paused ~= st.paused) or (new_base_ms ~= st.base_ms)

  upd("mode",       new_mode)
  upd("title",      p[2])
  upd("up",         p[3])
  upd("dur_sec",    tonumber(p[5]) or 0)
  upd("paused",     new_paused)
  upd("vol",        tonumber(p[7]) or 70)
  upd("play_id",    new_play_id)
  upd("base_ms",    new_base_ms)
  st.max_frame = tonumber(p[10]) or 0
  upd("orient",     (p[11] == "P") and "P" or "L")
  local prev_page = st.page
  local prev_vol  = st.vol
  upd("status_msg", p[12])
  upd("page",       tonumber(p[13]) or 1)
  if p[15] and p[15] ~= "" then upd("bvid",  p[15]) end
  if p[16] and p[16] ~= "" then upd("views", p[16]) end
  if st.srch_ack_ts ~= "" then
    if ack_ts == st.srch_ack_ts then
      st.srch_ack_ts = ""
      upd("query", p[17] or "")
    end
  else
    upd("query", p[17] or "")
  end
  if st.page ~= prev_page or st.vol ~= prev_vol then
    save_ui_memory()
  end

  if new_mode == "PLAYING" then
    -- 仅在切换状态/快进快退/真实偏差超过 420ms 时才校准锚点，避免轮询文件延迟(100~150ms)反复把画面往回拽导致掉帧卡顿
    if mode_or_id_changed or math.abs(new_pos_ms - st.est_ms) > 420 then
      st.anchor_ms   = new_pos_ms
      st.anchor_tick = now
      st.est_ms      = new_pos_ms
    end
    local sec = math.floor(new_pos_ms / 1000)
    if sec ~= st.pos_sec then
      st.pos_sec = sec
      changed = true
    end
  elseif new_mode == "FEED" then
    active_video_tex = nil
    loaded_frame_key = ""
    st.pos_sec = 0
  end

  return changed
end

local function step_synced_video_frame(now)
  if st.mode ~= "PLAYING" or st.play_id <= 0 then
    return false
  end
  perf_ticks = perf_ticks + 1
  local cur_ms = st.paused and st.anchor_ms or (st.anchor_ms + (now - st.anchor_tick))
  if st.dur_sec > 0 and cur_ms > st.dur_sec * 1000 then
    cur_ms = st.dur_sec * 1000
  end
  st.est_ms = cur_ms

  local sec = math.floor(cur_ms / 1000)
  local sec_changed = (sec ~= st.pos_sec)
  st.pos_sec = sec

  local idx = math.floor(((cur_ms - st.base_ms) * FPS) / 1000) + 1
  if idx < 1 then idx = 1 end

  local uploaded = false
  local fkey = tostring(st.play_id) .. "_" .. tostring(idx)
  if fkey ~= loaded_frame_key then
    local fname = string.format("bf_%d_%05d.raw", st.play_id, idx)
    local raw = vh.read_file(fname)
    local is_p = (st.orient == "P")
    local fw = is_p and 216 or 320
    local fh = is_p and 384 or 180
    local need = fw * fh * 4
    if raw and #raw == need then
      if is_p then
        ring_slot_p = (ring_slot_p % RING_SIZE) + 1
        local ok, res = pcall(vh.pixels, raw, fw, fh, ring_tex_p[ring_slot_p])
        if ok and res then
          ring_tex_p[ring_slot_p] = res
          active_video_tex = res
          loaded_frame_key = fkey
          perf_uploads = perf_uploads + 1
          uploaded = true
        end
      else
        ring_slot_l = (ring_slot_l % RING_SIZE) + 1
        local ok, res = pcall(vh.pixels, raw, fw, fh, ring_tex_l[ring_slot_l])
        if ok and res then
          ring_tex_l[ring_slot_l] = res
          active_video_tex = res
          loaded_frame_key = fkey
          perf_uploads = perf_uploads + 1
          uploaded = true
        end
      end
    else
      perf_miss = perf_miss + 1
    end
  end

  return uploaded or sec_changed
end

pcall(vh.phone_app_remove, vh.joaat("doudizhu_game_app"))
if not vh.phone_app_add(APP, ICON) then
  vh.log("Bilibili Phone: 无法添加手机图标")
  return
end
pcall(vh.emit, "phone_slots_reorder", { from = "bilibili" })

vh.on("phone_slots_reorder", function(_, ev)
  if ev and ev.from == "netease" then
    pcall(vh.phone_app_remove, APP)
    pcall(vh.phone_app_add, APP, ICON)
    vh.log("Bilibili Phone: 已按顺序重排至第 3 列")
    pcall(vh.emit, "phone_slots_reorder", { from = "bilibili" })
  end
end)
vh.phone.selected_app()

local function record(layer_id, draw)
  local id = vh.layer_begin(layer_id)
  draw()
  vh.layer_end()
  return id
end

local logo_tex    = vh.texture("bili_icon_v2.png")
if not logo_tex then vh.log("Bilibili Phone: bili_icon_v2.png 未找到") end
local netease_tex = vh.texture("netease_icon_v4.png")
local ddz_tex     = vh.texture("poker_icon_v1.png") or vh.texture("ddz_icon_v1.png")

local X_NCM, X_BILI, X_DDZ = 0.311, 0.517, 0.723
local TILE_Y, TILE_W, TILE_H = 0.683, 0.166, 0.089

local name_layer = record(nil, function()
  if netease_tex then vh.draw.image(netease_tex, X_NCM,  TILE_Y, TILE_W, TILE_H) end
  if logo_tex    then vh.draw.image(logo_tex,    X_BILI, TILE_Y, TILE_W, TILE_H) end
  if ddz_tex     then vh.draw.image(ddz_tex,     X_DDZ,  TILE_Y, TILE_W, TILE_H) end
  local w = 0.34
  vh.draw.gradient(0.5 - w / 2, 0.804, w, 0.056, 0x20232BD8, 0x20232BD8, false, 0.028)
  vh.draw.gradient(0.5 - w / 2, 0.804, w, 0.056, 0xFFFFFF30, 0xFFFFFF30, false, 0.028, 0.002)
  vh.draw.text(TITLE, 0.5, 0.818, 0.026, 0xF0F2F6FF, 1)
end)

-- 原版 B 站纯白一体式底部媒体导航坞（与首页五栏导航坞视觉完全一致，零厚重按钮框）
local function draw_player_bottom_dock()
  -- 纯白底栏 + 顶部细分割线
  vh.draw.gradient(0, 0.848, 1.0, 0.152, C_SURFACE, C_SURFACE, false)
  vh.draw.gradient(0, 0.848, 1.0, 0.0015, C_DIVIDER, C_DIVIDER, false)

  -- 贴合底栏顶缘的樱花粉细进度条 + 圆点播放头
  local ratio = (st.dur_sec > 0) and math.max(0, math.min(1, st.pos_sec / st.dur_sec)) or 0
  vh.draw.gradient(0, 0.846, 1.0, 0.005, 0xECEEF2FF, 0xECEEF2FF, false)
  if ratio > 0.005 then
    vh.draw.gradient(0, 0.846, ratio, 0.005, C_PINK, C_PINK_DARK, true)
  end
  local dot_x = math.max(0.01, math.min(0.974, ratio - 0.008))
  vh.draw.gradient(dot_x, 0.8435, 0.016, 0.009, C_PINK, C_PINK, false, 0.0045)

  -- 6 栏极简扁平图标坞（首页 / 快退 / [暂停·播放] / 快进 / 音量- / 音量+）
  for i, item in ipairs(DOCK_ITEMS) do
    local cx = 0.095 + (i - 1) * 0.162
    local is_sel = (i == st.sel_ctrl)
    local ic = item.ic
    local lbl = item.lbl
    if i == 3 then
      ic  = st.paused and "▶" or "❚❚"
      lbl = st.paused and "播放" or "暂停"
    end

    if item.center then
      -- 居中的 B 站标志性樱花粉圆角胶囊（对应首页底栏中间的 [+] 按钮）
      local bg1 = is_sel and C_PINK or C_PINK_SOFT
      local bg2 = is_sel and C_PINK_DARK or C_PINK_SOFT
      local fg  = is_sel and 0xFFFFFFFF or C_PINK
      vh.draw.gradient(cx - 0.066, 0.866, 0.132, 0.044, bg1, bg2, true, 0.015)
      if not is_sel then
        vh.draw.gradient(cx - 0.066, 0.866, 0.132, 0.044, 0xFB729966, 0xFB729966, false, 0.015, 0.0015)
      end
      vh.draw.text(ic, cx, 0.876, 0.020, fg, 1)
      vh.draw.text(lbl, cx, 0.916, 0.0135, is_sel and C_PINK or C_SUB, 1)
    else
      if is_sel then
        vh.draw.gradient(cx - 0.064, 0.864, 0.128, 0.072, C_PINK_SOFT, C_PINK_SOFT, false, 0.014)
      end
      vh.draw.text(ic,  cx, 0.873, 0.021, is_sel and C_PINK or C_SUB, 1)
      vh.draw.text(lbl, cx, 0.914, 0.0135, is_sel and C_PINK or C_MUTED, 1)
    end

    if is_sel then
      vh.draw.gradient(cx - 0.024, 0.938, 0.048, 0.004, C_PINK, C_PINK, false, 0.002)
    end
  end

  vh.draw.text("左右: 切换  ·  上下: 音量(" .. st.vol .. "%)  ·  A: 确认  ·  B: 返回", 0.5, 0.958, 0.0135, C_MUTED, 1)
end

local screen_layer = nil
local function redraw_screen()
  screen_layer = record(screen_layer, function()
    if st.mode == "PLAYING" or st.mode == "LOADING" then
      if st.orient == "P" then
        -- =========================================================
        -- 视图 A：原版 B 站白粉竖屏短视频页（原生圆角视频 + 纯白信息卡 + 统一五栏底坞）
        -- =========================================================
        vh.draw.gradient(0, 0, 1, 1, 0xFFF8FAFF, C_BG, false)
        vh.draw.gradient(0, 0, 1, 0.054, C_SURFACE, C_SURFACE, false)
        vh.draw.gradient(0, 0.053, 1, 0.0015, C_DIVIDER, C_DIVIDER, false)

        -- 顶部白粉状态栏
        vh.draw.text("<  竖屏短视频", 0.042, 0.016, 0.019, C_PINK, 0)
        vh.draw.text(fmt_sec(st.pos_sec) .. " / " .. fmt_sec(st.dur_sec), 0.958, 0.018, 0.0155, C_SUB, 2)

        -- 主 9:16 竖屏播放器 (w=0.68, h=0.6044 严格 9:16，自带 12px 硬件抗锯齿圆角遮罩！)
        local vx, vy, vw, vh_h = 0.068, 0.066, 0.680, 0.6044
        -- 外层同心柔粉边框（比视频四周外扩 0.004/0.002，圆角 0.018 与视频自身 0.016 圆角严格同心，绝不露角！）
        vh.draw.gradient(vx - 0.005, vy - 0.0025, vw + 0.010, vh_h + 0.005, 0xFB729944, 0xFB729928, false, 0.0185)
        if st.mode == "PLAYING" and active_video_tex then
          -- 内层暗底内缩 0.003，确保四角完全由视频自身的抗锯齿圆角 Alpha 呈现
          vh.draw.gradient(vx + 0.004, vy + 0.003, vw - 0.008, vh_h - 0.006, 0x0C0D10FF, 0x0C0D10FF, false, 0.015)
          vh.draw.image(active_video_tex, vx, vy, vw, vh_h)
        else
          vh.draw.gradient(vx, vy, vw, vh_h, 0x121318FF, 0x121318FF, false, 0.016)
          vh.draw.text(st.status_msg, vx + vw / 2, vy + vh_h / 2 - 0.012, 0.0195, 0xFFB3C9FF, 1)
        end

        -- 右侧白粉竖屏互动列（头像 / 点赞 / 投币 / 收藏 / 分享）
        local rx = 0.874
        vh.draw.gradient(rx - 0.050, 0.160, 0.100, 0.050, C_SURFACE, C_SURFACE, false, 0.025)
        vh.draw.gradient(rx - 0.050, 0.160, 0.100, 0.050, C_PINK, C_PINK, false, 0.025, 0.002)
        vh.draw.text("UP", rx, 0.175, 0.0155, C_PINK, 1)
        vh.draw.gradient(rx - 0.024, 0.202, 0.048, 0.016, C_PINK, C_PINK, false, 0.008)
        vh.draw.text("+", rx, 0.201, 0.015, 0xFFFFFFFF, 1)

        local side_acts = {
          { ic = "♥", tx = (st.views ~= "" and st.views or "热门"), col = C_PINK },
          { ic = "●", tx = "投币", col = C_SUB },
          { ic = "★", tx = "收藏", col = C_SUB },
          { ic = "↗", tx = "分享", col = C_SUB },
        }
        local sy = 0.262
        for _, a in ipairs(side_acts) do
          vh.draw.text(a.ic, rx, sy, 0.025, a.col, 1)
          vh.draw.text(a.tx, rx, sy + 0.031, 0.014, C_SUB, 1)
          sy = sy + 0.088
        end

        -- 视频下方纯白圆角信息卡（与首页卡片完全统一的纯白细边质感）
        vh.draw.gradient(0.036, 0.686, 0.928, 0.146, C_SURFACE, C_SURFACE, false, 0.015)
        vh.draw.gradient(0.036, 0.686, 0.928, 0.146, C_DIVIDER, C_DIVIDER, false, 0.015, 0.0012)

        vh.draw.gradient(0.060, 0.703, 0.052, 0.020, C_PINK_SOFT, C_PINK_SOFT, false, 0.005)
        vh.draw.text("UP", 0.086, 0.705, 0.0125, C_PINK, 1)
        vh.draw.text("@" .. clip_utf8(st.up, 18), 0.124, 0.701, 0.0185, C_PINK, 0)

        vh.draw.gradient(0.775, 0.699, 0.160, 0.027, C_PINK, C_PINK_DARK, true, 0.0135)
        vh.draw.text("+ 关注", 0.855, 0.704, 0.0145, 0xFFFFFFFF, 1)

        local pl1, pl2 = split_utf8_2lines(st.title, 34, 32)
        vh.draw.text(pl1, 0.060, 0.738, 0.0175, C_TEXT, 0)
        if pl2 ~= "" then
          vh.draw.text(pl2, 0.060, 0.764, 0.0175, C_TEXT, 0)
        end

        -- 发弹幕装饰条
        vh.draw.gradient(0.060, 0.795, 0.620, 0.025, C_ELEVATED, C_ELEVATED, false, 0.0125)
        vh.draw.text("点我发弹幕...", 0.088, 0.799, 0.0135, C_MUTED, 0)
        vh.draw.text(st.status_msg, 0.935, 0.799, 0.014, C_MUTED, 2)

        -- 统一纯白底部播放坞
        draw_player_bottom_dock()

      else
        -- =========================================================
        -- 视图 B：原版 B 站白粉横屏详情播放页（贴边 16:9 + 简介三连 + 相关推荐视频卡 + 统一底坞）
        -- =========================================================
        vh.draw.gradient(0, 0, 1, 1, C_BG, C_BG, false)

        -- 1. 顶部经典樱花粉状态条
        vh.draw.gradient(0, 0, 1, 0.052, C_PINK, C_PINK_DARK, true)
        vh.draw.text("<  返回首页", 0.04, 0.016, 0.0185, 0xFFFFFFFF, 0)
        vh.draw.text("360P 流畅  ·  " .. fmt_sec(st.pos_sec) .. " / " .. fmt_sec(st.dur_sec), 0.96, 0.017, 0.0155, 0xFFF0F5FF, 2)

        -- 2. 全宽贴边 16:9 视频播放框 (无边框溢出，边缘 100% 齐平)
        vh.draw.gradient(0, 0.052, 1.0, 0.281, 0x000000FF, 0x000000FF, false)
        if st.mode == "PLAYING" and active_video_tex then
          vh.draw.image(active_video_tex, 0, 0.052, 1.0, 0.281)
        else
          vh.draw.text(st.status_msg, 0.5, 0.180, 0.020, 0xFFB3C9FF, 1)
        end

        -- 3. 原版纯白「简介 | 评论」+「点我发弹幕」导航条
        vh.draw.gradient(0, 0.333, 1.0, 0.048, C_SURFACE, C_SURFACE, false)
        vh.draw.text("简介", 0.13, 0.347, 0.0185, C_PINK, 1)
        vh.draw.gradient(0.095, 0.376, 0.07, 0.0045, C_PINK, C_PINK, false, 0.002)
        vh.draw.text("评论 999+", 0.33, 0.347, 0.018, C_SUB, 1)

        vh.draw.gradient(0.56, 0.342, 0.395, 0.030, C_ELEVATED, C_ELEVATED, false, 0.015)
        vh.draw.gradient(0.56, 0.342, 0.395, 0.030, C_DIVIDER, C_DIVIDER, false, 0.015, 0.0012)
        vh.draw.text("点我发弹幕", 0.69, 0.348, 0.015, C_MUTED, 1)
        vh.draw.gradient(0.875, 0.344, 0.075, 0.026, C_PINK_SOFT, C_PINK_SOFT, false, 0.013)
        vh.draw.text("弹", 0.912, 0.348, 0.015, C_PINK, 1)
        vh.draw.gradient(0, 0.381, 1.0, 0.0015, C_DIVIDER, C_DIVIDER, false)

        -- 4. 纯白详情面板（UP主 + 关注 + 标题 + 一键三连）
        vh.draw.gradient(0, 0.383, 1.0, 0.205, C_SURFACE, C_SURFACE, false)
        vh.draw.gradient(0.045, 0.395, 0.074, 0.037, C_PINK_SOFT, C_PINK_SOFT, false, 0.0185)
        vh.draw.gradient(0.045, 0.395, 0.074, 0.037, C_PINK, C_PINK, false, 0.0185, 0.0015)
        vh.draw.text("UP", 0.082, 0.404, 0.015, C_PINK, 1)
        vh.draw.text(clip_utf8(st.up, 18), 0.140, 0.395, 0.019, C_PINK, 0)
        vh.draw.text((st.views ~= "" and (st.views .. "播放") or "热门精选") .. "  ·  " .. (st.bvid ~= "" and st.bvid or "Bilibili"), 0.140, 0.421, 0.014, C_MUTED, 0)

        vh.draw.gradient(0.765, 0.399, 0.190, 0.032, C_PINK, C_PINK_DARK, true, 0.016)
        vh.draw.text("+ 关注", 0.860, 0.405, 0.016, 0xFFFFFFFF, 1)

        local tl1, tl2 = split_utf8_2lines(st.title, 34, 32)
        vh.draw.text(tl1, 0.045, 0.449, 0.0195, C_TEXT, 0)
        if tl2 ~= "" then
          vh.draw.text(tl2, 0.045, 0.476, 0.0195, C_TEXT, 0)
        end

        local acts = {
          { ic = "♥", tx = (st.views ~= "" and st.views or "点赞"), col = C_PINK },
          { ic = "●", tx = "投币", col = C_SUB },
          { ic = "★", tx = "收藏", col = C_SUB },
          { ic = "↗", tx = "分享", col = C_SUB },
        }
        for idx_a, a in ipairs(acts) do
          local ax = 0.14 + (idx_a - 1) * 0.24
          vh.draw.text(a.ic, ax, 0.522, 0.022, a.col, 1)
          vh.draw.text(a.tx, ax, 0.550, 0.014, C_SUB, 1)
        end
        vh.draw.gradient(0, 0.588, 1.0, 0.0015, C_DIVIDER, C_DIVIDER, false)

        -- 5. 原版 B 站详情页「接下来播放」横版推荐图文卡（取代原本丑陋的大砖块按钮！）
        local ry = 0.602
        local shown = 0
        for _, fitem in ipairs(st.feed) do
          if fitem.bvid ~= st.bvid and shown < 2 then
            shown = shown + 1
            vh.draw.gradient(0.032, ry, 0.936, 0.112, C_SURFACE, C_SURFACE, false, 0.013)
            vh.draw.gradient(0.032, ry, 0.936, 0.112, C_DIVIDER, C_DIVIDER, false, 0.013, 0.0012)
            local rtex = get_cover(fitem.cover)
            if rtex then
              vh.draw.image(rtex, 0.048, ry + 0.012, 0.312, 0.088)
            else
              vh.draw.gradient(0.048, ry + 0.012, 0.312, 0.088, C_PINK_SOFT, C_ELEVATED, false, 0.010)
            end
            local rl1, rl2 = split_utf8_2lines(fitem.title, 20, 19)
            vh.draw.text(rl1, 0.382, ry + 0.015, 0.016, C_TEXT, 0)
            if rl2 ~= "" then
              vh.draw.text(rl2, 0.382, ry + 0.039, 0.016, C_TEXT, 0)
            end
            vh.draw.text("UP · " .. clip_utf8(fitem.up, 12) .. "   ▶ " .. fitem.views, 0.382, ry + 0.076, 0.0135, C_MUTED, 0)
            ry = ry + 0.122
          end
        end

        -- 6. 统一纯白底部播放坞
        draw_player_bottom_dock()
      end

    else
      -- =========================================================
      -- 视图 C：原版 B 站经典白粉首页 / 热门双列视频卡片流
      -- =========================================================
      vh.draw.gradient(0, 0, 1, 1, C_BG, C_BG, false)

      -- 1. 纯白原版顶栏（支持光标上移选中搜索框直接输入搜索词！）
      vh.draw.gradient(0, 0, 1, 0.114, 0xFFF6F9FF, C_SURFACE, false)
      if logo_tex then
        vh.draw.image(logo_tex, 0.036, 0.019, 0.072, 0.036)
      end

      local on_search_box = (st.sel_feed == 0)
      local on_clear_btn  = (st.sel_feed == -1)
      local is_searching  = (st.query ~= "")

      -- 搜索框胶囊
      local sb_bg = on_search_box and 0xFFF0F5FF or C_ELEVATED
      local sb_bd = on_search_box and C_PINK     or C_DIVIDER
      local sb_bw = on_search_box and 0.0028     or 0.0012
      vh.draw.gradient(0.124, 0.019, 0.646, 0.036, sb_bg, sb_bg, false, 0.018)
      vh.draw.gradient(0.124, 0.019, 0.646, 0.036, sb_bd, sb_bd, false, 0.018, sb_bw)

      local sb_txt = ""
      local sb_col = C_MUTED
      if is_searching then
        sb_txt = on_search_box and ("搜索: " .. clip_utf8(st.query, 16) .. " (按A重搜)") or ("搜索 · " .. clip_utf8(st.query, 22))
        sb_col = C_PINK
      elseif on_search_box then
        sb_txt = "▸ 按 A 输入关键词搜索 B 站视频..."
        sb_col = C_PINK
      else
        local hot_hint = (st.feed[1] and st.feed[1].title) and clip_utf8(st.feed[1].title, 18) or "按↑上移搜索视频"
        sb_txt = "搜索 · " .. hot_hint
        sb_col = C_MUTED
      end
      vh.draw.text(sb_txt, 0.152, 0.027, 0.015, sb_col, 0)

      -- 右上角页码 / 「× 回热门」胶囊
      if is_searching then
        local cb_bg = on_clear_btn and C_PINK or C_PINK_SOFT
        local cb_fg = on_clear_btn and 0xFFFFFFFF or C_PINK
        vh.draw.gradient(0.786, 0.019, 0.178, 0.036, cb_bg, cb_bg, false, 0.018)
        if not on_clear_btn then
          vh.draw.gradient(0.786, 0.019, 0.178, 0.036, 0xFB729988, 0xFB729988, false, 0.018, 0.0015)
        end
        vh.draw.text("× 回热门", 0.875, 0.027, 0.015, cb_fg, 1)
      else
        vh.draw.gradient(0.786, 0.019, 0.178, 0.036, C_PINK_SOFT, C_PINK_SOFT, false, 0.018)
        vh.draw.gradient(0.786, 0.019, 0.178, 0.036, 0xFB729966, 0xFB729966, false, 0.018, 0.0012)
        vh.draw.text("P" .. st.page .. " 热门", 0.875, 0.027, 0.015, C_PINK, 1)
      end

      local tabs = {
        { t = "直播", x = 0.10, act = false },
        { t = "推荐", x = 0.27, act = false },
        { t = "热门", x = 0.44, act = not is_searching },
        { t = is_searching and ("搜索 P" .. st.page) or "动画", x = 0.62, act = is_searching },
        { t = "影视", x = 0.80, act = false },
        { t = "≡",    x = 0.93, act = false },
      }
      for _, tb in ipairs(tabs) do
        vh.draw.text(tb.t, tb.x, 0.072, 0.018, tb.act and C_PINK or C_SUB, 1)
        if tb.act then
          vh.draw.gradient(tb.x - 0.042, 0.105, 0.084, 0.005, C_PINK, C_PINK, false, 0.0025)
        end
      end
      vh.draw.gradient(0, 0.113, 1, 0.0015, C_DIVIDER, C_DIVIDER, false)

      -- 2. 双列 2x3 纯白视频卡片瀑布流
      if #st.feed == 0 then
        vh.draw.text(st.status_msg, 0.5, 0.48, 0.022, C_PINK, 1)
      else
        for i = 1, math.min(6, #st.feed) do
          local item = st.feed[i]
          local col  = (i - 1) % 2
          local row  = math.floor((i - 1) / 2)
          local cx   = (col == 0) and 0.032 or 0.516
          local cw   = 0.452
          local cy   = 0.125 + row * 0.252
          local ch   = 0.238
          local is_sel = (i == st.sel_feed)

          local card_bg = is_sel and 0xFFF5F8FF or C_SURFACE
          vh.draw.gradient(cx, cy, cw, ch, card_bg, card_bg, false, 0.014)
          if not is_sel then
            vh.draw.gradient(cx, cy, cw, ch, C_DIVIDER, C_DIVIDER, false, 0.014, 0.0012)
          end

          local ctex = get_cover(item.cover)
          if ctex then
            vh.draw.image(ctex, cx, cy, cw, 0.127)
          else
            vh.draw.gradient(cx, cy, cw, 0.127, C_PINK_SOFT, C_ELEVATED, false, 0.014)
          end

          vh.draw.gradient(cx, cy + 0.090, cw, 0.037, 0x00000000, 0x000000CC, false)
          vh.draw.text("▶ " .. item.views, cx + 0.016, cy + 0.105, 0.0135, 0xFFFFFFFF, 0)
          vh.draw.text(fmt_sec(item.dur), cx + cw - 0.016, cy + 0.105, 0.0135, 0xFFFFFFFF, 2)

          if item.orient == "P" then
            vh.draw.gradient(cx + cw - 0.096, cy + 0.009, 0.082, 0.022, 0xFB7299E6, 0xFB7299E6, false, 0.007)
            vh.draw.text("竖屏", cx + cw - 0.055, cy + 0.012, 0.0125, 0xFFFFFFFF, 1)
          end

          local l1, l2 = split_utf8_2lines(item.title, 20, 18)
          local title_col = is_sel and C_PINK or C_TEXT
          vh.draw.text(l1, cx + 0.016, cy + 0.135, 0.016, title_col, 0)
          if l2 ~= "" then
            vh.draw.text(l2, cx + 0.016, cy + 0.159, 0.016, title_col, 0)
          end

          vh.draw.gradient(cx + 0.016, cy + 0.203, 0.050, 0.019, C_PINK_SOFT, C_PINK_SOFT, false, 0.005)
          vh.draw.gradient(cx + 0.016, cy + 0.203, 0.050, 0.019, 0xFB729988, 0xFB729988, false, 0.005, 0.0012)
          vh.draw.text("UP", cx + 0.041, cy + 0.205, 0.012, C_PINK, 1)
          vh.draw.text(clip_utf8(item.up, 15), cx + 0.078, cy + 0.203, 0.014, C_MUTED, 0)

          if is_sel then
            vh.draw.gradient(cx - 0.003, cy - 0.002, cw + 0.006, ch + 0.004, C_PINK, C_PINK, false, 0.015, 0.0038)
          end
        end
      end

      -- 3. 原版纯白底部五栏导航坞
      vh.draw.gradient(0, 0.886, 1, 0.114, C_SURFACE, C_SURFACE, false)
      vh.draw.gradient(0, 0.886, 1, 0.0015, C_DIVIDER, C_DIVIDER, false)

      vh.draw.text("首页",   0.11, 0.903, 0.0185, C_PINK, 1)
      vh.draw.text("动态",   0.29, 0.903, 0.018,  C_SUB,  1)
      vh.draw.gradient(0.435, 0.896, 0.13, 0.038, C_PINK, C_PINK_DARK, true, 0.014)
      vh.draw.text("+",      0.50, 0.899, 0.026,  0xFFFFFFFF, 1)
      vh.draw.text("会员购", 0.71, 0.903, 0.018,  C_SUB,  1)
      vh.draw.text("我的",   0.89, 0.903, 0.018,  C_SUB,  1)

      local hint_str = (st.query ~= "")
        and "↑搜索框  ·  左右边缘翻页  ·  A 播放  ·  B 返回热门"
        or  "↑移至搜索框  ·  左右边缘翻页  ·  A 播放  ·  B 退出"
      vh.draw.text(hint_str, 0.5, 0.955, 0.014, C_MUTED, 1)

      -- 正在使用电脑原生中文输入框打字时的白粉半透明遮罩提示
      if st.mode == "SEARCH_INPUT" then
        vh.draw.gradient(0, 0, 1, 1, 0x00000077, 0x00000077, false)
        vh.draw.gradient(0.08, 0.38, 0.84, 0.20, C_SURFACE, C_SURFACE, false, 0.022)
        vh.draw.gradient(0.08, 0.38, 0.84, 0.20, C_PINK, C_PINK, false, 0.022, 0.003)
        vh.draw.text("正在输入搜索词...", 0.5, 0.422, 0.022, C_PINK, 1)
        vh.draw.text("请在屏幕中央弹窗输入中文/大小写/BV号", 0.5, 0.472, 0.0155, C_TEXT, 1)
        vh.draw.text("按 Enter 开始搜索  ·  按 Esc 取消", 0.5, 0.512, 0.0145, C_MUTED, 1)
      end
    end
  end)
end
redraw_screen()

local chosen = false
local chosen_at = 0
local other_app_open = false
local left_home_seen = false
local up = nil

vh.on("phone_select", function(_, e)
  if e.item == 0xE15DE0A1 and e.focused == APP then
    chosen = true
    other_app_open = false
    left_home_seen = false
    chosen_at = vh.ticks()
    poll_feed()
    poll_pstate(chosen_at)
    redraw_screen()
  elseif e.home or e.item == 0xE15DE0A1 then
    other_app_open = true
    left_home_seen = false
    chosen = false
  end
end)

local prev_pad = { up = false, down = false, left = false, right = false, a = false, b = false }
local last_poll = 0
local was_phone_open = false
local was_asking = false
local ask_closed_at = 0

local function open_search_prompt()
  st.mode = "SEARCH_INPUT"
  st.status_msg = "请在屏幕中央弹窗输入搜索词..."
  st.srch_ack_ts = send_cmd("prompt_search", st.query or "")
  redraw_screen()
  if vh.phone.is_open() and chosen then
    vh.phone.show(screen_layer)
    up = screen_layer
  end
end

local function exit_search_to_popular()
  st.query = ""
  st.sel_feed = (vh.store and tonumber(vh.store.get("sel_feed", 1))) or 1
  st.feed = {}
  st.status_msg = "正在返回热门列表..."
  st.srch_ack_ts = send_cmd("clearsearch", "")
  redraw_screen()
end

local bili_page = vh.page("哔哩哔哩")
bili_page:action("搜索 B 站视频", function() open_search_prompt() end)
bili_page:action("回到热门第 1 页", function()
  st.query = ""
  st.page = 1
  st.sel_feed = 1
  save_ui_memory()
  st.srch_ack_ts = send_cmd("firstpage", "")
  redraw_screen()
end)

vh.on_frame(function()
  local now = vh.ticks()
  local phone_open = vh.phone.is_open()

  -- 收起手机时若视频正在播放，自动暂停并保留当前播放进度与页面记忆，下次打开直接续看！
  if was_phone_open and not phone_open then
    if st.mode == "PLAYING" and not st.paused then
      send_cmd("pause_only", "")
      st.paused = true
    end
    save_ui_memory()
  end
  was_phone_open = phone_open

  local asking = ((vh.asking and vh.asking()) or false) or (st.mode == "SEARCH_INPUT")
  if was_asking and not asking then
    ask_closed_at = now
    if st.query ~= "" and st.sel_feed == 0 then
      st.sel_feed = 1
    end
  end
  was_asking = asking

  if chosen and phone_open then
    local pad = vh.pad and vh.pad() or nil
    local p_up    = (pad and pad.up)    or false
    local p_down  = (pad and pad.down)  or false
    local p_left  = (pad and pad.left)  or false
    local p_right = (pad and pad.right) or false
    local p_a     = (pad and pad.a)     or false
    local p_b     = (pad and pad.b)     or false

    if asking then
      -- 输入框打开期间不拦截按键，仅同步按下状态防止关闭瞬间误触
      prev_pad.up, prev_pad.down, prev_pad.left, prev_pad.right, prev_pad.a, prev_pad.b = p_up, p_down, p_left, p_right, p_a, p_b
    else
      if vh.block_pad then
        pcall(vh.block_pad, "up", "down", "left", "right", "a", "b")
      end

      if now - chosen_at > 250 and now - ask_closed_at > 250 then
        local go_up    = (p_up    and not prev_pad.up)    or vh.key_pressed("UP")
        local go_down  = (p_down  and not prev_pad.down)  or vh.key_pressed("DOWN")
        local go_left  = (p_left  and not prev_pad.left)  or vh.key_pressed("LEFT")
        local go_right = (p_right and not prev_pad.right) or vh.key_pressed("RIGHT")
        local go_a     = (p_a     and not prev_pad.a)     or vh.key_pressed("ENTER") or vh.key_pressed("SPACE")
        local go_b     = (p_b     and not prev_pad.b)     or vh.key_pressed("BACK")  or vh.key_pressed("ESCAPE")

        if st.mode == "PLAYING" or st.mode == "LOADING" then
          if go_left then
            st.sel_ctrl = (st.sel_ctrl - 2) % #DOCK_ITEMS + 1
            redraw_screen()
            vh.phone.show(screen_layer); up = screen_layer
          elseif go_right then
            st.sel_ctrl = (st.sel_ctrl % #DOCK_ITEMS) + 1
            redraw_screen()
            vh.phone.show(screen_layer); up = screen_layer
          elseif go_up then
            send_cmd("vol", "10")
          elseif go_down then
            send_cmd("vol", "-10")
          elseif go_a then
            local c = DOCK_ITEMS[st.sel_ctrl]
            if c.cmd == "stop" then
              abort_to_feed()
              redraw_screen()
              vh.phone.show(screen_layer); up = screen_layer
            else
              send_cmd(c.cmd, c.arg)
            end
          elseif go_b then
            abort_to_feed()
            redraw_screen()
            vh.phone.show(screen_layer); up = screen_layer
          end
        else
          local n = math.min(6, #st.feed)
          if st.sel_feed <= 0 then
            -- 当前焦点在顶部搜索栏 (0 = 搜索框, -1 = × 回热门)
            if go_down then
              if n > 0 then
                st.sel_feed = (st.sel_feed == -1 and n >= 2) and 2 or 1
                save_ui_memory()
                redraw_screen()
                vh.phone.show(screen_layer); up = screen_layer
              end
            elseif go_up then
              if n > 0 then
                local max_rows = math.ceil(n / 2)
                local col = (st.sel_feed == -1) and 1 or 0
                st.sel_feed = math.min(n, (max_rows - 1) * 2 + col + 1)
                save_ui_memory()
                redraw_screen()
                vh.phone.show(screen_layer); up = screen_layer
              end
            elseif (go_left or go_right) and st.query ~= "" then
              st.sel_feed = (st.sel_feed == 0) and -1 or 0
              redraw_screen()
              vh.phone.show(screen_layer); up = screen_layer
            elseif go_a then
              if st.sel_feed == -1 and st.query ~= "" then
                exit_search_to_popular()
                vh.phone.show(screen_layer); up = screen_layer
              else
                open_search_prompt()
              end
            elseif go_b then
              if st.query ~= "" then
                exit_search_to_popular()
                vh.phone.show(screen_layer); up = screen_layer
              else
                chosen = false
                pcall(vh.emit, "custom_phone_app_closed", { app = "bilibili" })
              end
            end
          elseif n > 0 then
            local col = (st.sel_feed - 1) % 2
            local row = math.floor((st.sel_feed - 1) / 2)
            local max_rows = math.ceil(n / 2)
            if go_up then
              if row == 0 then
                -- 第一排卡片再往上按：焦点移入顶部搜索框！
                st.sel_feed = 0
              else
                st.sel_feed = math.min(n, (row - 1) * 2 + col + 1)
                save_ui_memory()
              end
              redraw_screen()
              vh.phone.show(screen_layer); up = screen_layer
            elseif go_down then
              if row + 1 < max_rows then
                st.sel_feed = math.min(n, (row + 1) * 2 + col + 1)
                save_ui_memory()
              else
                st.sel_feed = 0
              end
              redraw_screen()
              vh.phone.show(screen_layer); up = screen_layer
            elseif go_right then
              if col == 0 and (row * 2 + 2) <= n then
                st.sel_feed = row * 2 + 2
                save_ui_memory()
                redraw_screen()
                vh.phone.show(screen_layer); up = screen_layer
              else
                st.page_target = 0
                send_cmd("nextpage", "")
              end
            elseif go_left then
              if col == 1 then
                st.sel_feed = row * 2 + 1
                save_ui_memory()
                redraw_screen()
                vh.phone.show(screen_layer); up = screen_layer
              elseif st.page > 1 then
                st.page_target = 1
                send_cmd("prevpage", "")
              end
            elseif go_a then
              st.sel_ctrl = 3
              st.stop_ack_ts = ""
              local cur = st.feed[st.sel_feed]
              st.orient = cur.orient or "L"
              st.mode = "LOADING"
              st.title = cur.title
              st.up = cur.up
              st.bvid = cur.bvid or ""
              st.views = cur.views or ""
              st.dur_sec = cur.dur
              st.pos_sec = 0
              active_video_tex = nil
              loaded_frame_key = ""
              st.status_msg = "正在连接 B 站流媒体..."
              local play_arg = table.concat({ tostring(cur.idx), cur.bvid or "", cur.cid or "", cur.orient or "L" }, "|")
              st.play_ack_ts = send_cmd("play", play_arg)
              redraw_screen()
              vh.phone.show(screen_layer); up = screen_layer
            elseif go_b then
              if st.query ~= "" then
                -- 搜索结果页按 B 先退回原先记忆的热门页，再按 B 才退回手机桌面！
                exit_search_to_popular()
                vh.phone.show(screen_layer); up = screen_layer
              else
                chosen = false
                pcall(vh.emit, "custom_phone_app_closed", { app = "bilibili" })
              end
            end
          elseif go_b then
            if st.query ~= "" then
              exit_search_to_popular()
              vh.phone.show(screen_layer); up = screen_layer
            else
              chosen = false
              pcall(vh.emit, "custom_phone_app_closed", { app = "bilibili" })
            end
          end
        end
      end

      prev_pad.up    = p_up
      prev_pad.down  = p_down
      prev_pad.left  = p_left
      prev_pad.right = p_right
      prev_pad.a     = p_a
      prev_pad.b     = p_b
    end
  else
    prev_pad.up = false; prev_pad.down = false; prev_pad.left = false
    prev_pad.right = false; prev_pad.a = false; prev_pad.b = false
  end

  local dirty = false
  local poll_interval = (st.mode == "PLAYING" and chosen and phone_open) and 110 or 350
  if now - last_poll > poll_interval then
    last_poll = now
    local c1 = poll_pstate(now)
    local c2 = (st.mode == "FEED") and poll_feed() or false
    if c1 or c2 then dirty = true end
  end

  if st.mode == "PLAYING" and chosen and phone_open then
    if step_synced_video_frame(now) then
      dirty = true
    end
  end

  if dirty and chosen then
    redraw_screen()
    if phone_open then
      vh.phone.show(screen_layer)
      up = screen_layer
    end
  end

  if not phone_open then
    chosen = false
    other_app_open = false
  end

  -- 桌面三图标与选中名称胶囊统一由 netease-phone 管理，本脚本只在打开 B 站界面时接管屏幕！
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
