-- =====================================================================
-- Dual-Grid Tile Guides  (双网格瓦片参考线生成器)
-- 两个 Aseprite 命令(File ▸ Scripts 下):
--   1) 双网格参考线…        —— 通用 dual-grid 辅助网格 + 基础线(正交/等距)
--   2) TileMapDual 16格模板… —— 直接生成 Godot TileMapDual 插件要求的 16 格模板辅助线
--
-- 参考线画在独立的 "Guides 参考线" 图层上,可随时隐藏/删除/一键重画。
-- 配置会被记住(plugin.preferences),下次打开沿用上次设置。
--
-- 作者: ZeroTian · 许可: MIT · API: https://github.com/aseprite/api
-- TileMapDual 排布取自其源码 terrain_preset.gd(SQUARE 'Standard' 预设)
-- =====================================================================

local GUIDE_LAYER = "Guides 参考线"

----------------------------------------------------------------------
-- 低层绘制(都直接操作一张 Image,坐标 = 图像局部坐标,越界自动裁掉)
----------------------------------------------------------------------
local function plot(img, x, y, pv)
  x = math.floor(x + 0.5); y = math.floor(y + 0.5)
  if x >= 0 and x < img.width and y >= 0 and y < img.height then
    img:drawPixel(x, y, pv)
  end
end

-- Bresenham 直线;dash>0 时画虚线
local function line(img, x0, y0, x1, y1, pv, dash)
  x0 = math.floor(x0 + 0.5); y0 = math.floor(y0 + 0.5)
  x1 = math.floor(x1 + 0.5); y1 = math.floor(y1 + 0.5)
  local dx = math.abs(x1 - x0); local dy = math.abs(y1 - y0)
  local sx = x0 < x1 and 1 or -1
  local sy = y0 < y1 and 1 or -1
  local err = dx - dy; local i = 0
  while true do
    if not dash or dash <= 0 or (i % (dash * 2)) < dash then plot(img, x0, y0, pv) end
    if x0 == x1 and y0 == y1 then break end
    local e2 = 2 * err
    if e2 > -dy then err = err - dy; x0 = x0 + sx end
    if e2 <  dx then err = err + dx; y0 = y0 + sy end
    i = i + 1
  end
end

-- 椭圆弧(角度制;rx/ry 不同即非圆。a 度: 0=+x, 90=+y[向下])
local function earc(img, cx, cy, rx, ry, a0, a1, pv)
  local steps = math.max(math.floor(math.max(rx, ry) * 4), 12)
  for i = 0, steps do
    local a = math.rad(a0 + (a1 - a0) * i / steps)
    plot(img, cx + rx * math.cos(a), cy + ry * math.sin(a), pv)
  end
end

local function plus(img, cx, cy, half, pv)
  line(img, cx - half, cy, cx + half, cy, pv)
  line(img, cx, cy - half, cx, cy + half, pv)
end

local function fillRect(img, x0, y0, x1, y1, pv)
  for y = math.floor(y0 + 0.5), math.floor(y1 + 0.5) do
    for x = math.floor(x0 + 0.5), math.floor(x1 + 0.5) do plot(img, x, y, pv) end
  end
end

-- Color → 当前色彩模式下的整数像素值
local function toPixel(spr, c)
  local mode = spr.colorMode
  if mode == ColorMode.RGB then
    return app.pixelColor.rgba(c.red, c.green, c.blue, c.alpha)
  elseif mode == ColorMode.GRAY then
    local g = math.floor(0.299 * c.red + 0.587 * c.green + 0.114 * c.blue + 0.5)
    return app.pixelColor.graya(g, c.alpha)
  else
    return c.index or 0
  end
end

-- 让网格起点对齐到 off (mod step),并从 <=0 开始,保证左/上也铺满
local function firstLine(off, step)
  local s = off % step
  if s > 0 then s = s - step end
  return s
end

----------------------------------------------------------------------
-- TileMapDual SQUARE 'Standard' 预设
--   layers[0][mask] = atlas (col,row);掩码位:1=左上 2=右上 4=左下 8=右下
--   mask 0 = 空格(bg 0,3) ; mask 15 = 全填(fg 2,1)
----------------------------------------------------------------------
local TMD_MASK_TO_COORD = {
  [0]={0,3},[1]={3,3},[2]={0,2},[3]={1,2},[4]={0,0},[5]={3,2},[6]={2,3},[7]={3,1},
  [8]={1,3},[9]={0,1},[10]={1,0},[11]={2,2},[12]={3,0},[13]={2,0},[14]={1,1},[15]={2,1},
}
-- 反查表:TMD_CELL[col][row] = { tl=, tr=, bl=, br= }(该格哪几个角是"实")
local TMD_CELL = {}
for mask = 0, 15 do
  local cd = TMD_MASK_TO_COORD[mask]
  TMD_CELL[cd[1]] = TMD_CELL[cd[1]] or {}
  TMD_CELL[cd[1]][cd[2]] = {
    tl = (mask & 1) ~= 0, tr = (mask & 2) ~= 0,
    bl = (mask & 4) ~= 0, br = (mask & 8) ~= 0,
  }
end

----------------------------------------------------------------------
-- 通用辅助网格:正交
----------------------------------------------------------------------
local function genOrtho(img, spr, o, pMain, pDual, pDetail)
  local W, H = spr.width, spr.height
  local tw, th = o.tileW, o.tileH
  local ox, oy = o.offX or 0, o.offY or 0
  local x0 = firstLine(ox, tw); local y0 = firstLine(oy, th)

  local x = x0; while x <= W do line(img, x, 0, x, H - 1, pMain); x = x + tw end
  local y = y0; while y <= H do line(img, 0, y, W - 1, y, pMain); y = y + th end

  if o.dualGrid then
    x = x0 + tw / 2
    while x <= W do line(img, x, 0, x, H - 1, pDual, o.dash and 2 or nil); x = x + tw end
    y = y0 + th / 2
    while y <= H do line(img, 0, y, W - 1, y, pDual, o.dash and 2 or nil); y = y + th end
  end

  local cy = y0
  while cy < H do
    local cx = x0
    while cx < W do
      local l, t, r, b = cx, cy, cx + tw, cy + th
      local mx, my = cx + tw / 2, cy + th / 2
      if o.centerCross then plus(img, mx, my, math.min(tw, th) / 6 + 1, pDetail) end
      if o.diagonals then
        line(img, l, t, r - 1, b - 1, pDetail); line(img, r - 1, t, l, b - 1, pDetail)
      end
      if o.cornerArcs then
        local rx, ry = tw / 2, th / 2
        earc(img, l, t, rx, ry,   0,  90, pDetail)
        earc(img, r, t, rx, ry,  90, 180, pDetail)
        earc(img, r, b, rx, ry, 180, 270, pDetail)
        earc(img, l, b, rx, ry, 270, 360, pDetail)
      end
      if o.midTicks then           -- 只画小刻度,不再额外点中心点(避免重复)
        local s = 2
        line(img, mx, t - s, mx, t + s, pDetail)
        line(img, mx, b - s, mx, b + s, pDetail)
        line(img, l - s, my, l + s, my, pDetail)
        line(img, r - s, my, r + s, my, pDetail)
      end
      cx = cx + tw
    end
    cy = cy + th
  end
end

----------------------------------------------------------------------
-- 通用辅助网格:等距菱形
--   顶点 (a,b): x=ox+a*tw/2, y=oy+b*th/2;a+b 偶=主网格,奇=偏移网格(主菱形中心)
----------------------------------------------------------------------
local function genIso(img, spr, o, pMain, pDual, pDetail)
  local W, H = spr.width, spr.height
  local tw, th = o.tileW, o.tileH
  local ox, oy = o.offX or 0, o.offY or 0
  local hw, hh = tw / 2, th / 2
  local function P(a, b) return ox + a * hw, oy + b * hh end

  local aMin = math.floor(-ox / hw) - 2; local aMax = math.ceil((W - ox) / hw) + 2
  local bMin = math.floor(-oy / hh) - 2; local bMax = math.ceil((H - oy) / hh) + 2

  for b = bMin, bMax do
    for a = aMin, aMax do
      local odd = ((a + b) % 2 ~= 0)
      if (not odd) or o.dualGrid then
        local col = odd and pDual or pMain
        local dsh = (odd and o.dash) and 2 or nil
        local x, y = P(a, b)
        local x1, y1 = P(a + 1, b + 1); local x2, y2 = P(a - 1, b + 1)
        line(img, x, y, x1, y1, col, dsh)
        line(img, x, y, x2, y2, col, dsh)
        if o.midTicks then
          plot(img, (x + x1) / 2, (y + y1) / 2, pDetail)
          plot(img, (x + x2) / 2, (y + y2) / 2, pDetail)
        end
      end
    end
  end

  if o.centerCross or o.diagonals then
    for b = bMin, bMax do
      for a = aMin, aMax do
        if (a + b) % 2 == 0 then
          local tx, ty = P(a, b); local cx, cy = P(a, b + 1)
          if o.centerCross then plus(img, cx, cy, math.min(tw, th) / 6 + 1, pDetail) end
          if o.diagonals then
            local bxx, byy = P(a, b + 2)
            local lxx, lyy = P(a - 1, b + 1); local rxx, ryy = P(a + 1, b + 1)
            line(img, tx, ty, bxx, byy, pDetail)
            line(img, lxx, lyy, rxx, ryy, pDetail)
          end
        end
      end
    end
  end
end

----------------------------------------------------------------------
-- TileMapDual 16 格模板
----------------------------------------------------------------------
-- 一格的圆润连接轮廓:对每个"与两条边邻角都不同"的角画 1/4 椭圆弧;
-- 整条边被填(相邻两角同实)时画中线直段。所有 16 种组合都正确。
local function cellRounded(img, x0, y0, tw, th, cell, pv)
  local tl, tr, bl, br = cell.tl, cell.tr, cell.bl, cell.br
  local rx, ry = tw / 2, th / 2
  local r, b = x0 + tw, y0 + th
  -- 角邻居: TL=(tr,bl) TR=(tl,br) BR=(tr,bl) BL=(br,tl)
  if (tl ~= tr) and (tl ~= bl) then earc(img, x0, y0, rx, ry,   0,  90, pv) end
  if (tr ~= tl) and (tr ~= br) then earc(img, r,  y0, rx, ry,  90, 180, pv) end
  if (br ~= tr) and (br ~= bl) then earc(img, r,  b,  rx, ry, 180, 270, pv) end
  if (bl ~= br) and (bl ~= tl) then earc(img, x0, b,  rx, ry, 270, 360, pv) end
  local n = (tl and 1 or 0) + (tr and 1 or 0) + (bl and 1 or 0) + (br and 1 or 0)
  if n == 2 then
    if (tl and tr) or (bl and br) then           -- 上/下整边实 → 水平中线
      line(img, x0, y0 + ry, r, y0 + ry, pv)
    elseif (tl and bl) or (tr and br) then        -- 左/右整边实 → 垂直中线
      line(img, x0 + rx, y0, x0 + rx, b, pv)
    end
  end
end

local function genTemplate(img, spr, o, pGrid, pCorner, pOutline, pTint)
  local tw, th = o.tileW, o.tileH
  local ox, oy = o.offX or 0, o.offY or 0
  local inset = math.max(math.floor(math.min(tw, th) / 8), 2)
  local dotR  = math.max(math.floor(math.min(tw, th) / 10), 1)

  for col = 0, 3 do
    for row = 0, 3 do
      local x0, y0 = ox + col * tw, oy + row * th
      local r, b = x0 + tw, y0 + th
      local cell = TMD_CELL[col][row]

      -- 实角区域底色(可选,半透明)
      if o.tint and pTint then
        if cell.tl then fillRect(img, x0, y0, x0 + tw / 2, y0 + th / 2, pTint) end
        if cell.tr then fillRect(img, x0 + tw / 2, y0, r, y0 + th / 2, pTint) end
        if cell.bl then fillRect(img, x0, y0 + th / 2, x0 + tw / 2, b, pTint) end
        if cell.br then fillRect(img, x0 + tw / 2, y0 + th / 2, r, b, pTint) end
      end
      -- 圆润连接轮廓
      if o.round then cellRounded(img, x0, y0, tw, th, cell, pOutline) end
      -- 标记实心角(小方块,稍微内缩)
      if o.dots then
        local function dot(cx, cy) fillRect(img, cx - dotR, cy - dotR, cx + dotR, cy + dotR, pCorner) end
        if cell.tl then dot(x0 + inset, y0 + inset) end
        if cell.tr then dot(r - inset,  y0 + inset) end
        if cell.bl then dot(x0 + inset, b - inset)  end
        if cell.br then dot(r - inset,  b - inset)  end
      end
      -- 格子边框(最后画,压在最上)
      line(img, x0, y0, r, y0, pGrid); line(img, x0, b, r, b, pGrid)
      line(img, x0, y0, x0, b, pGrid); line(img, r, y0, r, b, pGrid)
    end
  end
end

----------------------------------------------------------------------
-- 公共:新建/重画 Guides 图层
----------------------------------------------------------------------
local function paintGuides(drawFn)
  local spr = app.sprite
  if not spr then
    if app.isUIAvailable then app.alert("请先打开一个精灵 (sprite)。") end
    return
  end
  app.transaction("Dual-Grid Guides", function()
    for i = #spr.layers, 1, -1 do
      if spr.layers[i].name == GUIDE_LAYER then spr:deleteLayer(spr.layers[i]) end
    end
    local layer = spr:newLayer()
    layer.name = GUIDE_LAYER
    local img = Image(spr.width, spr.height, spr.colorMode)
    img:clear()
    drawFn(spr, img, layer)
    spr:newCel(layer, app.frame or spr.frames[1], img, Point(0, 0))
  end)
  if app.isUIAvailable then app.refresh() end
end

-- 通用辅助网格(o.mainColor/dualColor/detailColor 为 Color)
function DualGridGuides_Generate(o)
  paintGuides(function(spr, img, layer)
    layer.opacity = o.opacity or 200
    local pMain   = toPixel(spr, o.mainColor)
    local pDual   = toPixel(spr, o.dualColor)
    local pDetail = toPixel(spr, o.detailColor)
    if o.gridMode == "iso" then genIso(img, spr, o, pMain, pDual, pDetail)
    else genOrtho(img, spr, o, pMain, pDual, pDetail) end
  end)
end

-- TileMapDual 模板(o.gridColor/cornerColor/outlineColor 为 Color)
function DualGridTemplate_Generate(o)
  paintGuides(function(spr, img, layer)
    layer.opacity = o.opacity or 220
    local pGrid    = toPixel(spr, o.gridColor)
    local pCorner  = toPixel(spr, o.cornerColor)
    local pOutline = toPixel(spr, o.outlineColor)
    local tc = o.cornerColor
    local pTint = toPixel(spr, Color{ r = tc.red, g = tc.green, b = tc.blue, a = 60 })
    genTemplate(img, spr, o, pGrid, pCorner, pOutline, pTint)
  end)
end

----------------------------------------------------------------------
-- 配置持久化(plugin.preferences;无插件时退化为会话内全局表)
----------------------------------------------------------------------
local function store(plugin)
  if plugin and plugin.preferences then return plugin.preferences end
  _G.__DGG_STORE = _G.__DGG_STORE or {}
  return _G.__DGG_STORE
end
local function arr2color(a) return Color{ r = a[1], g = a[2], b = a[3], a = a[4] or 255 } end
local function color2arr(c) return { c.red, c.green, c.blue, c.alpha } end
local function pick(saved, key, default)
  if saved[key] ~= nil then return saved[key] end
  return default
end

----------------------------------------------------------------------
-- 对话框 1:通用辅助网格
----------------------------------------------------------------------
function DualGridGuides_Run(plugin)
  local spr = app.sprite
  if not spr then return app.alert("请先打开一个精灵 (sprite)。") end
  local st = store(plugin)
  local s = st.guides or {}
  local grid = spr.gridBounds

  local dlg = Dialog{ title = "双网格参考线" }
  dlg:combobox{ id = "gridMode", label = "网格模式",
    option = pick(s, "gridMode", "正交方形 (Orthogonal)"),
    options = { "正交方形 (Orthogonal)", "等距菱形 (Isometric)" } }
  dlg:number{ id = "tileW", label = "格宽 Tile W",
    text = tostring(pick(s, "tileW", grid.width  > 0 and grid.width  or 32)), decimals = 0 }
  dlg:number{ id = "tileH", label = "格高 Tile H",
    text = tostring(pick(s, "tileH", grid.height > 0 and grid.height or 32)), decimals = 0 }
  dlg:number{ id = "offX", label = "偏移 X", text = tostring(pick(s, "offX", 0)), decimals = 0 }
  dlg:number{ id = "offY", label = "偏移 Y", text = tostring(pick(s, "offY", 0)), decimals = 0 }

  dlg:separator{ text = "参考线" }
  dlg:check{ id = "dualGrid",    text = "半格偏移网格 (dual-grid)", selected = pick(s, "dualGrid", true) }
  dlg:newrow()
  dlg:check{ id = "dash",        text = "  └ 偏移网格画成虚线",     selected = pick(s, "dash", true) }
  dlg:newrow()
  dlg:check{ id = "centerCross", text = "中心十字线",              selected = pick(s, "centerCross", true) }
  dlg:newrow()
  dlg:check{ id = "diagonals",   text = "对角斜线 / 菱形长轴",      selected = pick(s, "diagonals", false) }
  dlg:newrow()
  dlg:check{ id = "cornerArcs",  text = "转角圆弧 (正交)",          selected = pick(s, "cornerArcs", false) }
  dlg:newrow()
  dlg:check{ id = "midTicks",    text = "边中点刻度",              selected = pick(s, "midTicks", false) }

  dlg:separator{ text = "外观" }
  dlg:color{ id = "mainColor",   label = "主网格",   color = arr2color(pick(s, "mainColor",   {230,60,60,255})) }
  dlg:color{ id = "dualColor",   label = "偏移网格", color = arr2color(pick(s, "dualColor",   {60,190,255,255})) }
  dlg:color{ id = "detailColor", label = "基础线",   color = arr2color(pick(s, "detailColor", {255,220,60,255})) }
  dlg:slider{ id = "opacity", label = "图层不透明度", min = 30, max = 255, value = pick(s, "opacity", 200) }
  dlg:separator{}
  dlg:button{ id = "ok", text = "生成 Generate", focus = true }
  dlg:button{ id = "cancel", text = "取消" }

  dlg:show{ wait = true }
  if not dlg.data.ok then return end
  local d = dlg.data

  st.guides = {
    gridMode = d.gridMode, tileW = math.max(2, d.tileW), tileH = math.max(2, d.tileH),
    offX = d.offX, offY = d.offY,
    dualGrid = d.dualGrid, dash = d.dash, centerCross = d.centerCross,
    diagonals = d.diagonals, cornerArcs = d.cornerArcs, midTicks = d.midTicks,
    mainColor = color2arr(d.mainColor), dualColor = color2arr(d.dualColor),
    detailColor = color2arr(d.detailColor), opacity = d.opacity,
  }

  DualGridGuides_Generate{
    gridMode = string.find(d.gridMode, "Iso") and "iso" or "ortho",
    tileW = math.max(2, d.tileW), tileH = math.max(2, d.tileH), offX = d.offX, offY = d.offY,
    dualGrid = d.dualGrid, dash = d.dash, centerCross = d.centerCross,
    diagonals = d.diagonals, cornerArcs = d.cornerArcs, midTicks = d.midTicks,
    mainColor = d.mainColor, dualColor = d.dualColor, detailColor = d.detailColor,
    opacity = d.opacity,
  }
end

----------------------------------------------------------------------
-- 对话框 2:TileMapDual 16 格模板
----------------------------------------------------------------------
function DualGridTemplate_Run(plugin)
  local spr = app.sprite
  if not spr then return app.alert("请先打开一个精灵 (sprite)。") end
  local st = store(plugin)
  local s = st.template or {}
  local grid = spr.gridBounds
  local defT = grid.width > 0 and grid.width or 16

  local dlg = Dialog{ title = "TileMapDual 16格模板" }
  dlg:label{ label = "用途", text = "生成 4×4 atlas 的实角/圆润参考" }
  dlg:label{ label = "建议", text = "画布尺寸 = 4 × 单格" }
  dlg:number{ id = "tileW", label = "单格宽", text = tostring(pick(s, "tileW", defT)), decimals = 0 }
  dlg:number{ id = "tileH", label = "单格高", text = tostring(pick(s, "tileH", defT)), decimals = 0 }
  dlg:number{ id = "offX", label = "偏移 X", text = tostring(pick(s, "offX", 0)), decimals = 0 }
  dlg:number{ id = "offY", label = "偏移 Y", text = tostring(pick(s, "offY", 0)), decimals = 0 }

  dlg:separator{ text = "内容" }
  dlg:check{ id = "dots",  text = "标记每格的实心角",   selected = pick(s, "dots", true) }
  dlg:newrow()
  dlg:check{ id = "round", text = "圆润连接轮廓",       selected = pick(s, "round", true) }
  dlg:newrow()
  dlg:check{ id = "tint",  text = "实角区域底色(半透明)", selected = pick(s, "tint", false) }

  dlg:separator{ text = "外观" }
  dlg:color{ id = "gridColor",    label = "格线",   color = arr2color(pick(s, "gridColor",    {120,120,140,255})) }
  dlg:color{ id = "cornerColor",  label = "实角",   color = arr2color(pick(s, "cornerColor",  {90,200,120,255})) }
  dlg:color{ id = "outlineColor", label = "圆润轮廓", color = arr2color(pick(s, "outlineColor", {255,210,70,255})) }
  dlg:slider{ id = "opacity", label = "图层不透明度", min = 30, max = 255, value = pick(s, "opacity", 220) }
  dlg:separator{}
  dlg:button{ id = "ok", text = "生成 Generate", focus = true }
  dlg:button{ id = "cancel", text = "取消" }

  dlg:show{ wait = true }
  if not dlg.data.ok then return end
  local d = dlg.data

  st.template = {
    tileW = math.max(2, d.tileW), tileH = math.max(2, d.tileH), offX = d.offX, offY = d.offY,
    dots = d.dots, round = d.round, tint = d.tint,
    gridColor = color2arr(d.gridColor), cornerColor = color2arr(d.cornerColor),
    outlineColor = color2arr(d.outlineColor), opacity = d.opacity,
  }

  DualGridTemplate_Generate{
    tileW = math.max(2, d.tileW), tileH = math.max(2, d.tileH), offX = d.offX, offY = d.offY,
    dots = d.dots, round = d.round, tint = d.tint,
    gridColor = d.gridColor, cornerColor = d.cornerColor, outlineColor = d.outlineColor,
    opacity = d.opacity,
  }
end

----------------------------------------------------------------------
-- 扩展入口:注册两个命令到 File ▸ Scripts
----------------------------------------------------------------------
function init(plugin)
  plugin:newCommand{
    id = "DualGridGuides", title = "双网格参考线…", group = "file_scripts",
    onclick = function() DualGridGuides_Run(plugin) end,
    onenabled = function() return app.sprite ~= nil end,
  }
  plugin:newCommand{
    id = "DualGridTemplate", title = "TileMapDual 16格模板…", group = "file_scripts",
    onclick = function() DualGridTemplate_Run(plugin) end,
    onenabled = function() return app.sprite ~= nil end,
  }
end

function exit(plugin) end
