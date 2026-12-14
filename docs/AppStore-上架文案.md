# App Store 上架文案（草稿）

开发者账号通过后，在 App Store Connect 里新建 App 时照着填。字数限制写在每项后面，下面的文案都已在限制内。

## 基本信息

| 项 | 中文 | English |
|---|---|---|
| 名称（30） | Pulseling | Pulseling |
| 副标题（30） | 走路睡觉，养大你的小宠物 | Walk, sleep, raise a little pet |
| 主分类 | 健康健美 | Health & Fitness |
| 副分类 | 游戏 · 模拟 | Games · Simulation |
| 年龄分级 | 4+（没有暴力、没有内购、没有陌生人聊天；好友只能加互相交换过代码的人） | 4+ |

## 推广文本（170，可随时改，不用审核）

- 中：你今天走的每一步、睡的每一觉，都在悄悄养大一只小宠物。每天早上开奖，看它昨晚长成了什么样。
- EN: Every step you take and every night you sleep quietly raises a little pet. Each morning, see what it grew into overnight.

## 描述（4000）

### 中文

你走路、睡觉、运动，它就长大。

Pulseling 是一只住在你 iPhone 和 Apple Watch 里的像素小宠物。它不需要你点点点地喂养，你只要照常生活：白天走一走，晚上睡个好觉，它就会慢慢长大、进化，长成只属于你的样子。

每天早上开奖
· 昨天的步数、睡眠和运动，变成它今天的成长
· 偶尔会捡到东西、做梦、学会新动作，还会遇到野怪

陪着它
· 摸摸它、按住它，能感觉到它的心跳
· 下雨它会打伞，下雪头顶会积雪，夜里点天空有流星
· 纪念日它会戴上派对帽，脚边有一块蛋糕

和朋友一起
· 交换代码加好友，每天互送一件小礼物、打个招呼
· 好友之间可以切磋，每周还能组队打 Boss
· 一起走：两个人一周的步数合起来，凑满一个环

手表上
· 抬腕就能看到它；坐久了它会叫你起来走走
· 每天一局表冠小游戏，接果子或钓鱼
· 表盘复杂功能、桌面和锁屏小组件

只加不减
没有连胜压力，没有惩罚，几天没动它也只是在睡觉。

隐私
健康数据只读不写。上传到服务器的只有每天的汇总（步数、睡眠时长这类），关联的是一个匿名账号，没有名字、邮箱或手机号。不追踪，不卖数据。

### English

You walk, you sleep, it grows.

Pulseling is a pixel pet that lives on your iPhone and Apple Watch. No tapping to feed it: just live your day. Walk a little, sleep well, and it grows and evolves into a form that's yours alone.

A reveal every morning
· Yesterday's steps, sleep and workouts become today's growth
· Now and then it finds things, dreams, learns new moves, and meets wild monsters

Spend time with it
· Pet it, hold it, and feel its heartbeat
· An umbrella in the rain, snow on its head, shooting stars when you tap the night sky
· A party hat and a cake on the days worth celebrating

With friends
· Swap codes to add friends; send a small gift and a wave every day
· Spar with friends, and team up against a boss each week
· Walk together: your steps and theirs fill one ring over the week

On your wrist
· Raise your wrist to see it; it nudges you to stand after sitting too long
· One quick Digital Crown game a day: catch fruit or go fishing
· Watch-face complications, Home Screen and Lock Screen widgets

Only ever adds
No streaks to lose, no penalties. A few quiet days and it's just napping.

Privacy
Health data is read, never written. The server only gets daily totals (steps, hours slept and the like), tied to an anonymous account with no name, email or phone number. No tracking, no selling data.

## 关键词（100，逗号分隔，不要空格）

- 中：宠物,电子宠物,像素,计步,走路,睡眠,健康,运动,手表,养成,进化,图鉴,好友,打卡
- EN: pet,virtual pet,pixel,steps,walking,sleep,health,fitness,watch,tamagotchi,evolve,friends

## 隐私"营养标签"（App 隐私）

和 `apps/apple/Shared/PrivacyInfo.xcprivacy` 一致：

| 数据类型 | 收集 | 关联到用户 | 用于追踪 | 用途 |
|---|---|---|---|---|
| 健康 | 是（每日汇总） | 是（匿名账号） | 否 | App 功能 |
| 健身 | 是（每日汇总） | 是（匿名账号） | 否 | App 功能 |
| 用户 ID | 是（匿名账号 ID） | 是 | 否 | App 功能 |
| 位置 | 否（只上传天气类型） | — | — | — |
| 产品交互（使用数据） | 是（打开了哪页、做了哪些事，见 [22](design/22-埋点.md)） | 是（匿名账号） | 否 | 分析 |

## 审核备注（给苹果审核员）

- 中：App 需要读取"健康"里的步数、睡眠和心率来养宠物；没有数据也能孵化，宠物只是长得慢。没有登录，账号是自动生成的匿名账号。加好友需要另一台设备的代码，可以跳过。
- EN: The app reads steps, sleep and heart rate from Health to raise the pet; it hatches and runs without any data too, it just grows slowly. There is no sign-in: an anonymous account is created automatically. Adding friends needs a code from another device and can be skipped.

## 还缺的

- **隐私政策网址**（必填）：官网目前只有首页上的"隐私"一节，需要一个单独的页面（比如 `/zh/privacy`），内容可以直接用上面"隐私"那段加营养标签那张表。官网由另一个会话维护，等它加上后把网址填进 App Store Connect。
- **技术支持网址**（必填）：可以先用官网首页。
- **截图**：GitHub → Actions → apple → Run workflow，勾上 shots 和 store，会在 6.9 寸 Pro Max 上截图，下载 `phone` 产物，挑 3–10 张上传。
