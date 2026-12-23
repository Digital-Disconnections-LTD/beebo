# What shaped Beebo

The goal was to cover everyday dictation and meeting workflows within a small Mac app. These comparisons describe design choices, without claiming feature or accuracy parity.

| Workflow | Reference | Beebo |
| --- | --- | --- |
| Repeated phrases and names | [Wispr Flow snippets](https://docs.wisprflow.ai/articles/5784437944-create-and-use-snippets) and [Aqua Voice guide](https://aquavoice.com/guide) | Local phrase matching after recognition, with a review step for edits to existing drafts |
| Formatting and file imports | [Superwhisper plans](https://superwhisper.com/docs/billing/plans) and [Wispr Flow formatting](https://docs.wisprflow.ai/articles/5373093536-How-do-I-use-Smart-Formatting-%26-Backtrack) | Four modes, application overrides, batch audio import and English and Spanish commands |
| Recovery | [Superwhisper history](https://superwhisper.com/docs/get-started/history) and [a report about loss of work](https://www.reddit.com/r/MacWhisper/comments/1nw6lis/) | Optional local text history and original wording. No saved audio |
| Meeting transcription | [MacWhisper](https://www.macwhisper.com/) | Room microphone or an authorized audio file. Timestamped text and subtitle export |
| Text delivery | [A user report about paste](https://www.reddit.com/r/superwhisper/comments/1th4pge/) and [Apple DTS](https://developer.apple.com/forums/thread/848711) | Explicit opt-in, a check for app switches and a recoverable draft |

Individual reports illustrate failure modes. They are not estimates of how frequently problems occur.

## Resource choices

The recorder owns one lazy Core ML speech engine. It processes 16 kHz mono audio in windows up to eight seconds, looks for pauses, and re-decodes the unsettled tail for microphone previews. Imports use pull-based decoding and skip speculative previews. After 30 seconds idle Beebo releases the model reference. macOS and Core ML decide when to reclaim their caches.

Meetings use the same model and store timecoded text in memory. Text grows with meeting length. Beebo avoids buffering an entire recording. The waveform pauses at rest and respects Reduce Motion.

No additional language model, cloud meeting bot, screen capture, automatic speaker identification, translation or background system audio capture is included.
