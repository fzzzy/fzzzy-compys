import { ref } from 'vue'

/**
 * The Web Speech API's recogniser, named by hand.
 *
 * Browsers offer it as `SpeechRecognition` or, still, only under the
 * `webkitSpeechRecognition` prefix, and depending on whichever shape the
 * installed lib.dom happens to have for either is depending on the TypeScript
 * version. What is written out below is only what this file touches.
 *
 * Named so as not to collide with the global `SpeechRecognition` that newer
 * lib.dom versions do declare: two things with one name, one of them a
 * partial copy, is worse than either on its own.
 */
interface Heard {
  // The first result this event says anything new of
  readonly resultIndex?: number
  readonly results: ArrayLike<
    ArrayLike<{ readonly transcript: string }> & { readonly isFinal?: boolean }
  >
}

interface Failed {
  readonly error: string
}

interface Recogniser {
  continuous: boolean
  interimResults: boolean
  lang: string
  onstart: (() => void) | null
  onresult: ((event: Heard) => void) | null
  onerror: ((event: Failed) => void) | null
  onend: (() => void) | null
  start(): void
  stop(): void
}

type RecogniserClass = new () => Recogniser

// Reached through the window rather than as a bare global: it is the same
// object either way, and this is the spelling that can be given a type
// without a directive telling the compiler to look away. The standard name
// first, where a browser has it.
function recogniserClass(): RecogniserClass | undefined {
  if (typeof window === 'undefined') return undefined
  const found = window as unknown as {
    SpeechRecognition?: RecogniserClass
    webkitSpeechRecognition?: RecogniserClass
  }
  return found.SpeechRecognition ?? found.webkitSpeechRecognition
}

export interface ListenOptions {
  // Call back as the words are heard, with the transcript so far, rather
  // than once at the end
  interim?: boolean
  // Listen until stopped, rather than to the first pause: each thing said
  // is handed over by itself once it is final, and the recogniser, which
  // ends of its own accord now and then, is started again
  continuous?: boolean
}

export function useSpeechRecognition() {
  const isListening = ref(false)
  const isSupported = ref(recogniserClass() !== undefined)

  let recognition: Recogniser | null = null
  // Whether listening goes on until stop() says otherwise
  let continuing = false

  function start(
    onResult: (transcript: string) => void,
    options: ListenOptions = {}
  ) {
    if (!isSupported.value) {
      console.warn('[SpeechRecognition] Not supported in this browser')
      return
    }

    if (isListening.value) {
      stop()
      return
    }

    const made = recogniserClass()
    if (!made) return
    recognition = new made()
    continuing = options.continuous ?? false
    recognition.continuous = continuing
    recognition.interimResults = continuing ? false : (options.interim ?? false)
    recognition.lang = 'en-US'

    recognition.onstart = () => {
      isListening.value = true
      console.log('[SpeechRecognition] Started listening')
    }

    recognition.onresult = (event: Heard) => {
      if (continuing) {
        // Each new thing said, by itself, once it is final
        for (let i = event.resultIndex ?? 0; i < event.results.length; i++) {
          const result = event.results[i]
          const said = result[0].transcript.trim()
          if (result.isFinal !== false && said) onResult(said)
        }
        return
      }
      // Every result so far, joined: with interim results on, what was heard
      // arrives in pieces, and the caller is handed the whole of it each time
      const transcript = Array.from(event.results, (r) => r[0].transcript).join(
        ''
      )
      console.log('[SpeechRecognition] Result:', transcript)
      onResult(transcript)
    }

    // Started again, going on, after a pause or a failure
    const listening = recognition
    const again = () => {
      if (continuing && recognition === listening) listening.start()
    }

    recognition.onerror = (event: Failed) => {
      console.error('[SpeechRecognition] Error:', event.error)
      if (continuing && event.error !== 'aborted') {
        setTimeout(again, 500)
        return
      }
      isListening.value = false
    }

    recognition.onend = () => {
      if (continuing && recognition === listening) {
        again()
        return
      }
      isListening.value = false
      console.log('[SpeechRecognition] Stopped listening')
    }

    recognition.start()
  }

  function stop() {
    continuing = false
    if (recognition) {
      recognition.stop()
      recognition = null
    }
    isListening.value = false
  }

  return {
    isListening,
    isSupported,
    start,
    stop,
  }
}
