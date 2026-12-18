# App Store 上架文案

开发者账号已经通过。在 App Store Connect 里填 App 信息时照着这里填。审核备注、App 内已经具备的合规项和提交清单在 [release/app-review.md](release/app-review.md)，这里不重复，只放商店页上给用户看的文字和营养标签。

下面每一句都对照过代码（2026-12-18）。改功能时请顺手改这里：商店页写了、App 里没有的东西，审核会按 2.3（元数据要准确）退回。字数用脚本数过，结果写在每项后面（字符数，中英文都按一个字符算，换行也算；关键词另给 UTF-8 字节数）。数法：Python `len()`，描述从标题下一行数到条款网址那一行。

## 基本信息

| 项 | 中文 | English |
|---|---|---|
| 名称（上限 30） | Pulseling（9） | Pulseling（9） |
| 副标题（上限 30） | 走路睡觉，养大你的小宠物（12） | Walk, sleep, raise a tiny pet（29） |
| 主分类 | 健康健美 | Health & Fitness |
| 副分类 | 游戏（子类：模拟） | Games (Simulation) |
| 年龄分级 | 见下面"年龄分级"一节，以问卷结果为准 | |

## 推广文本（上限 170，可随时改，不用审核）

- 中（45）：你今天走的每一步、睡的每一觉，都在悄悄养大一只小宠物。每天早上开奖，看它昨晚长成了什么样。
- EN（121）: Every step you take and every night you sleep quietly raises a little pet. Each morning, see what it grew into overnight.

## 描述（上限 4000）

### 中文（1615 字符，含换行）

你走路、睡觉、运动，它就长大。

Pulseling 是一只住在你 iPhone 和 Apple Watch 里的像素小宠物，它有一座自己的小岛。不用点来点去地喂它，照常生活就好：白天走一走、动一动，晚上睡个好觉，它就会一天天长大、升级、进化，长成只属于你的样子。

没有 Apple Watch 也能玩：iPhone 记下的步数和睡眠一样能养它。戴上手表，它还能读到心率和运动记录。

每天早上开奖
· 昨晚的睡眠、昨天的步数和运动，变成它今天的成长和等级
· 有时遇到野怪，收进图鉴；有时做了个梦、捡到东西、学会新动作
· 从小不点到成年，一路会进化好几次

小岛上的日子
· 点地面它就走过去，点它会蹦一下、冒出小爱心
· 打开"真实天气"，你那里下雨，岛上也下雨，雨停了常会出彩虹；下雪时雪花飘下来
· 夜里它睡觉时会在池塘边下一根钓线，早上收竿看钓到了什么
· 派它去打工、上课、旅行，旅行途中会寄明信片回来；攒下的心跳豆能买家具、盖地标
· 第 7、30、100、365 天这样的早上，它会举着数字气球等你

和朋友一起
· 交换好友码加好友，每天互送一件礼物、挥挥手
· 好友之间可以切磋；也可以组队，一起打每周的大 Boss
· 一起走：你和朋友这一周的步数加起来，凑满一个环

手表上
· 同一座小岛和它，今天的步数就在下面
· 转动表冠蓄力，点一下出手：打每周的 Boss，和好友切磋
· 和它一起做一分钟呼吸；坐久了它会叫你起来走走；运动结束它会为你欢呼
· 走路时它一路捡东西，装进小包里等你打开
· 表盘复杂功能：它本身、等级、离下次进化还有多远、今天的运动量

iPhone 上
· 主屏幕和锁屏小组件，点一下就能摸摸它
· 灵动岛里陪你走完今天的步数（设置里可以关）

和它说说话
宠物每天的话、聊天回复、明信片和周信，由第三方 AI 服务来写。第一次会先问你，你同意后才会这样做；不同意或在设置里关掉，它就只说 App 自带的话，打字聊天也会关闭。写话时只发出当天的文字结论和你打的话，不发账号、名字、邮箱，也不发逐分钟的数据。

不会被拿走
长出来的不会倒退，几天没动，它也只是没长。它会饿、会想洗澡，但这只改变它的样子，不会让它变弱或离开。一周里有三天动过或睡好，这周就算坚持住，连成"连续周"；四个环（运动时长、力量训练、步数、睡眠）都合上还有额外的豆子。漏掉一周会从头算，手里有冻结卡的话会自动帮你保住一次。

Pulseling Plus（可选订阅）
· 想聊多久聊多久（免费版每天 5 句）
· 每周一封它亲手写的信
· 每月一份它写的月报，还有一年的故事
· 数据页的月视图、三个月视图和趋势（免费版看一周）
· 每月一张冻结卡、一件新家具
Plus 有包月和包年两种，都是自动续订订阅，首次订阅可免费试用 7 天。确认购买时从你的 Apple 账户付款；除非在当前周期结束前至少 24 小时关闭自动续订，否则会自动续订并扣费。可以在 iPhone 的"设置 › Apple 账户 › 订阅"里管理或取消。

隐私
· iPhone 只读取健康数据，不写入；只有你在手表上做完一分钟呼吸时，会写入一条正念记录。
· 上传到服务器的是每天一行汇总（步数、睡眠时长、静息心率这类），没有逐分钟的记录，也没有位置。关联的是一个匿名账号，不需要名字、邮箱或手机号。
· 用 PostHog 匿名统计打开了哪些页面，不含任何健康数值。
· 没有广告，不追踪，不卖数据。设置里可以导出全部数据，也可以一次删光。
· Pulseling 是游戏，不是医疗建议。

隐私政策：https://api.pulseling.workers.dev/privacy
使用条款：https://www.apple.com/legal/internet-services/itunes/dev/stdeula/

### English（3997 characters, line breaks included）

You walk, you sleep, it grows.

Pulseling is a pixel pet that lives on your iPhone and Apple Watch, on a little island of its own. No tapping to feed it: just live your day. Walk a bit, move a bit, sleep well, and it grows, levels up and evolves into a pet that's yours alone.

No Apple Watch? You can still play: the steps and sleep your iPhone records raise it too. A watch adds heart rate and workouts.

A reveal every morning
· Last night's sleep and yesterday's steps and workouts become today's growth
· Now and then it meets a wild monster for your collection, has a dream, finds something or learns a move
· From tiny to grown-up, it evolves more than once

Life on the island
· Tap the ground and it walks there; tap it and it hops, with little hearts
· Turn on Real Weather: when it rains where you are, it rains on the island, often with a rainbow after; snow drifts down on snowy days
· At night it leaves a fishing line in the pond; reel it in each morning
· Send it to work, to class or on a trip, and it mails postcards home; heartbeat beans buy furniture and build landmarks
· On mornings like day 7, 30, 100 and 365, it waits for you with a number balloon

With friends
· Swap friend codes; send each other a gift and a wave every day
· Spar with friends, or team up against a big boss each week
· Walk together: your steps and a friend's fill one ring over the week

On your wrist
· The same island and pet, with today's steps below
· Turn the Digital Crown to wind up, tap to strike: fight the weekly boss or spar with friends
· Breathe with it for a minute; it nudges you to stand after sitting too long and cheers when a workout ends
· As you walk it picks things up and keeps them in a little bag for you to open
· Complications: your pet, its level, its next form, and today's training

On your iPhone
· Home Screen and Lock Screen widgets: tap to pet it
· It walks with you in the Dynamic Island until today's steps are done (can be turned off)

Talking with it
Your pet's words, chat replies, postcards and letters are written by a third-party AI service, only after you agree when the app asks. Say no, or turn it off in Settings, and it uses its own built-in lines (typed chat is then off). Only short written conclusions and what you type are sent: never your account, name or email, and never minute-by-minute data.

Nothing gets taken away
What it grows stays grown; quiet days just mean no growth. It gets hungry and wants a bath, but that only changes how it looks. Move or sleep well on three days a week to keep your weekly run going; close all four rings (active minutes, strength, steps, sleep) for extra beans. Miss a week and the run restarts, unless a freeze card saves it.

Pulseling Plus (optional subscription)
· Chat as much as you like (free: 5 messages a day)
· A letter from your pet every week
· A monthly report, and the story of your year
· Month and three-month views and trends on the Data page (free shows the week)
· A freeze card and a new piece of furniture every month
Plus is monthly or yearly, auto-renewing, with a 7-day free trial for new subscribers. Payment is charged to your Apple Account at confirmation. It renews automatically unless turned off at least 24 hours before the current period ends. Manage or cancel in Settings › Apple Account › Subscriptions.

Privacy
· On iPhone, Health data is only read. The one thing written to Health is a mindful session when you finish a breathing minute on your watch.
· The server gets one line of daily totals (steps, hours slept, resting heart rate and the like), with no location, tied to an anonymous account: no name, email or phone number.
· Screens opened are counted anonymously with PostHog, never with health numbers.
· No ads, no tracking, no selling data. Export or delete everything in Settings.
· Pulseling is a game, not medical advice.

Privacy Policy: https://api.pulseling.workers.dev/privacy
Terms of Use: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/

## 关键词（上限 100，逗号分隔，逗号后不要空格）

- 中（52 字符 / 124 字节）：电子宠物,像素,计步,走路,睡眠,健康,运动,手表,养成,进化,图鉴,野怪,好友,小岛,呼吸,钓鱼,对战
- EN（98 字符 / 98 字节）: virtual pet,pixel,steps,walking,sleep,health,fitness,watch,evolve,monster,island,friends,breathing

不放 "tamagotchi"：那是万代的商标，2.3.7 不许在关键词里放别人的商标。名称和副标题里已有的词（Pulseling、宠物 / pet）不用重复。

> 苹果的说法是"100 个字符"，我们按字符数控制。中文一个字 3 个字节，如果哪天 App Store Connect 按字节报超长，就从末尾删词（对战、钓鱼、呼吸）。

## 年龄分级

在 App Store Connect 的年龄分级问卷里如实回答（2.3.6），最后结果以问卷算出的为准。依据是苹果的 [Age ratings values and definitions](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions/)（2026-12-18 读）。按代码现在的样子，建议这样选：

| 问卷项 | 建议回答 | 理由 |
|---|---|---|
| Parental Controls / Age Assurance | 否 | App 里没有这两样 |
| Unrestricted Web Access | 否 | 只打开自己的隐私、帮助页和苹果的条款 |
| User-Generated Content | 否（但见下面"拿不准的"） | 和 AI 宠物的聊天只有自己看得到，不"广泛分发"；好友只看得到宠物、宠物名和战绩 |
| Social Media | 否 | |
| Messaging and Chat | 否 | 玩家之间不能互发消息：好友之间只有礼物、挥手、切磋和切磋后的表情反应 |
| Shared Location | 否 | 位置只在手机上用来查天气 |
| Advertising | 否 | 没有广告 |
| 粗口、恐怖、烟酒、约会、性相关 | 无 | 宠物的话有过滤；AI 写的每句先检查，不合格的不显示 |
| Medical or Treatment Information | 无 | 只和你自己过去的数据比，不诊断；问到急症、伤病、节食不发给 AI，改为请你找医生 |
| Health or Wellness Topics | 是 | "今天适合练还是歇"、运动量刻度、坐久了叫你起来，算生活方式建议（苹果例子里有 exercise recommendations）→ 9+ |
| Cartoon or Fantasy Violence | 偶尔（Infrequent） | 像素小怪之间的对战（周 Boss、每日野怪、切磋），没有血腥 → 9+ |
| Realistic Violence / 武器 | 无 | |
| Gambling / Simulated Gambling / Contests | 无 | 没有赌博，没有有奖竞赛 |
| Loot Boxes | 否（但见下面"拿不准的"） | 每日小惊喜和礼物是随机的，但不能用钱买；心跳豆只能靠走路和玩赚，商店里明码标价 |

预计结果：**9+**（来自"健康或健康生活话题"和"偶尔的卡通暴力"）。

另外：隐私政策写着"不面向 13 岁以下儿童"。如果想让商店分级和这句一致，可以在问卷最后用"提高年龄分级"选 13+；这是你的选择，不是规则要求。

## 隐私"营养标签"（App 隐私）

对照了 `apps/apple/Shared/PrivacyInfo.xcprivacy`、隐私政策（`apps/server/src/legal.ts`，2026-12-18 版）、AI 同意框（`iOS/Screens/AiAsk.swift`）、统计（`iOS/App/Analytics.swift`）和订阅（`iOS/App/Plus.swift`）。全部"不用于追踪"。

| 数据类型（苹果的分类） | 收集 | 关联到用户 | 用途 | 具体是什么 |
|---|---|---|---|---|
| 健康 | 是 | 是 | App 功能 | 每天一行汇总：睡眠时长和入睡时间、深睡比例、夜间 HRV、静息心率、睡眠呼吸频率、运动后心率回落、正念分钟、是否记了心情、（打开"经期"时）是不是轻松日。同意 AI 后，按天汇总的文字结论会交给 AI 服务写话 |
| 健身 | 是 | 是 | App 功能 | 步数、站立小时、活动能量、爬楼、各类运动分钟数、距离、日照分钟、是否戴表 |
| 用户 ID | 是 | 是 | App 功能、分析 | 匿名账号 ID；用 Apple 登录时还有 Apple 给的标识。PostHog 也用这个匿名 ID 归人，所以用途要勾"分析" |
| 产品交互 | 是 | 是 | 分析 | PostHog：打开了哪些页面、在哪一步离开、App 打开和退到后台 |
| 其他用户内容 | 是 | 是 | App 功能 | 和宠物打字聊天的对话（免费存 30 天，Plus 一直存）、它记住的事、"关于你"那一段、宠物名 |
| 游戏内容 | 是 | 是 | App 功能 | 存档：宠物、图鉴、小岛、好友关系、切磋记录、互送的礼物 |
| 购买记录 | 是 | 是 | App 功能 | App Store 签名的订阅记录（商品、到期、是否退款），用来判断 Plus 是否开通 |
| 位置 | 否 | — | — | "真实天气"打开时，手机把约 10 km 精度的位置直接发给 Open-Meteo 实时查天气，服务器只收到"晴/雨/雪"这种天气种类 |
| 音频 | 否 | — | — | 按住说话时只在手机上转成字，声音不保存、不上传 |
| 联系信息、通讯录、浏览记录、广告数据、崩溃数据 | 否 | — | — | |

### 和代码对不上、需要处理的

- **`PrivacyInfo.xcprivacy` 少了两类**：现在只有健康、健身、用户 ID、其他用户内容、产品交互。服务器确实保存了订阅记录（购买记录）和游戏存档（游戏内容），营养标签按上表填，清单文件也该补上 `NSPrivacyCollectedDataTypePurchaseHistory` 和 `NSPrivacyCollectedDataTypeGameplayContent`（本次只改这份文案，没有动代码）。
- **用户 ID 的用途**：清单里只写了"App 功能"，但 `Analytics.identify` 把匿名账号 ID 交给了 PostHog，应再加"分析"。

### 拿不准的（提交前请再看一眼苹果的定义）

- **PostHog 的大概位置**：PostHog 会用 IP 推出国家（`Analytics.swift` 注释："Country from the IP"），IP 本身不保存。按苹果的定义，这可能算"粗略位置"（用途：分析）。我倾向于勾上，更稳妥。
- **PostHog 的设备信息**：SDK 会自带设备型号、系统版本、App 版本和一个它自己生成的匿名设备 ID。苹果的"设备 ID"主要指广告标识这类设备级 ID，SDK 自己生成的随机 ID 是否算，苹果没说死；如果不确定，勾"设备 ID（分析，关联）"不会错。
- **"游戏内容"还是"其他用户内容"**：好友关系和礼物也可以归到"其他用户内容"，两边都勾也可以。
- **年龄分级里的"用户生成内容"**：聊天内容只有本人可见，按定义不算；但宠物名会显示给好友。如果审核员认为宠物名算，改成"是"也不会提高分级（仍是 4+ 级别的项）。
- **"Loot Boxes"**：每日惊喜随机，但不花钱、不花心跳豆，商店里的东西都明码标价，按理不算。

## 截图和订阅的商店文字

- 截图：GitHub → Actions → apple → Run workflow，勾上 store（或提交信息里带 `[storeshots]`），会在 6.9 寸 Pro Max 上拍上架那一套：今天、宠物、图鉴、对战、朋友、数据六屏，简体、English、日本語、한국어、繁體各一份，文件名开头是语言。下载 `phone` 产物按语言分别上传；手表截图在 `watch` 产物里（目前只有简体）。截图只能用真实界面，按 2.3.8 要符合年龄分级（对战图选不显得凶的帧）。
- 订阅的本地化显示名和描述（订阅组里填；上限以 App Store Connect 输入框显示的为准，下面的都很短）可以用：
  - 包年 / 包月显示名：`Pulseling Plus · 年` / `Pulseling Plus · 月`；EN `Pulseling Plus (Yearly)` / `Pulseling Plus (Monthly)`
  - 描述：`想聊多久聊多久，每周一封信，每月月报和冻结卡`；EN `Unlimited chat, weekly letters and monthly reports`

## 还缺的（都要你在 App Store Connect 里做）

1. 填**隐私政策网址** `https://api.pulseling.workers.dev/privacy` 和**技术支持网址** `https://api.pulseling.workers.dev/support`（两个页面都已上线）。
2. **订阅**：建订阅组，加 `pulseling.plus.yearly` 和 `pulseling.plus.monthly`（ID 要和 `Plus.swift` 一致），定价，给两个都加 7 天免费试用（介绍性优惠），填本地化名称、描述和审核截图；首次提交时把订阅和 App 版本一起提交。**如果最后不做试用，把描述里"首次订阅可免费试用 7 天 / with a 7-day free trial for new subscribers"删掉。**
3. **App 隐私**：按上面的表填；同时让写代码的会话把 `PrivacyInfo.xcprivacy` 补上购买记录、游戏内容，用户 ID 加"分析"。
4. **年龄分级**：按上面的表答问卷。
5. **截图**：iPhone 6.9 寸（或 6.5 寸）和 Apple Watch 各一组。
6. **审核备注**：直接复制 [release/app-review.md](release/app-review.md) 里"审核备注"那一段；那份清单里"提交前还要做的"也要勾完（真机录一段 1 分钟视频、真机逐条点一遍 Plus 权益）。
7. 描述、关键词、推广文本、副标题：复制本文件上面的中英文。
