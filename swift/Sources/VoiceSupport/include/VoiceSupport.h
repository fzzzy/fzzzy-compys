//  The C the voice speaks to, in one place.
//
//  Both libraries are C, and both used to be reached through a bridging
//  header belonging to the app -- which meant an app with a bridging header
//  of its own could not have the voice without merging the two. A module
//  here instead: `import VoiceSupport` and they are both there.

#ifndef VOICE_SUPPORT_H
#define VOICE_SUPPORT_H

// onnxruntime ships its own headers; they arrive with the xcframework.
#include "onnxruntime_c_api.h"

// espeak-ng does not ship headers in the build we take, so the handful of
// calls used are declared here. Taken verbatim from espeak-ng 1.52's
// speak_lib.h, which is the version sources.mk pins -- if that moves, these
// have to be checked against it.
//
// espeak is used to turn text into phonemes and never to make a sound, which
// is why AUDIO_OUTPUT_RETRIEVAL is the only output mode that matters here.

typedef enum {
    AUDIO_OUTPUT_PLAYBACK = 0,
    AUDIO_OUTPUT_RETRIEVAL = 0x2000,
    AUDIO_OUTPUT_SYNCHRONOUS = 0x0002,
    AUDIO_OUTPUT_SYNCH_PLAYBACK = 0x0003,
} espeak_AUDIO_OUTPUT;

typedef enum {
    EE_OK = 0,
    EE_INTERNAL_ERROR = -1,
    EE_BUFFER_FULL = 1,
    EE_NOT_FOUND = 2
} espeak_ERROR;

/// Returns the sample rate, or -1. `path` is the directory *containing*
/// espeak-ng-data, and espeak-ng cannot cope with a space anywhere in it.
int espeak_Initialize(espeak_AUDIO_OUTPUT output, int buflength,
                      const char *path, int options);

espeak_ERROR espeak_SetVoiceByName(const char *name);

/// One word per call; `textptr` is advanced past what was consumed.
/// textmode 0 is UTF-8; phonememode bit 0 is stress marks, bit 1 is IPA.
const char *espeak_TextToPhonemes(const void **textptr,
                                  int textmode, int phonememode);

void espeak_Terminate(void);

#endif
