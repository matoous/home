---
name: rfc-editor
description: Search published RFCs on rfc-editor.org, download official plaintext, and convert RFCs to Markdown. Use for RFC Editor lookups, format retrieval, and publication metadata.
license: MIT
---

# RFC Editor

## Find a published RFC

- For a known number, open `https://www.rfc-editor.org/info/rfc{number}/`. The
  record links to available formats and shows the publication status, updates,
  obsoletions, and errata.
- Use [RFC Editor search](https://www.rfc-editor.org/search/) for a title, author,
  keyword, or subseries such as BCP or STD. Narrow by status, stream, working
  group, or publication date. Enable **Search also Obsoleted / Historic** for
  historical work. For a phrase from the body, leave **Search only Metadata
  and Abstract** unchecked.
- If the search controls are unavailable, try a web search such as
  `site:rfc-editor.org "problem details" RFC` and confirm the result on the
  RFC's record. Use [Datatracker](https://datatracker.ietf.org/) for
  Internet-Drafts and working-group history.

## Retrieve plaintext or Markdown

For official plaintext, follow **Plain Text** on the record or fetch
`https://www.rfc-editor.org/rfc/rfc{number}.txt`. To save a local copy:

```sh
curl -fsSL https://www.rfc-editor.org/rfc/rfc9457.txt -o rfc9457.txt
```

The [RFC publication formats](https://www.rfc-editor.org/info/rfc9720/) do
not include Markdown. If the user needs a Markdown file, convert the record's
**Compact HTML** with Pandoc when available:

```sh
curl -fsSL https://www.rfc-editor.org/rfc/rfc9457.html -o rfc9457.html &&
  pandoc --from=html --to=gfm --wrap=none rfc9457.html -o rfc9457.md
```

If compact HTML is unavailable, use the record's available formats. Plaintext
can be preserved verbatim in a fenced Markdown block when structured conversion
is unnecessary. Identify generated Markdown as a conversion and link the
official source. Check section numbering and any relevant tables, figures, or
code blocks against the published RFC before relying on the conversion.
