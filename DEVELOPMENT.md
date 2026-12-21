# Development

How to build, test and run Sonelix locally, and how to connect OpenCode to
optional AI providers.

## Toolchain

| Tool | Version used for 1.3.2+16 | Needed for |
| --- | --- | --- |
| Flutter | 3.50.2 (stable) | Mobile app |
| Dart | 3.14.2 | Mobile app |
| Rust | 1.100.0 | Desktop app, mobile engine, FFI |
| JDK | 21 | Android Gradle builds |
| Android SDK | compile SDK 36, build-tools 36 | Android |
| Android NDK | 29.0.14206865 (r29) | Rust Android libraries |
| Python | 3.13 or newer | Release and SBOM tools |
| Xcode | current on `macos-15` | iOS (macOS only) |
| CocoaPods | current | iOS (macOS only) |

`mobile/app/pubspec.yaml` enforces Dart `^3.14.2`. The workflows pin Flutter
`3.50.2` so local and cloud behave the same.

## Desktop (Rust)

From the repository root:

```powershell
cargo build --locked              # debug
cargo test --locked
cargo clippy --locked --all-targets -- -D warnings
```

Linux additionally needs `libasound2-dev libgtk-3-dev libwebkit2gtk-4.1-dev
libxdo-dev libayatana-appindicator3-dev libdbus-1-dev`.

The desktop binary is `target/debug/ytm-rs.exe` on Windows and
`target/debug/ytm-rs` elsewhere.

## Mobile

### Flutter app

```powershell
cd mobile/app
flutter pub get
flutter analyze --no-pub
flutter test --no-pub --reporter compact
```

All 223 tests passed on Windows with Flutter 3.50.2 at the time of writing.
Run a single file with `flutter test test/update_service_test.dart`.

### Rust core and FFI

The mobile engine reuses the desktop source through `#[path]`, but it is its
own crate:

```powershell
cargo test --locked --manifest-path mobile/rust/Cargo.toml --features test-support
cargo clippy --locked --manifest-path mobile/rust/Cargo.toml --features test-support --all-targets -- -D warnings
cargo clippy --locked --manifest-path mobile/ffi/Cargo.toml --all-targets -- -D warnings
```

The repository's Rust code is not fully `rustfmt`-clean, so formatting is not a
CI gate.

### Android native library and APK

```powershell
rustup target add aarch64-linux-android x86_64-linux-android
cd mobile/ffi
./build-android.ps1                    # both ABIs, release
cd ../app
flutter build apk --debug --target-platform android-x64
```

`build-android.ps1` needs `ANDROID_NDK_HOME` (or NDK 29.0.14206865 in the default
SDK location). Without `mobile/app/android/key.properties` the release build is
debug-signed; it must never be published.

### iOS

iOS compiles only on macOS:

```bash
cd mobile/ffi && bash build-ios.sh
cd ../app && flutter pub get && (cd ios && pod install)
flutter build ios --simulator --debug
```

The cloud equivalent is `.github/workflows/sonelix-ios-ci.yml`.

## Python tools

`mobile/tool` holds the release verifiers. Run their tests from that directory:

```powershell
cd mobile/tool
python -m unittest test_release_abis test_sbom
python generate_sbom.py --cargo-lock ../../Cargo.lock --pubspec-lock ../app/pubspec.lock `
  --app-pubspec ../app/pubspec.yaml --output sbom.cdx.json
```

## Helper scripts

| Script | Purpose |
| --- | --- |
| `mobile/build-debug.ps1` | Debug APK with the Spotify define |
| `mobile/build-release.ps1 -OutputDirectory <dir>` | Signed universal/split APKs, AAB, signer and ABI verification, checksums |
| `mobile/scripts/start-live-dev.ps1` | Hot-reload development session |
| `mobile/scripts/start-emulator.ps1` | Boot the Android emulator |
| `mobile/scripts/capture-screenshots.ps1` | Store screenshots |
| `mobile/tool/check_release_abis.py` | Assert native library inventory and notification icon |
| `mobile/tool/generate_sbom.py` | CycloneDX SBOM from the lockfiles |

## Optional AI providers for OpenCode

OpenCode runs locally; a remote provider only serves the assistant's model.
**No build, test or release step depends on a GPU or an AI provider.**

Configure providers in `opencode.jsonc` (project) or
`~/.config/opencode/opencode.jsonc` (global). Keys are read from the
environment with `{env:NAME}` and never committed.

### OpenRouter (free models)

```jsonc
{
  "$schema": "https://opencode.ai/config.json",
  "model": "openrouter/<model-id>"
}
```

Set `OPENROUTER_API_KEY`, or connect the account with `/connect`, then pick a
model in `/models`. OpenRouter's free models carry rate limits and can change;
check its model list rather than assuming a model is free (as of 2026-12-20 it
lists 18 free models, including `z-ai/glm-5.3:free` with a 1M context).

### Ollama (local)

```bash
ollama serve
ollama pull qwen3-coder
```

OpenCode discovers `http://127.0.0.1:11434` automatically. For a remote Ollama
host, set `providers.ollama.settings.baseURL` to `https://host/v1` and provide
`OLLAMA_API_KEY` through `settings.apiKey: "{env:OLLAMA_API_KEY}"`.

### vLLM (local or rented GPU)

```bash
vllm serve <model> --api-key $VLLM_KEY
```

OpenCode discovers `http://127.0.0.1:8000/v1`. Discovered vLLM models start
with tool calling disabled; enable it under the model's `capabilities` only if
the model really supports it. Never expose a vLLM endpoint without an API key
or a private network.

### Hugging Face, Lightning AI and other OpenAI-compatible endpoints

Use a custom provider for any gateway with an OpenAI-compatible API:

```jsonc
{
  "$schema": "https://opencode.ai/config.json",
  "providers": {
    "hf": {
      "env": ["HF_TOKEN"],
      "package": "@opencode/ai/providers/openai-compatible",
      "settings": { "baseURL": "https://router.huggingface.co/v1" },
      "models": { "coder": { "modelID": "<provider-model-id>" } }
    }
  }
}
```

For Lightning AI, start a Studio or endpoint that serves an OpenAI-compatible
API, then use its URL as `baseURL` with the key from your Lightning account.
The same pattern works for Qwen models served through any compatible gateway.

Privacy rules for any remote provider:

- Do not send private source code, signing material or user data without the
  repository owner's approval.
- Prefer providers whose terms keep prompts out of training; check them.
- Keep endpoints authenticated. No public unauthenticated inference server.
- Free tiers have limits and can change; nothing in this repository assumes a
  particular model or quota.

## Troubleshooting

- **Gradle fails with a Java version error.** Use JDK 17-21; CI uses 21.
- **`bindgen` cannot find libclang.** Point `LIBCLANG_PATH` at the NDK's
  `toolchains/llvm/prebuilt/windows-x86_64/bin` before `build-android.ps1`.
- **`flutter test` differs from CI.** Check the Flutter version; CI pins
  3.50.2.
- **A Rust cache looks stale.** `cargo clean` or delete the cache through the
  GitHub Actions UI; caches are immutable.
