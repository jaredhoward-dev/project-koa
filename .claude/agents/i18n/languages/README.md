# Locale guides

One file per shipped locale, named by its tag: `de.md`, `fr.md`, `pt-BR.md`, `ja.md`, … Both `i18n-translator` and `i18n-checker` read `languages/<tag>.md` **first** and refuse to work without it — a guessed register or spelling authority is worse than none.

This folder is **per project**: base ships only this README. These files carry no YAML frontmatter, so Claude Code does not load them as agents.

## Writing the first guide for a locale

A new locale's guide comes from a native speaker's input, not from a model's guess. Record whatever a native-speaking reviewer decides; where nobody has reviewed yet, say so in **Provenance** so both agents flag uncertain strings instead of guessing.

Once a catalogue is shipping, derive the guide **from the catalogue**: measure the register and the glossary against what the shipped strings actually say (with counts), quote two or three real keys as examples, and record the slips as known inconsistencies rather than copying them.

## Template

```markdown
# <Language name> (<tag>)

Who reads it (region, expertise, device) and which catalogue files it covers.
Regional tags that fall back to this one (de-AT, de-CH → de) and which usage to write.

## Register

The form of address (du / Sie, tu / vous, tú / usted, plain / polite form),
the decision behind it, and two or three real keys as examples.
How buttons are phrased (infinitive vs imperative), how status lines and
spoken / TTS text are phrased.

## Spelling and style authority

The dictionary or style guide that settles disputes, and the grammar points a
translation most often gets wrong.

## Typography

Quotation marks, ellipsis, spacing before punctuation, decimal and thousands
separators in literal samples, full-width punctuation.

## Plurals

The CLDR categories this locale uses, and any runtime quirk (e.g. one catalogue
resolving through a base-language rule that puts 0 in `one`).

## Glossary

| English | <language> | Notes |
|---|---|---|
| … | … | the one term used everywhere; words to avoid |

Length budget for nav / tab labels.

## Known inconsistencies

Shipped strings that break the rules above — findings for the user, not
patterns to copy. Name the keys.

## Don't translate

Product, tier, vendor and platform names; kept abbreviations; official
localized vendor names to use instead of the English.

## Provenance

When and how the catalogue was translated, which commit the measurements in
this guide were taken at, and whether a native speaker has reviewed it.
```
