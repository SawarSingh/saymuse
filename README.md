<p align="center"><img src="Resources/AppIcon.png" width="128" alt="Saymuse icon"></p>

# Saymuse

**Hold a key, say it, let go.** Saymuse is a macOS menu bar app for push-to-talk dictation that
works in any app. Hold **fn**, speak, release, and the text is pasted into whatever field has
focus: TextEdit, Mail, Slack, a browser text box, your editor. For longer dictation, double-tap
**fn** to keep listening hands-free.

- **On-device transcription** with Whisper (via [WhisperKit](https://github.com/argmaxinc/WhisperKit) and Core ML). Audio never leaves the Mac.
- **Filler removal, free.** A built-in filter drops "um", "uh", "er", "hmm" and stutters ("the, the") instantly, with no AI.
- **AI cleanup, your choice of engine.** A local open-source model via [Ollama](https://ollama.com) (free, offline, private), the Claude API, or Google's Gemini API (free tier). It removes "like"/"you know", false starts and self-corrections ("at 3, no wait, at 4" → "at 4"), and fixes punctuation.
- **Learns from you.** A personal dictionary steers the speech model toward your names and jargon. Saymuse learns spellings from your corrections, suggests words you use often, adapts each app's style to your edits, and shows the cleanup model examples of your own writing.
- **Spoken lists.** Say "first…, second…, third…", "number one…", "step one…" or "bullet point…" and Saymuse types a bulleted or numbered list, even with AI cleanup off.
- **Snippets.** Say a trigger phrase ("my calendar link") to type saved text.
- **Per-app style.** Formal in email and documents, casual in chat apps, detected from the app (or website) you're typing in.
- **Floating recording pill** with a live waveform while you talk.
- **Guided onboarding** for Microphone and Accessibility permissions, explaining why each is needed.
- **Settings:** hotkey, speech model, cleanup on/off, launch at login, sounds, and a history of your last 25 dictations (kept only on this Mac).

## Download

**[Download Saymuse for Mac](https://github.com/SawarSingh/saymuse/releases/latest/download/Saymuse.dmg)** (Apple silicon, macOS 14+)

Open the `.dmg` and drag Saymuse into Applications. This free build isn't notarized by Apple, so
the first time you open it macOS says it can't verify the app: click **Done**, then go to
**System Settings › Privacy & Security** and click **Open Anyway** next to Saymuse (once).
Release notes: [Releases](https://github.com/SawarSingh/saymuse/releases).

## Requirements

- macOS 14 Sonoma or later on Apple silicon
- Xcode 16+ command line tools (Swift 5.10+). Built and tested with Xcode 27.2 / Swift 6.4 on macOS 27.2.
- About 150 MB of disk space for the default speech model, plus internet access the first time it downloads

## Build and run

```bash
scripts/build-app.sh --install     # release build → build/Saymuse.app, copied to /Applications
open /Applications/Saymuse.app
```

Other options:

```bash
scripts/build-app.sh               # build only (build/Saymuse.app)
scripts/build-app.sh --debug       # faster debug build
swift build                        # plain SwiftPM build of the executable
```

**Code signing.** The script signs with `$SAYMUSE_SIGN_IDENTITY` if set, otherwise the first
"Apple Development" identity in your keychain, otherwise ad-hoc. A stable identity matters:
macOS ties Microphone and Accessibility grants to the signature. With ad-hoc signing you have
to re-enable Accessibility after every rebuild (remove Saymuse from the list and add it again).

Install to `/Applications` (the `--install` flag does this) so **Launch at login** registers the
right copy.

## First run and permissions

Saymuse opens a setup guide on first launch:

1. **Microphone.** Lets Saymuse hear you while the key is held. It only records while you hold it.
2. **Accessibility.** Lets Saymuse see the dictation key while other apps are in front, and paste
   the result into the focused field. Enable it in *System Settings › Privacy & Security ›
   Accessibility*. The guide updates when it detects the change.
3. **Speech model.** The default *Base (English)* model (~140 MB) downloads from Hugging Face
   into `~/Library/Application Support/Saymuse/Models`, then works offline. The first load
   compiles the model for your Mac's Neural Engine, which can take up to a minute. Later launches
   are quick.
4. **Try it.** A practice box to dictate into.

### The fn / 🌐 key

macOS can also use the Globe key for the emoji picker, Apple Dictation or switching input
sources. Set *System Settings › Keyboard › "Press 🌐 key to"* to **Do Nothing**, or choose a
different Saymuse key. Saymuse warns you when this setting would get in the way.

If another dictation app (such as Wispr Flow) also listens on fn, quit it or give one of the
apps a different key. Otherwise both apps will fire.

## Using Saymuse

| Action | How |
| --- | --- |
| Dictate | Hold the hotkey, speak, release |
| Dictate hands-free | Double-tap the hotkey, speak as long as you like, tap it once more to finish |
| Cancel | Esc (or, while holding, any other key) |
| Reuse a recent dictation | Menu bar icon › Recent (click to copy), or Settings › History |

Hotkey choices: **fn/🌐** (default), **Right ⌥**, **Right ⌘**, or **⌃⌥**. A single quick tap
(under 0.3 s) does nothing. Two quick taps within 0.45 s start hands-free mode, where the pill
shows "Hands-free · tap fn to finish". Hands-free stops on its own after 10 minutes, and
push-to-talk after 5. You can turn double-tap off in Settings › General.

### Spoken lists

When you enumerate items, Saymuse types a list (Settings › Cleanup › *Turn spoken lists into
bullet points*):

```
"Here's what I need. First, update the readme, second, add tests,      Here's what I need:
 and third, deploy it. Let me know when it's done."               →    - Update the readme
                                                                        - Add tests
                                                                        - Deploy it.

                                                                        Let me know when it's done.
```

- Markers: *first / second / third…* (plus *finally* or *lastly* for the last item) give
  bullets. *Number one / two…*, *step one…* and *point one…* give a numbered list. *Bullet
  point…* or *next point…* give explicit bullets.
- A marker only counts at the start of a clause, the sequence has to start at one and run in
  order, and there must be at least two items. So "at first I didn't like it" or "give it a
  second" stay as normal sentences.
- The list uses `- ` and `1.`, which render as a list in Markdown apps (Claude, Slack, Notion)
  and read cleanly as plain text elsewhere. With AI cleanup on, the intro and each item are
  cleaned separately.

### Personalization

All of this is stored locally in `~/Library/Application Support/Saymuse/personalization.json`.

- **Dictionary** (Settings › Dictionary). Add names, product names and jargon, with optional
  "often heard as" spellings. Dictionary words are passed to Whisper as a prompt, which biases
  recognition toward them, and to the cloud cleanup. Known mis-hearings are replaced, and
  dictionary words keep your capitalization.
- **Learning** (Settings › Dictionary › Learning). For 3 minutes after each dictation, Saymuse
  follows the field it typed into and learns from how you edit *the dictated text*. Each part
  can be turned off, and **Forget Everything Learned** resets it:
  - **Spellings from corrections.** Fixing a misheard word adds it to the dictionary (marked
    *Learned*). A fix involving an unfamiliar word ("Olamma" → "Ollama") is learned
    immediately. A swap between two ordinary words ("watched" → "washed", "Monday" →
    "Friday") could be a one-off change of mind, so it's learned only after you've made the
    same fix 3 times.
  - **Suggested words.** Words your Mac's dictionary doesn't know (names, brands, words from
    other languages) are counted across dictations. Any that appear in 2 or more show up as
    suggestions, which you can correct and add in one click. The menu bar shows how many are
    waiting.
  - **Style from your edits.** If you remove the final period, lowercase the first letter, or
    add a period 3 times in one kind of app, that app category switches style (Formal / Casual
    / Very casual). The Style tab says why.
  - **Your writing as examples.** After a cleaned dictation, the text as you left it is saved as
    an example, up to 6 per kind of app. The next cleanup in that kind of app sees your 2 most
    recent examples, so it picks up your punctuation and phrasing habits.

  Saymuse reads only the field it just typed into, and stops when you edit outside the dictated
  text. It stores word counts, style tallies and short example pairs in `learning.json`, never
  the rest of the field. The speech and cleanup models themselves are never retrained: all the
  learning happens in this layer on top of them.
- **Snippets** (Settings › Snippets). Dictate just the trigger phrase and Saymuse types the
  saved text instead. The match ignores punctuation and capitalization, and a trigger only
  fires when it's the whole dictation, so a phrase in the middle of a sentence is left alone.
- **Style** (Settings › Style). Choose Formal, Casual (no final period) or Very casual
  (lowercase sentence starts, names and "I" kept) for each kind of app: messages & chat, email,
  documents, code, everything else. In browsers, Saymuse uses the page title to tell Gmail from
  Slack from Google Docs. Defaults: chat is casual, everything else formal. With cleanup on,
  the style also tells the cleanup model how to polish the text.

### Speech models

| Model | Size | Notes |
| --- | --- | --- |
| Tiny (English) | ~75 MB | Fastest |
| Base (English) | ~140 MB | Default, balanced |
| Small (English) | ~480 MB | Most accurate, slower to load |

Switching models in Settings downloads the new one when it's first needed. Small loads in about
15–20 s each time Saymuse starts (a dictation during that time waits for it), then transcribes a
minute of speech in about 3 s on an M5.

Recordings longer than 24 s are split at natural pauses into pieces that each fit in one
30-second Whisper window. Decoding across window boundaries sometimes dropped the end or the
middle of a long dictation, especially with the Small model and Dictionary prompting.

### Cleanup

Saymuse cleans text in two stages (Settings › Cleanup):

1. **Filler removal (always on, no AI).** Drops filler sounds (um, uh, er, hmm) and stuttered
   short words ("the, the report"). It's instant and offline. It deliberately leaves words that
   are only *sometimes* fillers ("like", "you know", "I mean"), because only a language model
   can tell "I *like* it" from "it's, like, fine".
2. **AI cleanup (optional).** Choose an engine:

| Engine | Cost | Privacy | Speed* | Quality |
| --- | --- | --- | --- | --- |
| **On this Mac (Ollama)**, default | Free | Never leaves your Mac | ~0.3–1.3 s | Good; occasionally misses a self-correction |
| **Claude API** | ~½ US cent per dictation | Transcript text sent to Anthropic | network-dependent | Best |
| **Gemini API** | Free tier | Transcript text sent to Google; free tier may be reviewed | network-dependent | Very good |
| Off | Free | n/a | instant | Filler removal only |

\*Measured on an M5 MacBook Air with `qwen2.5:3b`, for one sentence to a long paragraph.

**Local setup (Ollama).** Install Ollama and start it:

```bash
brew install ollama
brew services start ollama     # or download the app from ollama.com
```

Then download a model in Settings › Cleanup (or `ollama pull qwen2.5:3b`). Saymuse talks to
Ollama at `127.0.0.1:11434` and starts loading the model as soon as you begin speaking, so it's
ready when you stop. If Ollama isn't running, dictation still works without the AI cleanup.

| Model | Size | Notes |
| --- | --- | --- |
| `qwen2.5:3b` (default) | 1.9 GB | Fast, and the most faithful of the small models in our tests |
| `llama3.2:3b` | 2.0 GB | Fast, but tends to reword and formalize |
| `gemma3:4b` | 3.3 GB | Middle ground |
| `qwen2.5:7b` | 4.7 GB | Better at messy speech; slower |

Long dictations are cleaned in pieces of about 20–45 words, split at sentence ends or before
"after that" / "and then" / "so". Small models stay faithful on short text and drop details on
long passages, so this matters: a 2-minute dictation takes about 5 seconds. Each piece is
checked separately, and a piece that fails a check is kept as you said it, with a capital
letter and final period added.

Small models sometimes reword or "answer" a dictated question instead of tidying it. Saymuse
gives them a strict delete-and-punctuate brief with worked examples, and rejects any result
that introduces many words you didn't say, swaps in a name you didn't say ("open code" →
"OpenAI"), or leaves out meaningful words you did say ("got my last set of aligners"). In those cases it pastes the filler-removed transcript instead. Adding names to your
Dictionary helps the most.

**Claude.** Choose *Claude API*, paste an Anthropic API key from
[console.anthropic.com](https://console.anthropic.com/settings/keys), click **Save Key**, then
**Test**. The key goes only into the login Keychain (service `dev.saymuse.Saymuse`). Saymuse sends
the transcript **text** (never audio) to `claude-opus-5-5` at low effort. The API is billed per
use by Anthropic, separately from Claude Pro/Max subscriptions.

**Gemini.** Choose *Gemini API* and paste a key from
[aistudio.google.com/api-keys](https://aistudio.google.com/api-keys), click **Save Key**, then
**Test**. The key goes only into the login Keychain (service `dev.saymuse.Saymuse`, account
`gemini-api-key`). Saymuse sends the transcript **text** (never audio) to
`gemini-3.5-flash-lite` with thinking kept to a minimum. The free tier is enough for personal
dictation. On that free tier, Google may use the text you send to improve its products, and
human reviewers may read it; paid plans don't train on your prompts.

**AI chat apps skip the AI cleanup** (Settings › Cleanup, on by default). Claude, ChatGPT,
Gemini and Perplexity, as desktop apps or browser tabs, understand raw speech fine, so dictation
there pastes as soon as transcription finishes. The free filler removal and Title Case fix still
run. Elsewhere, local cleanup adds about 2–3 s to a one-minute dictation (plus model load time
after a long idle).

If any cleanup fails or times out, Saymuse pastes the transcript without it and shows the reason
in the menu.

## How it works

```
hotkey (hold or double-tap) ─► AudioRecorder (AVAudioEngine → 16 kHz mono)
   ─► TranscriptionEngine (WhisperKit on-device, prompted with your dictionary)
   ─► dictionary fixes ─► filler removal ─► snippet?
   ─► AI cleanup (Ollama on-device, Claude, or Gemini; optional) ─► per-app style
   ─► TextInserter (clipboard + ⌘V, then restores your clipboard)
   ─► CorrectionWatcher (learns from your fixes)
```

| Path | What's there |
| --- | --- |
| `Sources/Saymuse/App` | Entry point, menu bar, dictation pipeline, windows, self-test hook |
| `Sources/Saymuse/Audio` | Microphone capture and resampling |
| `Sources/Saymuse/Transcription` | `TranscriptionEngine` protocol, WhisperKit engine, model list |
| `Sources/Saymuse/Cleanup` | AI cleanup: Ollama (local), Claude and Gemini providers, shared prompt |
| `Sources/Saymuse/Personalization` | Dictionary, snippets, styles, app detection, correction learning |
| `Sources/Saymuse/Input` | Hotkey monitor, text insertion, permissions |
| `Sources/Saymuse/UI` | Recording pill, settings, onboarding, brand |
| `Sources/Saymuse/Support` | Preferences, Keychain, history, logging |
| `Tests/SaymuseTests` | Unit tests for the text rules (`swift test`) |
| `scripts/` | App bundle build, icon generator, end-to-end self-test |

**Adding a cloud speech-to-text provider.** Conform a new type to `TranscriptionEngine` (see
`Transcription/TranscriptionEngine.swift`) and return it from `TranscriptionEngines.make`. The
recording, cleanup and paste steps work with any engine.

Text is inserted by pasting, which is instant and works with any keyboard layout, emoji and
Electron/web apps. The clipboard item is marked transient so clipboard managers skip it, and
your previous clipboard contents come back about a second later.

## Developer tools

```bash
# Unit tests
swift test

# Transcribe an audio file with the on-device model (downloads it if needed),
# optionally biased toward some vocabulary
"$(swift build -c release --show-bin-path)/Saymuse" --transcribe clip.wav --model base.en --vocab "Kathryn, WhisperKit"

# Run filler removal + local cleanup on some text (needs Ollama running)
"$(swift build -c release --show-bin-path)/Saymuse" --cleanup-local "um so like we could, uh, meet at 3, no wait, at 4" --ollama-model qwen2.5:3b

# Run the Claude cleanup pass on some text (uses $ANTHROPIC_API_KEY or the Keychain key)
"$(swift build -c release --show-bin-path)/Saymuse" --cleanup "um so I think, uh, we should ship it"

# End-to-end self-test: simulates holding the hotkey, then reads the focused field back
scripts/selftest.sh --textedit --say "Testing Saymuse in TextEdit"   # real mic, via speakers
scripts/selftest.sh --textedit --file clip.wav                      # audio file instead of mic
scripts/selftest.sh --textedit --handsfree --hold 8 --say "…"        # double-tap hands-free
scripts/selftest.sh --textedit --file clip.wav --correct "Catherine=>Kathryn"  # learning
# (focus a browser text field first and omit --textedit to test a browser)

# Regenerate the app icon
swift scripts/make-icon.swift .
```

`selftest.sh` turns on a developer-only hook (`defaults write dev.saymuse.Saymuse debugHooks -bool YES`).
Turn it off afterwards with `defaults write dev.saymuse.Saymuse debugHooks -bool NO`.

Logs: `log stream --predicate 'subsystem == "dev.saymuse.Saymuse"'`.

## Privacy

- Audio is processed on your Mac and is not stored.
- Your dictionary, snippets and styles stay in `personalization.json`, and what Saymuse learned in `learning.json`, both on this Mac.
- History (last 25 dictations) is saved in `~/Library/Application Support/Saymuse/history.json`. You can clear it in Settings.
- Network access is limited to the one-time model download and, if you choose a cloud engine, transcript text sent to the Claude or Gemini API. The Ollama engine runs on `127.0.0.1` only.

## Known limitations

- Names the speech model hasn't heard of come out wrong ("Saymuse" → "Say muse", "Claude" →
  "cloud") until you add them to your Dictionary. The Dictionary both steers recognition and
  replaces known mis-hearings.
- Whisper's Base model can transcribe the same audio slightly differently from run to run (for
  example punctuation, or "Um" heard as "Arm"). The Small model is more consistent and better
  with names and accents, at the cost of a longer load when Saymuse starts.
- The cleanup can't fix words Whisper misheard ("washed" → "watched"). Add names and unusual
  words to your Dictionary, or try the Small speech model.
- The 3B local models occasionally keep a self-correction ("at 4. No wait, at 4") or turn a
  clause into a statement. A 7B model or Claude handles these better.
