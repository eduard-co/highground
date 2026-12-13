# Highground — Project Plan

A native Apple app (iPhone, iPad, Mac) that tracks Dota 2 performance and gives AI coaching on matches.
Personal tool first; product decision later. Android is a separate, later port.

---

## 1. Product summary

- **Name:** Highground (plain name on the App Store and under the icon)
- **Subtitle idea:** "Dota 2 match coach & stats" (30-char subtitle field)
- **Platforms:** iPhone and iPad (iOS/iPadOS 27+) and Mac (native macOS 27+,
  not Catalyst), one SwiftUI multiplatform target. Tab bar on iPhone, sidebar
  on iPad and Mac (`.sidebarAdaptable`). Decided 2026-12-13.
- **Core value:** not raw stats (Dotabuff/STRATZ already do that) — a personal
  coaching layer that explains *what to fix*, based on your own matches
  compared with benchmarks.
- **First user:** me (OpenDota account ID `47868590`)

### Naming / trademark rules

- No "Dota", hero names, Roshan, Aegis or other Valve-owned names in the app
  name or icon.
  - **Temporary exception (Eduard, 2026-12-13):** the placeholder app icon
    (`Highground/AppIcon.icon`, `AppIcon-Dev.icon`) is redrawn from the inner
    shapes of the Dota 2 logo. It must be replaced with an original mark
    before any public, TestFlight-external or App Store release.
- "Dota 2" is OK in the description/subtitle.
- Add a "Not affiliated with Valve" note in the app and on the store page.
- Existing apps called "Highground: X-Wing Scorekeeper", "Highground: SWU
  Damage Tracker" and "HighGround.io" (cybersecurity) exist — none in gaming
  coaching. Try to reserve plain "Highground" in App Store Connect early;
  fallback: "Highground Coach".
- Check Valve's current terms on hero portraits / item icons before going public.

---

## 2. Tech stack

| Layer | Choice |
|---|---|
| UI | SwiftUI, Liquid Glass (system navigation layer) |
| Persistence | SwiftData |
| Match data | OpenDota API (primary), STRATZ GraphQL (optional later) |
| AI | Apple Foundation Models framework |
| Testing AI | Evaluations framework + saved test matches |

### Data sources

- **OpenDota** — free, no key needed for basic use (~60 req/min, monthly cap;
  paid key raises limits). Endpoints for player matches, match detail, parse
  requests, hero/item constants, benchmarks.
- **STRATZ** — free GraphQL API, token via Steam login (~10k calls/day).
  Optional second source.
- Player must have "Expose Public Match Data" enabled in Dota.
- Hero/item data pulled from OpenDota constants (not hard-coded) so patches
  update automatically.

### AI setup (Foundation Models, iOS 27)

- **On-device model:** free, private, offline, but 4,096-token context
  (instructions + data + output). Use for short per-match summaries.
- **Apple cloud model (Private Cloud Compute):** free for apps in the App
  Store Small Business Program with < 2M first-time downloads. Larger context
  (reportedly 32K). Use for multi-match / weekly reviews.
- **Swappable providers:** the framework supports other providers (Claude,
  Gemini) via the Language Model protocol — switch if Apple's output isn't
  good enough, with minimal code changes.
- **Key principle:** the model doesn't analyse raw JSON. Code computes the
  stats and the gaps vs benchmarks; the model explains them.
- Use guided generation (structured output) so every review has the same shape:
  strengths, mistakes, 3 action items.

### Devices without Apple Intelligence (decided 2026-12-13, not built yet)

AI features are simply hidden on devices that can't run Apple Intelligence
(iPhone, iPad or Mac; the same check covers all three, and Intel Macs are
never eligible).
- Gate on `SystemLanguageModel.default.availability`, in one place.
- **Device not eligible** → hide the AI features entirely (Coach tab, match
  summaries, "Analyse match" button). No error, no upsell.
- **Eligible but Apple Intelligence is turned off, or the model is still
  downloading** → don't hide; show a short hint (turn it on in Settings / try
  again shortly).
- Everything non-AI (matches, heroes, stats, benchmarks, trends) works on
  every device.
- Later option: a Claude-backed `Coach` (the protocol is already swappable)
  as an opt-in fallback on non-eligible devices.

---

## 3. Architecture (built for a later Android port)

```
Highground (app target)          ← SwiftUI views, theming, Foundation Models
└── HighgroundCore (Swift package) ← pure logic, no SwiftUI / Apple-only APIs
    ├── OpenDotaClient
    ├── Models (Match, Player, Hero, Item…)
    ├── Benchmarks / StatsEngine
    ├── Trends
    └── Coach interface: analyse(match) -> Review
```

- **HighgroundCore** has no UI or Apple-only dependencies → this is what gets
  translated to Kotlin later.
- **AI behind one interface** (`Coach` protocol). iOS implementation uses
  Foundation Models; Android plugs in another model.
- **Golden test fixtures:** real match JSON + expected stats output saved as
  files. Same fixtures run against the Kotlin port to prove parity.
- **Coaching prompt + output schema written as a spec** (see `/docs`), not only
  in Swift, so Android produces identical review shapes.

---

## 4. Roadmap

Timings assume evenings/weekends with Claude Code doing most of the coding.

### Week 1 — AI spike (de-risk first)
Goal: prove Apple's models give useful Dota advice before building the app.
- [ ] Pick 3–5 matches already analysed in the Turbo/Ranked threads
- [ ] Script: compute my stats vs hero benchmarks (GPM, LH@10, deaths, wards…)
      and output the gaps
- [ ] Run the same input through Apple's cloud model (`fm` CLI) and Claude
- [ ] Compare outputs side by side
- [ ] **Decision:** Apple models good enough → use them free; otherwise Claude
      through the same framework

### Weeks 2–3 — Data
- [ ] Manual account ID entry (Steam login later)
- [ ] Fetch recent matches + match details from OpenDota
- [ ] Request parsing for unparsed matches, poll until ready
- [ ] SwiftData storage, cache-first, history kept forever and synced via the
      user's iCloud (CloudKit): see [docs/caching-plan.md](docs/caching-plan.md)
      (matches cached on first fetch, refresh rules, rate limits, offline)
- [ ] Cache hero/item constants
- [ ] Screens: match list, match detail

### Weeks 4–5 — Stats engine (the real value)
- [ ] Benchmarks per hero and role
- [ ] Trends over last 20 games, split by role
- [ ] Ranked and Turbo kept separate
- [ ] Port metrics from my existing Google Sheets trackers
- [ ] Golden fixtures for every calculation

### Weeks 6–7 — AI coach
- [ ] On-device model: short summary after each match
- [ ] Cloud model: weekly multi-match review
- [ ] Structured output: strengths / mistakes / 3 action items
- [ ] Evaluations against already-analysed matches so quality doesn't regress

### Week 8 — Polish & TestFlight
- [ ] Notification when a new match is parsed and analysed
- [ ] Home screen widget: recent form
- [ ] TestFlight build

### Decision gate — personal tool or product?
If going public:
- [ ] Steam OpenID login
- [ ] Small backend (caching, API keys, needed for Android anyway)
- [ ] Valve asset/trademark check
- [ ] Privacy policy
- [ ] App Store review

### Later — Android (separate phase)
- [ ] Native Kotlin app, Jetpack Compose UI
- [ ] Translate HighgroundCore Swift → Kotlin (Claude Code)
- [ ] Validate against the same golden fixtures
- [ ] AI via a cloud provider (e.g. Claude) behind a small backend to keep the
      API key off the device — Apple's free cloud model is iOS-only

---

## 5. Design direction

Native shell, branded content.

- **Navigation layer (system):** tab bars, toolbars, sheets, buttons get
  Liquid Glass automatically via standard SwiftUI. Don't fight it.
- **Content layer (ours):** Dota flavour lives here.
  - Dark, moody backgrounds; stone / gold / deep red palette (glass picks up
    these colours, so system controls look themed too)
  - Radiant green / Dire red → also win/loss colours
  - Strength red / Agility green / Intelligence blue as hero attribute colours
  - Hero portraits and item icons as primary visuals in match cards
  - Serif / engraved-style font for headings; system font for numbers and body
  - Tinted glass sparingly on a few custom controls (e.g. gold "Analyse match"
    button) — glass is for controls, not content

---

## 6. Setup checklist

- [ ] Apple Developer account
- [ ] Xcode 27
- [ ] iPhone that supports Apple Intelligence (with it turned on)
- [ ] Enrol in App Store Small Business Program (free Apple cloud model)
- [ ] Reserve "Highground" in App Store Connect
- [ ] Enable "Expose Public Match Data" in Dota settings

---

## 7. Risks & open questions

- Quality of Apple's models for nuanced Dota coaching — answered by the Week 1 spike.
- On-device 4K context is tight — keep prompts lean, compute everything in code.
- OpenDota rate limits — fine for personal use with the cache in
  [docs/caching-plan.md](docs/caching-plan.md); revisit if public.
- Patch changes — rely on OpenDota constants, avoid hard-coded game data.
- Valve IP rules for hero art — check before public launch.
- Competition (Dotabuff, STRATZ, Dota Plus) — differentiate on coaching, not stats.
