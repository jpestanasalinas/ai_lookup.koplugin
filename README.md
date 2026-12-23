# AI Lookup for KOReader

**English** · [Español](README.es.md)

[![CI](https://github.com/jpestanasalinas/ai_lookup.koplugin/actions/workflows/ci.yml/badge.svg)](https://github.com/jpestanasalinas/ai_lookup.koplugin/actions/workflows/ci.yml)
[![Latest release](https://img.shields.io/github/v/release/jpestanasalinas/ai_lookup.koplugin?label=release)](https://github.com/jpestanasalinas/ai_lookup.koplugin/releases/latest)
[![MIT license](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

**Select a word while you read and an AI explains what it means, both in general
and in that particular passage.** On Kindle, Kobo, PocketBook and Android, with the
AI provider you choose: Groq (default), Google Gemini, OpenRouter or any
[OpenAI-compatible one](#other-free-providers-openai-compatible). Free tiers work.

<p align="center">
  <img src="docs/img/en/selection.svg" alt="Highlight menu with the AI Lookup button" width="32%">
  <img src="docs/img/en/answer.svg" alt="Answer laid out as a dictionary entry" width="32%">
  <img src="docs/img/en/settings.svg" alt="AI Lookup settings menu" width="32%">
</p>
<p align="center"><em>Select · Read the answer · Adjust it to your taste (illustrations, not real screenshots)</em></p>

[Installation](#installation) · [Usage](#usage) · [Settings](#settings) ·
[Updating](#updating-from-the-device) · [Troubleshooting](#troubleshooting)

## Installation

You need KOReader already installed and a Wi-Fi connection. There are three steps.

### 1. Download the plugin

Download **Source code (zip)** from the
[latest release](https://github.com/jpestanasalinas/ai_lookup.koplugin/releases/latest),
unzip it and **rename the folder** to `ai_lookup.koplugin` (it comes with the
version number in its name, and KOReader won't load it like that).

### 2. Copy it to your device

Connect the device to your computer and copy the folder into `plugins`:

| Device | Destination folder |
| --- | --- |
| Kindle | `koreader/plugins/` |
| Kobo | `.adds/koreader/plugins/` (hidden folder) |
| PocketBook | `applications/koreader/plugins/` |
| Android | `koreader/plugins/` in internal storage |

It should end up like this:

```
koreader/plugins/ai_lookup.koplugin/main.lua
```

Eject the device and **restart KOReader**.

### 3. Add your free API key

The steps below use Groq, the default. To use another provider, see
[other free providers](#other-free-providers-openai-compatible).

1. Create an account at <https://console.groq.com> (no card required) and generate
   a key at <https://console.groq.com/keys>.
2. In KOReader, open **Search → AI Lookup settings → Set API key** and paste it.

Done. If you don't see the menu, enable the plugin in
**Tools → Plugin management**.

> [!TIP]
> Typing a key on an e-reader is tedious: you can copy
> `configuration.lua.sample` to `configuration.lua`, paste the key there from your
> computer and restart KOReader.

<details>
<summary>Installing with git (for developers)</summary>

From KOReader's `plugins` folder:

```
git clone https://github.com/jpestanasalinas/ai_lookup.koplugin.git
```

In this case you update with `git pull`.

</details>

## Usage

1. Open a book.
2. Long-press a word. If the dictionary opens, tap **AI Lookup** in its window.
3. For a phrase, drag over it and tap **AI Lookup** in the highlight menu. That
   menu also appears for a single word if you drag a little.
4. Wait a few seconds for the answer. You can copy it with **Copy**.

**Save as note** highlights the selection and stores the answer, as plain text, in
that highlight's note. If the highlight already has a note, you can add the answer
to the end (**Append**), overwrite it (**Replace**) or cancel.

The button in the dictionary window requires KOReader v2026.07 or later; on older
versions use the highlight menu. It only appears when the word being looked up is
the one selected in the book, because that's the only one with context: it isn't
shown in Wikipedia, for searches typed by hand, or when looking up a word from
within a definition.

### Dictionary style

With the `Dictionary` style (the default) the answer opens in its own window, laid
out like an entry in a printed dictionary: headword, etymology, up to 3 numbered
senses with their part of speech and an example in *italics*, synonyms, antonyms
and, at the end, what it means in the passage you're reading:

```
ephemeral
From Gr. ephḗmeros 'lasting a day'.

1. adj. Lasting a very short time. "Fame is ephemeral"
2. adj. Living or lasting a single day. "An ephemeral flower"
Syn. fleeting, brief.
Ant. lasting.

◆ In this passage (sense 1): ...
```

The font size is the one you use for KOReader's dictionaries. With
`Output format: Plain text` the same entry is shown unformatted in the text
viewer. If the model doesn't return the entry in the expected format, its answer
is shown as it is. The **Copy** button copies the text without formatting marks.

## Settings

Under **Search → AI Lookup settings** you can change:

- **Model**: `openai/gpt-oss-120b` by default. From this menu you can **choose
  among the models available to your API key** (fetched from the provider) or type
  one in.
- **API endpoint**: Groq's by default.
- **Answer language**: by default, KOReader's interface language (or `English` if
  it isn't in the list). You can pick another from a list of common languages or
  type it in; once saved, it stays even if you change KOReader's language.
- **Answer style**: `Dictionary` (default) asks for a dictionary entry;
  `Explanation` gives a general explanation plus one of the context. Tap the
  button to switch.
- **Output format**: `Formatted` (default) renders bold, italics and lists;
  `Plain text` doesn't. Useful if your device shows raw HTML tags (some Kindles,
  for example).
- **Context words**: how many words of context are sent (40 by default).

### Configuration file

If you prefer a file, rename `configuration.lua.sample` to `configuration.lua` and
fill in the values. Settings saved from the menu take precedence over this file.

The file is read once when KOReader starts, so restart it after editing. If it has
errors, the plugin reports the line (it never shows the contents) and ignores the
file.

## What gets sent

- the selected word or phrase,
- the words around it (`Context words`, by default 40 before and 40 after),
- the book's title and author (if the EPUB includes them),
- the language you want the answer in.

## Saved answers

Every successful answer is stored on the device. If you repeat a lookup with the
same selection, context, book, model, endpoint, language and style, it appears
instantly, offline and without using any quota, titled **AI Lookup (saved)**.
**Ask again** repeats the lookup and replaces the saved answer.

The 100 most recent answers are kept in `settings/ai_lookup_cache.lua`. To delete
them, use **AI Lookup settings → Clear saved answers**.

## Updating from the device

The plugin can update itself, without connecting the device to a computer:

1. Open **Search → AI Lookup settings → Check for updates (v…)**.
2. If there's a new version, confirm with **Update**. It downloads and installs.
3. Restart KOReader when asked.

The installed version is the one shown in that menu entry. Checking is manual: the
plugin never goes online for updates on its own.

- Updating keeps your `configuration.lua` file (your API key).
- **If you installed the plugin with `git clone`**, update with `git pull` from the
  plugin folder; automatic updates are disabled in that case so the repository
  isn't deleted.
- You can cancel by tapping the screen while it downloads; once files are being
  replaced it can no longer be interrupted.
- If anything fails during installation, the plugin restores the previous version.
  If it can't restore it either, it tells you which folder holds the copy.

## Other free providers (OpenAI-compatible)

- **Google Gemini** (free tier):
  - endpoint: `https://generativelanguage.googleapis.com/v1beta/openai/chat/completions`
  - model: `gemini-3.8-flash`
  - free API key at <https://aistudio.google.com/apikey>
  - [official model list](https://ai.google.dev/gemini-api/docs/models)
- **OpenRouter** (`:free` models):
  - endpoint: `https://openrouter.ai/api/v1/chat/completions`
  - model: one ending in `:free`, e.g. `google/gemma-4-31b-it:free`
  - API key at <https://openrouter.ai/keys>
  - [official list of free models](https://openrouter.ai/models?max_price=0)

Change the endpoint and model in **AI Lookup settings**, and use that provider's
API key.

Providers retire models over time. If an example stops working, use **Choose model
from available list**, which fetches the models available to your API key, or check
the provider's official list.

## Troubleshooting

| Problem | Solution |
| --- | --- |
| **AI Lookup** isn't in the menu | Check that the folder is named exactly `ai_lookup.koplugin`, restart KOReader and look in **Plugin management**. |
| It says there's no API key | Add it under **Search → AI Lookup settings → Set API key**. |
| The model no longer exists | Use **Choose model from available list**. |
| HTML tags show up in the answer | Set **Output format** to `Plain text`. |
| No button in the dictionary | It requires KOReader v2026.07; use the highlight menu. |
| "certificate verify failed" | Check the device's date and time. If they're right, the network may be intercepting the connection: try another one. |

## Notes

- The answer is fetched in the background (in a subprocess), so the interface stays
  responsive and you can cancel by tapping the screen while "Consulting the AI…" is
  shown.
- Works on Kindle, Kobo, PocketBook and Android.
- HTTPS connections check the server's certificate. KOReader versions that don't
  do it themselves and ship no certificate file (such as v2026.03 and earlier)
  can't check it: update KOReader.
- The API key is stored on the device, in `settings/ai_lookup.lua`. Don't share it.
- This plugin sends your selection and its context to an external service. Keep
  that in mind if you read sensitive content.

## Translations

The interface follows KOReader's language. The source text is in English and there
is a Spanish translation (`l10n/es.po`); other languages show English, except for
strings KOReader already translates.

To add a language, copy `l10n/es.po` under the code KOReader uses (e.g. `fr.po` or
`pt_BR.po`) and translate each `msgstr`, leaving the `%1` and `%2` markers as they
are. The file doesn't need compiling. Contributions are welcome.

## Development

From the repository root:

```
luacheck .
luajit spec/run.lua
```

The tests only need LuaJIT;
[luacheck](https://github.com/lunarmodules/luacheck) is installed separately.
GitHub Actions runs both on every pull request and on `main`.

## Layout

```
ai_lookup.koplugin/
├── _meta.lua                 # plugin metadata
├── main.lua                  # plugin logic and interface
├── ai_lookup_api.lua         # model requests and model list
├── ai_lookup_task.lua        # background network tasks
├── ai_lookup_answercache.lua # saved answers
├── ai_lookup_apierror.lua    # API error messages
├── ai_lookup_netrequest.lua  # shared HTTP requests
├── ai_lookup_tls.lua         # certificate verification
├── ai_lookup_textutil.lua    # Markdown and context trimming
├── ai_lookup_dictentry.lua   # dictionary entry: parsing and layout
├── ai_lookup_dictview.lua    # dictionary entry window
├── ai_lookup_notesave.lua    # save the answer as a note
├── ai_lookup_updater.lua     # on-device updates
├── ai_lookup_i18n.lua        # loads translations
├── docs/img/                 # README illustrations
├── l10n/                     # interface translations (es.po)
├── spec/                     # tests
├── configuration.lua.sample  # optional configuration (copy to configuration.lua)
├── LICENSE                   # MIT license
├── README.md                 # this file
└── README.es.md              # Spanish version
```

Modules carry the `ai_lookup_` prefix because KOReader shares `require()` across
all plugins: a generic name could clash with another one.

## License

AI Lookup is released under the [MIT license](LICENSE).
