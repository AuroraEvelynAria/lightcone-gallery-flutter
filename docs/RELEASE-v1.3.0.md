# 光锥图库 v1.3.0 · Android + Windows

双端同步更新：Android 与 Windows 都带上这一轮的新功能与修复。

## 下载

| 平台 | 文件 |
|---|---|
| Android 8.0+（64 位 arm64，推荐） | `lightcone-gallery-android.apk`（约 20.6 MB） |
| Android 8.0+（32 位 armv7 备用） | `lightcone-gallery-android-armv7.apk`（约 18.5 MB） |
| Windows x64 | `lightcone-gallery-windows-x64.zip`（约 13.3 MB） |

> Android 包已按 ABI 拆分：主包只含 arm64-v8a，由原 universal 包 60 MB 精简到 20.6 MB；
> 32 位老设备请手动安装 armv7 备用包；模拟器用的 x86_64 不再分发。

## 这一版新增

### 双端
- **图库 Bing 式筛选**：方向（横 / 竖 / 方）、大小、主色调（九色）任意组合，chip 显示筛选摘要，后台渐进补算封面主色调。
- **标签组检索**：同义标签按中文规范名聚合（如 `Firefly` / `ホタル` / `ホタル(スターレイル)` / `流萤` → 「流萤」）。
  - 分类页聚合展示：中文名 + 别名 + 去重作品数；点组筛选全部写法
  - 搜索框输入中文 / 英文 / 日文任一写法，顶部出现「标签组」入口
  - 详情页 / 画师页点标签、标签画廊筛选均按组展开（组内 OR、组间 AND）
  - 标签下方中文小字（大小写变体与 `users入り` 后缀自动折叠）
- **毛玻璃效果**：底部导航与搜索框使用玻璃背景（设置 → 外观可关；桌面端自动降级为纯色）。
- **搜索框旁「以图搜图」入口**：一键用浏览器打开外部搜图站。
- 移除 predictive back 分叉，统一由应用自己的转场动画处理返回。

### Android
- **按画师整理目录**（设置 → 数据）：把 `Pictures/pixez` 根目录散落的 `{pid}_p{n}` 文件按本地元数据移进 `画师名_UID/` 子目录。
  - 移动前先创建数据库快照与回滚清单到「下载」
  - 系统弹一次写入授权（MediaStore `createWriteRequest`）
  - 移动后同步 `images` / `artworks` / `media_ids` 路径，收藏、评分、缩略图不丢
  - 缺画师元数据的文件自动跳过并在确认框提示

### Windows
- 桌面壁纸支持（`SystemParametersInfoW`），检视器 / 详情页一键设为主屏壁纸。
- 分享改为「复制图片到剪贴板」，可直接粘贴到聊天窗口或文件夹。
- 应用内检查更新支持 Windows：下载 zip 到「下载」文件夹并自动定位。
- 窗口标题栏跟随应用主题。
- 详情页 Esc 返回。
- 桌面端右键菜单增加「设为壁纸」。

## 安装 / 更新

- **Android**：正式签名，可直接覆盖安装；应用内「设置 → 关于 → 检查更新」下载 arm64 主包
  （32 位老设备请手动下载 armv7 备用包）。
- **Windows**：解压 zip 后运行 `lightcone_flutter.exe`；应用内检查更新会下载同名固定资产。
- 数据库 schema 保持 v12，与旧版及 Tauri 版数据兼容。

## 校验

```
71fe5543229acc036160ece62560f220dbd9afc1d02de6bea8fd9de1f15d251a  lightcone-gallery-android.apk
6290119c93be95bcfd6b863fa9281dc69335d182242426507fb059599f445b1a  lightcone-gallery-android-armv7.apk
b4d853d2cc31df0f5f9a7f272b46f4b8691216b2ffa02b6c60efb1dc86013304  lightcone-gallery-windows-x64.zip
```
