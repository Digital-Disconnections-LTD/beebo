<div align="center">
  <img src="Docs/Beebo.png" width="185" alt="Beebo in black sunglasses and a high collar with an orange sound wave patch">
  <h1>Beebo</h1>
  <p><strong>18.7 MB for the whole Mac download, speech model included.</strong><br>
  Dictate and transcribe meetings offline from the first launch.<br>
  Free and open source. No account, subscriptions, or usage caps.</p>
  <p><a href="https://github.com/Digital-Disconnections-LTD/beebo/releases/latest/download/Beebo-1.0-macOS-universal.zip"><b>Download Beebo for Mac</b></a> &nbsp; · &nbsp;
  <a href="https://github.com/Digital-Disconnections-LTD/beebo/releases/tag/v1.0-build.2">Release notes</a> &nbsp; · &nbsp;
  <a href="PRIVACY.md">Privacy</a> &nbsp; · &nbsp;
  <a href="SUPPORT.md">Help</a></p>
  <p><sub>macOS 15+ &nbsp; · &nbsp; Apple silicon + Intel &nbsp; · &nbsp; Apple notarized</sub></p>
  <img src="Docs/Beebo-Mac.png" width="920" alt="Beebo editor with English and Spanish test speech transcribed on a Mac">
</div>

## Start talking

1. Unzip the [signed download](https://github.com/Digital-Disconnections-LTD/beebo/releases/tag/v1.0-build.2), move Beebo to Applications and open it.
2. Press **⌃⌥Space** or click the microphone. Allow microphone access, then speak. Press again to finish. The live preview can change as the last words settle.
3. Edit or copy your text. In **Settings**, choose hold-to-talk, a different shortcut, optional **F5**, or automatic copying. On Apple keyboards the microphone key may require **Fn/Globe–F5**.

Beebo starts in Verbatim mode. Your draft stays in the editor by default. For direct delivery to another app, enable Paste and grant the macOS permission if available. Keep the intended field focused. Beebo can request a paste but cannot verify where it landed. The text stays available in the editor.

## A vocabulary that fits your work

| Tool | Try it |
| --- | --- |
| Dictionary | Correct a name that speech recognition keeps spelling wrong. |
| Snippets | Turn “team sign off” into your full signature. |
| Clean | Remove common filler words and apply your rules. |
| Commands | Say “new paragraph” or “nueva línea”. [See the bilingual guide](Docs/VoiceCommands.md). |
| Code | Speak underscores, braces and other symbols. |
| App modes | Choose different rules for a writing app and a code editor. |
| History | Opt in to a searchable local list of original and formatted text. Turn it off to erase the list. |

Rules run after recognition. Verbatim skips them. Use **Format text** to preview changes to an existing draft. Formatting works with Automatic, English and Spanish.

## Meetings, without a bot

<div align="center"><img src="Docs/Meeting.png" width="850" alt="Timecoded meeting transcript in Beebo’s dark appearance"></div>

Start a room-microphone session with everyone's permission or import an authorized audio file. Export timestamped plain text, Markdown, SubRip or WebVTT before you quit. Meetings skip history and clipboard delivery. The app does not keep audio, capture system sound, or assign speaker identities.

Use **Dictate → Import audio** for multiple files. Beebo processes them in sequence. Text and Markdown export the editor. In Dictate, subtitles use only the last completed recording’s original words and approximate segment times. Long segments are subdivided proportionally.

## Under the hood

Built by [Digital Disconnections](https://digitaldisconnections.com/) using [Whistle Core ML](https://github.com/Digital-Disconnections-LTD/whistle-coreml). The compact CQ model, tokenizer and audio features ship inside the app. The Swift decoder uses Core ML on the CPU. No Cactus runtime or separate language model is required. [Model files and evaluation](https://huggingface.co/Xananthium/whistle-coreml) · [Design research](Docs/Research.md).

English and Spanish are our test languages. The model also supports German, French, Italian, Dutch and Polish. We make no accuracy claims for those languages. Review names, numbers and important details before sharing.

### What we tested

We launched the original 1.0 (1) notarized ZIP on an M1 Ultra and imported two synthetic clips through the Mac file picker. English matched the sample. Spanish substituted “viajes” for “llegues”. These examples exercise the application and are too small to measure accuracy. The [upstream evaluation](https://github.com/Digital-Disconnections-LTD/whistle-coreml#english-and-spanish-results) uses a larger set of short read-aloud clips.

The engine stress test processed 330 seconds of repeated synthetic English in 12.73 seconds, with 66 of 66 expected cues. Its process peaked at 111 MiB of physical memory. That run used the packaged model without UI or live previews. Memory varies with device, system caches and workload. We also tested cancellation, immediate restart, 20 model reloads, silence, resampling, shortcut conflicts and isolated clipboard delivery. Physical microphone routing, Apple’s top-row key, cross-app Paste and Intel execution still need hands-on testing. Screenshots use synthetic speech.

**Hour-long meeting test.** Both runs produced all 720 expected timecoded segments from an hour of repeated, silence-padded English. They took 90.57 and 89.03 seconds. The two test processes peaked at 112.38 and 114.25 MiB of physical memory, then measured 33.95 and 34.33 MiB after the hour. This checks buffering, timing and draft isolation on the M1 Ultra. It does not measure conversational word error rate, speaker overlap or microphone use.

We also registered bare F5 and Control–Option–Space together with the Mac hotkey service. We verified collision handling and dispatched test events inside the test process. The microphone key on a particular keyboard may send a different system action.

## Build and test

Open **Beebo.xcodeproj** in Xcode and select your own signing team, or use the local build script. The project includes the model. No package manager is required. The release was built with Xcode 27.3 and Swift 6.

```sh
./Scripts/build.sh
./Tests/run.sh .build/Build/Products/Release/Beebo.app/Contents/Resources
```

Tests generate temporary audio using macOS voices Samantha and Mónica. Alternatively, pass a folder with compatible en.wav and es.wav fixtures as the second argument. For live registration checks on temporary F18/F19 combinations, set BEEBO_CARBON_TEST=1. The suite avoids the system clipboard and microphone.

To reproduce the longer memory check, run the following from the repository root.

```sh
mkdir -p .build/qa
./Tests/fixtures.sh .build/qa
xcrun swiftc -swift-version 6 -O -target "$(uname -m)-apple-macosx15.0" \
  Engine/{Recorder,Whistle,Audio}.swift App/Devices/*.swift App/Export/*.swift \
  Tests/MemoryChecks.swift -o .build/MemoryChecks
.build/MemoryChecks .build/Build/Products/Release/Beebo.app/Contents/Resources .build/qa/en.wav
```

Append `--meeting-hour` to the MemoryChecks invocation for the one-hour caption test. To exercise the standard shortcuts, quit Beebo first and run the commands below. The test registers and immediately releases the two combinations. It sends no system keystrokes.

```sh
xcrun swiftc -swift-version 6 -O -target "$(uname -m)-apple-macosx15.0" \
  App/Shortcuts/*.swift Tests/ShortcutChecks.swift -o .build/ShortcutChecks
.build/ShortcutChecks --standard-keys
```

Run `xcodegen generate` after changing project.yml. Read [NOTICE](NOTICE) for attribution to Cactus Compute, mrfakename and contributors. The source and bundled model are distributed under [Apache 2.0](LICENSE).
