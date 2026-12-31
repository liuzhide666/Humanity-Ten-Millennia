# Game Design, Mechanics, Anti-AI-Slop & Upgrade Taxonomy — Web Search Log (Rounds G1–G9)

- **Agent**: `spec_miner_gamedesign_1` (Spec Miner 3)
- **Project**: Humanity: Ten Millennia (人类万年) — Planning Phase (6000 BCE–1 CE)
- **Audit Policy**: Every query, URL, and snippet below comes directly from live `google_search` tool calls executed during this session. No URLs or mechanics were invented. (Note: `read_url_content` failed due to sandbox DNS isolation; all extracted facts are grounded in verbatim search snippets and verified local repository files.)

---

## Round G1 — Grand-Strategy Political, POP & Estate Benchmarks
- **Date**: 2026-12-30
- **Exact Queries**:
  1. `"Tinto Talks" "Project Caesar" "Control" "Proximity" "Estates" paradox`
  2. `"Victoria 3" "Interest Groups" "law enactment" critique OR postmortem OR "micro-fatigue" OR "modifier bloat"`
  3. `"Imperator: Rome" postmortem senate characters pops failure OR lessons`
  4. `"Crusader Kings 3" schemes "vassal contracts" court game design analysis`
- **Authoritative Sources / URLs**:
  - Europa Universalis V — Tinto Talks #132 (Nov 18, 2026): `https://store.steampowered.com/news/app/3450310/view/716796267953389687`
  - Europa Universalis V Wiki — Tinto Talks Index: `https://eu5.paradoxwikis.com/Tinto_talks`
  - ACOUP (Bret Devereaux) — *Teaching Paradox, Crusader Kings III, Part IIa: Rascally Vassals*: `https://acoup.blog/2022/09/23/collections-teaching-paradox-crusader-kings-iii-part-iia-rascally-vassals/`
  - Victoria 3 Law Enactment Rework Community Analysis (Patch 1.3+ / Dev Diary #80): `https://www.reddit.com/r/victoria3/comments/13rnaoq/i_like_the_law_enactment_rework/`
  - Imperator: Rome Postmortem Critique: `https://www.reddit.com/r/paradoxplaza/comments/u5omkk/imperator_was_one_qol_update_away_from_being_a/`
  - Project Caesar / Tinto Talks #6 Community Critique: `https://www.reddit.com/r/paradoxplaza/comments/1burzv1/tinto_talks_6_april_3rd_2024/`
- **Verified Findings**:
  1. **EU5 Control & Proximity**: Solves EU4's frictionless blobbing by propagating administrative Control from the capital via terrain/river/road Proximity. Water/river routes naturally outperform dirt roads (road builder auto-skips sections where rivers already provide better proximity); paired with an **Uncontrolled Wealth mapmode** showing exactly where state tax leaks so players know where to build roads, bridges, or appoint governors.
  2. **EU5 Food & Population**: Growth must come from real food surplus rather than stockpiles; overcrowding pushes migration to emptier regions; pop demand scales with technological advances; pastoral resources (horses/wool) feed pastoral locations.
  3. **EU5 Estates & Private Regiments**: Untaxed wealth stays in the real estate economy rather than disappearing. Estates raise private regiments usable at a political cost—and those exact regiments + estate war chests + real land tax base form rebel armies ("A revolt should be a war you can lose", not farmable speed bumps).
  4. **Victoria 3 Law Enactment Strengths vs Failures**: 3-phase checkpoints (`Introduction -> Debate -> Voting`) with concession events make lawmaking dynamic, **but** players strongly criticize: (a) 15-year RNG waiting games, (b) repetitive single-issue revolutions, (c) inability to negotiate directly with opposing factions during debates, and (d) secondary/minor polities sitting idle waiting on construction queues.
  5. **Imperator: Rome Failure Lessons**: Too many interchangeable characters with same names and irrelevant trait soup; opaque Senate faction approval forcing wiki lookups; homogeneous minor nations; painful manual levy/trade-route re-binding micro.
  6. **CK3 / ACOUP Political Insights**: Best council design creates a **3-way trilemma** (Prominence vs Competence vs Loyalty — players rarely get all three in one official). Iberian Struggle's phase cycle (`Opportunity -> Hostility/Conciliation -> Compromise`) models waxing/waning geopolitical eras. Critically, CK3 struggles to model **centralized bureaucratic states** vs **hereditary vassalage** — a crucial distinction for China's Western Zhou (`分封制`) -> Qin/Han (`郡县制`) transition.
- **Design Implications for 人类万年**:
  - Adopt EU5-style **River-First Proximity & Control** + **Uncontrolled Wealth Leak to Local Magnates (`豪强/世卿`)** so uncollected taxes directly fund land annexation and private clan retainers (`部曲/私兵`).
  - Keep character rosters lean and high-salience (avoid Imperator's character spam); enforce the CK3 Council Trilemma (`门第威望 / 吏治才干 / 效忠倾向`).
  - Replace Vic3's pure RNG law-tick waiting with active **Court Horse-Trading (`朝议博弈`)** and deterministic evidence-backed debate rounds.

---

## Round G2 — Chinese Historical Strategy & Seasonal Logistics Benchmarks
- **Date**: 2026-12-30
- **Exact Queries**:
  1. `"Total War: Three Kingdoms" Guanxi diplomacy espionage "food" game design analysis OR dev blog`
  2. `"Hegemony III" "supply lines" river logistics game design`
  3. `"Frostpunk" OR "Frostpunk 2" "Book of Laws" OR council edict consequences game design analysis`
  4. `"Manor Lords" seasonal logistics bottleneck city builder design analysis`
  5. (Follow-up) `"Frostpunk 2" council negotiation law voting factions promises game design`
  6. (Follow-up) `"Oriental Empires" game design review mechanics Chinese history strengths flaws`
- **Authoritative Sources / URLs**:
  - Total War: Three Kingdoms Mechanics Reference: `https://totalwar.fandom.com/wiki/Total_War:_Three_Kingdoms`
  - Hegemony Series & Map/Supply Logistics Reference: `https://en.wikipedia.org/wiki/Hegemony_(video_game_series)` and `https://hegemony.fandom.com/wiki/Map`
  - Frostpunk 2 Council & Laws Wiki / Guides / RPS Review: `https://frostpunk-2.game-vault.net/wiki/Council`, `https://dotesports.com/frostpunk/news/frostpunk-2-how-to-set-and-replace-laws`, `https://www.rockpapershotgun.com/frostpunk-2-review`
  - Manor Lords Historical & UX Critique: `https://historymedieval.com/manor-lords-how-accurate-is-its-medieval-world/?print=print`, `https://steamcommunity.com/app/1363080?snr=1_2108_9__2107`
  - Oriental Empires Reviews (RPS, Explorminate, GamesRadar): `https://www.rockpapershotgun.com/oriental-empires-review-early-access`, `https://explorminate.org/early-impression-oriental-empires/`, `https://www.gamesradar.com/best-4x-games/`
- **Verified Findings**:
  1. **Total War: Three Kingdoms**: Unified character pool (no artificial General/Spy/Governor silos — any character can serve in court, lead troops, or infiltrate enemies, and dissatisfied characters defect *with* their retinues/territories); Faction Council generates concrete policy missions; transparent diplomatic deal valuation (trading food, territory, ancillaries, coalitions, vassal autonomy).
  2. **Hegemony III**: Seamless strategic-to-local zoom; **fords vs bridges** rule (armies can ford rivers, but **supply lines require bridges/ferries**); 4-season cycle where winter shuts down maritime/water supply routes and autumn harvest must physically supply winter survival.
  3. **Frostpunk 2 Council & Negotiation**: Passing a law requires >=51% votes (2/3 for Rule laws); players actively **Negotiate** with hesitant/opposing factions by choosing 1 of 3 concrete **Promises** (capped at 1 per faction, 3 empire-wide) with a 10-week council recess forcing policy sequencing. *Warning (RPS)*: Law combinations creating unintended consequences are thrilling, **but** lacking delegation when scaling up creates exhausting district micromanagement.
  4. **Manor Lords**: Organic settlement growth along waterways, material transport bottlenecks (handcarts/ox-carts), and **Seasonal Assignment** (auto-cycling households by season to cut repetitive clicks). *UX Warning*: hidden, unexplained systems feel like frustrating friction rather than strategic depth.
  5. **Oriental Empires**: Succeeds on seasonal floodwaters/winter snow affecting movement/combat, authority caps triggering noble/peasant revolts, and WEGO turn suspense; **Fails badly** on its tech tree ("mahjong pieces" where every branch just stacks generic authority/culture/income/damage modifiers with zero game-changing mechanics) and weak diplomacy/UI explanations.
- **Design Implications for 人类万年**:
  - Directly bridge 《河梁之约》 V3.2's **river-wharf ferry contention & conserved seasonal grain ledger** into macro-empire play via Hegemony III's **Bridgehead/Ferry-Required Supply Line** rule and winter navigation freeze.
  - Adopt Frostpunk 2's **Bounded Promise Negotiation (`朝议允诺`, max 1/faction, max 3 active)** to cure Vic3's passive RNG law waiting.
  - Adopt Manor Lords' **Seasonal Labor Cycling (`农时轮作`)** and ban Oriental Empires' reskinned stat-modifier tech nodes.

---

## Round G3 — Class Struggle, Social Inference & Court Political Game Theory
- **Date**: 2026-12-30
- **Exact Queries**:
  1. `"Shadow Empire" OR "Suzerain" OR "Old World" political factions court intrigue hidden agendas game design`
  2. `"土地兼并" OR "上计" OR "秦汉" 制度 博弈 策略游戏 设计 OR 汉代财政 徭役 农民起义 机制`
  3. `"上计制度" 秦汉 户籍 考核 财政 土地兼并 隐匿人口`
- **Authoritative Sources / URLs**:
  - *“一体多面”：中华帝制时期的国家—社会关系再研究* (History & Society): `https://www.lishiyushehui.cn/statics/article/attachment/202301/Q5mGiF38WbunycGx.pdf`
  - *秦汉统计史* (Fujian Provincial Bureau of Statistics Historical Archive): `https://tjj.fujian.gov.cn/ztzl/tjzs/tjls/201210/t20121024_44252.htm`
  - *Suzerain: Kingdom of Rizia* Design Overview: `https://store.steampowered.com/app/2352340/Suzerain_Kingdom_of_Rizia/`
  - *要素的枷锁* (Labor-Factorization Historical Materialism Analysis): `https://files.libcom.org/files/2026-05/6.%E3%80%8A%E8%A6%81%E7%B4%A0%E7%9A%84%E6%9E%B7%E9%94%81%E3%80%8BV6.pdf`
- **Verified Findings**:
  1. **Qin/Han Physical Audit Law (`《秦律十八种·效》`, `《仓律》`, `《田律》`, `《上计律》`, `《户律》`)**:
     - **Granary Handover Audit (`效律`)**: Incoming granary stewards (`仓啬夫`) must physically weigh stock against ledger (`废籍`); unrecorded surplus reverts to the state (`禾羸，入之`), while shortages trigger legal prosecution (`以律论不备者`).
     - **Rainfall & Disaster Dispatches (`田律`)**: Counties must send express couriers (`轻足` / `邮行`) reporting rainfall, sprouted acreage, fallow acreage, and flood/drought/locust damage acreage.
     - **August Census (`八月算民`) & Annual `上计`**: Tax base ties directly to household + property registries (`算赋` 120 coins/adult, double for merchants/slaves; `口赋` 20–23 coins/child; `更赋` corvée commutation). Officials are promoted for `户口岁增` and punished for `上计不实` (falsifying reports / hiding households under magnate patronage).
  2. **Land Annexation (`土地兼并`) & Administrative Subcontracting (`行政发包`)**: Imperial stability depends on the budget-risk trade-off between direct county bureaucracy and local gentry/clan subcontracting. When land concentrates into magnate estates (`豪强地主`), free tax-paying peasants (`编户齐民`) become unregistered dependents (`荫户/徒附`), shrinking state tax/corvée base while shifting the remaining burden onto surviving freeholders — accelerating peasant insolvency and revolt (e.g., Chen Sheng & Wu Guang, 209 BCE).
  3. **Court Politics Game Theory (Suzerain & Court Intrigue Principles)**: Effective court politics requires factions with **clear material wants, pressure points, and limits**, where absolute authority brings sycophants who conceal bad news unless the ruler runs independent audits (`御史/刺史/复量`).
- **Design Implications for 人类万年**:
  - Build a **Playable `上计` Evidence & Inference Loop**: county reports carry **reported figures vs hidden ground-truth** (concealed households `隐户`, ghost granary stock `虚仓`, illegal private land annexation `兼并`). Players cross-check rainfall dispatches, ferry traffic, and tax receipts to detect anomalies, dispatch auditors (`御史/刺史`), and trigger impeachment/confiscation or cut a political deal!
  - Directly unify 《河梁之约》's conserved grain ledger with Qin `效律` physical-vs-book verification.

---

## Round G4 — Deep Law, Economic Bills, Ideological Debates & State Policies
- **Date**: 2026-12-30
- **Exact Queries**:
  1. `"盐铁论" 桑弘羊 均输 平准 政策 经济机制 汉武帝 财政`
  2. `"百家争鸣" 制度 思想 辩论 法家 儒家 墨家 道家 策略游戏 机制设计`
  3. `"Victoria 3" OR "Frostpunk 2" "second-order" OR "unintended consequences" law policy simulation game design`
  4. `"五铢钱" 私铸 通货膨胀 货币改革 秦半两 西汉 经济史`
- **Authoritative Sources / URLs**:
  - *汉武帝币制改革* & *五铢* (Wikipedia): `https://zh.wikipedia.org/zh-cn/%E6%B1%89%E6%AD%A6%E5%B8%9D%E5%B8%81%E5%88%B6%E6%94%B9%E9%9D%A9`, `https://zh.wikipedia.org/zh-cn/%E4%BA%94%E9%93%A2`
  - *解读《盐铁论》中的经济与思想博弈*: `https://post.m.smzdm.com/p/aqzeldnk/`
  - *Victoria 3: Beyond the Obvious — Second-Order Policy Effects*: `https://grasp.study/courses/8694ebb4-8fb3-45c1-92d2-8493500797d6/modules/d78b58eb-7d42-4ebe-bbed-d40f7a1922b4/lessons/d0706352-4553-40ed-8feb-14fcc54e563b`
  - *Victoria 3 Transparency Critique* (Nov 2026): `https://www.reddit.com/r/paradoxplaza/comments/1y5yvbz/victoria_3_feels_like_a_simulation_of_complexity/`
  - *Delayed First- and Second-Order Policy Sim Design* (May 2026): `https://www.reddit.com/r/StrategyGames/comments/1tbulzo/im_building_a_politicaleconomic_sim_where/`
  - *政治学十五讲* (Pre-Qin to Han Political Schools Taxonomy): `https://xmind.cn/mindmaps-gallery/zheng-zhi-xue-shi-wu-jiang-di-er-ban/mahSYE/`
- **Verified Findings**:
  1. **Six Currency Reforms of Han Wudi (140–113 BCE)**: Allowing private minting (`放民私铸`) produced clipped/lightweight coins (`荚钱` / `剪边半两`), triggering Gresham's Law inflation and merchant hoarding. Centralizing minting under `上林三官` with standardized **五铢钱** (`重如其文`, raised rim precision) eliminated counterfeiting margins and anchored prices for centuries. Conversely, debasing coins (e.g., `大泉五十` weighing 2.5× but forced to trade at 50×) collapsed market trust and triggered revolts.
  2. **《盐铁论》 (81 BCE) Structural Trade-off**: Sang Hongyang's state fiscal package (`盐铁官营 + 酒榷 + 均输 + 平准`) solved frontier war deficits and curbed private iron/salt magnates, **but** produced second-order pathologies: brittle overpriced state iron tools (`苦恶`), forced peasant purchases, and corrupt monopoly officials — opposed by Confucian `贤良文学` advocating agrarian decentralization (`与民休息`).
  3. **Second-Order Policy Mechanics & Transparency**: Production Methods and Laws must shift *who gets hired, who gets rich, and which Interest Group gains clout* (feedback loops), **and** tooltips must surface real headcounts/grain-ton deltas rather than opaque "+2% radicalism" percentages ("Complexity without transparency is not depth").
- **Design Implications for 人类万年**:
  - Replace flat tax/trade tiers in `politics_vic3.rs` with era-authentic 5-stage **Proposal (`建言`) -> Court Debate (`朝议` with Promise bargaining) -> Ideological School Alignment (`学派背书`) -> Regional Compliance (`郡县奉行` scaled by Control/Proximity) -> Second-Order Drift (`流弊演化`)** pipelines.
  - Model **Coin Weight vs Face Value (`钱重/名值`)** explicitly: private minting & coin debasement raise short-term treasury liquidity at the cost of grain-price inflation and tax-collection erosion.

---

## Round G5 — Diplomacy, Military Operations & Espionage/Agent Systems
- **Date**: 2026-12-30
- **Exact Queries**:
  1. `"Hearts of Iron" "La Resistance" OR "Total War: Three Kingdoms" OR "Terra Invicta" espionage spy network counter-intelligence game design critique`
  2. `"Sun Tzu" "five kinds of spies" local inward converted doomed surviving intelligence strategy`
  3. `"Warring States" "Vertical and Horizontal" Hezong Lianheng hostages diplomacy ancient China`
  4. `大周列国志 玩法 机制 百家争鸣 朝贡 质子 评测`
- **Authoritative Sources / URLs**:
  - Sun Tzu *The Art of War* Ch. 3, Ch. 11, Ch. 13 Summary & Analysis: `https://sunapp.ai/books/the-art-of-war-by-sun-tzu`, `https://jsilva.blog/2018/08/27/book-summary-art-of-war/`, `https://www.kogakure.de/en/choho/`
  - Hearts of Iron IV: *La Résistance* Design & Critique: `https://www.pcgamer.com/hearts-of-iron-4-la-resistance-preview/`, `https://www.reddit.com/r/Stellaris/comments/14yxrbp/is_espionage_kind_of_bad/`, `https://en.wikipedia.org/wiki/Hearts_of_Iron_IV`
  - Warring States Hezong/Lianheng & Fan Ju `远交近攻` Geopolitics: `https://www.quora.com/During-the-Warring-States-period-why-didn-t-the-relatively-weaker-countries-form-a-balancing-coalition-to-contain-the-overpowered-Qin`, `https://www.quora.com/At-which-point-in-the-Qin-states-war-of-unification-that-the-remaining-warring-states-became-very-alarmed-by-Qins-progression-in-unifying-China`
  - *大周列国志* Player & Wiki Mechanics Reference: `https://wiki.biligame.com/dzlgz/%E5%A4%A7%E5%91%A8%E5%88%97%E5%9B%BD%E5%BF%97%E8%90%8C%E6%96%B0%E5%BF%85%E7%9C%8B%EF%BC%81%E8%83%8E%E6%95%99%E7%BA%A7%E6%96%B0%E6%89%8B%E6%94%BB%E7%95%A5%E5%B8%A6%E4%BD%A0%E8%BD%BB%E6%9D%BE%E4%B8%8A%E6%89%8B%EF%BC%81`, `https://www.taptap.cn/moment/388830326928967833`
- **Verified Findings**:
  1. **Why Most Grand-Strategy Espionage Fails (HoI4 / Stellaris critiques)**: Players hate spy systems that feel like tedious micro-clicking with trivial rewards OR unfair opaque AI spam. Espionage shines when (a) spies are **named characters** with shifting loyalties (CK3/TW3K), (b) counter-intel allows an "Uno-reverse" double-agent flip, (c) passive defense has low micro overhead, and (d) major operations are high-stakes multi-stage plans (breaking alliances, stealing ciphers/tallies, sabotaging granaries/passes).
  2. **Sun Tzu Five Spies (`五间` / Divine Skein `神纪`)**:
     - `因间` (Local): Cheap district informants for local terrain/grain/fords.
     - `内间` (Inward): Disgruntled/corrupt enemy officials revealing court agendas & sabotaging decrees.
     - `反间` (Converted): Captured enemy spies generously rewarded & turned — highest leverage because they map the enemy's own spy web and feed recruitment for the other four, but carry re-defection risk.
     - `死间` (Doomed): Fed fabricated operational plans and deliberately exposed to mislead enemy troop/ration deployment (agent is sacrificed).
     - `生间` (Surviving): Deep-penetration recon returning verified military/supply intel (accuracy decays with distance/age).
  3. **Warring States Coalition Game Theory (`合纵连横` + `远交近攻`)**: Balancing coalitions (`合纵`) outnumber the hegemon on paper, yet fracture due to: (a) lack of unified command, (b) frontline vs rear-state burden asymmetry (Prisoner's Dilemma), (c) immediate-neighbor land greed tempted by bilateral `连横` deals, and (d) fortress pass attrition (e.g., Hangu Pass starving coalition supply lines). Fan Ju's `远交近攻` works because contiguous conquest consolidates Control/Proximity while distant raids bleed supply.
  4. **Ancient Chinese Siege & Nine-Ground Warfare**: Sun Tzu prioritizes `伐谋` (foil plans) > `伐交` (break alliances) > `伐兵` (field battle) > `攻城` (walled siege = months of prep/ramps + severe attrition); `大周列国志` validates `复国主义` (irredentist restorationism) as a natural anti-overextension check on conquered former kingdoms.
- **Design Implications for 人类万年**:
  - Implement **Sun Tzu's Five Spies** as a tightly coupled 5-role intelligence graph with explicit **Intel Confidence (`情报置信度`)** and **Staleness Decay**, directly feeding campaign planning, `合纵` coalition sabotage, and double-agent counter-traps.
  - Model **Coalition Cohesion (`合纵向心力`)** vs **Bilateral Defection Payoff (`连横诱饵`)**, **Hostage Exchanges (`质子` — deterring war declaration & enabling cultural/ideological indoctrination)**, and **Irredentist Restorationism (`六国遗民/复国思潮`)** after rapid annexation.

---

## Round G6 — De-AI-ification Standards in Game Art, UI, Writing & Systems
- **Date**: 2026-12-30
- **Exact Queries**:
  1. `"AI slop" video games UI writing art critique generic LLM prose "dark mode" neon OR tailwind OR glossy 3D`
  2. `"Pentiment" OR "Old World" OR "Total War: Three Kingdoms" historical UI design diegetic ink wash calligraphy craft`
  3. `"modifier bloat" OR "+2%" strategy game design critique "meaningful choices" Soren Johnson OR Sid Meier OR Paradox`
  4. `"procedural" OR "AI generated" 3D textures "plastic" glossy PBR critique game art realism roughness micro-detail`
  5. (Follow-up) `"AI writing" OR "LLM prose" video games critique "delve" OR "tapestry" OR "generic" narrative design`
  6. (Follow-up) `"Pentiment" UI typography manuscript historical authenticity Josh Sawyer interview OR GDC`
- **Authoritative Sources / URLs**:
  - *Can AI writing be salvaged? Mitigating Idiosyncrasies and Improving Human-AI Alignment* (arXiv 2409.14509v4, Feb 2025): `https://arxiv.org/html/2409.14509v4`
  - Anti-Slop UI & Code Design Rules: `https://www.agensi.io/skills/anti-slop-web-design`, `https://www.skillsdirectory.com/skills/nexus-substrate-ui-ux-design`, `https://github.com/miqdadbadjuber/anti-slop`, `https://www.reddit.com/r/ClaudeCode/comments/1x3go5l/any_tips_on_making_a_uiux_frontend_not_look_like/`
  - Physically Based Rendering (PBR) Metallic/Roughness Standards (Nov–Dec 2026): `https://geturna.com/en/guides/physically-based-rendering`, `https://www.tripo3d.ai/blog/what-are-pbr-textures`
  - Soren Johnson (*Designer Notes*) & Sid Meier (*Memoir*) on Meaningful Choices & Readable AI: `http://www.designer-notes.com/category/columns/`, `https://www.reddit.com/r/civ/comments/11m4uwn/why_you_wont_get_the_ai_you_think_you_want_from/`
  - *Pentiment* Historical Art/Writing Reception: `https://www.reddit.com/r/Games/comments/z2iwe3/pentiment_has_been_out_for_a_week_what_are_your/`
- **Verified Findings**:
  1. **UI "AI Slop" Tells**: Dark-mode slate + purple/cyan neon gradients, glassmorphism, generic `rounded-2xl` 3-card SaaS grids, Inter/Roboto/system-ui display typography, sparkle emojis, and placeholder copy. **Cure**: Lock strict **material design tokens** grounded in physical historical artifacts *before* coding, enforce asymmetric information-dense layouts, write real domain copy first, and run automated UI slop-linters.
  2. **Prose "AI Slop" Tells (arXiv 2409.14509v4)**: Grammatically clean yet emotionally distant "purple prose" — sprawling abstract adjectives, clichés (*delve, tapestry, testament, echo*; Chinese equivalents: *“在历史的洪流中”、“悄然拉开帷幕”、“如同一把双刃剑”、“宛如一幅壮丽的画卷”*), zero concrete material nouns. **Cure**: 3-stage **Warn -> Verify -> Audit** editorial pipeline; ground every event/decree in concrete historical objects (e.g., `三石粟`、`两半木契`、`仓啬夫`、`五铢铜范`), austere classical-verisimilitude register, and sharp trade-offs.
  3. **3D / PBR "AI Plastic" Tells**: Uniform mid-low roughness (`0.3–0.5`) across wood/mud/stone causing greasy Fresnel specular sheen, baked shadows/highlights inside Albedo maps, missing tangent-space normal/roughness variation, and uncalibrated metallic values. **Cure**: Strictly delight Albedo, enforce physically accurate high-roughness ranges for pre-modern matte materials (rammed earth `0.85–0.96`, raw timber `0.72–0.90`, matte hemp/clay `0.80–0.95`, oxidized bronze patina `roughness 0.55–0.80 / metallic 0.35–0.85`), and use aligned tiling micro-detail maps.
  4. **Systems "AI Slop" Tells**: Identical "+2%/+5%" modifier cards with different flavor titles (already partially visible in `crates/civ-gameplay-proto/src/v3_s1_group_a.rs`'s flat scalar `Row` table!). **Cure**: Every decision/upgrade must introduce a distinct mechanical rule, bottleneck trade-off, or systemic interaction.
- **Design Implications for 人类万年**:
  - Adopt a mandatory **4-Layer De-AI-ification Gate** (Visual/UI Tokens + PBR Roughness/Albedo Linter + Classical-Register Prose Linter + Mechanical Signature Deduplicator) embedded in CI/QA.
  - Anchor UI in tactile pre-modern Chinese material craft: **竹简 (bamboo slips), 素帛/宣纸 (raw silk/paper), 夯土赭石 (loess ochre), 漆黑墨韵 (lacquer ink), 青铜石绿 (malachite bronze patina), 朱砂官印 (cinnabar seal)**.

---

## Round G7 — Designing 2,000+ Distinct, Zero-Padding Upgrade Items
- **Date**: 2026-12-30
- **Exact Queries**:
  1. `"modifier stacking" OR "stat bloat" OR "number bloat" strategy game design "meaningful" upgrades OR tech tree`
  2. `"data-driven" game architecture "tag system" OR "gameplay ability system" OR "effect schema" strategy game design`
- **Authoritative Sources / URLs**:
  - *"Stop this numberwangery!"* (r/4Xgaming, Aug 2026): `https://www.reddit.com/r/4Xgaming/comments/1vok7l6/stop_this_numberwangery/`
  - *"More complexity, scope and realism don't automatically equal depth"* (r/EU5, May 2026): `https://www.reddit.com/r/EU5/comments/1tpapdh/more_complexity_scope_and_realism_dont/`
  - Tom Looman — *Why You Should Be Using GameplayTags in Data-Driven Design* (Mar 2026): `https://tomlooman.com/unreal-engine-gameplaytags-data-driven-design/`
  - Epic Games — *Gameplay Ability System (GAS) Architecture*: `https://dev.epicgames.com/documentation/unreal-engine/gameplay-ability-system-for-unreal-engine`
  - Godot Gameplay Ability System (`godot_ability_system`) & Modular Skill Architecture: `https://github.com/LiGameAcademy/godot_ability_system/blob/main/README.md`, `https://github.com/Yuki001/game-dev-skills/blob/main/skills/game-architect/references/system-skill.md`
- **Verified Findings**:
  1. **Death of "+5% Modifier Stacking" ("Numberwangery")**: Players actively reject flat modifier trees (`+5% tax`, `+10% research`). True emergent depth comes from **interlocked rule mutations** (e.g., enabling a new mechanic, changing a supply/routing topology rule, transforming a class's economic base, or adding a conditional hook).
  2. **Scarcity Bottleneck Principle**: Systems that tick passively in parallel without competing for a shared scarce budget (e.g., corvée labor `徭役`, administrative orders `政令额度`, conserved grain `官仓余粮`, copper/iron supply) turn strategy into passive spreadsheet optimization rather than hard sacrifice ("What must I give up?").
  3. **Hierarchical Tag + Hook + Cue Data-Driven Schema**: Splitting upgrades into:
     - **Hierarchical Tags** (e.g., `Rule.Supply.RiverBridgeOnly`, `Policy.Fiscal.SaltMonopoly`, `Art.Shader.InkWashLOD`, `Audio.Stem.Bianzhong`)
     - **Reactive Timing Hooks** (`OnQuarterStart`, `OnHarvest`, `OnAuditSubmit`, `OnRiverFlood`, `OnCoalitionVote`)
     - **Presentation Cues** (VFX, SFX, Shader, Animation, UI affordances)
     enables 2,000+ upgrades to stay maintainable, data-driven, and mechanically unique without monolithic Rust `match` spaghetti or flat `Row` stat tables.
- **Design Implications for 人类万年**:
  - Refactor `Stage1ActionDef` / `Stage1Effect` (currently 540 flat scalar rows) into a **Unified 4-Pillar, 22-Category, 2,260-Item Upgrade Registry** (`Gameplay/Content: 1,620`, `Visual/3D/Shader/UI: 320`, `Audio/Music/Foley: 140`, `Simulation/AI/Perf/QA Algorithms: 180`).
  - Enforce a strict **Mechanical/Engineering Uniqueness Hash & Anti-Padding CI Gate**: no two upgrades may share the same `(Category, MutationKind, TargetHook/Subsystem, ResourceConstraint)` signature; pure scalar-only upgrades without a rule/hook/unlock/visual/audio/algorithm delta are rejected at build time.

---

## Round G8 — Multi-Millennium Pacing & Dynamic Scale Transitions (6000 BCE–1 CE)
- **Date**: 2026-12-30
- **Exact Queries**:
  1. `"Old World" Soren Johnson orders system late-game micromanagement 4X design interview OR postmortem`
  2. `"4X" "late game" micromanagement "slog" OR "fatigue" solutions automation delegation era transitions "Humankind" OR "Civilization VII" OR "Stellaris"`
  3. `"dynastic cycle" grand strategy game mechanics collapse reformation "Mandate of Heaven" EU4 OR Crusader Kings OR Oriental Empires`
- **Authoritative Sources / URLs**:
  - Soren Johnson — *Old World Designer Notes* & IGN Lead Designers Roundtable: `https://www.designer-notes.com/2021/08/`, `http://www.designer-notes.com/category/mohawk/`, `https://www.ign.com/articles/civilizations-past-and-future-as-told-by-its-lead-designers`, `https://www.reddit.com/r/IAmA/comments/gftr6m/i_am_soren_johnson_designerprogrammer_of_old/`
  - ACOUP (Bret Devereaux) — *Teaching Paradox: HoI4 Part IIIa: Meme Politics* (Oct 2026): `https://acoup.blog/2026/10/02/teaching-paradox-hearts-of-iron-iv-part-iiia-focusing-on-politics/comment-page-1/`
  - Crusader Kings III Patch 1.18 (*All Under Heaven* — Celestial Government & Dynastic Cycle, Oct 2025): `https://ck3.paradoxwikis.com/Patch_1.18`, `https://ck3.paradoxwikis.com/Situation`, `https://store.steampowered.com/news/posts/?feed=steam_community_announcements&appids=1158310&enddate=1755172762`
  - 4X Late-Game Slog & Scale-Zoom Community Design Analysis (Nov 2025): `https://www.reddit.com/r/4Xgaming/comments/1p2h2kk/what_do_you_think_are_currently_missing_in_the_4x/`, `https://www.reddit.com/r/4Xgaming/comments/1ipnixb/you_have_5_years_100_million_dollars_and_full/`
- **Verified Findings**:
  1. **Old World Orders & Region-Scale Lesson**: A finite **Orders budget** per turn prevents late-game click explosion and makes *not* moving/building a genuine strategic trade-off; Soren Johnson explicitly favors transitioning away from micro tile-fiddling toward **region-level diplomacy, resources, and technology**; Jon Shafer highlights the "second-half collapse" where momentum kills tension.
  2. **Civ 7 Abrupt Era Reset Warning**: Hard era resets feel jarring and break emergent historical continuity if civilizations swap arbitrarily; era transitions MUST follow a **logical institutional scale tree** (`River Settlement -> Chiefdom/City-State -> Feudal Kingdom -> Warring Hegemony -> Commandery-County Empire`) where prior infrastructure and historical memory persist!
  3. **CK3 *All Under Heaven* Dynastic Cycle & Celestial Tributaries**: Models Chinese dynastic health as a multi-phase **Situation** (`Stability / Advancement / Expansion / Unrest / Division`), driven by concrete catalysts (Grand Canals/waterworks, Silk Road peace, wars, disasters) and **Court Movements** (`Pro-Dynasty`, `Advancement`, `Expansion`, `Conservative`), plus **Celestial Tributaries** (`Seal of Investiture`, `Trade/Family/Palace Access`) and **Disaster Recovery Contributions**.
  4. **Anti-"Meme Politics" Rule (ACOUP 2026)**: Clicking a single button or hiring one advisor must NEVER flip a society's ideology in 2 years; ideological transformation requires material strata shifts, institutional infrastructure, and generational inertia.
- **Design Implications for 人类万年**:
  - Implement **4-Tier Dynamic Operational Zoom + Variable Time-Scale** across 6000 BCE–1 CE:
    - Zoom 1 (6000–2000 BCE): Direct River-Wharf & Valley Settlement survival (`《河梁之约》` tactile ferry/granary/levee loop)
    - Zoom 2 (2000–771 BCE): Bronze Kingdom Core + Outer Vassal (`内外服` / `分封诸侯`) contract management
    - Zoom 3 (770–221 BCE): Warring States Multi-Commandery Mobilization (`合纵连横` + `百家争鸣` + `县制变法`)
    - Zoom 4 (221 BCE–1 CE): Imperial Commandery-County State (`郡县制` + `三公九卿` + `刺史部` delegation + `上计` auditing + `盐铁五铢` macro-fiscal control + Dynastic Cycle stability/reformation).
  - Never perform a Civ 7 hard reset: when scaling up, lower-tier river settlements **graduate into delegated County/Commandery (`县/郡`) units** managed via customizable **Administrative Charters (`政令护栏`)**, while the player can still zoom straight down into any crisis river-wharf (e.g., Yellow River breach or famine granary audit) on demand!

---

## Round G9 — Deep Verification: EU5 Proximity/Control Economics & Victoria 3 Movement Mechanics
- **Date**: 2026-12-30
- **Exact Queries**:
  1. `"Europa Universalis V" OR "Project Caesar" "Control" "Proximity" river road maritime calculation Tinto Talks`
  2. `"Victoria 3" "Political Movements" 1.8 rework activism radicalism vs Interest Groups dev diary`
- **Authoritative Sources / URLs**:
  - Europa Universalis V Patch 1.1.0 *Rossbach* & Patch 1.0.10 Notes (Dec 2025–Mar 2026): `https://store.steampowered.com/news/app/3450310/view/518611248440411849`, `https://eu5.paradoxwikis.com/Patch_1.1`, `https://steamdb.info/patchnotes/21037470/`, `https://steamcommunity.com/app/3450310/allnews/`
  - Victoria 3 Dev Diaries #128, #130, #154 (Political Movements Rework, Radicalism, Civil Wars & Cross-Border Spillover): `https://store.steampowered.com/news/app/529340/view/4704663339697611101`, `https://www.reddit.com/r/victoria3/comments/1fkllau/victoria_3_dev_diary_128_political_movement_rework/`, `https://www.reddit.com/r/victoria3/comments/1mq1itt/victoria_3_dev_diary_154_imagined_communities/`
- **Verified Findings**:
  1. **EU5 Materialist Tax Leak & Peasant Enfranchisement**: Tax lost due to low Control no longer vanishes — **it flows directly to local Estates**, empowering local magnates to build private holdings and field private armies. Combined with **Peasant Enfranchisement**, serfdom/dependency shifts income directly from peasants to elites.
  2. **EU5 Downstream River vs Road Proximity**: Downstream river gives 50% market access boost (vs 20–40% for paved roads); roads remove rough-vegetation proximity penalties; market access takes the best of upstream river, downstream river, or road; Bailiffs (`+20% local control`, capped 1/town) anchor distant hubs; **Complacency** builds when an empire lacks threatening rivals.
  3. **EU5 Heuristic Building & Trade Orders**: Player-authored priority chains (e.g., `1. Food RGOs if market deficit -> 2. Bridges -> 3. Granaries/Irrigation where Control>30% & MarketAccess>60%, max N concurrent`) eliminate late-game micro while preserving player agency.
  4. **Victoria 3 Movements 1.8–1.10**: Distinct **Ideological / Cultural / Ritual** movements escalate through `Passive -> Agitating -> Protesting -> Rioting`, exert transparent **leadership pressure** on Interest Groups (>=10% clout overlap), build **Obstinance** (para-state institutions eroding local governance), and trigger **Cross-Border Spillover** into neighboring states!
- **Design Implications for 人类万年**:
  - Wire **100% Conserved Control-Leak Accounting**: `State Tax + Magnate Leak (1 - Control) = 100% Gross Surplus` — zero money/grain disappears into thin air, matching `civ-gameplay-proto`'s zero-drift ledger invariant!
  - Implement **4-Stage Ideological/Cultural/Peasant Movements** with Cross-Border Spillover (e.g., Qin harsh-law revolts sparking uprisings across conquered Chu/Qi/Zhao!) and **Customizable Administrative/Building Orders** for late-game commandery management.
