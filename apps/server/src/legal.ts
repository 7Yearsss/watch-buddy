/**
 * The privacy policy, served at GET /privacy (the App Store needs a public URL, and the subscription sheet links it).
 * Written from what the code actually keeps (docs/design/03, the three promises; 15). Chinese and English.
 */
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
<p>更新于 2026 年 12 月 6 日。</p>
<h2>我们保存什么</h2>
<ul>
<li><b>每天一行健康数据的汇总</b>：步数、站立小时、活动能量、爬楼层数、睡眠时长和入睡时间、深睡比例、夜间心率变异性、静息心率、各类运动的分钟数、距离，以及当天是否戴了手表。只有每天的总数，没有逐分钟的记录，没有位置。设置里的"数据"页能看到上传的那一行原样。</li>
<li><b>游戏存档</b>：你的宠物、图鉴、小岛上的东西。</li>
<li><b>账号</b>：一个匿名账号；如果你用 Apple 登录，还有 Apple 给的一个不含姓名和邮箱的标识。</li>
<li><b>好友</b>：你的好友码、好友关系、切磋记录和互送的礼物。好友只看得到你的宠物、宠物名和战绩。</li>
<li><b>订阅</b>：App Store 签名的订阅记录（商品、到期时间、是否退款），用来判断 Plus 是否开通。我们看不到你的付款信息。</li>
<li><b>天气</b>：只有"晴、雨、雪"这样的天气种类，用来决定第二天的野怪；不保存位置。</li>
</ul>
<h2>我们不做什么</h2>
<ul><li>不卖数据，不放广告，不做跨 App 追踪。</li><li>健康数据只用来让你的宠物成长，不用于其他目的，不交给第三方。</li></ul>
<h2>存在哪里</h2>
<p>存在 Cloudflare 的服务器上，传输全程加密。</p>
<h2>删除</h2>
<p>在 App 的设置里选择"删除所有数据"，账号和上面所有内容会立刻从服务器上删除。取消订阅请在 iPhone 的"设置 → Apple 账户 → 订阅"里操作。</p>
<p><a href="?lang=en">English</a></p>`,
);

const en = page(
  "en",
  "Pulseling Privacy Policy",
  `<h1>Pulseling Privacy Policy</h1>
<p>Updated December 6, 2026.</p>
<h2>What we keep</h2>
<ul>
<li><b>One line of health totals per day</b>: steps, stand hours, active energy, flights climbed, sleep length and bedtime, deep-sleep share, overnight heart-rate variability, resting heart rate, minutes of each kind of workout, distance, and whether the watch was worn. Daily totals only: no minute-by-minute records, no location. The Data page in Settings shows the exact line sent.</li>
<li><b>Your game</b>: your pet, its collection and what's on its island.</li>
<li><b>Your account</b>: an anonymous account; with Sign in with Apple, also the identifier Apple gives us (no name, no email).</li>
<li><b>Friends</b>: your friend code, friendships, spars and gifts. Friends see only your pet, its name and its record.</li>
<li><b>Subscriptions</b>: the App Store's signed subscription records (product, expiry, refunds), to know whether Plus is on. We never see payment details.</li>
<li><b>Weather</b>: only the kind of sky (clear, rain, snow), to choose the next morning's wild monsters. No location is kept.</li>
</ul>
<h2>What we don't do</h2>
<ul><li>No selling data, no ads, no cross-app tracking.</li><li>Health data is used only to grow your pet, for nothing else, and is never shared with third parties.</li></ul>
<h2>Where it's stored</h2>
<p>On Cloudflare's servers, encrypted in transit.</p>
<h2>Deleting</h2>
<p>Choose "Delete all data" in the app's Settings: the account and everything above is deleted from the server at once. To cancel a subscription, go to iPhone Settings → Apple Account → Subscriptions.</p>
<p><a href="?lang=zh">中文</a></p>`,
);

export const privacyPage = (locale: string) => (locale === "zh" || locale === "zh-hant" ? zh : en);
