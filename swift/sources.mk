# Everything the voice needs that is not source, pinned by version and hash.
#
# Nothing here is committed: `make bootstrap` fetches it and refuses to carry
# on if a checksum does not match. The hashes were taken from the copies that
# were working in Claude Browse and then verified against upstream, so this is
# a record of what is known to work rather than a guess at what should.

# The interpreter for the Kokoro model. Microsoft's own macOS arm64 build:
# the dylib inside this archive is byte-for-byte the one Claude Browse has
# been running, which is how this version was chosen.
ORT_VERSION := 1.23.2
ORT_URL := https://github.com/microsoft/onnxruntime/releases/download/v$(ORT_VERSION)/onnxruntime-osx-arm64-$(ORT_VERSION).tgz
ORT_SHA := b4d513ab2b26f088c66891dbbc1408166708773d7cc4163de7bdca0e9bbb7856

# espeak-ng, for turning text into phonemes -- never for making a sound. Taken
# from the espeakng-loader wheel rather than built from source: it is a fixed
# artefact with a published hash, and its espeak-ng-data is byte-identical to
# the one Claude Browse is using, which is where that directory came from in
# the first place.
#
# Its espeak-ng is also built without audio output, so it does not drag in
# libpcaudio and, through it, CoreAudio, AudioToolbox and AudioUnit. Claude
# Browse's build does, for a capability nothing here calls.
ESPEAK_VERSION := 0.2.4
ESPEAK_URL := https://files.pythonhosted.org/packages/a8/26/258c0cd43b9bc1043301c5f61767d6a6c3b679df82790c9cb43a3277b865/espeakng_loader-$(ESPEAK_VERSION)-py3-none-macosx_11_0_arm64.whl
ESPEAK_SHA := d27cdca31112226e7299d8562e889d3e38a1e48055c9ee381b45d669072ee59f

# The voice itself: 310MB of model and 27MB of speaker embeddings. Not part of
# bootstrap, because the package builds and the app runs without them -- it
# falls back to AVSpeechSynthesizer. `make models` puts them where
# VoiceManager already looks.
MODELS_BASE := https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0
MODEL_SHA := 7d5df8ecf7d4b1878015a32686053fd0eebe2bc377234608764cc0ef3636a6c5
VOICES_SHA := bca610b8308e8d99f32e6fe4197e7ec01679264efed0cac9140fe9c29f1fbf7d
MODELS_DIR := $(HOME)/.cache/kokoro-onnx
