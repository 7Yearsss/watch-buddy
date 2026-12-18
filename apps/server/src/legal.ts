/**
 * The privacy policy, served at GET /privacy (the App Store needs a public URL, and the subscription sheet links it).
 * Written from what the code actually keeps (docs/design/03, the three promises; 15). Chinese and English.
 */
/** Where people reach us. */
const SUPPORT_CONTACT = `<a href="mailto:a1131951753@gmail.com">a1131951753@gmail.com</a>`;

const page = (lang: string, title: string, body: string) => `<!doctype html>
<html lang="${lang}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>${title}</title>
<style>body{font:16px/1.65 -apple-system,system-ui,sans-serif;max-width:680px;margin:40px auto;padding:0 20px;color:#3b2a1e;background:#f6eedb}
h1{font-size:26px}h2{font-size:18px;margin-top:28px}li{margin:4px 0}a{color:#9a4a22}</style></head>
<body>${body}</body></html>`;

const zh = page(
  "zh-Hans",
  "Pulseling 隐私政策",
  `<h1>Pulseling 隐私政策</h1>
<p>更新于 2026 年 12 月 18 日。</p>
<h2>我们保存什么</h2>
<ul>
<li><b>每天一行健康数据的汇总</b>：步数、站立小时、活动能量、爬楼层数、睡眠时长和入睡时间、深睡比例、夜间心率变异性、静息心率、睡眠时的呼吸频率、运动后一分钟的心率回落、日照分钟数、正念分钟数、是否记录了心情、各类运动的分钟数、距离，以及当天是否戴了手表。如果你在设置里打开了“经期”，只上传当天是不是“轻松日”这一项，不上传经期记录本身。只有每天的总数，没有逐分钟的记录，没有位置。设置里的"数据"页能看到上传的那一行原样。</li>
<li><b>游戏存档</b>：你的宠物、图鉴、小岛上的东西。</li>
<li><b>账号</b>：一个匿名账号；如果你用 Apple 登录，还有 Apple 给的一个不含姓名和邮箱的标识。</li>
<li><b>好友</b>：你的好友码、好友关系、切磋记录和互送的礼物。好友只看得到你的宠物、宠物名和战绩。</li>
<li><b>订阅</b>：App Store 签名的订阅记录（商品、到期时间、是否退款），用来判断 Plus 是否开通。我们看不到你的付款信息。</li>
<li><b>天气</b>：只有"晴、雨、雪"这样的天气种类，用来决定第二天的野怪。打开“真实天气”后，手机会把约 10 公里精度的大概位置直接发给 Open-Meteo 查天气；我们的服务器收不到、也不保存位置。</li>
<li><b>使用统计</b>：打开了哪些页面、在哪一步离开这类匿名事件，通过 PostHog（美国）统计，只关联匿名账号，不含名字和任何健康数值，IP 不保存。用来改进 App。</li>
<li><b>灯塔</b>：所有人一起点亮的灯塔只记每周一共多少盏灯，不记是谁。</li>
<li><b>宠物的话</b>：宠物每天说的话（早上的话、明信片、周信、一周的观察）会保存下来，同一天看到的永远是同一句。如果你和宠物打字聊天，还会保存对话（免费保留 30 天，Plus 一直保留），宠物记住的、你告诉过它的事（免费最多 100 条，Plus 不限），以及宠物据此整理的一小段“关于你”。这些在 App 的「它记得」里都能看到、修改、逐条删除，或一次全部忘掉；注销账号时一并删除。</li>
</ul>
<h2>官网的候补名单</h2>
<p>在官网留下邮箱，我们只保存这个邮箱和你看的那页的语言，只用来在 App 上架那天通知你一次，之后删除。不和别人分享。想提前删掉，写信到帮助页的邮箱。</p>
<h2>宠物的话是怎么写出来的</h2>
<p>宠物的话由第三方的 AI 模型服务写出来，只在你在 App 里同意之后才会这样做；不同意或在设置里关掉“AI 写”，宠物就只说 App 自带的话。目前写话的是 Cerebras（美国）运行的开源模型 gpt-oss-120b；它暂时不可用时，改由我们的服务器提供方 Cloudflare 的 Workers AI 代写。写之前，我们只发过去一小段文字：当天的结论（比如"睡了七个多小时""这周走得比上周多"）、游戏里发生的事、宠物的性格；聊天时还有你打的那句话、宠物记得的事和刚才的几句对话；你问到自己的身体数据时，还有规则算好的相关结论（比如昨晚的 HRV、静息心率、睡了多久，和你平常的范围，按天汇总）。急症、受伤生病、节食这类问题不会发给 AI，宠物会请你找医生或身边的人。宠物说的话用于健康生活方式，不是医疗建议，不用于诊断或治疗。用话筒说话时，声音只在你的手机上转成字，不保存也不上传。为了在相关时想起以前聊过的话，每一轮对话还会在我们的服务器提供方（Cloudflare）那里转成一串数字（向量）保存，不含原文，跟着那一轮对话一起过期和删除。你长按一句回复选“这句不对”时，我们只保存那一轮（你说的和它答的），用来人工检查和改进规则，保存 90 天；“全部忘掉”和注销账号时一起删除。不会发送你的账号标识、姓名、邮箱，也不发送逐分钟的数据。写好的话我们会先检查，不合适的不会显示。</p>
<h2>我们不做什么</h2>
<ul><li>不卖数据，不放广告，不做跨 App 追踪。</li><li>健康数据只用来让你的宠物成长，不用于广告、营销或数据挖掘，不卖给也不交给任何第三方；唯一的例外是你同意后，按天汇总的文字结论会交给上面的 AI 服务写宠物的话。</li></ul>
<h2>不是医疗建议</h2>
<p>Pulseling 是一个游戏。身体天气、今天适合运动还是休息、睡眠和心率的比较，都是跟你自己过去的数据比出来的，不是医学诊断或医疗建议。身体不舒服请咨询医生。</p>
<h2>存在哪里</h2>
<p>存在 Cloudflare 的服务器上，传输全程加密。</p>
<h2>删除</h2>
<p>在 App 的设置里长按“删除全部数据”，账号和上面所有内容会立刻从服务器上删除。取消订阅请在 iPhone 的"设置 → Apple 账户 → 订阅"里操作；删除数据不会自动取消订阅。设置里还能“导出我的数据”，拿到一份完整的副本。</p>
<h2>儿童</h2>
<p>Pulseling 不面向 13 岁以下的儿童，也不会有意收集他们的信息。</p>
<h2>联系我们</h2>
<p>见 <a href="/support">帮助页</a>。这份政策有变动时会更新上面的日期。</p>
<p><a href="?lang=en">English</a></p>`,
);

const en = page(
  "en",
  "Pulseling Privacy Policy",
  `<h1>Pulseling Privacy Policy</h1>
<p>Updated December 18, 2026.</p>
<h2>What we keep</h2>
<ul>
<li><b>One line of health totals per day</b>: steps, stand hours, active energy, flights climbed, sleep length and bedtime, deep-sleep share, overnight heart-rate variability, resting heart rate, breathing rate during sleep, heart-rate drop one minute after a workout, daylight minutes, mindful minutes, whether a mood was logged, minutes of each kind of workout, distance, and whether the watch was worn. If you turn on "Cycle" in Settings, only whether the day was an "easy day" is sent, never the cycle records themselves. Daily totals only: no minute-by-minute records, no location. The Data page in Settings shows the exact line sent.</li>
<li><b>Your game</b>: your pet, its collection and what's on its island.</li>
<li><b>Your account</b>: an anonymous account; with Sign in with Apple, also the identifier Apple gives us (no name, no email).</li>
<li><b>Friends</b>: your friend code, friendships, spars and gifts. Friends see only your pet, its name and its record.</li>
<li><b>Subscriptions</b>: the App Store's signed subscription records (product, expiry, refunds), to know whether Plus is on. We never see payment details.</li>
<li><b>Weather</b>: only the kind of sky (clear, rain, snow), to choose the next morning's wild monsters. With "Real weather" on, the phone sends an approximate location (about 10 km) straight to Open-Meteo to look up the sky; our server never receives or keeps a location.</li>
<li><b>Usage statistics</b>: anonymous events such as which pages were opened and where people leave, counted with PostHog (US), tied only to the anonymous account, never to a name or any health number; IP addresses are not kept. Used to improve the app.</li>
<li><b>The lighthouse</b>: the lighthouse everyone lights together counts only how many lights each week has, not whose.</li>
<li><b>The pet's words</b>: what the pet says each day (the morning line, postcards, the weekly letter, the week's observation) is kept, so a day always shows the same words. If you type to your pet, we also keep the conversation (30 days, or for as long as you keep it with Plus), what the pet remembers you telling it (up to 100 notes, unlimited with Plus) and a short "about you" it writes from them. You can read, edit and delete each of these in the app's "It remembers", or make it forget everything at once; deleting your account deletes them too.</li>
</ul>
<h2>The website's waitlist</h2>
<p>If you leave your email on the website, we keep only that email and the language of the page you were on, use it once to tell you the app is out, then delete it. It is never shared. To have it deleted sooner, write to the email on the support page.</p>
<h2>How the pet's words are written</h2>
<p>The pet's words are written by a third-party AI model service, only after you allow it in the app; if you don't, or switch "Written by AI" off in Settings, the pet says only the app's own built-in lines. Today that service is Cerebras (USA), running the open model gpt-oss-120b; when it is unavailable, Workers AI from Cloudflare, our server provider, writes instead. Before writing, we send it only a short piece of text: the day's conclusions (such as "slept a bit over seven hours" or "walked more than last week"), what happened in the game, and the pet's personality; in a chat, also the line you typed, what the pet remembers and the last few exchanges; when you ask about your own numbers, also the rules' conclusions about them (such as last night's HRV, resting heart rate and sleep, against your usual range, summed by day). Questions about an emergency, an injury or illness, or dieting are never sent to the AI: the pet asks you to see a doctor or someone close. What the pet says is for a healthy lifestyle, not medical advice, and is not for diagnosis or treatment. When you speak into the mic, your voice is turned into words on your phone only, and is neither kept nor uploaded. So it can recall an earlier exchange when it's relevant, each exchange is also turned into a list of numbers (a vector) at our server provider (Cloudflare), without the words themselves; it expires and is deleted with that exchange. When you long-press a reply and choose "That's not right", we keep only that turn (what you said and what it answered) for a person to review and to improve the rules, for 90 days; "Forget all" and deleting your account delete it too. We never send your account identifier, name or email, or any minute-by-minute data. We check every line before it's shown, and one that doesn't pass is dropped.</p>
<h2>What we don't do</h2>
<ul><li>No selling data, no ads, no cross-app tracking.</li><li>Health data is used only to grow your pet: never for advertising, marketing or data mining, never sold or given to any third party; the one exception is that, once you allow it, written conclusions, summed by day, go to the AI service above to write the pet's words.</li></ul>
<h2>Not medical advice</h2>
<p>Pulseling is a game. Body weather, whether today suits training or rest, and the comparisons of sleep and heart rate are made against your own past data; they are not a medical diagnosis or medical advice. If you feel unwell, see a doctor.</p>
<h2>Where it's stored</h2>
<p>On Cloudflare's servers, encrypted in transit.</p>
<h2>Deleting</h2>
<p>Hold "Delete all data" in the app's Settings: the account and everything above is deleted from the server at once. To cancel a subscription, go to iPhone Settings → Apple Account → Subscriptions; deleting your data does not cancel it. Settings also has "Export my data" for a full copy.</p>
<h2>Children</h2>
<p>Pulseling is not directed at children under 13 and does not knowingly collect their information.</p>
<h2>Contact</h2>
<p>See the <a href="/support">help page</a>. When this policy changes, the date above changes with it.</p>
<p><a href="?lang=zh">中文</a></p>`,
);

export const privacyPage = (locale: string) => (locale === "zh" || locale === "zh-Hant" ? zh : en);

const supportZh = page(
  "zh-Hans",
  "Pulseling 帮助",
  `<h1>Pulseling 帮助</h1>
<h2>没有 Apple Watch 能玩吗？</h2><p>能。iPhone 自己记录的步数、睡眠（如果有）也会让宠物成长；手表能读到更多，比如心率和运动。</p>
<h2>宠物没有长？</h2><p>到 iPhone 的“健康”App → 共享 → App 里，确认 Pulseling 能读取步数和睡眠。前一天的数据会在第二天打开 App 时上传。</p>
<h2>换手机怎么办？</h2><p>在设置里用 Apple 登录，新手机上用同一个 Apple 账户登录就能接着养。</p>
<h2>删除数据、取消订阅</h2><p>设置里长按“删除全部数据”会立刻删除服务器上的一切。订阅要在 iPhone 的“设置 → Apple 账户 → 订阅”里取消；退款请到 <a href="https://reportaproblem.apple.com">reportaproblem.apple.com</a>。</p>
<h2>联系</h2><p>${SUPPORT_CONTACT}</p>
<p><a href="/privacy">隐私政策</a> · <a href="?lang=en">English</a></p>`,
);

const supportEn = page(
  "en",
  "Pulseling Help",
  `<h1>Pulseling Help</h1>
<h2>Can I play without an Apple Watch?</h2><p>Yes. Steps and sleep (if any) recorded by the iPhone grow the pet too; a watch adds more, such as heart rate and workouts.</p>
<h2>My pet isn't growing</h2><p>In the iPhone Health app → Sharing → Apps, check that Pulseling may read steps and sleep. Each day's data goes up the next time you open the app.</p>
<h2>New phone?</h2><p>Sign in with Apple in Settings, then sign in with the same Apple Account on the new phone to carry on.</p>
<h2>Deleting data, cancelling</h2><p>Hold "Delete all data" in Settings to delete everything on the server at once. Cancel a subscription in iPhone Settings → Apple Account → Subscriptions; for refunds, go to <a href="https://reportaproblem.apple.com">reportaproblem.apple.com</a>.</p>
<h2>Contact</h2><p>${SUPPORT_CONTACT}</p>
<p><a href="/privacy">Privacy policy</a> · <a href="?lang=zh">中文</a></p>`,
);

export const supportPage = (locale: string) => (locale === "zh" || locale === "zh-Hant" ? supportZh : supportEn);
