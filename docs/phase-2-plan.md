# Phase 2 plan: listening core

Written 2026-11-17. Replaces the proof of concept in `poc/` with tested code in `Packages/DotHearCore`.

## Parts

Each part is one file in `Packages/DotHearCore/Sources/DotHearCore/`.

1. `Audio/Resampler.swift`: any input format to 16 kHz mono.
2. `Audio/MicCapture.swift`: the microphone as a stream of samples. Restarts itself when the input device changes.
3. `Audio/SystemTap.swift`: what the Mac plays as a stream of samples, through a Core Audio process tap. Rebuilds itself when the output device changes.
4. `Speech/UtteranceCutter.swift`: turns "how likely is this speech" numbers into utterances. Sends a growing partial every 1.5 s and the final after about half a second of quiet. No model inside, so it is tested with made-up numbers.
5. `Speech/VoiceDetector.swift`: the voice detector that ships with FluidAudio (Silero), behind a small protocol.
6. `Speech/Transcriber.swift`: Parakeet through FluidAudio, behind a small protocol.
7. `Speech/ModelStore.swift`: is the model here, how big, download with progress, delete, load. FluidAudio already resumes a broken download.
8. `Listener.swift`: two sample streams in, one stream of `TranscriptLine` out. A partial and its final share one line id.

In the app: microphone and system audio usage text, the audio entitlement, and a debug window (Debug builds only) that shows live lines.

## Checks

- Unit tests: the cutter with made-up numbers, the listener with a fake detector and a fake transcriber.
- Recorded audio test: a spoken sentence saved as a file goes through the real detector and the real model, and the expected words come out. Skipped when the model is not on disk.
- Debug window on a real call: both speakers show up. This is the parked call test.

## Left open in this phase

- Echo on speakers: needs the voice processing test on a real call before choosing.
- `ultra` against `v3`: one comparison on the recorded file, your call after.
