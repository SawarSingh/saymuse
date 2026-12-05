<p align="center"><img src="Resources/AppIcon.png" width="128" alt="Murmur icon"></p>

# Murmur

**Hold a key, say it, let go.** Murmur is a macOS menu bar app for push-to-talk dictation that
works in any app. Hold **fn**, speak, release, and the text is pasted into whatever field has
focus: TextEdit, Mail, Slack, a browser text box, your editor. For longer dictation, double-tap
**fn** to keep listening hands-free.

- **On-device transcription** with Whisper (via [WhisperKit](https://github.com/argmaxinc/WhisperKit) and Core ML). Audio never leaves the Mac.
- **Optional polish with Claude.** Removes "um"s, false starts and repeats, fixes punctuation, and handles spoken formatting ("new paragraph", lists). Off unless you add an API key, which is stored in the macOS Keychain.
- **Learns your words.** A personal dictionary steers the speech model toward your names and jargon, and Murmur adds words automatically when you correct a misheard one.
- **Snippets.** Say a trigger phrase ("my calendar link") to type saved text.
- **Per-app style.** Formal in email and documents, casual in chat apps, detected from the app (or website) you're typing in.
- **Floating recording pill** with a live waveform while you talk.
- **Guided onboarding** for Microphone and Accessibility permissions, explaining why each is needed.
- **Settings:** hotkey, speech model, cleanup on/off, launch at login, sounds, and a history of your last 25 dictations (kept only on this Mac).

## Requirements

- macOS 14 Sonoma or later on Apple silicon
- Xcode 16+ command line tools (Swift 5.10+). Built and tested with Xcode 27.2 / Swift 6.4 on macOS 27.2.
- About 150 MB of disk space for the default speech model, plus internet access the first time it downloads

## Build and run

```bash
scripts/build-app.sh --install     # release build → build/Murmur.app, copied to /Applications
open /Applications/Murmur.app
```

Other options:

```bash
scripts/build-app.sh               # build only (build/Murmur.app)
scripts/build-app.sh --debug       # faster debug build
swift build                        # plain SwiftPM build of the executable
```

**Code signing.** The script signs with `$MURMUR_SIGN_IDENTITY` if set, otherwise the first
"Apple Development" identity in your keychain, otherwise ad-hoc. A stable identity matters:
macOS ties Microphone and Accessibility grants to the signature. With ad-hoc signing you have
to re-enable Accessibility after every rebuild (remove Murmur from the list and add it again).

Install to `/Applications` (the `--install` flag does this) so **Launch at login** registers the
right copy.

## First run and permissions

Murmur opens a setup guide on first launch:

1. **Microphone.** Lets Murmur hear you while the key is held. It only records while you hold it.
2. **Accessibility.** Lets Murmur see the dictation key while other apps are in front, and paste
   the result into the focused field. Enable it in *System Settings › Privacy & Security ›
   Accessibility*. The guide updates when it detects the change.
3. **Speech model.** The default *Base (English)* model (~140 MB) downloads from Hugging Face
   into `~/Library/Application Support/Murmur/Models`, then works offline. The first load
   compiles the model for your Mac's Neural Engine, which can take up to a minute. Later launches
   are quick.
4. **Try it.** A practice box to dictate into.

### The fn / 🌐 key

macOS can also use the Globe key for the emoji picker, Apple Dictation or switching input
sources. Set *System Settings › Keyboard › "Press 🌐 key to"* to **Do Nothing**, or choose a
different Murmur key. Murmur warns you when this setting would get in the way.

If another dictation app (such as Wispr Flow) also listens on fn, quit it or give one of the
apps a different key. Otherwise both apps will fire.

## Using Murmur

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

### Personalization

All of this is stored locally in `~/Library/Application Support/Murmur/personalization.json`.

- **Dictionary** (Settings › Dictionary). Add names, product names and jargon, with optional
  "often heard as" spellings. Dictionary words are passed to Whisper as a prompt, which biases
  recognition toward them, and to the Claude cleanup. Known mis-hearings are replaced, and
  dictionary words keep your capitalization.
- **Learning from corrections.** After each dictation, Murmur watches the field it typed into
  for up to 45 seconds. If you fix a word or short phrase *inside the dictated text* with a
  similar spelling (e.g. "Catherine" → "Kathryn"), that fix is added to the dictionary (marked
  *Learned*). Rewrites with different words and edits outside the dictation are ignored. It
  needs no extra permissions, reads only that one field, and stores only the learned word.
  Turn it off in Settings › Dictionary.
- **Snippets** (Settings › Snippets). Dictate just the trigger phrase and Murmur types the
  saved text instead. The match ignores punctuation and capitalization, and a trigger only
  fires when it's the whole dictation, so a phrase in the middle of a sentence is left alone.
- **Style** (Settings › Style). Choose Formal, Casual (no final period) or Very casual
  (lowercase sentence starts, names and "I" kept) for each kind of app: messages & chat, email,
  documents, code, everything else. In browsers, Murmur uses the page title to tell Gmail from
  Slack from Google Docs. Defaults: chat is casual, everything else formal. With cleanup on,
  the style also tells Claude how to polish the text.

### Speech models

| Model | Size | Notes |
| --- | --- | --- |
| Tiny (English) | ~75 MB | Fastest |
| Base (English) | ~140 MB | Default, balanced |
| Small (English) | ~480 MB | Most accurate, slower to load |

Switching models in Settings downloads the new one when it's first needed.

### Cleanup with Claude (optional)

Open *Settings › Cleanup*, paste an Anthropic API key from
[console.anthropic.com](https://console.anthropic.com/settings/keys) and click **Save Key**. Then
click **Test** to check it. The key goes only into the login Keychain (service
`dev.murmur.Murmur`), never into files or this repo.

When cleanup is on and a key is saved, Murmur sends the **text** of each transcript (never the
audio) to the Claude API (`claude-opus-5-5`, low effort). If the request fails or times out,
Murmur pastes the raw transcript and shows the reason in the menu. Without a key, you get the
raw on-device transcript.

The API is billed by Anthropic per use, separately from Claude Pro/Max subscriptions: a
claude.ai subscription doesn't include API usage. Cleanup costs roughly half a US cent per
dictation with `claude-opus-5-5`. To make it much cheaper, change `CleanupService.model`.

## How it works

```
hotkey (hold or double-tap) ─► AudioRecorder (AVAudioEngine → 16 kHz mono)
   ─► TranscriptionEngine (WhisperKit on-device, prompted with your dictionary)
   ─► dictionary fixes ─► snippet? ─► CleanupService (Claude, optional) ─► per-app style
   ─► TextInserter (clipboard + ⌘V, then restores your clipboard)
   ─► CorrectionWatcher (learns from your fixes)
```

| Path | What's there |
| --- | --- |
| `Sources/Murmur/App` | Entry point, menu bar, dictation pipeline, windows, self-test hook |
| `Sources/Murmur/Audio` | Microphone capture and resampling |
| `Sources/Murmur/Transcription` | `TranscriptionEngine` protocol, WhisperKit engine, model list |
| `Sources/Murmur/Cleanup` | Claude cleanup pass |
| `Sources/Murmur/Personalization` | Dictionary, snippets, styles, app detection, correction learning |
| `Sources/Murmur/Input` | Hotkey monitor, text insertion, permissions |
| `Sources/Murmur/UI` | Recording pill, settings, onboarding, brand |
| `Sources/Murmur/Support` | Preferences, Keychain, history, logging |
| `Tests/MurmurTests` | Unit tests for the text rules (`swift test`) |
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
"$(swift build -c release --show-bin-path)/Murmur" --transcribe clip.wav --model base.en --vocab "Kathryn, WhisperKit"

# Run the Claude cleanup pass on some text (uses $ANTHROPIC_API_KEY or the Keychain key)
"$(swift build -c release --show-bin-path)/Murmur" --cleanup "um so I think, uh, we should ship it"

# End-to-end self-test: simulates holding the hotkey, then reads the focused field back
scripts/selftest.sh --textedit --say "Testing Murmur in TextEdit"   # real mic, via speakers
scripts/selftest.sh --textedit --file clip.wav                      # audio file instead of mic
scripts/selftest.sh --textedit --handsfree --hold 8 --say "…"        # double-tap hands-free
scripts/selftest.sh --textedit --file clip.wav --correct "Catherine=>Kathryn"  # learning
# (focus a browser text field first and omit --textedit to test a browser)

# Regenerate the app icon
swift scripts/make-icon.swift .
```

`selftest.sh` turns on a developer-only hook (`defaults write dev.murmur.Murmur debugHooks -bool YES`).
Turn it off afterwards with `defaults write dev.murmur.Murmur debugHooks -bool NO`.

Logs: `log stream --predicate 'subsystem == "dev.murmur.Murmur"'`.

## Privacy

- Audio is processed on your Mac and is not stored.
- Your dictionary, snippets and styles stay in `personalization.json` on this Mac.
- History (last 25 dictations) is saved in `~/Library/Application Support/Murmur/history.json`. You can clear it in Settings.
- Network access is limited to the one-time model download and, if you turn on cleanup, transcript text sent to the Claude API.
