#!/usr/bin/env python3
"""Checks every translated page against its English original.

Run it from anywhere, without arguments: python3 tools/check_translations.py
It compares elements, attributes, links, and numbers, and reports text left in English
and search descriptions that are too long. It cannot judge the wording. It finds the
languages by looking for folders with their own footer, such as pl/pages/footer.html.
It also compares the translated release notes with the releases on GitHub, and skips
this part when GitHub does not answer.
"""

import json
import posixpath
import re
import sys
from collections import Counter
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlsplit
from urllib.request import Request, urlopen

ROOT = Path(__file__).resolve().parent.parent
SITE = "https://www.macusb.app/"
RELEASES_URL = "https://api.github.com/repos/Kruszoneq/macUSB/releases?per_page=100"
# Elements inside a sentence. Another language may need them in a different order.
INLINE = {"a", "strong", "em", "i", "sup", "span", "code", "br"}
# Attributes with text for people, which differ on purpose. So do all that start with "data-label-".
TEXT_ATTRIBUTES = {"alt", "title", "aria-label", "content", "lang", "hreflang", "data-latest-version"}
# Search engines cut off longer descriptions.
DESCRIPTION_LIMIT = 160
# <meta> names and properties whose content people read.
TEXT_META = {"description", "twitter:title", "twitter:description", "og:title", "og:description", "og:image:alt"}
# Names that stay the same in every language. Text made only of these is not reported as English.
NAMES = re.compile(
    r"macUSB_temp|(?:Mac OS X|OS X|macOS)(?: (?:Tiger|Leopard|Snow Leopard|Lion|Mountain Lion|Mavericks|Yosemite|El Capitan"
    r"|Sierra|High Sierra|Mojave|Catalina|Big Sur|Monterey|Ventura|Sonoma|Sequoia|Tahoe|Golden Gate))?"
    r"|Windows(?: Server)?(?: R2)?|Linux|macUSB|wimlib|GitHub|Apple|Buy Me a Coffee|Mavericks Forever"
    r"|Krystian Pierz|Copyright|English|Polski|Deutsch|Français|Español|Русский|Italiano|BIOS|UEFI"
    r"|iBook G4|iMac G[35]|Indigo|createinstallmedia|asr|rdisk|brew install --cask macusb"
    r"|(?:Option|Command|Return) \([⌥⌘↩︎]+\)"
    r"|[\w.+-]*@?[\w-]+(?:\.[\w-]+)*\.(?:com|app)|/Applications"
)
# Words that really are the same as in English in that language.
SAME_AS_ENGLISH = {
    "de": {"App", "OK", "Version", "Website"},
    "es": {"App", "OK"},
    "fr": {"OK", "Version", "possible"},
    "it": {"App", "OK", "Privacy", "Privacy - macUSB"},
    "pl": {"OK"},
    "ru": set(),
}


class Page(HTMLParser):
    def __init__(self, path, language, code):
        super().__init__(convert_charrefs=True)
        self.path = path
        self.folder = posixpath.dirname(path)
        self.language = language
        self.blocks, self.inline, self.links = [], Counter(), []
        self.html_lang, self.canonical, self.og_url, self.alternates = None, None, None, {}
        self.in_body = "<body" not in code
        self.texts, self.description = [], None
        self.in_code, self.spans, self.hidden = 0, [], None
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
        # Commands and device paths, in <code> or <span class="kbd">, are typed as they are.
        if tag == "code":
            self.in_code += 1
        if tag == "span":
            self.spans.append(attributes.get("class") == "kbd")
            self.in_code += self.spans[-1]
        if tag in ("script", "style", "svg"):
            # Structured data repeats facts such as the minimum macOS version, so its numbers count.
            self.hidden = "data" if attributes.get("type") == "application/ld+json" else "skip"
        for name, value in attributes.items():
            if value and (name in ("alt", "title", "aria-label") or name.startswith("data-label-")):
                self.add_text(value)
        if tag == "meta" and (attributes.get("name") or attributes.get("property")) in TEXT_META:
            self.add_text(attributes["content"])
        if tag == "meta" and attributes.get("name") == "description":
            self.description = attributes["content"]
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


    def handle_endtag(self, tag):
        if tag == "code":
            self.in_code -= 1
        if tag == "span" and self.spans:
            self.in_code -= self.spans.pop()
        if tag in ("script", "style", "svg"):
            self.hidden = None

    def handle_data(self, data):
        if self.hidden != "skip":
            self.add_text(data, translatable=not self.hidden)

    def add_text(self, text, translatable=True):
        text = " ".join(text.split())
        if text:
            self.texts.append((text, translatable and not self.in_code, self.getpos()[0]))

    def numbers(self):
        found = Counter()
        for text, _, _ in self.texts:
            # "170,000", "170.000" and "170 000" are one number. Legal references are written
            # as "6(1)", "6.1" or "6 Abs. 1", so two single digits count separately.
            text = re.sub(r"(?<=\d)[,.\s](?=\d{3}\b)", "", text)
            text = re.sub(r"(?<![\d.])(\d)\.(\d)(?!\.?\d)", r"\1 \2", text)
            found.update(re.findall(r"\d+(?:\.\d+)*", text))
        return found


def left_in_english(english, page):
    originals = {text for text, translatable, _ in english.texts if translatable}
    for text, translatable, line in page.texts:
        if (translatable and text in originals
                and text.strip(" :.,") not in SAME_AS_ENGLISH.get(page.language, set())
                and re.search(r"[A-Za-z]{2}", NAMES.sub("", text))):
            yield line, text


def describe(tag, attributes):
    return "<" + " ".join([tag] + [f'{name}="{value}"' for name, value in attributes]) + ">"


class Notes(HTMLParser):
    """The parts of one version's release notes that stay the same in every language."""

    def __init__(self, code):
        super().__init__(convert_charrefs=True)
        self.elements, self.codes, self.links, self.texts = [], Counter(), Counter(), []
        self.in_code = False
        self.feed(code)

    def handle_starttag(self, tag, attributes):
        self.in_code = tag == "code"
        if tag == "a":
            self.links[dict(attributes).get("href")] += 1
        elif tag not in INLINE:
            self.elements.append(tag)
        elif tag == "strong":
            self.codes["<strong>"] += 1

    def handle_endtag(self, tag):
        if tag == "code":
            self.in_code = False

    def handle_data(self, data):
        text = " ".join(data.split())
        if self.in_code:
            self.codes[text] += 1
        elif text:
            self.texts.append(text)

    def numbers(self):
        return Counter(re.findall(r"\d+(?:\.\d+)*", " ".join(self.texts)))


def fetch_releases():
    """Returns {version: (date, notes)} for the published versions, or None when GitHub does not answer."""
    request = Request(RELEASES_URL, headers={"Accept": "application/vnd.github.html+json"})
    try:
        with urlopen(request, timeout=10) as response:
            releases = json.load(response)
    except (OSError, ValueError):
        return None
    return {release["tag_name"]: (release["published_at"][:10], Notes(release["body_html"] or ""))
            for release in releases if not release["draft"] and not release["prerelease"]}


def check_release_notes(languages, releases):
    """Finds missing translations, and those that no longer match the original in structure, links, or numbers."""
    for language in languages:
        path = f"assets/release-notes/{language}.html"
        if not (ROOT / path).exists():
            yield f"{path}: missing"
            continue
        code = (ROOT / path).read_text(encoding="utf-8")
        articles = re.findall(r"<article([^>]*)>(.*?)</article>", code, re.DOTALL)
        translated = {}
        for attributes, notes in articles:
            attributes = dict(re.findall(r'data-(version|date)="([^"]*)"', attributes))
            version = attributes.get("version")
            if version in translated:
                yield f"{path}: {version} appears twice"
            translated[version] = attributes.get("date"), Notes(notes)
        for version, (date, _) in translated.items():
            # A version prepared before its release has no date yet.
            if version not in releases and date:
                yield f"{path}: {version} has a date, but it is not on GitHub"
        for version, (date, original) in releases.items():
            if version not in translated:
                yield f"{path}: {version} is not translated"
                continue
            own_date, notes = translated[version]
            if own_date != date:
                yield f'{path}: {version} should have data-date="{date}"'
            if notes.elements != original.elements:
                yield f"{path}: {version} has different paragraphs, headings, or lists than on GitHub"
            for name in ("codes", "links"):
                expected, found = getattr(original, name), getattr(notes, name)
                if expected != found:
                    yield (f"{path}: {version} has different {name} than on GitHub "
                           f"(missing: {list((expected - found).elements())}; extra: {list((found - expected).elements())})")
            expected, found = original.numbers(), notes.numbers()
            if expected != found:
                yield (f"{path}: {version} has different numbers than on GitHub (missing: "
                       f"{list((expected - found).elements())}; extra: {list((found - expected).elements())})")
            for text in notes.texts:
                # One or two words are usually a name. GitHub's headings are in capitals.
                words = re.findall(r"[A-Za-z]{2,}", NAMES.sub("", text))
                if text in original.texts and (len(words) > 2 or text.isupper()):
                    yield f"{path}: {version} is still in English: {text[:80]!r}"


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
            expected_numbers, numbers = english.numbers(), page.numbers()
            if expected_numbers != numbers:
                missing = ", ".join((expected_numbers - numbers).elements()) or "none"
                extra = ", ".join((numbers - expected_numbers).elements()) or "none"
                problems.append(f"{page.path}: numbers differ from {path} (missing: {missing}; extra: {extra})")
            for line, text in left_in_english(english, page):
                problems.append(f"{page.path}:{line}: still in English: {text[:80]!r}")

        for language, page in versions.items():
            for link in page.links:
                target = ROOT / link
                if not (target.is_file() or (target / "index.html").is_file()):
                    problems.append(f"{page.path}: link to a missing file: {link}")
            if page.description and len(page.description) > DESCRIPTION_LIMIT:
                problems.append(f"{page.path}: description has {len(page.description)} characters, "
                                f"over {DESCRIPTION_LIMIT}")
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

    releases = fetch_releases()
    if releases is None:
        print("Release notes not checked: GitHub did not answer")
    else:
        problems.extend(check_release_notes(languages, releases))

    if problems:
        print("\n".join(problems))
        return 1
    print(f"{len(originals)} files match in: {', '.join(languages)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
