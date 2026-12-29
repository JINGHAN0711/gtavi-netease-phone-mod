-- 网易云音乐 GTA VI 原生手机 App + 车机蓝牙联动 (ViceHook 0.36.0+)
-- 路径: F:\vodka\mods\scripts\netease-phone\main.lua

local APP   = vh.joaat("netease_cloud_music")
local ICON  = 0x7F76BAFA77B67264
local TITLE = "网易云音乐"

local cfg = vh.settings({
  { key = "car_auto_link",   label = "上车自动连接车机",   default = true },
  { key = "car_auto_pause",  label = "下车自动暂停播放",   default = true },
  { key = "mute_game_radio", label = "连接时静音原版电台", default = true },
  { key = "show_lyrics",     label = "屏幕下方双语歌词字幕", default = true },
})

local st = {
  status     = "就绪",
  track      = "请运行桥接脚本同步歌曲",
  artist     = "网易云音乐",
  playlist   = "默认歌单",
  volume     = "70%",
  cover_file = "",
  pos_ms     = 0,
  dur_ms     = 0,
  lrc_orig   = "",
  lrc_trans  = "",
  in_car     = false,
  selected   = 1,
}

local ITEMS = {
  { label = "播放 / 暂停",  cmd = "playpause" },
  { label = "下一首",       cmd = "next" },
  { label = "上一首",       cmd = "prev" },
  { label = "切换歌单",     cmd = "playlist" },
  { label = "音量 +10%",    cmd = "volup" },
  { label = "音量 -10%",    cmd = "voldown" },
  { label = "车载蓝牙联动", cmd = "toggle_car" },
  { label = "双语歌词字幕", cmd = "toggle_lyrics" },
}

local function status_cn(s)
  if s == "PLAYING" then return "正在播放" end
  if s == "PAUSED"  then return "已暂停" end
  if s == "READY"   then return "就绪" end
  return s
end

local function fmt_time(ms)
  local sec = math.floor((tonumber(ms) or 0) / 1000)
  if sec < 0 then sec = 0 end
  return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end

local function send_cmd(cmd)
  if cmd == "toggle_car" then
    cfg.car_auto_link = not cfg.car_auto_link
    vh.notify("网易云车载联动: " .. (cfg.car_auto_link and "开启" or "关闭"))
    return
  end
  if cmd == "toggle_lyrics" then
    cfg.show_lyrics = not cfg.show_lyrics
    vh.notify("网易云双语歌词字幕: " .. (cfg.show_lyrics and "开启" or "关闭"))
    return
  end
  local ts = tostring(vh.ticks())
  pcall(vh.write_file, "cmd.txt", ts .. "|" .. cmd)
end

local cover_tex = nil
local loaded_cover_file = ""

local function poll_state()
  local raw = vh.read_file("state.txt")
  if not raw or #raw == 0 then return false end
  local parts = {}
  for p in (raw .. "|"):gmatch("([^|]*)|") do
    parts[#parts + 1] = p
  end
  local changed = false
  local function upd(k, v)
    if v and v ~= "" and st[k] ~= v then
      st[k] = v
      changed = true
    end
  end
  upd("status",   status_cn(parts[1]))
  upd("track",    parts[2])
  upd("artist",   parts[3])
  upd("playlist", parts[4])
  upd("volume",   parts[5])
  local cf = parts[6] or ""
  if cf ~= "" and cf ~= loaded_cover_file then
    local t = vh.texture(cf)
    if t then
      cover_tex = t
      loaded_cover_file = cf
      st.cover_file = cf
      changed = true
    end
  end
  local pms = tonumber(parts[7]) or 0
  local dms = tonumber(parts[8]) or 0
  if math.abs(pms - st.pos_ms) >= 900 or dms ~= st.dur_ms then
    st.pos_ms = pms
    st.dur_ms = dms
    changed = true
  end
  st.lrc_orig  = parts[9]  or ""
  st.lrc_trans = parts[10] or ""
  return changed
end

-- 只注册网易云自身的第4行第2列槽位（千万不要替其他脚本调用 phone_app_add，否则其他脚本卸载/重载时槽位无法释放并错位！）
local BILI_APP = vh.joaat("bilibili_tv_app")
local DDZ_APP  = vh.joaat("doudizhu_card_22")

pcall(vh.phone_app_remove, vh.joaat("doudizhu_game_app"))
if not vh.phone_app_add(APP, ICON) then
  vh.log("NetEase Phone: 无法添加手机图标")
  return
end
-- 若网易云在运行途中单独热重载，主动通知 B 站与扑克按 [网易云 -> B站 -> 扑克] 重新排队，绝不打乱桌面第2/3/4列顺序！
pcall(vh.emit, "phone_slots_reorder", { from = "netease" })
vh.phone.selected_app()

local function record(layer_id, draw)
  local id = vh.layer_begin(layer_id)
  draw()
  vh.layer_end()
  return id
end

-- 统一管理桌面三图标常驻图层 + 三个自定义 App 的选中名称胶囊（彻底杜绝多脚本抢占 vh.phone.show/hide 导致标签残留！）
local logo_tex = vh.texture("netease_icon_v4.png")
if not logo_tex then vh.log("NetEase Phone: netease_icon_v4.png 未找到") end
local bili_tex = vh.texture("bili_icon_v2.png")
local ddz_tex  = vh.texture("poker_icon_v1.png") or vh.texture("ddz_icon_v1.png")

local X_NCM, X_BILI, X_DDZ = 0.311, 0.517, 0.723
local TILE_Y, TILE_W, TILE_H = 0.683, 0.166, 0.089

local function draw_all_home_icons()
  if logo_tex then vh.draw.image(logo_tex, X_NCM,  TILE_Y, TILE_W, TILE_H) end
  if bili_tex then vh.draw.image(bili_tex, X_BILI, TILE_Y, TILE_W, TILE_H) end
  if ddz_tex  then vh.draw.image(ddz_tex,  X_DDZ,  TILE_Y, TILE_W, TILE_H) end
end

local function make_title_layer(title_text, pill_w)
  return record(nil, function()
    draw_all_home_icons()
    vh.draw.gradient(0.5 - pill_w / 2, 0.804, pill_w, 0.056, 0x20232BD8, 0x20232BD8, false, 0.028)
    vh.draw.gradient(0.5 - pill_w / 2, 0.804, pill_w, 0.056, 0xFFFFFF30, 0xFFFFFF30, false, 0.028, 0.002)
    vh.draw.text(title_text, 0.5, 0.818, 0.026, 0xF0F2F6FF, 1)
  end)
end

local home_icon_layer  = record(nil, draw_all_home_icons)
local name_layer       = make_title_layer("网易云音乐", 0.36)
local bili_name_layer  = make_title_layer("哔哩哔哩",   0.34)
local poker_name_layer = make_title_layer("扑克",       0.26)

local screen_layer = nil
local function redraw_screen()
  screen_layer = record(screen_layer, function()
    -- 1. GTA VI 风格深邃暗夜渐变背景（柔和珊瑚红微光 -> 深炭黑）
    vh.draw.gradient(0, 0, 1, 1, 0x241018FF, 0x0C0E14FF, false)
    vh.draw.gradient(0, 0, 1, 0.28, 0xC2182E55, 0x0C0E1400, false)

    -- 2. 顶部极简导航栏
    if logo_tex then
      vh.draw.image(logo_tex, 0.06, 0.028, 0.088, 0.044)
    end
    vh.draw.text("网易云音乐", 0.17, 0.033, 0.032, 0xFFFFFFFF)

    -- 右上角状态胶囊（车载蓝牙 / 手机）
    local is_bt = st.in_car and cfg.car_auto_link
    local bt_bg = is_bt and 0x18B86A44 or 0xFFFFFF18
    local bt_bd = is_bt and 0x4BFF9EFF or 0xFFFFFF33
    local bt_fg = is_bt and 0x7CFFADFF or 0xD0D6E2FF
    local bt_tx = is_bt and "车载蓝牙" or "手机播放"
    vh.draw.gradient(0.67, 0.030, 0.27, 0.038, bt_bg, bt_bg, false, 0.019)
    vh.draw.gradient(0.67, 0.030, 0.27, 0.038, bt_bd, bt_bd, false, 0.019, 0.002)
    vh.draw.text(bt_tx, 0.805, 0.038, 0.020, bt_fg, 1)

    -- 3. 歌曲封面毛玻璃卡片（居中大封面）
    vh.draw.gradient(0.06, 0.092, 0.88, 0.425, 0x1B1E28D8, 0x13161FD8, false, 0.032)
    vh.draw.gradient(0.06, 0.092, 0.88, 0.425, 0xFFFFFF22, 0xFFFFFF10, false, 0.032, 0.002)

    -- 专辑封面图 (正方形：w=0.44, h=0.22 在 512x1024 上为严格 1:1，自带 32px 抗锯齿圆角)
    local cx, cy, cw, ch = 0.28, 0.112, 0.44, 0.22
    if cover_tex then
      vh.draw.image(cover_tex, cx, cy, cw, ch)
    elseif logo_tex then
      vh.draw.image(logo_tex, cx + 0.04, cy + 0.02, cw - 0.08, ch - 0.04)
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

    -- 歌名 / 歌手 / 歌单信息（居中现代排版 + 超长自动省略）
    vh.draw.text(clip_utf8(st.track, 24), 0.5, 0.348, 0.026, 0xFFFFFFFF, 1)
    vh.draw.text(clip_utf8(st.artist .. "  ·  " .. st.playlist, 30), 0.5, 0.392, 0.020, 0xA8B2C8FF, 1)

    -- 4. 播放进度条 + 时间与音量
    local ratio = 0
    if st.dur_ms > 0 then
      ratio = math.max(0, math.min(1, st.pos_ms / st.dur_ms))
    end
    vh.draw.gradient(0.11, 0.442, 0.78, 0.008, 0xFFFFFF28, 0xFFFFFF28, false, 0.004)
    if ratio > 0.01 then
      vh.draw.gradient(0.11, 0.442, 0.78 * ratio, 0.008, 0xFF4B6EFF, 0xE60026FF, true, 0.004)
    end
    vh.draw.text(fmt_time(st.pos_ms), 0.11, 0.460, 0.019, 0x8F9BB3FF, 0)
    vh.draw.text(st.status .. " · 音量 " .. st.volume, 0.5, 0.460, 0.019, 0xFF7A8AFF, 1)
    vh.draw.text(fmt_time(st.dur_ms), 0.89, 0.460, 0.019, 0x8F9BB3FF, 2)

    -- 5. 圆角毛玻璃控制列表（8项紧凑精致布局）
    local y = 0.528
    for i, item in ipairs(ITEMS) do
      local is_sel = (i == st.selected)
      local label = item.label
      if item.cmd == "toggle_car" then
        label = label .. "：" .. (cfg.car_auto_link and "已开启" or "已关闭")
      elseif item.cmd == "toggle_lyrics" then
        label = label .. "：" .. (cfg.show_lyrics and "已开启" or "已关闭")
      end
      if is_sel then
        vh.draw.gradient(0.06, y, 0.88, 0.043, 0xE61E3CFF, 0xB80E28FF, true, 0.014)
        vh.draw.text("▸  " .. label, 0.10, y + 0.009, 0.022, 0xFFFFFFFF, 0)
      else
        vh.draw.gradient(0.06, y, 0.88, 0.043, 0x1A1E28C8, 0x161922C8, false, 0.014)
        vh.draw.gradient(0.06, y, 0.88, 0.043, 0xFFFFFF16, 0xFFFFFF10, false, 0.014, 0.0015)
        vh.draw.text("    " .. label, 0.10, y + 0.009, 0.022, 0xD2D8E6FF, 0)
      end
      y = y + 0.050
    end

    -- 6. 底部极简操作提示胶囊
    vh.draw.text("十字键: 选择/切歌   A/×: 确认   B/○: 返回", 0.5, 0.948, 0.018, 0x7A869EFF, 1)
  end)
end
redraw_screen()

local chosen = false
local chosen_at = 0
local other_app_open = false
local mod_app_open = false
local stock_nav_depth = 0
local last_opened_other = nil
local entered_other_at = 0
local entered_other_gen = -1
local entered_other_kind = nil
local up = nil

local function get_home_status()
  if vh.phone and vh.phone.home_status then
    local ok, hs = pcall(vh.phone.home_status)
    if ok and type(hs) == "table" then return hs end
  end
  return nil
end

local function clear_other_app_state()
  other_app_open = false
  mod_app_open = false
  stock_nav_depth = 0
  last_opened_other = nil
  entered_other_gen = -1
  entered_other_kind = nil
end

-- 监听兄弟模组关闭返回桌面广播，立即恢复桌面三图标显示
vh.on("custom_phone_app_closed", function()
  if not chosen then
    clear_other_app_state()
    up = nil
  end
end)

-- 监听电话拨号卡片关闭等手机页面事件
vh.on("phone_card", function(_, e)
  if other_app_open and not mod_app_open and type(e) == "table" and tonumber(e.id) == 0 then
    clear_other_app_state()
  end
end)

vh.on("phone_select", function(_, e)
  if e.item == 0xE15DE0A1 and e.focused == APP then
    chosen = true
    clear_other_app_state()
    chosen_at = vh.ticks()
    redraw_screen()
  elseif e.home then
    local is_mod = (e.item == 0xE15DE0A1 and (e.focused == BILI_APP or e.focused == DDZ_APP))
    local hs = get_home_status()
    entered_other_at = vh.ticks()
    entered_other_gen = (hs and hs.generation) or -1
    entered_other_kind = (hs and hs.focused_kind) or nil
    last_opened_other = e.focused
    other_app_open = true
    mod_app_open = is_mod
    stock_nav_depth = is_mod and 0 or 1
    chosen = false
  elseif other_app_open and not mod_app_open and not chosen then
    -- 在原版多层级 App（如联系人 -> 某联系人详情、短信 -> 某对话、设置 -> 子项）内按确认进入下一层时，同步递增页面深度
    if vh.ticks() - entered_other_at > 150 then
      stock_nav_depth = math.min(stock_nav_depth + 1, 6)
    end
  end
end)

vh.hotkey("NUMPAD8", function()
  if chosen then st.selected = (st.selected - 2) % #ITEMS + 1; redraw_screen() else send_cmd("volup") end
end)
vh.hotkey("NUMPAD2", function()
  if chosen then st.selected = (st.selected % #ITEMS) + 1; redraw_screen() else send_cmd("voldown") end
end)
vh.hotkey("NUMPAD5", function()
  if chosen then send_cmd(ITEMS[st.selected].cmd); redraw_screen() else send_cmd("playpause") end
end)
vh.hotkey("NUMPAD6", function() send_cmd("next") end)
vh.hotkey("NUMPAD4", function() send_cmd("prev") end)
vh.hotkey("NUMPAD9", function() send_cmd("playlist") end)

-- 无小键盘全局快捷键（PageUp/PageDown 切歌，End 播放/暂停，Home 切换歌单）
pcall(vh.hotkey, "PAGEUP",   function() send_cmd("prev") end)
pcall(vh.hotkey, "PAGEDOWN", function() send_cmd("next") end)
pcall(vh.hotkey, "END",      function() send_cmd("playpause") end)
pcall(vh.hotkey, "HOME",     function() send_cmd("playlist") end)

local page = vh.page("网易云音乐")
for _, item in ipairs(ITEMS) do
  page:action(item.label, function()
    send_cmd(item.cmd)
    redraw_screen()
  end)
end

local prev_pad = { up = false, down = false, left = false, right = false, a = false, b = false }
local prev_watch_b = false
local prev_watch_mright = false

local function is_game_cancel_just_pressed()
  if not vh.native then return false end
  for _, cid in ipairs({ 177, 194, 202 }) do
    local ok, res = pcall(vh.native, "PAD::IS_CONTROL_JUST_PRESSED", 2, cid)
    if ok and (res == true or res == 1) then return true end
    local ok2, res2 = pcall(vh.native, "PAD::IS_CONTROL_JUST_PRESSED", 0, cid)
    if ok2 and (res2 == true or res2 == 1) then return true end
  end
  return false
end

local last_poll = 0
vh.on_frame(function()
  local now = vh.ticks()
  local phone_open = vh.phone.is_open()
  local raw_pad = phone_open and (vh.pad and vh.pad() or nil) or nil
  local raw_b = (raw_pad and raw_pad.b) or false
  local raw_m = phone_open and (vh.mouse and vh.mouse() or nil) or nil
  local raw_mright = (raw_m and raw_m.right) or false
  local back_edge = (raw_b and not prev_watch_b)
    or (raw_mright and not prev_watch_mright)
    or vh.key_pressed("BACK")
    or vh.key_pressed("ESCAPE")
    or vh.key_pressed("RBUTTON")
    or (other_app_open and not mod_app_open and phone_open and is_game_cancel_just_pressed())
  prev_watch_b = raw_b
  prev_watch_mright = raw_mright

  if chosen and phone_open then
    if vh.block_pad then
      pcall(vh.block_pad, "up", "down", "left", "right", "a", "b")
    end
    local pad = raw_pad
    local p_up    = (pad and pad.up)    or false
    local p_down  = (pad and pad.down)  or false
    local p_left  = (pad and pad.left)  or false
    local p_right = (pad and pad.right) or false
    local p_a     = (pad and pad.a)     or false
    local p_b     = (pad and pad.b)     or false

    if now - chosen_at > 250 then
      if (p_up and not prev_pad.up) or vh.key_pressed("UP") then
        st.selected = (st.selected - 2) % #ITEMS + 1
        redraw_screen()
      elseif (p_down and not prev_pad.down) or vh.key_pressed("DOWN") then
        st.selected = (st.selected % #ITEMS) + 1
        redraw_screen()
      elseif (p_left and not prev_pad.left) or vh.key_pressed("LEFT") then
        send_cmd("prev")
      elseif (p_right and not prev_pad.right) or vh.key_pressed("RIGHT") then
        send_cmd("next")
      elseif (p_a and not prev_pad.a) or vh.key_pressed("ENTER") or vh.key_pressed("SPACE") then
        send_cmd(ITEMS[st.selected].cmd)
        redraw_screen()
      elseif (p_b and not prev_pad.b) or vh.key_pressed("BACK") or vh.key_pressed("ESCAPE") then
        chosen = false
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

  if not phone_open then
    chosen = false
    other_app_open = false
  end

  if now - last_poll >= 400 then
    last_poll = now
    local changed = poll_state()

    local ped = vh.native("PLAYER::PLAYER_PED_ID")
    local ok_veh, in_veh = false, false
    if ped and ped ~= 0 then
      ok_veh, in_veh = pcall(vh.native, "PED::IS_PED_IN_ANY_VEHICLE", ped, false, false, false)
    end
    local in_car_bool = ok_veh and (in_veh == true or in_veh == 1)

    if in_car_bool ~= st.in_car then
      st.in_car = in_car_bool
      changed = true
      if st.in_car and cfg.car_auto_link then
        vh.phone_app_badge(APP, true)
        vh.notify("网易云音乐：已自动连接车载蓝牙")
        send_cmd("car_enter")
      elseif not st.in_car then
        vh.phone_app_badge(APP, false)
        if cfg.car_auto_pause then
          send_cmd("car_exit")
        end
      end
    end

    if st.in_car and cfg.car_auto_link and cfg.mute_game_radio then
      local ok_v, veh = pcall(vh.native, "PED::GET_VEHICLE_PED_IS_IN", ped, false)
      if ok_v and veh and veh ~= 0 then
        pcall(vh.native, "AUDIO::SET_VEH_RADIO_STATION", veh, "OFF")
      end
    end

    if changed and chosen then
      redraw_screen()
    end
  end

  -- 屏幕下方游戏内字幕样式双语歌词（播放时自动显示，带 🎵 标识区分游戏对话字幕）
  if cfg.show_lyrics and st.status == "正在播放" and st.lrc_orig ~= "" then
    local line1 = "🎵 " .. st.lrc_orig .. " 🎵"
    local has_trans = (st.lrc_trans ~= "" and st.lrc_trans ~= st.lrc_orig)
    local y1 = has_trans and 0.878 or 0.905
    -- 轻微描边/阴影，还原 GTA 字幕可读性
    vh.draw.text(line1, 0.5008, y1 + 0.0016, 0.025, 0x000000D0, 1)
    vh.draw.text(line1, 0.5000, y1,          0.025, 0xFFFFFFFF, 1)
    if has_trans then
      local line2 = "🎵 " .. st.lrc_trans .. " 🎵"
      vh.draw.text(line2, 0.5008, 0.9126, 0.021, 0x000000D0, 1)
      vh.draw.text(line2, 0.5000, 0.9110, 0.021, 0xFFE8A3FF, 1)
    end
  end

  if not phone_open then
    chosen = false
    clear_other_app_state()
    prev_watch_b = false
    prev_watch_mright = false
  end

  local hs = phone_open and get_home_status() or nil
  local sel_app = (hs and hs.focused_app) or (phone_open and vh.phone.selected_app() or nil)
  local cur_gen = hs and hs.generation or nil
  local cur_kind = hs and hs.focused_kind or nil

  -- 当玩家从任意原版 App / 提醒事项按返回键退回手机桌面时，无需移动光标即可第一帧恢复三图标
  if other_app_open and not mod_app_open and phone_open then
    local elapsed = now - entered_other_at
    if elapsed < 150 then
      if cur_gen and cur_gen >= 0 then
        entered_other_gen = cur_gen
      end
    else
      if back_edge then
        stock_nav_depth = stock_nav_depth - 1
      end
      local gen_restored = (cur_gen ~= nil and cur_gen >= 0 and entered_other_gen >= 0 and cur_gen ~= entered_other_gen)
      local focus_moved = (sel_app ~= nil and sel_app ~= 0 and sel_app ~= last_opened_other)
      local kind_changed = (cur_kind ~= nil and entered_other_kind ~= nil and cur_kind ~= entered_other_kind)
      if stock_nav_depth <= 0 or gen_restored or focus_moved or kind_changed then
        clear_other_app_state()
      end
    end
  elseif other_app_open and sel_app ~= nil and sel_app ~= 0 and sel_app ~= last_opened_other then
    clear_other_app_state()
  end

  local want = nil
  if phone_open then
    if chosen then
      want = screen_layer
    elseif not other_app_open then
      if cur_kind == "none" then
        want = home_icon_layer
      elseif sel_app ~= nil and sel_app ~= 0 then
        if sel_app == APP then
          want = name_layer
        elseif sel_app == BILI_APP then
          want = bili_name_layer
        elseif sel_app == DDZ_APP then
          want = poker_name_layer
        else
          want = home_icon_layer
        end
      elseif hs and hs.open then
        want = home_icon_layer
      end
    end
  end

  if want == up then return end
  if want then
    vh.phone.show(want)
  elseif not mod_app_open then
    vh.phone.hide()
  end
  up = want
end)

vh.log("网易云音乐手机 App (GTA VI 视觉美化+封面版) 已加载")
