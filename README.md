<div align="center">

# 🎙️ LocalFlow

**Fully local voice dictation for macOS — a free, open-source Wispr Flow alternative.**

Hold `fn`, speak, release. Your words are transcribed on-device, polished by a local LLM,
and pasted wherever your cursor is. No cloud. No account. No subscription. Nothing leaves your Mac.

![Platform](https://img.shields.io/badge/platform-macOS%2014%2B-black)
![Swift](https://img.shields.io/badge/Swift-5.9%2B-orange)
![Apple Silicon](https://img.shields.io/badge/Apple%20Silicon-required-blue)
![License](https://img.shields.io/badge/license-MIT-green)

</div>

---

## Why LocalFlow?

Tools like Wispr Flow are excellent, but they're cloud services: your voice is sent to
remote servers, and they cost $12–15/month. LocalFlow does the same core job entirely
on your machine:

| | LocalFlow | Wispr Flow | Built-in macOS dictation |
|---|:---:|:---:|:---:|
| Price | **Free** | $15/mo | Free |
| Works offline | ✅ | ❌ | Partially |
| Audio stays on device | ✅ | ❌ | Partially |
| Removes filler words ("um", "uh") | ✅ | ✅ | ❌ |
| Resolves self-corrections ("5pm… actually 6pm") | ✅ | ✅ | ❌ |
| Auto punctuation & list formatting | ✅ | ✅ | ❌ |
| Open source | ✅ | ❌ | ❌ |

## How it works

```mermaid
flowchart LR
  A["Hold fn<br/>(global hotkey)"] --> B["Record mic<br/>16 kHz mono"]
  B --> C["Release fn"]
  C --> D["WhisperKit STT<br/>(Apple Neural Engine)"]
  D --> E["Ollama LLM cleanup<br/>(punctuation, fillers,<br/>self-corrections)"]
  E --> F["Paste into focused app<br/>(clipboard restored)"]
```

1. **Hotkey** — a listen-only `CGEventTap` watches for the `fn` (globe) key. Hold to record, release to commit, `Esc` to cancel.
2. **Audio** — `AVAudioEngine` captures the mic and downsamples to 16 kHz mono PCM, with a live waveform HUD.
3. **Speech-to-text** — [WhisperKit](https://github.com/argmaxinc/WhisperKit) runs Whisper Large v3 Turbo (compressed, ~626 MB) on the Apple Neural Engine.
4. **Cleanup** — the raw transcript is sent to a local [Ollama](https://ollama.com) model (default `qwen2.5:3b`) with a strict "clean, don't rewrite" prompt: punctuation, casing, filler removal, self-correction resolution, list formatting.
5. **Insertion** — the text is pasted into the app that was focused when you started dictating (clipboard + synthetic `Cmd+V`, previous clipboard restored). If you switched apps mid-dictation, the text stays on the clipboard instead.

**Graceful degradation:** if Ollama is down or times out, the raw Whisper transcript is inserted instead of failing.

## Requirements

- Apple Silicon Mac, macOS 14 (Sonoma) or newer
- Xcode 16+ command line tools (to build)
- [Ollama](https://ollama.com) for the cleanup pass (optional but recommended)
- ~700 MB disk for the Whisper model (auto-downloaded on first launch)

## Install

```bash
git clone https://github.com/Saibhanupalla/LocalFlow.git
cd LocalFlow

# Pull the cleanup model (any Ollama instruct model works)
ollama pull qwen2.5:3b

# Build the app bundle
./scripts/build_app.sh
open dist/LocalFlow.app
```

### First launch

1. Grant the three permissions when prompted (also reachable via menu bar icon → **Permissions**):

   | Permission | Why it's needed |
   |---|---|
   | Microphone | capture your voice |
   | Accessibility | paste text into the focused app |
   | Input Monitoring | detect the global `fn` hotkey |

2. Set **System Settings → Keyboard → "Press 🌐 key to" → Do Nothing** so holding `fn` doesn't trigger the emoji picker.
3. Wait for the menu bar icon to report **"Model: … ready"** (first launch downloads and compiles the Whisper model — a few minutes).

> **Note:** macOS ties permission grants to the app's code signature. Rebuilding with
> ad-hoc signing resets them. If you have a signing identity, keep grants stable with:
> `CODESIGN_IDENTITY="Apple Development" ./scripts/build_app.sh`

## Usage

1. Click into any text field — Notes, Slack, your browser, your terminal, an IDE.
2. **Hold `fn`** and speak naturally. A waveform HUD appears at the bottom of the screen.
3. **Release `fn`** — the cleaned text is pasted at your cursor.
4. **`Esc`** cancels a recording in progress.

Say *"um hey let's meet at 5pm... actually 6pm, and bring, uh, the slides"* → get
**"Hey, let's meet at 6pm. Can you bring the slides?"**

The menu bar icon shows state (`mic` idle → `mic.fill` recording → `waveform` processing)
and provides an enable/disable toggle, permission status, and Settings.

## Configuration

Open **menu bar icon → Settings…**

| Setting | Default | Notes |
|---|---|---|
| Whisper model | `large-v3-v20240930_626MB` | switch to `base` or `tiny` for speed / low RAM |
| Cleanup model | `qwen2.5:3b` | any Ollama instruct model |
| Ollama URL | `http://127.0.0.1:11434` | |
| LLM cleanup | on | off = raw Whisper output |
| Sound effects | on | |

Other defaults: 60 s max dictation length; Whisper models stored in
`~/Library/Application Support/LocalFlow/Models/`.

## Project structure

```
Sources/LocalFlow/
  main.swift                  App bootstrap
  AppDelegate.swift           Menu bar shell, permissions onboarding, wiring
  DictationController.swift   State machine: record → transcribe → cleanup → insert
  HotkeyMonitor.swift         Global fn-key listener (CGEventTap)
  AudioRecorder.swift         AVAudioEngine → 16 kHz mono PCM + level metering
  Transcriber.swift           WhisperKit wrapper (on-device STT)
  OllamaClient.swift          Local LLM cleanup pass + auto-launch
  TextInserter.swift          Clipboard + Cmd+V insertion, clipboard restore
  HUD.swift                   Floating waveform/status overlay (NSPanel + SwiftUI)
  SettingsView.swift          SwiftUI settings window
  Permissions.swift           TCC permission helpers
scripts/build_app.sh          Builds and signs dist/LocalFlow.app
```

## Troubleshooting

- **fn key does nothing** → check Input Monitoring is granted for LocalFlow, and that "Press 🌐 key to" is set to *Do Nothing*. Relaunch after granting.
- **Text isn't pasted** → check Accessibility is granted. If you rebuilt the app, re-grant (signature changed).
- **"Inserted (raw — Ollama unavailable)"** → start Ollama (`ollama serve`) and make sure the model in Settings is pulled (`ollama list`).
- **"Speech model still loading…"** → first launch compiles the CoreML model for your chip; wait for "Model: … ready" in the menu.
- **Slow transcription** → switch the Whisper model to `base` in Settings.

## Roadmap

- [ ] Configurable hotkey (beyond `fn`)
- [ ] Hands-free toggle mode
- [ ] Personal dictionary / custom vocabulary
- [ ] Per-app writing styles
- [ ] Streaming transcription preview
- [ ] Dictation history

## Credits

Built with [WhisperKit](https://github.com/argmaxinc/WhisperKit) and [Ollama](https://ollama.com).
Product design inspired by [Wispr Flow](https://wisprflow.ai); architecture informed by
open-source projects [voxd](https://github.com/Shaurya-Sethi/voxd),
[openwhisp](https://github.com/giusmarci/openwhisp),
[Howl](https://github.com/sihekuang/howl), and
[Murmur](https://github.com/humancto/murmur).

## License

[MIT](LICENSE)
