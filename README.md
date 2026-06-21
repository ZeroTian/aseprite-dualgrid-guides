# Dual-Grid Tile Guides · 双网格瓦片参考线生成器

一个 Aseprite 扩展,帮你画**四边无缝拼接**的 dual-grid 瓦片。装好后在 **File ▸ Scripts** 下多出两个命令:

1. **双网格参考线…** —— 通用的 dual-grid 辅助网格 + 基础线(支持 **正交方形 / 等距菱形**)。
2. **TileMapDual 16格模板…** —— 直接生成 Godot [TileMapDual](https://github.com/pablogila/TileMapDual) 插件要求的 **16 格 atlas 模板**辅助线:每格标出哪些角是"实",并画出圆润连接轮廓。

参考线都画在独立的 `Guides 参考线` 图层上,随时能隐藏 / 删除 / 一键重画,**不污染画面图层**。
配置会被记住(`plugin.preferences`),下次打开沿用上次设置。

| 通用网格·正交 | 通用网格·等距 | TileMapDual 16格模板 |
| :---: | :---: | :---: |
| ![ortho](docs/demo-ortho.png) | ![iso](docs/demo-iso.png) | ![template](docs/demo-template.png) |

---

## 什么是双网格(dual-grid)?

普通自动拼接(autotiling)一个 tile 要处理"四边四角"的所有组合,经典 blob 画法要画 **47** 个 tile。
**双网格**用**两套错开半格的网格**:逻辑网格标记每格是"地/水",显示网格平移半格,于是每个显示 tile 的**四个角**正好压在四个逻辑格**中心**上。每个 tile 只看自己 4 个角 → **只要 16 个 tile**。

代价:画的时候要盯着"半格偏移网格",保证相邻 tile 在**接缝处**对得上。这个插件就是把那套参考线自动铺好。

---

## 安装

1. 仓库目录运行 `./build.sh` 生成 `dualgrid-guides.aseprite-extension`(已附带,可跳过)。
2. Aseprite ▸ **Edit ▸ Preferences ▸ Extensions ▸ Add Extension**,选该文件。
3. **重启 Aseprite**。两个命令出现在 **File ▸ Scripts** 下。

> 更新版本时同样用 Add Extension 选新文件覆盖,然后重启。

---

## 用法一:通用辅助网格(双网格参考线…)

打开精灵 → 菜单调出对话框:

| 选项 | 说明 |
| --- | --- |
| **网格模式** | 正交方形 / 等距菱形 |
| **格宽 / 格高** | 一个 tile 的像素尺寸(默认读精灵的 Grid;等距常用 2:1,如 32×16) |
| **偏移 X / Y** | 整套网格的起始偏移 |
| **半格偏移网格** | 双网格核心,**建议常开** |
| **└ 偏移网格画成虚线** | 上一项的**样式子项**:把偏移网格画成虚线,和主网格更好区分 |
| **中心十字线** | 每格定心 |
| **对角斜线 / 菱形长轴** | 定斜面、走向(默认关) |
| **转角圆弧 (正交)** | 四角 1/4 圆弧,半径=半格,相邻格在边中点相接 → 圆润无缝(默认关) |
| **边中点刻度** | 标边中点,纹理穿缝不错位(默认关) |
| **三种颜色 / 不透明度** | 主网格 / 偏移网格 / 基础线分别配色 |

> 默认只开"网格 + 虚线偏移网格 + 中心十字",画面清爽。需要更多线再按需勾选。

---

## 用法二:TileMapDual 16 格模板(TileMapDual 16格模板…)

给 Godot 的 TileMapDual 画 tileset 时,16 个 tile 必须按**固定的 4×4 排列**,
每格代表一种"四角是地/不是地"的组合(全填在 col2,row1;空格在 col0,row3)。
本命令直接把这张排布的辅助线铺好:

- **标记每格的实心角** —— 小方块点出该格哪几个角是"地",照着画就不会放错格。
- **圆润连接轮廓** —— 画出地/空边界的圆润曲线参考(单角=1/4 弧,整边=中线,对角=两段弧)。
- **实角区域底色** —— 半透明填出实角区域,一眼看清地块形状(默认关)。

**建议**:新建画布尺寸 = `4 × 单格`(如单格 32 → 画布 128×128),`偏移 X/Y` 留 0,这样模板正好铺满。
画完把 `Guides 参考线` 图层隐藏/删除再导出即可,导出的图就能直接喂给 TileMapDual。

> 排布数据取自 TileMapDual 源码 `addons/TileMapDual/terrain_preset.gd` 的 SQUARE `Standard` 预设,
> 已与官方 `docs/reference_tileset_standard.png` 逐格核对一致。

---

## 画无缝 tile 的小贴士

- 纹理穿过 tile 边界时,尽量在**边中点**附近穿过,相邻 tile 才接得上。
- 转角用**统一半径**的圆弧(默认半格),拼接后曲线才顺。
- 画完多复制几份铺一圈测拼接。

## 开发

- 全部逻辑在单文件 `dualgrid-guides.lua`。核心函数:`DualGridGuides_Generate` / `DualGridTemplate_Generate`(可脚本直接调用,便于批处理/测试)。
- 重新打包:`./build.sh`。

## License

MIT © 2026 ZeroTian
