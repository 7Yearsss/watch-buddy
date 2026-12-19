# 上架审核清单

核对日期：2026-12-08。依据是 App Review Guidelines（含 2025 年 11 月加入的 5.1.2(i)：把个人数据交给第三方 AI 前要说清楚并取得明确同意）、HealthKit 条款（5.1.3）、订阅条款（3.1.2）和账号删除要求（5.1.1(v)）。每次提交前重新打开官方页面核对一遍：https://developer.apple.com/app-store/review/guidelines/

## App 里已经具备的

| 要求 | 条款 | 在哪里 |
|---|---|---|
| App 内删除账号和全部数据 | 5.1.1(v) | 设置 › 长按“删除全部数据”，二次确认后调用 `DELETE /v1/account` |
| 删除时提醒订阅不会自动取消 | 5.1.1(v) | 删除确认框（Plus 用户才显示） |
| 导出自己的数据 | 5.1.1 | 设置 › 导出我的数据（JSON） |
| 隐私政策在 App 内可见 | 5.1.1(i) | 设置底部“隐私政策”、订阅页、AI 询问框 |
| 使用条款（EULA） | 3.1.2 | 设置底部“使用条款”、订阅页；用的是 Apple 标准 EULA |
| 帮助/联系页 | 1.5 | 设置底部“帮助” → `/support` |
| 恢复购买 | 3.1.1 | 订阅页的恢复按钮 |
| 订阅价格、周期、续订说明 | 3.1.2 | 用的是系统 `SubscriptionStoreView`，自动显示 |
| 交给第三方 AI 前取得同意 | 5.1.2(i) | 首次进入小岛后询问一次；设置 › 宠物的话 › AI 写，可随时关；不同意时服务端不调用 AI |
| 健康数据不做广告、不卖、不给第三方 | 5.1.3 | 隐私政策写明；AI 只收到文字结论，且要先同意 |
| 不追踪、不弹 ATT | 5.1.2 | 没有广告 SDK；PostHog 只做匿名统计，manifest 里 Tracking = false |
| 隐私清单 | 5.1.1 | `Shared/PrivacyInfo.xcprivacy`：健康、健身、用户 ID、产品交互、其他用户内容（聊天） |
| 权限说明文字具体 | 5.1.1 | 健康读写、定位都写了用途（`project.yml`） |
| 不是医疗建议 | 1.4.1 | 隐私政策“不是医疗建议”一节 |
| 加密出口合规 | — | `ITSAppUsesNonExemptEncryption = NO` |
| 登录不是必须的 | 5.1.1 | 匿名账号即可玩；Apple 登录只用于换机 |

## 需要你在 App Store Connect 里填的

1. **隐私政策网址**：`https://api.pulseling.workers.dev/privacy`
2. **技术支持网址**：`https://api.pulseling.workers.dev/support`（联系邮箱 a1131951753@gmail.com）
3. **App 描述末尾**加一行：`使用条款：https://www.apple.com/legal/internet-services/itunes/dev/stdeula/`（有订阅的 App 必须在描述或自定 EULA 里放）
4. **App 隐私（营养标签）**，照下面填：
   - 健康、健身：收集，关联身份，不用于追踪，用途“App 功能”
   - 用户 ID：收集，关联身份，用途“App 功能”
   - 产品交互：收集，关联身份，用途“分析”
   - 其他用户内容（和宠物的聊天）：收集，关联身份，用途“App 功能”
   - 购买记录：收集，关联身份，用途“App 功能”（订阅状态）
   - 位置：不收集（只在手机上把大概位置发给 Open-Meteo 实时查天气，服务器不接收）
5. **年龄分级**：没有暴力、赌博、成人内容；有“和 AI 自由对话”的功能，问卷里如实选；预计 9+ 或 12+。
6. **订阅**：订阅组、本地化名称和描述、审核截图都要填；首次提交时把订阅和 App 版本一起提交。
7. **截图**：iPhone 6.9 寸（或 6.5 寸）必需；有手表 App 还要 Apple Watch 截图。截图要是真实界面。
8. **审核备注**（下面一段可以直接贴）。

## 审核备注（直接复制）

> Pulseling is a pet game that grows from the player's own Apple Health data. No login is needed: an anonymous account is created on first launch. Sign in with Apple is optional and only moves the save to a new phone.
>
> Health: the app reads steps, sleep, heart rate, workouts and similar daily totals to grow the pet. A reviewer device with little Health data still works: the pet hatches and the island, journal and shop are usable; growth simply comes slowly. The Apple Watch app is optional.
>
> AI: the pet's short lines are written by a third-party AI model only after the player agrees in an in-app prompt (Settings › Pet's words › Written by AI turns it off). Only text conclusions are sent, never the account, name or raw health records.
>
> Account deletion: Settings › hold "Delete all data". Data export: Settings › Export my data. Privacy policy, terms and help are linked at the bottom of Settings.
>
> First week: a new player's features open one a day over the first eight days (the collection book, set-out spots, talking, keepsakes, classes, friends, travel), so the first day isn't crowded. To see everything at once: open the journal (bottom-left book) › Settings › "Open everything now".
>
> Plus (auto-renewable subscription) unlocks: chat without the free daily limit, a weekly letter written by the pet, a monthly report and a year's story (Pet page), the month and three-month views and trends on the Data page (free shows the week), one streak-freeze card and one piece of furniture each month. Restore purchases is on the subscription sheet.

## 提交前还要做的

- [x] 联系邮箱：换掉帮助页里的 GitHub Issues（`apps/server/src/legal.ts` 的 `SUPPORT_CONTACT`）
- [ ] 真机录一段 1 分钟的视频（孵化、小岛、手账、设置里的删除），审核问到时附上
- [x] Plus 的权益要和订阅页写的一致，没有“即将上线”的空权益（2.1 / 3.1.2）：七条都在代码里接上了（2026-12-14 核对；“全部历史和趋势”= 数据页月和 3 个月视图及趋势），真机上还要逐条点一遍
- [ ] 用 Xcode 当前要求的 SDK 打包（CI 已用最新 Xcode）
