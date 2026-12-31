# 更新日志

## v1.0.7
- 修复零点换新瞬间（Epic 后端尚未把档期从 upcoming 挪到 current 时）新一期免费游戏被漏掉、页面仍停留在已结束旧游戏的问题
- 换新倒计时卡片修复（v1.0.6）：改为取当前免费游戏最早的结束时间（无则取下一款已知游戏的开始时间）

## v1.0.6
- 修复换新倒计时卡片在多数情况下不显示的问题：倒计时目标改为当前免费游戏最早的结束时间（无则取下一款已知游戏的开始时间）
- 设置页「判定基准说明」文案更新：配置要求优先取 Epic 官方页，缺失时以 Steam 官方页兜底

## v1.0.5

### 数据质量与稳定性
- 预计算数据升级到 `schema_version: 2`：新增 `missing`（抓取失败、会自动重试补全的字段标记）、`recent_pct / recent_desc`（Steam 最近 30 天评测）、`oc_score / oc_count`（OpenCritic 媒体均分，尽力而为）、`history`（往期喜加一档案）
- Steam appdetails 失败时，尝试从商店页 HTML 兜底解析配置要求与中文名
- 新增 GitHub Pages 数据镜像 `docs/feed_enriched.json`，App 数据源改为 raw → Pages → jsDelivr 三级兜底
- 抓取失败且无旧值时 App 显示「配置资料补全中，下拉刷新试试」/「配置资料获取失败」，不再误显示为「官方未标注」
- 数据更新工作流每轮输出「数据完整度报告」；失败自动开 Issue，恢复后自动关闭
- 「往期喜加一」档案：已结束的限免自动收录，点击可去 Steam 查看

### App 体验
- 图片改用 `cached_network_image` 磁盘缓存，并带失败自动重试（最多重试 2 次），第二次看秒开
- 首页新增换新倒计时卡片（距下一档免费开始还有多久）
- Steam 好评率下方显示「最近评测」（近 30 天）
- 「标记为已领取」本地打卡（仅存本机）+ 系统分享
- 设置页新增：判定基准说明、预计算数据更新时间、立即检查数据更新、清除图片缓存

### 工程质量与自动化
- 新增 12 个单元测试：judge 判定边界（ok / partial / fail / none / unfilled、基准分）、EnrichStore 解析与新旧比较、旧版数据兼容
- CI 增加质量门禁：`flutter analyze --no-fatal-infos` + `flutter test`，不通过不出包
- Release 自动按上一个 tag 生成更新说明
- Dependabot（pub + GitHub Actions 每周检查）、资料补充 Issue 模板
- README 增加构建徽章、下载直达和数据字段说明

## v1.0.4
- 仓库公开后，App 启动 / 回前台 / 下拉刷新自动拉取远程预计算数据并缓存本地
- 预计算数据新增 `media`（Steam 宣传图 + 最多 6 张截图）兜底图片
- 数据更新定时改为零点窗口高频运行

## v1.0.3
- GitHub Actions 云构建 APK，推 `v*` 标签自动创建 Release
- 每日自动更新限免数据工作流
