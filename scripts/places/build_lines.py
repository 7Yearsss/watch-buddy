"""Writes apps/apple/iOS/World/Places/lines.json: what residents and visitors say (docs/design board 51).

Each species has a personality; each personality has lines for strangers (0 hearts), acquaintances (1-2), friends
(3+, may say the pet's name as {pet}), one per time of day, and one for a day you walked a lot. zh-Hant comes from
zh-Hans through OpenCC (pip install opencc-python-reimplemented).
"""
import json
from pathlib import Path

from opencc import OpenCC

T = OpenCC("s2twp")

PERSONALITY = {
    # the yard's visitors
    "sprout": "cheery", "puddle": "sleepy", "spark": "cheery", "zap": "curious", "pebble": "grumpy",
    "knuckle": "proud", "feather": "shy", "murk": "shy", "wyrmling": "proud", "thornback": "grumpy",
    "coralis": "sleepy", "cinderfox": "proud", "voltail": "curious", "dunemole": "sleepy", "brawlbit": "cheery",
    "skylark": "curious", "umbra": "shy", "elderwyrm": "grumpy",
    # the places' residents
    "leafcat": "sleepy", "sproutbug": "cheery", "tit": "curious",
    "capybara": "sleepy", "startapir": "shy", "squirrel": "cheery",
    "dolphin": "cheery", "emberrat": "grumpy", "wavedolphin": "curious",
    "frostdeer": "shy", "snowfox": "proud", "moth": "grumpy",
}

# (zh, en, ja, ko)
L = {
    "shy": {
        "s": [("……你、你好。", "…h-hi.", "……こ、こんにちは。", "……아, 안녕."),
              ("别一直看我啦。", "Don't stare so much.", "そんなに見ないで。", "너무 쳐다보지 마."),
              ("我只是路过……", "I was just passing…", "通りかかっただけ……", "그냥 지나가던 중……")],
        "a": [("又见面了呢。", "We meet again.", "また会ったね。", "또 만났네."),
              ("今天……也来了啊。", "You came… today too.", "今日も……来たんだ。", "오늘도…… 왔구나."),
              ("我有点习惯你了。", "I'm getting used to you.", "ちょっと慣れてきた。", "조금 익숙해졌어.")],
        "f": [("{pet}，我等你好久了。", "{pet}, I was waiting for you.", "{pet}、ずっと待ってた。", "{pet}, 계속 기다렸어."),
              ("跟你在一起不紧张了。", "I'm not nervous with you anymore.", "あなたといると緊張しない。", "너랑 있으면 안 떨려."),
              ("偷偷给你留了位置。", "I saved you a spot.", "こっそり席とっといた。", "몰래 자리 맡아뒀어."),
              ("明天也来，好吗？", "Come tomorrow too?", "明日も来てくれる？", "내일도 올 거지?")],
        "m": [("早……还没睡醒。", "Morning… still sleepy.", "おはよ……まだ眠い。", "좋은 아침…… 아직 졸려.")],
        "d": [("太阳好大，躲一下。", "So sunny. Hiding a bit.", "日差しが強い、隠れよう。", "햇볕이 세다, 숨어야지.")],
        "e": [("傍晚最安静了。", "Evenings are the quietest.", "夕方がいちばん静か。", "저녁이 제일 조용해.")],
        "n": [("这么晚了还出来？", "Out so late?", "こんな遅くに？", "이렇게 늦게?")],
        "w": [("你今天走了好远……", "You walked so far today…", "今日はたくさん歩いたね……", "오늘 많이 걸었구나……")],
    },
    "cheery": {
        "s": [("嗨！新面孔！", "Hi! A new face!", "やあ！はじめまして！", "안녕! 처음 보네!"),
              ("欢迎欢迎！", "Welcome, welcome!", "いらっしゃい！", "어서 와, 어서 와!"),
              ("你从哪儿来的呀？", "Where'd you come from?", "どこから来たの？", "어디서 왔어?")],
        "a": [("是你！今天也好！", "It's you! Good day!", "君だ！今日もいい日！", "너구나! 오늘도 좋은 날!"),
              ("要不要一起转转？", "Wanna look around together?", "一緒に回ろうよ！", "같이 한 바퀴 돌래?"),
              ("我今天心情超好！", "I'm in a great mood today!", "今日は最高の気分！", "오늘 기분 최고야!")],
        "f": [("{pet}！最想见你了！", "{pet}! I missed you most!", "{pet}！会いたかった！", "{pet}! 제일 보고 싶었어!"),
              ("你一来就热闹了。", "It's lively when you're here.", "君が来るとにぎやか。", "네가 오면 북적북적해."),
              ("我们是好朋友吧！", "We're best friends, right?", "僕たち親友だよね！", "우리 친한 친구지!"),
              ("今天玩什么？", "What shall we play today?", "今日は何して遊ぶ？", "오늘은 뭐 하고 놀까?")],
        "m": [("早上好！精神满满！", "Morning! Full of beans!", "おはよう！元気いっぱい！", "좋은 아침! 기운 넘쳐!")],
        "d": [("今天天气真好呀！", "What a lovely day!", "いい天気だね！", "날씨 진짜 좋다!")],
        "e": [("晚霞好漂亮！", "Look at the sunset!", "夕焼けきれい！", "노을 예쁘다!")],
        "n": [("夜里也挺好玩的！", "Night's fun too!", "夜も楽しいね！", "밤도 재밌어!")],
        "w": [("哇，走了这么多步！", "Wow, so many steps!", "わあ、たくさん歩いたね！", "와, 엄청 걸었네!")],
    },
    "grumpy": {
        "s": [("哼，谁啊。", "Hmph. Who are you?", "ふん、誰だ。", "흥, 누구야."),
              ("别踩我的地盘。", "Off my patch.", "縄張りに入るな。", "내 자리 밟지 마."),
              ("看什么看。", "What are you looking at?", "何見てんだ。", "뭘 봐."),],
        "a": [("又是你啊……行吧。", "You again… fine.", "またお前か……まあいい。", "또 너냐…… 뭐 좋아."),
              ("我才没在等你。", "I wasn't waiting for you.", "待ってなんかない。", "기다린 거 아니거든."),
              ("今天就勉强聊两句。", "I'll chat. Briefly.", "少しだけ話してやる。", "오늘은 잠깐만 얘기해 줄게.")],
        "f": [("{pet}，来了就坐。", "{pet}. Sit, since you're here.", "{pet}、来たなら座れ。", "{pet}, 왔으면 앉아."),
              ("……其实挺高兴的。", "…I'm actually glad.", "……実は嬉しい。", "……사실 좀 기뻐."),
              ("别告诉别人我笑了。", "Don't tell anyone I smiled.", "笑ったのは内緒な。", "내가 웃은 거 비밀이야."),
              ("明天别迟到。", "Don't be late tomorrow.", "明日は遅れるなよ。", "내일 늦지 마.")],
        "m": [("一大早的，吵。", "So early. So loud.", "朝から騒がしい。", "아침부터 시끄러워.")],
        "d": [("太热了，烦。", "Too hot. Ugh.", "暑い、うんざり。", "너무 더워, 짜증나.")],
        "e": [("总算凉快了。", "Finally cooler.", "やっと涼しくなった。", "이제야 좀 시원하네.")],
        "n": [("这么晚还不睡？", "Not asleep yet?", "まだ寝ないのか？", "아직도 안 자?")],
        "w": [("走那么多，腿不酸？", "All that walking. Legs OK?", "そんなに歩いて、足は平気か？", "그렇게 걷고 다리 안 아파?")],
    },
    "sleepy": {
        "s": [("嗯……？谁……", "Mm…? Who…", "んー……？だれ……", "응……? 누구……"),
              ("哈啊——你好。", "*yawn* Hello.", "ふぁ〜、こんにちは。", "하암~ 안녕."),
              ("慢慢来，不急。", "No rush. Take it slow.", "ゆっくりでいいよ。", "천천히 해, 급할 거 없어.")],
        "a": [("你来啦……我刚醒。", "Oh, you… I just woke up.", "来たんだ……今起きた。", "왔구나…… 방금 깼어."),
              ("一起晒太阳吗？", "Sunbathe with me?", "一緒にひなたぼっこする？", "같이 햇볕 쬘래?"),
              ("这里很舒服的。", "It's comfy here.", "ここ、気持ちいいよ。", "여기 편해.")],
        "f": [("{pet}……靠着我睡吧。", "{pet}… lean on me and nap.", "{pet}……もたれて寝ていいよ。", "{pet}…… 기대서 자."),
              ("有你在，睡得香。", "I sleep better with you around.", "君がいるとよく眠れる。", "네가 있으면 잘 자져."),
              ("今天也慢慢的吧。", "Let's take it slow today too.", "今日もゆっくりね。", "오늘도 느긋하게."),
              ("梦里见过你哦。", "I saw you in a dream.", "夢で会ったよ。", "꿈에서 봤어.")],
        "m": [("早……再睡五分钟。", "Morning… five more minutes.", "おは……あと五分。", "좋은 아…… 5분만 더."),],
        "d": [("午觉时间到了。", "Nap time.", "お昼寝の時間。", "낮잠 시간이야.")],
        "e": [("快到睡觉时间了。", "Almost bedtime.", "そろそろ寝る時間。", "곧 잘 시간이야.")],
        "n": [("呼……呼……", "Zzz… zzz…", "すう……すう……", "쿨…… 쿨……")],
        "w": [("走那么多，今晚好好睡。", "All that walking — sleep well tonight.", "たくさん歩いたね、今夜はよく眠って。", "많이 걸었으니 오늘 밤 푹 자.")],
    },
    "curious": {
        "s": [("咦？你是什么？", "Ooh? What are you?", "あれ？君はなに？", "어? 넌 뭐야?"),
              ("让我看看你！", "Let me look at you!", "よく見せて！", "좀 보여줘!"),
              ("你身上有外面的味道。", "You smell like outside.", "外のにおいがする。", "바깥 냄새가 나.")],
        "a": [("今天发现了什么？", "Find anything today?", "今日は何か見つけた？", "오늘 뭐 찾았어?"),
              ("那边有奇怪的石头！", "There's a weird rock over there!", "あっちに変な石がある！", "저기 이상한 돌 있어!"),
              ("你去过多远的地方？", "How far have you been?", "どこまで行ったことある？", "얼마나 멀리 가 봤어?")],
        "f": [("{pet}，带我去冒险！", "{pet}, take me on an adventure!", "{pet}、冒険に連れてって！", "{pet}, 모험 데려가 줘!"),
              ("我给你攒了个秘密。", "I saved a secret for you.", "君に秘密をとっておいた。", "너한테 줄 비밀 모아뒀어."),
              ("下次去哪儿？", "Where to next?", "次はどこ行く？", "다음엔 어디 가?"),
              ("你知道的好多啊！", "You know so much!", "物知りだね！", "너 진짜 많이 안다!")],
        "m": [("早上的露水亮晶晶！", "Morning dew sparkles!", "朝つゆがキラキラ！", "아침 이슬이 반짝반짝!")],
        "d": [("云的形状像你！", "That cloud looks like you!", "あの雲、君みたい！", "저 구름 너 닮았어!")],
        "e": [("星星快出来了吧？", "Stars soon?", "そろそろ星が出るかな？", "곧 별 뜨려나?")],
        "n": [("夜里有好多声音。", "So many sounds at night.", "夜はいろんな音がする。", "밤엔 소리가 많아.")],
        "w": [("走了那么远，看到什么了？", "You went so far — what did you see?", "遠くまで歩いたね、何を見た？", "멀리 걸었네, 뭐 봤어?")],
    },
    "proud": {
        "s": [("你知道我是谁吗？", "Do you know who I am?", "私が誰か知ってる？", "내가 누군지 알아?"),
              ("想认识我，得努力。", "Earn it if you want to know me.", "仲良くなりたいなら頑張って。", "친해지고 싶으면 노력해."),
              ("还算有点眼光。", "You've got some taste.", "見る目はあるね。", "보는 눈은 있네.")],
        "a": [("嗯，你还不错。", "Hm, you're not bad.", "ふむ、悪くない。", "음, 나쁘지 않아."),
              ("今天的你比昨天强。", "You're better than yesterday.", "昨日より強くなったね。", "어제보다 나아졌네."),
              ("勉强算你一个朋友。", "I'll almost call you a friend.", "友だちと呼んでもいいかも。", "친구라고 쳐 줄게, 간신히.")],
        "f": [("{pet}，我最认可你。", "{pet}, you're the one I rate.", "{pet}、君を一番認めてる。", "{pet}, 난 너를 제일 인정해."),
              ("跟我并肩，够格了。", "You've earned a place beside me.", "肩を並べる資格がある。", "내 옆에 설 자격 있어."),
              ("别输给别人哦。", "Don't lose to anyone.", "誰にも負けないでね。", "아무한테도 지지 마."),
              ("我以你为荣。", "I'm proud of you.", "君を誇りに思う。", "네가 자랑스러워.")],
        "m": [("早起的才配得上我。", "Early risers are my kind.", "早起きは私の仲間。", "일찍 일어나야 내 친구지.")],
        "d": [("阳光最衬我了。", "Sunlight suits me best.", "日の光が一番似合う。", "햇빛이 제일 잘 어울려.")],
        "e": [("晚风里我最好看。", "I look best in the evening breeze.", "夕風の中の私が一番。", "저녁 바람 속의 내가 최고야.")],
        "n": [("夜里也不能松懈。", "No slacking at night.", "夜も気を抜かない。", "밤에도 방심하면 안 돼.")],
        "w": [("今天走得像样，我看见了。", "Proper walking today. I noticed.", "今日はよく歩いた、見てたよ。", "오늘 제대로 걸었네, 봤어.")],
    },
}


def five(t):
    zh, en, ja, ko = t
    return {"zh-Hans": zh, "en": en, "ja": ja, "ko": ko, "zh-Hant": T.convert(zh)}


out = {"species": PERSONALITY, "lines": {p: {k: [five(t) for t in v] for k, v in d.items()} for p, d in L.items()}}
for p, d in L.items():
    assert sum(len(v) for v in d.values()) == 15, p
dest = Path(__file__).resolve().parents[2] / "apps/apple/iOS/World/Places/lines.json"
dest.write_text(json.dumps(out, ensure_ascii=False, indent=1), encoding="utf-8")
print(dest, len(PERSONALITY), "species")
