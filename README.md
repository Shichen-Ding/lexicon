# Lexicon

![Lexicon looking up "happy"](screenshot.png)

A small English dictionary for the desktop. Type a word, get the definition
card: pronunciation, numbered senses, examples, and synonyms you can click to
keep looking. Three dictionary sources can be switched without retyping the
word.

## What it does

- Search with suggestions while you type, from Datamuse.
- Switch between **Wiktionary** (freedictionaryapi.com), **Free Dictionary**
  (dictionaryapi.dev), and **WordNet** (Datamuse). Switching sources looks the
  current word up again.
- Numbered senses grouped by part of speech, IPA where the source has it,
  examples, forms, and clickable synonyms and antonyms.
- Recent words, kept between runs.
- Follows the Omarchy accent and Hyprland's window rounding live, and the
  language picked under Setup > Language (Danish, German, Spanish, French,
  Portuguese (Brazil), and Chinese are translated).
- Keyboard first, with every shortcut under `?`.

Definitions are fetched over the network. When a source can't be reached the
window says so, and `R` tries again with the source that failed.

## Shortcuts

| Key | Action |
| --- | --- |
| `Enter` | Search, or open the highlighted suggestion |
| `Ctrl+L` or `/` | Focus the search bar |
| `Ctrl+1`, `Ctrl+2`, `Ctrl+3` | Switch dictionary source |
| `↑` `↓` | Move between suggestions |
| `Esc` | Close the suggestions, clear the search, or leave the field |
| `R` | Retry a failed lookup |
| `?` | Show all shortcuts |
| `Q` or `Ctrl+Q` | Quit |

## Build

Everything needed is part of Omarchy: `qmake6`, `make`, a C++ compiler, and
Qt 6.

```sh
bin/build     # build/lexicon
bin/test      # build and run the offscreen tests
bin/install   # makepkg -fsi, then it is in the launcher
```

## How it is put together

`src/backend.{h,cpp}` asks a source for a word and holds the answer;
`src/dictionary.{h,cpp}` turns each source's JSON into one shape (entries,
senses, examples, synonyms); `src/Main.qml` and its components only draw and
take keys. `src/theme.{h,cpp}` and `src/translator.{h,cpp}` follow the desktop,
and their watching code follows Omacut (MIT, David Heinemeier Hansson).

## Dictionary sources

Word data comes from [Wiktionary](https://en.wiktionary.org/) through
[freedictionaryapi.com](https://freedictionaryapi.com/), from
[dictionaryapi.dev](https://dictionaryapi.dev/), and from
[WordNet](https://wordnet.princeton.edu/) through the
[Datamuse API](https://www.datamuse.com/api/). Each source keeps its own
licence; the footer link in the window opens the source's page.

## Licence

MIT. See `LICENSE`.
