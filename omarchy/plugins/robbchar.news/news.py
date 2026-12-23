#!/usr/bin/env python3
"""Headlines for the news bar widget, printed as JSON.

news.py [--force]   print stories and trends, refetching when the cache is old
news.py --seen      record that the list was opened
"""
import fcntl
import html
import json
import os
import re
import sys
import time
import urllib.request
import xml.etree.ElementTree as ET
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
from email.utils import parsedate_to_datetime
from pathlib import Path
from urllib.parse import urlsplit

TRENDS_URL = "https://public.api.bsky.app/xrpc/app.bsky.unspecced.getTrends?limit=25"
SKIPPED_TRENDS = {"sports", "culture", "pop-culture", "entertainment", "video-games"}
CACHE_SECONDS = 10 * 60
MAX_AGE = 48 * 3600
MAX_STORIES = 20
MAX_PER_OUTLET = 3
MAX_TRENDS = 6
MAX_BYTES = 4 * 1024 * 1024
MAX_TITLE = 200
TIMEOUT = 15


def cache_dir():
    base = os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache"
    return Path(base) / "omarchy-news"


def clean(text):
    """Plain, single-line text from a title that may hold markup or entities."""
    text = re.sub(r"<[^>]*>", "", html.unescape(text or ""))
    text = " ".join(text.split())
    return text if len(text) <= MAX_TITLE else text[: MAX_TITLE - 1].rstrip() + "…"


def safe_url(url):
    url = (url or "").strip()
    try:
        parts = urlsplit(url)
    except ValueError:
        return ""
    ok = parts.scheme in ("http", "https") and parts.netloc and not re.search(r"\s", url)
    return url if ok else ""


def timestamp(text):
    text = (text or "").strip()
    for parse in (datetime.fromisoformat, parsedate_to_datetime):
        try:
            when = parse(text)
        except (ValueError, TypeError):
            continue
        return int((when if when.tzinfo else when.replace(tzinfo=timezone.utc)).timestamp())
    return 0


def local(tag):
    return tag.rsplit("}", 1)[-1] if isinstance(tag, str) else ""


def parse_feed(data, outlet):
    """Stories from RSS or Atom, limited to the outlet's sections if it lists any."""
    stories = []
    for item in ET.fromstring(data).iter():
        if local(item.tag) not in ("item", "entry"):
            continue
        title = link = published = updated = ""
        for child in item:
            name, text = local(child.tag), "".join(child.itertext())
            if name == "title" and not title:
                title = clean(text)
            elif name == "link" and not link and child.get("rel", "alternate") == "alternate":
                link = safe_url(child.get("href") or text)
            elif name in ("pubDate", "published", "date"):
                published = published or text
            elif name == "updated":
                updated = text
        when = timestamp(published or updated)
        if not (title and link and when):
            continue
        sections = outlet.get("sections")
        if sections and urlsplit(link).path.strip("/").split("/")[0] not in sections:
            continue
        stories.append({"title": title, "url": link, "source": outlet["name"], "time": when})
    return stories


def pick_stories(stories, now):
    """Newest first, without duplicates, old stories, or one outlet taking over."""
    picked, seen, counts = [], set(), {}
    for story in sorted(stories, key=lambda s: s["time"], reverse=True):
        # A date in the future would pin a story to the top.
        if not now - MAX_AGE <= story["time"] <= now + 300:
            continue
        keys = {story["url"].split("?")[0], story["title"].casefold()}
        if keys & seen or counts.get(story["source"], 0) >= MAX_PER_OUTLET:
            continue
        seen |= keys
        counts[story["source"]] = counts.get(story["source"], 0) + 1
        picked.append(story)
    return picked[:MAX_STORIES]


def parse_trends(data):
    trends = []
    for trend in json.loads(data).get("trends", []):
        title, link = clean(trend.get("displayName")), str(trend.get("link") or "")
        if trend.get("category") in SKIPPED_TRENDS or not title or not link.startswith("/"):
            continue
        url = safe_url("https://bsky.app" + link)
        if url:
            trends.append({"title": title, "url": url})
    return trends[:MAX_TRENDS]


def download(url):
    request = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0 (news widget)"})
    with urllib.request.urlopen(request, timeout=TIMEOUT) as response:
        data = response.read(MAX_BYTES + 1)
    if len(data) > MAX_BYTES:
        raise ValueError("response too large")
    return data


def fetch(outlets, now, get=download):
    def attempt(job):
        name, url, parse = job
        try:
            return name, parse(get(url))
        except Exception as error:  # one bad source must not hide the others
            print(f"{name}: {error}", file=sys.stderr)
            return name, None

    jobs = [(o["name"], o["url"], lambda data, o=o: parse_feed(data, o)) for o in outlets]
    jobs.append(("Bluesky", TRENDS_URL, parse_trends))
    with ThreadPoolExecutor(max_workers=len(jobs)) as pool:
        results = list(pool.map(attempt, jobs))
    stories = [story for _, found in results[:-1] for story in found or []]
    return {
        "fetchedAt": now,
        "stories": pick_stories(stories, now),
        "trends": results[-1][1] or [],
        "failed": [name for name, found in results if found is None],
    }


def read_json(path, fallback):
    try:
        return json.loads(path.read_text())
    except (OSError, ValueError):
        return fallback


def write_json(path, value):
    temp = path.with_suffix(".tmp")
    temp.write_text(json.dumps(value))
    temp.replace(path)


def load(folder, outlets, now, force=False, get=download):
    """The cached result, refetched when it is old. Keeps it if every source fails."""
    cache = folder / "news.json"
    news = read_json(cache, None)
    # A forced refresh still shares one made seconds ago by another monitor's bar.
    if news is None or now - news["fetchedAt"] >= (5 if force else CACHE_SECONDS):
        fresh = fetch(outlets, now, get)
        if news and len(fresh["failed"]) == len(outlets) + 1:
            news["failed"] = fresh["failed"]
        else:
            news = fresh
            write_json(cache, news)
    news["seenAt"] = read_json(folder / "seen.json", 0)
    return news


def main(args):
    folder = cache_dir()
    folder.mkdir(parents=True, exist_ok=True)
    # Each monitor's bar runs this; the lock lets one fetch and the rest reuse it.
    with open(folder / "lock", "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if "--seen" in args:
            write_json(folder / "seen.json", int(time.time()))
            return
        outlets = json.loads(Path(__file__).with_name("outlets.json").read_text())
        print(json.dumps(load(folder, outlets, int(time.time()), "--force" in args)))


if __name__ == "__main__":
    main(sys.argv[1:])
