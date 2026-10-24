# Voice, for Apple platforms

Kokoro text-to-speech, running locally through onnxruntime, with espeak-ng
turning text into phonemes. It came out of Claude Browse, where it works, and
this is it made portable: pinned, checksummed, and shaped so that Xcode
embeds it rather than a shell script.

    make bootstrap   fetch and assemble what the package links against
    make verify      check it is arm64, self-contained and relocatable
    make models      the 337MB of Kokoro weights, into ~/.cache/kokoro-onnx
    make clean

Xcode cannot run `make` before it resolves a package, so `bootstrap` is a
prerequisite rather than a build step.

## What is pinned, and why those

`sources.mk` has the versions and hashes. Two of them were chosen by finding
out what was already working rather than by picking a number:

- **onnxruntime 1.23.2**, Microsoft's own macOS arm64 build. The dylib inside
  that archive is byte-for-byte the one Claude Browse has been running, which
  is how the version was settled. 35MB of it can now leave that repository.
- **espeak-ng 1.52**, out of the `espeakng-loader` wheel rather than built
  from source: a fixed artefact with a published hash, and its
  `espeak-ng-data` is byte-identical to the copy Claude Browse uses, which is
  where that directory came from in the first place.

The wheel's espeak-ng is built without audio output, so it does not pull in
libpcaudio and, through it, CoreAudio, AudioToolbox and AudioUnit. Claude
Browse's build does, for a capability nothing here calls: espeak is used to
turn text into phonemes, never to make a sound. Two of the six dylibs it
embeds are gone.

## What is checked

Downloads are verified on every run, not only when they are fetched -- make
will not re-run a rule for a file that already exists, so a download checked
once would never be looked at again, and a file that is no longer what it was
is exactly what this is for. A mismatch removes the file and stops.

`make verify` then asserts, of everything assembled:

- `arm64` and nothing else. Wrong-architecture dylibs are the trap here: they
  link, they install, and they fail at run time.
- no `/opt/homebrew` or `/usr/local/lib` in any load command, so what builds
  here is not quietly using something only this machine has.
- `@rpath`-relative install names, without which embedding does not work.

## The weights

310MB of model and 27MB of speaker embeddings, from the kokoro-onnx release.
Not part of `bootstrap`: the package builds and the app runs without them,
falling back to `AVSpeechSynthesizer`. `make models` puts them in
`~/.cache/kokoro-onnx`, which is where `VoiceManager` already looks.

## What a consumer gets

```swift
import Voice

let voice = VoiceManager.shared
voice.speak("It must be the warlock Krill.")
```

`VoiceManager` is an `ObservableObject`: `speak`, `stopSpeaking`,
`isSpeaking`, the selected voice, and `kokoroAvailable` for whether the
neural one is in play. Without the weights it falls back to
`AVSpeechSynthesizer` rather than failing, which is what makes the package
safe to depend on before anyone has run `make models`. `VoiceListView` is a
ready-made picker; `KokoroVoice.all` is the list behind it if you would
rather build your own.

## Saying it a particular way

The model never sees text. espeak turns words into IPA and the IPA is what
is tokenised, so IPA is the real input and there is a door straight to it:

```swift
voice.speak(phonemes: "wˈɛlkˈʌm tʊ mˈæk Intˈɑːʃ.",
            text: "Welcome to Macintosh.")
```

The `text` is for the system voice, which has no equivalent and will be
speaking if the weights are absent. Characters Kokoro does not know are
dropped rather than rejected, the same as on the espeak path, so there is
nothing to validate first -- but `KokoroNative.vocab` is what it knows, and
`PronunciationTests` checks a fixture against it rather than finding out as
silence.

This exists because espeak cannot always be talked out of a pronunciation:
another language, an unusual name, or -- which is what put it here --
MacinTalk phoneme strings from 1986. `VoiceListView.secretPronunciations`
holds forty-one, recovered from VMCO 1.5c (the Visual/Vocal MAUG Conferencing
Utility, Bob Perez, 1986) on a Mac SE disk image and read back into IPA by
`~/srclab/vmco-macintalk/macintalk-decode --ipa`. They make good test material precisely
because no phonemiser would produce them: a deliberately mispronounced
"Macintosh", stress on syllables English would not stress, a doubled
consonant in "Washington's" that is simply what the author typed, and ten
that are not words at all -- gurgles, laughter, a scream with "chop chop"
after it. Test Voice says one of them at random, and shows which.

## What has not been done

The concurrency audit. Swift 6 rejects `static let shared` on a class that is
not `Sendable`, and the target asks for Swift 5 language mode rather than
paper over it. The honest fixes -- `@MainActor`, or an actor -- change _when_
its work happens, which is not a thing to do blind to something that decodes
audio on a background queue. Its own job, with the weights present to test
against.
