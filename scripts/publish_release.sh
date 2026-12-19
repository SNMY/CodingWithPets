#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

VER="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT/dist/PrismPet.app/Contents/Info.plist" 2>/dev/null || echo "7.11.0")"
TAG="v${VER}"
DMG_FILENAME="PrismPet-${TAG}-Universal.dmg"
DMG="$ROOT/dist/${DMG_FILENAME}"

if [[ ! -f "$DMG" ]]; then
  bash "$ROOT/scripts/package_dmg.sh"
fi

ORIGIN_URL="$(git remote get-url origin 2>/dev/null || echo "https://github.com/SNMY/CodingWithPets.git")"
REPO_SLUG="$(echo "$ORIGIN_URL" | sed -E 's#^.*github\.com[:/]([^/]+/[^/.]+)(\.git)?$#\1#')"

echo "[1/3] Pushing main branch & tag ${TAG} to ${REPO_SLUG}..."
git push -u origin main
git tag -f "$TAG"
git push -f origin "$TAG"

if ! command -v gh >/dev/null 2>&1; then
  echo "⚠️ 未检测到 GitHub CLI (gh)。代码与 Tag 已推送成功；请前往 https://github.com/${REPO_SLUG}/releases/new 手动上传 $DMG"
  exit 0
fi

echo "[2/3] Preparing release notes..."
NOTES_FILE="$(mktemp "${TMPDIR:-/tmp}/prismpet_release.XXXXXX.md")"
trap 'rm -f "$NOTES_FILE"' EXIT

sed -e "s/__TAG__/${TAG}/g" -e "s/__DMG__/${DMG_FILENAME}/g" > "$NOTES_FILE" <<'MD'
## ✨ PrismPet __TAG__ — 零命令行通用拖拽安装版

专为 **Antigravity / DeepSeek Harness (DSH) / TRAE** 打造的 macOS 原生多宿主双栖灵宠剧场、拟物三角钢琴与护眼主题伴侣（原生同时支持 **Apple Silicon M 系列** 与 **Intel** Mac，macOS 13.0+）。

### 🚀 本次更新亮点 (__TAG__)
- **🎨 3 套全新精绘高清画风（`mochi` 软团子 / `bot` 胶囊机 / `mech` 合金机）**：
  - 新增 360 帧 `160×160` WebP 高清画风包（按需懒加载，`dist/PrismPet.app` 总体积仅 9.2 MB），可在「🎨 主题与律动」自由切换；其余 3 套风格（油画棒/水墨/速写）后续补全后自动解锁。
- **🧩 自定义灵宠全面升级为独立混编实体 + 框内毛玻璃导入器**：
  - 从全局画风拆分为独立灵宠实体，支持在 Tab 1「✨ 我的自定义灵宠」直接查看缩略图、真实命名、**在线重命名（✎）/ 删除（🗑）**、设为**主宠**或与内置 20 宠**自由混编上场**，并同步修正「已上场 / 多选伙伴」数量统计。
  - 新增框内毛玻璃 3×2 姿势表 / 1–6 张散图导入器（本地零联网），WebSocket 消息上限提升至 **16 MB**、前端自动 WebP 压缩 + 10s 超时兜底（告别大图卡死），并修复 `normalizeFrames` 缩放基准（对齐内置 `storybook` 90% 高度占比）。
- **📊 手账统计准确性修复（StatsStore v2）与 UI 精修**：
  - 移除历史 `brain/` 回填（不再误算安装前天数），新增远程开发机 `uiTurn` 计数与 30s 防重；无本机 Token 数据时诚实显示 `—` 与说明。
  - 修复 Popover 顶栏 `✕` 溢出、`🔥 连续 N 天` 换行、双滚动条冲突，以及 24 小时 / 近 7 天柱状图 X 轴基线对齐。
- **🤝 TRAE CN / TRAE 适配（MVP）与多宿主统一架构**：
  - 支持直接挂载到 **TRAE CN**（`cn.trae.app`）与 **TRAE** 主聊天输入框（保留原生外观，不注入 Antigravity 静态主题与 Gemini 额度条；完整共享 20 宠剧场、原声三角钢琴、双主题 5 阶成长装扮、浇水动效与本地统计手账）。
  - 后端重构为统一 `hostClients: [HostAppKind: CDPClient]` 多宿主管理，菜单栏按已安装/已连接宿主动态展示一键启动与连接状态。
  - **智能图标唤醒**：点击 Dock / 启动台 PrismPet 图标时优先激活当前已运行的宿主，不再强制拉起 Antigravity；若全部未运行且安装了多个宿主，弹出轻量选择框。
- **⚡️ 外部启动默认自动静默挂载桥接（无需弹窗确认）**：
  - **TRAE 零闪烁开启**：自动为已安装/已存在的 `~/.trae-cn/argv.json` 与 `~/.trae/argv.json` 写入 `"remote-debugging-port": "0"`（兼容 JSONC 注释，不覆盖自定义端口；关闭或卸载时仅移除托管的 `"0"`），直接从 Dock/启动台打开即自带桥接。
  - **Antigravity / DSH 静默自动重拉**：外部无参启动时通过 `sysctl(KERN_PROCARGS2)` 毫秒级检测参数，未带桥接端口时静默重拉并附带 60 秒冷却与文件/深链位置参数保护（菜单栏可随时开关「外部启动宿主时自动静默挂载桥接」，默认开启）。
  - 修复 Electron 冷启动期 `/json/list` 暂空误记死端口及 `workbench.html` 标题尚未就绪时被误判 `PP_NOT_WORKBENCH` 的竞态问题。
- **🪟 框内设置 Popover 全面精致化与防遮挡/防漂移**：
  - **绝不挡宠物 & 绝不飘走**：基于 `--pp-stage-clearance` 自动抬高底边避让宠物与钢琴（不随跳跃抖动），并按上方可用空间动态收缩 `max-height`；点击宠物打开时冻结相对输入框宽度的归一化比例 `pinnedRatioX`，宠物走动或被移除不再漂移/甩到最左，窗口缩放或开关侧边栏时按比例平滑跟随。
  - **macOS 原生毛玻璃质感**：升级为自洽 `data-scheme` 深浅色毛玻璃（`backdrop-filter` + 双层细描边 + 多层柔和阴影）、吸顶顶栏 + 极细滚动条（刷新保留滚动位置）、底部跟随锚点的小三角指针、140ms 轻弹进场动画与圆角胶囊开关，并在 TRAE / DSH 下隐藏 `/compact` 与 Antigravity 专属静态主题/底栏项。
- **🛡️ 延续 `v7.10.x` 核心能力**：新建会话 Fail-Closed 严格隔离、底栏 `ctx / 5h / 7d` 胶囊精确锚定、双主题精绘 5 阶成长装扮（成长花语 / 书山灯火）与小水壶浇水动效。

### 📦 10 秒零命令行安装 / 升级
1. **已安装旧版用户**：点击灵宠更新气泡或屏幕右上角菜单栏灵宠图标 → **「检查更新…」**，或下载下方 **`__DMG__`** 拖入 `Applications` 选择「替换」即可热升级。
2. **首次安装用户**：双击打开 **`__DMG__`**，将 **`PrismPet`** 拖入右侧 **`Applications`（应用程序）** 文件夹并双击运行即可一键激活。
   > *提示：首次从浏览器下载打开若遇到 macOS「无法验证开发者」提示，前往 **系统设置 → 隐私与安全性** 底部点击一次 **「仍要打开」** 即可。*
MD

echo "[3/3] Creating / updating GitHub Release ${TAG}..."
if gh release view "$TAG" --repo "$REPO_SLUG" >/dev/null 2>&1; then
  gh release upload "$TAG" "$DMG" --repo "$REPO_SLUG" --clobber
  gh release edit "$TAG" --repo "$REPO_SLUG" --title "PrismPet ${TAG} — 双架构通用拖拽安装版" --notes-file "$NOTES_FILE"
else
  gh release create "$TAG" "$DMG" --repo "$REPO_SLUG" --title "PrismPet ${TAG} — 双架构通用拖拽安装版" --notes-file "$NOTES_FILE"
fi

echo ""
echo "✅ GitHub 发布全部完成！"
echo "   • 仓库主页：https://github.com/${REPO_SLUG}"
echo "   • Release 下载页：https://github.com/${REPO_SLUG}/releases"
echo "   • DMG 直链：https://github.com/${REPO_SLUG}/releases/download/${TAG}/${DMG_FILENAME}"
