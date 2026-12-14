/**
 * What it may say about health in general (docs/design/44 §1): each line reviewed with the code, with its source and
 * what it must not be turned into. The model may only quote these; "studies say" without one is sent back.
 * A new line needs a source link; changing one goes through review.
 */
import type { Topic } from "./health";

export interface HealthFact {
  id: string;
  /** The topics it belongs to: it goes into the prompt only when the question is about one of them. */
  topics: Topic[];
  /** What it may say, in plain words. */
  says: string;
  /** The numbers and the why behind it (sport-facts.ts): what lets it answer like a coach and not a slogan. */
  detail?: string;
  /** What it must not be turned into. */
  not: string;
  source: string;
  /** Words a question about it would use (sport-facts.ts): how knowledge.ts finds it without the model. */
  keys?: string[];
}

export const HEALTH_FACTS: HealthFact[] = [
  {
    id: "who.activity",
    topics: ["week", "train"],
    says: "成年人每周 150 到 300 分钟中等强度活动，或 75 到 150 分钟高强度，也可以两者搭配；每周至少 2 天力量训练；做一点比不做好，多做更好",
    not: "不说没达标就不健康",
    source: "https://www.who.int/europe/publications/i/item/9789240014886",
  },
  {
    id: "steps.mortality",
    topics: ["steps", "week"],
    says: "每天走得越多，长期来看越好，到一定步数后好处趋平：60 岁以上大约 6000 到 8000 步，60 岁以下大约 8000 到 10000 步",
    not: "这是人群里的关联，不是个人保证；不说走够就不会生病",
    source: "https://doi.org/10.1016/S2468-2667(21)00302-9",
  },
  {
    id: "sleep.adult",
    topics: ["sleep", "ready"],
    says: "成年人规律地每晚睡 7 小时以上比较好；睡的时间规律和睡得好不好同样重要；一个晚上说明不了什么，要看一周",
    not: "不评判单个晚上",
    source: "https://aasm.org/advocacy/position-statements/adult-sleep-duration-health-advisory/",
  },
  {
    id: "rhr.self",
    topics: ["heart", "ready"],
    says: "静息心率要跟你自己的平常比；短时间比平常高，常和没睡好、喝酒、累着了或者着凉有关",
    not: "不给人群的正常值下结论，不说心脏有问题",
    source: "https://research.google/blog/the-anatomy-of-a-personal-health-agent/",
  },
  {
    id: "hrv.self",
    topics: ["heart", "ready"],
    says: "HRV 每个人差别很大，只跟你自己近 4 周的范围比；手表测的方式和别的设备不同，数字不能直接拿来比",
    not: "不跟别人比，不说高低代表健康",
    source: "https://pmc.ncbi.nlm.nih.gov/articles/PMC5624990/",
  },
  {
    id: "vo2.age",
    topics: ["fitness"],
    says: "最大摄氧量会随年龄慢慢往下走，坚持有氧可以让它涨回来一些；手表给的是估算值，看趋势比看单个数字更有用",
    not: "不按人群打分",
    source: "https://pmc.ncbi.nlm.nih.gov/articles/PMC4919021",
  },
  {
    id: "load.ratio",
    topics: ["train", "fitness"],
    says: "这周的训练量跟前 4 周比，多了就循序渐进地加，少了也没关系",
    not: "不说超过多少就会受伤",
    source: "https://pmc.ncbi.nlm.nih.gov/articles/PMC8138569",
  },
  {
    id: "rest.signs",
    topics: ["ready", "train"],
    says: "状态差的时候，轻松活动或者休息也算训练的一部分",
    not: "不叫人带着不舒服硬练",
    source: "docs/design/41",
  },
];

/** The lines that belong to these topics, as the model sees them. */
export const factsFor = (topics: Topic[]) => HEALTH_FACTS.filter((f) => f.topics.some((t) => topics.includes(t))).map((f) => ({ id: f.id, 说法: f.says, 不能说成: f.not }));
