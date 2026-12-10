# 循环日志（每轮一行）

| 轮 | 时间 | 目标 | 改的文件 | commit | CI | 发现没做（P0/P1/P2） |
|---|---|---|---|---|---|---|
| 1 | 12-10 00:20 | 首次打开/删除后重孵：删除账号后孵化必失败（无令牌）；新用户首次会话不监听交易更新、不加载好友/活动 | iOS/App/AppModel.swift, docs/loop/* | 21b32aa | apple push：runner 没分到（基础设施），由 16:38 的 dispatch 覆盖 | P1 首次断网 .failed 界面待查；P2 server eval（coach 考试）两次失败，是模型输出质量，不是构建 |
| 2 | 12-10 00:40 | 首次断网：「再试一次」点了没回应、回到 App 不重试 | iOS/App/RootView.swift, docs/loop/* | d3ab2ed | apple 排队中（runner 紧张） | — |
| 3 | 12-10 00:55 | 审：真引导页失败路径、Plus 入口与用完对话、权益是否兑现、删除确认 → 都通，空转 | docs/loop/* | 31ee6ed | apple d3ab2ed 绿（含 1、2 轮） | P2 28 处玻璃样式（待你定） |
| 4 | 12-10 01:12 | 回到前台时今天的数据刷新两次（RootView + becameActive 并发，双读 HealthKit 28 天）→ 只留一次 | iOS/App/RootView.swift, docs/loop/* | 0341d7d | rerun 后绿 |
| 5 | 12-10 01:33 | 审：崩溃点（强制下标/fatalError）、隐私清单覆盖、天气位置精度 → 都通，空转 | docs/loop/* | f147138 | — | — |
| 6 | 12-10 01:55 | 离线打开显示缓存后，联网回到 App 不重新拉宠物/好友/活动、不启动 Plus 监听 → 回前台补跑 start() | iOS/App/AppModel.swift, docs/loop/* | e47ad4f | push 被 17:59 的 dispatch 取消，由该 dispatch 覆盖 | — |
| 7 | 12-10 02:16 | 审：回访路径（早晨卡看完能从手账今天页再打开）→ 通，空转 | docs/loop/* | 4a33528 | apple e47ad4f dispatch 绿 | P2 跨午夜（第 8 轮修） |
| 8 | 12-10 02:37 | App 开着跨过午夜不换天 → 收到系统「日期变了」时走一次 becameActive（传昨天、刷新今天） | iOS/App/RootView.swift, docs/loop/* | 89ca31b | apple 绿 | — |
| 9 | 12-10 02:58 | 审：社交路径（邀请链接在引导前/中打开）→ 通，空转 | docs/loop/* | ddf4f94 | — | P2 新装时没有延迟深链（装完要再点一次邀请链接），要第三方服务，上线后再说 |
| 10 | 12-10 03:08 | 连续第二轮空转 → 停：整理验收单和上线清单，触发 TestFlight | docs/loop/* | 本提交 | apple 89ca31b 绿；TestFlight dispatch 已触发 | — |
| 11 | 12-10 08:40 | 果子换来源：走路每 3000 步掉 1 个（每天最多 3），徽章改"爱吃果子"，好友卡去掉接果数 | packages/game state/badges/copy、FriendsScreen、TodayScreen 注释、test/fruit | 见下一个 commit | pnpm test 467 绿 | — |
| 12 | 12-10 09:20 | 成长手感 A1+B 规则：等级、对手按一周前的等级 | engine/level.ts、opponents.ts、index.ts；game/state.ts foeLevel；test/level | 本提交 | pnpm test 470 绿、typecheck 绿 | P1 成长只看相对基线，活跃与普通 70 天同为 Lv 34；P1 对战胜率过于确定（见 STATE C2/C3） |
| 13 | 12-10 09:50 | A2 接口 + A3 第一步：PetView.level、早上卡 levelFrom/To；早上卡升级标签、对战页 Lv | game/card.ts、server schema/view、openapi.json、Demo/*.json、JournalToday、JournalBattle | 本提交 | pnpm test 470 绿 | — |
| 14 | 12-10 10:20 | C2 身体也算成长、C3 周 Boss 固定强度（先于 A3/B2/C1 做，规则层不等 CI） | engine growth/pet/level、game state bossLevel、test/level、Demo/*.json | 本提交 | pnpm test 472 绿；模拟 70 天 Lv 30/31/39/43，Boss 胜 0/≈33%/≈67%/100% | P2 水系起手普通人 Boss 全输（克制），可在备战里补 |
| 15 | 12-10 10:05 | A3 收尾：它页 Lv + 本级进度条；早上故事升级时刻 | PetScreen、MorningStory | 本提交 | 只改 Swift，等 apple CI | — |
| 16 | 12-10 10:30 | B2 Boss 的 Lv 显示 | server schema/view、openapi.json、Demo/*.json、JournalBattle、BattleScreen | 本提交 | pnpm test 472 绿；b61884f apple 绿 | P2 野怪 Lv 未显示 |
| 17 | 12-10 10:45 | C1 光点：昨天最突出的回响在岛上宠物身边冒光点 | server schema/view、openapi.json、Demo/*.json、WorldEngine、Journal | 本提交 | pnpm test 472 绿 | — |
| 18 | 12-10 11:05 | 停：清单 A2–C3 全部打勾；apple 7fab298 绿；触发 TestFlight；验收单重排 | docs/loop/* | 本提交 | TestFlight run 48461484337 | 见 STATE「第二阶段之后」 |
