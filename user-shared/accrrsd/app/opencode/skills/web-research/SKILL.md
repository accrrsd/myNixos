---
name: Web Research
description: >-
  Conduct accurate web research using the local SearXNG (`searxng`) and
  Crawl4AI (`crawl4ai`) MCP servers, or delegate deep multi-source topics to
  the `@research` subagent. Use when answering questions that need up-to-date
  facts, documentation, comparisons, release notes, or reading specific URLs.
---

# Web Research (SearXNG + Crawl4AI)

## Choosing the right tool

- **Quick lookup** (1–2 searches, single fact/link): call `searxng_web_search`
  directly, then open the best primary source with `crawl_url` (or `webfetch`
  for plain static/raw pages).
- **Reading several pages**: use `crawl_many` (up to 10 URLs, 3 concurrent)
  instead of calling `crawl_url` one by one.
- **Deep / broad research** (comparing tools, investigating an unfamiliar topic,
  checking many docs/issues): delegate to the `@research` subagent so raw
  crawled pages stay out of the main conversation context.

## Workflow

1. **Search intentionally (avoid bursts)** — start with 1–2 concrete queries
   with `searxng_web_search` instead of firing many queries in parallel (this
   keeps residential-IP rate limits and CAPTCHAs down). Prefer English for
   technical/global topics and Russian when local/RU context matters. Use
   `time_range` and `language` when freshness or region matters.
2. **Fallback on empty/blocked search** — if `searxng_web_search` returns no
   results or reports rate-limited/CAPTCHA engines, retry with `browser_search`
   (from the `crawl4ai` MCP server, which renders search pages in headless
   Playwright/Chromium).
3. **Read primary sources, not just snippets** — never answer non-trivial
   questions from search snippets alone. Open official docs, specs, GitHub
   repos, release notes, or reputable articles with `crawl_url` / `crawl_many`.
4. **Cross-check** — for versions, pricing, limits, or fast-moving topics,
   verify dates and confirm key claims against at least two sources.
5. **Report cleanly** — write a concise, structured summary with clickable links
   for key claims. Clearly mark anything uncertain, outdated, or blocked.

## Practical notes

- `websearch` (cloud) is intentionally disabled; use `searxng` first and
  `browser_search` (`crawl4ai`) as the headless-browser fallback.
- If a JS-heavy/SPA page returns empty content via `webfetch`, retry with
  `crawl_url` (optionally setting `wait_for` to a CSS selector).
- If a query returns noisy results, rephrase keywords or try
  `searxng_search_suggestions`.
