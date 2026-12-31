"""Minimal stdio MCP server exposing Crawl4AI for OpenCode research."""

from __future__ import annotations

import asyncio
import contextlib
import sys
import urllib.parse
from typing import Any

# Redirect stdout to stderr during imports because Crawl4AI/Playwright may emit
# banners or logs that would corrupt the MCP JSON-RPC stream on stdout.
with contextlib.redirect_stdout(sys.stderr):
    from crawl4ai import AsyncWebCrawler, BrowserConfig, CacheMode, CrawlerRunConfig
    from crawl4ai.markdown_generation_strategy import DefaultMarkdownGenerator
    from mcp.server.mcpserver import MCPServer

mcp = MCPServer("crawl4ai")

_MAX_BATCH_URLS = 10
_MAX_CONCURRENCY = 3


def _validate_url(url: str) -> str:
    cleaned = url.strip()
    if not (cleaned.startswith("http://") or cleaned.startswith("https://")):
        raise ValueError(f"Unsupported URL scheme (expected http/https): {cleaned}")
    return cleaned


def _extract_markdown(result: Any) -> str:
    md = getattr(result, "markdown", None)
    if md is None:
        return ""
    if isinstance(md, str):
        return md
    raw = getattr(md, "raw_markdown", None)
    if isinstance(raw, str):
        return raw
    return str(md)


def _format_result(url: str, result: Any, max_chars: int) -> str:
    if not getattr(result, "success", False):
        err = getattr(result, "error_message", None) or "unknown error"
        return f"## {url}\n\nError: {err}"

    title = ""
    metadata = getattr(result, "metadata", None)
    if isinstance(metadata, dict):
        title = (metadata.get("title") or "").strip()

    content = _extract_markdown(result).strip()
    truncated = False
    if max_chars > 0 and len(content) > max_chars:
        content = content[:max_chars].rstrip()
        truncated = True

    header = f"## {title} ({url})" if title else f"## {url}"
    if not content:
        return f"{header}\n\n(No markdown content extracted.)"
    if truncated:
        return f"{header}\n\n{content}\n\n...[truncated at {max_chars} chars]"
    return f"{header}\n\n{content}"


def _make_browser_config() -> BrowserConfig:
    return BrowserConfig(
        headless=True,
        verbose=False,
    )


def _make_run_config(timeout_ms: int, wait_for: str = "") -> CrawlerRunConfig:
    kwargs: dict[str, Any] = {
        "cache_mode": CacheMode.BYPASS,
        "page_timeout": timeout_ms,
        "word_count_threshold": 5,
        "verbose": False,
        "markdown_generator": DefaultMarkdownGenerator(
            options={"ignore_images": True},
        ),
    }
    if wait_for.strip():
        kwargs["wait_for"] = wait_for.strip()
    return CrawlerRunConfig(**kwargs)


@mcp.tool()
async def crawl_url(
    url: str,
    max_chars: int = 60000,
    wait_for: str = "",
    timeout_ms: int = 30000,
) -> str:
    """Render a web page (including JavaScript/SPAs) with Crawl4AI and return clean Markdown.

    Args:
        url: Absolute http:// or https:// URL to fetch.
        max_chars: Maximum characters of Markdown to return (default 60000).
        wait_for: Optional CSS selector or JS condition to wait for before extracting.
        timeout_ms: Navigation timeout in milliseconds (default 30000).
    """
    target = _validate_url(url)
    run_cfg = _make_run_config(timeout_ms=timeout_ms, wait_for=wait_for)
    with contextlib.redirect_stdout(sys.stderr):
        async with AsyncWebCrawler(config=_make_browser_config()) as crawler:
            result = await crawler.arun(url=target, config=run_cfg)
    return _format_result(target, result, max_chars=max_chars)


@mcp.tool()
async def crawl_many(
    urls: list[str],
    max_chars_per_page: int = 25000,
    timeout_ms: int = 30000,
) -> str:
    """Render multiple URLs in parallel (up to 10 URLs, 3 at a time) and return clean Markdown.

    Args:
        urls: List of absolute http:// or https:// URLs.
        max_chars_per_page: Maximum characters of Markdown per page (default 25000).
        timeout_ms: Per-page navigation timeout in milliseconds (default 30000).
    """
    cleaned = [_validate_url(u) for u in urls if u and u.strip()]
    if not cleaned:
        raise ValueError("Provide at least one http/https URL.")
    if len(cleaned) > _MAX_BATCH_URLS:
        raise ValueError(f"Too many URLs ({len(cleaned)}); maximum is {_MAX_BATCH_URLS}.")

    run_cfg = _make_run_config(timeout_ms=timeout_ms)
    sem = asyncio.Semaphore(_MAX_CONCURRENCY)

    async def _one(crawler: AsyncWebCrawler, target: str) -> str:
        async with sem:
            try:
                result = await crawler.arun(url=target, config=run_cfg)
                return _format_result(target, result, max_chars=max_chars_per_page)
            except Exception as exc:  # noqa: BLE001
                return f"## {target}\n\nError: {exc}"

    with contextlib.redirect_stdout(sys.stderr):
        async with AsyncWebCrawler(config=_make_browser_config()) as crawler:
            sections = await asyncio.gather(*(_one(crawler, u) for u in cleaned))
    return "\n\n---\n\n".join(sections)


_SEARCH_URLS = {
    "bing": "https://www.bing.com/search?q={q}",
    "duckduckgo": "https://html.duckduckgo.com/html/?q={q}",
    "brave": "https://search.brave.com/search?q={q}",
}


@mcp.tool()
async def browser_search(
    query: str,
    engine: str = "bing",
    max_chars: int = 20000,
    timeout_ms: int = 30000,
) -> str:
    """Fallback web search rendered in headless Playwright/Chromium via Crawl4AI.

    Use this only when `searxng_web_search` returns empty results or hits
    rate limits / CAPTCHAs.

    Args:
        query: Search query string.
        engine: Search engine to render ("bing", "duckduckgo", or "brave").
        max_chars: Maximum characters of Markdown to return (default 20000).
        timeout_ms: Navigation timeout in milliseconds (default 30000).
    """
    cleaned_query = query.strip()
    if not cleaned_query:
        raise ValueError("Provide a non-empty search query.")

    eng = engine.strip().lower()
    if eng not in _SEARCH_URLS:
        supported = ", ".join(sorted(_SEARCH_URLS))
        raise ValueError(f"Unsupported engine '{engine}'. Choose one of: {supported}.")

    target = _SEARCH_URLS[eng].format(q=urllib.parse.quote_plus(cleaned_query))
    run_cfg = _make_run_config(timeout_ms=timeout_ms)
    with contextlib.redirect_stdout(sys.stderr):
        async with AsyncWebCrawler(config=_make_browser_config()) as crawler:
            result = await crawler.arun(url=target, config=run_cfg)
    return _format_result(target, result, max_chars=max_chars)


if __name__ == "__main__":
    mcp.run(transport="stdio")
