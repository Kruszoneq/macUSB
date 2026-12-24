#!/usr/bin/env python3
"""Checks that every translated page has the same structure as its English original.

Run it from anywhere, without arguments: python3 tools/check_translations.py
It compares elements, attributes, and links, not the wording. It finds the languages
by looking for folders with their own footer, such as pl/pages/footer.html.
"""

import posixpath
import re
import sys
from collections import Counter
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parent.parent
SITE = "https://www.macusb.app/"
# Elements inside a sentence. Another language may need them in a different order.
INLINE = {"a", "strong", "em", "i", "sup", "span", "code", "br"}
# Attributes with text for people, which differ on purpose. So do all that start with "data-label-".
TEXT_ATTRIBUTES = {"alt", "title", "aria-label", "content", "lang", "hreflang", "data-latest-version"}


class Page(HTMLParser):
    def __init__(self, path, language, code):
        super().__init__(convert_charrefs=True)
        self.path = path
        self.folder = posixpath.dirname(path)
        self.language = language
        self.blocks, self.inline, self.links = [], Counter(), []
        self.html_lang, self.canonical, self.og_url, self.alternates = None, None, None, {}
        self.in_body = "<body" not in code
        self.feed(code)

    def resolve(self, url):
        """Returns the address from the site root, without the language folder."""
        parts = urlsplit(url)
        if parts.scheme in ("http", "https"):
            # Outside sites may have their own translations, so only the host has to match.
            return parts.netloc if parts.netloc in ("support.apple.com", "www.apple.com", "uodo.gov.pl") else url
        if parts.scheme or not parts.path:
            return url
        path = parts.path.replace("{{BASE}}/", "/")
        path = posixpath.normpath(posixpath.join("/", self.folder, path)).lstrip("/")
        self.links.append(path)
        if self.language and (path + "/").startswith(self.language + "/"):
            path = path[len(self.language) + 1:]
        return path

    def handle_starttag(self, tag, attributes):
        attributes = dict(attributes)
        if tag == "html":
            self.html_lang = attributes.get("lang")
        if tag == "link" and attributes.get("rel") == "canonical":
            self.canonical = attributes["href"]
        if tag == "link" and attributes.get("rel") == "alternate":
            self.alternates[attributes["hreflang"]] = attributes["href"]
        if tag == "meta" and attributes.get("property") == "og:url":
            self.og_url = attributes["content"]
        if tag == "body":
            self.in_body = True
        if not self.in_body:
            return
        # The language list is the same everywhere, so its addresses are compared as written.
        is_language_link = "data-language" in attributes
        kept = tuple(sorted(
            (name, self.resolve(value) if name in ("href", "src") and not is_language_link else value)
            for name, value in attributes.items()
            if name not in TEXT_ATTRIBUTES and not name.startswith("data-label-")
        ))
        if tag in INLINE:
            self.inline[(tag, kept)] += 1
        else:
            self.blocks.append((tag, kept, self.getpos()[0]))


def describe(tag, attributes):
    return "<" + " ".join([tag] + [f'{name}="{value}"' for name, value in attributes]) + ">"


def address(path, language=""):
    path = "" if path == "index.html" else path
    return SITE + (f"{language}/" if language else "") + path


def main():
    problems = []
    languages = sorted(p.parent.parent.name for p in ROOT.glob("*/pages/footer.html"))
    originals = ["index.html"] + sorted(p.relative_to(ROOT).as_posix() for p in (ROOT / "pages").rglob("*.html"))
    sitemap = set(re.findall(r"<loc>(.*?)</loc>", (ROOT / "sitemap.xml").read_text(encoding="utf-8")))
    error_page = (ROOT / "404.html").read_text(encoding="utf-8")
    codes = {}

    for path in originals:
        code = (ROOT / path).read_text(encoding="utf-8")
        english = Page(path, "", code)
        versions = {"": english}
        for language in languages:
            file = ROOT / language / path
            if not file.exists():
                problems.append(f"{language}/{path}: missing")
                continue
            page = Page(f"{language}/{path}", language, file.read_text(encoding="utf-8"))
            versions[language] = page
            if page.html_lang:
                codes[language] = page.html_lang

            for (tag, kept, line), (tag2, kept2, line2) in zip(english.blocks, page.blocks):
                if (tag, kept) != (tag2, kept2):
                    problems.append(f"{page.path}:{line2}: {describe(tag2, kept2)} instead of "
                                    f"{describe(tag, kept)} ({path}:{line})")
                    break
            else:
                if len(english.blocks) != len(page.blocks):
                    problems.append(f"{page.path}: {len(page.blocks)} elements instead of {len(english.blocks)}")
            for item in (english.inline - page.inline):
                problems.append(f"{page.path}: missing {describe(*item)}")
            for item in (page.inline - english.inline):
                problems.append(f"{page.path}: unexpected {describe(*item)}")

        for language, page in versions.items():
            for link in page.links:
                target = ROOT / link
                if not (target.is_file() or (target / "index.html").is_file()):
                    problems.append(f"{page.path}: link to a missing file: {link}")
            if not page.html_lang:
                continue
            own = address(path, language)
            expected = {"en": address(path), "x-default": address(path)}
            expected.update({codes[item]: address(path, item) for item in languages if item in codes})
            if page.canonical != own:
                problems.append(f"{page.path}: canonical should be {own}")
            if page.og_url != own:
                problems.append(f"{page.path}: og:url should be {own}")
            if page.alternates != expected:
                problems.append(f"{page.path}: hreflang links should be {expected}")
            if own not in sitemap:
                problems.append(f"sitemap.xml: missing {own}")

    for language in languages:
        code = codes.get(language, language)
        if code.lower() != language:
            problems.append(f"{language}/: the folder should be named after lang=\"{code}\", in lowercase")
        if f'lang="{code}" data-title=' not in error_page:
            problems.append(f"404.html: missing a block for {code}")
        for footer in ["pages/footer.html"] + [f"{item}/pages/footer.html" for item in languages]:
            if f'data-language="{code}"' not in (ROOT / footer).read_text(encoding="utf-8"):
                problems.append(f"{footer}: missing a link to {code}")

    if problems:
        print("\n".join(problems))
        return 1
    print(f"{len(originals)} files match in: {', '.join(languages)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
