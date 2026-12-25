# Working on the macUSB Website

The `gh-pages` branch line holds the source of [www.macusb.app](https://www.macusb.app/). The app itself lives on `main` and `development`.

These guidelines explain what we care about and why. Use judgment: a guideline that does not serve the task at hand is a reason to think, not to stop.

## Priorities

1. The user's instructions in chat come first. A clear request is already an approval, so carry it out without asking for it again.
2. The only exceptions are the firm limits below.
3. Everything else in `docs/` describes intent and good defaults. If a better solution departs from them, use it, say so briefly, and update the document if the intent has changed.

## Firm limits

- Never open a pull request from the website branches to `main`, `development`, or branches derived from them. They hold the app, and the website has a separate history.
- Never delete `gh-pages`.
- Commit, push, open a pull request, or merge only when the user asks for it. For anything that lands on `gh-pages`, the request must name that branch.

## Documentation

- [DESIGN.md](DESIGN.md): the visual idea, and the reasons behind it.
- [SITE.md](SITE.md): what each page is for, and how the shared parts work.
- [GLOSSARY.md](GLOSSARY.md): the terms used in each translation.

Read what the task needs. The code is the source of truth for exact wording, sizes, and colors, so the documents do not repeat them. Update a document in the same change when its description would otherwise become untrue: a new page, a different purpose of a section, a new shared component, or a changed integration. Ordinary wording and styling edits need no documentation update.

## Making changes

**Text.** Edit freely within the request, then show the important wording changes in the summary. Ask first when a change would alter what the website promises: privacy, permissions, system requirements, compatibility, licensing, or price. Check such claims against the app rather than guessing.

**Languages.** The website is translated. Apply each change of text or structure to every language, and run `python3 tools/check_translations.py`. See [SITE.md](SITE.md#languages).

Whenever you write new content or edit existing content, check its translations in every supported language, in two passes:

1. **Coverage and meaning.** Every language has the text, and it says what the English says now. With existing content, check the translations of the whole passage you edit, not only the words you changed.
2. **Terminology and naturalness.** Review the translations again. Terms must match [GLOSSARY.md](GLOSSARY.md) and the sources it names, and each sentence should read as if it were written in that language, not as a word-for-word copy of the English. Rebuild the sentence where the English word order, idiom, or punctuation shows through.

The check script does not compare wording, so it replaces neither pass.

**Design.** Adjust layout, spacing, sizes, and components as the task requires. Ask first when the result would change the overall visual direction described in `DESIGN.md`.

**Scope.** Do what was asked. Mention other improvements you notice instead of adding them.

**Files.** Use short, descriptive English names, and place new files next to others of the same kind.

## Checking the result

Check visible changes in a browser, at the widths and in the themes they affect. You may run a local server for this. Bind it to `127.0.0.1` and stop it when you finish.

The user tests on a phone with a server that is reachable from the local network. When they ask for the command, give them this one with the real project path. They run it themselves, because it exposes the project folder to that network:

```bash
cd /path/to/macUSB && python3 -m http.server 8000 --bind 0.0.0.0
```

Say what you checked and what you could not check.

## Git

- **Branches:** name them after the work they contain. Suggest a name if the user has not given one.
- **Commits:** do not propose or draft a commit on your own. When the user asks for one, write the title and a short description and commit right away, without showing the message first or waiting for approval. Keep one topic per commit, and mention any changed files you leave out.
- **Pushing:** a commit request does not cover pushing. Push only when the user asks for it.
- **Pull requests:** show the title, description, and scope before opening one. State what has been checked and what still needs a look, especially on a phone. Merging and deleting the source branch are separate decisions for the user.
- **Messages:** write in plain English and explain what changed and why. Use whatever length and form suits the change.
- Afterwards, give the user the commit hash or the link.
