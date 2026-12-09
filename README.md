# Lexicon

![Lexicon looking up "happy"](screenshot.png)

A small English dictionary for the desktop. Type a word, get the definition
card: pronunciation, numbered senses, examples, and synonyms you can click to
keep looking. Four dictionary sources can be switched without retyping the
word.

## What it does

- Search with suggestions while you type, from Datamuse.
- Switch between **Wiktionary** (freedictionaryapi.com), **Free Dictionary**
  (dictionaryapi.dev), **WordNet** (Datamuse), and **Cambridge**. Switching
  sources looks the current word up again.
- Numbered senses grouped by part of speech, IPA where the source has it,
  examples, forms, and clickable synonyms and antonyms.
- Recent words, kept between runs.
- Follows the Omarchy accent and Hyprland's window rounding live, and the
  language picked under Setup > Language (Danish, German, Spanish, French,
  Portuguese (Brazil), and Chinese are translated).
- Editable keyboard shortcuts under **Settings → Shortcuts**.

Definitions are fetched over the network. When a source can't be reached the
window says so, and `R` tries again with the source that failed.

## Notebook sync

Install GitHub CLI (`github-cli` on Arch), then open **Settings → Sync → Connect GitHub** and choose **Sign in with GitHub**.
Lexicon uses the active GitHub CLI account or prompts you to open GitHub for browser sign-in.
It creates a private `lexicon-notebook` repository in that account if needed. Connect
on each device with the same account to download the notebook automatically.

Lexicon syncs at startup, after local notebook edits, and once a minute while open.
**Sync now** checks immediately. If the same word was edited or deleted on both
devices, choose which version to keep. Offline changes stay local until sync can
reach GitHub. **Disconnect** stops sync on that device and preserves the notebook and GitHub CLI session.
GitHub retains previous snapshots in the repository's commit history. Notebook files
up to 1 MiB can be synced.

You can also move notebook data manually under **Settings → Notebook data** using **Export notebook** and **Import notebook**.

## Shortcuts

Open **Settings → Shortcuts** to change a binding or restore the defaults below.
In the Wordbook, `↑` and `↓` step to the previous or next word on the list, and
the definition card follows.

| Key | Action |
| --- | --- |
| `Enter` | Search, or open the highlighted suggestion |
| `Ctrl+L` or `/` | Focus the search bar |
| `Ctrl+1`, `Ctrl+2`, `Ctrl+3`, `Ctrl+4` | Switch dictionary source |
| `↑` `↓` | Move between suggestions, or between Wordbook words |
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
[Datamuse API](https://www.datamuse.com/api/). Cambridge definitions are fetched
through the [unofficial Cambridge Dictionary API](https://github.com/chenelias/cambridge-dictionary-api),
whose phrase coverage can differ from Cambridge’s website. Each source keeps its own
licence; the footer link in the window opens the source's page.

## Licence

MIT. See `LICENSE`.
