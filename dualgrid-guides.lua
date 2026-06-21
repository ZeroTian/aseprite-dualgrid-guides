-- =====================================================================
-- Dual-Grid Tile Guide Generator  (双网格瓦片参考线生成器)
-- 为 Aseprite 一键生成"双网格瓦片(dual-grid)"的参考辅助线 + 基础线
--
--   · 主网格 + 半格偏移网格(dual-grid 的灵魂)
--   · 每格中心十字线 / 对角斜线 / 转角圆弧 / 边中点刻度
--   · 支持 正交方形 与 等距菱形 两种网格
--
-- 参考线全部画在一个独立的 "Guides" 图层上,可随时隐藏/删除/重画,
-- 不会污染你真正的画面图层。
--
-- 作者: ZeroTian  ·  许可: MIT
-- API 参考: https://github.com/aseprite/api
-- =====================================================================

local GUIDE_LAYER = "Guides 参考线"

-- ---------------------------------------------------------------------
-- 低层绘制工具(都直接操作一张 Image,坐标 = 图像局部坐标)
-- ---------------------------------------------------------------------

-- 画一个像素(自动裁掉越界坐标)
local function plot(img, x, y, pv)
  x = math.floor(x + 0.5)
  y = math.floor(y + 0.5)
  if x >= 0 and x < img.width and y >= 0 and y < img.height then
    img:drawPixel(x, y, pv)
  end
end

-- Bresenham 直线;dash>0 时画虚线(每 dash 个点亮、dash 个点灭)
local function line(img, x0, y0, x1, y1, pv, dash)
  x0 = math.floor(x0 + 0.5); y0 = math.floor(y0 + 0.5)
  x1 = math.floor(x1 + 0.5); y1 = math.floor(y1 + 0.5)
  local dx = math.abs(x1 - x0)
  local dy = math.abs(y1 - y0)
  local sx = x0 < x1 and 1 or -1
  local sy = y0 < y1 and 1 or -1
  local err = dx - dy
  local i = 0
  while true do
    if not dash or dash <= 0 or (i % (dash * 2)) < dash then
      plot(img, x0, y0, pv)
    end
    if x0 == x1 and y0 == y1 then break end
    local e2 = 2 * err
    if e2 > -dy then err = err - dy; x0 = x0 + sx end
    if e2 <  dx then err = err + dx; y0 = y0 + sy end
    i = i + 1
  end
end

-- 一段圆弧(角度制,顺时针),用采样点近似
local function arc(img, cx, cy, r, a0, a1, pv)
  if r <= 0 then return end
  local steps = math.max(math.floor(r * 4), 12)
  for i = 0, steps do
    local a = math.rad(a0 + (a1 - a0) * i / steps)
    plot(img, cx + r * math.cos(a), cy + r * math.sin(a), pv)
  end
end

-- 一个小"加号"标记
local function plus(img, cx, cy, half, pv)
  line(img, cx - half, cy, cx + half, cy, pv)
  line(img, cx, cy - half, cx, cy + half, pv)
end

-- 把 Aseprite Color 转成当前色彩模式下可用于 drawPixel 的整数像素值
local function toPixel(spr, c)
  local mode = spr.colorMode
  if mode == ColorMode.RGB then
    return app.pixelColor.rgba(c.red, c.green, c.blue, c.alpha)
  elseif mode == ColorMode.GRAY then
    local g = math.floor(0.299 * c.red + 0.587 * c.green + 0.114 * c.blue + 0.5)
    return app.pixelColor.graya(g, c.alpha)
  else -- INDEXED:用该颜色在调色板中的索引(没有就用 0)
    return c.index or 0
  end
end

-- 让 startVal 对齐到 off (mod step) 后、覆盖 [0, limit] 的第一条线坐标
local function firstLine(off, step)
  local s = off % step
  if s > 0 then s = s - step end -- 从 <=0 开始,保证最左/上也铺到
  return s
end

-- ---------------------------------------------------------------------
-- 正交方形网格
-- ---------------------------------------------------------------------
local function genOrtho(img, spr, o, pMain, pDual, pDetail)
  local W, H = spr.width, spr.height
  local tw, th = o.tileW, o.tileH
  local ox, oy = o.offX or 0, o.offY or 0

  local x0 = firstLine(ox, tw)
  local y0 = firstLine(oy, th)

  -- 主网格(竖线 + 横线)
  local x = x0
  while x <= W do line(img, x, 0, x, H - 1, pMain); x = x + tw end
  local y = y0
  while y <= H do line(img, 0, y, W - 1, y, pMain); y = y + th end

  -- 半格偏移网格(dual-grid):平移半个 tile,顶点落在主格中心
  if o.dualGrid then
    x = x0 + tw / 2
    while x <= W do line(img, x, 0, x, H - 1, pDual, o.dash and 2 or nil); x = x + tw end
    y = y0 + th / 2
    while y <= H do line(img, 0, y, W - 1, y, pDual, o.dash and 2 or nil); y = y + th end
  end

  -- 遍历每个主格,画基础线
  local cy = y0
  while cy < H do
    local cx = x0
    while cx < W do
      local l, t = cx, cy           -- 格子左上
      local r, b = cx + tw, cy + th -- 格子右下
      local mx, my = cx + tw / 2, cy + th / 2 -- 格子中心

      if o.centerCross then
        plus(img, mx, my, math.min(tw, th) / 6 + 1, pDetail)
      end
      if o.diagonals then
        line(img, l, t, r - 1, b - 1, pDetail)
        line(img, r - 1, t, l, b - 1, pDetail)
      end
      if o.cornerArcs then
        -- 半径默认 = 半个 tile:相邻格的弧正好在边中点相接 → 无缝圆润连接
        local rr = o.arcR or math.floor(math.min(tw, th) / 2)
        arc(img, l, t,         rr,   0,  90, pDetail) -- 左上角,向格内
        arc(img, r, t,         rr,  90, 180, pDetail) -- 右上角
        arc(img, r, b,         rr, 180, 270, pDetail) -- 右下角
        arc(img, l, b,         rr, 270, 360, pDetail) -- 左下角
      end
      if o.midTicks then
        local ts = 2
        plot(img, mx, t, pDetail); line(img, mx, t - ts, mx, t + ts, pDetail) -- 上边中点
        plot(img, mx, b, pDetail); line(img, mx, b - ts, mx, b + ts, pDetail) -- 下边中点
        plot(img, l, my, pDetail); line(img, l - ts, my, l + ts, my, pDetail) -- 左边中点
        plot(img, r, my, pDetail); line(img, r - ts, my, r + ts, my, pDetail) -- 右边中点
      end
      cx = cx + tw
    end
    cy = cy + th
  end
end

-- ---------------------------------------------------------------------
-- 等距菱形网格(dual-grid 在 iso 下的优雅性质:
--   顶点用 (a,b) 整数标记, x = a*tw/2, y = b*th/2;
--   a+b 为偶 → 主网格顶点, a+b 为奇 → 偏移网格顶点(正好是主菱形的中心))
-- ---------------------------------------------------------------------
local function genIso(img, spr, o, pMain, pDual, pDetail)
  local W, H = spr.width, spr.height
  local tw, th = o.tileW, o.tileH
  local ox, oy = o.offX or 0, o.offY or 0
  local hw, hh = tw / 2, th / 2

  local function P(a, b) return ox + a * hw, oy + b * hh end

  local aMin = math.floor(-ox / hw) - 2
  local aMax = math.ceil((W - ox) / hw) + 2
  local bMin = math.floor(-oy / hh) - 2
  local bMax = math.ceil((H - oy) / hh) + 2

  for b = bMin, bMax do
    for a = aMin, aMax do
      local odd = ((a + b) % 2 ~= 0)
      if (not odd) or o.dualGrid then
        local col = odd and pDual or pMain
        local dsh = (odd and o.dash) and 2 or nil
        local x, y = P(a, b)
        -- 两条边即可织出整张菱形网:朝右下 (a+1,b+1)、朝左下 (a-1,b+1)
        local x1, y1 = P(a + 1, b + 1)
        local x2, y2 = P(a - 1, b + 1)
        line(img, x, y, x1, y1, col, dsh)
        line(img, x, y, x2, y2, col, dsh)
        if o.midTicks then
          plot(img, (x + x1) / 2, (y + y1) / 2, pDetail)
          plot(img, (x + x2) / 2, (y + y2) / 2, pDetail)
        end
      end
    end
  end

  -- 基础线:对每个"主菱形"(以 a+b 偶的顶点为上角)处理
  if o.centerCross or o.diagonals or o.cornerArcs then
    for b = bMin, bMax do
      for a = aMin, aMax do
        if (a + b) % 2 == 0 then
          local tx, ty = P(a, b)          -- 上角
          local cx, cy = P(a, b + 1)       -- 中心(奇顶点)
          if o.centerCross then
            plus(img, cx, cy, math.min(tw, th) / 6 + 1, pDetail)
          end
          if o.diagonals then
            -- 菱形的两条长轴(连对角):竖轴 上↔下、横轴 左↔右
            local bxx, byy = P(a, b + 2)
            local lxx, lyy = P(a - 1, b + 1)
            local rxx, ryy = P(a + 1, b + 1)
            line(img, tx, ty, bxx, byy, pDetail)
            line(img, lxx, lyy, rxx, ryy, pDetail)
          end
          if o.cornerArcs then
            -- iso 斜网格里圆弧意义不大,改用小菱形标记四角
            local s = math.max(math.floor(math.min(tw, th) / 6), 2)
            local corners = { {P(a, b)}, {P(a + 1, b + 1)}, {P(a, b + 2)}, {P(a - 1, b + 1)} }
            for _, c in ipairs(corners) do
              local px, py = c[1], c[2]
              line(img, px - s, py, px, py - s, pDetail)
              line(img, px, py - s, px + s, py, pDetail)
              line(img, px + s, py, px, py + s, pDetail)
              line(img, px, py + s, px - s, py, pDetail)
            end
          end
        end
      end
    end
  end
end

-- ---------------------------------------------------------------------
-- 核心:生成参考线图层(可被对话框或脚本直接调用)
--   o.mainColor / o.dualColor / o.detailColor 必须是 Color 对象
-- ---------------------------------------------------------------------
function DualGridGuides_Generate(o)
  local spr = app.sprite
  if not spr then
    if app.isUIAvailable then app.alert("请先打开一个精灵 (sprite)。") end
    return
  end

  local pMain   = toPixel(spr, o.mainColor)
  local pDual   = toPixel(spr, o.dualColor)
  local pDetail = toPixel(spr, o.detailColor)

  app.transaction("Generate Dual-Grid Guides", function()
    -- 删掉同名旧图层,实现"重画"
    for i = #spr.layers, 1, -1 do
      local L = spr.layers[i]
      if L.name == GUIDE_LAYER then spr:deleteLayer(L) end
    end

    local layer = spr:newLayer()
    layer.name    = GUIDE_LAYER
    layer.opacity = o.opacity or 200

    local img = Image(spr.width, spr.height, spr.colorMode)
    img:clear()

    if o.gridMode == "iso" then
      genIso(img, spr, o, pMain, pDual, pDetail)
    else
      genOrtho(img, spr, o, pMain, pDual, pDetail)
    end

    spr:newCel(layer, app.frame or spr.frames[1], img, Point(0, 0))
  end)

  if app.isUIAvailable then app.refresh() end
end

-- ---------------------------------------------------------------------
-- 对话框 UI
-- ---------------------------------------------------------------------
function DualGridGuides_Run()
  local spr = app.sprite
  if not spr then
    return app.alert("请先打开一个精灵 (sprite)。")
  end

  local grid = spr.gridBounds
  local dlg = Dialog{ title = "双网格参考线 Dual-Grid Guides" }

  dlg:combobox{
    id = "gridMode", label = "网格模式",
    option = "正交方形 (Orthogonal)",
    options = { "正交方形 (Orthogonal)", "等距菱形 (Isometric)" },
  }
  dlg:number{ id = "tileW", label = "格宽 Tile W", text = tostring(grid.width  > 0 and grid.width  or 32), decimals = 0 }
  dlg:number{ id = "tileH", label = "格高 Tile H", text = tostring(grid.height > 0 and grid.height or 32), decimals = 0 }
  dlg:number{ id = "offX",  label = "偏移 X",       text = "0", decimals = 0 }
  dlg:number{ id = "offY",  label = "偏移 Y",       text = "0", decimals = 0 }

  dlg:separator{ text = "参考线" }
  -- 让每个勾选框各占一行(否则会全部横向堆在一行,把窗口撑得超宽)
  dlg:check{ id = "dualGrid",    text = "半格偏移网格 (dual-grid)", selected = true }
  dlg:newrow()
  dlg:check{ id = "centerCross", text = "中心十字线",              selected = true }
  dlg:newrow()
  dlg:check{ id = "diagonals",   text = "对角斜线 / 菱形长轴",      selected = true }
  dlg:newrow()
  dlg:check{ id = "cornerArcs",  text = "转角圆弧 (正交)",          selected = true }
  dlg:newrow()
  dlg:check{ id = "midTicks",    text = "边中点刻度",              selected = true }
  dlg:newrow()
  dlg:check{ id = "dash",        text = "偏移网格用虚线",          selected = true }

  dlg:separator{ text = "外观" }
  dlg:color{ id = "mainColor",   label = "主网格",     color = Color{ r = 230, g = 60,  b = 60,  a = 255 } }
  dlg:color{ id = "dualColor",   label = "偏移网格",   color = Color{ r = 60,  g = 190, b = 255, a = 255 } }
  dlg:color{ id = "detailColor", label = "基础线",     color = Color{ r = 255, g = 220, b = 60,  a = 255 } }
  dlg:slider{ id = "opacity", label = "图层不透明度", min = 30, max = 255, value = 200 }

  dlg:separator{}
  dlg:button{ id = "ok", text = "生成 Generate", focus = true }
  dlg:button{ id = "cancel", text = "取消" }

  dlg:show{ wait = true }
  if not dlg.data.ok then return end

  local mode = string.find(dlg.data.gridMode, "Iso") and "iso" or "ortho"
  DualGridGuides_Generate{
    gridMode    = mode,
    tileW       = math.max(2, dlg.data.tileW),
    tileH       = math.max(2, dlg.data.tileH),
    offX        = dlg.data.offX,
    offY        = dlg.data.offY,
    dualGrid    = dlg.data.dualGrid,
    centerCross = dlg.data.centerCross,
    diagonals   = dlg.data.diagonals,
    cornerArcs  = dlg.data.cornerArcs,
    midTicks    = dlg.data.midTicks,
    dash        = dlg.data.dash,
    opacity     = dlg.data.opacity,
    mainColor   = dlg.data.mainColor,
    dualColor   = dlg.data.dualColor,
    detailColor = dlg.data.detailColor,
  }
end

-- ---------------------------------------------------------------------
-- 扩展入口(作为 .aseprite-extension 安装时由 Aseprite 调用)
-- 作为普通脚本(File ▸ Scripts)运行时,init 不存在 plugin,直接弹窗。
-- ---------------------------------------------------------------------
function init(plugin)
  plugin:newCommand{
    id      = "DualGridGuides",
    title   = "双网格参考线…",
    group   = "file_scripts", -- 出现在 File ▸ Scripts 菜单(官方有效 group)
    onclick = DualGridGuides_Run,
    onenabled = function() return app.sprite ~= nil end,
  }
end

function exit(plugin) end
