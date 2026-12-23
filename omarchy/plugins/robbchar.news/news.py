#!/usr/bin/env python3
"""Headlines for the news bar widget, printed as JSON.

news.py [--force]   print stories and trends, refetching when the cache is old
news.py --seen      record that the list was opened
news.py --login     save a Bluesky app password, to show links from people you follow
news.py --logout    forget it
"""
import fcntl
import getpass
import html
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request
import xml.etree.ElementTree as ET
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
from email.utils import parsedate_to_datetime
from pathlib import Path
from urllib.parse import quote, urlsplit

TRENDS_URL = "https://public.api.bsky.app/xrpc/app.bsky.unspecced.getTrends?limit=25"
SKIPPED_TRENDS = {"sports", "culture", "pop-culture", "entertainment", "video-games"}
# The host an account logs in to; it passes feed requests on to Bluesky.
ACCOUNT_API = "https://bsky.social/xrpc/"
KEYRING = ["service", "omarchy-news"]
APP_PASSWORD = re.compile(r"[a-z0-9]{4}(-[a-z0-9]{4}){3}")
# Links that aren't reading: Bluesky itself, and the GIF picker's.
SKIPPED_HOSTS = ("bsky.app", "tenor.com", "giphy.com", "klipy.com")
ADULT_LABELS = {"porn", "sexual", "nudity", "graphic-media"}
CACHE_SECONDS = 10 * 60
MAX_AGE = 48 * 3600
MAX_STORIES = 20
MAX_PER_OUTLET = 3
MAX_TRENDS = 6
MAX_FOLLOWING = 10
MAX_PER_PERSON = 2
MAX_PAGES = 3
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


def parse_timeline(data):
    """Links shared in one page of the Following feed, and the next page's cursor."""
    page, links = json.loads(data), []
    for item in page.get("feed", []):
        post, reason = item.get("post", {}), item.get("reason") or {}
        if item.get("reply") or ADULT_LABELS & {label.get("val") for label in post.get("labels") or []}:
            continue
        embed = post.get("embed") or {}
        card = (embed.get("media") or embed).get("external") or {}
        title, url = clean(card.get("title")), safe_url(card.get("uri"))
        host = (urlsplit(url).hostname or "").removeprefix("www.")
        if not title or not host or any(host == h or host.endswith("." + h) for h in SKIPPED_HOSTS):
            continue
        # On a repost, the person you follow is the one who reposted it.
        person = reason.get("by") or post.get("author") or {}
        links.append({
            "title": title,
            "url": url,
            "source": host,
            "person": clean(person.get("displayName") or person.get("handle")),
            "time": timestamp(reason.get("indexedAt") or post.get("indexedAt")),
        })
    return links, page.get("cursor")


def pick_links(links, stories, now):
    """Newest first, without the outlets' own stories, repeats, or one busy account."""
    picked, counts = [], {}
    seen = {key for s in stories for key in (s["url"].split("?")[0], s["title"].casefold())}
    for link in sorted(links, key=lambda s: s["time"], reverse=True):
        keys = {link["url"].split("?")[0], link["title"].casefold()}
        if not now - MAX_AGE <= link["time"] <= now + 300:
            continue
        if keys & seen or counts.get(link["person"], 0) >= MAX_PER_PERSON:
            continue
        seen |= keys
        counts[link["person"]] = counts.get(link["person"], 0) + 1
        picked.append(link)
    return picked[:MAX_FOLLOWING]


def log_in(account, get):
    body = json.dumps({"identifier": account[0], "password": account[1]}).encode()
    session = get(ACCOUNT_API + "com.atproto.server.createSession", {"Content-Type": "application/json"}, body)
    return json.loads(session)["accessJwt"]


def fetch_timeline(account, get):
    headers = {"Authorization": "Bearer " + log_in(account, get)}
    links, cursor = [], ""
    for _ in range(MAX_PAGES):
        url = ACCOUNT_API + "app.bsky.feed.getTimeline?limit=100"
        found, cursor = parse_timeline(get(url + (f"&cursor={quote(cursor)}" if cursor else ""), headers))
        links += found
        if not cursor:
            break
    return links


def saved_account():
    """The handle and app password from the keyring, or None if it has none or is locked."""
    try:
        result = subprocess.run(["secret-tool", "search", *KEYRING], capture_output=True, text=True, timeout=5)
    except (OSError, subprocess.TimeoutExpired):
        return None
    # secret-tool prints the secret to stdout and the attributes to stderr.
    fields = dict(
        line.split(" = ", 1) for line in (result.stdout + "\n" + result.stderr).splitlines() if " = " in line
    )
    handle, password = fields.get("attribute.handle"), fields.get("secret")
    return (handle, password) if handle and password else None


def save_login(folder):
    print("Make an app password at https://bsky.app/settings/app-passwords (not your main password).")
    handle = input("Bluesky handle (like name.bsky.social): ").strip().lstrip("@")
    password = getpass.getpass("App password: ").strip()
    if not APP_PASSWORD.fullmatch(password):
        sys.exit("That isn't an app password (xxxx-xxxx-xxxx-xxxx). Nothing was saved.")
    try:
        log_in((handle, password), download)
    except urllib.error.HTTPError as error:
        sys.exit(f"Bluesky refused that login ({error.code}). Nothing was saved.")
    except OSError as error:
        sys.exit(f"Couldn't reach Bluesky: {error}. Nothing was saved.")
    subprocess.run(["secret-tool", "clear", *KEYRING], check=False)
    subprocess.run(
        ["secret-tool", "store", "--label=Bluesky app password (news widget)", *KEYRING, "handle", handle],
        input=password, text=True, check=True,
    )
    (folder / "news.json").unlink(missing_ok=True)
    print("Saved to your keyring. Open the news widget to see links from people you follow.")


def log_out(folder):
    subprocess.run(["secret-tool", "clear", *KEYRING], check=False)
    (folder / "news.json").unlink(missing_ok=True)
    print("Forgotten. Revoke the app password at https://bsky.app/settings/app-passwords too.")


def download(url, headers=None, body=None):
    headers = {"User-Agent": "Mozilla/5.0 (news widget)", **(headers or {})}
    request = urllib.request.Request(url, body, headers)
    with urllib.request.urlopen(request, timeout=TIMEOUT) as response:
        data = response.read(MAX_BYTES + 1)
    if len(data) > MAX_BYTES:
        raise ValueError("response too large")
    return data


def fetch(outlets, now, get=download, account=None):
    def attempt(job):
        name, work = job
        try:
            return name, work()
        except Exception as error:  # one bad source must not hide the others
            print(f"{name}: {error}", file=sys.stderr)
            return name, None

    jobs = [(o["name"], lambda o=o: parse_feed(get(o["url"]), o)) for o in outlets]
    jobs.append(("Bluesky trends", lambda: parse_trends(get(TRENDS_URL))))
    if account:
        jobs.append(("Bluesky Following", lambda: fetch_timeline(account, get)))
    with ThreadPoolExecutor(max_workers=len(jobs)) as pool:
        results = list(pool.map(attempt, jobs))
    found = dict(results)
    stories = pick_stories([story for o in outlets for story in found[o["name"]] or []], now)
    return {
        "fetchedAt": now,
        "stories": stories,
        "following": pick_links(found.get("Bluesky Following") or [], stories, now),
        "trends": found["Bluesky trends"] or [],
        "failed": [name for name, result in results if result is None],
        "sources": len(jobs),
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


def load(folder, outlets, now, force=False, get=download, find_account=saved_account):
    """The cached result, refetched when it is old. Keeps it if every source fails."""
    cache = folder / "news.json"
    news = read_json(cache, None)
    # A forced refresh still shares one made seconds ago by another monitor's bar.
    if news is None or now - news["fetchedAt"] >= (5 if force else CACHE_SECONDS):
        fresh = fetch(outlets, now, get, find_account())
        if news and len(fresh["failed"]) == fresh["sources"]:
            news["failed"] = fresh["failed"]
        else:
            news = fresh
            write_json(cache, news)
    news["seenAt"] = read_json(folder / "seen.json", 0)
    return news


def main(args):
    os.umask(0o077)  # the cache can hold links from a private feed
    folder = cache_dir()
    folder.mkdir(parents=True, exist_ok=True)
    if "--login" in args:
        return save_login(folder)
    if "--logout" in args:
        return log_out(folder)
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
