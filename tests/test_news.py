"""Tests for the news widget's fetcher: python3 -m unittest discover tests"""
import contextlib
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.dont_write_bytecode = True  # keep __pycache__ out of the plugin folder
sys.path.insert(0, str(Path(__file__).parents[1] / "omarchy/plugins/robbchar.news"))
import news  # noqa: E402

NOW = 1_800_000_000
OUTLET = {"name": "Paper", "url": "https://paper.test/rss"}


def rss(*items):
    body = "".join(
        f"<item><title>{t}</title><link>{u}</link><pubDate>{d}</pubDate></item>" for t, u, d in items
    )
    return f"<rss><channel><title>Feed</title>{body}</channel></rss>".encode()


def story(title, age=0, source="Paper", url=None):
    return {"title": title, "url": url or f"https://x.test/{title}", "source": source, "time": NOW - age}


class ParseFeed(unittest.TestCase):
    DATE = "Fri, 15 Jan 2027 08:00:00 GMT"

    def test_rss(self):
        found = news.parse_feed(rss(("A &amp;amp; B", "https://x.test/a", self.DATE)), OUTLET)
        self.assertEqual(found, [{"title": "A & B", "url": "https://x.test/a", "source": "Paper", "time": NOW}])

    def test_atom_uses_alternate_link_and_published_date(self):
        data = b"""<feed xmlns="http://www.w3.org/2005/Atom"><entry>
          <title type="html"><![CDATA[<b>Hi</b>  there]]></title>
          <link rel="self" href="https://x.test/self"/><link rel="alternate" href="https://x.test/a"/>
          <updated>2027-01-15T09:00:00Z</updated><published>2027-01-15T03:00:00-05:00</published>
        </entry></feed>"""
        found = news.parse_feed(data, OUTLET)
        self.assertEqual([(s["title"], s["url"], s["time"]) for s in found], [("Hi there", "https://x.test/a", NOW)])

    def test_drops_unsafe_links_and_undated_items(self):
        data = rss(
            ("script", "javascript:alert(1)", self.DATE),
            ("file", "file:///etc/passwd", self.DATE),
            ("undated", "https://x.test/u", "soon"),
        )
        self.assertEqual(news.parse_feed(data, OUTLET), [])

    def test_keeps_only_listed_sections(self):
        data = rss(
            ("film", "https://x.test/film/1", self.DATE),
            ("world", "https://x.test/world/1", self.DATE),
        )
        found = news.parse_feed(data, {**OUTLET, "sections": ["world"]})
        self.assertEqual([s["title"] for s in found], ["world"])

    def test_escaped_markup_is_removed_from_titles(self):
        self.assertEqual(news.clean('&lt;img src="https://t.test/x"&gt;News'), "News")

    def test_long_titles_are_cut(self):
        self.assertEqual(len(news.clean("x" * 1000)), news.MAX_TITLE)


class PickStories(unittest.TestCase):
    def titles(self, stories):
        return [s["title"] for s in news.pick_stories(stories, NOW)]

    def test_newest_first(self):
        self.assertEqual(self.titles([story("old", 900), story("new", 10), story("mid", 500)]), ["new", "mid", "old"])

    def test_drops_old_and_future_stories(self):
        self.assertEqual(self.titles([story("stale", news.MAX_AGE + 1), story("future", -4000), story("ok")]), ["ok"])

    def test_drops_repeated_urls_and_titles(self):
        stories = [
            story("first", 1, url="https://x.test/a?utm=1"),
            story("same url", 2, url="https://x.test/a"),
            story("FIRST", 3, source="Other"),
        ]
        self.assertEqual(self.titles(stories), ["first"])

    def test_limits_each_outlet(self):
        stories = [story(f"p{i}", i) for i in range(5)] + [story("other", 100, source="Other")]
        self.assertEqual(self.titles(stories), ["p0", "p1", "p2", "other"])


class Trends(unittest.TestCase):
    def test_skips_categories_and_bad_links(self):
        data = json.dumps({"trends": [
            {"displayName": "Game", "category": "sports", "link": "/profile/a/feed/1"},
            {"displayName": "Vote", "category": "politics", "link": "/profile/a/feed/2"},
            {"displayName": "Bad", "category": "politics", "link": "https://evil.test"},
        ]})
        self.assertEqual(news.parse_trends(data), [{"title": "Vote", "url": "https://bsky.app/profile/a/feed/2"}])


class Load(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.folder = Path(temp.name)
        self.calls = []
        self.down = set()

    def get(self, url):
        self.calls.append(url)
        if url in self.down:
            raise OSError("down")
        if url == news.TRENDS_URL:
            return b'{"trends": []}'
        return rss(("A", "https://x.test/a", ParseFeed.DATE))

    def load(self, now=NOW, force=False):
        with contextlib.redirect_stderr(io.StringIO()):
            return news.load(self.folder, [OUTLET], now, force, self.get)

    def test_reuses_fresh_cache_and_refetches_old_one(self):
        self.load()
        self.load(NOW + news.CACHE_SECONDS - 1)
        self.assertEqual(len(self.calls), 2)
        self.load(NOW + news.CACHE_SECONDS)
        self.assertEqual(len(self.calls), 4)

    def test_force_refetches(self):
        self.load()
        self.load(NOW + 60, force=True)
        self.assertEqual(len(self.calls), 4)

    def test_one_failed_source_is_named_and_the_rest_kept(self):
        self.down = {news.TRENDS_URL}
        result = self.load()
        self.assertEqual(result["failed"], ["Bluesky"])
        self.assertEqual([s["title"] for s in result["stories"]], ["A"])

    def test_keeps_old_stories_when_everything_fails(self):
        self.load()
        self.down = {news.TRENDS_URL, OUTLET["url"]}
        result = self.load(NOW + 3600)
        self.assertEqual([s["title"] for s in result["stories"]], ["A"])
        self.assertEqual(result["failed"], ["Paper", "Bluesky"])

    def test_reports_when_the_list_was_last_opened(self):
        self.assertEqual(self.load()["seenAt"], 0)
        news.write_json(self.folder / "seen.json", NOW)
        self.assertEqual(self.load()["seenAt"], NOW)


if __name__ == "__main__":
    unittest.main()
