# Contributing

Thank you for helping to improve *Fabric Mirroring: A Practical Guide*. Fabric changes quickly, so corrections from readers matter. Fixes, new troubleshooting rows and better examples are all welcome.

## Report an error

[Open an issue](https://github.com/MarkPryceMaherMSFT/Mirroring-Book/issues) and include:

- the chapter title and the section heading;
- what the book says, quoted;
- what is correct now, with a link to the Microsoft Learn page or vendor documentation that shows it;
- if you hit the problem yourself, the exact error text and what fixed it.

One issue per problem makes each fix easy to track.

## Propose a change

1. Fork the repository and create a branch for one topic.
1. Edit the Markdown files under `docs/`, or the root files.
1. Follow the style rules below and run the local checks.
1. Sign off every commit (see [Sign your commits](#sign-your-commits)).
1. Open a pull request. Link the issue, and give a source link for every fact you change.

If you add a Microsoft documentation image, add its credit line to [CREDITS.md](CREDITS.md). If you add code, say in the pull request how you tested it.

## Style rules in short

- **Update facts in place.** Do not narrate when a fact was checked or what an older page said. The only date in a chapter is the Last verified row of its At a glance table.
- **State status once.** GA or Preview comes from [Appendix A](docs/appendix/source-matrix.md) and appears once per chapter.
- **Give instructions, not disclaimers.** Use at most one caveat per paragraph. When Microsoft sources disagree, give the safe planning rule in one or two sentences.
- **Cite new facts** with a Microsoft Learn or vendor link. Do not link search-engine results or threads that readers cannot open.
- **Write short sentences** (25 words or fewer) in the active voice, without contractions.
- **Use UK English** (organisation, behaviour, licence as a noun), except in product names, API names, UI labels and code. Keep "catalog".
- **Keep the author's voice.** Keep "I" where the text has it, and do not add experiences on the author's behalf.
- **Use the book's terms:** Fabric Mirroring, mirrored database, Open Mirroring, SQL analytics endpoint, landing zone, OneLake, on-premises data gateway, VNet data gateway and Microsoft Entra ID.
- **One H1 per file** (`# Chapter N: Title`), followed by a `> **Purpose:**` line. Do not skip heading levels, and keep headings unique, with no dates or status words.
- **Source chapters follow the template:** At a glance, How it works, Before you start, Network, Set up, Verify, Limits and data types, Operate, Troubleshoot and Further reading.
- **Lists and rules:** bullets use `-`, numbered steps use `1.`, and there are no horizontal rules.
- **Code:** every code fence has a language tag. Keep code short, use documented syntax only, and test it.
- **Tables:** keep cells short (30 words or fewer), with no lists inside cells. Escape a pipe inside a cell as `\|`.
- **Links:** use descriptive link text, never "here". Remove the locale from Microsoft Learn links (`https://learn.microsoft.com/fabric/...`). Link other chapters by title, with a relative link to the file and no anchor into another file.
- **Figures:** write alt text that describes the image, and an italic caption such as `*Figure 13.2: What it shows.*`. Credit Microsoft images in the caption and in [CREDITS.md](CREDITS.md).
- **Further reading:** end each chapter with at most about eight links you would send a colleague.

## Run the checks locally

The repository holds the configuration for each check: `.markdownlint.jsonc` for markdownlint, `cspell.json` (UK English) for the spell-check, and `.github/workflows/docs-checks.yml` for the checks that run on GitHub.

Check the links with [lychee](https://lychee.cli.rs):

```bash
lychee --no-progress 'docs/**/*.md' README.md CHANGELOG.md CONTRIBUTING.md CREDITS.md
```

Check the Markdown style with [markdownlint-cli2](https://github.com/DavidAnson/markdownlint-cli2) (needs Node.js):

```bash
npx markdownlint-cli2 "**/*.md" "#node_modules" "#publishing"
```

Check the spelling with [CSpell](https://cspell.org):

```bash
npx cspell --no-progress "**/*.md"
```

Add product names and other valid words to the word list in `cspell.json` rather than changing the text.

## Sign your commits

Every commit must carry a Developer Certificate of Origin sign-off. It certifies that you wrote the change, or otherwise have the right to submit it. Read the [Developer Certificate of Origin](https://developercertificate.org/) before your first contribution.

Sign off with `git commit -s`. Git adds a line like this, using your name and email address:

```text
Signed-off-by: Your Name <your.email@example.com>
```

Add the sign-off when creating commits. If an existing contribution branch needs history changes, agree that with the maintainer before rewriting or force-pushing it.

## Licence for contributions

The book's text is copyright Mark Pryce-Maher and is free to read on GitHub; ebook editions are prepared separately. By contributing, you agree that Mark Pryce-Maher may publish your contribution, edited or unedited, in every edition of the book, including paid editions. The [README](README.md) has the current copyright notice.
