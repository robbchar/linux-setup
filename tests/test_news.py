"""Tests for the news widget's fetcher: python3 -m unittest discover tests"""
import contextlib
import io
import json
import sys
import tempfile
import unittest
from datetime import datetime, timezone
from pathlib import Path
from unittest import mock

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


def shared(title="T", uri="https://x.test/t", age=0, who="ann", **extra):
    when = datetime.fromtimestamp(NOW - age, timezone.utc).isoformat()
    post = {"author": {"handle": who}, "indexedAt": when,
            "embed": {"external": {"title": title, "uri": uri}}}
    post.update(extra.pop("post", {}))
    return {"post": post, **extra}


class Following(unittest.TestCase):
    def links(self, *items):
        return news.parse_timeline(json.dumps({"feed": items}))[0]

    def test_reads_link_cards(self):
        self.assertEqual(self.links(shared(uri="https://www.x.test/t")), [
            {"title": "T", "url": "https://www.x.test/t", "source": "x.test", "person": "ann", "time": NOW}])

    def test_reads_links_in_quote_posts(self):
        embed = {"record": {}, "media": {"external": {"title": "Q", "uri": "https://x.test/q"}}}
        self.assertEqual([s["title"] for s in self.links(shared(post={"embed": embed}))], ["Q"])

    def test_repost_uses_the_reposter_and_repost_time(self):
        reason = {"by": {"handle": "bo", "displayName": "Bo"}, "indexedAt": "2027-01-15T07:00:00Z"}
        link = self.links(shared(age=9000, reason=reason))[0]
        self.assertEqual((link["person"], link["time"]), ("Bo", NOW - 3600))

    def test_skips_posts_that_are_not_articles(self):
        self.assertEqual(self.links(
            shared(post={"embed": None}),
            shared(uri="https://media.tenor.com/a.gif"),
            shared(uri="https://bsky.app/profile/a"),
            shared(uri="javascript:alert(1)"),
            shared(reply={"parent": {}}),
            shared(post={"labels": [{"val": "porn"}]}),
        ), [])

    def pick(self, links, stories=()):
        return [s["title"] for s in news.pick_links(links, stories, NOW)]

    def link(self, title, age, person="ann"):
        return {**story(title, age), "person": person}

    def test_newest_first_with_a_limit_per_person(self):
        links = [self.link("c", 3), self.link("a", 1), self.link("b", 2), self.link("d", 4, "bo")]
        self.assertEqual(self.pick(links), ["a", "b", "d"])

    def test_skips_stories_already_listed_and_old_links(self):
        links = [self.link("dup", 1), self.link("old", news.MAX_AGE + 1), self.link("ok", 2)]
        self.assertEqual(self.pick(links, [story("dup")]), ["ok"])


class Login(unittest.TestCase):
    def run_login(self, password, log_in):
        with tempfile.TemporaryDirectory() as folder, \
                mock.patch("builtins.input", return_value="@ann.test"), \
                mock.patch.object(news.getpass, "getpass", return_value=password), \
                mock.patch.object(news, "log_in", log_in), \
                mock.patch.object(news.subprocess, "run") as run, \
                contextlib.redirect_stdout(io.StringIO()):
            try:
                news.save_login(Path(folder))
            except SystemExit:
                pass
        return run

    def test_refuses_a_main_password_without_sending_it(self):
        log_in = mock.Mock()
        run = self.run_login("my real password", log_in)
        log_in.assert_not_called()
        run.assert_not_called()

    def test_saves_nothing_when_bluesky_refuses(self):
        error = news.urllib.error.HTTPError("https://x.test", 401, "no", {}, None)
        self.run_login("abcd-efgh-ijkl-mnop", mock.Mock(side_effect=error)).assert_not_called()

    def test_password_goes_to_the_keyring_on_stdin_only(self):
        run = self.run_login("abcd-efgh-ijkl-mnop", mock.Mock())
        store = run.call_args_list[-1]
        self.assertEqual(store.kwargs["input"], "abcd-efgh-ijkl-mnop")
        self.assertEqual(store.args[0][-2:], ["handle", "ann.test"])
        self.assertNotIn("abcd-efgh-ijkl-mnop", " ".join(store.args[0]))

    def test_reads_the_account_back_from_the_keyring(self):
        found = mock.Mock(stdout="[/1]\nlabel = L\nsecret = abcd\n", stderr="attribute.handle = ann.test\n")
        with mock.patch.object(news.subprocess, "run", return_value=found):
            self.assertEqual(news.saved_account(), ("ann.test", "abcd"))
        found.stdout = "[/1]\nlabel = L\n"  # locked: no secret
        with mock.patch.object(news.subprocess, "run", return_value=found):
            self.assertIsNone(news.saved_account())


class Load(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.folder = Path(temp.name)
        self.calls = []
        self.down = set()
        self.account = None

    def get(self, url, headers=None, body=None):
        self.calls.append(url)
        if url.startswith(news.ACCOUNT_API):
            return self.account_api(url, headers, body)
        if url in self.down:
            raise OSError("down")
        if url == news.TRENDS_URL:
            return b'{"trends": []}'
        return rss(("A", "https://x.test/a", ParseFeed.DATE))

    def account_api(self, url, headers, body):
        if url.endswith("createSession"):
            if json.loads(body) != {"identifier": "ann.test", "password": "good"}:
                raise OSError("401")
            return b'{"accessJwt": "token"}'
        self.assertEqual(headers, {"Authorization": "Bearer token"})
        if "cursor=" not in url:
            return json.dumps({"feed": [shared("page 1", "https://x.test/1", 1)], "cursor": "a b"})
        self.assertTrue(url.endswith("cursor=a%20b"))
        return json.dumps({"feed": [shared("page 2", "https://x.test/2", 2)]})

    def load(self, now=NOW, force=False):
        with contextlib.redirect_stderr(io.StringIO()):
            return news.load(self.folder, [OUTLET], now, force, self.get, lambda: self.account)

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
        self.assertEqual(result["failed"], ["Bluesky trends"])
        self.assertEqual([s["title"] for s in result["stories"]], ["A"])

    def test_keeps_old_stories_when_everything_fails(self):
        self.load()
        self.down = {news.TRENDS_URL, OUTLET["url"]}
        result = self.load(NOW + 3600)
        self.assertEqual([s["title"] for s in result["stories"]], ["A"])
        self.assertEqual(result["failed"], ["Paper", "Bluesky trends"])

    def test_logs_in_and_reads_every_page_of_the_following_feed(self):
        self.account = ("ann.test", "good")
        self.assertEqual([s["title"] for s in self.load()["following"]], ["page 1", "page 2"])

    def test_without_an_account_it_never_logs_in(self):
        result = self.load()
        self.assertEqual((result["following"], result["failed"]), ([], []))
        self.assertFalse([url for url in self.calls if url.startswith(news.ACCOUNT_API)])

    def test_a_refused_login_is_named_and_the_rest_kept(self):
        self.account = ("ann.test", "revoked")
        result = self.load()
        self.assertEqual(result["failed"], ["Bluesky Following"])
        self.assertEqual([s["title"] for s in result["stories"]], ["A"])

    def test_reports_when_the_list_was_last_opened(self):
        self.assertEqual(self.load()["seenAt"], 0)
        news.write_json(self.folder / "seen.json", NOW)
        self.assertEqual(self.load()["seenAt"], NOW)


if __name__ == "__main__":
    unittest.main()
