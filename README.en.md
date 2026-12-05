<p align="center">
  <img src="Resources/HushType.png" width="128" height="128" alt="HushType icon">
</p>

<h1 align="center">HushType</h1>

<p align="center">Local dictation, captions, and text tools for Apple Silicon Macs.</p>
<p align="center"><strong>English</strong> | <a href="README.md">简体中文</a></p>

This guide describes [stable release 0.5.19](https://github.com/Hanosn2007/HushType/releases/tag/v0.5.19). Changes in development branches and local candidates are not necessarily released.

This fork builds on [Felix Fu's HushType](https://github.com/felixfu824/HushType) and retains its attribution and [MIT license](LICENSE).

## Available features

| Feature | Current behavior |
| --- | --- |
| Dictation | Press F5 to start and again to stop; insert the recognized text into the target application. |
| Local captions | Floating captions from a microphone or a selected application's audio, with optional local text-model translation. |
| Processing profiles | Configure input, speech recognition, cleanup rules, and AI processing. Dictation and captions select profiles independently; profiles support duplication, import, and export. |
| Profile editing | A shared side panel with optional autosave. Running tasks keep their starting configuration snapshot; edits apply to subsequent tasks. |
| Dictionaries | Multiple named word libraries; select none, one, or several per profile. Longer matches take priority and replacements do not chain. |
| Selected-text tools | Optional local proofreading and translation with result cards and explicit copying; automatic replacement of the original selection is not promised. |
| History | Local dictation entries and caption sessions, search, type/date filters, expansion, and copying. Saving, count limits, and retention are configurable. |
| Models | Download, load, and unload speech and text models. Dictation and captions share the same speech-model instance and queue inference. |
| Shortcuts and permissions | Configurable shortcuts for dictation, captions, selection translation, and proofreading; a dedicated permissions page. |
| Interface | English, Simplified Chinese, and Traditional Chinese, including system-language selection; reorderable sidebar. |

Captions continuously collect audio and recognize segments. This is not a token-by-token streaming draft that revises words as you speak. Global system-audio capture, mixed sources, and residency of multiple ASR models are not current stable features.

## Install and get started

Requires an **Apple Silicon Mac running macOS 15 or later**. macOS 26 uses its corresponding system interface effects.

1. Download `HushType-<version>.zip` from [this repository's Releases](https://github.com/Hanosn2007/HushType/releases/latest), extract it, and place HushType.app in Applications.
2. Launch the app and follow the permissions page for Accessibility and Microphone access. Capturing a selected application's audio also requires the system's Screen & System Audio Recording permission.
3. Check the speech-model download in Models and download the optional text model if needed. Downloads require a connection; local inference works offline once the required models are fully cached.
4. Configure input, language, cleanup, and optional AI processing in Processing Profiles, then select a profile for Dictation or Captions.
5. Start dictation with F5 or the page button, or start captions from the Captions page. Check the Shortcuts page for your actual bindings; selection translation/proofreading require configured shortcuts and the corresponding feature enabled.

The released app includes its OpenCC runtime. Downloaded builds do not require Homebrew, LM Studio, or a separate model server.

Releases use a fixed local self-signed identity and are **not notarized by Apple**. Initial launch and permission prompts depend on macOS. Keeping the same signing identity supports permission continuity but does not guarantee that every system version will retain every grant.

## Models and processing

| Purpose | Model |
| --- | --- |
| Default speech recognition | `mlx-community/Qwen3-ASR-1.7B-8bit` |
| Balanced speech model | `aufklarer/Qwen3-ASR-1.7B-MLX-4bit` |
| Smaller speech model | `aufklarer/Qwen3-ASR-0.6B-MLX-4bit` |
| Optional proofreading/translation | `mlx-community/Qwen3-4B-Instruct-2507-4bit` |

Model size, audio duration, and concurrent text processing affect latency and memory. Results for one model do not establish whole-system energy savings or guaranteed real-time performance.

Profiles support Chinese number conversion, Simplified/Traditional conversion, punctuation cleanup, and dictionary replacement. AI proofreading and translation require the text model; speech recognition alone does not. Missing profile models produce a message rather than silently falling back to another model.

## Input, output, and history

- Choose a microphone/input device or a specific application's audio. The application selection can be None; no source means no captured audio.
- Dictation uses Unicode keyboard input or a temporary clipboard path. Focus and input behavior vary by target application; if insertion fails, use history to copy the result manually.
- Selected-text tools read the selection and show a result card. Their current backend is local Qwen; inherited Apple or cloud implementations are not the active product backend.
- Disabling history saving stops new entries, while existing entries remain available and remain subject to retention.
- Either the count or age limit can remove entries, and changing limits applies immediately. Copy important material elsewhere before it expires.

## Privacy and networking

The current stable path runs speech recognition, proofreading, and translation locally without a cloud API key. Model downloads and update checks need a network connection.

When history saving is enabled, recognized text and caption-session metadata are stored locally. Profiles, dictionaries, and model caches also reside on the Mac. Once text is inserted or copied into another application, that application's policies determine whether it is sent elsewhere. Diagnostics, research, and test artifacts have their own behavior; do not assume that every mode avoids disk storage or that the app never connects to the network.

## Updates and building from source

Use the app's update checker or this repository's Releases. Quit an existing instance before replacing it, and avoid running development candidates alongside the installed release.

Building requires Xcode with the necessary macOS SDK and Metal tools, a Swift 6 toolchain, and Homebrew OpenCC. The current Makefile expects the Apple Silicon Homebrew prefix at `/opt/homebrew`.

```sh
git clone https://github.com/Hanosn2007/HushType.git
cd HushType
brew install opencc
make bundle BUNDLE_DIR="$PWD/output/HushType.app"
```

This creates a local development bundle without overwriting Applications. Its default development signature differs from the release identity and may require separate authorization; it is not a signature-continuous release update.

Maintainer candidates and releases use the existing fixed certificate with `make bundle-stable`; see [RELEASING.md](RELEASING.md). Do not create or replace the project's release identity for an ordinary source build.

Run the regular test suite with:

```sh
swift test -c release --disable-sandbox
```

Some real-model, audio, and interface tests require explicit environment variables or local resources. Passing the regular suite does not imply those optional tests ran or replace interaction testing.

## Boundaries and known issues

- Cloud dictation/translation, multiple backends, and the iOS companion source remain inherited code, not current supported product paths in this fork. Source code or older documentation is not proof of an available feature.
- Apple-native streaming drafts, two-stage recognition, and ANE energy work remain planning or independent experiments, not integrations in the stable version described above.
- History viewing and performance need further work. Expanded retention controls can still be clipped; the redesign is incomplete.
- Text models can mistranslate or return JSON wrappers and extra explanations. Review important results.
- Delayed icons in third-party menu-bar managers require distinguishing app-side icon creation from the manager's display. A missing icon in a hidden-items panel alone does not establish slow model startup.

When reporting an issue, include the app/system versions, model/input source, reproduction steps, and approximate time. Avoid sharing sensitive text, recordings, or keys.
