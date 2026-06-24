-- =====================================================================
-- Dual-Grid Tile Guides  (双网格瓦片参考线生成器)
-- 一个命令(File ▸ Scripts ▸ 双网格参考线…),面板里用「类型」切换:
--   · 正交网格 (Orthogonal)  —— 通用 dual-grid 网格 + 基础线
--   · 等距网格 (Isometric)   —— 视频里那种斜视角双网格(主网格+半格偏移)
--   · TileMapDual 瓦片模板    —— 正方形=给 Godot TileMapDual 画 16 格 tileset;
--                                等距=连贯地形「圆润海岸线」手绘参考(取地格并集轮廓,逆向自视频参考图)
--
-- 参考线画在独立的 "Guides 参考线" 图层上;可选放到最底层,且生成后不抢占当前图层。
-- 配置用 plugin.preferences 持久化,下次打开沿用。
--
-- 作者: ZeroTian · 许可: MIT · API: https://github.com/aseprite/api
-- TileMapDual 排布取自其 terrain_preset.gd(SQUARE 'Standard' 预设)
-- =====================================================================

local GUIDE_LAYER = "Guides 参考线"

----------------------------------------------------------------------
-- 低层绘制
----------------------------------------------------------------------
local function plot(img, x, y, pv)
  x = math.floor(x + 0.5); y = math.floor(y + 0.5)
  if x >= 0 and x < img.width and y >= 0 and y < img.height then img:drawPixel(x, y, pv) end
end

local function line(img, x0, y0, x1, y1, pv, dash)
  x0 = math.floor(x0 + 0.5); y0 = math.floor(y0 + 0.5)
  x1 = math.floor(x1 + 0.5); y1 = math.floor(y1 + 0.5)
  local dx = math.abs(x1 - x0); local dy = math.abs(y1 - y0)
  local sx = x0 < x1 and 1 or -1; local sy = y0 < y1 and 1 or -1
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

local function earc(img, cx, cy, rx, ry, a0, a1, pv)
  -- 采样数按弧长估算(∝ 半径 × 角跨度),并用线段连接相邻采样点 →
  -- 任何半径 / 角跨度都不会出现断点(此前"整圆小半径"步数不足会画成虚线,就是这里修的)
  local span = math.rad(math.abs(a1 - a0))
  local steps = math.max(math.ceil(math.max(rx, ry) * span), 8)
  local px, py
  for i = 0, steps do
    local a = math.rad(a0 + (a1 - a0) * i / steps)
    local x, y = cx + rx * math.cos(a), cy + ry * math.sin(a)
    if px then line(img, px, py, x, y, pv) else plot(img, x, y, pv) end
    px, py = x, y
  end
end

-- 过 m1,m2 两点、且【经过 p 点】的真圆弧(三点定圆)。用于圆润边界:
-- 让弧最深处恰好落在格心 C → 孤立格近似圆、鞍形两弧在 C 相吻(不交叉成"眼睛")、相邻格在边中点处接得上
local function arc3(img, ax, ay, bx, by, px, py, pv)
  local d = 2*(ax*(by-py) + bx*(py-ay) + px*(ay-by))
  if math.abs(d) < 1e-6 then line(img, ax, ay, bx, by, pv); return end   -- 三点共线→直线
  local a2 = ax*ax+ay*ay; local b2 = bx*bx+by*by; local p2 = px*px+py*py
  local ux = (a2*(by-py) + b2*(py-ay) + p2*(ay-by)) / d   -- 外心
  local uy = (a2*(px-bx) + b2*(ax-px) + p2*(bx-ax)) / d
  local r  = math.sqrt((ax-ux)^2 + (ay-uy)^2)
  local angA = math.deg(math.atan(ay-uy, ax-ux))
  local angB = math.deg(math.atan(by-uy, bx-ux))
  local angP = math.deg(math.atan(py-uy, px-ux))
  local function norm(x) while x<0 do x=x+360 end; while x>=360 do x=x-360 end; return x end
  local dB = norm(angB - angA); local dP = norm(angP - angA)   -- 选经过 p 那个方向扫描
  if dP <= dB then earc(img, ux,uy, r,r, angA, angA+dB, pv)
  else earc(img, ux,uy, r,r, angA, angA+dB-360, pv) end
end

local function plus(img, cx, cy, half, pv)
  line(img, cx - half, cy, cx + half, cy, pv); line(img, cx, cy - half, cx, cy + half, pv)
end

local function fillRect(img, x0, y0, x1, y1, pv)
  for y = math.floor(y0 + 0.5), math.floor(y1 + 0.5) do
    for x = math.floor(x0 + 0.5), math.floor(x1 + 0.5) do plot(img, x, y, pv) end
  end
end

-- 二次贝塞尔曲线(control 在 (cx,cy)):用来画菱形上的圆润边界
local function qbez(img, x0, y0, cx, cy, x1, y1, pv)
  local steps = math.max(math.floor((math.abs(x1 - x0) + math.abs(y1 - y0))), 16)
  for i = 0, steps do
    local t = i / steps; local u = 1 - t
    plot(img, u*u*x0 + 2*u*t*cx + t*t*x1, u*u*y0 + 2*u*t*cy + t*t*y1, pv)
  end
end

-- 圆弧:从 m1 到 m2 的圆润曲线,曲线中点正好【经过 toward 点】(即朝 toward 凸起)
local function qarc(img, m1x, m1y, m2x, m2y, tox, toy, pv)
  qbez(img, m1x, m1y, 2*tox - (m1x + m2x)/2, 2*toy - (m1y + m2y)/2, m2x, m2y, pv)
end

-- 填充凸四边形(按顺序给 4 个顶点);用于等距菱形里实角的"风筝形"区域底色
local function fillConvexQuad(img, x1,y1, x2,y2, x3,y3, x4,y4, pv)
  local minx = math.floor(math.min(x1,x2,x3,x4)); local maxx = math.ceil(math.max(x1,x2,x3,x4))
  local miny = math.floor(math.min(y1,y2,y3,y4)); local maxy = math.ceil(math.max(y1,y2,y3,y4))
  local function side(ax,ay,bx,by,px,py) return (bx-ax)*(py-ay) - (by-ay)*(px-ax) end
  for py = miny, maxy do
    for px = minx, maxx do
      local s1 = side(x1,y1,x2,y2,px,py); local s2 = side(x2,y2,x3,y3,px,py)
      local s3 = side(x3,y3,x4,y4,px,py); local s4 = side(x4,y4,x1,y1,px,py)
      if (s1>=0 and s2>=0 and s3>=0 and s4>=0) or (s1<=0 and s2<=0 and s3<=0 and s4<=0) then
        plot(img, px, py, pv)
      end
    end
  end
end

local function toPixel(spr, c)
  local mode = spr.colorMode
  if mode == ColorMode.RGB then return app.pixelColor.rgba(c.red, c.green, c.blue, c.alpha)
  elseif mode == ColorMode.GRAY then
    return app.pixelColor.graya(math.floor(0.299*c.red + 0.587*c.green + 0.114*c.blue + 0.5), c.alpha)
  else return c.index or 0 end
end

local function firstLine(off, step)
  local s = off % step; if s > 0 then s = s - step end; return s
end

----------------------------------------------------------------------
-- TileMapDual SQUARE 'Standard':layers[0][mask]=atlas(col,row);位 1=左上 2=右上 4=左下 8=右下
----------------------------------------------------------------------
local TMD_MASK_TO_COORD = {
  [0]={0,3},[1]={3,3},[2]={0,2},[3]={1,2},[4]={0,0},[5]={3,2},[6]={2,3},[7]={3,1},
  [8]={1,3},[9]={0,1},[10]={1,0},[11]={2,2},[12]={3,0},[13]={2,0},[14]={1,1},[15]={2,1},
}
local TMD_CELL = {}        -- 正方形:位 1=左上 2=右上 4=左下 8=右下
local TMD_CELL_ISO = {}    -- 等距:位 1=上 2=右 4=左 8=下(顺序取自 ISOMETRIC neighborhood)
for mask = 0, 15 do
  local cd = TMD_MASK_TO_COORD[mask]
  TMD_CELL[cd[1]] = TMD_CELL[cd[1]] or {}
  TMD_CELL[cd[1]][cd[2]] = { tl=(mask&1)~=0, tr=(mask&2)~=0, bl=(mask&4)~=0, br=(mask&8)~=0 }
  TMD_CELL_ISO[cd[1]] = TMD_CELL_ISO[cd[1]] or {}
  TMD_CELL_ISO[cd[1]][cd[2]] = { top=(mask&1)~=0, right=(mask&2)~=0, left=(mask&4)~=0, bottom=(mask&8)~=0 }
end

----------------------------------------------------------------------
-- 通用网格:正交
----------------------------------------------------------------------
local function genOrtho(img, spr, o, pMain, pDual, pDetail)
  local W, H = spr.width, spr.height
  local tw, th = o.tileW, o.tileH
  local ox, oy = o.offX or 0, o.offY or 0
  local x0 = firstLine(ox, tw); local y0 = firstLine(oy, th)

  local x = x0; while x <= W do line(img, x, 0, x, H-1, pMain); x = x + tw end
  local y = y0; while y <= H do line(img, 0, y, W-1, y, pMain); y = y + th end
  if o.dualGrid then
    x = x0 + tw/2; while x <= W do line(img, x, 0, x, H-1, pDual, o.dash and 2 or nil); x = x + tw end
    y = y0 + th/2; while y <= H do line(img, 0, y, W-1, y, pDual, o.dash and 2 or nil); y = y + th end
  end

  local cy = y0
  while cy < H do
    local cx = x0
    while cx < W do
      local l, t, r, b = cx, cy, cx + tw, cy + th
      local mx, my = cx + tw/2, cy + th/2
      if o.centerCross then plus(img, mx, my, math.min(tw, th)/6 + 1, pDetail) end
      if o.diagonals then line(img, l, t, r-1, b-1, pDetail); line(img, r-1, t, l, b-1, pDetail) end
      if o.cornerArcs then
        local rx, ry = tw/2, th/2
        earc(img, l, t, rx, ry,   0,  90, pDetail); earc(img, r, t, rx, ry,  90, 180, pDetail)
        earc(img, r, b, rx, ry, 180, 270, pDetail); earc(img, l, b, rx, ry, 270, 360, pDetail)
      end
      if o.midTicks then
        local s = 2
        line(img, mx, t-s, mx, t+s, pDetail); line(img, mx, b-s, mx, b+s, pDetail)
        line(img, l-s, my, l+s, my, pDetail); line(img, r-s, my, r+s, my, pDetail)
      end
      cx = cx + tw
    end
    cy = cy + th
  end
end

----------------------------------------------------------------------
-- 通用网格:等距菱形,铺满整个画布(a+b 偶=主网格,奇=偏移网格落在主菱形中心)— v1.3 画法
----------------------------------------------------------------------
local function genIso(img, spr, o, pMain, pDual, pDetail)
  local W, H = spr.width, spr.height
  local tw, th = o.tileW, o.tileH
  local ox, oy = o.offX or 0, o.offY or 0
  local hw, hh = tw/2, th/2
  local function P(a, b) return ox + a*hw, oy + b*hh end
  local aMin = math.floor(-ox/hw) - 2; local aMax = math.ceil((W-ox)/hw) + 2
  local bMin = math.floor(-oy/hh) - 2; local bMax = math.ceil((H-oy)/hh) + 2

  for b = bMin, bMax do
    for a = aMin, aMax do
      local odd = ((a + b) % 2 ~= 0)
      if (not odd) or o.dualGrid then
        local col = odd and pDual or pMain
        local dsh = (odd and o.dash) and 2 or nil
        local x, y = P(a, b)
        local x1, y1 = P(a+1, b+1); local x2, y2 = P(a-1, b+1)
        line(img, x, y, x1, y1, col, dsh); line(img, x, y, x2, y2, col, dsh)
        if o.midTicks then
          plot(img, (x+x1)/2, (y+y1)/2, pDetail); plot(img, (x+x2)/2, (y+y2)/2, pDetail)
        end
      end
    end
  end
  if o.centerCross or o.diagonals then
    for b = bMin, bMax do
      for a = aMin, aMax do
        if (a + b) % 2 == 0 then
          local tx, ty = P(a, b); local cx, cy = P(a, b+1)
          if o.centerCross then plus(img, cx, cy, math.min(tw, th)/6 + 1, pDetail) end
          if o.diagonals then
            local bxx, byy = P(a, b+2); local lxx, lyy = P(a-1, b+1); local rxx, ryy = P(a+1, b+1)
            line(img, tx, ty, bxx, byy, pDetail); line(img, lxx, lyy, rxx, ryy, pDetail)
          end
        end
      end
    end
  end
end

----------------------------------------------------------------------
-- TileMapDual 16 格模板
----------------------------------------------------------------------
local function cellRounded(img, x0, y0, tw, th, cell, pv)
  local tl, tr, bl, br = cell.tl, cell.tr, cell.bl, cell.br
  local rx, ry = tw/2, th/2
  local r, b = x0 + tw, y0 + th
  if (tl ~= tr) and (tl ~= bl) then earc(img, x0, y0, rx, ry,   0,  90, pv) end
  if (tr ~= tl) and (tr ~= br) then earc(img, r,  y0, rx, ry,  90, 180, pv) end
  if (br ~= tr) and (br ~= bl) then earc(img, r,  b,  rx, ry, 180, 270, pv) end
  if (bl ~= br) and (bl ~= tl) then earc(img, x0, b,  rx, ry, 270, 360, pv) end
  local n = (tl and 1 or 0)+(tr and 1 or 0)+(bl and 1 or 0)+(br and 1 or 0)
  if n == 2 then
    if (tl and tr) or (bl and br) then line(img, x0, y0+ry, r, y0+ry, pv)
    elseif (tl and bl) or (tr and br) then line(img, x0+rx, y0, x0+rx, b, pv) end
  end
end

local function genTemplate(img, spr, o, pGrid, pCorner, pOutline, pTint)
  local tw, th = o.tileW, o.tileH
  -- 4x4 atlas 整体居中(画布正中);offX/offY 仅作微调
  local ox = math.floor((spr.width  - 4*tw) / 2) + (o.offX or 0)
  local oy = math.floor((spr.height - 4*th) / 2) + (o.offY or 0)
  local inset = math.max(math.floor(math.min(tw, th)/8), 2)
  local dotR  = math.max(math.floor(math.min(tw, th)/10), 1)
  for col = 0, 3 do
    for row = 0, 3 do
      local x0, y0 = ox + col*tw, oy + row*th
      local r, b = x0 + tw, y0 + th
      local cell = TMD_CELL[col][row]
      if o.tint and pTint then
        if cell.tl then fillRect(img, x0, y0, x0+tw/2, y0+th/2, pTint) end
        if cell.tr then fillRect(img, x0+tw/2, y0, r, y0+th/2, pTint) end
        if cell.bl then fillRect(img, x0, y0+th/2, x0+tw/2, b, pTint) end
        if cell.br then fillRect(img, x0+tw/2, y0+th/2, r, b, pTint) end
      end
      if o.round then cellRounded(img, x0, y0, tw, th, cell, pOutline) end
      if o.dots then
        local function dot(cx, cy) fillRect(img, cx-dotR, cy-dotR, cx+dotR, cy+dotR, pCorner) end
        if cell.tl then dot(x0+inset, y0+inset) end
        if cell.tr then dot(r-inset,  y0+inset) end
        if cell.bl then dot(x0+inset, b-inset)  end
        if cell.br then dot(r-inset,  b-inset)  end
      end
      line(img, x0, y0, r, y0, pGrid); line(img, x0, b, r, b, pGrid)
      line(img, x0, y0, x0, b, pGrid); line(img, r, y0, r, b, pGrid)
    end
  end
end

-- 等距瓦片「圆润连接」参考(逆向 references/ref.png 整体参考线 + ref2.png 实际走线):
--   一张图叠四套参考(都用等距 2:1 菱形格点阵 V(p,q)=ox+(p-q)hw, oy+(p+q)hh):
--   ①「车道」格纹 —— 沿两条对角、每 1/4 格一条平行线,颜色循环 暗红(主网格)/蓝/白/绿(像参考的彩色平行带)
--   ② 主网格暗红描一遍 + 顶点亮红实心点
--   ③ 每格「构造圆」—— 内切等距圆:全部格画红虚线圆(每格=一个圆),"地"格再叠青实线圆
--   ④「实际走线」洋红轮廓 —— 取"地"格圆 ∪ 相邻外公切线胶囊 的并集边界 = 平滑圆润海岸线
--   ⑤ 青色凹角内弧 —— 在并集的凹角处倒角(参考里青色小弧)
-- 颜色为还原参考而内置固定色板;轮廓色用 pOutline(UI「圆润轮廓」,默认洋红)。

-- 实心椭圆点/圆盘(用于顶点点)
local function diskFill(img, cx, cy, rx, ry, pv)
  for yy = -math.ceil(ry), math.ceil(ry) do
    local t = 1 - (yy / ry) ^ 2
    if t >= 0 then
      local half = rx * math.sqrt(t)
      for xx = -math.ceil(half), math.ceil(half) do plot(img, cx + xx, cy + yy, pv) end
    end
  end
end

-- 虚线等距椭圆(构造圆):dash<=0 为实线
local function ellipseDash(img, cx, cy, rx, ry, pv, dash)
  local steps = math.max(math.ceil(math.max(rx, ry) * 2 * math.pi), 16)
  local px, py; local i = 0
  for k = 0, steps do
    local a = 2 * math.pi * k / steps
    local x, y = cx + rx * math.cos(a), cy + ry * math.sin(a)
    if px then
      if not dash or dash <= 0 or (i % (dash * 2)) < dash then line(img, px, py, x, y, pv) end
      i = i + 1
    end
    px, py = x, y
  end
end

-- 示意「地」形(通透铺开,贴 ref.png):几个孤立圆 + 三对相邻格(演示"圆润切线连接"),不糊成一坨
local function isoBlobSet(cx, cy)
  local rel = {
    { 0, -2 }, { 1, -2 },   -- 一对(切线连接)
    { -2, -1 },             -- 孤立
    { -2, 1 }, { -2, 2 },   -- 一对
    { 0, 0 }, { 1, 0 },     -- 一对
    { 2, -1 },              -- 孤立
    { -1, 2 },              -- 孤立
    { 2, 2 },               -- 孤立
  }
  local set = {}
  for _, p in ipairs(rel) do set[(cx + p[1]) .. "," .. (cy + p[2])] = true end
  return set
end

local function genTemplateIso(img, spr, o, pGrid, pCorner, pOutline, pTint)
  local tw, th = o.tileW, o.tileH
  local hw, hh = tw / 2, th / 2
  local W, H = spr.width, spr.height

  -- 固定参考色板
  local cGrid = toPixel(spr, Color{ r = 152, g = 22, b = 22 })    -- 暗红主网格(对齐参考红色档位~156)
  local cDot  = toPixel(spr, Color{ r = 252, g = 20, b = 20 })    -- 亮红顶点点 / 构造圆
  local cBlu  = toPixel(spr, Color{ r = 60,  g = 132, b = 252 })
  local cGrn  = toPixel(spr, Color{ r = 14,  g = 150, b = 14 })
  local cWht  = toPixel(spr, Color{ r = 205, g = 205, b = 205 })
  local cCyan = toPixel(spr, Color{ r = 60,  g = 210, b = 210 })  -- 青圆 / 凹角内弧
  local cTint = toPixel(spr, Color{ r = 18,  g = 34,  b = 52 })   -- 内部底色(深蓝)
  local cOut  = pOutline                                          -- 洋红轮廓(实际走线)
  local LANE  = { cGrid, cBlu, cWht, cGrn }                       -- 车道循环色(idx%4)

  -- 居中铺一片菱形点阵;G 自适应画布、留 ~2 格边距防溢出(Image #5 那种裁切就是 G 没留边)
  local G = math.max(3, math.min(6, math.floor(math.min((W - 2 * tw) / tw, (H - 2 * th) / th))))
  local ox = math.floor(W / 2) + (o.offX or 0)
  local oy = math.floor(H / 2 - G * hh) + (o.offY or 0)
  local function V(p, q) return ox + (p - q) * hw, oy + (p + q) * hh end       -- 菱形顶点
  local function Cc(p, q) return ox + (p - q) * hw, oy + (p + q + 1) * hh end  -- 格(p,q)中心
  local ccx, ccy = math.floor(G / 2), math.floor(G / 2)
  local land = isoBlobSet(ccx, ccy)
  do  -- 裁掉网格外的格,防止圆/连接画到画布外
    local pr = {}
    for key in pairs(land) do
      local p, q = key:match("(-?%d+),(-?%d+)"); p = tonumber(p); q = tonumber(q)
      if p >= 0 and p < G and q >= 0 and q < G then pr[key] = true end
    end
    land = pr
  end
  local function isLand(p, q) return land[p .. "," .. q] == true end

  -- ① 车道格纹:每 1/4 格一条平行线(两个对角方向),颜色按 idx%4
  for q4 = 0, G * 4 do
    local q = q4 / 4; local x0, y0 = V(0, q); local x1, y1 = V(G, q)
    line(img, x0, y0, x1, y1, LANE[(q4 % 4) + 1])
  end
  for p4 = 0, G * 4 do
    local p = p4 / 4; local x0, y0 = V(p, 0); local x1, y1 = V(p, G)
    line(img, x0, y0, x1, y1, LANE[(p4 % 4) + 1])
  end

  -- ② 主网格暗红再描一遍 + 顶点亮红实心点
  for q = 0, G do local x0, y0 = V(0, q); local x1, y1 = V(G, q); line(img, x0, y0, x1, y1, cGrid) end
  for p = 0, G do local x0, y0 = V(p, 0); local x1, y1 = V(p, G); line(img, x0, y0, x1, y1, cGrid) end
  local dotR = math.max(1, hh * 0.18)
  for p = 0, G do for q = 0, G do local x, y = V(p, q); diskFill(img, x, y, dotR, dotR * 0.7, cDot) end end

  local rx, ry = hw, hh                              -- 内切等距圆 = 半菱形(相邻略重叠→并集平滑)

  -- ③ 构造圆:只在"地"格画实线圆(红/青按格点奇偶交替,像 ref.png);不再每格都画 → 保持通透。开关 = o.dots
  if o.dots then
    for key in pairs(land) do
      local p, q = key:match("(-?%d+),(-?%d+)"); p = tonumber(p); q = tonumber(q)
      local x, y = Cc(p, q)
      ellipseDash(img, x, y, rx, ry, ((p + q) % 2 == 0) and cDot or cCyan, 0)
    end
  end

  if not o.round then return end   -- 不勾"圆润边界" = 不画连接线

  local cells = {}
  for key in pairs(land) do
    local pp, qq = key:match("(-?%d+),(-?%d+)"); cells[#cells + 1] = { tonumber(pp), tonumber(qq) }
  end

  -- ④「圆润连接」(ref.png 风格,默认):相邻"地"格之间画两条外公切线段(圆到圆那一段),
  --    不填充、不糊成一坨 → 圆各自清晰 + 细切线连成胶囊,网格全程可见,正是 ref.png 的通透画法。
  if (o.isoStyle or "ref") ~= "blob" then
    for _, c in ipairs(cells) do
      local p, q = c[1], c[2]; local x1, y1 = Cc(p, q)
      for _, d in ipairs({ { 1, 0 }, { 0, 1 } }) do
        if isLand(p + d[1], q + d[2]) then
          local x2, y2 = Cc(p + d[1], q + d[2])
          local dx, dy = x2 - x1, y2 - y1; local L = math.sqrt(dx * dx + dy * dy)
          local ux, uy = -dy / L, dx / L
          local rp = 1 / math.sqrt((ux / rx) ^ 2 + (uy / ry) ^ 2)
          line(img, x1 + rp * ux, y1 + rp * uy, x2 + rp * ux, y2 + rp * uy, cOut)
          line(img, x1 - rp * ux, y1 - rp * uy, x2 - rp * ux, y2 - rp * uy, cOut)
        end
      end
    end
    return
  end

  -- ④ 构造并集 MASK(blob 风格 = ref2.png):地格内切椭圆 ∪ 相邻外公切线胶囊 ∪ 2×2 核心四边形
  local cells = {}
  for key in pairs(land) do
    local p, q = key:match("(-?%d+),(-?%d+)"); cells[#cells + 1] = { tonumber(p), tonumber(q) }
  end
  local mask = {}
  local function setm(x, y)
    x = math.floor(x + 0.5); y = math.floor(y + 0.5)
    if x >= 0 and x < W and y >= 0 and y < H then mask[y * W + x] = true end
  end
  local function fillQuadMask(x1, y1, x2, y2, x3, y3, x4, y4)
    local minx = math.floor(math.min(x1, x2, x3, x4)); local maxx = math.ceil(math.max(x1, x2, x3, x4))
    local miny = math.floor(math.min(y1, y2, y3, y4)); local maxy = math.ceil(math.max(y1, y2, y3, y4))
    local function side(ax, ay, bx, by, px, py) return (bx - ax) * (py - ay) - (by - ay) * (px - ax) end
    for py = miny, maxy do for px = minx, maxx do
      local s1 = side(x1, y1, x2, y2, px, py); local s2 = side(x2, y2, x3, y3, px, py)
      local s3 = side(x3, y3, x4, y4, px, py); local s4 = side(x4, y4, x1, y1, px, py)
      if (s1 >= 0 and s2 >= 0 and s3 >= 0 and s4 >= 0) or (s1 <= 0 and s2 <= 0 and s3 <= 0 and s4 <= 0) then setm(px, py) end
    end end
  end
  for _, c in ipairs(cells) do                       -- 实心椭圆
    local cxp, cyp = Cc(c[1], c[2])
    for yy = -math.ceil(ry), math.ceil(ry) do
      local t = 1 - (yy / ry) ^ 2
      if t >= 0 then
        local half = rx * math.sqrt(t)
        for xx = -math.ceil(half), math.ceil(half) do setm(cxp + xx, cyp + yy) end
      end
    end
  end
  for _, c in ipairs(cells) do                       -- 相邻胶囊(只朝 右/下,避免重复)
    local p, q = c[1], c[2]; local x1, y1 = Cc(p, q)
    for _, d in ipairs({ { 1, 0 }, { 0, 1 } }) do
      if isLand(p + d[1], q + d[2]) then
        local x2, y2 = Cc(p + d[1], q + d[2])
        local dx, dy = x2 - x1, y2 - y1; local L = math.sqrt(dx * dx + dy * dy)
        local ux, uy = -dy / L, dx / L
        local rp = 1 / math.sqrt((ux / rx) ^ 2 + (uy / ry) ^ 2)
        fillQuadMask(x1 + rp*ux, y1 + rp*uy, x2 + rp*ux, y2 + rp*uy, x2 - rp*ux, y2 - rp*uy, x1 - rp*ux, y1 - rp*uy)
      end
    end
  end
  for _, c in ipairs(cells) do                       -- 2×2 全是"地"→ 填四圆心四边形补心
    local p, q = c[1], c[2]
    if isLand(p+1, q) and isLand(p, q+1) and isLand(p+1, q+1) then
      local ax, ay = Cc(p, q); local bx, by = Cc(p+1, q)
      local cx2, cy2 = Cc(p+1, q+1); local dx2, dy2 = Cc(p, q+1)
      fillQuadMask(ax, ay, bx, by, cx2, cy2, dx2, dy2)
    end
  end

  -- ⑤ 内部底色(可选 tint)
  if o.tint then
    for key in pairs(mask) do plot(img, key % W, math.floor(key / W), cTint) end
  end

  -- ⑥ 青色凹角内弧:顶点(p,q)周围 4 格恰 3 格是"地"→ 在空格那侧画小内弧倒角
  for p = 0, G do for q = 0, G do
    local around = { { p-1, q-1 }, { p, q-1 }, { p-1, q }, { p, q } }
    local fl = {}; local cnt = 0; local emptyIdx
    for i, a in ipairs(around) do fl[i] = isLand(a[1], a[2]); if fl[i] then cnt = cnt + 1 else emptyIdx = i end end
    if cnt == 3 then
      local ex, ey = Cc(around[emptyIdx][1], around[emptyIdx][2])
      local vx, vy = V(p, q)
      local ang = math.deg(math.atan(ey - vy, ex - vx))
      earc(img, vx, vy, hw * 0.5, hh * 0.5, ang - 70, ang + 70, cCyan)
    end
  end end

  -- ⑦「实际走线」洋红并集轮廓:mask 边界像素,压最上层(2px 加粗,繁忙参考里也醒目)
  for key in pairs(mask) do
    local x = key % W; local y = math.floor(key / W)
    local up = (y > 0) and mask[(y - 1) * W + x]
    local dn = (y < H - 1) and mask[(y + 1) * W + x]
    local lf = (x > 0) and mask[y * W + (x - 1)]
    local rt = (x < W - 1) and mask[y * W + (x + 1)]
    if not (up and dn and lf and rt) then
      plot(img, x, y, cOut); plot(img, x + 1, y, cOut); plot(img, x, y + 1, cOut)
    end
  end
end

----------------------------------------------------------------------
-- 公共:新建/重画 Guides 图层(layerPos: "bottom"|"top";不抢占当前图层)
----------------------------------------------------------------------
local function paintGuides(drawFn, layerPos)
  local spr = app.sprite
  if not spr then
    if app.isUIAvailable then app.alert("请先打开一个精灵 (sprite)。") end
    return
  end
  local prev = app.layer
  if prev and prev.name == GUIDE_LAYER then prev = nil end  -- 旧参考层会被删,别记它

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
    if layerPos == "bottom" then pcall(function() layer.stackIndex = 1 end) end
  end)

  if prev then pcall(function() app.layer = prev end) end  -- 还原活动图层
  if app.isUIAvailable then app.refresh() end
end

function DualGridGuides_Generate(o)
  paintGuides(function(spr, img, layer)
    layer.opacity = o.opacity or 200
    local pMain   = toPixel(spr, o.mainColor)
    local pDual   = toPixel(spr, o.dualColor)
    local pDetail = toPixel(spr, o.detailColor)
    if o.gridMode == "iso" then genIso(img, spr, o, pMain, pDual, pDetail)
    else genOrtho(img, spr, o, pMain, pDual, pDetail) end
  end, o.layerPos)
end

function DualGridTemplate_Generate(o)
  paintGuides(function(spr, img, layer)
    layer.opacity = o.opacity or 220
    local pGrid    = toPixel(spr, o.gridColor)
    local pCorner  = toPixel(spr, o.cornerColor)
    local pOutline = toPixel(spr, o.outlineColor)
    local tc = o.cornerColor
    local pTint = toPixel(spr, Color{ r=tc.red, g=tc.green, b=tc.blue, a=60 })
    if o.shape == "iso" then genTemplateIso(img, spr, o, pGrid, pCorner, pOutline, pTint)
    else genTemplate(img, spr, o, pGrid, pCorner, pOutline, pTint) end
  end, o.layerPos)
end

----------------------------------------------------------------------
-- 配置持久化
----------------------------------------------------------------------
local function store(plugin)
  if plugin and plugin.preferences then return plugin.preferences end
  _G.__DGG_STORE = _G.__DGG_STORE or {}
  return _G.__DGG_STORE
end
local function arr2color(a) return Color{ r=a[1], g=a[2], b=a[3], a=a[4] or 255 } end
local function color2arr(c) return { c.red, c.green, c.blue, c.alpha } end
local function pick(saved, key, default)
  if saved[key] ~= nil then return saved[key] end
  return default
end

----------------------------------------------------------------------
-- 合并面板
----------------------------------------------------------------------
function DualGridGuides_Run(plugin)
  local spr = app.sprite
  if not spr then return app.alert("请先打开一个精灵 (sprite)。") end
  local st = store(plugin)
  local s = st.panel or {}
  local grid = spr.gridBounds
  local defT = grid.width > 0 and grid.width or 32

  local TYPES = { "正交网格 (Orthogonal)", "等距网格 (铺满画布)", "TileMapDual 瓦片模板" }
  local guideIds = { "dualGrid","dash","centerCross","diagonals","cornerArcs","midTicks",
                     "sepLines","sepLook1","mainColor","dualColor","detailColor" }
  local tmplIds  = { "shape","isoStyle","dots","round","tint","sepTmpl","sepLook2","gridColor","cornerColor","outlineColor" }

  local dlg = Dialog{ title = "双网格参考线" }
  local built = false   -- 弹窗显示后才置 true;build 阶段不要动 bounds(那时 bounds 是空的会把窗推到左上角)
  local function setVis(ids, v) for _, id in ipairs(ids) do pcall(function() dlg:modify{ id=id, visible=v } end) end end
  local function relayout()
    -- 切换类型会改变高度;保持对话框【中心点不变】→ 视觉上重新居中,不跳到屏幕顶部
    local oldb = nil
    if built then local ok, b = pcall(function() return dlg.bounds end); if ok then oldb = b end end
    local isT = string.find(dlg.data.type, "模板") ~= nil
    setVis(guideIds, not isT); setVis(tmplIds, isT)
    if oldb and oldb.width and oldb.width > 0 then
      pcall(function()
        local nb = dlg.bounds
        local ccx, ccy = oldb.x + oldb.width/2, oldb.y + oldb.height/2
        dlg.bounds = Rectangle(math.floor(ccx - nb.width/2), math.floor(ccy - nb.height/2), nb.width, nb.height)
      end)
    end
  end

  dlg:combobox{ id="type", label="类型", option=pick(s,"type",TYPES[1]), options=TYPES, onchange=relayout }
  dlg:number{ id="tileW", label="单格宽", text=tostring(pick(s,"tileW",defT)), decimals=0 }
  dlg:number{ id="tileH", label="单格高", text=tostring(pick(s,"tileH",defT)), decimals=0 }
  dlg:number{ id="offX", label="偏移 X", text=tostring(pick(s,"offX",0)), decimals=0 }
  dlg:number{ id="offY", label="偏移 Y", text=tostring(pick(s,"offY",0)), decimals=0 }
  dlg:combobox{ id="layerPos", label="参考图层位置",
    option=pick(s,"layerPos","底部 (放最下面)"),
    options={ "底部 (放最下面)", "顶部 (盖在最上)" } }

  dlg:separator{ id="sepLines", text="参考线 (网格模式)" }
  dlg:check{ id="dualGrid",    text="半格偏移网格 (dual-grid)", selected=pick(s,"dualGrid",true) }
  dlg:newrow()
  dlg:check{ id="dash",        text="  └ 偏移网格画成虚线",   selected=pick(s,"dash",true) }
  dlg:newrow()
  dlg:check{ id="centerCross", text="中心十字线",            selected=pick(s,"centerCross",true) }
  dlg:newrow()
  dlg:check{ id="diagonals",   text="对角斜线 / 菱形长轴",    selected=pick(s,"diagonals",false) }
  dlg:newrow()
  dlg:check{ id="cornerArcs",  text="转角圆弧 (正交)",        selected=pick(s,"cornerArcs",false) }
  dlg:newrow()
  dlg:check{ id="midTicks",    text="边中点刻度",            selected=pick(s,"midTicks",false) }
  dlg:separator{ id="sepLook1", text="颜色 (网格模式)" }
  dlg:color{ id="mainColor",   label="主网格",   color=arr2color(pick(s,"mainColor",   {230,60,60,255})) }
  dlg:color{ id="dualColor",   label="偏移网格", color=arr2color(pick(s,"dualColor",   {60,190,255,255})) }
  dlg:color{ id="detailColor", label="基础线",   color=arr2color(pick(s,"detailColor", {255,220,60,255})) }

  dlg:separator{ id="sepTmpl", text="TileMapDual 模板" }
  dlg:combobox{ id="shape", label="瓦片形状", option=pick(s,"shape","正方形 (单格 NxN)"),
    options={ "正方形 (单格 NxN)", "等距菱形 (单格 2:1, 如 64x32)" } }
  dlg:combobox{ id="isoStyle", label="等距画法", option=pick(s,"isoStyle","通透 (ref.png)"),
    options={ "通透 (ref.png)", "连片 blob (ref2.png)" } }
  dlg:check{ id="dots",  text="标记每格的实心角",     selected=pick(s,"dots",true) }
  dlg:newrow()
  dlg:check{ id="round", text="圆润边界 (圆弧,视频那种)", selected=pick(s,"round",true) }
  dlg:newrow()
  dlg:check{ id="tint",  text="实角/地块底色填充", selected=pick(s,"tint",false) }
  dlg:separator{ id="sepLook2", text="颜色 (模板)" }
  dlg:color{ id="gridColor",    label="格线",     color=arr2color(pick(s,"gridColor",    {120,120,140,255})) }
  dlg:color{ id="cornerColor",  label="实角",     color=arr2color(pick(s,"cornerColor",  {90,200,120,255})) }
  dlg:color{ id="outlineColor", label="圆润轮廓", color=arr2color(pick(s,"outlineColor", {250,120,250,255})) }

  dlg:separator{}
  dlg:slider{ id="opacity", label="图层不透明度", min=30, max=255, value=pick(s,"opacity",200) }
  dlg:newrow()
  dlg:button{ id="ok", text="生成 Generate", focus=true }
  dlg:button{ id="cancel", text="取消" }

  relayout()        -- build 阶段:只切可见性,不动位置
  built = true      -- 之后(切换类型)才允许保持中心重定位
  dlg:show{ wait=true }
  if not dlg.data.ok then return end
  local d = dlg.data
  local isT = string.find(d.type, "模板") ~= nil
  local layerPos = string.find(d.layerPos, "顶部") and "top" or "bottom"
  local tw, th = math.max(2, d.tileW), math.max(2, d.tileH)

  st.panel = {
    type=d.type, tileW=tw, tileH=th, offX=d.offX, offY=d.offY, layerPos=d.layerPos,
    dualGrid=d.dualGrid, dash=d.dash, centerCross=d.centerCross, diagonals=d.diagonals,
    cornerArcs=d.cornerArcs, midTicks=d.midTicks,
    mainColor=color2arr(d.mainColor), dualColor=color2arr(d.dualColor), detailColor=color2arr(d.detailColor),
    shape=d.shape, isoStyle=d.isoStyle, dots=d.dots, round=d.round, tint=d.tint,
    gridColor=color2arr(d.gridColor), cornerColor=color2arr(d.cornerColor), outlineColor=color2arr(d.outlineColor),
    opacity=d.opacity,
  }

  if isT then
    DualGridTemplate_Generate{
      tileW=tw, tileH=th, offX=d.offX, offY=d.offY, layerPos=layerPos,
      shape = string.find(d.shape, "等距") and "iso" or "square",
      isoStyle = string.find(d.isoStyle or "", "blob") and "blob" or "ref",
      dots=d.dots, round=d.round, tint=d.tint,
      gridColor=d.gridColor, cornerColor=d.cornerColor, outlineColor=d.outlineColor, opacity=d.opacity,
    }
  else
    DualGridGuides_Generate{
      gridMode = string.find(d.type, "等距") and "iso" or "ortho",
      tileW=tw, tileH=th, offX=d.offX, offY=d.offY, layerPos=layerPos,
      dualGrid=d.dualGrid, dash=d.dash, centerCross=d.centerCross, diagonals=d.diagonals,
      cornerArcs=d.cornerArcs, midTicks=d.midTicks,
      mainColor=d.mainColor, dualColor=d.dualColor, detailColor=d.detailColor, opacity=d.opacity,
    }
  end
end

----------------------------------------------------------------------
-- 扩展入口:单个命令
----------------------------------------------------------------------
function init(plugin)
  plugin:newCommand{
    id = "DualGridGuides", title = "双网格参考线…", group = "file_scripts",
    onclick = function() DualGridGuides_Run(plugin) end,
    onenabled = function() return app.sprite ~= nil end,
  }
end

function exit(plugin) end
